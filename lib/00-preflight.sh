#!/usr/bin/env bash
# 00-preflight.sh — part of install.sh (host-side, runs on the Proxmox VE host).
# Colors/logging helpers, VMID lookup, Alpine image auto-detect, cleanup trap, and Proxmox host preflight checks.
# Sourced by install.sh in order -- do not run this file directly; it
# depends on variables and functions (msg_*, TMPDIR, REPO_DIR, MNT, etc.)
# that install.sh and earlier lib files set up.

# =============================================================================
set -e

# FORENSIC FIX (new-audit Medium finding, confirmed reasonable): everything
# from here on runs as root and does destructive disk/VM operations, so a
# few cheap, standard hardening steps close off avoidable ways that context
# could go wrong before anything privileged happens:
#   - PATH fixed to the standard Debian/Proxmox system directories, so a
#     malicious or accidental PATH entry earlier in the environment can't
#     get a lookalike binary run instead of the real qm/qemu-nbd/curl/etc.
#   - umask tightened from Debian's default 022 to 027: anything this
#     script or a sourced module creates without its own explicit chmod
#     (most security-sensitive files already set one explicitly -- see
#     vars.sh, credentials, SSH keys -- this is the floor under everything
#     else) is non-world-readable by default instead of world-readable.
#   - LC_ALL=C so string comparisons, sorts, and regexes in every later
#     file behave identically regardless of the operator's shell locale.
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
umask 027
export LC_ALL=C

# Refuse to source anything from a group- or world-writable checkout: if
# another local account (or a misconfigured shared directory) could have
# modified lib/ or payload/ before this ran, that's a real, cheap-to-catch
# problem given everything below sources these files as root. This is not
# the same guarantee as verifying the content is the code you expect (a
# signed release manifest, which install.sh checks separately) -- it
# only catches "something else on this box could have changed these files
# since you fetched them," which costs nothing to check.
for _d in "${REPO_DIR}" "${REPO_DIR}/lib" "${REPO_DIR}/payload"; do
  if [[ -n "$(find "$_d" -maxdepth 0 -perm -go+w 2>/dev/null)" ]]; then
    echo "FATAL: ${_d} is group- or world-writable -- refusing to source or copy from it." >&2
    echo "  Fix with: chmod go-w '${_d}'" >&2
    exit 1
  fi
done
unset _d

RD='\033[0;31m' GN='\033[0;32m' YW='\033[0;33m' BL='\033[0;36m'
BLD='\033[1m'   CL='\033[0m'
msg_info()  { echo -e "  ${BL}➜${CL}  $*"; }
msg_ok()    { echo -e "  ${GN}✔${CL}  $*"; }
msg_warn()  { echo -e "  ${YW}⚠${CL}  $*"; }
msg_error() { echo -e "  ${RD}✗${CL}  $*" >&2; exit 1; }

# ── List normalisation ───────────────────────────────────────────────────────
# FORENSIC FIX, from the client-a install (pve01, 2026-10-17).
#
# Two list conventions coexist here, both correct for their own consumer:
#
#   ALLOWED_ADMIN_IP   SPACE-separated — Apache's `Require ip` takes that natively
#   WEB_CIDR/SSH_CIDR  COMMA-separated — nftables set elements are comma-separated
#
# They met, and nothing converted between them. `_extra` joined ADMIN_CIDR and
# ALLOWED_ADMIN_IP with a comma, so a two-address admin list produced:
#
#   WEB_CIDR = 10.20.10.10,10.0.0.4/24,203.0.113.10 100.64.0.10
#                                                  ^ a space inside a comma list
#
# which lib/03 interpolates into `ip saddr { … }`. A space between two elements
# of an nft set is a syntax error, so the ENTIRE ruleset fails to load and the
# VM comes up with no packet filter at all — the exact failure
# check-expansion-order.py was written for, arriving by a different route.
#
# The same join also fed the CrowdSec whitelist default, where it concatenated
# two addresses into "203.0.113.10100.64.0.10" and the operator had to retype
# the list by hand.
#
# One helper, used wherever a list crosses between the two conventions.
_csv() {    # any mix of commas/spaces/semicolons -> clean comma-separated
  printf '%s' "$1" | tr ',;' '  ' | tr -s '[:space:]' '\n' \
    | grep -v '^$' | paste -sd, - 2>/dev/null
}
_ssv() {    # ...and the reverse, for Apache's Require ip
  printf '%s' "$1" | tr ',;' '  ' | tr -s '[:space:]' ' ' \
    | sed 's/^ *//;s/ *$//'
}

