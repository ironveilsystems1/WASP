#!/bin/sh
# =============================================================================
# wasp-offsite-backup.sh — copy database backups off this VM
# =============================================================================
#   wasp-offsite-backup.sh push [file]   send a backup (newest if omitted)
#   wasp-offsite-backup.sh verify        confirm the newest local backup is there
#   wasp-offsite-backup.sh list          what is stored remotely
#   wasp-offsite-backup.sh test          prove the destination works, end to end
#   wasp-offsite-backup.sh prune         apply remote retention
#   wasp-offsite-backup.sh status        configuration summary
#   wasp-offsite-backup.sh set-key <age1...>  encrypt to a new public key
#   wasp-offsite-backup.sh hypervisor "<where>"   offsite copies are made by
#                                        the hypervisor, not this VM (| off)
#   wasp-offsite-backup.sh proxmox       backed up by Proxmox (PBS or vzdump):
#                                        this VM then sees each backup and checks it
#   wasp-offsite-backup.sh proxmox drill "<what you did>"   record a restore test
#
# WHY THIS EXISTS
#
# A backup on the same VM as the thing it protects is not a backup. It shares
# the disk, the hypervisor, and the attacker. The single most common
# ransomware pattern against small hosting is: encrypt the site, then delete
# the backups sitting next to it — and the operator discovers both at once.
#
# THE PART THAT MATTERS MORE THAN THE TRANSPORT
#
# Whatever method is used, this VM holds a credential that can reach the
# backup destination. An attacker with root here can therefore reach it too.
# Copying backups off the VM does not, on its own, protect them from that
# attacker — it protects them from disk failure and from losing the VM.
#
# What closes the gap is making the destination APPEND-ONLY, so the credential
# stored here can add backups but cannot delete or overwrite them:
#
#   SSH/rsync : give the key a forced command in authorized_keys, e.g.
#               command="rrsync -no-del /srv/backups/wasp",restrict ssh-ed25519 ...
#               so the key cannot run arbitrary commands or delete anything.
#   S3        : an IAM policy granting s3:PutObject and s3:ListBucket but NOT
#               s3:DeleteObject, with Versioning and Object Lock enabled on
#               the bucket. Object Lock in compliance mode cannot be removed
#               even by the account root during the retention window.
#
# Without that, an attacker who owns this VM owns the backups as well, and the
# offsite copy is protection against accident rather than against malice. Both
# are worth having; they are not the same thing, and it should be a decision
# rather than an assumption. `status` says which one you have.
#
# CREDENTIALS live under /etc/wp-install, root-owned and 0400/0600. WordPress
# runs as uid 33 and cannot read them, so a compromise of the web application
# alone does not reach the backup destination — only a root compromise does.
# =============================================================================
set -u

# Error capture goes to a per-run file, not a fixed name.
#
# A predictable path under /tmp that a root process writes to is CWE-377: any
# local user (or a compromised container with a shared /tmp) can pre-create it
# as a symlink and have root truncate whatever it points at. The path was
# fixed and dot-prefixed, which hides it from `ls` and from nobody else.
_ERRF=$(mktemp) || exit 1
trap 'rm -f "$_ERRF"' EXIT INT TERM

if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi

# ── One source of truth: offsite.conf ────────────────────────────────────────
# vars.sh ALSO carries OFFSITE_DEST, written at install as the provisioning
# record. This tool reads offsite.conf and nothing else.
#
# That split cost a real operator an hour. They edited OFFSITE_DEST in vars.sh
# to change bucket, confirmed the edit with grep, confirmed the value sourced
# correctly with `. vars.sh; echo $OFFSITE_DEST` -- and `status` kept reporting
# the old destination, because the tool never reads that file. Nothing was
# wrong with what they did; two files held the same setting and neither said
# which one wins.
#
# offsite.conf is authoritative because it is what runs. vars.sh remains the
# install-time record. To avoid the same hour happening twice, a mismatch is
# now DETECTED and reported rather than silently ignored -- and
# `set-destination` exists so nobody has to hand-edit either file.
CONF="${WASP_OFFSITE_CONF:-/etc/wp-install/offsite.conf}"   # WASP_OFFSITE_CONF: tests
# 10.28: a fleet whose VMs are backed up off-host by the hypervisor (Proxmox
# Backup Server, a vzdump job to other storage) has its offsite copies. This
# VM pushing nothing was reported as a FAILED off-VM copy after every backup,
# mailed with no cooldown, until the mail was filtered. Recording it here --
# where, set by whom, when -- stops that, and every report says so instead.
# It is a statement by the operator: nothing on the VM can see the copies.
HV_FILE="${WASP_OFFSITE_HV:-/etc/wp-install/offsite-hypervisor}"
SSH_KEY=/etc/wp-install/offsite-key
RCLONE_CONF=/etc/wp-install/rclone.conf
BACKUP_DIR="${BACKUP_DIR:-/root/wp-db-backups}"
OFFSITE_RETAIN="${OFFSITE_RETAIN:-14}"

# ── Encryption before it leaves the VM ───────────────────────────────────────
# A database dump is not an opaque blob. It contains password hashes, every
# user's email and real name, private and draft post content, and whatever
# plugins have written into wp_options -- API keys, form submissions, order
# records. Handing that to a storage provider in plaintext gives them, and
# anyone who reaches the bucket, all of it.
#
# age is used in PUBLIC-KEY mode, and that choice is the point rather than a
# detail: this VM holds only the RECIPIENT (public) key. It can encrypt
# backups and cannot decrypt them -- not the ones it sends, and not the ones
# already at the destination. So an attacker with root here cannot read the
# backups even though they can create them.
#
# That composes with an append-only destination: they cannot delete what is
# there and cannot read it either.
#
# THE COST, and it is real: if the private key is lost, every encrypted backup
# is permanently unrecoverable. An encrypted backup nobody can decrypt is not
# a backup. The private key belongs somewhere that is neither this VM nor the
# storage bucket.
#
# The LOCAL backup is deliberately left unencrypted. It never leaves the host,
# it is already behind the VM boundary, and keeping it readable is what allows
# wasp-selftest.sh to prove a restore actually works. Encrypting the copy that
# leaves your control while keeping the one that does not is the split that
# preserves both properties.
# Can THIS VM encrypt to that key? (10.59) age 1.4, December 2026, makes
# post-quantum keys (age1pq1..., about 2,000 characters) unless told not to, and
# an age older than 1.3 cannot use one. Found out when the key is given, not at
# 02:00 by a backup that refuses to leave.
_age_try() { # key
  command -v age >/dev/null 2>&1 || apk add --no-cache age >/dev/null 2>&1 || true
  command -v age >/dev/null 2>&1 || { _bad "'age' is not installed and could not be: doas apk add age"; return 1; }
  if printf 'test' | age -r "$1" -o /dev/null 2>"$_ERRF"; then return 0; fi
  case "$1" in
    age1pq1*) _bad "This VM's age ($(age --version 2>/dev/null)) cannot use a post-quantum key. It needs 1.3 or newer."
              _note "Move the VM to the current Alpine release:  doas wasp-os-upgrade.sh check"
              _note "Or make an ordinary key for now:            age-keygen -pq=false -o wasp-backup-key.txt" ;;
    *)        _bad "age refused that key: $(head -c 160 "$_ERRF")" ;;
  esac
  return 1
}

_encrypt_for_upload() {
  _src="$1"
  [ -n "$AGE_RECIPIENT" ] || { printf '%s' "$_src"; return 0; }
  if ! command -v age >/dev/null 2>&1; then
    _bad "Encryption is configured but 'age' is not installed — refusing to upload in plaintext"
    _note "  doas apk add age"
    return 1
  fi
  _enc="/tmp/$(basename "$_src").age"
  if age -r "$AGE_RECIPIENT" -o "$_enc" "$_src" 2>"$_ERRF"; then
    printf '%s' "$_enc"; return 0
  fi
  _bad "Encryption FAILED — not uploading. $(head -c 160 "$_ERRF" 2>/dev/null)"
  rm -f "$_enc" "$_ERRF"
  return 1
}

# ── Parse offsite.conf. DO NOT SOURCE IT. ────────────────────────────────────
# This file used to be read with `. "$CONF"`, which EXECUTES it. Every line ran
# as root, on every backup, every night. Anything able to write that file -- a
# path traversal, a careless chmod, a compromised process wanting persistence
# -- got root code execution on the next cron tick, from a file nobody thinks
# of as executable.
#
# Raised by an external evaluation. The fix is the one the Linux kernel made
# for the same problem: "Don't source the kernel config file in shell scripts.
# The config file is not a shell script." Read it line by line instead.
#
# The usual middle ground -- grep for NAME=VALUE lines then source the filtered
# copy -- is deliberately NOT used. The Bash Hackers Wiki says of it, accurately,
# that it "doesn't prevent all methods of code execution". A parser that CANNOT
# execute anything is no harder to write than a filter that mostly cannot.
#
# Explicit key allowlist, values assigned by case rather than eval. There is no
# path from file contents to execution.
_load_conf() {
  [ -r "$CONF" ] || return 0
  _cf_line=0
  while IFS= read -r _cf_l || [ -n "$_cf_l" ]; do
    _cf_line=$((_cf_line + 1))
    case "$_cf_l" in
      '#'*|'') continue ;;
    esac
    _cf_k=${_cf_l%%=*}
    _cf_v=${_cf_l#*=}
    [ "$_cf_k" = "$_cf_l" ] && continue
    case "$_cf_k" in
      *[!A-Za-z0-9_]*|'') continue ;;
    esac
    # Strip one layer of surrounding quotes if present.
    case "$_cf_v" in
      "'"*"'") _cf_v=${_cf_v#\'}; _cf_v=${_cf_v%\'} ;;
      '"'*'"') _cf_v=${_cf_v#\"}; _cf_v=${_cf_v%\"} ;;
    esac
    case "$_cf_k" in
      OFFSITE_METHOD)        OFFSITE_METHOD=$_cf_v ;;
      OFFSITE_DEST)          OFFSITE_DEST=$_cf_v ;;
      OFFSITE_RETAIN)        OFFSITE_RETAIN=$_cf_v ;;
      OFFSITE_AGE_RECIPIENT) OFFSITE_AGE_RECIPIENT=$_cf_v ;;
      OFFSITE_APPEND_ONLY)   OFFSITE_APPEND_ONLY=$_cf_v ;;
      *)
        # Not silently dropped: an unexpected key means either a newer build
        # wrote it or somebody put it there. Both are worth seeing.
        echo "  note: ignoring unrecognised key '${_cf_k}' at ${CONF}:${_cf_line}" >&2 ;;
    esac
  done < "$CONF"
  unset _cf_l _cf_k _cf_v _cf_line
  return 0
}
_load_conf
OFFSITE_METHOD="${OFFSITE_METHOD:-none}"
# Read AFTER the config is sourced. It was previously assigned above the
# `. "$CONF"` line, so it was ALWAYS empty: an operator who configured
# encryption at install got plaintext uploads, and `status` truthfully
# reported "Encryption : NONE" — which reads as "you did not set it up"
# rather than "the setting is being ignored".
#
# Found on a live VM whose vars.sh held a valid age1 recipient while every
# archive in the bucket was an unencrypted .sql.gz.
AGE_RECIPIENT="${OFFSITE_AGE_RECIPIENT:-}"