# ── Proxmox topology facts ───────────────────────────────────────────────────
# Collected once, here, and used by lib/01 to VALIDATE answers rather than
# accept them. Motivated by the client-a install (pve01, 2026-10-17),
# which ran every prompt, built the disk image, injected the whole payload, and
# then died at VM creation on:
#
#     storage 'local-vm' does not exist
#
# Fifteen minutes, a full questionnaire, and a purge — for a typo the host
# could have rejected at the prompt. The list of real storages was even printed
# above that prompt, except it printed nothing (see _pve_storages).
#
# These live here rather than being read from payload/host/wasp-topology.sh: that
# tool prints a report for a person, and the installer needs only the few
# predicates that refuse a wrong answer.

_pve_storages() {   # active storages that can hold VM images: "name type"
  # The previous one-liner filtered on $2=="active" and printed $4 as the type.
  # `pvesm status` columns are:
  #     Name  Type  Status  Total  Used  Available  %
  # so $2 is the TYPE, never the string "active", and the filter matched
  # nothing — the operator saw "Available storages:" followed by a blank line,
  # then a hardcoded default, then no validation. Three things lining up to
  # make a typo expensive.
  command -v pvesm >/dev/null 2>&1 || return 0
  pvesm status --content images 2>/dev/null \
    | awk 'NR>1 && $3=="active" {print $1, $2}'
}
_storage_exists() { [ -n "$1" ] && _pve_storages | awk '{print $1}' | grep -qxF "$1"; }

_pve_bridges() {    # bridge names on this host
  if command -v ip >/dev/null 2>&1; then
    ip -o link show type bridge 2>/dev/null | awk -F': ' '{print $2}' | sed 's/@.*//' \
      | grep -vE '^fwbr[0-9]+i[0-9]+$'     # Proxmox's own, one for each firewalled NIC
  fi
  # /etc/network/interfaces is the authority for a bridge that is defined but
  # not currently up, which `ip` would not list.
  [ -r /etc/network/interfaces ] \
    && awk '/^iface[[:space:]]+vmbr/ {print $2}' /etc/network/interfaces 2>/dev/null
}
_bridge_exists() { [ -n "$1" ] && _pve_bridges | sort -u | grep -qxF "$1"; }

_bridge_is_vlan_aware() {   # 0 = aware
  # Proxmox ACCEPTS a VLAN tag on a guest attached to a non-VLAN-aware bridge
  # and delivers the frames UNTAGGED, so the guest comes up on the wrong
  # segment with no error anywhere. Worth a warning at the prompt that asks
  # for the tag.
  [ -r /etc/network/interfaces ] || return 1
  awk -v b="$1" '
    $1=="iface" && $2==b {inb=1; next}
    inb && /^iface[[:space:]]/ {inb=0}
    inb && /bridge[-_]vlan[-_]aware[[:space:]]+yes/ {found=1}
    END {exit !found}' /etc/network/interfaces
}

_guest_net_lines() {   # every guest NIC config line, both VMs and containers
  # From the config files, not `qm config` for each guest (10.61): that starts
  # Perl every time, 1.9 s on a real host. With 24 guests, asked four times over,
  # the installer sat silent for two and a half minutes. Snapshots are the
  # [sections] after the live config, and are not in use.
  local f d="${WASP_PVE_DIR:-/etc/pve}"
  for f in "$d"/qemu-server/*.conf "$d"/lxc/*.conf; do
    [ -r "$f" ] && awk '/^\[/ {exit} /^net[0-9]+:/' "$f"
  done
  return 0
}
_vlan_tags_in_use() {
  _guest_net_lines | sed -n 's/.*[,:= ]tag=\([0-9]*\).*/\1/p' | sort -n -u
}
_guest_addrs_in_use() {
  _guest_net_lines | sed -n 's/.*[,:= ]ip=\([0-9.]*\)\/.*/\1/p' | sort -u
}
_vlan_tag_in_use() { [ -n "$1" ] && _vlan_tags_in_use | grep -qx "$1"; }
_addr_in_use()     { [ -n "$1" ] && _guest_addrs_in_use | grep -qxF "$1"; }

# ── Host interface hints ─────────────────────────────────────────────────────
# Printed to help the operator pick an address or a CIDR. Two faults in the
# previous one-liner, both visible in the client-a install:
#
#   1. It labelled the ADDRESS as the subnet:
#          10.0.0.4  (subnet: 10.0.0.4/24)
#      The subnet is 10.0.0.0/24. The operator then entered "10.0.0.4/24" at
#      the SSH and wp-admin CIDR prompts — which is what the installer had just
#      told them their subnet was. nft and Apache both normalise it, so it
#      works, but the installer taught the wrong form and the summary then
#      displayed it back as if it were a network.
#
#   2. It offered the NetBird overlay address as a candidate:
#          100.64.0.10  (subnet: 100.64.0.10/16)
#      Nothing should ever be assigned on an overlay interface, and a /16 of
#      CGNAT presented as "your subnet" is an invitation to a wrong answer.
#
# Now: compute the real network address, and leave out what cannot be a LAN.
_host_subnet_hints() {   # $1 = max lines (default 6)
  ip -4 addr show scope global 2>/dev/null | awk -v max="${1:-6}" '
    /inet /{
      split($2, a, "/"); ip=a[1]; pfx=a[2]
      split(ip, o, ".")
      # CGNAT (100.64/10) is an overlay — NetBird, Tailscale. Link-local and
      # loopback are never a LAN either. Excluded rather than ranked down:
      # a list you have to know to ignore is not a hint.
      if (o[1]==127) next
      if (o[1]==169 && o[2]==254) next
      if (o[1]==100 && o[2]>=64 && o[2]<=127) next
      # Network address from the prefix, so the label is true.
      bits = 0 + pfx
      mask = 0
      for (i = 0; i < bits; i++) mask = mask + 2^(31-i)
      addr = o[1]*16777216 + o[2]*65536 + o[3]*256 + o[4]
      net  = int(addr / 1) ; net = and_mask(addr, mask)
      n1 = int(net/16777216)%256; n2 = int(net/65536)%256
      n3 = int(net/256)%256;      n4 = net%256
      printf "    %-16s on %d.%d.%d.%d/%d\n", ip, n1, n2, n3, n4, bits
      if (++c >= max) exit
    }
    function and_mask(x, m,   r, i, bx, bm) {
      r = 0
      for (i = 31; i >= 0; i--) {
        bx = int(x / 2^i) % 2; bm = int(m / 2^i) % 2
        if (bx && bm) r = r + 2^i
      }
      return r
    }'
}

# ── Administration-source hints ──────────────────────────────────────────────
# A DIFFERENT question from _host_subnet_hints above, and the two want opposite
# answers out of the same data.
#
#   _host_subnet_hints answers "what address should this VM have", so an
#   overlay address is noise and is excluded.
#
#   This answers "where will you be administering FROM", and for a remote
#   operator the overlay is the whole answer.
#
# Printing nothing at the SSH prompt was the worst of the three options. From
# the client-a install: the SSH CIDR question — the one prompt in this
# installer whose wrong answer costs you the login path — printed no hints at
# all, while the wp-admin question thirty lines later printed the full host
# interface list. The operator, remote over NetBird, had nothing to answer
# from.
#
# THE TRAP THIS EXISTS TO NAME
#
# An overlay peer reaching a host that is NOT itself a peer goes through a
# routed subnet advertised by one that is. Both common overlays NAT that
# traffic BY DEFAULT — NetBird's "Masquerade" toggle on a network route,
# Tailscale's --snat-subnet-routes. The destination therefore sees the ROUTING
# PEER's address, not the operator's overlay address.
#
# So the two plausible answers are mutually exclusive, each locks you out if
# the other is true, and nothing the installer printed previously let you tell
# them apart. Both get listed; where the VM address is already known the
# masqueraded source is COMPUTED rather than described, because "it depends on
# your routing" is not an answer anyone can type into a prompt.
_overlay_addrs() {
  ip -4 addr show scope global 2>/dev/null | awk '
    /inet /{ split($2, a, "/"); split(a[1], o, ".")
      if (o[1]==100 && o[2]>=64 && o[2]<=127)
        printf "    %-16s overlay (NetBird/Tailscale, 100.64.0.0/10)\n", a[1] }'
}