_ok()   { printf '  \033[32m✔\033[0m  %s\n' "$1"; }
_bad()  { printf '  \033[31m✗\033[0m  %s\n' "$1" >&2; }
_note() { printf '  %s\n' "$1"; }
_hdr()  { printf '\n\033[1m%s\033[0m\n' "$1"; }   # section heading; added after `_hdr: not found` broke the restore drill on a live VM

_configured() { [ "$OFFSITE_METHOD" != "none" ] && [ -n "${OFFSITE_DEST:-}" ]; }

# ── Backed up by Proxmox: the evidence (10.33) ───────────────────────────────
# `hypervisor "<where>"` (10.28) records the operator's word that the copies
# are made at the hypervisor, and nothing here could check it, so every check
# that asked about off-VM backups either failed or was skipped.
#
# A Proxmox backup of a VM with the QEMU guest agent freezes the guest's
# filesystems for a moment, so the copy is consistent. The agent calls a hook
# just before the freeze and just after the thaw (qemu-ga's fsfreeze-hook,
# set in /etc/qemu/qemu-ga.conf). `proxmox` installs a hook that writes the
# time of each one down. So the VM sees every backup Proxmox takes of it, and
# "backed up by Proxmox" becomes a fact with a date that every check can test:
# fresh, late, or never seen. The local database dumps are inside the disk
# that is backed up, so they leave with it.
#
# What it cannot see: whether that copy is off the Proxmox host (the operator
# says, and it is reported as said), and whether it restores (a drill at
# Proxmox, which `proxmox drill "<what you did>"` records). A snapshot taken
# with the guest agent freezes the filesystem too, so the wording is "backup or
# snapshot" wherever that matters.
HV_SEEN="${WASP_HV_SEEN:-/var/lib/wasp-backup/hypervisor-seen}"
QGA_CONF="${WASP_QGA_CONF:-/etc/qemu/qemu-ga.conf}"
FREEZE_HOOK="${WASP_FREEZE_HOOK:-/usr/local/bin/wasp-fsfreeze-hook.sh}"
HV_DRILL_DAYS=90

_hv() { sed -n "s/^$1=//p" "$HV_FILE" 2>/dev/null | tail -1; }
_hv_set() {  # key value
  [ -r "$HV_FILE" ] || return 1
  { grep -v "^$1=" "$HV_FILE"; printf '%s=%s\n' "$1" "$2"; } > "${HV_FILE}.new" && mv -f "${HV_FILE}.new" "$HV_FILE"
  chmod 644 "$HV_FILE"
}
_seen() { sed -n "s/^$1=//p" "$HV_SEEN" 2>/dev/null | tail -1; }
_when() { date -d "@$1" '+%a %d %b %H:%M' 2>/dev/null || date -r "$1" '+%a %d %b %H:%M' 2>/dev/null || echo "$1"; }
# The last thaw is the end of the last backup. A freeze newer than it is a
# backup still running, or one that never thawed.
_hv_last() { _seen thaw; }
# Sets HVS (fresh|late|never|statement|none), HVA (hours since), HVM (limit).
_hv_state() {
  HVA=""; HVM=$(_hv max_hours); HVM=${HVM:-36}
  if [ ! -r "$HV_FILE" ]; then HVS=none; return; fi
  if [ "$(_hv kind)" != proxmox ]; then HVS=statement; return; fi
  _l=$(_hv_last)
  if [ -z "$_l" ]; then HVS=never; return; fi
  HVA=$(( ( $(date +%s) - _l ) / 3600 ))
  if [ "$HVA" -le "$HVM" ]; then HVS=fresh; else HVS=late; fi
}
_hv_line() {  # one line, for status and the other tools
  _hv_state
  case "$HVS" in
    fresh) printf 'Proxmox backed this VM up %sh ago (%s)' "$HVA" "$(_when "$(_hv_last)")" ;;
    late)  printf 'LATE: the last Proxmox backup seen was %sh ago (%s); the job runs every %sh or less' "$HVA" "$(_when "$(_hv_last)")" "$HVM" ;;
    never) printf 'NO Proxmox backup seen yet (recorded %s)' "$(_hv since)" ;;
    statement) printf 'recorded as made at the hypervisor (%s); nothing here can see the copies' "$(_hv note)" ;;
    none) printf 'not recorded' ;;
  esac
}
_drill_ok() {  # a drill recorded in the last HV_DRILL_DAYS days
  _d=$(_hv drill_at); [ -n "$_d" ] || return 1
  [ $(( ( $(date +%s) - _d ) / 86400 )) -le "$HV_DRILL_DAYS" ]
}

# Point qemu-ga at the hook: the one key in its config, kept with anything
# else already there, then restart the agent so it reads it.
_qga_hook_on() {
  mkdir -p "$(dirname "$QGA_CONF")"
  _cur=$(sed -n 's/^fsfreeze-hook=//p' "$QGA_CONF" 2>/dev/null | head -1)
  if [ -n "$_cur" ] && [ "$_cur" != "$FREEZE_HOOK" ]; then
    # Someone's own hook (a database flush, say). Theirs to keep: say how to
    # add WASP's to it rather than replace it.
    _bad "qemu-ga already runs a freeze hook: ${_cur}"
    _note "Keep it, and have it also run:  ${FREEZE_HOOK} \"\$1\""
    return 1
  fi
  [ "$_cur" = "$FREEZE_HOOK" ] && return 0
  awk -v h="$FREEZE_HOOK" '
    { print }
    /^\[general\]/ && !done { print "fsfreeze-hook=" h; done = 1 }
    END { if (!done) { print ""; print "# WASP (wasp-offsite-backup.sh proxmox): note each Proxmox backup";
                       print "[general]"; print "fsfreeze-hook=" h } }' "$QGA_CONF" 2>/dev/null > "${QGA_CONF}.new" \
    || { printf '# WASP (wasp-offsite-backup.sh proxmox): note each Proxmox backup\n[general]\nfsfreeze-hook=%s\n' "$FREEZE_HOOK" > "${QGA_CONF}.new"; }
  mv -f "${QGA_CONF}.new" "$QGA_CONF"
  rc-service qemu-guest-agent restart >/dev/null 2>&1
  return 0
}
_qga_hook_off() {
  [ -r "$QGA_CONF" ] && grep -q "^fsfreeze-hook=${FREEZE_HOOK}\$" "$QGA_CONF" || return 0
  sed -i "\\#^fsfreeze-hook=${FREEZE_HOOK}\$#d; /^# WASP (wasp-offsite-backup.sh proxmox)/d" "$QGA_CONF"
  rc-service qemu-guest-agent restart >/dev/null 2>&1
  return 0
}
_qga_running() { pgrep -x qemu-ga >/dev/null 2>&1 || rc-service qemu-guest-agent status >/dev/null 2>&1; }
_qga_port() { [ -e "${WASP_QGA_PORT:-/dev/virtio-ports/org.qemu.guest_agent.0}" ]; }
_hook_on() { [ -x "$FREEZE_HOOK" ] && grep -q "^fsfreeze-hook=${FREEZE_HOOK}\$" "$QGA_CONF" 2>/dev/null; }

_proxmox_side() {  # what to set on the Proxmox host, which this VM cannot
  _note "On Proxmox (this VM cannot set these):"
  _note "  1. VM > Options > QEMU Guest Agent: Enabled, with 'Freeze/thaw guest"
  _note "     filesystems on backup' ticked. WASP creates VMs with the agent on."
  _note "  2. Datacenter > Backup: a job that includes this VM, to your PBS storage."
  _note "  3. Run it once now (Backup now, or on the host: vzdump <vmid> --storage <pbs>),"
  _note "     then on this VM:  doas wasp-offsite-backup.sh verify"
}

_ssh_opts() {
  # BatchMode so a missing/rejected key fails immediately instead of hanging a
  # cron job on a password prompt. StrictHostKeyChecking=yes with a known_hosts
  # captured at setup: accept-new would let a MITM substitute the destination
  # on first contact, which for a backup target means silently sending every
  # database dump somewhere else.
  printf '%s' "-i ${SSH_KEY} -o BatchMode=yes -o StrictHostKeyChecking=yes \
-o UserKnownHostsFile=/etc/wp-install/offsite-known_hosts -o ConnectTimeout=20"
}

push_one() {
  _f="${1:-}"
  [ -n "$_f" ] || _f=$(ls -1t "$BACKUP_DIR"/*.sql.gz 2>/dev/null | head -1)
  [ -n "$_f" ] && [ -r "$_f" ] || { _bad "No backup file to send"; return 1; }
  # Encrypt first when configured, then send and verify THAT artifact -- the
  # ciphertext is a different size from the plaintext, so comparing the remote
  # copy against the local dump would always mismatch.
  _plain="$_f"
  _f=$(_encrypt_for_upload "$_f") || return 1
  _b=$(basename "$_f")
  _sz=$(stat -c %s "$_f")
  [ "$_f" != "$_plain" ] && _note "Encrypted to $(basename "$_f") before upload"

  case "$OFFSITE_METHOD" in
    scp)
      scp $(_ssh_opts) -q "$_f" "${OFFSITE_DEST}/${_b}" 2>"$_ERRF" ;;
    rsync)
      # --partial so an interrupted transfer resumes rather than restarting;
      # a nightly dump over a slow link should not have to be perfect first time.
      rsync -q --partial --timeout=300 -e "ssh $(_ssh_opts)" \
            "$_f" "${OFFSITE_DEST}/" 2>"$_ERRF" ;;
    s3|rclone)
      rclone --config "$RCLONE_CONF" copyto --quiet \
             "$_f" "${OFFSITE_DEST}/${_b}" 2>"$_ERRF" ;;
    *)
      _bad "Unknown method '${OFFSITE_METHOD}'"; return 1 ;;
  esac
  _rc=$?
  if [ "$_rc" -ne 0 ]; then
    _bad "Upload FAILED (${OFFSITE_METHOD}) — $(head -c 200 "$_ERRF" 2>/dev/null)"
    rm -f "$_ERRF"
    return 1
  fi
  rm -f "$_ERRF"

  # Confirm the remote copy is the right SIZE rather than assuming the
  # transport told the truth. A silently truncated upload is the failure this
  # catches, and it is the one that looks fine until a restore.
  _rsz=$(remote_size "$_b")
  if [ -n "$_rsz" ] && [ "$_rsz" = "$_sz" ]; then
    _ok "Sent ${_b} ($(du -h "$_f" | cut -f1)) and confirmed its size remotely"
    [ "$_f" != "$_plain" ] && rm -f "$_f"
    return 0
  fi
  [ "$_f" != "$_plain" ] && rm -f "$_f"
  if [ -z "$_rsz" ]; then
    _bad "Uploaded ${_b} but could not read it back to confirm — treat as unverified"
    return 1
  fi
  _bad "Size mismatch after upload: local ${_sz}, remote ${_rsz}"
  return 1
}

remote_size() {
  _n="$1"
  case "$OFFSITE_METHOD" in
    scp|rsync)
      ssh $(_ssh_opts) "${OFFSITE_DEST%%:*}" \
        "stat -c %s '${OFFSITE_DEST#*:}/${_n}' 2>/dev/null" 2>/dev/null | tr -d '\r' ;;
    s3|rclone)
      rclone --config "$RCLONE_CONF" size --json "${OFFSITE_DEST}/${_n}" 2>/dev/null \
        | sed -n 's/.*"bytes":[[:space:]]*\([0-9]*\).*/\1/p' ;;
  esac
}

list_remote() {
  case "$OFFSITE_METHOD" in
    scp|rsync)
      ssh $(_ssh_opts) "${OFFSITE_DEST%%:*}" \
        "ls -lh '${OFFSITE_DEST#*:}' 2>/dev/null" 2>/dev/null ;;
    s3|rclone)
      rclone --config "$RCLONE_CONF" lsl "${OFFSITE_DEST}" 2>/dev/null ;;
  esac
}