# True when an overlay-owned NAT rule exists. Scoped to rules the overlay
# itself owns: a bare search for "masquerade" matches any NAT'd bridge on a
# Proxmox host and would fire on every install.
#
# The first cut of this piped one grep into another — overlay-named lines, then
# masquerade — and never fired on a host that was plainly masquerading. In nft
# syntax the chain NAME and the masquerade RULE are on different lines:
#
#     chain netbird-rt-nat { type nat hook postrouting priority srcnat;
#       ip saddr 100.64.0.0/10 ip daddr 10.20.101.0/24 counter masquerade
#
# so no single line holds both and the intersection is empty. That failure is
# silent and points the wrong way: the operator is told no masquerading was
# detected, on a host that masquerades, and locks themselves out by allowing
# only the overlay range. Match the BLOCK, not the line.
_overlay_masquerades() {
  # iptables-save is flat — chain name and -j target share one line.
  iptables-save -t nat 2>/dev/null \
    | grep -iE 'netbird|tailscale|ts-postrouting' \
    | grep -qiE 'masquerade|snat' && return 0
  # nft nests. Enter at the overlay-named table or chain, track brace depth,
  # and look for the rule anywhere inside it.
  nft list ruleset 2>/dev/null | awk '
    !inblk && /netbird|tailscale|ts-postrouting/ && /\{/ { inblk = 1; depth = 0 }
    inblk {
      depth += gsub(/\{/, "{")
      depth -= gsub(/\}/, "}")
      if (tolower($0) ~ /masquerade|snat/) { found = 1; exit }
      if (depth <= 0) inblk = 0
    }
    END { exit(found ? 0 : 1) }'
}

# The address this host would use as source when talking to $1 — i.e. exactly
# what the VM sees when traffic to it is masqueraded through here.
_route_src_to() {  # $1 = destination IPv4 ; echoes an address or nothing
  [ -n "${1:-}" ] || return 0
  ip -4 route get "$1" 2>/dev/null \
    | awk '{ for (i=1;i<=NF;i++) if ($i=="src") { print $(i+1); exit } }'
}

# ── SSH public-key classification ────────────────────────────────────────────
# Defined here, in the first file sourced, because two places need it and they
# must agree: lib/01 collects keys and lib/05 writes them to authorized_keys.
# A validator that runs only at the prompt is a validator a preset path skips.
#
# WHY VALIDATE AT ALL
#
# When any key is supplied, password authentication is switched OFF for the
# whole VM. So an unusable authorized_keys is not a degraded login — it is a
# VM with no network access at all, recoverable only from the Proxmox console.
# The prompt has always said "NEVER paste the private half"; nothing enforced
# it, which makes it advice rather than a control.
#
# Pasting a private key is the case worth refusing loudly rather than merely
# rejecting. It fails three ways at once: sshd ignores the line so there is no
# login, password auth is already off so there is no fallback, and the private
# key is now sitting on the VM's disk and in the install log. The first two are
# an outage; the third means generating a new keypair, not fixing a typo.
#
# Returns one of: ok | private | fingerprint | pubkey-file-missing | unknown
_ssh_key_kind() {
  local line="$1" body type
  # Strip an options prefix if present. `restrict,from="10.0.0.0/8" ssh-ed25519
  # AAAA... user@host` is a legitimate and useful authorized_keys line, so it
  # must be accepted — but the type has to be found after the options, not at
  # the start of the line.
  body=$(printf '%s' "$line" | sed 's/^[[:space:]]*//')
  case "$body" in
    "") printf 'empty'; return 0 ;;
    \#*) printf 'comment'; return 0 ;;
    -----BEGIN*PRIVATE\ KEY-----*|*PRIVATE\ KEY-----*)
      printf 'private'; return 0 ;;
    SHA256:*|MD5:*|*:*:*:*:*:*)
      # `ssh-keygen -l` output, or a fingerprint copied from a UI. Looks
      # key-shaped to a human and is not a key.
      printf 'fingerprint'; return 0 ;;
  esac
  # Find the first field that is a known key type; everything before it is
  # options. Note sk-* are FIDO/U2F resident keys and are entirely valid here.
  # ssh-mldsa44-ed25519 (10.76) is the post-quantum type OpenSSH 10.6 brought;
  # Alpine 3.25 has it. The experimental name of 10.4 (…@openssh.com) is refused:
  # 10.6 dropped it, so such a key would lock its owner out.
  type=$(printf '%s' "$body" | tr ' \t' '\n\n' | grep -m1 -xE \
    'ssh-ed25519|ssh-mldsa44-ed25519|ssh-rsa|ssh-dss|ecdsa-sha2-nistp(256|384|521)|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com')
  if [ -z "$type" ]; then printf 'unknown'; return 0; fi
  # The field after the type must be a base64 blob of plausible length. A
  # truncated paste — the single most common real failure, from a terminal
  # that wrapped or a selection that missed the end — is caught here and
  # nowhere else: sshd simply ignores the malformed line.
  local blob
  blob=$(printf '%s' "$body" | tr ' \t' '\n\n' | grep -A1 -xF "$type" | tail -1)
  case "$blob" in
    AAAA*) : ;;
    *) printf 'unknown'; return 0 ;;
  esac
  [ "${#blob}" -lt 60 ] && { printf 'unknown'; return 0; }
  printf '%s' "$blob" | grep -qE '^[A-Za-z0-9+/]+=*$' || { printf 'unknown'; return 0; }
  printf 'ok'
}