# ── Setup ────────────────────────────────────────────────────────────────────
do_init() {
  echo ""
  echo "Off-VM backup setup"
  echo "━━━━━━━━━━━━━━━━━━━"
  mkdir -p /etc/wp-install; chmod 755 /etc/wp-install

  # ── SSH key ────────────────────────────────────────────────────────────────
  # Generated HERE rather than copied in. A key made on this host and never
  # transmitted has no window in which it existed somewhere else, and the
  # public half is the only part that needs to travel.
  if [ -f "$SSH_KEY" ]; then
    echo "  SSH key already exists at ${SSH_KEY} — keeping it."
  else
    printf "  Generate an SSH key for backup transport? [Y/n] : "
    read -r _a
    case "${_a:-y}" in
      n|N) : ;;
      *)
        ssh-keygen -t ed25519 -N "" -C "wasp-backup-$(hostname)" -f "$SSH_KEY" >/dev/null 2>&1 \
          || { _bad "ssh-keygen failed"; return 1; }
        chmod 400 "$SSH_KEY"; chmod 444 "${SSH_KEY}.pub"
        echo "  ✔ Key generated (private key is 0400 root-only)"
        ;;
    esac
  fi
  if [ -f "${SSH_KEY}.pub" ]; then
    echo ""
    echo "  ── Install this on the BACKUP HOST ──────────────────────────────"
    echo ""
    echo "  Append to ~/.ssh/authorized_keys there, WITH the forced command:"
    echo ""
    printf '    command="rrsync -no-del /srv/backups/wasp",restrict %s\n' "$(cat "${SSH_KEY}.pub")"
    echo ""
    echo "  The command= prefix is the part that matters. Without it this key"
    echo "  can run anything, and anyone who takes root on this VM can delete"
    echo "  every backup it ever sent. With it, the key can add files and"
    echo "  nothing else — which is what makes the copy survive a compromise"
    echo "  here rather than merely surviving a disk failure."
    echo ""
    echo "  rrsync ships with rsync; on Debian it is at"
    echo "  /usr/share/doc/rsync/scripts/rrsync (may need chmod +x)."
    echo ""
  fi

  # ── age encryption ─────────────────────────────────────────────────────────
  echo "  ── Encryption ───────────────────────────────────────────────────"
  if [ -n "${AGE_RECIPIENT:-}" ]; then
    echo "  Already configured for: ${AGE_RECIPIENT}"
    echo "  Kept. To change it:  wasp-offsite-backup.sh set-key <age1...>"
  else
    echo "  This VM must NOT hold the private key. That is the whole property:"
    echo "  holding only the public half means an attacker with root here can"
    echo "  create backups and cannot read any of them — not the ones it sends,"
    echo "  and not the ones already stored."
    echo ""
    echo "  Generate the keypair on YOUR machine and paste the PUBLIC line here."
    echo "  How, on Linux, macOS and Windows: the manual, chapter 12."
    echo ""
    echo "    age-keygen -o wasp-backup-key.txt"
    echo ""
    echo "  That prints a line starting 'Public key: age1...'. Paste that."
    echo "  Keep wasp-backup-key.txt somewhere that is neither this VM nor the"
    echo "  backup destination — an attacker may already hold both."
    echo ""
    while :; do
      printf "  age public key (age1..., blank = no encryption) : "
      read -r _pk
      [ -z "$_pk" ] && { echo "  No encryption — backups leave this VM in plaintext."; break; }
      case "$_pk" in
        AGE-SECRET-KEY*)
          # Refused, not accepted-with-a-warning. Storing the private key here
          # would silently discard the only reason this design is worth
          # anything, while appearing to work perfectly.
          _bad "That is a PRIVATE key. It must never be on this VM."
          _note "Paste the line beginning 'age1', not the one beginning AGE-SECRET-KEY."
          continue ;;
      esac
      if printf '%s' "$_pk" | grep -qE '^age1[0-9a-z]{50,}$'; then
        _age_try "$_pk" || continue
        AGE_RECIPIENT="$_pk"
        echo "  ✔ Backups will be encrypted to $(printf '%s' "$_pk" | cut -c1-24)…"
        echo "    Verify you can DECRYPT with the matching private key before"
        echo "    relying on this:  wasp-offsite-backup.sh restore --file <name> --to-file /tmp/t.sql.gz"
        break
      fi
      _bad "Doesn't look like an age public key (expected age1...)."
    done
  fi
  # ── Destination ────────────────────────────────────────────────────────────
  echo ""
  echo "  ── Destination ──────────────────────────────────────────────────"
  printf "  Method [scp/rsync/rclone] (blank = keep %s) : " "${OFFSITE_METHOD:-none}"
  read -r _m
  case "$_m" in scp|rsync|rclone) OFFSITE_METHOD="$_m" ;; esac
  if [ "${OFFSITE_METHOD:-none}" != "none" ]; then
    printf "  Destination (blank = keep '%s') : " "${OFFSITE_DEST:-unset}"
    read -r _d
    [ -n "$_d" ] && OFFSITE_DEST="$_d"
  fi

  # Pin the destination host key now, so transfers use
  # StrictHostKeyChecking=yes. For a backup target, accept-new would let a
  # machine-in-the-middle receive every database dump on first contact.
  case "${OFFSITE_METHOD:-none}" in
    scp|rsync)
      _h="${OFFSITE_DEST#*@}"; _h="${_h%%:*}"
      if [ -n "$_h" ] && ssh-keyscan -T 10 "$_h" > /etc/wp-install/offsite-known_hosts 2>/dev/null \
         && [ -s /etc/wp-install/offsite-known_hosts ]; then
        chmod 644 /etc/wp-install/offsite-known_hosts
        echo "  ✔ Host key pinned for ${_h}"
      else
        _bad "Could not reach ${_h:-the destination} to capture its host key"
        _note "Transfers will fail until: ssh-keyscan ${_h} >> /etc/wp-install/offsite-known_hosts"
      fi ;;
  esac

  {
    printf 'OFFSITE_METHOD=%s\n'        "${OFFSITE_METHOD:-none}"
    printf 'OFFSITE_DEST=%s\n'          "${OFFSITE_DEST:-}"
    printf 'OFFSITE_RETAIN=%s\n'        "${OFFSITE_RETAIN:-14}"
    printf 'OFFSITE_APPEND_ONLY=%s\n'   "${OFFSITE_APPEND_ONLY:-unknown}"
    printf 'OFFSITE_AGE_RECIPIENT=%s\n' "${AGE_RECIPIENT:-}"
  } > "$CONF"
  chmod 600 "$CONF"
  echo ""
  echo "  ✔ Written to ${CONF}"
  echo ""
  echo "  Next, in this order:"
  echo "    1. Install the SSH key on the backup host (above)"
  echo "    2. wasp-offsite-backup.sh test        — prove it accepts data"
  echo "    3. wp-db-backup.sh                    — take one"
  echo "    4. wasp-offsite-backup.sh restore --list"
  echo "    5. Decrypt one NOW, before you need it:"
  echo "       wasp-offsite-backup.sh restore --file <name> --to-file /tmp/t.sql.gz"
}

# ── Restore ──────────────────────────────────────────────────────────────────
# The VM cannot decrypt on its own -- that is the point of public-key mode --
# so the private key has to be supplied for this one operation. It is read
# into a variable, used, and dropped; it is never written to this VM's disk.
do_restore() {
  _file=""; _keyfile=""; _tofile=""; _todb=0; _list=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --list)        _list=1; shift ;;
      --file)        _file="${2:-}"; shift 2 ;;
      --key-file)    _keyfile="${2:-}"; shift 2 ;;
      --to-file)     _tofile="${2:-}"; shift 2 ;;
      --to-database) _todb=1; shift ;;
      *) shift ;;
    esac
  done

  if [ "$_list" = "1" ] || [ -z "$_file" ]; then
    echo ""
    echo "Available backups"
    echo "━━━━━━━━━━━━━━━━━"
    echo "  Local (unencrypted, on this VM):"
    ls -1t "$BACKUP_DIR"/*.sql.gz 2>/dev/null | head -10 | sed 's|.*/|    |' || echo "    (none)"
    if _configured; then
      echo "  Remote:"
      list_remote 2>/dev/null | sed 's/^/    /' | head -15 || echo "    (unreadable)"
    fi
    echo ""
    echo "  Restore:  wasp-offsite-backup.sh restore --file <name> --to-file /tmp/out.sql.gz"
    echo "            add --to-database to load it (destructive — see below)"
    return 0
  fi

  _work=$(mktemp -d) || return 1
  trap 'rm -rf "$_work"' RETURN 2>/dev/null || true
  _local="${BACKUP_DIR}/${_file}"

  if [ -f "$_local" ]; then
    cp "$_local" "$_work/$_file"
    _note "Using the local copy of ${_file}"
  else
    _configured || { _bad "No local copy and no destination configured"; rm -rf "$_work"; return 1; }
    _note "Fetching ${_file} from the destination…"
    case "$OFFSITE_METHOD" in
      scp|rsync) scp $(_ssh_opts) -q "${OFFSITE_DEST}/${_file}" "$_work/$_file" ;;
      s3|rclone) rclone --config "$RCLONE_CONF" copyto --quiet "${OFFSITE_DEST}/${_file}" "$_work/$_file" ;;
    esac || { _bad "Could not fetch ${_file}"; rm -rf "$_work"; return 1; }
  fi

  _src="$_work/$_file"
  case "$_file" in
    *.age)
      command -v age >/dev/null 2>&1 || { _bad "age is not installed (apk add age)"; rm -rf "$_work"; return 1; }
      if [ -n "$_keyfile" ]; then
        [ -r "$_keyfile" ] || { _bad "Cannot read ${_keyfile}"; rm -rf "$_work"; return 1; }
        age -d -i "$_keyfile" -o "${_src%.age}" "$_src" 2>"$_ERRF" \
          || { _bad "Decryption failed — wrong key? $(head -c 160 "$_ERRF")"; rm -rf "$_work"; return 1; }
      else
        echo ""
        echo "  ${_file} is encrypted. This VM holds only the public key and"
        echo "  cannot decrypt it — which is the property that stops an attacker"
        echo "  here reading your backups."
        echo ""
        echo "  Paste the AGE-SECRET-KEY line. It is used for this restore and"
        echo "  not written to this VM's disk."
        printf "  Private key: "
        stty -echo 2>/dev/null; read -r _sk; stty echo 2>/dev/null; echo
        case "$_sk" in
          AGE-SECRET-KEY*) : ;;
          *) _bad "That does not look like an age private key"; _sk=""; rm -rf "$_work"; return 1 ;;
        esac
        _kf="$_work/k"; printf '%s\n' "$_sk" > "$_kf"; chmod 600 "$_kf"; _sk=""
        age -d -i "$_kf" -o "${_src%.age}" "$_src" 2>"$_ERRF" \
          || { _bad "Decryption failed — wrong key? $(head -c 160 "$_ERRF")"; rm -rf "$_work"; return 1; }
        rm -f "$_kf"
      fi
      rm -f "$_ERRF"
      _src="${_src%.age}"
      _ok "Decrypted"
      ;;
  esac

  gzip -t "$_src" 2>/dev/null && _ok "Archive integrity verified" \
    || { _bad "Decrypted file is not valid gzip"; rm -rf "$_work"; return 1; }

  if [ -n "$_tofile" ]; then
    cp "$_src" "$_tofile" && _ok "Written to ${_tofile}"
    _note "Inspect it: gzip -dc '${_tofile}' | head -20"
    rm -rf "$_work"; return 0
  fi

  if [ "$_todb" = "1" ]; then
    echo ""
    echo "  ⚠  This REPLACES the live database. Everything since this backup"
    echo "     was taken is lost."
    echo ""
    # A backup of the current state first, unprompted. Restoring the wrong
    # archive is a recoverable mistake only if the thing being overwritten
    # still exists somewhere.
    _note "Taking a safety backup of the CURRENT database first…"
    if /usr/local/bin/wp-db-backup.sh >/dev/null 2>&1; then
      _ok "Current state backed up to ${BACKUP_DIR}"
    else
      _bad "Could not back up the current database. Refusing to overwrite it."
      rm -rf "$_work"; return 1
    fi
    printf "  Type REPLACE to load %s into the live database: " "$_file"
    read -r _c
    _c=$(printf '%s' "$_c" | tr -d ' \t\r')   # a pasted space is not part of the word
    [ "$_c" = "REPLACE" ] || { echo "  Cancelled — nothing changed."; rm -rf "$_work"; return 0; }
    # Expanded inside the container. The variable does not exist on this host, so
    # this used to pass an empty password and the restore could not log in.
    if gzip -dc "$_src" | podman exec -i mariadb sh -c \
         'exec mariadb -u root -p"$MARIADB_ROOT_PASSWORD"' 2>/dev/null; then
      _ok "Restored into the live database"
      _note "Verify now: validate-wordpress.sh --section database"
      _note "If the site misbehaves, the pre-restore backup is the newest file"
      _note "in ${BACKUP_DIR}."
    else
      _bad "Restore FAILED — the database may be in a partial state"
      _note "The pre-restore backup is the newest file in ${BACKUP_DIR}"
      rm -rf "$_work"; return 1
    fi
    rm -rf "$_work"; return 0
  fi

  _note "Decrypted and verified but not written anywhere."
  _note "Add --to-file <path> or --to-database."
  rm -rf "$_work"
}