# The base64 blob alone, which is the key's identity. Used for de-duplication:
# the same key pasted twice with different comments is one key, and two entries
# for it in authorized_keys is clutter that makes a real review harder.
_ssh_key_blob() {
  printf '%s' "$1" | tr ' \t' '\n\n' | grep -m1 -E '^AAAA[A-Za-z0-9+/]+=*$'
}

# A short human label so the operator can recognise what they pasted before
# committing to key-only login. Uses ssh-keygen when it is present (it is, on
# any Proxmox host — openssh-client is a dependency of the GUI's console) and
# degrades to type plus comment rather than failing.
_ssh_key_label() {
  local line="$1" fp
  if command -v ssh-keygen >/dev/null 2>&1; then
    fp=$(printf '%s\n' "$line" | ssh-keygen -l -f /dev/stdin 2>/dev/null | head -1)
    [ -n "$fp" ] && { printf '%s' "$fp"; return 0; }
  fi
  printf '%s' "$(printf '%s' "$line" | awk '{print $1, $NF}')"
}

# ── VM sizing ─────────────────────────────────────────────────────────────────
_next_vmid() { pvesh get /cluster/nextid 2>/dev/null | tr -d '"' || echo 100; }
VMID=""
CORES=2
RAM=4096
DISK="20G"

# ── Alpine release: the VM's image is built from Alpine's packages (10.43) ──
# Until 10.42 this found the newest Alpine BIOS cloud image on the CDN. Alpine
# published none for x86_64 after 3.24.1, so every new VM started on 3.24.
# lib/alpine-image.sh now builds the image (lib/02); here we only choose the
# branch. ALPINE_VER is the branch until lib/04 reads the exact point release
# from the built image.
# shellcheck source=lib/alpine-image.sh
. "${REPO_DIR}/lib/alpine-image.sh"
# shellcheck source=lib/proxmox-backup.sh
. "${REPO_DIR}/lib/proxmox-backup.sh"
# shellcheck source=lib/logo.sh
. "${REPO_DIR}/lib/logo.sh"
ALPINE_BRANCH="${WASP_ALPINE_BRANCH:-$WASP_ALPINE_BRANCH_DEFAULT}"
wasp_alpine_branch_ok "$ALPINE_BRANCH" \
  || msg_error "WASP_ALPINE_BRANCH='${ALPINE_BRANCH}' is not an Alpine release WASP has been tested on (${WASP_ALPINE_BRANCHES_TESTED})."