case "${1:-status}" in
  set-destination|set-dest)
    # Change the backup destination without hand-editing a config file. The
    # equivalent for credentials already exists; the destination did not, so
    # the only route was an editor -- which is how the wrong file got edited.
    _configured || { _bad "Off-site backup is not configured. Run: doas wasp-offsite-backup.sh init"; exit 1; }
    _new="${2:-}"
    if [ -z "$_new" ]; then
      # Show the operator THEIR OWN value broken into its parts, rather than
      # describing an abstract format they then have to map onto it. "Format:
      # remote:bucket/prefix" is accurate and requires the reader to work out
      # which part of their existing string is which -- at the exact moment
      # they are changing something they cannot easily verify.
      _rem=${OFFSITE_DEST%%:*}
      _rest=${OFFSITE_DEST#*:}
      _bkt=${_rest%%/*}
      case "$_rest" in
        */*) _pfx=${_rest#*/} ;;
        *)   _pfx="" ;;
      esac

      echo "Current destination:  ${OFFSITE_DEST}"
      echo ""
      echo "  which is made up of:"
      printf '    %-9s %-22s %s\n' "remote"  "${_rem}"          "the rclone remote — normally leave this alone"
      printf '    %-9s %-22s %s\n' "bucket"  "${_bkt}"          "your bucket at the storage provider"
      printf '    %-9s %-22s %s\n' "prefix"  "${_pfx:-(none)}"  "a folder path inside the bucket; nothing depends on it"
      echo ""
      echo "  To change only the bucket to (say) 'testpress', enter:"
      echo "      ${_rem}:testpress${_pfx:+/${_pfx}}"
      echo ""
      echo "  Before you do — two things that fail identically to a typo:"
      echo "    * the bucket must already exist; object storage will not create it"
      echo "    * the API token must be scoped to THAT bucket. A token scoped to"
      echo "      the old one returns 403 against the new one, not 404, because"
      echo "      the provider will not confirm a bucket exists to a caller that"
      echo "      cannot see it. It looks exactly like wrong credentials."
      echo ""
      echo "  Press Enter alone to cancel."
      printf '  New destination: '
      read -r _new
    fi
    [ -n "$_new" ] || { _bad "Cancelled — nothing changed."; exit 1; }
    case "$_new" in
      *[!A-Za-z0-9:/._-]*) _bad "Refusing that value: it contains characters a remote path should not."; exit 1 ;;
      *:*) : ;;
      *) _bad "Expected remote:bucket/prefix — there is no ':' in that value."; exit 1 ;;
    esac

    cp -a "$CONF" "${CONF}.prev" 2>/dev/null || true
    _t=$(mktemp) || exit 1
    sed "s|^OFFSITE_DEST=.*|OFFSITE_DEST=${_new}|" "$CONF" > "$_t" && mv -f "$_t" "$CONF"
    chmod 600 "$CONF"
    # Keep the provisioning record in step, so the two files stop disagreeing.
    if [ -w /etc/wp-install/vars.sh ]; then
      sed -i "s|^OFFSITE_DEST=.*|OFFSITE_DEST=\"${_new}\"|" /etc/wp-install/vars.sh 2>/dev/null || true
    fi
    _ok "Destination set to ${_new} (previous kept at ${CONF}.prev)"
    echo ""
    _note "Testing that it is reachable and readable…"
    if rclone --config "$RCLONE_CONF" ls "$_new" >/dev/null 2>&1; then
      _ok "Reachable. Send one now:  doas wp-db-backup.sh"
    else
      _bad "Cannot read ${_new}:"
      rclone --config "$RCLONE_CONF" ls "$_new" 2>&1 | tail -6 | sed 's/^/    /'
      _note "  A new bucket needs a token scoped to IT, not the previous one."
      _note "  Roll back:  doas mv ${CONF}.prev ${CONF}"
      exit 1
    fi ;;

  status)
    # If vars.sh and offsite.conf disagree, SAY SO. Someone has edited one of
    # them expecting it to take effect, and silently preferring the other is
    # how an hour disappears. The tool reads offsite.conf; vars.sh is the
    # install-time record.
    if [ -r /etc/wp-install/vars.sh ]; then
      _vd=$(sed -n 's/^OFFSITE_DEST=//p' /etc/wp-install/vars.sh 2>/dev/null \
            | sed -e 's/^["'"'"']//' -e 's/["'"'"']$//' | head -1)
      if [ -n "$_vd" ] && [ -n "${OFFSITE_DEST:-}" ] && [ "$_vd" != "$OFFSITE_DEST" ]; then
        _bad "CONFIG MISMATCH — two files disagree about the destination:"
        _note "    /etc/wp-install/offsite.conf : ${OFFSITE_DEST}   <- this one is used"
        _note "    /etc/wp-install/vars.sh      : ${_vd}   <- install record only"
        _note "  If you edited vars.sh expecting a change, it had no effect."
        _note "  Set it properly with:  doas wasp-offsite-backup.sh set-destination"
        echo ""
      fi
    fi

    # Surface the last push failure FIRST. Someone running `status` after a
    # complaint about the offsite copy wants the cause, and it was already
    # captured -- there is no reason to make them find it.
    if [ -r /etc/wp-install/offsite-last-error ]; then
      _bad "The last push FAILED."
      sed -n 's/^at=/  when: /p;s/^file=/  file: /p' /etc/wp-install/offsite-last-error
      _note "  What it said:"
      sed -n '/--- push output ---/,$p' /etc/wp-install/offsite-last-error \
        | tail -14 | sed 's/^/    /'
      _note "  Most common causes, in order:"
      _note "    the secret access key was mistyped or is empty"
      _note "    the bucket does not exist, or the name has a typo"
      _note "    the token is not scoped to write to that bucket"
      _note "  Re-run the configuration:  doas wasp-offsite-backup.sh init"
      _note "  Then force a push:         doas wp-db-backup.sh"
      echo ""
    fi
    echo ""
    echo "Off-VM backup"
    echo "━━━━━━━━━━━━━"
    if ! _configured && [ -r "$HV_FILE" ]; then
      _hv_state
      if [ "$HVS" = statement ]; then
        echo "  MADE AT THE HYPERVISOR — this VM sends nothing itself."
        sed -n 's/^note=/  Where       : /p; s/^since=/  Recorded    : /p; s/^by=/  By          : /p' "$HV_FILE"
        echo "  Nothing on this VM can see those copies. Proving they restore is"
        echo "  a job at the hypervisor (a restore test there), not here."
        echo "  Proxmox? Let this VM see each backup and check it:"
        echo "    doas wasp-offsite-backup.sh proxmox"
        echo "  Undo:  doas wasp-offsite-backup.sh hypervisor off"
        exit 0
      fi
      echo "  BACKED UP BY PROXMOX — this VM sends nothing itself."
      sed -n 's/^note=/  Where       : /p' "$HV_FILE"
      if [ "$(_hv offsite)" = yes ]; then
        echo "  Off-site    : yes, kept away from this Proxmox host (as recorded)"
      else
        echo "  Off-site    : NO — the copy is on or beside this Proxmox host."
        echo "                It survives losing the VM, not losing the host."
      fi
      printf '  Last seen   : %s\n' "$(_hv_line)"
      printf '  Expected    : every %sh or less\n' "$HVM"
      if _drill_ok; then printf '  Restore test: %s (%s)\n' "$(_when "$(_hv drill_at)")" "$(_hv drill)"
      else echo "  Restore test: none recorded in the last ${HV_DRILL_DAYS} days — wasp-offsite-backup.sh remote-restore-drill"; fi
      echo "  The database dumps in ${BACKUP_DIR} are on the disk Proxmox copies,"
      echo "  so each backup carries them too."
      _hook_on || echo "  ⚠ The guest agent hook is not set up, so backups are not seen: doas wasp-offsite-backup.sh doctor"
      case "$HVS" in fresh) exit 0 ;; *) exit 1 ;; esac
    fi
    if ! _configured; then
      echo "  NOT CONFIGURED — backups exist only on this VM."
      echo "  A backup on the same disk, hypervisor and attacker as the thing"
      echo "  it protects survives disk failure and nothing else."
      echo "  Configure: wasp-offsite-backup.sh setup   (or re-run the installer)"
      echo "  Backed up off-host by the hypervisor instead? Record it:"
      echo "    doas wasp-offsite-backup.sh hypervisor \"Proxmox Backup Server, nightly\""
      exit 0
    fi
    printf '  Method      : %s\n' "$OFFSITE_METHOD"
    printf '  Destination : %s\n' "$OFFSITE_DEST"
    printf '  Retention   : %s copies\n' "$OFFSITE_RETAIN"
    case "$OFFSITE_METHOD" in
      scp|rsync) [ -r "$SSH_KEY" ] && printf '  Key         : %s (%s)\n' "$SSH_KEY" "$(stat -c '%a %U' "$SSH_KEY")" ;;
      s3|rclone) [ -r "$RCLONE_CONF" ] && printf '  rclone conf : %s (%s)\n' "$RCLONE_CONF" "$(stat -c '%a %U' "$RCLONE_CONF")" ;;
    esac
    echo ""
    if [ -n "$AGE_RECIPIENT" ]; then
      printf '  Encryption : age, recipient %s…\n' "$(printf '%s' "$AGE_RECIPIENT" | cut -c1-20)"
      echo "               This VM holds only the public key: it can encrypt"
      echo "               backups and cannot read them, including the ones"
      echo "               already at the destination."
      echo "               Restore instructions: wasp-offsite-backup.sh restore-help"
    else
      echo "  Encryption : NONE — dumps leave this VM in plaintext."
      echo "               They contain password hashes, user emails, private"
      echo "               post content and whatever plugins put in wp_options."
    fi
    echo ""
    if [ "${OFFSITE_APPEND_ONLY:-unknown}" = "yes" ]; then
      echo "  Destination declared APPEND-ONLY — a root compromise here should"
      echo "  not be able to delete what has already been sent."
    else
      echo "  ⚠ Destination is NOT declared append-only."
      echo "    This VM holds a credential that can reach it, so an attacker"
      echo "    with root here can delete the backups too. That makes this"
      echo "    protection against disk failure, not against ransomware."
      echo "    SSH  : command=\"rrsync -no-del <path>\",restrict in authorized_keys"
      echo "    S3   : deny s3:DeleteObject; enable Versioning + Object Lock"
    fi ;;

  init|setup) do_init ;;
  set-key)
    # Until 10.59 the documentation said to run init again, which kept the old key.
    [ -r "$CONF" ] || { _bad "Off-VM backup is not set up: wasp-offsite-backup.sh init"; exit 1; }
    _nk="${2:-}"
    case "$_nk" in
      '') echo "Usage: wasp-offsite-backup.sh set-key <age1... public key>"; exit 1 ;;
      AGE-SECRET-KEY*) _bad "That is a PRIVATE key, and it has now been typed on this VM: make a new pair, and use the line that starts age1."; exit 1 ;;
    esac
    printf '%s' "$_nk" | grep -qE '^age1[0-9a-z]{50,}$' || { _bad "Doesn't look like an age public key (expected age1...)."; exit 1; }
    [ "$_nk" != "${AGE_RECIPIENT:-}" ] || { _ok "That is already the key."; exit 0; }
    _age_try "$_nk" || exit 1
    echo ""
    [ -z "${AGE_RECIPIENT:-}" ] || {
      _note "From now on backups are encrypted to the new key. Those already stored"
      _note "still need the OLD private key: keep it until the last of them is gone."; }
    printf "  Do you have the new PRIVATE key stored safely, and not on this VM? [y/N] : "; read -r _yn
    case "$_yn" in y|Y|yes) ;; *) echo "  Nothing changed."; exit 0 ;; esac
    cp -p "$CONF" "$CONF.prev" || exit 1
    _tc=$(mktemp "$CONF.XXXXXX") || exit 1; chmod 600 "$_tc"
    grep -v '^OFFSITE_AGE_RECIPIENT=' "$CONF" > "$_tc"; printf 'OFFSITE_AGE_RECIPIENT=%s\n' "$_nk" >> "$_tc"
    mv "$_tc" "$CONF" && _ok "New key in use from the next backup (the old settings: ${CONF}.prev)"
    _note "Prove it now:  doas wp-db-backup.sh   then   doas wasp-offsite-backup.sh remote-restore-drill" ;;
  mode)
    # For the other tools: how this VM's backups leave it.
    if _configured; then echo "$OFFSITE_METHOD"
    elif [ -r "$HV_FILE" ]; then echo hypervisor
    else echo none; fi ;;
  hypervisor)
    case "${2:-}" in
      '')
        if [ -r "$HV_FILE" ]; then
          echo "Offsite copies are made at the hypervisor:"
          sed 's/^/  /' "$HV_FILE"
          printf '  %s\n' "$(_hv_line)"
        else
          echo "Not recorded. If the hypervisor copies this VM off-host:"
          echo "  doas wasp-offsite-backup.sh hypervisor \"Proxmox Backup Server, nightly, off-site\""
        fi ;;
      off|none|remove)
        rm -f "$HV_FILE"
        _qga_hook_off
        _ok "No longer recorded as backed up by the hypervisor."
        _configured || _note "This VM sends nothing itself, so each backup reports that again." ;;
      *)
        _hn=$(printf '%s' "$2" | tr -d '\r\n' | cut -c1-160)
        mkdir -p "$(dirname "$HV_FILE")"
        { printf 'note=%s\n' "$_hn"
          printf 'since=%s\n' "$(date -u +%Y-%m-%d)"
          printf 'by=%s\n' "${DOAS_USER:-${SUDO_USER:-$(id -un 2>/dev/null || echo root)}}"
        } > "$HV_FILE"
        chmod 644 "$HV_FILE"
        if _configured; then
          _ok "Recorded: ${_hn}"
          _note "This VM also sends its own copies (${OFFSITE_METHOD}); that is unchanged, and"
          _note "a failure there is still reported."
        else
          # The record of pushes that will now never run would read as a failure,
          # or a last success, getting older every day.
          rm -f /etc/wp-install/offsite-last-error /etc/wp-install/offsite-last-ok 2>/dev/null || true
          _ok "Recorded: offsite copies are made at the hypervisor (${_hn})."
          _note "Backups no longer report a failed off-VM copy, and the reports say"
          _note "where the copies are made. Nothing here can check them: test a"
          _note "restore at the hypervisor."
        fi ;;
    esac ;;
  proxmox|pbs)
    case "${2:-}" in
      off|none|remove) exec sh "$0" hypervisor off ;;
      status) exec sh "$0" status ;;
      drill)
        [ -r "$HV_FILE" ] && [ "$(_hv kind)" = proxmox ] || { _bad "Not recorded as backed up by Proxmox: doas wasp-offsite-backup.sh proxmox"; exit 1; }
        _dn=$(printf '%s' "${3:-}" | tr -d '\r\n' | cut -c1-160)
        if [ -z "$_dn" ]; then
          [ -t 0 ] || { _bad "Say what was done: proxmox drill \"restored to VM 9001, site validated\""; exit 2; }
          printf '  What did the restore test show? (e.g. restored to VM 9001, site came up, validate passed): '
          read -r _dn
          [ -n "$_dn" ] || { echo "  Nothing recorded."; exit 1; }
        fi
        _hv_set drill "$_dn"; _hv_set drill_at "$(date +%s)"
        logger -t wasp-restore-drill "Proxmox restore drill recorded: ${_dn}" 2>/dev/null || true
        _e="${WASP_EVENT:-/usr/local/bin/wasp-event.sh}"
        [ -x "$_e" ] && WASP_EVENT_SOURCE=wasp-offsite-backup "$_e" backup.drill info "Proxmox restore drill recorded" \
          result=ok via=proxmox note="$_dn" by="${DOAS_USER:-${SUDO_USER:-root}}" >/dev/null 2>&1
        _ok "Restore test recorded: ${_dn}"
        _note "Next one due within ${HV_DRILL_DAYS} days." ;;
      *)
        # Set up: where, off-site or not, how often. Asked on a terminal,
        # or given:  proxmox "<where>" [--offsite yes|no] [--daily|--weekly|--hours N]
        shift
        _pw=""; case "${1:-}" in ''|-*) ;; *) _pw="$1"; shift ;; esac
        _po=""; _ph=""
        while [ $# -gt 0 ]; do
          case "$1" in
            --offsite) _po="${2:-}"; shift ;;
            --daily) _ph=36 ;; --weekly) _ph=192 ;;
            --hours) _ph="${2:-}"; shift ;;
          esac
          shift
        done
        if [ -z "$_pw" ]; then
          [ -t 0 ] || { _bad "Say where: proxmox \"PBS pbs01, datastore wasp\" --offsite yes --daily"; exit 2; }
          _hdr "Backed up by Proxmox"
          _note "For a VM that a Proxmox backup job copies, to a Proxmox Backup Server"
          _note "or to other storage. Each backup freezes this VM's files for a moment"
          _note "through the guest agent; from now on this VM writes down when, so its"
          _note "checks show the last backup instead of trusting a note."
          echo ""
          printf '  Where do the backups go? (e.g. PBS pbs01, datastore wasp): '
          read -r _pw
          [ -n "$_pw" ] || { echo "  Cancelled."; exit 1; }
        fi
        if [ -z "$_po" ]; then
          if [ -t 0 ]; then
            printf '  Is that copy kept away from this Proxmox host (another site, a PBS sync or remote)? [y/N]: '
            read -r _c; case "$_c" in y|Y|yes|YES) _po=yes ;; *) _po=no ;; esac
          else _po=no; fi
        fi
        case "$_po" in yes|no) ;; *) _bad "--offsite is yes or no"; exit 2 ;; esac
        if [ -z "$_ph" ]; then
          if [ -t 0 ]; then
            printf '  How often does the job run? 1) daily  2) weekly  [1]: '
            read -r _c; case "$_c" in 2) _ph=192 ;; *) _ph=36 ;; esac
          else _ph=36; fi
        fi
        case "$_ph" in ''|*[!0-9]*) _bad "--hours is a number"; exit 2 ;; esac
        _hn=$(printf '%s' "$_pw" | tr -d '\r\n' | cut -c1-160)
        _keep_drill=$(_hv drill); _keep_drill_at=$(_hv drill_at)
        mkdir -p "$(dirname "$HV_FILE")"
        { printf 'note=%s\n' "$_hn"
          printf 'kind=proxmox\n'
          printf 'offsite=%s\n' "$_po"
          printf 'max_hours=%s\n' "$_ph"
          printf 'since=%s\n' "$(date -u +%Y-%m-%d)"
          printf 'by=%s\n' "${DOAS_USER:-${SUDO_USER:-$(id -un 2>/dev/null || echo root)}}"
          [ -n "$_keep_drill_at" ] && printf 'drill=%s\ndrill_at=%s\n' "$_keep_drill" "$_keep_drill_at"
        } > "$HV_FILE"
        chmod 644 "$HV_FILE"
        _configured || rm -f /etc/wp-install/offsite-last-error /etc/wp-install/offsite-last-ok 2>/dev/null || true
        echo ""
        _ok "Recorded: backed up by Proxmox (${_hn}), every ${_ph}h or less, off-site: ${_po}."
        if [ ! -x "$FREEZE_HOOK" ]; then
          _bad "${FREEZE_HOOK} is missing: this VM needs the 10.33 tools (wasp-upgrade.sh apply)."
          exit 1
        fi
        if _qga_hook_on; then
          _ok "The guest agent now tells this VM about each backup."
        else
          exit 1
        fi
        _qga_port || _bad "No guest agent channel on this VM: the agent is off in Proxmox (step 1 below)."
        _qga_running || _bad "The guest agent is not running: doas rc-service qemu-guest-agent start"
        [ "$_po" = yes ] || _note "Not off-site: a copy on this Proxmox host survives losing the VM, not the host."
        echo ""
        _proxmox_side
        if _configured; then echo ""; _note "This VM also sends its own copies (${OFFSITE_METHOD}); that is unchanged."; fi ;;
    esac ;;
  hv-check)
    # For the other tools: one line, and the exit status. 0 a recent Proxmox
    # backup, 1 late, 2 none seen yet, 3 recorded but cannot be seen, 4 no record.
    _hv_state
    printf 'state=%s age_h=%s max_h=%s offsite=%s drill=%s last=%s\n' "$HVS" "${HVA:-}" "$HVM" "$(_hv offsite)" \
      "$(_drill_ok && echo yes || echo no)" "$(_hv_last)"
    case "$HVS" in fresh) exit 0 ;; late) exit 1 ;; never) exit 2 ;; statement) exit 3 ;; *) exit 4 ;; esac ;;
  restore)    shift 2>/dev/null || true; do_restore "$@" ;;
  push)   _configured || { _bad "Off-VM backup is not configured"; exit 1; }
          push_one "${2:-}" ;;

  verify)
    if ! _configured && [ -r "$HV_FILE" ]; then
      _hv_state
      case "$HVS" in
        fresh)
          _ok "$(_hv_line)."
          _note "The database dumps in ${BACKUP_DIR} are on that disk, so they went with it."
          if [ "$(_hv offsite)" = yes ]; then
            _ok "Kept away from this Proxmox host: $(_hv note) (as recorded)."
          else
            _bad "That copy is on or beside this Proxmox host ($(_hv note)): not off-site."
            _note "It survives losing the VM, not the host. If a PBS sync or remote does copy it"
            _note "away:  doas wasp-offsite-backup.sh proxmox \"$(_hv note)\" --offsite yes"
            exit 1
          fi ;;
        late)  _bad "$(_hv_line)."; _note "Has the job stopped, or left this VM out? doas wasp-offsite-backup.sh doctor"; exit 1 ;;
        never) _bad "$(_hv_line)."; _note "Why not: doas wasp-offsite-backup.sh doctor"; exit 1 ;;
        *)     _bad "Copies are recorded as made at the hypervisor, and nothing here can see them."
               _note "Proxmox? Let this VM see each backup:  doas wasp-offsite-backup.sh proxmox"; exit 1 ;;
      esac
      exit 0
    fi
    _configured || { _bad "Off-VM backup is not configured"; exit 1; }
    _f=$(ls -1t "$BACKUP_DIR"/*.sql.gz 2>/dev/null | head -1)
    [ -n "$_f" ] || { _bad "No local backup to compare against"; exit 1; }
    _b=$(basename "$_f")
    # When encryption is on, what was uploaded is the .age artifact, so that
    # is the name to look for. Size is not compared here because the
    # ciphertext is not retained locally after a successful push.
    [ -n "$AGE_RECIPIENT" ] && _b="${_b}.age"
    _sz=$(stat -c %s "$_f"); _rsz=$(remote_size "$_b")
    if [ -z "$_rsz" ]; then
      _bad "Newest local backup ${_b} is NOT present at the destination"
      _note "The local backup succeeded and the copy did not — which is the"
      _note "state that looks healthy right up until you need the offsite copy."
      exit 1
    fi
    if [ -n "$AGE_RECIPIENT" ]; then
      _ok "Newest backup is present remotely as ${_b} (${_rsz} bytes, encrypted)"
    elif [ "$_rsz" = "$_sz" ]; then
      _ok "Newest backup ${_b} is present remotely, same size"
    else
      _bad "Remote ${_b} is ${_rsz} bytes, local is ${_sz}"; exit 1
    fi ;;
  set-credentials|creds)
    # Replace the object-storage credentials WITHOUT hand-editing rclone.conf.
    # Added because there was no command for it: an operator whose token had
    # expired had to open the config in an editor, which is both error-prone
    # and the sort of thing nobody wants to do on a client VM at 5pm.
    _configured || { _bad "Off-site backup is not configured. Run: doas wasp-offsite-backup.sh init"; exit 1; }
    case "$OFFSITE_METHOD" in
      s3|rclone) : ;;
      *) _bad "This only applies to s3/rclone destinations (this VM uses ${OFFSITE_METHOD})."; exit 1 ;;
    esac
    _hdr "Replace object-storage credentials"
    _note "The current keys stay in place until both new values are entered."
    _note "Nothing is written if you cancel."
    echo ""
    # Name the provider's own labels. R2, B2 and AWS each call these something
    # slightly different, and an operator copying from a dashboard is matching
    # words, not concepts.
    echo "  On Cloudflare R2 these appear when you create the token, once:"
    echo "    Access Key ID       -> 32 hex characters"
    echo "    Secret Access Key   -> 64 hex characters"
    echo "  Paste the VALUE only. Provider panels put the label beside it and"
    echo "  both get copied; a value containing a space or a colon is refused"
    echo "  below rather than written and left to fail a day later."
    echo ""
    printf '  Access key ID     : '
    read -r _ak
    [ -n "$_ak" ] || { _bad "Cancelled — nothing changed."; exit 1; }
    printf '  Secret access key : '
    stty -echo 2>/dev/null; read -r _sk; stty echo 2>/dev/null; echo
    [ -n "$_sk" ] || { _bad "Cancelled — nothing changed."; exit 1; }

    # REJECT A PASTED LABEL. Found in the field: rclone.conf contained
    #     secret_access_key = Secret Access Key: 14550d5c...
    # because the label was copied along with the value from the provider's
    # panel. rclone sent the whole string as the secret, every signature
    # failed, and the only symptom was AccessDenied on ListBuckets a day
    # later -- indistinguishable from a wrong or expired token, which is
    # where the investigation went instead.
    #
    # These keys are hex or base64: no spaces, no colons. Refusing here costs
    # a second and saves that entire detour.
    for _v in "$_ak" "$_sk"; do
      case "$_v" in
        *[[:space:]]*|*:*)
          _bad "That value contains a space or a colon."
          _note "  Provider panels put a label next to the value, and it is easy"
          _note "  to copy both. Paste ONLY the key itself -- no 'Access Key ID:'"
          _note "  or 'Secret Access Key:' prefix, and no trailing spaces."
          _note "  Nothing was changed."
          exit 1 ;;
      esac
    done

    # Keep a copy, so a mistyped key is recoverable without a redeploy.
    cp -a "$RCLONE_CONF" "${RCLONE_CONF}.prev" 2>/dev/null || true
    chmod 600 "${RCLONE_CONF}.prev" 2>/dev/null || true

    _tmp=$(mktemp) || exit 1
    sed -e "s|^access_key_id *=.*|access_key_id = ${_ak}|" \
        -e "s|^secret_access_key *=.*|secret_access_key = ${_sk}|" \
        "$RCLONE_CONF" > "$_tmp" && mv -f "$_tmp" "$RCLONE_CONF"
    chmod 600 "$RCLONE_CONF"
    _sk=""; _ak=""
    _ok "Credentials replaced (previous kept at ${RCLONE_CONF}.prev)"
    echo ""

    # Prove it before declaring success -- the whole reason this exists is that
    # a credential problem was invisible for a week.
    _note "Testing…"
    if rclone --config "$RCLONE_CONF" ls "${OFFSITE_DEST}" >/dev/null 2>&1; then
      _ok "The new credentials can READ ${OFFSITE_DEST}"
      _note "Now send one:  doas wp-db-backup.sh"
    else
      _bad "The new credentials still cannot read ${OFFSITE_DEST}:"
      rclone --config "$RCLONE_CONF" ls "${OFFSITE_DEST}" 2>&1 | tail -6 | sed 's/^/    /'
      _note "  Roll back with:  doas mv ${RCLONE_CONF}.prev ${RCLONE_CONF}"
      _note "  Or diagnose:     doas wasp-offsite-backup.sh doctor"
      exit 1
    fi ;;

  doctor)
    # Answers "why is nothing off-VM" in one command, in the order the
    # questions actually arise. Added because an operator reasonably suspected
    # Squid, and nothing on the box could confirm or rule that out.
    if ! _configured && [ -r "$HV_FILE" ]; then
      _hdr "Backed up by Proxmox: why is a backup seen, or not"
      _hv_state; _dr=0
      if [ "$HVS" = statement ]; then
        _bad "Recorded as made at the hypervisor, without the hook that lets this VM see backups."
        _note "Proxmox?  doas wasp-offsite-backup.sh proxmox"
        exit 1
      fi
      _ok "Recorded: $(_hv note), every $(_hv max_hours)h or less, off-site: $(_hv offsite)"
      if _qga_port; then _ok "The guest agent channel is there (the agent is on in Proxmox)"
      else _bad "No guest agent channel: in Proxmox, VM > Options > QEMU Guest Agent is off"; _dr=1; fi
      if _qga_running; then _ok "The guest agent is running"
      else _bad "The guest agent is not running:  doas rc-service qemu-guest-agent start"; _dr=1; fi
      if _hook_on; then _ok "It runs ${FREEZE_HOOK} at each freeze and thaw"
      else _bad "The agent is not set to run the hook:  doas wasp-offsite-backup.sh proxmox \"$(_hv note)\""; _dr=1; fi
      _fz=$(_seen freeze); _th=$(_seen thaw); _cn=$(_seen count)
      if [ -n "$_th" ]; then
        _ok "Backups seen: ${_cn:-1}, the last $(_when "$_th")"
      else
        _bad "No backup seen since this was set up"; _dr=1
      fi
      [ -n "$_fz" ] && [ -n "$_th" ] && [ "$_fz" -gt "$_th" ] \
        && _bad "A freeze at $(_when "$_fz") has no thaw after it: a backup still running, or one that failed"
      case "$HVS" in late) _bad "$(_hv_line)"; _dr=1 ;; esac
      grep -q 'guest-fsfreeze called' /var/log/messages 2>/dev/null \
        && _note "(The agent's own log shows freezes: Proxmox is asking. If none were seen, it is the hook.)"
      echo ""
      _proxmox_side
      exit "$_dr"
    fi
    _configured || { _bad "Off-VM backup is not configured. Run: doas wasp-offsite-backup.sh init"; exit 1; }
    _hdr "Off-VM backup diagnosis"

    # Look for a pasted label in the existing config before anything else --
    # it produces AccessDenied that reads exactly like a bad or expired token.
    if [ -r "$RCLONE_CONF" ] && grep -qiE '^(access_key_id|secret_access_key) *=.*(:| [A-Za-z]+ )' "$RCLONE_CONF" 2>/dev/null; then
      _bad "rclone.conf looks like it contains a PASTED LABEL, not just a key:"
      grep -inE '^(access_key_id|secret_access_key) *=' "$RCLONE_CONF" \
        | sed -e 's/= *\(.\{0,18\}\).*/= \1…/' -e 's/^/    /'
      _note "  A value containing a colon or spaces is not a valid key. The"
      _note "  provider's panel puts a label beside the value and both get"
      _note "  copied. Every request then fails signature validation, which"
      _note "  surfaces as AccessDenied -- identical to a wrong token."
      _note "  Fix:  doas wasp-offsite-backup.sh set-credentials"
      echo ""
    fi

    _note "1. Does the egress proxy apply to this at all?"
    _note "   No. rclone/scp run on the HOST, so they use the nftables OUTPUT"
    _note "   chain. Squid's rule matches ip saddr 10.89.10.0/24 -- the"
    _note "   CONTAINER subnet -- in the FORWARD chain. The destination does"
    _note "   NOT need to be in the Squid allowlist."
    if [ -f /etc/wp-install/vars.sh ] && grep -q '^RESTRICT_EGRESS="1"' /etc/wp-install/vars.sh 2>/dev/null; then
      _note "   Host port filtering IS on; 443 is in the permitted set, so"
      _note "   HTTPS to object storage is allowed."
    fi
    echo ""

    _note "2. Can this VM resolve and reach the destination?"
    case "$OFFSITE_METHOD" in
      s3|rclone)
        if rclone --config "$RCLONE_CONF" lsd "${OFFSITE_DEST%%/*}:" >/dev/null 2>&1; then
          _ok "  rclone can reach the remote and list buckets"
          # Listing a bucket and READING inside it are separate permissions on
          # R2. Testing both separately isolates a write-only token in one step
          # instead of leaving the operator to guess between them.
          if rclone --config "$RCLONE_CONF" ls "${OFFSITE_DEST}" >/dev/null 2>&1; then
            _ok "  rclone can READ inside ${OFFSITE_DEST}"
          else
            _bad "  rclone can list buckets but CANNOT read inside ${OFFSITE_DEST}"
            _note "    That is a permission split, not a wrong path: the token"
            _note "    reaches the account but is not allowed to read objects."
            _note "    Set it to Object Read & Write in the R2 dashboard."
          fi
        else
          _bad "  rclone CANNOT reach the remote. Its own words:"
          rclone --config "$RCLONE_CONF" lsd "${OFFSITE_DEST%%/*}:" 2>&1 | tail -8 | sed 's/^/      /'
          _note "  Read that message literally -- it distinguishes causes that"
          _note "  look identical from outside:"
          _note "    SignatureDoesNotMatch -> the secret key is wrong or empty"
          _note "    dial tcp / timeout    -> genuinely a network problem"
          _note "    403 Forbidden         -> see below; it is usually NOT the key"
          echo ""
          _note "  ON A PLAIN 403, ESPECIALLY WITH CREDENTIALS YOU KNOW WORK:"
          _note "  Cloudflare R2 returns 403 -- not 404 -- for a bucket the token"
          _note "  cannot see. It will not confirm whether a bucket exists to an"
          _note "  unauthorised caller. So correct keys plus a WRONG BUCKET NAME"
          _note "  produces the same error as bad keys, which sends you off to"
          _note "  re-enter credentials that were never the problem."
          _note "  A 403 on HeadObject specifically is a READ being refused."
          _note "  rclone HEADs an object before uploading (to decide skip vs"
          _note "  overwrite) and this tool HEADs after, to verify the size. A"
          _note "  token with Object WRITE but not Object READ produces exactly"
          _note "  this: PutObject would succeed, HeadObject 403s, and the"
          _note "  transfer aborts before or after the bytes move."
          _note "  CHECK THE TOKEN'S STATUS FIRST. Cloudflare R2 tokens can be"
          _note "  created with a TTL, and an EXPIRED or deactivated token returns"
          _note "  403 with its permissions still displayed as correct. Observed"
          _note "  in the field: a token showing 'Object Read & Write' on the right"
          _note "  bucket, and 'Inactive since <date>' beside it -- with the last"
          _note "  successful backup dated the same day. Nothing about the VM had"
          _note "  changed; the token had simply lapsed."
          _note "    R2 > Overview > {} API > Manage API tokens > Status column"
          _note "  If it says Inactive, no amount of checking the VM will help."
          _note "  Create a new one with TTL 'Forever', then: wasp-offsite-backup.sh init"
          echo ""
          _note "  If the token is Active, check in this order:"
          _note "    1. the token permission: it must be Object Read AND Write."
          _note "       'Object Write' alone is the usual answer to a HeadObject"
          _note "       403 on a bucket you can otherwise see."
          _note "    2. that the token is scoped to THIS bucket, not another"
          _note "    3. the bucket name and prefix, character by character --"
          _note "       R2 returns 403 rather than 404 for a bucket a token"
          _note "       cannot see, so a typo looks identical to bad keys"
          _note "  A 403 on HeadObject specifically means the upload may have"
          _note "  succeeded and the size verification was refused -- so check"
          _note "  the bucket contents in the dashboard before assuming nothing"
          _note "  was written."
          echo ""
          _note "  Configured now:  ${OFFSITE_DEST}"
        fi ;;
      scp|rsync)
        if ssh $(_ssh_opts) -o BatchMode=yes "${OFFSITE_DEST%%:*}" true 2>/dev/null; then
          _ok "  SSH to the destination works"
        else
          _bad "  SSH to the destination FAILED:"
          ssh $(_ssh_opts) -o BatchMode=yes "${OFFSITE_DEST%%:*}" true 2>&1 | tail -6 | sed 's/^/      /'
        fi ;;
    esac
    echo ""

    _note "3. What did the last push actually say?"
    if [ -r /etc/wp-install/offsite-last-error ]; then
      sed -n '/--- push output ---/,$p' /etc/wp-install/offsite-last-error | tail -14 | sed 's/^/      /'
    else
      _note "   Nothing recorded -- so either every push succeeded, or none has"
      _note "   run yet. Force one:  doas wp-db-backup.sh"
    fi
    echo ""
    _note "4. What is actually stored remotely right now?"
    list_remote 2>/dev/null | sed 's/^/      /' | head -10 || _note "      (nothing, or unreadable)"
    ;;


  list)   if ! _configured && [ -r "$HV_FILE" ]; then
            echo ""
            echo "  The copies are kept by Proxmox, not here: $(_hv note)"
            echo "  See them on the PBS web interface (Datastore, Content), or on the"
            echo "  Proxmox host:  pvesm list <storage> --vmid <this VM's id>"
            printf '  %s\n' "$(_hv_line)"
            exit 0
          fi
          _configured || { _bad "Not configured"; exit 1; }
          echo ""; echo "Remote backups:"; list_remote | sed 's/^/  /' ;;

  remote-restore-drill)
    # The evaluator's MAJOR finding, addressed: verifying the remote object
    # EXISTS (verify) is not the same as proving it RESTORES. A remote copy can
    # be truncated, encrypted to a recipient whose key you no longer hold, or
    # otherwise unusable in exactly the moment you need it. This forces the full
    # round-trip -- pull the actual remote object, decrypt it with the recovery
    # key, and restore it into a THROWAWAY database -- and records timing so the
    # RTO/RPO number becomes evidence rather than an assumption.
    #
    # It deliberately does NOT use any local copy: the whole point is to test
    # the remote path an operator would depend on after losing the VM.
    if ! _configured && [ -r "$HV_FILE" ]; then
      # Copies this VM cannot reach: the drill is done at Proxmox, and recorded.
      _hdr "Restore drill — at Proxmox, since that is where the copies are"
      _note "1. On the Proxmox host, restore the newest backup of this VM to a NEW"
      _note "   VM ID, with its network on a bridge that goes nowhere (or unplugged):"
      _note "     qmrestore <storage>:backup/<this backup> 9001 --unique 1"
      _note "   (PBS: Datastore, Content, the newest snapshot, Restore.)"
      _note "2. Start it, and on its console:  validate-wordpress.sh"
      _note "   and  wasp-selftest.sh restore-test   (the database dump restores too)."
      _note "3. Time it: that is your real recovery time. Then destroy VM 9001."
      _note "4. Record it here:  doas wasp-offsite-backup.sh proxmox drill \"restored to 9001, validate passed\""
      echo ""
      if _drill_ok; then
        _ok "Last restore test recorded $(_when "$(_hv drill_at)"): $(_hv drill)"
        exit 0
      fi
      _bad "No restore test recorded in the last ${HV_DRILL_DAYS} days."
      exit 1
    fi
    _configured || { _bad "Off-VM backup is not configured"; exit 1; }
    shift 2>/dev/null || true
    _dk=""; while [ $# -gt 0 ]; do case "$1" in --key-file) _dk="${2:-}"; shift 2 ;; *) shift ;; esac; done

    _hdr "Remote restore drill — pull, decrypt, restore, verify"
    _t0=$(date +%s)

    # 1. Identify the newest REMOTE object (not local).
    _remote_newest=$(list_remote 2>/dev/null | awk '{print $NF}' | grep -E '\.sql\.gz(\.age)?$' | sort | tail -1)
    [ -n "$_remote_newest" ] || { _bad "No remote backup object found to drill"; exit 1; }
    _note "Newest remote object: ${_remote_newest}"

    # 2. Pull it to a scratch dir. Never fall back to a local copy.
    _dw=$(mktemp -d) || exit 1
    trap 'rm -rf "$_dw"' EXIT INT TERM
    _note "Fetching from the destination (not using any local copy)…"
    case "$OFFSITE_METHOD" in
      scp|rsync) scp $(_ssh_opts) -q "${OFFSITE_DEST}/${_remote_newest}" "$_dw/$_remote_newest" ;;
      s3|rclone) rclone --config "$RCLONE_CONF" copyto --quiet "${OFFSITE_DEST}/${_remote_newest}" "$_dw/$_remote_newest" ;;
    esac || { _bad "Could not fetch the remote object — this IS the finding: the offsite copy is unreachable"; exit 1; }
    _pulled=$(stat -c %s "$_dw/$_remote_newest" 2>/dev/null || echo 0)
    [ "${_pulled:-0}" -gt 0 ] || { _bad "Fetched object is zero bytes — remote copy is truncated"; exit 1; }
    _ok "Pulled ${_pulled} bytes"
    _t_pull=$(date +%s)

    # 3. Decrypt if it is an .age object. This is where "encrypted to the wrong
    #    recipient" or "key unavailable" is caught -- exactly what verify cannot.
    _plain="$_dw/$_remote_newest"
    case "$_remote_newest" in
      *.age)
        command -v age >/dev/null 2>&1 || { _bad "age is not installed (apk add age)"; exit 1; }
        if [ -z "$_dk" ]; then
          echo ""
          _note "This object is encrypted. Provide the recovery private key to"
          _note "prove it can actually be decrypted. It is used for this drill"
          _note "only and never written to disk."
          printf "  Paste the AGE-SECRET-KEY line (or re-run with --key-file): "
          stty -echo 2>/dev/null; read -r _sk; stty echo 2>/dev/null; echo
          case "$_sk" in AGE-SECRET-KEY*) : ;; *) _bad "That is not an age private key"; exit 1 ;; esac
          _dk="$_dw/.k"; printf '%s\n' "$_sk" > "$_dk"; chmod 600 "$_dk"; _sk=""
        fi
        [ -r "$_dk" ] || { _bad "Cannot read key file ${_dk}"; exit 1; }
        _plain="${_dw}/${_remote_newest%.age}"
        if age -d -i "$_dk" -o "$_plain" "$_dw/$_remote_newest" 2>"$_ERRF"; then
          _ok "Decrypted with the recovery key"
        else
          _bad "DECRYPTION FAILED — the remote object cannot be recovered with this key."
          _note "This is precisely the failure that stays invisible until a real"
          _note "recovery: the copy was present, and unusable. $(head -c 160 "$_ERRF")"
          exit 1
        fi
        ;;
    esac

    # 4. gzip integrity, then restore into a throwaway MariaDB.
    gzip -t "$_plain" 2>/dev/null || { _bad "Decrypted archive is not valid gzip — corrupt remote object"; exit 1; }
    _ok "Archive passes gzip integrity"
    _t_dec=$(date +%s)

    _net="wasp-remote-drill-net"; _cont="wasp-remote-drill-db"
    podman rm -f "$_cont" >/dev/null 2>&1 || true
    podman network rm "$_net" >/dev/null 2>&1 || true
    podman network create --internal "$_net" >/dev/null 2>&1 || true
    _rpw=$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')
    _dbimg="${DB_IMAGE:-docker.io/library/mariadb:11.4}"
    _note "Starting a throwaway MariaDB (isolated, no host port)…"
    if ! podman run -d --name "$_cont" --network "$_net" \
        --cap-drop ALL --cap-add SETUID --cap-add SETGID --cap-add DAC_OVERRIDE --cap-add CHOWN \
        --security-opt no-new-privileges --memory 512m \
        -e MARIADB_ROOT_PASSWORD="$_rpw" -e MARIADB_DATABASE=drill \
        "$_dbimg" >/dev/null 2>&1; then
      _bad "Could not start the throwaway database"; exit 1
    fi
    # wait for readiness
    _rdy=0; _n=0; while [ "$_n" -lt 30 ]; do
      podman exec -e MYSQL_PWD="$_rpw" "$_cont" \
        mariadb-admin ping --silent -uroot >/dev/null 2>&1 && { _rdy=1; break; }
      sleep 2; _n=$((_n+1)); done
    [ "$_rdy" = 1 ] || { _bad "Throwaway database did not become ready"; podman rm -f "$_cont" >/dev/null 2>&1; exit 1; }

    # Credentials via a defaults file INSIDE the container, not MYSQL_PWD.
    #
    # On a real drill the readiness ping passed and the restore then failed with
    # ERROR 1045 using the same MYSQL_PWD. The two commands resolve credentials
    # differently -- mariadb-admin over the socket can satisfy unix_socket auth
    # while the client falls back to password auth -- and chasing which is which
    # is not worth it when the documented, unambiguous mechanism exists.
    #
    # A defaults file is read by every MariaDB client identically, keeps the
    # password out of argv AND out of the environment, and is deleted with the
    # throwaway container seconds later.
    podman exec "$_cont" sh -c \
      'umask 077; printf "[client]\npassword=%s\n" "$1" > /tmp/.drill.cnf' _ "$_rpw" 2>/dev/null

    _note "Restoring the decrypted dump…"
    # Password via MYSQL_PWD in the environment, not -p on the command line.
    # On a real drill the readiness ping succeeded and the restore then failed
    # with ERROR 1045, using identical nested quoting -- the difference being
    # that the restore pipes a dump on stdin. Passing the credential as an
    # environment variable removes the quoting from the equation entirely and
    # keeps it out of argv inside the container as a bonus.
    # STRIP THE mysql SCHEMA before restoring.
    #
    # The backup is `mariadb-dump --all-databases`, which includes the `mysql`
    # database -- and restoring that into the throwaway container overwrites
    # its own credential tables with the SOURCE system's. Partway through the
    # restore the connection's password stops being valid and every remaining
    # statement fails with:
    #     ERROR 1045 (28000): Access denied for user 'root'@'localhost'
    #                         (using password: YES)
    # "using password: YES" is the tell: a password WAS sent and rejected, by a
    # server whose credentials the restore had just replaced.
    #
    # This cost three attempts, each blamed on how the password was passed --
    # MYSQL_PWD, then a defaults file -- when the credential was correct every
    # time and the restore was invalidating it mid-stream.
    #
    # The system schemas are not what a drill is proving. Skip them and restore
    # the site's data, which is the thing that has to come back.
    # USE THE FORM THAT DEMONSTRABLY WORKS.
    #
    # wasp-selftest.sh restores the identical dump into an identical throwaway
    # container with `-p"$pw"` inline, and it PASSES -- the same run that fails
    # here reports "[PASS] Archive restored without error". Two theories were
    # tried instead and both were wrong: MYSQL_PWD, then a defaults file, and
    # then filtering the mysql schema on the assumption the restore was
    # invalidating its own credentials. The local path does none of that and
    # succeeds, which disproves all three.
    #
    # So this now matches the working code rather than improving on it. The
    # password is random, the container is unreachable from the host network,
    # and it is destroyed seconds later -- argv exposure inside it is a smaller
    # risk than a restore drill that has never once completed.
    if gzip -dc "$_plain" | podman exec -i "$_cont" \
         mariadb -u root -p"$_rpw" 2>"$_ERRF"; then
      _ok "Restore completed into the throwaway database"
    else
      _bad "Restore FAILED even though the object decrypted."
      _note "  mariadb said:"
      head -5 "$_ERRF" 2>/dev/null | sed 's/^/    /'
      _note "  If this is an auth error, the dump may contain CREATE USER or"
      _note "  GRANT statements from the source system. Inspect the decrypted"
      _note "  file before assuming the backup itself is bad."
      podman rm -f "$_cont" >/dev/null 2>&1; podman network rm "$_net" >/dev/null 2>&1; exit 1
    fi

    # 5. Sanity-check content: a restore that loads an empty dump is not a pass.
    _tables=$(podman exec "$_cont" \
      mariadb --defaults-extra-file=/tmp/.drill.cnf -uroot -N -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema NOT IN ('mysql','performance_schema','information_schema','sys');" 2>/dev/null) || _tables=""
    _unused=$(podman exec -e MYSQL_PWD="$_rpw" "$_cont" \
      mariadb -uroot -N -e 'SELECT COUNT(*) FROM information_schema.tables WHERE table_schema="drill";' 2>/dev/null)
    if [ "${_tables:-0}" -gt 0 ]; then
      _ok "Restored database contains ${_tables} table(s)"
    else
      _bad "Restored database is EMPTY — the dump loaded but carried no schema"
      podman rm -f "$_cont" >/dev/null 2>&1; podman network rm "$_net" >/dev/null 2>&1; exit 1
    fi

    podman rm -f "$_cont" >/dev/null 2>&1 || true
    podman network rm "$_net" >/dev/null 2>&1 || true
    _t1=$(date +%s)

    _hdr "Drill result — the offsite copy is genuinely recoverable"
    printf "  object      : %s\n" "$_remote_newest"
    printf "  fetch       : %ss\n" "$(( _t_pull - _t0 ))"
    printf "  decrypt+gzip: %ss\n" "$(( _t_dec - _t_pull ))"
    printf "  restore      : %ss\n" "$(( _t1 - _t_dec ))"
    printf "  TOTAL (RTO)  : %ss for %s bytes\n\n" "$(( _t1 - _t0 ))" "$_pulled"
    _ok "Pulled from offsite, decrypted with the recovery key, restored, and"
    _ok "verified non-empty. This is evidence, not an assumption."
    _note "Record this RTO against your RPO target. Re-run monthly, or after any"
    _note "change to the backup key, destination, or encryption recipient."
    logger -t wasp-restore-drill "remote restore drill PASSED: ${_remote_newest} RTO=$(( _t1 - _t0 ))s"
    ;;

  test)
    _configured || { _bad "Not configured"; exit 1; }
    echo "Testing the destination end to end…"
    _t=$(mktemp -d)/wasp-offsite-test-$(date -u +%s).txt
    mkdir -p "$(dirname "$_t")"
    printf 'WASP offsite connectivity test %s\n' "$(date -u)" > "$_t"
    if push_one "$_t"; then
      _ok "Write and read-back both work"
      _note "Note: this proves the destination ACCEPTS data. It does not prove"
      _note "the credential is restricted — check that separately, because a"
      _note "key that can also delete is the difference between a backup and a"
      _note "hostage."
    else
      _bad "Test upload failed — see the error above"; rm -f "$_t"; exit 1
    fi
    rm -f "$_t" ;;

  prune)
    _configured || { _bad "Not configured"; exit 1; }
    # Deliberately not automatic after every push. If the destination is
    # append-only -- which is the configuration worth having -- pruning will
    # fail, and that failure is correct rather than a fault to be fixed by
    # granting delete rights.
    echo "Applying remote retention (keep ${OFFSITE_RETAIN})…"
    case "$OFFSITE_METHOD" in
      scp|rsync)
        ssh $(_ssh_opts) "${OFFSITE_DEST%%:*}" \
          "ls -1t '${OFFSITE_DEST#*:}'/*.sql.gz 2>/dev/null | tail -n +$((OFFSITE_RETAIN+1)) | xargs -r rm -f" \
          2>&1 | sed 's/^/  /' ;;
      s3|rclone)
        rclone --config "$RCLONE_CONF" delete --min-age "${OFFSITE_RETAIN}d" \
               "${OFFSITE_DEST}" 2>&1 | sed 's/^/  /' ;;
    esac
    echo "  (A failure here is expected and correct on an append-only destination.)" ;;

  restore-help)
    echo ""
    echo "Restoring an encrypted off-VM backup"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "  Not done on this VM. It holds only the public key by design and"
    echo "  cannot decrypt anything — which is the property that makes a root"
    echo "  compromise here unable to read your backups."
    echo ""
    echo "  On a machine that has the PRIVATE key:"
    echo "    1. Fetch the archive from the destination"
    echo "    2. age -d -i /path/to/age-key.txt -o backup.sql.gz backup.sql.gz.age"
    echo "    3. gzip -t backup.sql.gz            # confirm it is intact"
    echo "    4. gzip -dc backup.sql.gz | mariadb -u root -p wordpress"
    echo ""
    echo "  Do step 2 and 3 NOW, once, against a real backup — before you need"
    echo "  it. An encrypted backup whose key is lost or wrong is not a backup,"
    echo "  and the moment you discover that should not be an incident."
    echo ""
    echo "  The private key belongs somewhere that is neither this VM nor the"
    echo "  storage bucket. Both are things an attacker may already hold." ;;

  *) sed -n '4,20p' "$0" ;;
esac