wasp_alpine_mirror_ok "$WASP_ALPINE_MIRROR" \
  || msg_error "WASP_ALPINE_MIRROR='${WASP_ALPINE_MIRROR}' must be an https:// URL."
ALPINE_MINOR="${ALPINE_BRANCH#v}"
ALPINE_VER="$ALPINE_MINOR"

# ── Cleanup on error ──────────────────────────────────────────────────────────
_NBD="" _MNT="" _DESTROY_VM=1 WORK_IMG=""
cleanup() {
  set +e
  [[ -n "$_MNT" ]] && { umount "$_MNT/dev" 2>/dev/null; umount "$_MNT/proc" 2>/dev/null
                         umount "$_MNT"      2>/dev/null; }
  [[ -n "$_NBD" ]] && qemu-nbd --disconnect "$_NBD" 2>/dev/null
  # The work image (10.44): lib/07 removes it once imported, so one still here
  # is from a build or an install that stopped (an error, Ctrl-C). It is the
  # VM's whole disk in /tmp, so it goes too. The builder unmounts and
  # disconnects its own nbd device when it is interrupted.
  [[ -n "${WORK_IMG:-}" ]] && rm -f "$WORK_IMG"
  if (( _DESTROY_VM )) && [[ -n "$VMID" ]] && qm status "$VMID" &>/dev/null 2>&1; then
    qm stop "$VMID" --skiplock 2>/dev/null; qm destroy "$VMID" --purge 2>/dev/null
  fi
  # Self-bootstrap cleanup (install.sh, run standalone): remove the
  # temp-extracted repo copy on every exit path, success or failure alike
  # -- nothing from a curl-one-liner run is meant to persist on the host.
  # Never touches a real git clone: _WPVM_BOOTSTRAP_DIR is only ever set
  # when install.sh had to fetch the repo itself in the first place.
  [[ -n "${_WPVM_BOOTSTRAP_DIR:-}" ]] && rm -rf "$_WPVM_BOOTSTRAP_DIR"
}
trap cleanup EXIT

# ── Pre-flight ────────────────────────────────────────────────────────────────
[[ $EUID -eq 0 ]]                || msg_error "Must run as root on the Proxmox host."
[[ -f /etc/pve/pve-root-ca.pem ]] || msg_error "Not a Proxmox VE host."
command -v qm        &>/dev/null || msg_error "'qm' not found."
command -v qemu-nbd  &>/dev/null || msg_error "'qemu-nbd' not found — apt install qemu-utils"
command -v qemu-img  &>/dev/null || msg_error "'qemu-img' not found — apt install qemu-utils"
command -v openssl   &>/dev/null || msg_error "'openssl' not found."

# The host's own kernel (10.59). CVE-2026-98432 is remote code execution through
# any open TCP port, and nothing inside a VM can patch what is under it. Proxmox
# fixed it in 7.0.14-25-pve; the 6.x kernels of Proxmox VE 8 get no fix. A
# warning: the operator plans the host's restart, not this installer.
_host_kernel_open() { # yes when a Proxmox kernel is older than the fixed one
  case "$1" in *-pve) ;; *) echo no; return ;; esac
  printf '%s\n' "$1" | awk -F'[.-]' '{ v = $1 * 1e9 + $2 * 1e6 + $3 * 1e3 + $4; print (v < 7000014025 ? "yes" : "no") }'
}
if [[ "$(_host_kernel_open "$(uname -r)")" == yes ]]; then
  msg_warn "This Proxmox host runs kernel $(uname -r), open to CVE-2026-98432:"
  msg_warn "  remote code execution through any TCP port it listens on (8006, 22)."
  msg_warn "  Fixed in 7.0.14-25-pve. Update the host, then restart it. Proxmox VE 8"
  msg_warn "  has no fixed kernel: move to 9. Until then keep the host off open networks."
fi
# The image builder (lib/vendor/alpine-make-vm-image) also needs these. All
# are on a stock Proxmox host; a missing one is named here rather than ten
# lines into a half-built image.
command -v rsync     &>/dev/null || msg_error "'rsync' not found — apt install rsync"
command -v sfdisk    &>/dev/null || msg_error "'sfdisk' not found — apt install fdisk"
command -v mkfs.ext4 &>/dev/null || msg_error "'mkfs.ext4' not found — apt install e2fsprogs"
wasp_alpine_branch_on_mirror "$ALPINE_BRANCH" \
  || msg_error "Alpine ${ALPINE_BRANCH} is not reachable at ${WASP_ALPINE_MIRROR} (no ${ALPINE_BRANCH}/main index). Check this host's internet access, or set WASP_ALPINE_BRANCH to a branch the mirror has."

# ── Container tags must actually exist ───────────────────────────────────────
# LEARNED FROM A REAL FAILED INSTALL. The WordPress tag was set to
# 6.9.6-php8.4-apache by reasoning from the WordPress *release* history --
# but the Docker library only builds a specific set of version+variant
# combinations, so that tag never existed. Nothing noticed until the in-VM
# stages had been running for fifteen minutes and podman finally said
# "manifest unknown", by which point a VM had been created, a disk imported,
# and the operator had been waiting for a site that was never going to come up.
#
# Checking the tag resolves is a two-second HTTP request. Doing it here turns
# that fifteen-minute mystery into an immediate, specific error naming the tag.
#
# It fails CLOSED on a definite 404 (the tag really is not there) and only
# WARNS if the registry is unreachable or rate-limits us -- an install should
# not be blocked because Docker Hub is having a bad day, or because this host
# reaches the registry through a proxy this check does not know about.
_tag_exists() {   # namespace repo tag  ->  0 ok, 1 definitely missing, 2 unknown
  local ns="$1" repo="$2" tag="$3" code
  code=$(curl -fsS -o /dev/null -w '%{http_code}' --max-time 8 \
    "https://hub.docker.com/v2/repositories/${ns}/${repo}/tags/${tag}/" 2>/dev/null) || code="000"
  case "$code" in
    200) return 0 ;;
    404) return 1 ;;
    *)   return 2 ;;
  esac
}

_check_image_tags() {
  local payload_wp payload_squid unknown=0
  payload_wp=$(sed -n 's|^WP_IMAGE="docker.io/wordpress:\(.*\)"|\1|p' \
    "${REPO_DIR:-.}/payload/install-wordpress.sh" 2>/dev/null | head -1)
  payload_squid=$(sed -n 's|.*docker.io/ubuntu/squid:\([a-zA-Z0-9._-]*\).*|\1|p' \
    "${REPO_DIR:-.}/payload/stages/09-crowdsec-and-backup.sh" 2>/dev/null | head -1)

  if [[ -n "$payload_wp" ]]; then
    _tag_exists library wordpress "$payload_wp"
    case $? in
      0) msg_ok "Image tag verified: wordpress:${payload_wp}" ;;
      1) msg_error "wordpress:${payload_wp} does not exist in the registry. The install would fail ~15 minutes in with 'manifest unknown'. Check https://hub.docker.com/_/wordpress/tags for a real tag and correct WP_IMAGE in payload/install-wordpress.sh." ;;
      2) unknown=1 ;;
    esac
  fi

  if [[ -n "$payload_squid" ]]; then
    _tag_exists ubuntu squid "$payload_squid"
    case $? in
      0) msg_ok "Image tag verified: ubuntu/squid:${payload_squid}" ;;
      1) msg_error "ubuntu/squid:${payload_squid} does not exist. Canonical's scheme is <squid>-<ubuntu>_<channel> (e.g. 6.6-24.04_edge) or plain 'latest'. Correct SQUID_IMAGE in payload/stages/09-crowdsec-and-backup.sh." ;;
      2) unknown=1 ;;
    esac
  fi

  [[ $unknown -eq 1 ]] && msg_warn "Could not reach the registry to verify image tags — continuing. If the install later dies with 'manifest unknown', a pinned tag is wrong."
  return 0
}
_check_image_tags

