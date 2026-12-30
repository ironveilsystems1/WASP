#!/bin/sh
# =============================================================================
# wasp-menu.sh — one front door to the WASP tooling
# =============================================================================
# A task-grouped menu over the ~20 operator tools, so nobody has to remember
# which flag does what. Built for the way this box is actually operated:
#
#   - Pure POSIX sh, ZERO new packages. It runs in the `qm terminal` console
#     (where root operates and CANNOT paste) and over SSH for admins, on any
#     terminal, with no whiptail/dialog/ncurses dependency to add to a hardened
#     VM. Adding a TUI toolkit or a web UI for a menu would spend the
#     minimal-surface budget this whole project is built to protect.
#
#   - It is a teaching tool as much as a launcher: EVERY action prints the exact
#     command it is about to run before running it. A tech learns the command by
#     watching; an engineer confirms nothing surprising happens and can skip the
#     menu next time. Nothing here does anything you could not do by typing the
#     command yourself — it just means you do not have to remember it.
#
#   - Guardrails match the audience without splitting into two programs:
#     destructive or high-impact actions (rotate, update, restore, purge) are
#     marked [!] and require typing 'yes'. Everything else runs on a keystroke.
#
# This launches the tools; it does not reimplement them. If a tool changes, its
# entry here keeps working because it just calls the tool.
# =============================================================================
set -u

BIN=/usr/local/bin
IS_TTY=0; [ -t 0 ] && [ -t 1 ] && IS_TTY=1

# ── colours, unless the terminal cannot or the person said no ───────────────
# 10.61: this asked tput, which comes with ncurses, which WASP does not install:
# the menu had never shown a colour on a real VM. TERM says enough.
_col=1; case "${TERM:-dumb}" in dumb|unknown) _col=0 ;; esac
if [ -t 1 ] && [ "$_col" = 1 ] && [ -z "${NO_COLOR:-}" ]; then
  B=$(printf '\033[1m'); DIM=$(printf '\033[2m'); R=$(printf '\033[0m')
  GRN=$(printf '\033[32m'); YEL=$(printf '\033[33m'); RED=$(printf '\033[31m')
  CYN=$(printf '\033[36m')
else
  B=''; DIM=''; R=''; GRN=''; YEL=''; RED=''; CYN=''
fi

# ── privilege: most tools need root; elevate once via doas if available ──────
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "wasp-menu must run as root (or via doas)." >&2
  exit 1
fi

# ── a run helper: show the command, (confirm if destructive), then run ──────
# usage: run "<label>" "<danger 0|1>" <tool> arg arg...
# The <tool> is a bare script name; run() resolves it under $BIN so the menu
# does not depend on $BIN being in PATH (it often is not in a bare console).
_ABOUT=''; _HIDE=''; _JUMP=''
run() {
  _label="$1"; _danger="$2"; _tool="$3"; shift 3; _rc=''
  case "$_tool" in *.sh) [ -x "$BIN/$_tool" ] || { _missing "$_tool"; _ABOUT=''; return 0; } ;; esac
  # Resolve to an absolute path if it is one of our tools; otherwise run as-is.
  if [ -x "$BIN/$_tool" ]; then _exe="$BIN/$_tool"; else _exe="$_tool"; fi
  echo ""
  printf '%s%s%s\n' "$B" "$_label" "$R"
  [ -n "$_ABOUT" ] && { _wrap "$_ABOUT"; _ABOUT=''; }
  _shown="$*"
  # A pasted key is not printed back.
  [ -n "$_HIDE" ] && _shown="${_shown%"$_HIDE"}(hidden)"
  printf '%s$ %s %s%s\n' "$DIM" "$_tool" "$_shown" "$R"
  if [ "$_danger" = "1" ]; then
    printf '%s[!] This changes something.%s Type %syes%s to go ahead, or Enter to leave it: ' \
      "$RED" "$R" "$B" "$R"
    read -r _c
    case "$_c" in
      yes|YES) : ;;
      *) echo "    Skipped."; _pause; return 0 ;;
    esac
  fi
  echo "$DIM----------------------------------------$R"
  # shellcheck disable=SC2068
  "$_exe" "$@"
  _rc=$?
  echo "$DIM----------------------------------------$R"
  [ "$_rc" -eq 0 ] && printf '%s[ok] done%s\n' "$GRN" "$R" \
                   || printf '%s[!!] exited %s%s\n' "$YEL" "$_rc" "$R"
  _means "$_tool" "$_rc" "$@"
  _pause
}

# Prompt for one argument. Returns non-zero (and prints nothing) if left blank,
# so a caller can abort cleanly rather than run a tool with a missing operand.
ask() { # prompt varname
  printf '  %s: ' "$1"
  read -r _ans
  [ -n "$_ans" ] || { echo "    (nothing entered — cancelled)"; return 1; }
  eval "$2=\$_ans"
  return 0
}

# Which release 23/24 use. Unlike ask(), blank is the common answer: the newest.
_release_arg() {
  printf '  Release: Enter for the newest from GitHub, or a file/directory on this VM: '
  read -r _a
}

_pause() { [ "$IS_TTY" = 1 ] && { printf '\n%spress Enter%s' "$DIM" "$R"; read -r _; }; }

_missing() { # tool
  printf '%s  %s is not installed on this VM.%s\n' "$YEL" "$1" "$R"
  _pause
}

_have() { [ -x "$BIN/$1" ]; }

# ── headers ─────────────────────────────────────────────────────────────────
_banner() {
  clear 2>/dev/null || true
  _ver="unknown"
  # Strip surrounding quotes with sed, not `tr -d` with nested shell quotes:
  # the concatenated `tr` form can degrade into an invalid character range.
  [ -r /etc/wp-install/vars.sh ] && _ver=$(sed -n 's/^WASP_VERSION=//p' /etc/wp-install/vars.sh | sed -e 's/^["'\'']//' -e 's/["'\'']$//' | head -1)
  printf '%s┌────────────────────────────────────────────────────┐%s\n' "$CYN" "$R"
  printf '%s│%s  %sWASP operator menu%s   build %s\n' "$CYN" "$R" "$B" "$R" "${_ver}"
  printf '%s└────────────────────────────────────────────────────┘%s\n' "$CYN" "$R"
  # A one-line health pulse at the top so the operator sees state before acting.
  if _have validate-wordpress.sh; then
    _h=$(validate-wordpress.sh --check 2>/dev/null | head -1)
    case "$_h" in
      *OK*|*ok*)     printf '  health: %s%s%s\n' "$GRN" "$_h" "$R" ;;
      *WARN*|*warn*) printf '  health: %s%s%s\n' "$YEL" "$_h" "$R" ;;
      *CRIT*|*crit*) printf '  health: %s%s%s\n' "$RED" "$_h" "$R" ;;
      *)             [ -n "$_h" ] && printf '  health: %s\n' "$_h" ;;
    esac
  fi
}

# =============================================================================
#  GUIDANCE LAYER — help cards, and a guided path for a first-time operator
# =============================================================================
# WHY THIS IS NOT A TUI
#
# The obvious way to make a menu friendly is whiptail, the way the Proxmox
# community scripts do it. That would mean the `newt` package and its ncurses
# dependencies on every hardened VM, to draw boxes. This project spends its
# surface budget on things that defend the site, so the guidance is built out
# of the same POSIX sh and ANSI the rest of the menu already uses.
#
# What a first-time operator actually lacks is not arrow keys. It is knowing
# which option to pick, what it will ask, and what a correct answer looks
# like. That is text, and text is free.
#
#   ?N   on any menu  -> a card for option N: what it does, when to use it,
#                        what it will ask, and a worked example
#   ?    on any menu  -> what the whole menu is for and where to start
#
# Every card answers the same four questions in the same order, so an
# operator learns the shape once.
# =============================================================================

_rule() { printf '%s──────────────────────────────────────────────────────────────%s\n' "$DIM" "$R"; }

_card() {   # $1 = title; body on stdin
  clear 2>/dev/null || true
  printf '%s┌──────────────────────────────────────────────────────────────┐%s\n' "$CYN" "$R"
  # No right border on the title line. printf's %-58s pads by BYTES, and the
  # em-dash in these titles is three bytes for one column, so a padded box
  # closes two characters short on exactly the titles that use one. _banner
  # has always left this edge open for the same reason; match it.
  printf '%s│%s  %s%s%s\n' "$CYN" "$R" "$B" "$1" "$R"
  printf '%s└──────────────────────────────────────────────────────────────┘%s\n' "$CYN" "$R"
  echo ""
  cat
  echo ""
  _pause
}

# Read a selection, intercepting help requests. Sets `c`, the variable every
# submenu already dispatches on. After a card is shown, `c` is cleared so the
# caller's loop falls through its case and redraws the menu -- which means no
# submenu needed its dispatch touched to gain help.
_sel() {    # $1 = help key prefix for this menu
    _pfx="$1"
    # Find (home) picks the option for you, once.
    [ -n "${_JUMP:-}" ] && { c="$_JUMP"; _JUMP=''; return 0; }
    while :; do
        printf '\n  select  %s(b back,  ?N = help on option N,  ? = about this menu)%s : ' "$DIM" "$R"
        read -r c || { c=q; return 0; }
        case "$c" in
            '?'|h|H|help) _help "${_pfx}.menu"; c=''; return 0 ;;
            '?'*)         _help "${_pfx}.${c#\?}"; c=''; return 0 ;;
            *)            return 0 ;;
        esac
    done
}

_help() {
  case "$1" in

  # ── Health ────────────────────────────────────────────────────────────────
  health.menu) _card "Health & status — start here" <<'EOF'
  Everything in this menu is READ-ONLY. Nothing changes the site, so you can
  run any of it on a live production VM without a maintenance window.

  Where to start:
    New VM you just built ........ 2 (full validation)
    Something feels wrong ........ 1 (quick check), then 2
    Handing the VM to a client ... 3 (a report you can send)
    Site is slow or erroring ..... 4, then 5
EOF
    ;;
  health.1) _card "1 — Quick health check" <<'EOF'
  WHAT IT DOES
    Runs about a dozen fast probes: containers running, WordPress answering,
    database reachable, certificate valid. Takes a few seconds.

  WHEN TO USE IT
    As a first look when something seems wrong, or in a script -- it sets an
    exit code, so `validate-wordpress.sh --check && echo ok` works.

  WHAT IT ASKS YOU
    Nothing. It runs immediately.

  EXAMPLE
    Just press 1. You want a line reading OK. WARN means degraded but
    serving; CRIT means the site is down or a control has failed open.
EOF
    ;;
  health.2) _card "2 — Full validation (~45 checks)" <<'EOF'
  WHAT IT DOES
    The complete suite: every hardening control, the firewall, egress, MFA,
    backups, mail, TLS, file permissions. One to two minutes.

  WHEN TO USE IT
    After building a VM, after any update, and before handing a site to a
    client. This is the check that decides whether the VM is fit to hand over.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 2 and read the FAIL lines. Each one names the control and tells you
    the command that fixes it. It does not stop at the first failure -- you
    get the whole picture in one pass.
EOF
    ;;
  health.3) _card "3 — Full test report (send-able)" <<'EOF'
  WHAT IT DOES
    Runs the validation suite and writes a single file you can send to a
    client or keep as commissioning evidence.

  WHEN TO USE IT
    At handover, or when a client asks "is it secure?" and wants something
    on paper.

  WHAT IT ASKS YOU
    Nothing. It prints the path of the report when it finishes.

  EXAMPLE
    Press 3, then copy the report off the VM with scp. Note the -O flag:
      scp -O admin@10.20.101.10:/tmp/wasp-testreport-* .
EOF
    ;;
  health.4) _card "4 — Container / WordPress health" <<'EOF'
  WHAT IT DOES
    Checks the WordPress container specifically: HTTP responding, PHP
    executing, the database name resolving, database auth working, and a real
    query returning. Five separate things that all present as "site down".

  WHEN TO USE IT
    The site is erroring and you need to know WHICH layer broke.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 4. If PHP executes but the query fails, the problem is the database
    or its credentials, not WordPress.
EOF
    ;;
  health.5) _card "5 — Database health" <<'EOF'
  WHAT IT DOES
    Checks MariaDB: running, accepting connections, the WordPress database
    present, and table integrity.

  WHEN TO USE IT
    After option 4 points at the database, or after an unclean shutdown.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 5. A healthcheck stuck at "starting" forever is a known quirk of
    running containers without systemd -- if queries work, the database is
    fine regardless of what the status column says.
EOF
    ;;

  health.6) _card "6 — HTTPS certificate (www too)" <<'EOF'
  WHAT IT DOES
    Connects to the site from outside as a browser would — the bare domain
    AND www — and checks each certificate: days left, the chain (the
    intermediate the proxy must send), and that it covers that name.

  WHEN TO USE IT
    A visitor reports a security warning, after changing the proxy host, or
    when the daily check (09:00) mails. That mail comes at 14 days left, when
    a browser would refuse the certificate, or when the site cannot be
    reached at all.

  WHAT IT ASKS YOU
    Nothing. Certificates are the proxy's job; this only observes them.
    The VM's VLAN cannot reach the public address? Point the check at the
    proxy's inside address: TLS_CHECK_ADDR=10.x.x.x in vars.sh.

  EXAMPLE
    "www.example.com — ✗ browsers will refuse it: hostname mismatch -- the
     certificate does not cover www.example.com".
EOF
    ;;
  health.7) _card "7 — Is the database ready yet?" <<'EOF'
  WHAT IT DOES
    Waits, up to 120 seconds, until WordPress could connect: its own database
    user, its own database, InnoDB answering a query. Says how long it took.

  WHEN TO USE IT
    Just after a reboot, when the site says "Error establishing a database
    connection". At boot WordPress waits for exactly this (up to 120s), so
    the message should not appear; if it does, this says whether the
    database is still starting or something is wrong.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "MariaDB ready for WordPress after 14s". Not ready after 120s: option 5.
EOF
    ;;

  # ── Backup ────────────────────────────────────────────────────────────────
  backup.menu) _card "Backup & restore — the one to get right" <<'EOF'
  A backup you have never restored is a hope, not a backup. This menu is
  ordered so you can prove recovery rather than assume it.

  First time on a new VM, in order:
    2 ... is off-site configured at all?
    7 ... if not, this tells you exactly what is missing
    1 ... take a backup now
    4 ... prove you can actually get it back  <- the one people skip

  [!] marks actions that change or replace data. They ask you to type 'yes'.
EOF
    ;;
  backup.1) _card "1 — Run a backup now" <<'EOF'
  WHAT IT DOES
    Dumps the database, compresses it, and writes it locally -- then pushes a
    copy off-VM if off-site backup is configured.

  WHEN TO USE IT
    Before any change you might regret: an update, an import, a plugin
    install, editing wp-config.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 1. If it says the local backup succeeded but the OFF-VM copy
    failed, you are not protected against losing the VM. Use option 7.
EOF
    ;;
  backup.2) _card "2 — Off-site backup status" <<'EOF'
  WHAT IT DOES
    Reports whether backups are leaving this VM, where they go, and when the
    last one succeeded.

  WHEN TO USE IT
    First thing on any VM you have inherited or just built.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 2. "Off-VM backup is not configured" means every backup you have is
    on the same disk as the site. That is the single most common gap on a
    freshly built VM, and it is the one that matters when a host dies.
EOF
    ;;
  backup.3) _card "3 — List off-site backups" <<'EOF'
  WHAT IT DOES
    Lists what is actually in the remote bucket, with dates and sizes.

  WHEN TO USE IT
    To confirm backups are arriving, and to pick one before a restore.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 3. Check the newest date against today. A list that stops three
    weeks ago means backups have been failing silently for three weeks.
EOF
    ;;
  backup.4) _card "4 — [!] Prove offsite recovery (restore drill)" <<'EOF'
  WHAT IT DOES
    Pulls a real encrypted backup from remote storage, decrypts it with your
    recovery key, and verifies it restores. This is the only step that proves
    recovery works end to end.

  WHEN TO USE IT
    Once per VM at commissioning, and periodically after. Until you have run
    it, off-site recovery is an assumption.

  WHAT IT ASKS YOU
    Your recovery key, and confirmation ('yes'). It restores into a scratch
    area, NOT over the live site.

  EXAMPLE
    Have the recovery key to hand before you start -- it is not stored on
    this VM on purpose. If you cannot find it, that IS the finding.
EOF
    ;;
  backup.5) _card "5 — [!] Restore from backup" <<'EOF'
  WHAT IT DOES
    Replaces the live database with a backup. This is destructive and real.

  WHEN TO USE IT
    After a bad update, a failed import, or a compromise -- when you want the
    site back as it was.

  WHAT IT ASKS YOU
    Which backup, your recovery key if the backup is encrypted, and
    confirmation ('yes').

  EXAMPLE
    Run option 1 FIRST. Restoring replaces the current state, and if the
    restore turns out to be the wrong backup you will want the one you just
    overwrote.
EOF
    ;;
  backup.6) _card "6 — Self-test (local restore)" <<'EOF'
  WHAT IT DOES
    Takes a backup and restores it into a scratch database to prove the
    backup/restore machinery works. Does not touch the live site.

  WHEN TO USE IT
    A safe rehearsal when you are not ready to run the full off-site drill
    (option 4), or to check the local half after changing backup settings.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 6. It proves the mechanism, not your off-site copy. Option 4 is the
    one that proves you could survive losing this VM.
EOF
    ;;
  backup.7) _card "7 — Why is nothing off-VM?" <<'EOF'
  WHAT IT DOES
    Diagnoses off-site backup: credentials present, destination reachable,
    bucket writable, encryption key set. Names the specific missing piece.

  WHEN TO USE IT
    Whenever option 2 says off-site is not configured or not working.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 7. It will tell you which of credentials / destination / key is
    missing, and options 8 and 9 set those.
EOF
    ;;
  backup.8) _card "8 — Replace storage credentials" <<'EOF'
  WHAT IT DOES
    Sets the access key and secret for your object storage (S3, Backblaze B2,
    Wasabi, MinIO -- anything S3-compatible).

  WHEN TO USE IT
    First-time setup, or after rotating keys at the provider.

  WHAT IT ASKS YOU
    Access key ID, then secret access key. The secret is not echoed.

  EXAMPLE
    Access key ID      : AKIA2XYZEXAMPLE7PQ4R
    Secret access key  : (typed, not shown)
    Use a key scoped to ONE bucket with write-but-not-delete if your
    provider supports it. A backup key that can delete is a ransomware target.
EOF
    ;;
  backup.10) _card "10 — Offsite is the hypervisor's" <<'EOF'
  WHAT IT DOES
    Records that this VM's offsite copies are made by the hypervisor — a
    Proxmox Backup Server, a vzdump job to other storage — not by this VM.
    Backups then stop reporting "Off-VM backup copy FAILED" (and mailing it),
    and status, the weekly report, triage and the WASP Hive say where the
    copies are made.

  WHEN TO USE IT
    Only when that is true. It is your statement: nothing on this VM can see
    the hypervisor's copies, so prove they restore there.

  WHAT IT ASKS YOU
    Where and how, in a few words (shown in every report). 'off' undoes it.

  EXAMPLE
    "PBS on the backup host, nightly, 30 days kept".
EOF
    ;;
  backup.11) _card "11 — Backed up by Proxmox (PBS)" <<'EOF'
  WHAT IT DOES
    Records that a Proxmox backup job copies this VM (to a Proxmox Backup
    Server, or vzdump to other storage), and sets the guest agent to tell
    the VM each time a backup runs. From then on the backup checks here --
    status, verify, the validation, the self-test, the weekly report and
    the Hive -- show when Proxmox last backed this VM up, and fail if a
    backup is late. The database dumps on this VM are on the disk Proxmox
    copies, so they leave with each backup.

  WHEN TO USE IT
    On any VM a Proxmox backup job covers. Prefer it to 10: 10 is a note
    nobody can check; this is checked at every backup.

  WHAT IT ASKS YOU
    Where the backups go; whether that copy is kept away from this Proxmox
    host (another site, a PBS sync or remote); daily or weekly. Then run a
    backup from Proxmox once and check: option 2.

  EXAMPLE
    "PBS pbs01, datastore wasp" -- off-site: y -- daily.
EOF
    ;;
  backup.12) _card "12 — Record a Proxmox restore test" <<'EOF'
  WHAT IT DOES
    Writes down that a backup of this VM was restored at Proxmox and worked,
    with what you did. Nothing on this VM can restore a Proxmox backup, so
    this is how the test counts: option 4 and the validation report it, and
    ask again after 90 days.

  WHEN TO USE IT
    After restoring the newest backup to a spare VM ID at Proxmox, starting
    it on a network that goes nowhere, and running validate-wordpress.sh on
    its console. Option 4 lists the steps.

  WHAT IT ASKS YOU
    What the test showed, in a few words.

  EXAMPLE
    "restored to VM 9001 in 4 min, validate passed, destroyed".
EOF
    ;;
  backup.9) _card "9 — Change backup destination" <<'EOF'
  WHAT IT DOES
    Sets where backups are written: provider endpoint, bucket, and path.

  WHEN TO USE IT
    First-time setup, or moving a client to different storage.

  WHAT IT ASKS YOU
    An endpoint URL, a bucket name, and a path prefix.

  EXAMPLE
    Endpoint : https://s3.us-west-002.backblazeb2.com
    Bucket   : ironveil-client-backups
    Prefix   : client-a/
    Give every client their own prefix, so one client's restore can never
    reach another's data.
EOF
    ;;

  # ── Security ──────────────────────────────────────────────────────────────
  security.menu) _card "Security & hardening" <<'EOF'
  Options 1-8 are read-only: they report, scan and test. Safe any time.

  Options 10-14 CHANGE hardening. Each says plainly whether it raises or
  lowers protection. The pairs exist because real work sometimes needs a
  control relaxed briefly -- relax it, do the work, put it back.

  Where to start:
    Just built the VM ............ 1, then 3
    Site behaving oddly .......... 5, then 6
    Suspect a compromise ......... 7, then menu 6 (Diagnostics)
    Plugin cannot reach vendor ... 2
EOF
    ;;
  security.1) _card "1 — Hardening status" <<'EOF'
  WHAT IT DOES
    Lists every hardening control and whether it is on: file editing, theme
    and plugin installs, PHP shell functions, XML-RPC, user enumeration, MFA.

  WHEN TO USE IT
    First thing on any VM, and after anyone has been "fixing" something.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 1. Anything showing ALLOWED that you did not deliberately allow is
    worth asking about -- options 11 and 13 put them back.
EOF
    ;;
  security.2) _card "2 — Egress (proxy) status" <<'EOF'
  WHAT IT DOES
    Shows the destination allowlist -- every domain this site is permitted to
    reach. WordPress cannot make outbound connections to anything else.

  WHEN TO USE IT
    When a plugin or theme cannot reach its licence or update server.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 2. To add a vendor, from a shell:
      doas wasp-egress.sh allow .elementor.com --permanent
    Every entry is also a route OUT for a compromised site, so add the
    specific host the log names, not a wildcard you guessed.
EOF
    ;;
  security.3) _card "3 — Test egress is enforced" <<'EOF'
  WHAT IT DOES
    Proves the firewall actually blocks non-allowlisted destinations, by
    removing WordPress's proxy setting and confirming the connection still
    fails. Tests the enforcement, not the configuration.

  WHEN TO USE IT
    At commissioning. A proxy that is merely CONFIGURED can be bypassed by a
    plugin that ignores it; this proves the firewall stops that.

  WHAT IT ASKS YOU
    Nothing. It restores the setting afterwards.

  EXAMPLE
    Press 3. You want it to report that the direct connection was BLOCKED.
EOF
    ;;
  security.4) _card "4 — CrowdSec whitelist" <<'EOF'
  WHAT IT DOES
    Lists the addresses CrowdSec will never ban.

  WHEN TO USE IT
    After locking yourself out, or before testing from a new location.

  WHAT IT ASKS YOU
    Nothing in list mode.

  EXAMPLE
    Press 4. Your office IP and your management overlay belong here. An
    uptime monitor that hits the login page also belongs here, or it will
    eventually ban itself.
EOF
    ;;
  security.5) _card "5 — Plugin vulnerability scan" <<'EOF'
  WHAT IT DOES
    Checks every installed plugin and theme against known vulnerability
    feeds, matched locally -- the plugin list is not sent anywhere.

  WHEN TO USE IT
    Weekly, and always after importing a site you did not build.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 5. An outdated plugin with a known exploit is the single most
    common way a WordPress site is taken over.
EOF
    ;;
  security.6) _card "6 — Malware scan (quick)" <<'EOF'
  WHAT IT DOES
    The high-signal checks: PHP files where PHP never belongs (uploads),
    core files that differ from the pinned image, world-writable files.

  WHEN TO USE IT
    Routinely, and immediately after any import.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 6. A .php file under wp-content/uploads is essentially never
    legitimate -- that finding alone is worth acting on.
EOF
    ;;
  security.7) _card "7 — Malware scan (full)" <<'EOF'
  WHAT IT DOES
    Everything in the quick scan plus signature rules and database analysis:
    injected options, hidden admin users, suspicious scheduled tasks.

  WHEN TO USE IT
    When you suspect a compromise, or after inheriting a site.

  WHAT IT ASKS YOU
    Nothing. Takes a few minutes.

  EXAMPLE
    Press 7. Read the summary counts, but read the findings above them too --
    and remember no scanner detects a backdoor written for this site alone.
EOF
    ;;
  security.8) _card "8 — Verify tooling integrity" <<'EOF'
  WHAT IT DOES
    Checks every WASP tool on this VM against the signed manifest, so you
    know the tools reporting on the site have not themselves been edited.

  WHEN TO USE IT
    Before trusting any other result during an incident.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 8. If this fails, stop and treat every other tool's output as
    unreliable until you know why.
EOF
    ;;
  security.9) _card "9 — [!] Rotate a secret" <<'EOF'
  WHAT IT DOES
    Opens a submenu to rotate WordPress salts, database passwords, or SMTP
    credentials. Verifies the new value works before committing, and rolls
    back if it does not.

  WHEN TO USE IT
    After any suspected exposure, after staff turnover, and after any
    compromise -- rotation is part of recovery, not optional.

  WHAT IT ASKS YOU
    Which secret, and confirmation ('yes').

  EXAMPLE
    Rotating salts logs every user out immediately, including an intruder
    holding a stolen session cookie. That is usually what you want.
EOF
    ;;
  security.10) _card "10 — Theme/plugin uploads: ALLOW (lowers hardening)" <<'EOF'
  WHAT IT DOES
    Turns OFF DISALLOW_FILE_MODS, re-enabling plugin and theme installs from
    inside wp-admin.

  WHEN TO USE IT
    Rarely. The console path (option 12) installs from a file without
    lowering anything, and it is logged.

  WHAT IT ASKS YOU
    Confirmation ('yes'), because this reduces protection.

  EXAMPLE
    If you do use it, put it back with option 11 the moment you are done.
    An admin session an attacker has taken over can install a plugin, and a
    plugin is arbitrary code.
EOF
    ;;
  security.11) _card "11 — Theme/plugin uploads: BLOCK (restores hardening)" <<'EOF'
  WHAT IT DOES
    Turns DISALLOW_FILE_MODS back on: no plugin or theme installs, updates or
    deletions from wp-admin.

  WHEN TO USE IT
    Immediately after finishing whatever needed option 10.

  WHAT IT ASKS YOU
    Nothing -- it raises protection, so it runs on a keystroke.

  EXAMPLE
    Press 11. Afterwards wp-admin shows NO update section at all, even for
    plugins with valid licences. That is the control working, and it is very
    commonly mistaken for an egress fault.
EOF
    ;;
  security.12) _card "12 — Install a theme/plugin ZIP" <<'EOF'
  WHAT IT DOES
    Installs a plugin or theme from a local .zip, recording its SHA-256.
    Works WITHOUT lowering hardening, and it is logged.

  WHEN TO USE IT
    Any commercial theme or plugin: Elementor Pro, BeTheme, Divi -- anything
    not on WordPress.org.

  WHAT IT ASKS YOU
    The path to the zip.

  EXAMPLE
    Get the file onto the VM first:
      scp -O betheme.zip admin@10.20.101.10:/var/lib/wasp-import/incoming/
    then answer:
      /var/lib/wasp-import/incoming/betheme.zip
    Commercial plugins have no published checksums, so "does not verify" is
    the expected and correct answer, not a failure.
EOF
    ;;
  security.13) _card "13 — PHP shell functions: BLOCK (restores hardening)" <<'EOF'
  WHAT IT DOES
    Disables exec, shell_exec, system, passthru and friends in PHP.

  WHEN TO USE IT
    Always, unless a specific plugin genuinely needs them.

  WHAT IT ASKS YOU
    Nothing -- it raises protection.

  EXAMPLE
    Press 13. Most webshells need one of these functions. Turning them off
    makes a whole class of attack inert even if a file is planted.
EOF
    ;;
  security.14) _card "14 — PHP shell functions: ALLOW (lowers hardening)" <<'EOF'
  WHAT IT DOES
    Re-enables PHP's shell execution functions.

  WHEN TO USE IT
    Only when a plugin you trust genuinely requires it, and only for as long
    as that is true.

  WHAT IT ASKS YOU
    Confirmation ('yes').

  EXAMPLE
    If a plugin demands this, consider whether you want that plugin on a
    public site at all. Put it back with option 13 as soon as you can.
EOF
    ;;
  security.17) _card "17 — Is CrowdSec actually blocking?" <<'EOF'
  WHAT IT DOES
    Tests the whole chain live: CrowdSec sees an event, makes a decision, and
    the firewall enforces it. Proves bans actually block rather than just
    being recorded.

  WHEN TO USE IT
    At commissioning, and whenever you doubt the bans are real.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 17. CrowdSec logging a decision that nothing enforces is a very
    quiet failure -- the dashboard looks busy and nobody is being stopped.
EOF
    ;;
  security.19) _card "19 — Open file sharing for 1 hour" <<'EOF'
  WHAT IT DOES
    Lets this VM reach a file-sharing service -- Dropbox, Google Drive,
    OneDrive, WeTransfer, Box or SyncedTool -- through the egress proxy, for
    60 minutes at most. It then closes by itself, whether or not anyone
    remembers, because cron checks every minute.

  WHEN TO USE IT
    A plugin or an import needs to download a file from one of them. For
    wp-import.sh fetch url you do not need this: fetch opens the right service
    for its own download and closes it after.

  WHAT IT ASKS YOU
    The service name(s): dropbox gdrive onedrive wetransfer box syncedtool

  EXAMPLE
    Service : dropbox
    Close it sooner: wasp-egress.sh fileshare close
EOF
    ;;
  security.20) _card "20 — What is open temporarily" <<'EOF'
  WHAT IT DOES
    Lists every temporary egress entry -- one-off allows, file-sharing
    services, maintenance windows, import downloads -- with the minutes each
    has left, who opened it and why.

  WHEN TO USE IT
    Before you leave a site, and whenever a site reached something it should
    not have. The permanent list is in "Egress (proxy) status".
EOF
    ;;
  security.21) _card "21 — Close all temporary egress" <<'EOF'
  WHAT IT DOES
    Closes every temporary entry now, instead of waiting for it to expire.
    The permanent allowlist (theme vendors, WordPress.org) is not touched.

  WHEN TO USE IT
    The download is done, or you opened something by mistake.
EOF
    ;;
  security.22) _card "22 — Send the security report now" <<'EOF'
  WHAT IT DOES
    Runs a fresh vulnerability check and e-mails the weekly security report
    straight away: when the daily vulnerability and malware scans last ran,
    whether they completed, what they found, and what egress is open.

  WHEN TO USE IT
    After setting up mail, to prove reports reach you. After a fix, to send a
    clean report to whoever was told about the finding. It is also sent by
    itself every Monday at 07:15 UTC.

  IF NOTHING ARRIVES
    wp-notify.sh --status, then wp-notify.sh --test.
EOF
    ;;
  security.23) _card "23 — WASP Hive reporting status" <<'EOF'
  WHAT IT DOES
    Shows which WASP Hive this VM reports to, the pinned key, when the last
    report was delivered and, if the last one failed, why.

  WHAT A HIVE IS
    The MSP's fleet console. This VM pushes a summary of its own state every
    15 minutes: health, vulnerabilities, malware, integrity, CrowdSec, backups,
    controls. The Hive never connects to this VM and holds nothing that could.

  IF IT SAYS THE KEY DOES NOT MATCH
    The Hive was re-keyed, or something on the network is in the middle.
    Reports are withheld until you re-enroll (23 → enroll again with the line
    from hive-admin rotate). Do not re-enroll until you know which it is.
EOF
    ;;
  security.24) _card "24 — Join a WASP Hive" <<'EOF'
  WHAT IT DOES
    Enrolls this VM in an MSP's WASP Hive using the line `hive-admin enroll`
    prints on the Hive, and sends the first report.

  WHAT YOU NEED
    The whole line from the Hive: its address, this VM's node name, a token
    and the Hive's key pin. The token can only replace this VM's own report.
EOF
    ;;
  security.25) _card "25 — Path to a WASP Hive (address)" <<'EOF'
  WHAT IT DOES
    Records the address of the WASP Hive this VM reports to, and makes sure
    the firewall lets exactly that connection out. Then it tests it.

  HOW THE CONNECTION WORKS
    wasp-hive-report.sh runs on this VM (not in WordPress), so Squid is not
    involved. Every 15 minutes it makes one HTTPS POST to the Hive; the Hive
    never connects back.
      - Hive on 443 (the default): already allowed, nothing is opened.
      - Hive on another port, with egress restricted: ONE rule is added, to
        that address and port only.
      - A name is resolved once and that address is pinned, so the rule and
        the connection always agree. Re-resolve: wasp-egress.sh hive refresh
    Who answers at that address is proven by the key pin taken at enrollment.

  ALSO NEEDED
    The network between this VM and the Hive must allow it (OPNsense rule
    from this VM's VLAN to the Hive, tcp 443). Then join: Security -> 24.
EOF
    ;;
  security.26) _card "26 — Test the WASP Hive connection" <<'EOF'
  WHAT IT DOES
    Shows the recorded address and firewall rule, checks it matches the
    address this VM enrolled with, asks the Hive for /api/v1/ping, and prints
    the key the Hive presents next to the pin this VM trusts.

  IF THE KEY DOES NOT MATCH
    Reports are being withheld, correctly. Either the Hive was re-keyed (then
    re-enroll with the line from hive-admin rotate) or something is in the
    middle. Find out which before changing anything.
EOF
    ;;
  security.27) _card "27 — AppSec (WAF) status" <<'EOF'
  WHAT IT DOES
    Whether CrowdSec AppSec is inspecting requests, whether its listener is
    answering, CrowdSec's memory against the watchdog threshold, and how many
    times the watchdog has restarted it in the last day.
EOF
    ;;
  security.28) _card "28 — AppSec (WAF): switch ON" <<'EOF'
  WHAT IT DOES
    Every PHP request is checked by CrowdSec before WordPress runs, body
    included, against virtual patches for known plugin CVEs and a few generic
    rules (the "light" set; no OWASP CRS). A match gets 403.

  THE COST — read before switching on
    Memory: CrowdSec 1.8.x has an open report of AppSec memory growing
    without bound (crowdsecurity/crowdsec#4797). CrowdSec stays capped at
    512 MB and is restarted at 448 MB; during a restart (~15 s) requests
    pass uninspected. CPU: 1-5 ms per PHP request. Recommended 2 GB / 2 vCPU.
    Bodies over 128 KiB and uploaded files are not inspected.

  IT ROLLS ITSELF BACK
    If the listener does not come up, or refuses the key, everything it
    changed is undone and CrowdSec is restarted as it was.
EOF
    ;;
  security.29) _card "29 — AppSec (WAF): switch OFF" <<'EOF'
  WHAT IT DOES
    Stops forwarding requests, removes the listener and its firewall rule,
    and restarts CrowdSec and WordPress. CrowdSec goes back to reading logs.
EOF
    ;;
  security.30) _card "30 — Who does Apache think I am?" <<'EOF'
  WHAT IT DOES
    Shows the address WordPress sees for recent visitors through the reverse
    proxy, and flags anything that makes that address wrong: the image's own
    remoteip.conf, forwarding headers set in only some locations, or a
    pre-10.15 proxy declaration.

  WHEN TO USE IT
    wp-admin gives 403 to you but not to the internet, or the access log
    shows the proxy's address instead of real visitors.
EOF
    ;;
  security.31) _card "31 — Repair wp-admin 403 behind the proxy" <<'EOF'
  WHAT IT DOES
    For VMs built with 10.14 or earlier. Those declared the proxy in a way
    that throws away a PRIVATE visitor address, so an administrator coming
    from the LAN or over NetBird looked like the proxy itself and Apache
    refused wp-admin. This switches the declaration to the 10.15 form (still
    one proxy address, never a range), tests the config, and restarts
    WordPress. If the config test fails, nothing is changed.

  HOW TO TELL WHICH 403 YOU HAVE
    Apache's page says "You don't have permission to access this resource."
    That one this fixes. A bare "403 Forbidden" with nothing else is the
    reverse proxy refusing you: your browser reached it from an address its
    admin rule does not allow. Fix that with DNS (README: "Reaching wp-admin
    through the proxy"), not here.
EOF
    ;;
  security.32) _card "32 — Find spam links in the pages" <<'EOF'
  WHAT IT DOES
    Reads every page, post, Elementor template, menu and sidebar widget
    straight from the database and lists links to gambling, pharmacy and
    adult sites, spam titles, spam articles, links hidden with CSS, and spam
    URLs the site announced to search engines. Each finding names the page,
    the Elementor widget to delete, and who last saved it. Changes nothing.

  WHEN TO USE IT
    After importing a site, when a link checker shows odd domains, or when
    the weekly check emails you. Injected links are content, not files: no
    malware scan sees them.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "Elementor widget w1spam1 (text-editor): link to casino-spam.example" —
    open that page with Edit with Elementor, delete that widget, Update.
EOF
    ;;
  security.46) _card "46 — What plugins are compared to" <<'EOF'
  WHAT IT DOES
    Lists every plugin and theme, and what the malware scan compares its
    files with: WordPress.org's published copy, a zip its vendor gave you, or
    only the files as WASP first saw them. Changes nothing.

  WHEN TO USE IT
    After installing or updating a paid plugin. For those that say "as first
    seen", give WASP the vendor's zip of that version:
      doas wasp-known-good.sh vendor plugins/<folder> <file.zip>
    From then on an added or changed file is found, whenever it appeared.
EOF
    ;;
  security.48) _card "48 — Paid plugins vs vendor's zip" <<'EOF'
  WHAT IT DOES
    For each paid or bespoke plugin and theme, says in one line whether its
    files are those of the zip its vendor gave you: "This paid plugin has 3
    file(s) that are not in its vendor's zip", and names them. Changes nothing
    until you give it a zip.

  WHEN TO USE IT
    After updating a paid plugin from wp-admin: WASP then has the zip of the
    old version, and says so. A zip installed with option 12 is kept by itself.

  WHAT IT ASKS YOU
    Whether you want to give it a zip, and if so the plugin's folder and the
    path of the zip on this VM.
EOF
    ;;
  security.49) _card "49 — What is in quarantine, and why" <<'EOF'
  WHAT IT DOES
    Lists every file WASP moved away, what was wrong with it in plain words,
    since when, and the command that puts it back. Changes nothing.
EOF
    ;;
  security.47) _card "47 — Address for security reports" <<'EOF'
  WHAT IT DOES
    Publishes /.well-known/security.txt with an email address and a date a
    year from now. It is where someone who finds a flaw in the site looks for
    whom to tell. Security reviews ask for it.

  WHEN TO USE IT
    Once per site, and again each year: the file expires. Use a mailbox that
    somebody reads. Everybody, spammers included, can see the address.
EOF
    ;;
  security.45) _card "45 — Where links to other sites go" <<'EOF'
  WHAT IT DOES
    Lists every other site the pages, menus, widgets and builder settings
    link to, and asks where each one leads NOW: Cloudflare's family filter
    (adult content and malware), whether the domain still resolves, whether a
    parking or domain-sale service now runs its DNS, and, when
    this VM reports to a WASP Hive with LINKCHECK=1, the registry date and
    what the page there actually is. A domain registered again after the
    page linked to it has a new owner. Changes nothing.

  WHEN TO USE IT
    Runs daily by itself and emails you when something is found. Run it
    after an import, or when a parent, member or customer says a link on
    the site goes somewhere it should not.

  WHAT IT ASKS YOU
    Nothing. Each finding names the page, the words linked and the fix:
      wp-links.sh clean --links <domain>         (preview)
      wp-links.sh clean --links <domain> --apply
    The link goes; the words around it, and the words of the link, stay.
    A domain you found yourself: wp-links.sh destinations --flag <domain>

  EXAMPLE
    "✗ stmarys-church.example — linked as “St Mary's Church” on page
    "Our community" (on the page since 2017-09-20 or earlier); why: the page
    looks like gambling; registered again on 2026-10-01: a new owner".
EOF
    ;;
  security.33) _card "33 — Find broken links" <<'EOF'
  WHAT IT DOES
    Visits this site's pages the way a visitor does, through the reverse
    proxy, one a second, and reports pages, images and files that are missing
    or failing, with the pages that link to them. Certificate problems
    (a www link the certificate does not cover) are reported too. Never
    touches the login, admin or API paths.

  WHEN TO USE IT
    After an import or a redesign, or when someone reports a dead link.
    Online link checkers usually cannot reach a WASP site: it refuses
    requests that do not identify as a browser.

  WHAT IT ASKS YOU
    Nothing. Links to OTHER sites are listed, not checked: this VM may only
    reach the sites it needs. The command to check them from a workstation
    is printed at the end.

  EXAMPLE
    "404 — the page or file does not exist, linked from 2 page(s)".
EOF
    ;;
  security.34) _card "34 — Clean spam out of the pages" <<'EOF'
  WHAT IT DOES
    From the menu: lists what could be cleaned — the spam domains and where
    they are linked (any builder, theme setting, widget or menu), Elementor
    widgets by ID, spam titles, spam articles, revisions holding spam and
    spam entries in the IndexNow log — and the command to clean them.
    Changes nothing.

  WHEN TO USE IT
    After "Find spam links" (32) or a spam alert, to remove what it found.

  WHAT IT ASKS YOU
    Nothing here. The clean-up itself runs from the console, naming each
    thing to remove, previewed first:
      wp-links.sh clean --links <domain>,<domain> --trash <id> \
                        --revisions --indexnow
    --links works for every builder and theme; Elementor widgets can also
    go whole with --widgets <id>, a title with --title <id>="Real title"
      ...then the same with --apply
    Only what you name AND what tests as spam is changed. --apply saves the
    evidence and takes a database backup first. Posts go to the Trash.

  EXAMPLE
    "widget w1spam1 (text-editor) on page 120: casino-spam.example"
EOF
    ;;
  security.35) _card "35 — Outside services embedded" <<'EOF'
  WHAT IT DOES
    Shows which outside services this site's security header lets pages
    load — Google Maps, reCAPTCHA, Google Fonts, YouTube, or an origin you
    added — whether the header is enforcing or only reporting, and whether
    the header Apache is sending now matches the setting.

  WHEN TO USE IT
    A map, a captcha or a font that works on the old host and is missing
    here. The header lets pages load only the site's own files unless a
    service is allowed; the browser blocks the rest without a word.

  WHAT IT ASKS YOU
    Nothing. Changes nothing.

  EXAMPLE
    "google-maps  allowed   the map in a page or footer (frame)".
EOF
    ;;
  security.36) _card "36 — Allow maps/reCAPTCHA/fonts…" <<'EOF'
  WHAT IT DOES
    Adds a service to the security header: google-maps, recaptcha,
    google-fonts or youtube. Rewrites the header for the public pages and
    wp-admin together, checks Apache accepts it (the old file is put back
    if not), restarts WordPress and checks the live header.

  WHEN TO USE IT
    A footer map is missing, or a form fails with "The Captcha field cannot
    be blank". reCAPTCHA also opens the site's outbound path to
    www.google.com, which its server-side check needs.

  WHAT IT ASKS YOU
    The service name(s). Anything else, from the console:
      doas wp-hardening.sh embeds add frame-src https://player.vimeo.com
    Not sure what a site needs? Report first, block nothing:
      doas wp-hardening.sh embeds mode report     ...browse the site...
      doas wp-hardening.sh embeds report          (37)
      doas wp-hardening.sh embeds mode enforce

  EXAMPLE
    "✔ Live header matches: www.google.com allowed for frames".
EOF
    ;;
  security.37) _card "37 — What the header blocked" <<'EOF'
  WHAT IT DOES
    Reads the reports browsers send when the security header blocks
    something, groups them by outside host and kind (script, frame, font…),
    counts them, names the pages, and says which service to allow — or the
    exact 'embeds add' line when it is not one WASP knows.

  WHEN TO USE IT
    After a site is imported, or after 'embeds mode report' and a browse of
    its pages. Also when a client says "part of the page is missing".

  WHAT IT ASKS YOU
    Nothing. Covers the last 7 days; from the console, another window:
      doas wp-hardening.sh embeds report 48      (hours)
    Nobody has visited yet? This reads the site's pages itself:
      doas wp-hardening.sh embeds scan

  EXAMPLE
    "frame  https://www.google.com  14 times on /contact-us/ /
     -> doas wp-hardening.sh embeds allow google-maps".
EOF
    ;;
  security.38) _card "38 — Accept a reviewed scan file" <<'EOF'
  WHAT IT DOES
    Records a file's checksum, who accepted it, when and why. While the
    file is unchanged, scans show it as [ACCEPTED] with that note and do
    not count it: no CRITICAL mail, no daily line. One changed byte and it
    is reported again at full severity, saying it was accepted once.

  WHEN TO USE IT
    Only for a file you have REVIEWED and know to be legitimate — a vendor's
    licence loader, an updater, a template a plugin really does keep in
    uploads — that the scan reports on every run. Compare it with a copy from
    the vendor first. Never to quiet a finding you have not looked at.

  WHAT IT ASKS YOU
    The file and why it is legitimate (both required). A file the last scan
    called CRITICAL also needs --critical, from the console:
      doas wp-malware-scan.sh accept <file> "why" --critical
    Only this site's files; a scan of an import ignores the list.

  EXAMPLE
    "✔ Accepted wp-content/plugins/vendor/loader.php — by admin: encoded
     licence loader, identical to the vendor's 2.4.1 zip".
EOF
    ;;
  security.39) _card "39 — Files accepted from scans" <<'EOF'
  WHAT IT DOES
    Lists every accepted file with who accepted it, when and why, and
    whether it is unchanged, CHANGED since (reported again by scans) or gone.

  WHEN TO USE IT
    Reviewing a site, or when a scan says "accepted once, CHANGED since".
    A legitimate update to an accepted file: review it and accept it again,
    which replaces the entry. To stop accepting one:
      doas wp-malware-scan.sh revoke <file>

  WHAT IT ASKS YOU
    Nothing. Changes nothing.

  EXAMPLE
    "unchanged   wp-content/plugins/vendor/loader.php
                 2026-11-21 by admin: encoded licence loader".
EOF
    ;;
  security.40) _card "40 — Cross-origin headers" <<'EOF'
  WHAT IT DOES
    Shows two headers the security header does not cover, whether each is
    on, and whether the site serves them:
      Opener isolation (Cross-Origin-Opener-Policy, on by default): another
      site that opens this one in a window cannot reach into it. Popups this
      site opens itself — a PayPal checkout, "sign in with Google" — still
      work.
      Hotlink protection (Cross-Origin-Resource-Policy on uploads, off by
      default): see 41.

  WHEN TO USE IT
    After an upgrade to 10.29 (it adds opener isolation), or when a payment
    or sign-in popup stops reporting back. To turn opener isolation off:
      doas wp-hardening.sh headers coop off

  WHAT IT ASKS YOU
    Nothing. Changes nothing.

  EXAMPLE
    "Opener isolation (COOP) on … The site serves exactly this. ✔"
EOF
    ;;
  security.42) _card "42 — SIEM: status and reachability" <<'EOF'
  WHAT IT DOES
    Shows the SIEM manager this VM is allowed to reach, whether that
    firewall rule is live, whether the manager answers on 1514 and 1515,
    whether a wazuh-agent container is running here, and the newest line
    of the security event log (/home/wpuser/wp/logs/wasp-events.log).

  WHEN TO USE IT
    After installing a SIEM agent, or when the manager shows this VM as
    "Never connected" or silent. A port that does not answer is a network
    firewall rule or a manager that is down, not the agent.

  WHAT IT ASKS YOU
    Nothing. Changes nothing.

  EXAMPLE
    "Manager : 192.0.2.20 tcp/1514-1515 … Reach : 192.0.2.20:1514 answers".
EOF
    ;;
  security.43) _card "43 — SIEM: allow the manager only" <<'EOF'
  WHAT IT DOES
    Opens tcp/1514-1515 outbound to one address, the SIEM manager's, as a
    single named firewall rule (wasp:siem) that is live at once and kept
    across reboots. Everything else on those ports stays blocked. Prefer it
    to "egress-allow 1514", which opens the port to every address.

  WHEN TO USE IT
    Before installing a Wazuh agent on a VM with restricted outbound
    traffic, or when the manager moves to a new address (run it again: the
    rule is replaced, not duplicated).

  WHAT IT ASKS YOU
    The manager's IPv4 address. 'none' removes the rule.

  EXAMPLE
    "✔ tcp/1514-1515 allowed outbound to 192.0.2.20 only".
EOF
    ;;
  security.44) _card "44 — SIEM: send a test event" <<'EOF'
  WHAT IT DOES
    Writes one event, type siem.test, to the security event log with a
    unique id, and prints the id. If the SIEM shows it, the whole path
    works: the file, the agent reading it, and the agent's connection.

  WHEN TO USE IT
    Once after setting up the SIEM, and whenever its alerts from this VM
    seem to have stopped.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "✔ Test event written … wasp.type=siem.test wasp.test_id=t1795849200".
EOF
    ;;
  security.50) _card "50 — Map of the attacks, live" <<'EOF'
  WHAT IT DOES
    Draws a world map of where the attacks of the last 24 hours came from,
    with the countries, what was tried and which site, and draws it again
    every 30 seconds. New ones are marked.

  WHEN TO USE IT
    To see what is going on, or to show somebody. The CrowdSec website hides
    alerts over the free account's monthly quota; this asks CrowdSec itself,
    which keeps a week of them.

  WHAT IT ASKS YOU
    Nothing. Ctrl-C ends it. Another period or one site:
      doas wasp-attack-map.sh --since 7d --site example.com

  WHAT CHANGES
    Nothing. The map shows where an address is registered, which is rarely
    where the attacker is.
EOF
    ;;
  security.51) _card "51 — Code lock: what would it stop?" <<'EOF'
  WHAT IT DOES
    Looks for plugins on this site that write outside the uploads folder, and
    says what a code lock would take from them.

  WHEN TO USE IT
    Before switching the lock on.

  WHAT IT ASKS YOU
    Nothing.

  WHAT CHANGES
    Nothing.
EOF
    ;;
  security.52) _card "52 — Code lock: ON" <<'EOF'
  WHAT IT DOES
    Gives the running site its own files read-only: plugins, themes, WordPress
    and .htaccess. A hacked plugin can then not hide code in the others.
    Uploads and known cache folders stay writable. It tries to write
    afterwards, and undoes itself if the site does not answer.

  WHEN TO USE IT
    On a site that is finished and runs well, after number 51.

  WHAT IT ASKS YOU
    A yes. The site is away for a few seconds.

  WHAT CHANGES
    Updates through WASP go on as before. A plugin that rewrites .htaccess or
    its own files can no longer do that: unlock, change it, lock again.
EOF
    ;;
  security.53) _card "53 — Code lock: OFF" <<'EOF'
  WHAT IT DOES
    Lets the running site write to its own files again.

  WHEN TO USE IT
    While you set up a plugin that needs it. Lock again afterwards.

  WHAT IT ASKS YOU
    A yes. The site is away for a few seconds.

  WHAT CHANGES
    A hacked plugin could change other code again until you lock.
EOF
    ;;
  security.54) _card "54 — What the Hive's library has" <<'EOF'
  WHAT IT DOES
    Lists the themes and plugins your WASP Hive keeps for this site, with the
    version there and the version here.

  WHEN TO USE IT
    To see whether a paid theme or plugin has a newer version waiting.

  WHAT IT ASKS YOU
    Nothing.

  WHAT CHANGES
    Nothing.
EOF
    ;;
  security.55) _card "55 — Install from the Hive's library" <<'EOF'
  WHAT IT DOES
    Fetches one theme or plugin from your WASP Hive, checks that it is yours,
    looks for malware in it, and installs it or updates the one here.

  WHEN TO USE IT
    For what WordPress.org does not have: a paid theme, a client's own plugin.
    Upload it to the Hive once instead of copying it to every VM.

  WHAT IT ASKS YOU
    Its name. If it is not signed with your key, also its SHA-256, read on the
    computer you uploaded it from. Not from the Hive's own page: that is the
    machine being checked.

  WHAT CHANGES
    The version here is kept first. If the site does not answer afterwards it
    is put back:  doas wasp-library.sh undo NAME
EOF
    ;;
  security.41) _card "41 — Hotlink protection on/off" <<'EOF'
  WHAT IT DOES
    On: browsers refuse to show this site's uploaded images and files on
    another site's pages. Its own www and bare names count as the same site.
    Off: anyone can embed them. Rewrites the managed block of the header
    file (Apache checks it first; the old file goes back if refused) and
    restarts WordPress.

  WHEN TO USE IT
    Another site shows the client's photos straight from this server, using
    its bandwidth. Search engines and link previews (Facebook, LinkedIn,
    Slack) fetch from their own servers and are not affected.

  WHAT IT ASKS YOU
    on or off. Before turning it on: does a newsletter, or another of the
    client's sites on a different domain, show images from this one? Those
    would show broken.

  EXAMPLE
    "✔  Headers written … ✔  The site now serves them."
EOF
    ;;
  security.18) _card "18 — Report bans to a central LAPI" <<'EOF'
  WHAT IT DOES
    Points this VM's CrowdSec agent at a shared Local API on another host, so
    several sites feed one decision set and a ban learned on one protects all.

  WHEN TO USE IT
    When you run more than one WASP VM behind a common reverse proxy.

  WHAT IT ASKS YOU
    The LAPI URL, a machine login, and a machine password.

  EXAMPLE
    LAPI URL : http://10.20.10.10:8080/
    Login    : wp01-clientname
    Password : (typed, not shown)
    Register the machine on the LAPI host FIRST:
      cscli machines add wp01-clientname --password '<pw>' -f /dev/null
    Passwords cap at 72 characters there -- longer ones are rejected.
EOF
    ;;

  # ── Updates ───────────────────────────────────────────────────────────────
  updates.menu) _card "Updates" <<'EOF'
  Two different questions, often confused:

    Has my pinned version been REBUILT with security fixes?   -> 1
    Is there a NEWER RELEASE than the one I pinned?           -> 22

  Updates run a CVE scan first and refuse to proceed on an incomplete scan
  under the production profile -- "the scanner did not run" is not the same
  as "the scanner found nothing".

  Take a backup (menu 2, option 1) before applying anything.
EOF
    ;;
  updates.1) _card "1 — Check what's available" <<'EOF'
  WHAT IT DOES
    Compares each pinned image against the registry by digest. Finds security
    rebuilds of the version you are already on. Changes nothing.

  WHEN TO USE IT
    Weekly.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 1. "digest up to date" everywhere means you are current on the
    versions you pinned -- which is a different question from option 22.
EOF
    ;;
  updates.2) _card "2 — Current versions / status" <<'EOF'
  WHAT IT DOES
    Shows what is actually running: image versions, digests, container state,
    firewall and bouncer status.

  WHEN TO USE IT
    Before and after any update, and when reporting a problem.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 2. A bouncer line reading "agent-only, reporting to a remote LAPI"
    is normal when the LAPI lives on another host.
EOF
    ;;
  updates.23) _card "23 — What the newest release changes" <<'EOF'
  WHAT IT DOES
    Downloads the newest WASP release from the project (or uses one you name),
    checks it against the signing key pinned on this VM and every
    file against its manifest, then lists what an upgrade would change: tools,
    WordPress mu-plugins, rules, cron lines, and build-time configuration that
    changed upstream (reported, never replaced). Changes nothing.

  WHEN TO USE IT
    Before every upgrade, and to see whether a VM has fallen behind.

  WHAT IT ASKS YOU
    Nothing, usually: press Enter for the newest release. Or give a
    wasp-X.tar.gz you copied over, or the directory you unpacked it into.
    Either way a release that does not verify is refused.

  EXAMPLE
    "~ tool wp-links.sh (+120 −8 lines)" · "+ cron 40 4 * * 2 …"
EOF
    ;;
  updates.24) _card "24 — Upgrade to the newest release" <<'EOF'
  WHAT IT DOES
    The check in 23, then: backs up everything it will touch, installs the
    release's tools, rules and mu-plugins (keeping this VM's login slug and
    two-factor settings), reconciles cron, runs each version's upgrade steps,
    and checks the result. Running it twice changes nothing the second time.

  WHEN TO USE IT
    To bring this VM to a new WASP release. Replaces the blocks of commands
    each release's CHANGELOG used to list.

  WHAT IT ASKS YOU
    Enter for the newest release (or a release on this VM), then to type
    UPGRADE after the plan. It stops if a tool here was edited since it was
    installed: look at that first.

  EXAMPLE
    "This VM now runs WASP 10.18." — undo with 26.
EOF
    ;;
  updates.25) _card "25 — Version and upgrade history" <<'EOF'
  WHAT IT DOES
    Shows the WASP version this VM runs, every upgrade and rollback with its
    date, and the backups a rollback can restore.

  WHEN TO USE IT
    To see where a VM stands before or after an upgrade.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "2026-11-20T09:12:00Z upgrade 10.17 -> 10.18 ok"
EOF
    ;;
  updates.26) _card "26 — Undo the last upgrade" <<'EOF'
  WHAT IT DOES
    Puts back what the last upgrade replaced — tools, mu-plugins, rules,
    cron, staged payload, version — from the backup it took, and removes what
    it added.

  WHEN TO USE IT
    When something stopped working after an upgrade.

  WHAT IT ASKS YOU
    To type ROLLBACK.

  EXAMPLE
    "Rolled back to 10.17."
EOF
    ;;
  updates.27) _card "27 — Next Alpine release: what changes" <<'EOF'
  WHAT IT DOES
    Checks this VM can move from Alpine 3.24 to 3.25 and lists what would
    change: the repositories, room on disk, Podman's database (Podman 6 no
    longer reads BoltDB), netavark's firewall driver, and the packages 3.25
    would upgrade, read without changing anything.

  WHEN TO USE IT
    Before 28. Alpine stops fixing 3.24's community repository (Podman, crun,
    the firewall bouncer) once 3.25 is out.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "apk would change 212 packages, with no conflicts"
EOF
    ;;
  updates.28) _card "28 — Move to the next Alpine release" <<'EOF'
  WHAT IT DOES
    Keeps the repositories and package list, stops cron and the site, moves
    Podman to SQLite if needed, points the repositories at 3.25 and upgrades
    every package. After the reboot a check runs on its own and emails the
    result.

  WHEN TO USE IT
    In a maintenance window, after 27 shows no problems and a Proxmox
    snapshot or backup of this VM exists. The snapshot is the way back.

  WHAT IT ASKS YOU
    To type UPGRADE, then whether to reboot now.

  EXAMPLE
    "Alpine 3.25.0 is installed. The new kernel and Podman run after a reboot."
EOF
    ;;
  updates.29) _card "29 — Alpine release and last OS upgrade" <<'EOF'
  WHAT IT DOES
    Shows the Alpine release and kernel, whether an upgrade waits for its
    reboot, and the last after-reboot check.

  WHEN TO USE IT
    After 28 and its reboot, to see the result.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "ok   containers running: wordpress mariadb crowdsec squid"
EOF
    ;;
  updates.30) _card "30 — Command to update the Proxmox notes" <<'EOF'
  WHAT IT DOES
    Prints one command for the Proxmox host that sets the Build and Alpine
    lines of this VM's notes and adds an Upgraded date. Every other line of
    the notes is kept. The VM cannot change them itself: it holds no Proxmox
    credential.

  WHEN TO USE IT
    After an upgrade (24 or 28), when the notes still show the old build.
    For the whole notes in this release's form, your own text kept:
    wasp-pve-notes.sh full

  WHAT IT ASKS YOU
    Nothing. A VM installed before 10.49 needs its number:
    wasp-pve-notes.sh 500

  EXAMPLE
    "VM 500 notes: Build 10.49, Alpine 3.25.0, Upgraded 2026-12-21"
EOF
    ;;
  updates.22) _card "22 — Newer versions upstream?" <<'EOF'
  WHAT IT DOES
    Asks the registry whether newer RELEASES exist than the versions you
    pinned. Changes nothing.

  WHEN TO USE IT
    Monthly, and when a CVE is announced for something you run.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 22, then apply one component at a time from a console:
      update.sh crowdsec v1.8.1
    Updates are interactive by design and cannot run over `qm guest exec`,
    which gives the prompt no input and silently skips.
EOF
    ;;

  # ── Import ────────────────────────────────────────────────────────────────
  import.menu) _card "Import a site" <<'EOF'
  Importing a site you did not build means running someone else's files and
  database. The order here exists so nothing is executed or served before it
  has been examined.

    1 ... how to get the archive onto this VM
    2 ... look inside it WITHOUT extracting anything
    3 ... extract to staging, outside the web root, non-executable
    4 ... scan the staged files AND the database dump
    then apply, which asks you to type IMPORT

  Take a backup first (menu 2, option 1). Import replaces the database.
EOF
    ;;
  import.1) _card "1 — How to get a backup here" <<'EOF'
  WHAT IT DOES
    Prints the ways to deliver an archive to this VM, with the exact
    commands.

  WHEN TO USE IT
    Before your first import.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    The usual route, from your own machine:
      scp -O backup.zip admin@10.20.101.10:/var/lib/wasp-import/incoming/
    The -O flag is required: there is no SFTP subsystem on this VM.
EOF
    ;;
  import.2) _card "2 — Inspect an archive" <<'EOF'
  WHAT IT DOES
    Reads the archive index and reports what is inside. Extracts NOTHING.

  WHEN TO USE IT
    Always, before extracting. It costs seconds and tells you what you have.

  WHAT IT ASKS YOU
    The archive path.

  EXAMPLE
    /var/lib/wasp-import/incoming/backup.zip
    A cPanel account backup nests the site under <account>/public_html/ and
    carries mail, logs and the panel's own files. A plugin export is a
    different shape. Knowing which you have decides everything after.
EOF
    ;;
  import.3) _card "3 — Extract (bounded staging)" <<'EOF'
  WHAT IT DOES
    Unpacks into a staging area outside the web root, strips the execute bit
    from everything, removes known takeover installers, and collects any
    database dumps it finds.

  WHEN TO USE IT
    After inspecting.

  WHAT IT ASKS YOU
    The archive path.

  EXAMPLE
    /var/lib/wasp-import/incoming/backup.zip
    Nothing here is web-reachable and nothing is executable. If the archive
    holds several dated dumps, it will list them and ask you to keep one --
    picking silently would restore whichever sorted first, not the newest.
EOF
    ;;
  import.4) _card "4 — Scan staged content" <<'EOF'
  WHAT IT DOES
    Runs the malware scanner over the staged files AND inspects the database
    dump for injected admin users, code in option rows, and suspicious
    scheduled tasks -- BEFORE any of it reaches the live site.

  WHEN TO USE IT
    Always, and the import refuses to proceed without it.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 4. Findings do not necessarily stop you: people import compromised
    sites deliberately, to clean them. They stop you importing one by
    ACCIDENT.
EOF
    ;;

  # ── Diagnostics ───────────────────────────────────────────────────────────
  users.menu) _card "Users — getting someone back in" <<'EOF'
  For "I can't get in". Start with 3 (one account in full): it says which
  case it is -- a password, a lockout, a two-factor setup time that ended,
  or a lost device -- and the matching option fixes it.

  Every option asks which account (login, email or user ID, or pick from a
  list) and, for an administrator, that you type their login back to
  confirm the request really came from them. Each of these is the one step
  between a stolen password and a working admin session.

  Nothing here works from the network. That is deliberate.
EOF
    ;;
  users.1) _card "1 — Administrators, and their two-factor" <<'EOF'
  WHAT IT DOES
    Lists every administrator with what they have set up for two-factor,
    how long they have left to set it up, and who is blocked because that
    time ran out. Changes nothing.

  WHEN TO USE IT
    Before a handover, and when someone says the site will not let them in.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "carol ... ✗ not set up, and BLOCKED: the time to set it up ended ...".
EOF
    ;;
  users.2) _card "2 — Everyone who can sign in" <<'EOF'
  WHAT IT DOES
    The same list for every account, editors and shop customers included.

  WHEN TO USE IT
    To find the login of someone who is not an administrator.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "dave  Dave Editor  editor".
EOF
    ;;
  users.3) _card "3 — One account in full" <<'EOF'
  WHAT IT DOES
    Shows one account: role, two-factor and backup codes left, open
    sessions, whether it is locked out (from which address, for how long),
    and whether the Two Factor plugin reset its password itself after too
    many wrong codes. Changes nothing.

  WHEN TO USE IT
    First, for any "I can't get in". It tells you which case it is.

  WHAT IT ASKS YOU
    Which account: a login, an email address, a user ID, or pick from a list.
    Part of a name lists the matches.

  EXAMPLE
    "bob", "bob@example.org" or "7".
EOF
    ;;
  users.4) _card "4 — Reset a password" <<'EOF'
  WHAT IT DOES
    Gets someone a new password one of three ways: WordPress emails them its
    reset link; you are shown a reset link to send them yourself (for when
    the email is not arriving); or a temporary password is set and shown to
    you once, readable over the phone, and they are signed out everywhere.
    Then it checks for anything else that would still stop them: a lockout
    (offers to clear it) or a two-factor setup time that ended (offers more).

  WHEN TO USE IT
    A forgotten password, or one that may be known to someone else (choose
    the temporary password: it signs every session out).

  WHAT IT ASKS YOU
    Which account, which way, and for an administrator their login typed back.

  EXAMPLE
    3, then "kq7ra-m3x9p-tw4hd-8vncz" read out; they change it after signing in.
EOF
    ;;
  users.5) _card "5 — Unlock someone locked out" <<'EOF'
  WHAT IT DOES
    Clears the site's own sign-in lockout after too many failed attempts:
    found from the login log, for each address it came from, and the
    Two Factor plugin's wrong-code delay. Says if CrowdSec is also banning
    the address, which is separate, and how to lift that.

  WHEN TO USE IT
    "Too many failed attempts", once you know it was them. Locked out again
    straight away means someone is still guessing: look before clearing it
    twice.

  WHAT IT ASKS YOU
    Which account, and for an administrator their login typed back.

  EXAMPLE
    "account locked from 203.0.113.9 for 12 more minute(s)" -- Cleared.
EOF
    ;;
  users.6) _card "6 — More time to set up two-factor" <<'EOF'
  WHAT IT DOES
    Gives one account time to set up two-factor, from now: the usual number
    of days, or up to 30. Shows the exact deadline and what to tell them.

  WHEN TO USE IT
    "Two-factor authentication is required" after the right password: their
    setup time ended before they did it. Not for a lost device (use 7).

  WHAT IT ASKS YOU
    Which account, and for an administrator their login typed back. From
    the command line, a number of days: wasp-users.sh mfa-grace carol 3

  EXAMPLE
    "carol has until Tue 1 Dec 2026, 14:05 to set up two-factor."
EOF
    ;;
  users.7) _card "7 — Lost their two-factor device" <<'EOF'
  WHAT IT DOES
    Removes the account's authenticator (and its secret), backup codes and
    security keys, signs it out everywhere, and starts a fresh setup window.
    They sign in with the password alone and set up a new authenticator.

  WHEN TO USE IT
    A lost, wiped or stolen phone and no backup codes. Confirm it is them
    first: this turns the account back into password-only until they
    re-enrol.

  WHAT IT ASKS YOU
    Which account, and for an administrator their login typed back.

  EXAMPLE
    "Two-factor removed for bob ... They have until Tue 1 Dec 2026, 14:05."
EOF
    ;;
  diag.menu) _card "Diagnostics & forensics" <<'EOF'
  Two different jobs:

    Something is broken and you want help ....... 1 or 2 (capture)
    Something is wrong and you suspect intent ... 3 and 4 (forensics)

  If you think the site was compromised, capture BEFORE you clean. Deleting
  the evidence is how an incident becomes unexplainable -- and an attacker
  who got in once gets in again by the same door if you never find it.
EOF
    ;;
  diag.12) _card "12 — Forensics: application passwords" <<'EOF'
  WHAT IT DOES
    Lists every application password: whose, its name, when it was created
    and last used, and from where. Never the passwords themselves.

  WHEN TO USE IT
    After an import or a compromise. Application passwords reach the API
    without the login page or two-factor, and changing an account's password
    does NOT revoke them.

  WHAT IT ASKS YOU
    Nothing. To revoke, from the console:
      wp-forensics.sh app-passwords revoke <user id>      (or: revoke all)

  EXAMPLE
    "Zapier   created 2026-02-02   last used 2026-02-03 from 203.0.113.10"
EOF
    ;;
  diag.1) _card "1 — Capture a session for review" <<'EOF'
  WHAT IT DOES
    Records your terminal session plus diagnostics into one local bundle,
    redacting secrets by value. Uploads nowhere.

  WHEN TO USE IT
    When you want someone else to see what you are seeing.

  WHAT IT ASKS YOU
    Nothing to start. Type exit to stop recording.

  EXAMPLE
    Press 1, reproduce the problem, type exit. It prints the bundle path.
    Read it before sending it anywhere.
EOF
    ;;
  diag.2) _card "2 — Capture current state only" <<'EOF'
  WHAT IT DOES
    Collects diagnostics without recording a session: versions, container
    state, recent logs, configuration, health results.

  WHEN TO USE IT
    For a bug report, or a snapshot before making a change.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 2. Secrets are redacted by value, not by guessing at names.
EOF
    ;;
  diag.3) _card "3 — Forensics: unexpected admins" <<'EOF'
  WHAT IT DOES
    Lists every WordPress administrator with its registration date and
    capabilities.

  WHEN TO USE IT
    Immediately on any suspected compromise, and after inheriting a site.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 3. An administrator you cannot account for is persistence: it
    survives cleaning whatever created it. Check registration dates against
    option 4 -- an account appearing minutes after a suspicious file is one
    event, not two.
EOF
    ;;
  diag.4) _card "4 — Forensics: change timeline" <<'EOF'
  WHAT IT DOES
    Builds a timeline from file timestamps, database changes, backups and
    CrowdSec decisions, so you can see what happened around an event.

  WHEN TO USE IT
    After finding something suspicious, to see what accompanied it.

  WHAT IT ASKS YOU
    Nothing, though it accepts a file or time to centre on.

  EXAMPLE
    Press 4. Be aware of the window: HTTP logs rotate hourly, so anything
    older has file and database timestamps but no request context. A file
    dated two years ago will not have logs explaining how it arrived.
EOF
    ;;
  diag.5) _card "5 — Mail: status" <<'EOF'
  WHAT IT DOES
    Reports SMTP configuration and whether WordPress can send mail.

  WHEN TO USE IT
    When password resets or notifications are not arriving.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 5. Mail being unconfigured is common and mostly harmless -- until
    someone needs a password reset and cannot get one.
EOF
    ;;
  diag.6) _card "6 — Mail: send a test" <<'EOF'
  WHAT IT DOES
    Sends a real test message through the operator relay (the path WASP's
    alerts use) and reports what happened. The client's own server, if the
    site has one, is tested with 15.

  WHEN TO USE IT
    After configuring SMTP, to prove it works.

  WHAT IT ASKS YOU
    The destination address.

  EXAMPLE
    you@yourcompany.com
    Use an address you can actually check. Then look in spam -- delivered but
    filtered is a different problem from not sent, and needs SPF and DKIM
    rather than more debugging here.
EOF
    ;;
  diag.13) _card "13 — Client mail: status" <<'EOF'
  WHAT IT DOES
    Shows where the site's own mail goes: contact forms, password resets and
    notifications. Either the operator relay (the default) or the client's
    own Microsoft 365 or mail server. WASP's security alerts always use the
    operator relay, whatever this says.

  WHEN TO USE IT
    When a client says form enquiries are not arriving, or a Microsoft 365
    secret is about to expire.

  WHAT IT ASKS YOU
    Nothing. The secret and password are never shown.

  EXAMPLE
    Press 13. "Recent messages the client's server did not take" means the
    client's path failed and those messages went through the relay instead.
EOF
    ;;
  diag.14) _card "14 — Client mail: set up" <<'EOF'
  WHAT IT DOES
    Sends the site's mail through the client's own server, so enquiries come
    from their mailbox and land as their own mail. Microsoft 365 goes through
    Graph over HTTPS (no SMTP, no port 25); anything else through SMTP on 587
    or 465 with a password or app password.

  WHEN TO USE IT
    Once per client, after their Microsoft 365 admin has registered the app
    (README: Microsoft 365 for the site's mail), or they have made a Google
    Workspace app password.

  WHAT IT ASKS YOU
    Microsoft 365: tenant ID, application ID, the secret's value and expiry,
    and the mailbox that sends. SMTP: server, port, mailbox and password.

  EXAMPLE
    1, then contoso.onmicrosoft.com, the application ID, the secret, its
    expiry date, forms@contoso.com. It adds the egress it needs by itself.
EOF
    ;;
  diag.16) _card "16 — Form downloads: what is offered" <<'EOF'
  WHAT IT DOES
    Lists the files this site hands out through a form, the job a plugin
    like Gravity Forms is often installed for: a visitor leaves a name and
    email, and gets a brochure. Says whether the folder they live in still
    refuses direct requests, and whether this site's contact handler does
    downloads (05-wasp-contact.php 1.1, WASP 10.37).

  WHEN TO USE IT
    Before putting a download form on a page, or when someone says the
    download no longer works.

  WHAT IT ASKS YOU
    Nothing. Changes nothing.

  EXAMPLE
    "brochure-2026.pdf   482113 bytes  2026-12-09"
    "✔ the folder refuses direct requests (.htaccess)"
EOF
    ;;
  diag.17) _card "17 — Form downloads: offer a file" <<'EOF'
  WHAT IT DOES
    Copies a file on this VM into wp-content/wasp-downloads/, where Apache
    refuses to serve it directly, and prints the form that hands it out.
    The form emails you the visitor's name and email, then gives them a
    link that serves the file and stops working after an hour. Nothing is
    emailed to the visitor: the link is given on screen.

  WHEN TO USE IT
    Replacing Gravity Forms (or another form plugin) that gated a download,
    or adding a new brochure, guide or price list.

  WHAT IT ASKS YOU
    The path of the file on this VM (copy it up with scp first). The name
    must be letters, digits, '.', '_' or '-', of a document, archive, media
    or image type; on the command line, --as renames it on the way in:
      wp-downloads.sh add "/tmp/Brochure 2026.pdf" --as brochure-2026.pdf
    A file from the Media Library stays public at its old address until
    you delete it there; it says so.

  EXAMPLE
    "✔ brochure-2026.pdf is offered through a form", then the form's HTML,
    with <input type="hidden" name="download" value="brochure-2026.pdf">.
EOF
    ;;
  diag.18) _card "18 — Form downloads: prove closed" <<'EOF'
  WHAT IT DOES
    Asks Apache for one of the offered files directly, the way a stranger
    with the address would, and expects to be refused (403). Puts the
    folder's .htaccess back if it is missing, and says if the contact
    handler on this site is too old to hand files out.

  WHEN TO USE IT
    After adding the first file, after an import or restore, and whenever
    a download should not be reachable without the form.

  WHAT IT ASKS YOU
    Nothing. Exit 1 when a file can be fetched directly.

  EXAMPLE
    "✔ a direct request for brochure-2026.pdf is refused (403)"
    "✗ brochure-2026.pdf is served to anyone who asks for it directly (200)"
EOF
    ;;
  diag.15) _card "15 — Client mail: send a test" <<'EOF'
  WHAT IT DOES
    Sends a real message through the client's server, the way a contact form
    would. If the client's server refuses it, it says so and why; the message
    still arrives, through the relay.

  WHEN TO USE IT
    Right after setting it up, and whenever the client changes their mailbox,
    app or password.

  WHAT IT ASKS YOU
    The destination address: one at the client, so they see it arrive.

  EXAMPLE
    office@contoso.com. Then check the sending mailbox's Sent Items: a copy
    there proves Microsoft 365 sent it.
EOF
    ;;
  diag.8) _card "8 — Mail: diagnose" <<'EOF'
  WHAT IT DOES
    Checks the mail path piece by piece: settings, the SMTP plugin, the
    mount, DNS, and whether port 587 on the relay answers. Also names any
    plugin that takes WordPress mail over with its own settings.

  WHEN TO USE IT
    A test message fails, or arrives from the wrong place.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "overrides : fluent-smtp" after an import means the old site's mail
    plugin is sending, to the old host. Deactivate it in wp-admin.
EOF
    ;;
  diag.9) _card "9 — Security alerts: what is emailed" <<'EOF'
  WHAT IT DOES
    Lists every alert, on or off, and who receives them. WordPress emails
    when an administrator is added or removed or signs in from a new
    address; when an administrator's password or email changes; when an
    application password is created or two-factor is turned off; when
    plugins or themes change; and when the site address, admin email,
    registration or default role change. The VM itself emails when the site
    goes down and recovers, when an administrator appears in the database,
    and when plugin files or WASP's tools are modified.

  WHEN TO USE IT
    To see what you will hear about, or to check alerts are set up at all.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Change the recipient:  wasp-alerts.sh to you@example.com,ops@example.com
EOF
    ;;
  diag.10) _card "10 — Security alerts: send a test" <<'EOF'
  WHAT IT DOES
    Sends one alert through WordPress itself, the same path a real one takes.

  WHEN TO USE IT
    After setting alerts up, after changing the recipient, or after any mail
    change.

  WHAT IT ASKS YOU
    Nothing. It goes to the configured recipients.

  EXAMPLE
    Nothing arrives: check spam, then Mail: diagnose.
EOF
    ;;
  diag.11) _card "11 — Security alerts: turn one on or off" <<'EOF'
  WHAT IT DOES
    Turns one alert on or off. The settings live on the VM, outside wp-admin,
    so someone signed in to WordPress cannot switch them off.

  WHEN TO USE IT
    An alert is noise for this site, for example code_change on a site
    whose developer updates plugins daily.

  WHAT IT ASKS YOU
    on or off, then the event name (status lists them), or "all".

  EXAMPLE
    off, code_change
EOF
    ;;
  diag.7) _card "7 — Self-test (full)" <<'EOF'
  WHAT IT DOES
    Exercises the machinery itself: backup and restore, candidate isolation,
    egress enforcement.

  WHEN TO USE IT
    At commissioning, or when you doubt a control.

  WHAT IT ASKS YOU
    Nothing. Takes several minutes.

  EXAMPLE
    Press 7. This tests that the safety nets work, which is a different
    question from whether the site is currently healthy.
EOF
    ;;

  # ── Testing ───────────────────────────────────────────────────────────────
  testing.menu) _card "Testing & validation" <<'EOF'
  Everything here is read-only except 18 (installs the MFA plugin).

  A sensible commissioning order:
    2  ... quick health
    3  ... full validation
    7  ... egress really enforced
    8  ... tooling integrity
    14 ... MFA state
    4  ... full self-test
    21 ... anything still blocking production?
EOF
    ;;
  updates.3) _card "3 — [!] Update everything" <<'EOF'
  WHAT IT DOES
    Updates every component in one pass: WordPress, database, CrowdSec,
    Squid. Each gets its own CVE scan, health check and rollback.

  WHEN TO USE IT
    On a VM you are comfortable with. On one that has been misbehaving,
    update components one at a time (4-8) so you know what moved.

  WHAT IT ASKS YOU
    Confirmation before each component, and a written justification if a
    component has HIGH or CRITICAL vulnerabilities.

  EXAMPLE
    Back up first (menu 2, option 1). Updates are interactive by design --
    run them from a console, not over `qm guest exec`, which gives the
    prompts no input and silently skips every one.
EOF
    ;;
  updates.4) _card "4 — [!] Update WordPress" <<'EOF'
  WHAT IT DOES
    Starts a CANDIDATE container on a private port with a read-only database
    account, proves it is healthy, and only then swaps it into place. The old
    container is kept as the rollback until the new one proves itself.

  WHEN TO USE IT
    When option 1 or 22 shows a newer WordPress.

  WHAT IT ASKS YOU
    Confirmation, plus a justification if the image has open CVEs.

  EXAMPLE
    Afterwards run:  wp-plugins.sh core-update-db
    A new core against an old database schema fails in ways that do not
    announce themselves.
EOF
    ;;
  updates.5) _card "5 — [!] Update database" <<'EOF'
  WHAT IT DOES
    Updates MariaDB, taking a backup and a data-directory snapshot first.

  WHEN TO USE IT
    Least often of all of these, and never casually -- a major version
    upgrades the data directory in place and cannot be undone by swapping
    the image back.

  WHAT IT ASKS YOU
    Confirmation, and the version if you are moving between LTS lines.

  EXAMPLE
    Do this one alone, after everything else is verified, and only with an
    OFF-VM backup you have actually restored (menu 2, option 4). A higher
    version number is not always better supported: stay on LTS lines.
EOF
    ;;
  updates.6) _card "6 — [!] Update CrowdSec" <<'EOF'
  WHAT IT DOES
    Replaces the CrowdSec container, carrying forward the deployment's own
    topology -- an agent-only install stays agent-only and keeps reporting
    to its remote LAPI.

  WHEN TO USE IT
    When your central LAPI is on a newer version than this agent.

  WHAT IT ASKS YOU
    Confirmation, plus justification if CVEs are open.

  EXAMPLE
    A version change migrates config on first start and can take a couple of
    minutes before the API answers. Afterwards, confirm on the LAPI host that
    this machine still has a live heartbeat:  cscli machines list
EOF
    ;;
  updates.7) _card "7 — [!] Update Squid (egress proxy)" <<'EOF'
  WHAT IT DOES
    Replaces the egress proxy container, then re-validates WordPress.

  WHEN TO USE IT
    When a digest check shows a rebuild. Canonical ships security fixes in
    place, so newness here appears as a digest change rather than a new tag.

  WHAT IT ASKS YOU
    Confirmation.

  EXAMPLE
    Afterwards check the allowlist survived (menu 3, option 2) and that
    enforcement still holds (menu 3, option 3).
EOF
    ;;
  updates.8) _card "8 — [!] Update Alpine OS packages" <<'EOF'
  WHAT IT DOES
    Runs apk update and upgrade on the VM itself -- the host side, not the
    containers.

  WHEN TO USE IT
    Monthly, and whenever an Alpine security advisory affects something
    installed here.

  WHAT IT ASKS YOU
    Confirmation.

  EXAMPLE
    This reaches .alpinelinux.org through the egress proxy, so it works
    without opening anything new. Reboot afterwards if the kernel moved.
EOF
    ;;
  import.6) _card "6 — [!] Restore in one go" <<'EOF'
  WHAT IT DOES
    extract → scan → apply → clean up, in one command, stopping only where
    a person has to decide (findings, and the IMPORT confirmation).

  UPDRAFTPLUS
    Copy every file of the backup into the inbox (scp -O backup_* ...) and
    press Enter: the -db.gz and all the zips are taken as ONE site. The set
    is checked first: database present, nothing encrypted, no hostile zip.

  FILES AND DATABASE IN TWO FILES
    A host that exports site.tar.gz and site.sql.gz apart: put both in the
    inbox and press Enter (the two are paired), or name the archive and give
    the dump when asked. From the console:
      doas wp-import.sh restore site.tar.gz --db site.sql.gz
    Already extracted without it:  doas wp-import.sh add-db <id> site.sql.gz

  PLUGINS WASP REPLACES
    Wordfence, login-hiding plugins (WPS Hide Login and the like) and login
    limiters (Limit Login Attempts) are not imported: WASP's scans, CrowdSec,
    its login guard and its own login address cover them, and they conflict.
    Import one anyway:  doas wp-import.sh restore <file> --keep-plugin <slug>

  AFTERWARDS
    The archives and the staging copy are deleted once the site is live.
    Quarantined files and the record of what was imported are kept.
    Keep everything instead: wp-import.sh restore --keep-files
EOF
    ;;
  import.7) _card "7 — List the inbox" <<'EOF'
  WHAT IT DOES
    Lists what is waiting in the inbox, and for an UpdraftPlus backup which
    parts are present and whether the set can be imported.
EOF
    ;;
  import.9) _card "9 — [!] Pull a live site" <<'EOF'
  WHAT IT DOES
    Copies a site that is still online, straight from its old host. The old
    site runs the WASP Site Transfer plugin (10). This VM asks it to build an
    export in short steps, downloads every part, checks each one's SHA-256,
    and tells the old site to delete the export. The files and the database
    land in the import inbox as the pair restore takes.

  WHEN TO USE IT
    The old site is reachable and you can install a plugin on it: no backup
    to download, upload or unpack by hand.

  WHAT IT ASKS YOU
    The old site's https:// address, whether to restore it here at once, and
    the transfer code (Tools > WASP Transfer on the old site), not shown as
    you paste it.

  EXAMPLE
    "database.sql.gz  12 MB, SHA-256 matches" ... "The old site deleted its
    export; the code is used up."
EOF
    ;;
  import.10) _card "10 — The transfer plugin for the old site" <<'EOF'
  WHAT IT DOES
    Shows where the plugin's zip is on this VM and how to copy it to your
    workstation, to upload on the old site (Plugins > Add New > Upload).

  WHAT THE PLUGIN DOES THERE
    Nothing until its administrator creates a transfer code. The code lasts
    24 hours and one transfer, only its hash is kept, and ten wrong codes
    lock it. Remove the plugin when the move is done.
EOF
    ;;
  import.8) _card "8 — Clean up leftover copies" <<'EOF'
  WHAT IT DOES
    Removes a staging set and the archives it came from. After an import
    that happens on its own; this is for imports you abandoned.

  WHAT IS KEPT
    For an imported site: quarantined files and meta/ (evidence). Nothing
    outside the import inbox is ever deleted.

  ALSO AUTOMATIC
    Anything left in the inbox or staging for 30 days is removed by a daily
    job, and logged (syslog: wp-import).
EOF
    ;;
  import.5) _card "5 — [!] Apply the import" <<'EOF'
  WHAT IT DOES
    Backs up the CURRENT site, then replaces its content, plugins, themes and
    database with the staged import. Normalises URLs and the table prefix,
    regenerates salts, clears scheduled tasks. Core, wp-config.php, .htaccess
    and the mu-plugins are NOT imported -- this VM's own are kept, because
    those are exactly where a compromised source hides things that survive a
    content clean.

  WHEN TO USE IT
    After inspect, extract and scan, and not before.

  WHAT IT ASKS YOU
    You must type IMPORT in full. It refuses if the staging set has not been
    scanned, and refuses on CRITICAL findings without --force.

  EXAMPLE
    Run it from a CONSOLE. Over `qm guest exec` the confirmation gets no
    input and it cancels.
    Afterwards: the imported site's USERS replace yours. If none of their
    administrators is an account you hold the password for, make yourself one
    with wp-cli before you close the terminal.
EOF
    ;;
  testing.1) _card "1 — Commission check (guided)" <<'EOF'
  WHAT IT DOES
    Runs the whole read-only validation sequence end to end, in the order
    that makes sense: does it work, is it hardened, can it recover. It does
    NOT stop at the first failure.

  WHEN TO USE IT
    Before handing a VM to a client. This is the single best answer to "is
    this ready?"

  WHAT IT ASKS YOU
    Confirmation to begin. Nothing it runs changes the site.

  EXAMPLE
    Press 1. The one thing it cannot prove for you is OFF-SITE recovery --
    that needs your recovery key and stays a deliberate separate step
    (menu 2, option 4). Until you run that, off-site recovery is an
    assumption rather than evidence.
EOF
    ;;
  testing.12) _card "12 — wp-cli can reach the site" <<'EOF'
  WHAT IT DOES
    Proves wp-cli can actually see WordPress and its database.

  WHEN TO USE IT
    When a plugin or MFA command reports something odd -- this separates
    "wp-cli cannot reach WordPress" from "WordPress says no".

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 12. Those two failures look identical from a command's output, and
    chasing the wrong one wastes an afternoon.
EOF
    ;;
  testing.2) _card "2 — Quick health (exit code)" <<'EOF'
  WHAT IT DOES
    The same quick check as Health menu option 1, but chosen here when you
    care about the EXIT CODE -- for a script or a monitoring probe.

  WHEN TO USE IT
    From cron or a monitor, rather than by hand.

  EXAMPLE
    validate-wordpress.sh --check && echo healthy || echo degraded
EOF
    ;;
  testing.3) _card "3 — Full validation" <<'EOF'
  WHAT IT DOES
    The complete ~45-check suite. Identical to Health menu option 2.

  WHEN TO USE IT
    Commissioning, after updates, before handover.

  EXAMPLE
    Press 3 and read the FAIL lines; each names its own fix.
EOF
    ;;
  testing.4) _card "4 — Self-test: everything" <<'EOF'
  WHAT IT DOES
    Exercises the SAFETY MACHINERY rather than the site: backup and restore,
    candidate isolation during updates, egress enforcement.

  WHEN TO USE IT
    At commissioning. "The site is healthy" and "the safety nets work" are
    different questions, and this answers the second.

  EXAMPLE
    Press 4. Several minutes. Nothing here touches the live site.
EOF
    ;;
  testing.5) _card "5 — Self-test: local restore" <<'EOF'
  WHAT IT DOES
    Backs up and restores into a scratch database to prove the mechanism.

  WHEN TO USE IT
    After changing backup settings, or as a safe rehearsal before the real
    off-site drill.

  EXAMPLE
    Press 5. This proves the machinery. Backup menu option 4 proves you could
    survive losing this VM, which is the harder and more useful claim.
EOF
    ;;
  testing.6) _card "6 — Self-test: candidate isolated" <<'EOF'
  WHAT IT DOES
    Proves that during an update the candidate container cannot write to the
    live database -- it runs against a temporary read-only account.

  WHEN TO USE IT
    At commissioning, or if you doubt an update could corrupt live data.

  EXAMPLE
    Press 6. This is why a failed update rolls back cleanly instead of
    leaving half-migrated data behind.
EOF
    ;;
  testing.7) _card "7 — Egress is really enforced" <<'EOF'
  WHAT IT DOES
    Removes WordPress's proxy setting and confirms outbound connections STILL
    fail -- proving the firewall enforces the boundary, not just the config.

  WHEN TO USE IT
    At commissioning. A plugin that ignores the proxy would otherwise walk
    straight past a perfectly configured allowlist.

  EXAMPLE
    Press 7. You want BLOCKED. The setting is restored afterwards.
EOF
    ;;
  testing.8) _card "8 — Tooling integrity vs manifest" <<'EOF'
  WHAT IT DOES
    Verifies every WASP tool against the signed manifest.

  WHEN TO USE IT
    Before trusting any other result during an incident.

  EXAMPLE
    Press 8. If the tools have been edited, everything else they tell you is
    unreliable -- check this first, not last.
EOF
    ;;
  testing.9) _card "9 — Updates available (no change)" <<'EOF'
  WHAT IT DOES
    Read-only check for newer image digests. Same as Updates menu option 1.

  WHEN TO USE IT
    Weekly, or as part of a commissioning sweep.

  EXAMPLE
    Press 9. Nothing is pulled or changed.
EOF
    ;;
  testing.22) _card "22 — Alpine, the kernel, Podman and the running images" <<'EOF'
  WHAT IT DOES
    Looks at the VM under the site: updates waiting, a new kernel waiting for a
    restart, programs still running from before an update, and known flaws in
    Alpine, Podman and the images now running. Changes nothing.

  WHEN TO USE IT
    It runs every morning and emails what is new. Use this to see it all now, or
    after you have restarted the VM to see that the list is empty.

  EXAMPLE
    Press 22. "[TO DO]" lines come with the command. "[NOT CHECKED]" means a
    check could not finish, which is not the same as a clean result.
EOF
    ;;
  testing.10) _card "10 — Image CVE scan (no change)" <<'EOF'
  WHAT IT DOES
    Scans the images actually running for HIGH and CRITICAL vulnerabilities.

  WHEN TO USE IT
    Monthly, and before handover.

  EXAMPLE
    Press 10. The first run downloads a vulnerability database of several
    hundred MB. If it fails complaining about the database, check disk --
    that error names the DB and means the disk.
EOF
    ;;
  testing.11) _card "11 — Mail path works" <<'EOF'
  WHAT IT DOES
    Diagnoses the whole mail path end to end rather than just reporting
    configuration.

  WHEN TO USE IT
    Before handover -- password resets depend on it.

  EXAMPLE
    Press 11. Mail unconfigured is survivable until someone needs a reset
    and cannot get one.
EOF
    ;;
  testing.15) _card "15 — WordPress core version" <<'EOF'
  WHAT IT DOES
    Reports the version actually SERVED, read from the files on disk rather
    than from the image tag.

  WHEN TO USE IT
    After a core update, and whenever a version claim matters.

  EXAMPLE
    Press 15. The tag and the served version disagree whenever core files
    have not been synced -- a real and silent failure mode. Never trust the
    tag for this question.
EOF
    ;;
  testing.16) _card "16 — WordPress file integrity" <<'EOF'
  WHAT IT DOES
    Compares installed plugins and core against published checksums.

  WHEN TO USE IT
    On any suspected compromise, and after importing a site.

  EXAMPLE
    Press 16. Commercial plugins have no published checksums, so "no
    checksums available" for Elementor Pro or BeTheme is expected, not a
    finding. A MISMATCH on a WordPress.org plugin is a real finding.
EOF
    ;;
  testing.13) _card "13 — [!] Prove OFFSITE recovery" <<'EOF'
  WHAT IT DOES
    The same restore drill as Backup menu option 4: pulls a real encrypted
    backup from remote storage, decrypts it with your recovery key, and
    verifies it restores. It restores into a scratch area, not over the site.

  WHEN TO USE IT
    Once per VM at commissioning, and periodically after. The commission
    check deliberately does NOT run this for you -- it needs your recovery
    key, so it stays a separate, conscious step.

  WHAT IT ASKS YOU
    Your recovery key, and confirmation ('yes').

  EXAMPLE
    Have the key to hand before starting; it is not stored on this VM on
    purpose. If you cannot find it, that IS the finding, and it is better
    found now than during an outage.
EOF
    ;;
  testing.20) _card "20 — Known-defect triage" <<'EOF'
  WHAT IT DOES
    Checks this VM against the known defects of the build it was installed
    from, and tells you which apply, which are already fixed, and what the
    workaround is for the rest.

  WHEN TO USE IT
    When something behaves oddly and you want to know whether it is a known
    issue before investigating it as a new one.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 20. A VM built from an older release can carry defects fixed
    upstream since -- this tells you which, rather than leaving you to
    rediscover them.
EOF
    ;;
  testing.14) _card "14 — MFA / Two Factor status" <<'EOF'
  WHAT IT DOES
    Reports whether the enforcement mu-plugin is installed, whether
    enforcement is on, and whether the Two Factor plugin is active -- three
    separate things that are often confused.

  WHEN TO USE IT
    Any time you need to know whether MFA is actually protecting admins.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 14. The dangerous combination is enforcement ON with the plugin
    NOT active: admins past their grace window cannot enrol and cannot log
    in. It flags that explicitly.
EOF
    ;;
  testing.18) _card "18 — Install Two Factor NOW" <<'EOF'
  WHAT IT DOES
    Installs and activates the Two Factor plugin immediately, rather than
    waiting for the deferred installer to do it after setup completes.

  WHEN TO USE IT
    When you have finished the WordPress setup wizard and do not want to wait
    for the scheduled run.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 18, then check with option 14. If it reports the site is not
    installed yet, finish the setup wizard in a browser first.
EOF
    ;;
  testing.19) _card "19 — Why hasn't MFA installed?" <<'EOF'
  WHAT IT DOES
    Explains the deferred installer's state: whether it has run, what it
    found, and what it is waiting for.

  WHEN TO USE IT
    When MFA was requested at build time but is not active yet.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 19. The usual answer is that the WordPress setup wizard has not
    been completed -- the plugin cannot install before WordPress exists.
EOF
    ;;
  testing.21) _card "21 — Re-test production blockers" <<'EOF'
  WHAT IT DOES
    Re-checks every condition that is currently refusing to certify this VM
    for production, and clears the ones you have fixed.

  WHEN TO USE IT
    After fixing whatever the build flagged, to confirm it is actually clear.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    Press 21. A blocker is recorded when a control could not be verified at
    build time. It stays until re-tested, because an unverified control is
    not the same as a working one.
EOF
    ;;

  # ── Search engines ────────────────────────────────────────────────────────
  seo.menu) _card "Search engines — findable, described, redirected" <<'EOF'
  What an SEO plugin does that a site actually needs, without the plugin:
  a title and description per page (editors set them in each page's
  "Search & sharing" box), sharing tags, the business for Google, noindex
  and sitemap hygiene, and redirects Apache answers before WordPress starts.

  A site that had Yoast, Rank Math, All in One SEO or SEOPress keeps the
  titles and descriptions they wrote: WASP reads them from the database.
  While one of those is still active WASP stays out of its way.

  Where to start:
    After an import or a move ...... 1, then 3 if it names a plugin
    A client's Google listing ...... 5
    Pages that moved ............... 8
EOF
    ;;
  seo.1) _card "1 — Check this site" <<'EOF'
  WHAT IT DOES
    Asks WordPress and the site itself: may search engines index it (the
    "discourage search engines" box left on after a move hides a site from
    Google), is an SEO plugin still in charge, does the sitemap answer, which
    pages have no description or share a title, are the business details
    set, are there redirects in an old plugin, are WASP's redirects live.
    Runs every morning by itself; a hidden site is emailed.

  WHEN TO USE IT
    After every import or move, and when a client asks why they dropped in
    Google.

  WHAT IT ASKS YOU
    Nothing. Read-only.

  EXAMPLE
    "✗ WordPress is set to DISCOURAGE search engines ... Fix: 2"
EOF
    ;;
  seo.2) _card "2 — Let search engines index the site" <<'EOF'
  WHAT IT DOES
    Unticks WordPress's "Discourage search engines from indexing this site"
    (Settings > Reading). The site can be listed again; submitting the
    sitemap in Search Console speeds that up.

  WHEN TO USE IT
    When the check says the site is discouraged: almost always a staging
    copy's setting that came along in a move.

  WHAT IT ASKS YOU
    'yes'.

  EXAMPLE
    "✔ Search engines may index the site"
EOF
    ;;
  seo.3) _card "3 — Hand an SEO plugin over to WASP" <<'EOF'
  WHAT IT DOES
    Brings the redirects in Redirection, Rank Math or Yoast over to Apache,
    then deactivates the SEO and redirect plugins (not deleted: their data
    and settings stay), then checks. From then on WASP serves the titles and
    descriptions they had, from the same database: search listings do not
    change.

  WHEN TO USE IT
    After moving a site that ran one of them. A plugin fewer to update and to
    appear in vulnerability reports.

  WHAT IT ASKS YOU
    Type SWITCH. It says which plugins first.

  EXAMPLE
    "Brought over 14 redirect(s)" "Deactivated: wordpress-seo redirection"
EOF
    ;;
  seo.4) _card "4 — Show the business details" <<'EOF'
  WHAT IT DOES
    What Google reads from the front page: name, type, phone, address,
    opening hours, logo and profiles.

  WHEN TO USE IT
    Before changing them, or when a client's map listing looks wrong.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "hours      Mo-Fr 07:00-18:00"
EOF
    ;;
  seo.5) _card "5 — Set the business details" <<'EOF'
  WHAT IT DOES
    Asks for each detail in turn and writes them as structured data on the
    front page, the way Google reads a business: name, type, phone, public
    email, street, city, state, ZIP, country, opening hours, logo and social
    profiles. Each is checked before anything is saved.

  WHEN TO USE IT
    Once per site; again when the client moves, changes hours or a number.

  WHAT IT ASKS YOU
    Each field, showing what is there now: Enter keeps it, - clears it.
    Hours as days and times, ';' between: Mo-Fr 09:00-17:00; Sa 10:00-14:00.
    Type is one word: LocalBusiness, Restaurant, Dentist, Church...

  EXAMPLE
    Then: https://search.google.com/test/rich-results with the site's address.
EOF
    ;;
  seo.6) _card "6 — Front page title and description" <<'EOF'
  WHAT IT DOES
    What search results show for the site's front page, when the front page
    itself has none.

  WHEN TO USE IT
    When the check says the front page has no description.

  WHAT IT ASKS YOU
    A title (about 60 characters show) and a description (about 155).
    Enter keeps, - clears.

  EXAMPLE
    "Fresh bread in Springfield since 1998. Order online for pickup."
EOF
    ;;
  seo.7) _card "7 — List redirects" <<'EOF'
  WHAT IT DOES
    Every redirect Apache answers: the old path, where it goes, the code.
    A chain (a redirect to a page that is itself redirected) is marked.

  WHEN TO USE IT
    Before adding one, or when a client says an old link goes nowhere.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "301  /old-menu  ->  /menu/"
EOF
    ;;
  seo.8) _card "8 — Add a redirect" <<'EOF'
  WHAT IT DOES
    Sends an old address to a new one with a 301 (moved for good), answered
    by Apache before WordPress starts. Any capitalisation and a trailing
    slash both match; a query string is carried on. A loop is refused, a
    chain warned about, and Apache checks the file before it is used.

  WHEN TO USE IT
    A page renamed or removed during a move, a printed flyer with an old
    link, a domain merge.

  WHAT IT ASKS YOU
    The old path on this site (/old-page), then where it goes now: a path
    (/new-page) or a full https address. Then 'yes'.

  EXAMPLE
    /services/catering-menu  ->  /catering/
EOF
    ;;
  seo.9) _card "9 — Remove a redirect" <<'EOF'
  WHAT IT DOES
    Takes one redirect out of Apache.

  WHEN TO USE IT
    The old address is a real page again, or the redirect was a mistake.

  WHAT IT ASKS YOU
    The old path, as the list shows it. Then 'yes'.

  EXAMPLE
    /old-menu
EOF
    ;;
  seo.10) _card "10 — Bring redirects over from the old plugin" <<'EOF'
  WHAT IT DOES
    Copies the plain redirects from Redirection, Rank Math and Yoast Premium
    into Apache's list, leaving the plugin as it is. Patterns (regular
    expressions, "contains") cannot be carried over exactly and are listed
    for you to set by hand if they still matter.

  WHEN TO USE IT
    When you want the redirects but not, yet, the rest of 3.

  WHAT IT ASKS YOU
    Type IMPORT.

  EXAMPLE
    "Brought over 14 redirect(s); 2 could not come over"
EOF
    ;;

  # ── Site options ──────────────────────────────────────────────────────────
  site.menu) _card "Site options — comments, images, maintenance, statistics" <<'EOF'
  Things a site usually gets from a plugin each, here one setting each.
  They are saved on the VM (secrets/site.ini, read-only inside WordPress), so
  nobody signed in to wp-admin can change them: not a client, and not someone
  with a stolen administrator password.

  A new site and an imported one start with comments off and WebP on. A site
  upgraded from an earlier WASP keeps working as it did until you choose.

  Where to start:
    See what is set ................ 1
    Spam comments .................. 2
    Taking the site down for work .. 6, then 7
    Visitor numbers ................ 9
    Old form submissions ........... 11
EOF
    ;;
  site.1) _card "1 — What is set now" <<'EOF'
  WHAT IT DOES
    Shows all of them: comments, WebP, stored form submissions, the maintenance page (with its message
    and expected time back) and Umami statistics, and whether this site has
    the WASP plugin that applies them.

  WHEN TO USE IT
    Before changing anything, or when a client asks why there is no comment
    box or why a page "says it's down".

  WHAT IT ASKS YOU
    Nothing. Read-only.

  EXAMPLE
    "comments: off (closed everywhere, existing ones hidden)"
EOF
    ;;
  site.2) _card "2 — Turn comments off" <<'EOF'
  WHAT IT DOES
    Closes comments and pingbacks on every page and post, hides comments that
    already exist, removes the comment form, the comment feed, the Comments
    menu in wp-admin and the Discussion box in the editor. The comment form
    then refuses anything posted to it. Nothing is deleted.

  WHEN TO USE IT
    On any site that does not want visitor comments: most business sites.
    The comment form is how most spam reaches WordPress.

  WHAT IT ASKS YOU
    Nothing. Takes effect on the next page load.

  EXAMPLE
    A spa's blog had 3,000 spam comments waiting for approval: 2, done.
EOF
    ;;
  site.3) _card "3 — Turn comments on" <<'EOF'
  WHAT IT DOES
    Hands comments back to WordPress: each page's own Discussion setting
    applies again, and comments hidden by 2 reappear.

  WHEN TO USE IT
    A site that really runs a discussion: a community blog, a parish news
    page. Settings > Discussion in wp-admin then decides moderation.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "Comments are ON: each page's own Discussion setting applies again."
EOF
    ;;
  site.4) _card "4 — Save new uploads as WebP" <<'EOF'
  WHAT IT DOES
    From the next upload, JPEG and PNG images are saved as WebP along with
    every resized copy WordPress makes: usually a quarter to a third smaller
    at the same quality, so pages load faster. The file as uploaded is kept
    beside them. Done on the VM by WordPress's own image library.

  WHEN TO USE IT
    On by default. Turn it on for a site upgraded from an earlier WASP.

  WHAT IT ASKS YOU
    Nothing. It checks the site's PHP can write WebP and says so.

  EXAMPLE
    team-photo.jpg (2.1 MB) -> team-photo.webp and its sizes; the .jpg kept.
EOF
    ;;
  site.5) _card "5 — Keep uploads as JPEG/PNG" <<'EOF'
  WHAT IT DOES
    New uploads keep their own format. WebP images already made stay.

  WHEN TO USE IT
    Rarely: a client whose own software needs the JPEG back from the Media
    Library, or a print workflow that downloads from it.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "WebP is OFF: new uploads keep their own format."
EOF
    ;;
  site.6) _card "6 — Show visitors the maintenance page" <<'EOF'
  WHAT IT DOES
    Every visitor gets a "We'll be right back" page with the site's name,
    your message and when it will be back. It answers 503 with Retry-After,
    which tells Google the outage is temporary. Anyone signed in who can
    edit the site still sees the real site (with a reminder in the admin
    bar), so the work can go on. Login, wp-admin and forms keep working.

  WHEN TO USE IT
    A redesign going live, a large import, a fix you do not want visitors
    to watch. It stays on until you turn it off with 7.

  WHAT IT ASKS YOU
    A message (Enter for the standard one) and when it should be back:
    90m, 2h, 1d, or a date and time on this VM's clock. Then 'yes'.

  EXAMPLE
    Message: New menu coming Friday — we reopen online at noon.
    Back by: 2026-12-12 12:00
EOF
    ;;
  site.7) _card "7 — Open the site again" <<'EOF'
  WHAT IT DOES
    Ends the maintenance page and checks the site answers normally again.

  WHEN TO USE IT
    When the work is done. The page never switches itself off, even after
    the time it gave.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "Maintenance is OFF: the site is open again." "The site answers 200"
EOF
    ;;
  site.8) _card "8 — Preview the maintenance page" <<'EOF'
  WHAT IT DOES
    Gives the address that shows the maintenance page to you, signed in,
    whether or not maintenance is on. Nobody else can call it up.

  WHEN TO USE IT
    To check the message reads right before turning it on, or to show a
    client what their visitors will see.

  WHAT IT ASKS YOU
    Nothing. Open the address in a browser where you are signed in.

  EXAMPLE
    https://shop.example/?wasp-maintenance=preview
EOF
    ;;
  site.9) _card "9 — Send visitor statistics to Umami" <<'EOF'
  WHAT IT DOES
    Adds Umami's tracker to every public page: visits, pages, referrers and
    devices, with no cookies and no personal data, so no cookie banner is
    needed for it. Visitors' browsers report to your Umami server (or Umami
    Cloud) directly, so WASP opens the site's security header for that one
    server and restarts WordPress once. People signed in to edit the site
    are not counted.

  WHEN TO USE IT
    Instead of Google Analytics, Jetpack Stats, MonsterInsights or Site Kit:
    those are plugins, cookies and someone else's server. Also right after
    an upgrade to 10.38, which offers it.

  WHAT IT ASKS YOU
    The tracker script URL and the website ID: in Umami, Settings >
    Websites > Edit > Tracking code. Then, only if Umami collects at another
    address than the script's, that address. Then 'yes'.

  EXAMPLE
    Script: https://stats.example.com/script.js
    ID:     94db1cb1-74f4-4a40-ad6c-962362670409
EOF
    ;;
  site.10) _card "10 — Stop sending statistics" <<'EOF'
  WHAT IT DOES
    Removes the tracker from every page and closes the security header to
    the Umami server again. The figures already in Umami stay there.

  WHEN TO USE IT
    Moving to another Umami server (then 9 again), or a client who no longer
    wants statistics.

  WHAT IT ASKS YOU
    Nothing. Restarts WordPress once.

  EXAMPLE
    "Analytics is OFF: pages no longer load the Umami tracker."
EOF
    ;;
  site.11) _card "11 — Delete stored form submissions after some days" <<'EOF'
  WHAT IT DOES
    Contact Form 7 with the Flamingo plugin keeps every submission on the
    site for ever. This deletes messages and address book entries older than
    the number of days you give, once a day. They do not go to the trash.

  WHEN TO USE IT
    A form that asks for anything personal. 30 days is enough to find a
    message whose email got lost.

  WHAT IT ASKS YOU
    How many days. Then it asks you to type yes, because what is already
    older than that is deleted within a day.

  EXAMPLE
    "Stored form submissions are deleted after 30 day(s)."
EOF
    ;;
  site.12) _card "12 — Keep form submissions until deleted by hand" <<'EOF'
  WHAT IT DOES
    Removes the time limit. What was already deleted does not come back.

  WHEN TO USE IT
    A client who needs the submissions longer and deletes them himself.

  WHAT IT ASKS YOU
    Nothing.

  EXAMPLE
    "Stored form submissions are kept until somebody deletes them."
EOF
    ;;

  # ── Main ──────────────────────────────────────────────────────────────────
  main.menu) _card "WASP" <<'EOF'
  The lights at the top say how the site is. Green is fine, yellow can
  wait for a quiet moment, red needs you now, and says where to go.

  Below them: choose what you want to do. Nothing is changed until you
  are told what will happen and have typed the word yes. Pressing Enter
  at that question always leaves things as they are.

  Before anything runs you see the exact command, in grey. You can
  ignore it. If you like, it is how you learn to do without the menu.

    f   finds any tool by a word: password, email, certificate
    g   a guided first look, one step at a time, for a new VM
    a   all tools, for when you know what you want

  The training guide in the manual (chapter 17) practises all of this.
EOF
    ;;
  all.menu) _card "All tools" <<'EOF'
  Every option WASP has, grouped by tool. The first screen covers what
  most people need; this has the rest.

  Type ?N on any of these menus for help on option N: what it does,
  when to use it, what it will ask, and an example of a correct answer.
  Options marked [!] change something and ask you to type 'yes'.
EOF
    ;;
  home.check) _card "Check my site" <<'EOF'
  Start with 1 if you only want to know whether it is up. Take 2 after
  any change, and once a month. 3 is about the machine under the site.

  Reading the answer: lines with a tick are fine and can be skipped.
  Lines with ! or a cross say what is wrong and how to put it right.
EOF
    ;;
  home.people) _card "Help someone sign in" <<'EOF'
  The most common trick for getting into a website is to ring up and
  say "I've lost my password". So before 2, 4, 6 or 7: call the person
  back on a number you already had.

  Links to choose a password work once and for a limited time. Send
  them straight to the person, never to a group.
EOF
    ;;
  home.backup) _card "Backups" <<'EOF'
  WASP saves the database every night: pages, posts, orders, accounts.
  Pictures and plugins are saved by Proxmox, or by copies kept
  elsewhere, not by this. A complete backup needs both.

  Do 2 once a month. A backup nobody has restored may not work.
EOF
    ;;
  home.update) _card "Update things" <<'EOF'
  The order matters: look, back up, plugins, then WordPress. WordPress
  is started beside the live site first and only takes over if it
  works; if it does not, nothing changes.

  Afterwards open the site and click through a few pages, a form, and
  anything that takes money.
EOF
    ;;
  home.wrong) _card "Something is wrong" <<'EOF'
  Choose what you see, not what you think caused it. WASP looks and
  explains. Nothing is changed without asking.

  If you think the site was hacked, choose 7 and delete nothing.
EOF
    ;;
  home.safe) _card "Is my site safe?" <<'EOF'
  Three of these try to do the bad thing and check that it is stopped,
  which tells you more than a setting that says "on".

  A finding is not always a break-in. Read what it says first.
EOF
    ;;
  home.site) _card "Change the website" <<'EOF'
  For settings of the site as a whole. Text, pictures and menus are
  changed in wp-admin, in your browser.

  Plugins are installed here because wp-admin is not allowed to: if a
  password is stolen, the thief cannot add one either.
EOF
    ;;
  home.connect) _card "Connections" <<'EOF'
  Accounts elsewhere that WASP can use. The site works without them.
  The first two are worth doing on every site: without email, nobody
  is told when something goes wrong.

  Keys and passwords do not show while you type or paste them. That is
  meant to happen. They stay on this VM.
EOF
    ;;

  *) _card "No help for that" <<'EOF'
  There is no help card for that option.

  Type ? on its own for an overview of this menu, or pick an option number
  that appears in the list.
EOF
    ;;
  esac
}

# ── Guided first run ────────────────────────────────────────────────────────
# A new operator's real problem is not that the commands are hard to type, it
# is not knowing WHICH ones matter or in what order. Until 10.32 this was one
# card listing menu numbers, which then returned to the main menu: to the
# operator, "g" showed text and did nothing. Now it is six short screens, one
# per step, each saying why the step matters and running its checks there and
# then, with what has already been run on this VM, and how it came out, shown
# against each one. It still decides nothing for the operator: every check is
# picked, and the one that changes anything asks for 'yes' like everywhere else.
GUIDED_STATE="${WASP_GUIDED_STATE:-/var/lib/wasp-menu/guided}"
GUIDED_STEPS=6

# What a check returned last time it was run from here: "✔ 2026-11-28" or
# "✗ exit 2, 2026-11-28", nothing if it has never been run.
_g_mark() {  # step.letter
  _gm=$(grep "^$1 " "$GUIDED_STATE" 2>/dev/null | tail -1)
  [ -n "$_gm" ] || return 0
  set -- $_gm
  if [ "$2" = 0 ]; then printf '%s✔ %s%s' "$GRN" "$3" "$R"
  else printf '%s✗ exit %s, %s%s' "$RED" "$2" "$3" "$R"; fi
}
_g_record() {  # step.letter rc
  mkdir -p "$(dirname "$GUIDED_STATE")" 2>/dev/null || return 0
  { grep -v "^$1 " "$GUIDED_STATE" 2>/dev/null
    printf '%s %s %s\n' "$1" "$2" "$(date +%Y-%m-%d)"; } > "${GUIDED_STATE}.new" 2>/dev/null \
    && mv -f "${GUIDED_STATE}.new" "$GUIDED_STATE" 2>/dev/null
  return 0
}
# One check line: letter, what it is, the command, and how it went last time.
_g_line() {  # step letter text command
  printf '    %s%s)%s %-34s %s%s%s  %s\n' "$CYN" "$2" "$R" "$3" "$DIM" "$4" "$R" "$(_g_mark "$1.$2")"
}

_g_screen() {  # step
  clear 2>/dev/null || true
  printf '%s┌──────────────────────────────────────────────────────────────┐%s\n' "$CYN" "$R"
  case "$1" in
    1) printf '%s│%s  %sStep 1 of %s — Know what you have%s\n' "$CYN" "$R" "$B" "$GUIDED_STEPS" "$R" ;;
    2) printf '%s│%s  %sStep 2 of %s — Make recovery real%s\n' "$CYN" "$R" "$B" "$GUIDED_STEPS" "$R" ;;
    3) printf '%s│%s  %sStep 3 of %s — Close the admin door%s\n' "$CYN" "$R" "$B" "$GUIDED_STEPS" "$R" ;;
    4) printf '%s│%s  %sStep 4 of %s — Prove the perimeter%s\n' "$CYN" "$R" "$B" "$GUIDED_STEPS" "$R" ;;
    5) printf '%s│%s  %sStep 5 of %s — A site you did not build%s\n' "$CYN" "$R" "$B" "$GUIDED_STEPS" "$R" ;;
    6) printf '%s│%s  %sStep 6 of %s — When it all passes%s\n' "$CYN" "$R" "$B" "$GUIDED_STEPS" "$R" ;;
  esac
  printf '%s└──────────────────────────────────────────────────────────────┘%s\n\n' "$CYN" "$R"
  case "$1" in
    1) cat <<'EOF'
  Every control WASP installed, checked as it is now. Each FAIL line
  names the control and the command that fixes it. Nothing is changed,
  so it is safe on a live site.

EOF
       _g_line 1 a "Full validation (~45 checks)" "validate-wordpress.sh" ;;
    2) cat <<'EOF'
  A backup you have never restored is a hope, not a backup. First see
  whether copies leave this VM at all, then prove a restore works.
  Storage credentials and destination are Backup menu options 8 and 9.

EOF
       _g_line 2 a "Is off-site backup configured?" "wasp-offsite-backup.sh status"
       _g_line 2 b "If not, what is missing" "wasp-offsite-backup.sh doctor"
       _g_line 2 c "Restore test on this VM" "wasp-selftest.sh restore-test"
       _g_line 2 d "[!] Prove off-site recovery" "… remote-restore-drill" ;;
    3) cat <<'EOF'
  Administrator accounts are what an attacker wants. Two-factor
  enforcement with the plugin missing locks every administrator out;
  the status check says plainly which state this VM is in. Someone
  who cannot get in: Help someone sign in, on the first screen.

EOF
       _g_line 3 a "Two-factor status" "wp-plugins.sh mfa"
       _g_line 3 b "Why it has not installed" "wasp-mfa-deferred.sh --status"
       _g_line 3 c "Who has set it up, and who not" "wasp-users.sh list" ;;
    4) cat <<'EOF'
  These test enforcement, not configuration: a control that is set up
  but not enforced looks identical from the outside. Each one tries
  the thing it should stop and reports whether it was stopped.

EOF
       _g_line 4 a "Is egress really enforced?" "wasp-egress.sh test"
       _g_line 4 b "Is CrowdSec really blocking?" "wp-hardening.sh crowdsec-doctor" ;;
    5) cat <<'EOF'
  Only if this site was imported from somewhere else. A site you did
  not build can bring its compromise with it: a planted file, or an
  administrator nobody on the client side created. Otherwise press
  Enter to skip this step.

EOF
       _g_line 5 a "Full malware scan" "wp-malware-scan.sh full"
       _g_line 5 b "Unexpected administrators" "wp-forensics.sh admins" ;;
    6) cat <<'EOF'
  The commission check runs every read-only check in one pass and does
  not stop at the first failure. Then a report you can send a client.

EOF
       _g_line 6 a "Commission check (the whole picture)" "or c on the first screen"
       _g_line 6 b "A report you can send a client" "wasp-testreport.sh" ;;
  esac
}

# Runs one check. Literal run() calls, so check-menu-entries.py verifies each
# tool and subcommand exists, like every other menu entry. Returns 1 for a
# letter the step does not have.
_g_run() {  # step letter
  _rc=""
  case "$1.$2" in
    1.a) _have validate-wordpress.sh && run "Full validation" 0 validate-wordpress.sh || _missing validate-wordpress.sh ;;
    2.a) _have wasp-offsite-backup.sh && run "Off-site status" 0 wasp-offsite-backup.sh status || _missing wasp-offsite-backup.sh ;;
    2.b) _have wasp-offsite-backup.sh && run "Off-site diagnosis" 0 wasp-offsite-backup.sh doctor || _missing wasp-offsite-backup.sh ;;
    2.c) _have wasp-selftest.sh && run "Self-test restore" 0 wasp-selftest.sh restore-test || _missing wasp-selftest.sh ;;
    2.d) _have wasp-offsite-backup.sh && run "Remote restore drill" 1 wasp-offsite-backup.sh remote-restore-drill || _missing wasp-offsite-backup.sh ;;
    3.a) _have wp-plugins.sh && run "MFA / Two Factor status" 0 wp-plugins.sh mfa || _missing wp-plugins.sh ;;
    3.b) _have wasp-mfa-deferred.sh && run "Deferred MFA installer status" 0 wasp-mfa-deferred.sh --status || _missing wasp-mfa-deferred.sh ;;
    3.c) _have wasp-users.sh && run "Administrators" 0 wasp-users.sh list || _missing wasp-users.sh ;;
    4.a) _have wasp-egress.sh && run "Egress enforcement test" 0 wasp-egress.sh test || _missing wasp-egress.sh ;;
    4.b) _have wp-hardening.sh && run "CrowdSec remediation chain (live test)" 0 wp-hardening.sh crowdsec-doctor || _missing wp-hardening.sh ;;
    5.a) _have wp-malware-scan.sh && run "Malware full scan" 0 wp-malware-scan.sh full || _missing wp-malware-scan.sh ;;
    5.b) _have wp-forensics.sh && run "Forensics: admins" 0 wp-forensics.sh admins || _missing wp-forensics.sh ;;
    6.a) _cc_fail=""; commission_check
         # Cancelled: no result. Otherwise 0, or 1 when anything failed.
         [ -n "$_cc_fail" ] && { [ "$_cc_fail" = 0 ] && _rc=0 || _rc=1; } ;;
    6.b) _have wasp-testreport.sh && run "Full test report" 0 wasp-testreport.sh || _missing wasp-testreport.sh ;;
    *) return 1 ;;
  esac
  # A check declined at its 'yes' prompt, or not installed, has no result.
  [ -n "$_rc" ] && _g_record "$1.$2" "$_rc"
  return 0
}

_g_summary() {
  clear 2>/dev/null || true
  printf '%s┌──────────────────────────────────────────────────────────────┐%s\n' "$CYN" "$R"
  printf '%s│%s  %sWhere this VM stands%s\n' "$CYN" "$R" "$B" "$R"
  printf '%s└──────────────────────────────────────────────────────────────┘%s\n\n' "$CYN" "$R"
  _gn=0; _gf=0
  for _k in 1.a 2.a 2.b 2.c 2.d 3.a 3.b 3.c 4.a 4.b 5.a 5.b 6.a 6.b; do
    _m=$(_g_mark "$_k")
    case "$_m" in *✔*) _gn=$((_gn + 1)) ;; *✗*) _gf=$((_gf + 1)) ;; esac
  done
  printf '  %s%s passed%s, %s%s failed%s, the rest not run yet.\n\n' "$GRN" "$_gn" "$R" "$RED" "$_gf" "$R"
  if [ "$_gf" -gt 0 ]; then
    echo "  Each failed check printed the command that fixes what it found."
    echo "  Fix those, then press g again: the failures are marked on their step."
  elif [ "$(_g_mark 6.a)" = "" ]; then
    echo "  Nothing has failed. Run the commission check (step 6, or c on the"
    echo "  first screen) before calling this VM ready."
  else
    echo "  Nothing has failed. Still owed before you call it proven: the"
    echo "  off-site restore drill (step 2, d), the only real evidence that"
    echo "  recovery works."
  fi
  echo ""
  echo "  Type ?N on any menu for what an option does and when to use it."
  _pause
}

guided_start() {
  _gs=1
  while :; do
    _g_screen "$_gs"
    printf '\n  %sletter%s run it   %sEnter%s next step   %sp%s previous   %s1-%s%s jump   %sq%s main menu : ' \
      "$B" "$R" "$B" "$R" "$B" "$R" "$B" "$GUIDED_STEPS" "$R" "$B" "$R"
    read -r _gk || return 0
    case "$_gk" in
      '')    if [ "$_gs" -ge "$GUIDED_STEPS" ]; then _g_summary; return 0; fi
             _gs=$((_gs + 1)) ;;
      p|P)   [ "$_gs" -gt 1 ] && _gs=$((_gs - 1)) ;;
      q|Q)   return 0 ;;
      [1-6]) _gs=$_gk ;;
      [a-zA-Z])
             _gk=$(printf '%s' "$_gk" | tr 'A-Z' 'a-z')
             _g_run "$_gs" "$_gk" || { printf '  %sStep %s has no check %s.%s\n' "$YEL" "$_gs" "$_gk" "$R"; _pause; } ;;
    esac
  done
}

# =============================================================================
#  SUBMENUS — grouped by the task an operator actually has in mind
# =============================================================================

menu_health() {
  while :; do
    _banner
    cat <<EOF

  ${B}Health & status${R}
    1) Quick health check            ${DIM}validate-wordpress.sh --check${R}
    2) Full validation (~45 checks)  ${DIM}validate-wordpress.sh${R}
    3) Full test report (send-able)  ${DIM}wasp-testreport.sh${R}
    4) Container / WordPress health  ${DIM}wp-health-check.sh${R}
    5) Database health               ${DIM}mariadb-health-check.sh${R}
    6) HTTPS certificate (www too)   ${DIM}wp-hardening.sh tls${R}
    7) Is the database ready yet?    ${DIM}mariadb-health-check.sh --wait${R}
    b) back
EOF
    _sel health
    case "$c" in
      1) _have validate-wordpress.sh && run "Quick health check" 0 validate-wordpress.sh --check || _missing validate-wordpress.sh ;;
      2) _have validate-wordpress.sh && run "Full validation" 0 validate-wordpress.sh || _missing validate-wordpress.sh ;;
      3) _have wasp-testreport.sh && run "Full test report" 0 wasp-testreport.sh || _missing wasp-testreport.sh ;;
      4) _have wp-health-check.sh && run "WordPress health" 0 wp-health-check.sh || _missing wp-health-check.sh ;;
      5) _have mariadb-health-check.sh && run "Database health" 0 mariadb-health-check.sh || _missing mariadb-health-check.sh ;;
      6) _have wp-hardening.sh && run "HTTPS certificate, both names" 0 wp-hardening.sh tls || _missing wp-hardening.sh ;;
      7) _have mariadb-health-check.sh && run "Waiting for the database (up to 120s)" 0 mariadb-health-check.sh --wait || _missing mariadb-health-check.sh ;;
      b|B) return ;;
    esac
  done
}

menu_backup() {
  while :; do
    _banner
    cat <<EOF

  ${B}Backup & restore${R}
    1) Run a backup now              ${DIM}wp-db-backup.sh${R}
    2) Off-site backup status        ${DIM}wasp-offsite-backup.sh status${R}
    7) Why is nothing off-VM?        ${DIM}wasp-offsite-backup.sh doctor${R}
    8) Replace storage credentials   ${DIM}wasp-offsite-backup.sh set-credentials${R}
    9) Change backup destination     ${DIM}wasp-offsite-backup.sh set-destination${R}
    3) List off-site backups         ${DIM}wasp-offsite-backup.sh list${R}
    4) ${RED}[!]${R} Prove offsite recovery      ${DIM}wasp-offsite-backup.sh remote-restore-drill${R}
    5) ${RED}[!]${R} Restore from backup          ${DIM}wasp-offsite-backup.sh restore${R}
    6) Self-test (local restore)     ${DIM}wasp-selftest.sh restore-test${R}
   10) Offsite is the hypervisor's   ${DIM}wasp-offsite-backup.sh hypervisor "<where>"${R}
   11) Backed up by Proxmox (PBS)    ${DIM}wasp-offsite-backup.sh proxmox${R}
   12) Record a Proxmox restore test ${DIM}wasp-offsite-backup.sh proxmox drill "<what>"${R}
    b) back
EOF
    _sel backup
    case "$c" in
      1) _have wp-db-backup.sh && run "Run a backup" 0 wp-db-backup.sh || _missing wp-db-backup.sh ;;
      2) _have wasp-offsite-backup.sh && run "Off-site status" 0 wasp-offsite-backup.sh status || _missing wasp-offsite-backup.sh ;;
      7) _have wasp-offsite-backup.sh && run "Off-site diagnosis" 0 wasp-offsite-backup.sh doctor || _missing wasp-offsite-backup.sh ;;
      8) _have wasp-offsite-backup.sh && run "Replace storage credentials" 1 wasp-offsite-backup.sh set-credentials || _missing wasp-offsite-backup.sh ;;
      9) _have wasp-offsite-backup.sh && run "Change backup destination" 1 wasp-offsite-backup.sh set-destination || _missing wasp-offsite-backup.sh ;;
      3) _have wasp-offsite-backup.sh && run "List off-site" 0 wasp-offsite-backup.sh list || _missing wasp-offsite-backup.sh ;;
      4) _have wasp-offsite-backup.sh && run "Remote restore drill" 1 wasp-offsite-backup.sh remote-restore-drill || _missing wasp-offsite-backup.sh ;;
      5) _have wasp-offsite-backup.sh && run "Restore from backup" 1 wasp-offsite-backup.sh restore || _missing wasp-offsite-backup.sh ;;
      6) _have wasp-selftest.sh && run "Self-test restore" 0 wasp-selftest.sh restore-test || _missing wasp-selftest.sh ;;
      10) if _have wasp-offsite-backup.sh; then
            run "Where offsite copies are made" 0 wasp-offsite-backup.sh hypervisor
            echo ""
            echo "  Only if the HYPERVISOR copies this VM off-host (Proxmox Backup"
            echo "  Server, a vzdump job to other storage). Type 'off' to undo."
            if ask "Where and how (e.g. PBS on the backup host, nightly)" _hv; then
              run "Offsite copies are made at the hypervisor" 1 wasp-offsite-backup.sh hypervisor "$_hv"
            fi
          else _missing wasp-offsite-backup.sh; fi ;;
      11) _have wasp-offsite-backup.sh && run "Backed up by Proxmox" 1 wasp-offsite-backup.sh proxmox || _missing wasp-offsite-backup.sh ;;
      12) _have wasp-offsite-backup.sh && run "Record a Proxmox restore test" 0 wasp-offsite-backup.sh proxmox drill || _missing wasp-offsite-backup.sh ;;
      b|B) return ;;
    esac
  done
}

menu_users() {
  while :; do
    _banner
    cat <<EOF

  ${B}Users: passwords, lockouts and two-factor${R}
    ${DIM}For "I can't get in". Each one shows the account first, and asks you
    to confirm who is asking before it changes an administrator.${R}

    1) Administrators, and their two-factor  ${DIM}wasp-users.sh list${R}
    2) Everyone who can sign in              ${DIM}wasp-users.sh list --all${R}
    3) One account in full                   ${DIM}wasp-users.sh show <who>${R}
    4) Reset a password                      ${DIM}wasp-users.sh password <who>${R}
    5) Unlock someone locked out             ${DIM}wasp-users.sh unlock <who>${R}
    6) More time to set up two-factor        ${DIM}wasp-users.sh mfa-grace <who>${R}
    7) ${RED}[!]${R} Lost their two-factor device     ${DIM}wasp-users.sh mfa-reset <who>${R}
    b) back
EOF
    _sel users
    case "$c" in
      1) _have wasp-users.sh && run "Administrators" 0 wasp-users.sh list || _missing wasp-users.sh ;;
      2) _have wasp-users.sh && run "Everyone who can sign in" 0 wasp-users.sh list --all || _missing wasp-users.sh ;;
      3) _have wasp-users.sh && run "One account" 0 wasp-users.sh show || _missing wasp-users.sh ;;
      4) _have wasp-users.sh && run "Reset a password" 0 wasp-users.sh password || _missing wasp-users.sh ;;
      5) _have wasp-users.sh && run "Unlock" 0 wasp-users.sh unlock || _missing wasp-users.sh ;;
      6) _have wasp-users.sh && run "More time to set up two-factor" 0 wasp-users.sh mfa-grace || _missing wasp-users.sh ;;
      7) _have wasp-users.sh && run "Remove a lost two-factor device" 0 wasp-users.sh mfa-reset || _missing wasp-users.sh ;;
      b|B) return ;;
    esac
  done
}

menu_seo() {
  while :; do
    _banner
    cat <<EOF

  ${B}Search engines${R}  ${DIM}page titles are set in each page's "Search & sharing" box${R}
    1) Check this site                     ${DIM}wasp-seo.sh check${R}
    2) ${RED}[!]${R} Let search engines index it     ${DIM}wasp-seo.sh indexing on${R}
    3) Hand an SEO plugin over to WASP     ${DIM}wasp-seo.sh switch${R}
  ${B}For Google${R}
    4) Show the business details           ${DIM}wasp-seo.sh business show${R}
    5) Set the business details            ${DIM}wasp-seo.sh business set${R}
    6) Front page title and description    ${DIM}wasp-seo.sh home${R}
  ${B}Redirects${R}
    7) List redirects                      ${DIM}wasp-seo.sh redirect list${R}
    8) ${RED}[!]${R} Add a redirect                  ${DIM}wasp-seo.sh redirect add${R}
    9) ${RED}[!]${R} Remove a redirect               ${DIM}wasp-seo.sh redirect remove${R}
   10) Bring redirects over from the old plugin ${DIM}wasp-seo.sh redirect import${R}
    b) back
EOF
    _sel seo
    case "$c" in
      1) _have wasp-seo.sh && run "Search engine check" 0 wasp-seo.sh check || _missing wasp-seo.sh ;;
      2) _have wasp-seo.sh && run "Let search engines index the site" 1 wasp-seo.sh indexing on || _missing wasp-seo.sh ;;
      3) _have wasp-seo.sh && run "Hand the SEO plugin over" 0 wasp-seo.sh switch || _missing wasp-seo.sh ;;
      4) _have wasp-seo.sh && run "Business details" 0 wasp-seo.sh business show || _missing wasp-seo.sh ;;
      5) _have wasp-seo.sh && run "Set the business details" 0 wasp-seo.sh business set || _missing wasp-seo.sh ;;
      6) _have wasp-seo.sh && run "Front page title and description" 0 wasp-seo.sh home || _missing wasp-seo.sh ;;
      7) _have wasp-seo.sh && run "Redirects" 0 wasp-seo.sh redirect list || _missing wasp-seo.sh ;;
      8) if _have wasp-seo.sh; then
           ask "Old path on this site (/old-page)" _rf && ask "Where it goes now (/new-page or https://...)" _rt \
             && run "Add a redirect" 1 wasp-seo.sh redirect add "$_rf" "$_rt"
         else _missing wasp-seo.sh; fi ;;
      9) if _have wasp-seo.sh; then
           ask "Old path to stop redirecting" _rf && run "Remove a redirect" 1 wasp-seo.sh redirect remove "$_rf"
         else _missing wasp-seo.sh; fi ;;
      10) _have wasp-seo.sh && run "Bring redirects over" 0 wasp-seo.sh redirect import || _missing wasp-seo.sh ;;
      b|B) return ;;
    esac
  done
}

# Umami, asked for here and right after an upgrade (updates 24).
_umami_setup() {
  ask "Tracker script URL (https://.../script.js)" _us || return 0
  ask "Website ID (from Umami)" _ui || return 0
  printf '  Collect address, only if not the script'"'"'s server (Enter to skip): '
  read -r _uh
  if [ -n "$_uh" ]; then
    run "Umami visitor statistics" 1 wasp-site.sh analytics umami "$_us" "$_ui" --host-url "$_uh"
  else
    run "Umami visitor statistics" 1 wasp-site.sh analytics umami "$_us" "$_ui"
  fi
}

menu_site() {
  while :; do
    _banner
    cat <<EOF

  ${B}Site options${R}  ${DIM}saved on the VM; nobody can change them from wp-admin${R}
    1) What is set now                     ${DIM}wasp-site.sh status${R}
  ${B}Comments${R}
    2) Turn comments off                   ${DIM}wasp-site.sh comments off${R}
    3) Turn comments on                    ${DIM}wasp-site.sh comments on${R}
  ${B}Images${R}
    4) Save new uploads as WebP            ${DIM}wasp-site.sh webp on${R}
    5) Keep uploads as JPEG/PNG            ${DIM}wasp-site.sh webp off${R}
  ${B}Maintenance page${R}
    6) ${RED}[!]${R} Show visitors the maintenance page ${DIM}wasp-site.sh maintenance on${R}
    7) Open the site again                 ${DIM}wasp-site.sh maintenance off${R}
    8) Preview the maintenance page        ${DIM}wasp-site.sh maintenance preview${R}
  ${B}Visitor statistics${R}
    9) ${RED}[!]${R} Send statistics to Umami        ${DIM}wasp-site.sh analytics umami${R}
   10) Stop sending statistics             ${DIM}wasp-site.sh analytics off${R}
  ${B}Stored form submissions${R}
   11) ${RED}[!]${R} Delete them after some days      ${DIM}wasp-site.sh forms keep DAYS${R}
   12) Keep them until deleted by hand     ${DIM}wasp-site.sh forms keep forever${R}
    b) back
EOF
    _sel site
    case "$c" in
      1) _have wasp-site.sh && run "Site options" 0 wasp-site.sh status || _missing wasp-site.sh ;;
      2) _have wasp-site.sh && run "Comments off" 0 wasp-site.sh comments off || _missing wasp-site.sh ;;
      3) _have wasp-site.sh && run "Comments on" 0 wasp-site.sh comments on || _missing wasp-site.sh ;;
      4) _have wasp-site.sh && run "WebP on" 0 wasp-site.sh webp on || _missing wasp-site.sh ;;
      5) _have wasp-site.sh && run "WebP off" 0 wasp-site.sh webp off || _missing wasp-site.sh ;;
      6) if _have wasp-site.sh; then
           printf '  Message for visitors (Enter for the standard one): '; read -r _mm
           printf '  Back by: 90m, 2h, 1d or "YYYY-MM-DD HH:MM" (Enter for no time): '; read -r _mu
           if [ -n "$_mm" ] && [ -n "$_mu" ]; then
             run "Maintenance page on" 1 wasp-site.sh maintenance on --message "$_mm" --until "$_mu"
           elif [ -n "$_mm" ]; then
             run "Maintenance page on" 1 wasp-site.sh maintenance on --message "$_mm"
           elif [ -n "$_mu" ]; then
             run "Maintenance page on" 1 wasp-site.sh maintenance on --until "$_mu"
           else
             run "Maintenance page on" 1 wasp-site.sh maintenance on
           fi
         else _missing wasp-site.sh; fi ;;
      7) _have wasp-site.sh && run "Maintenance page off" 0 wasp-site.sh maintenance off || _missing wasp-site.sh ;;
      8) _have wasp-site.sh && run "Preview the maintenance page" 0 wasp-site.sh maintenance preview || _missing wasp-site.sh ;;
      9) _have wasp-site.sh && _umami_setup || _missing wasp-site.sh ;;
      10) _have wasp-site.sh && run "Statistics off" 1 wasp-site.sh analytics off || _missing wasp-site.sh ;;
      11) if _have wasp-site.sh; then
            printf '  Delete submissions older than how many days? [30]: '; read -r _fd
            run "Delete old form submissions" 1 wasp-site.sh forms keep "${_fd:-30}"
          else _missing wasp-site.sh; fi ;;
      12) _have wasp-site.sh && run "Keep form submissions" 0 wasp-site.sh forms keep forever || _missing wasp-site.sh ;;
      b|B) return ;;
    esac
  done
}

menu_security() {
  while :; do
    _banner
    cat <<EOF

  ${B}Security & hardening${R}
    1) Hardening status              ${DIM}wp-hardening.sh status${R}
    2) Egress (proxy) status         ${DIM}wasp-egress.sh status${R}
    3) Test egress is enforced       ${DIM}wasp-egress.sh test${R}
   19) Open file sharing for 1 hour  ${DIM}wasp-egress.sh fileshare open <service>${R}
   20) What is open temporarily      ${DIM}wasp-egress.sh temporary${R}
   21) Close all temporary egress    ${DIM}wasp-egress.sh close --all${R}
   25) Path to a WASP Hive (address) ${DIM}wasp-egress.sh hive set <address>${R}
   26) Test the WASP Hive connection ${DIM}wasp-egress.sh hive status + test${R}
   22) Send the security report now  ${DIM}wp-vuln-cron.sh --digest${R}
   23) WASP Hive reporting status    ${DIM}wasp-hive-report.sh status${R}
   24) Join a WASP Hive              ${DIM}wasp-hive-report.sh enroll …${R}
    4) CrowdSec whitelist            ${DIM}wp-hardening.sh crowdsec-whitelist list${R}
   17) Is CrowdSec actually blocking? ${DIM}wp-hardening.sh crowdsec-doctor${R}
   18) Report bans to a central LAPI ${DIM}wp-hardening.sh cs-lapi <url> <login> <pw>${R}
   27) AppSec (WAF) status           ${DIM}wasp-appsec.sh status${R}
   28) AppSec (WAF): switch ON       ${DIM}wasp-appsec.sh on${R}
   29) AppSec (WAF): switch OFF      ${DIM}wasp-appsec.sh off${R}
   30) Who does Apache think I am?   ${DIM}wp-hardening.sh proxy-check${R}
   31) Repair wp-admin 403 (proxy)   ${DIM}wp-hardening.sh remoteip-fix${R}
   32) Find spam links in the pages  ${DIM}wp-links.sh spam${R}
   33) Find broken links             ${DIM}wp-links.sh broken${R}
   34) Clean spam out of the pages   ${DIM}wp-links.sh clean${R}
   35) Outside services embedded     ${DIM}wp-hardening.sh embeds status${R}
   36) Allow maps/reCAPTCHA/fonts…   ${DIM}wp-hardening.sh embeds allow <service>${R}
   37) What the header blocked       ${DIM}wp-hardening.sh embeds report${R}
   38) Accept a reviewed scan file   ${DIM}wp-malware-scan.sh accept <file> "why"${R}
   39) Files accepted from scans     ${DIM}wp-malware-scan.sh accepted${R}
   40) Cross-origin headers          ${DIM}wp-hardening.sh headers status${R}
   41) Hotlink protection on/off     ${DIM}wp-hardening.sh headers hotlink on|off${R}
   42) SIEM: status and reachability ${DIM}wp-hardening.sh siem-status${R}
   43) SIEM: allow the manager only  ${DIM}wp-hardening.sh siem-allow <manager IP>${R}
   44) SIEM: send a test event       ${DIM}wasp-event.sh test${R}
   45) Where links to other sites go ${DIM}wp-links.sh destinations${R}
   46) What plugins are compared to  ${DIM}wasp-known-good.sh status${R}
   47) Address for security reports  ${DIM}wp-hardening.sh security-txt <email>${R}
   48) Paid plugins vs vendor's zip  ${DIM}wasp-known-good.sh paid${R}
   49) What is in quarantine, and why ${DIM}wp-malware-scan.sh quarantined${R}
   50) Map of the attacks, live      ${DIM}wasp-attack-map.sh --live${R}
   51) Code lock: what would it stop? ${DIM}wasp-code-lock.sh check${R}
   52) Code lock: ON                 ${DIM}wasp-code-lock.sh on${R}
   53) Code lock: OFF                ${DIM}wasp-code-lock.sh off${R}
   54) What the Hive's library has   ${DIM}wasp-library.sh list${R}
   55) Install from the Hive's library ${DIM}wasp-library.sh install <name>${R}
    5) Plugin vulnerability scan     ${DIM}wp-plugins.sh vulns${R}
    6) Malware scan (quick)          ${DIM}wp-malware-scan.sh quick${R}
    7) Malware scan (full)           ${DIM}wp-malware-scan.sh full${R}
    8) Verify tooling integrity      ${DIM}wasp-verify-integrity.sh${R}
   10) Theme/plugin uploads: ALLOW  ${DIM}wp-hardening.sh disable file-mods${R}
   11) Theme/plugin uploads: BLOCK  ${DIM}wp-hardening.sh enable file-mods${R}
   12) Install a theme/plugin ZIP   ${DIM}wp-plugins.sh install-file <path>${R}
   13) PHP shell functions: BLOCK   ${DIM}wp-hardening.sh enable php-exec${R}
   14) PHP shell functions: ALLOW   ${DIM}wp-hardening.sh disable php-exec${R}
    9) ${RED}[!]${R} Rotate a secret              ${DIM}wp-rotate-secrets.sh ...${R}
    b) back
EOF
    _sel security
    case "$c" in
      1) _have wp-hardening.sh && run "Hardening status" 0 wp-hardening.sh status || _missing wp-hardening.sh ;;
      2) _have wasp-egress.sh && run "Egress status" 0 wasp-egress.sh status || _missing wasp-egress.sh ;;
      3) _have wasp-egress.sh && run "Egress enforcement test" 0 wasp-egress.sh test || _missing wasp-egress.sh ;;
      19) if _have wasp-egress.sh; then
            echo ""
            echo "  Services: dropbox gdrive onedrive wetransfer box syncedtool"
            echo "  Opens for 60 minutes at most, then closes by itself."
            if ask "Service (or several, space-separated)" _fs; then
              # shellcheck disable=SC2086
              run "Open file sharing" 1 wasp-egress.sh fileshare open $_fs
            fi
          else _missing wasp-egress.sh; fi ;;
      20) _have wasp-egress.sh && run "Temporary egress" 0 wasp-egress.sh temporary || _missing wasp-egress.sh ;;
      21) _have wasp-egress.sh && run "Close temporary egress" 0 wasp-egress.sh close --all || _missing wasp-egress.sh ;;
      25) if _have wasp-egress.sh; then
            echo ""
            echo "  The WASP Hive's address, as hive-admin enroll printed it, or a"
            echo "  name or IP with an optional :port (443 if none). A name is"
            echo "  resolved now and that address is the one allowed and used."
            if ask "WASP Hive address" _ha; then
              run "Path to the WASP Hive" 1 wasp-egress.sh hive set "$_ha"
            fi
          else _missing wasp-egress.sh; fi ;;
      26) if _have wasp-egress.sh; then
            run "WASP Hive connection" 0 wasp-egress.sh hive status
            run "WASP Hive reachable" 0 wasp-egress.sh hive test
          else _missing wasp-egress.sh; fi ;;
      27) _have wasp-appsec.sh && run "AppSec status" 0 wasp-appsec.sh status || _missing wasp-appsec.sh ;;
      28) if _have wasp-appsec.sh; then
            if grep -q '^enforcement=upstream' /etc/wp-install/crowdsec-topology 2>/dev/null; then
              echo ""
              echo "  This VM reports to a central LAPI: make the key there first:"
              echo "      on the LAPI host:  cscli bouncers add $(hostname)-appsec"
              if ask "Path to a file holding that key" _kf; then
                run "AppSec on" 1 wasp-appsec.sh on --key-file "$_kf"
              fi
            else
              run "AppSec on" 1 wasp-appsec.sh on
            fi
          else _missing wasp-appsec.sh; fi ;;
      29) _have wasp-appsec.sh && run "AppSec off" 1 wasp-appsec.sh off || _missing wasp-appsec.sh ;;
      30) _have wp-hardening.sh && run "Client address through the proxy" 0 wp-hardening.sh proxy-check || _missing wp-hardening.sh ;;
      31) _have wp-hardening.sh && run "Repair wp-admin 403 behind the proxy" 1 wp-hardening.sh remoteip-fix || _missing wp-hardening.sh ;;
      32) _have wp-links.sh && run "Spam links in the content" 0 wp-links.sh spam || _missing wp-links.sh ;;
      33) _have wp-links.sh && run "Broken links" 0 wp-links.sh broken || _missing wp-links.sh ;;
      34) _have wp-links.sh && run "What spam could be cleaned (changes nothing)" 0 wp-links.sh clean || _missing wp-links.sh ;;
      35) _have wp-hardening.sh && run "Outside services the site embeds" 0 wp-hardening.sh embeds status || _missing wp-hardening.sh ;;
      36) if _have wp-hardening.sh; then
            echo ""
            echo "  Services: google-maps recaptcha google-fonts youtube"
            echo "  Anything else: doas wp-hardening.sh embeds add frame-src <https://origin>"
            if ask "Service (or several, space-separated)" _es; then
              # shellcheck disable=SC2086
              run "Allow outside services in the security header" 1 wp-hardening.sh embeds allow $_es
            fi
          else _missing wp-hardening.sh; fi ;;
      37) _have wp-hardening.sh && run "What the security header blocked (last 7 days)" 0 wp-hardening.sh embeds report || _missing wp-hardening.sh ;;
      38) if _have wp-malware-scan.sh; then
            echo ""
            echo "  Only a file you have reviewed — ideally compared with a copy from"
            echo "  its vendor. While it is unchanged, scans show it as [ACCEPTED] and do"
            echo "  not count it; any change and it is reported again."
            if ask "File (full path, or relative to the site)" _af && ask "Why it is legitimate" _aw; then
              run "Accept a reviewed file" 1 wp-malware-scan.sh accept "$_af" "$_aw"
            fi
          else _missing wp-malware-scan.sh; fi ;;
      39) _have wp-malware-scan.sh && run "Files accepted from scans" 0 wp-malware-scan.sh accepted || _missing wp-malware-scan.sh ;;
      40) _have wp-hardening.sh && run "Cross-origin headers" 0 wp-hardening.sh headers status || _missing wp-hardening.sh ;;
      41) if _have wp-hardening.sh; then
            echo ""
            echo "  On: browsers refuse this site's uploads on other sites' pages. Search"
            echo "  engines and link previews are not affected; a newsletter or another of"
            echo "  the client's sites, on a different domain, that shows these images is."
            if ask "Hotlink protection: on or off" _hl; then
              case "$_hl" in
                on|off) run "Hotlink protection ${_hl}" 1 wp-hardening.sh headers hotlink "$_hl" ;;
                *) echo "  Type on or off." ;;
              esac
            fi
          else _missing wp-hardening.sh; fi ;;
      42) _have wp-hardening.sh && run "SIEM status" 0 wp-hardening.sh siem-status || _missing wp-hardening.sh ;;
      43) if _have wp-hardening.sh; then
            echo ""
            echo "  The SIEM manager's IP address (one address, not a name or network)."
            echo "  Opens tcp/1514-1515 outbound to it and nothing else. Type 'none' to remove."
            if ask "SIEM manager IP" _sm; then
              case "$_sm" in
                none) run "Remove the SIEM manager rule" 1 wp-hardening.sh siem-deny ;;
                *)    run "Allow the SIEM manager" 1 wp-hardening.sh siem-allow "$_sm" ;;
              esac
            fi
          else _missing wp-hardening.sh; fi ;;
      44) _have wasp-event.sh && run "SIEM test event" 0 wasp-event.sh test || _missing wasp-event.sh ;;
      48) if _have wasp-known-good.sh; then
            run "Paid plugins and themes, next to their vendor's zip" 0 wasp-known-good.sh paid
            if _yes "Give WASP a vendor's zip now?"; then
              echo "  Copy the zip to this VM first (scp), then:"
              if ask "Folder, such as plugins/elementor-pro" _kf && ask "Path of the zip" _kz; then
                run "Keep the vendor's zip as the list to compare with" 1 wasp-known-good.sh vendor "$_kf" "$_kz"
              fi
            fi
          else _missing wasp-known-good.sh; fi ;;
      49) _have wp-malware-scan.sh && run "What is in quarantine, and why" 0 wp-malware-scan.sh quarantined || _missing wp-malware-scan.sh ;;
      50) _have wasp-attack-map.sh && run "Map of the attacks (Ctrl-C ends it)" 0 wasp-attack-map.sh --live || _missing wasp-attack-map.sh ;;
      51) _have wasp-code-lock.sh && run "What a code lock would stop" 0 wasp-code-lock.sh check || _missing wasp-code-lock.sh ;;
      52) _have wasp-code-lock.sh && run "Lock the site's code" 1 wasp-code-lock.sh on || _missing wasp-code-lock.sh ;;
      53) _have wasp-code-lock.sh && run "Unlock the site's code" 1 wasp-code-lock.sh off || _missing wasp-code-lock.sh ;;
      54) _have wasp-library.sh && run "What the Hive has for this site" 0 wasp-library.sh list || _missing wasp-library.sh ;;
      55) if _have wasp-library.sh; then
            ask "Name, as the list shows it" _ln
            if [ -n "${_ln:-}" ]; then
              printf '  Its SHA-256 from your computer (blank if it is signed): '; read -r _ls
              if [ -n "${_ls:-}" ]; then run "Install ${_ln} from the Hive" 1 wasp-library.sh install "$_ln" --sha256 "$_ls"
              else run "Install ${_ln} from the Hive" 1 wasp-library.sh install "$_ln"; fi
            fi
          else _missing wasp-library.sh; fi ;;
      46) _have wasp-known-good.sh && run "What each plugin and theme is compared with" 0 wasp-known-good.sh status || _missing wasp-known-good.sh ;;
      47) if _have wp-hardening.sh; then
            echo ""
            echo "  Publishes /.well-known/security.txt: where someone who finds a flaw in"
            echo "  this site should write. Everybody can read the address."
            ask "Email address for security reports" _st && run "Publish security.txt" 1 wp-hardening.sh security-txt "$_st"
          else _missing wp-hardening.sh; fi ;;
      45) _have wp-links.sh && run "Where links to other sites lead now" 0 wp-links.sh destinations || _missing wp-links.sh ;;
      22) _have wp-vuln-cron.sh && run "Weekly security report (sent now)" 0 wp-vuln-cron.sh --digest || _missing wp-vuln-cron.sh ;;
      23) _have wasp-hive-report.sh && run "WASP Hive reporting" 0 wasp-hive-report.sh status || _missing wasp-hive-report.sh ;;
      24) if _have wasp-hive-report.sh; then
            echo ""
            echo "  Paste the line hive-admin printed (from 'enroll' to the end), or"
            echo "  just its four values: <https://hive> <node> <token> <pin>"
            printf '  > '; read -r _hl
            _hl=${_hl#*enroll }
            read -r _hu _hn _ht _hp _hx <<HIVELINE
$_hl
HIVELINE
            if [ -n "$_hp" ] && [ -z "$_hx" ]; then
              run "Join a WASP Hive" 1 wasp-hive-report.sh enroll "$_hu" "$_hn" "$_ht" "$_hp"
            else
              echo "  Expected four values; nothing changed."
            fi
          else _missing wasp-hive-report.sh; fi ;;
      4) _have wp-hardening.sh && run "CrowdSec whitelist" 0 wp-hardening.sh crowdsec-whitelist list || _missing wp-hardening.sh ;;
      17) _have wp-hardening.sh && run "CrowdSec remediation chain (live test)" 0 wp-hardening.sh crowdsec-doctor || _missing wp-hardening.sh ;;
      18) # Needs three arguments, so prompt rather than offering a bare run
          # that would print usage and look broken.
          printf '  LAPI URL (e.g. http://10.20.10.10:8080/) : '; read -r _lu
          printf '  Machine login (registered on that LAPI)  : '; read -r _ll
          printf '  Machine password : '; stty -echo 2>/dev/null; read -r _lp; stty echo 2>/dev/null; echo ""
          if [ -z "$_lu" ] || [ -z "$_ll" ] || [ -z "$_lp" ]; then
            echo "  All three are needed — nothing changed."
          else
            _have wp-hardening.sh && run "Point CrowdSec at a central LAPI" 1 wp-hardening.sh cs-lapi "$_lu" "$_ll" "$_lp" || _missing wp-hardening.sh
          fi
          unset _lu _ll _lp ;;
      5) _have wp-plugins.sh && run "Plugin vulnerabilities" 0 wp-plugins.sh vulns || _missing wp-plugins.sh ;;
      6) _have wp-malware-scan.sh && run "Malware quick scan" 0 wp-malware-scan.sh quick || _missing wp-malware-scan.sh ;;
      7) _have wp-malware-scan.sh && run "Malware full scan" 0 wp-malware-scan.sh full || _missing wp-malware-scan.sh ;;
      8) _have wasp-verify-integrity.sh && run "Integrity check" 0 wasp-verify-integrity.sh || _missing wasp-verify-integrity.sh ;;
      10) _have wp-hardening.sh && run "Allow theme/plugin uploads (reduces hardening)" 1 wp-hardening.sh disable file-mods || _missing wp-hardening.sh ;;
      11) _have wp-hardening.sh && run "Block theme/plugin uploads (restore hardening)" 0 wp-hardening.sh enable file-mods || _missing wp-hardening.sh ;;
      12) if _have wp-plugins.sh; then
            echo ""
            echo "  Copy the zip to the VM first, e.g.:"
            echo "    scp divi.zip admin@$(hostname):/var/lib/wasp-import/incoming/"
            if ask "Path to the .zip" _z; then
              run "Install from file" 1 wp-plugins.sh install-file "$_z" --activate
            fi
          else _missing wp-plugins.sh; fi ;;
      13) _have wp-hardening.sh && run "Block PHP shell functions (restore hardening)" 0 wp-hardening.sh enable php-exec || _missing wp-hardening.sh ;;
      14) _have wp-hardening.sh && run "Allow PHP shell functions (reduces hardening)" 1 wp-hardening.sh disable php-exec || _missing wp-hardening.sh ;;
      9) menu_rotate ;;
      b|B) return ;;
    esac
  done
}

menu_rotate() {
  _banner
  cat <<EOF

  ${B}Rotate a secret${R}  ${DIM}(each verifies before committing, rolls back on failure)${R}
    1) ${RED}[!]${R} Salts                         ${DIM}wp-rotate-secrets.sh salts${R}
    2) ${RED}[!]${R} Database password             ${DIM}wp-rotate-secrets.sh db${R}
    3) ${RED}[!]${R} SMTP relay password           ${DIM}wp-rotate-secrets.sh smtp${R}
    4) ${RED}[!]${R} Everything                    ${DIM}wp-rotate-secrets.sh all${R}
    b) back
EOF
  _sel security
  _have wp-rotate-secrets.sh || { _missing wp-rotate-secrets.sh; return; }
  case "$c" in
    1) run "Rotate salts" 1 wp-rotate-secrets.sh salts ;;
    2) run "Rotate DB password" 1 wp-rotate-secrets.sh db ;;
    3) run "Rotate SMTP password" 1 wp-rotate-secrets.sh smtp ;;
    4) run "Rotate everything" 1 wp-rotate-secrets.sh all ;;
    b|B) return ;;
  esac
}

# After an upgrade: a site with no statistics is offered Umami (10.38), once
# per upgrade, and pointed at the other site options. Declining changes nothing.
_after_upgrade() {
  [ -x "$BIN/wasp-site.sh" ] || return 0
  case "$("$BIN/wasp-site.sh" analytics status 2>/dev/null)" in
    "analytics: off"*) : ;;
    *) return 0 ;;
  esac
  echo ""
  printf '  %sThis site sends no visitor statistics.%s Umami counts visits without\n' "$B" "$R"
  echo "  cookies or personal data, from your own Umami server or Umami Cloud."
  printf '  Set it up now? [y/N] : '
  read -r _yn
  case "$_yn" in
    y|Y|yes) _umami_setup ;;
    *) echo "  Later: Change the website, 3 (comments, WebP and statistics)."; _pause ;;
  esac
}

menu_updates() {
  while :; do
    _banner
    cat <<EOF

  ${B}Updates${R}  ${DIM}(each scans for CVEs and can roll back)${R}
    1) Check what's available        ${DIM}update.sh check${R}
   22) Newer versions upstream?      ${DIM}update.sh upstream${R}
    2) Current versions / status     ${DIM}update.sh status${R}
    3) ${RED}[!]${R} Update everything            ${DIM}update.sh all${R}
    4) ${RED}[!]${R} Update WordPress             ${DIM}update.sh wp${R}
    5) ${RED}[!]${R} Update database              ${DIM}update.sh db${R}
    6) ${RED}[!]${R} Update CrowdSec              ${DIM}update.sh crowdsec${R}
    7) ${RED}[!]${R} Update Squid (egress proxy)  ${DIM}update.sh squid${R}
    8) ${RED}[!]${R} Update Alpine OS packages    ${DIM}update.sh os${R}
  ${B}WASP's own tools${R}
   23) What the newest release changes ${DIM}wasp-upgrade.sh check${R}
   24) ${RED}[!]${R} Upgrade to the newest release ${DIM}wasp-upgrade.sh apply${R}
   25) Version and upgrade history   ${DIM}wasp-upgrade.sh status${R}
   26) ${RED}[!]${R} Undo the last upgrade        ${DIM}wasp-upgrade.sh rollback${R}
  ${B}Alpine release and Proxmox notes${R}
   27) Next Alpine release: what changes ${DIM}wasp-os-upgrade.sh check${R}
   28) ${RED}[!]${R} Move to the next Alpine release ${DIM}wasp-os-upgrade.sh apply${R}
   29) Alpine release and last OS upgrade ${DIM}wasp-os-upgrade.sh status${R}
   30) Command to update the Proxmox notes ${DIM}wasp-pve-notes.sh${R}
    b) back
EOF
    _sel updates
    _have update.sh || { _missing update.sh; return; }
    case "$c" in
      1) run "Update check" 0 update.sh check ;;
      22) _have update.sh && run "Upstream currency" 0 update.sh upstream || _missing update.sh ;;
      2) run "Update status" 0 update.sh status ;;
      3) run "Update everything" 1 update.sh all ;;
      4) run "Update WordPress" 1 update.sh wp ;;
      5) run "Update database" 1 update.sh db ;;
      6) run "Update CrowdSec" 1 update.sh crowdsec ;;
      7) run "Update Squid" 1 update.sh squid ;;
      8) run "Update OS packages" 1 update.sh os ;;
      # Enter = the newest release from the project (wasp-upgrade.sh fetches and
      # verifies it); a path = a release already on this VM.
      23) _have wasp-upgrade.sh && { _release_arg; if [ -n "$_a" ]; then run "WASP release: verify and plan" 0 wasp-upgrade.sh check "$_a"; else run "The newest WASP release: fetch, verify and plan" 0 wasp-upgrade.sh check; fi; } || _missing wasp-upgrade.sh ;;
      24) _have wasp-upgrade.sh && { _release_arg; if [ -n "$_a" ]; then run "Upgrade WASP's tools" 1 wasp-upgrade.sh apply "$_a"; else run "Upgrade WASP's tools to the newest release" 1 wasp-upgrade.sh apply; fi; _after_upgrade; } || _missing wasp-upgrade.sh ;;
      25) _have wasp-upgrade.sh && run "WASP version and upgrades" 0 wasp-upgrade.sh status || _missing wasp-upgrade.sh ;;
      26) _have wasp-upgrade.sh && run "Undo the last upgrade" 1 wasp-upgrade.sh rollback || _missing wasp-upgrade.sh ;;
      27) _have wasp-os-upgrade.sh && run "Next Alpine release: check" 0 wasp-os-upgrade.sh check || _missing wasp-os-upgrade.sh ;;
      28) _have wasp-os-upgrade.sh && run "Move to the next Alpine release" 1 wasp-os-upgrade.sh apply || _missing wasp-os-upgrade.sh ;;
      29) _have wasp-os-upgrade.sh && run "Alpine release" 0 wasp-os-upgrade.sh status || _missing wasp-os-upgrade.sh ;;
      30) _have wasp-pve-notes.sh && run "Proxmox notes" 0 wasp-pve-notes.sh || _missing wasp-pve-notes.sh ;;
      b|B) return ;;
    esac
  done
}

menu_import() {
  while :; do
    _banner
    cat <<EOF

  ${B}Import a site${R}  ${DIM}(inspect and scan BEFORE anything is applied)${R}
    1) How to get a backup here      ${DIM}wp-import.sh where${R}
    2) Inspect an archive            ${DIM}wp-import.sh inspect <file>${R}
    3) Extract (bounded staging)     ${DIM}wp-import.sh extract <file>${R}
    4) Scan staged content           ${DIM}wp-import.sh scan${R}
    5) ${RED}[!]${R} Apply the import             ${DIM}wp-import.sh apply${R}
    6) ${RED}[!]${R} Restore in one go            ${DIM}wp-import.sh restore${R}
    7) List the inbox                 ${DIM}wp-import.sh list${R}
    8) Clean up leftover copies       ${DIM}wp-import.sh clean${R}
    9) ${RED}[!]${R} Pull a live site             ${DIM}wp-import.sh pull <https://old-site>${R}
   10) The transfer plugin for the old site ${DIM}wp-import.sh plugin${R}
    b) back
EOF
    _sel import
    _have wp-import.sh || { _missing wp-import.sh; return; }
    case "$c" in
      1) run "Import: where" 0 wp-import.sh where ;;
      2) if ask "Path to archive" _f; then run "Inspect archive" 0 wp-import.sh inspect "$_f"; fi ;;
      3) if ask "Path to archive" _f; then run "Extract archive" 0 wp-import.sh extract "$_f"; fi ;;
      4) run "Scan staged" 0 wp-import.sh scan ;;
      5) run "Apply import" 1 wp-import.sh apply ;;
      6) echo ""
         echo "  Blank = the one backup in the inbox (an UpdraftPlus set counts as one,"
         echo "  and so do a files archive and its separate .sql.gz)."
         printf '  Archive or set (blank = auto) : '; read -r _f || _f=""
         _dbf=""
         if [ -n "$_f" ]; then
           printf '  Separate database dump, if any (.sql.gz, blank = none) : '; read -r _dbf || _dbf=""
         fi
         if [ -n "$_f" ] && [ -n "$_dbf" ]; then run "Restore" 1 wp-import.sh restore "$_f" --db "$_dbf"
         elif [ -n "$_f" ]; then run "Restore" 1 wp-import.sh restore "$_f"
         else run "Restore" 1 wp-import.sh restore; fi ;;
      7) run "Import inbox" 0 wp-import.sh list ;;
      8) run "Staged imports" 0 wp-import.sh staged
         if ask "Staging id to clean (or --all)" _f; then run "Clean up" 1 wp-import.sh clean "$_f"; fi ;;
      9) if ask "The old site's address (https://...)" _f; then
           printf '  Restore it here straight after? [y/N] '; read -r _yn || _yn=""
           case "$_yn" in y|Y|yes) run "Pull a live site" 1 wp-import.sh pull "$_f" --restore ;;
                          *) run "Pull a live site" 1 wp-import.sh pull "$_f" ;; esac
         fi ;;
      10) run "Transfer plugin" 0 wp-import.sh plugin ;;
      b|B) return ;;
    esac
  done
}

menu_testing() {
  while :; do
    _banner
    cat <<EOF

  ${B}Testing & validation${R}  ${DIM}(prove it works — nothing here changes the site)${R}
    1) ${GRN}Commission check (guided)${R}      ${DIM}runs the full sequence below${R}
   20) ${GRN}Known-defect triage${R}            ${DIM}wasp-triage.sh${R}
   21) Re-test production blockers   ${DIM}wasp-triage.sh --recheck-blockers${R}
    ---
    2) Quick health (exit code)      ${DIM}validate-wordpress.sh --check${R}
    3) Full validation               ${DIM}validate-wordpress.sh${R}
    4) Self-test: everything         ${DIM}wasp-selftest.sh all${R}
    5) Self-test: local restore      ${DIM}wasp-selftest.sh restore-test${R}
    6) Self-test: candidate isolated ${DIM}wasp-selftest.sh candidate-isolation${R}
    7) Egress is really enforced     ${DIM}wasp-egress.sh test${R}
    8) Tooling integrity vs manifest ${DIM}wasp-verify-integrity.sh${R}
   16) WordPress file integrity      ${DIM}wp-plugins.sh verify${R}
    9) Updates available (no change) ${DIM}update.sh check${R}
   10) Image CVE scan (no change)    ${DIM}update.sh trivy${R}
   22) Alpine, kernel, Podman, images ${DIM}wasp-host-scan.sh${R}
   11) Mail path works               ${DIM}wp-mail.sh doctor${R}
   12) wp-cli can reach the site     ${DIM}wp-plugins.sh doctor${R}
   14) MFA / Two Factor status       ${DIM}wp-plugins.sh mfa${R}
   18) Install Two Factor NOW        ${DIM}wasp-mfa-deferred.sh --now${R}
   19) Why hasn't MFA installed?     ${DIM}wasp-mfa-deferred.sh --status${R}
   15) WordPress core version        ${DIM}wp-plugins.sh core-version${R}
   13) ${RED}[!]${R} Prove OFFSITE recovery      ${DIM}wasp-offsite-backup.sh remote-restore-drill${R}
    b) back
EOF
    _sel testing
    case "$c" in
      1) commission_check ;;
      20) _have wasp-triage.sh && run "Known-defect triage" 0 wasp-triage.sh || _missing wasp-triage.sh ;;
      21) _have wasp-triage.sh && run "Re-test production blockers" 0 wasp-triage.sh --recheck-blockers || _missing wasp-triage.sh ;;
      2) _have validate-wordpress.sh && run "Quick health" 0 validate-wordpress.sh --check || _missing validate-wordpress.sh ;;
      3) _have validate-wordpress.sh && run "Full validation" 0 validate-wordpress.sh || _missing validate-wordpress.sh ;;
      4) _have wasp-selftest.sh && run "Self-test: all" 0 wasp-selftest.sh all || _missing wasp-selftest.sh ;;
      5) _have wasp-selftest.sh && run "Self-test: restore" 0 wasp-selftest.sh restore-test || _missing wasp-selftest.sh ;;
      6) _have wasp-selftest.sh && run "Self-test: candidate isolation" 0 wasp-selftest.sh candidate-isolation || _missing wasp-selftest.sh ;;
      7) _have wasp-egress.sh && run "Egress enforcement" 0 wasp-egress.sh test || _missing wasp-egress.sh ;;
      8) _have wasp-verify-integrity.sh && run "Tooling integrity" 0 wasp-verify-integrity.sh || _missing wasp-verify-integrity.sh ;;
      9) _have update.sh && run "Updates available" 0 update.sh check || _missing update.sh ;;
      10) _have update.sh && run "Image CVE scan" 0 update.sh trivy || _missing update.sh ;;
      22) _have wasp-host-scan.sh && run "The VM under the site" 0 wasp-host-scan.sh || _missing wasp-host-scan.sh ;;
      11) _have wp-mail.sh && run "Mail doctor" 0 wp-mail.sh doctor || _missing wp-mail.sh ;;
      12) _have wp-plugins.sh && run "wp-cli doctor" 0 wp-plugins.sh doctor || _missing wp-plugins.sh ;;
      14) _have wp-plugins.sh && run "MFA / Two Factor status" 0 wp-plugins.sh mfa || _missing wp-plugins.sh ;;
      18) _have wasp-mfa-deferred.sh && run "Install Two Factor now" 0 wasp-mfa-deferred.sh --now || _missing wasp-mfa-deferred.sh ;;
      19) _have wasp-mfa-deferred.sh && run "Deferred MFA installer status" 0 wasp-mfa-deferred.sh --status || _missing wasp-mfa-deferred.sh ;;
      15) _have wp-plugins.sh && run "WordPress core version (files vs image)" 0 wp-plugins.sh core-version || _missing wp-plugins.sh ;;
      16) _have wp-plugins.sh && run "WordPress file integrity (checksums)" 0 wp-plugins.sh verify || _missing wp-plugins.sh ;;
      13) _have wasp-offsite-backup.sh && run "Remote restore drill" 1 wasp-offsite-backup.sh remote-restore-drill || _missing wasp-offsite-backup.sh ;;
      b|B) return ;;
    esac
  done
}

# ── Commission check ─────────────────────────────────────────────────────────
# The sequence you actually want on a fresh VM, in the order that makes sense:
# does it work, is it hardened, can it recover. Each step is read-only or
# self-contained, reports pass/fail, and does NOT stop the run on a failure --
# a commissioning pass should tell you everything that is wrong in one go,
# rather than making you fix one thing and re-run to discover the next.
commission_check() {
  clear 2>/dev/null || true
  printf '%s┌────────────────────────────────────────────────────┐%s\n' "$CYN" "$R"
  printf '%s│%s  %sCommission check%s — is this VM fit to hand over?\n' "$CYN" "$R" "$B" "$R"
  printf '%s└────────────────────────────────────────────────────┘%s\n' "$CYN" "$R"
  cat <<EOF

  Runs the read-only validation suite end to end. Nothing here changes the
  site. It does NOT stop at the first failure — you get the whole picture in
  one pass, so you can fix everything before re-running.

  The one thing it cannot do for you is prove OFFSITE recovery: that pulls a
  real encrypted object and needs your recovery key, so it stays a separate,
  deliberate step (option 13). Until you have run it, offsite recovery is an
  assumption, not evidence.

EOF
  printf '  Run the commission check now? [y/N] : '
  read -r _go
  case "$_go" in y|Y|yes|YES) : ;; *) echo "  Cancelled."; _pause; return 0 ;; esac

  _cc_pass=0; _cc_fail=0; _cc_skip=0
  _step() { # label tool args...
    _l="$1"; _t="$2"; shift 2
    printf '\n%s── %s%s\n' "$B" "$_l" "$R"
    if [ ! -x "$BIN/$_t" ]; then
      printf '   %sSKIP%s  %s is not installed\n' "$YEL" "$R" "$_t"
      _cc_skip=$((_cc_skip+1)); return 0
    fi
    printf '%s   $ %s %s%s\n' "$DIM" "$_t" "$*" "$R"
    _cc_log="/var/log/wasp-commission-${_t%.sh}.log"
    if "$BIN/$_t" "$@" >"$_cc_log" 2>&1; then
      printf '   %sPASS%s\n' "$GRN" "$R"
      _cc_pass=$((_cc_pass+1))
      rm -f "$_cc_log"
    else
      _rc=$?
      printf '   %sFAIL%s (exit %s)\n' "$RED" "$R" "$_rc"
      # Show the lines that actually SAY something. A blind `tail` gave six
      # lines of summary boilerplate ("Result: FAILED") and hid the one line
      # naming the failing probe -- on a real commission run that made two of
      # four failures undiagnosable without re-running the tool by hand.
      # Prefer explicit failure markers; fall back to the tail only if none
      # are found.
      if grep -qE '✗|FAIL|failed|not holding|Unknown option' "$_cc_log" 2>/dev/null; then
        grep -E '✗|\[FAIL\]|not holding|Unknown option' "$_cc_log" \
          | grep -vE 'CHECKS FAILED|Result: FAILED|failed [0-9]+$|silently for a week' \
          | head -8 | sed 's/^/       /'
      else
        tail -8 "$_cc_log" | sed 's/^/       /'
      fi
      printf '       %sfull output: %s%s\n' "$DIM" "$_cc_log" "$R"
      _cc_fail=$((_cc_fail+1))
    fi
  }

  _step "Health — does it work at all"        validate-wordpress.sh --check
  _step "Full validation — ~45 checks"        validate-wordpress.sh
  _step "Self-test — restore, isolation"      wasp-selftest.sh all
  _step "Egress — is the proxy enforced"      wasp-egress.sh test
  _step "Integrity — tooling vs manifest"     wasp-verify-integrity.sh
  _step "Updates — anything outstanding"      update.sh check
  _step "Mail — can it actually send"         wp-mail.sh doctor
  _step "wp-cli — can it reach the site"      wp-plugins.sh doctor
  _step "File integrity — core + plugins"     wp-plugins.sh verify
  _step "CrowdSec — is it actually blocking"  wp-hardening.sh crowdsec-doctor

  echo ""
  printf '%s┌─ Commission result ────────────────────────────────┐%s\n' "$CYN" "$R"
  printf '   %sPASS %s%s   %sFAIL %s%s   %sSKIP %s%s\n' \
    "$GRN" "$_cc_pass" "$R" "$RED" "$_cc_fail" "$R" "$YEL" "$_cc_skip" "$R"
  if [ "$_cc_fail" -eq 0 ]; then
    printf '   %sNothing failed.%s Still owed before you call it proven:\n' "$GRN" "$R"
    echo "     - the offsite restore drill (option 13) — the only real"
    echo "       evidence that recovery works"
    echo "     - if MFA is enforced: lock out a test admin and confirm the"
    echo "       console recovery brings them back (SUPPORT-RUNBOOK.md)"
  else
    printf '   %sFix the failures above, then re-run.%s Each tool prints the\n' "$YEL" "$R"
    echo "   command to fix what it found."
  fi
  printf '%s└────────────────────────────────────────────────────┘%s\n' "$CYN" "$R"
  _pause
}

menu_diagnostics() {
  while :; do
    _banner
    cat <<EOF

  ${B}Diagnostics & forensics${R}
    1) Capture a session for review  ${DIM}wasp-capture.sh start${R}
    2) Capture current state only    ${DIM}wasp-capture.sh report${R}
    3) Forensics: unexpected admins  ${DIM}wp-forensics.sh admins${R}
    4) Forensics: change timeline    ${DIM}wp-forensics.sh timeline${R}
    5) Mail: status                  ${DIM}wp-mail.sh status${R}
    6) Mail: send a test             ${DIM}wp-mail.sh test <addr>${R}
    7) Self-test (full)              ${DIM}wasp-selftest.sh all${R}
    8) Mail: diagnose                ${DIM}wp-mail.sh doctor${R}
    9) Security alerts: what is sent ${DIM}wasp-alerts.sh status${R}
   10) Security alerts: send a test  ${DIM}wasp-alerts.sh test${R}
   11) Security alerts: on / off     ${DIM}wasp-alerts.sh on|off <event>${R}
   12) Forensics: app passwords      ${DIM}wp-forensics.sh app-passwords${R}
   13) Client mail: status           ${DIM}wp-mail.sh client${R}
   14) Client mail: set up           ${DIM}wp-mail.sh client setup${R}
   15) Client mail: send a test      ${DIM}wp-mail.sh client test <addr>${R}
   16) Form downloads: what is offered ${DIM}wp-downloads.sh list${R}
   17) Form downloads: offer a file  ${DIM}wp-downloads.sh add <file>${R}
   18) Form downloads: prove closed  ${DIM}wp-downloads.sh check${R}
    b) back
EOF
    _sel diag
    case "$c" in
      1) _have wasp-capture.sh && run "Start session capture" 0 wasp-capture.sh start || _missing wasp-capture.sh ;;
      2) _have wasp-capture.sh && run "Capture state" 0 wasp-capture.sh report || _missing wasp-capture.sh ;;
      3) _have wp-forensics.sh && run "Forensics: admins" 0 wp-forensics.sh admins || _missing wp-forensics.sh ;;
      4) _have wp-forensics.sh && run "Forensics: timeline" 0 wp-forensics.sh timeline || _missing wp-forensics.sh ;;
      5) _have wp-mail.sh && run "Mail status" 0 wp-mail.sh status || _missing wp-mail.sh ;;
      6) _have wp-mail.sh && { if ask "Send test to" _a; then run "Mail test" 0 wp-mail.sh test "$_a"; fi; } || _missing wp-mail.sh ;;
      7) _have wasp-selftest.sh && run "Full self-test" 0 wasp-selftest.sh all || _missing wasp-selftest.sh ;;
      8) _have wp-mail.sh && run "Mail diagnostics" 0 wp-mail.sh doctor || _missing wp-mail.sh ;;
      9) _have wasp-alerts.sh && run "Security alerts" 0 wasp-alerts.sh status || _missing wasp-alerts.sh ;;
     10) _have wasp-alerts.sh && run "Security alert test" 0 wasp-alerts.sh test || _missing wasp-alerts.sh ;;
     12) _have wp-forensics.sh && run "Forensics: application passwords" 0 wp-forensics.sh app-passwords || _missing wp-forensics.sh ;;
     13) _have wp-mail.sh && run "Client mail" 0 wp-mail.sh client status || _missing wp-mail.sh ;;
     14) _have wp-mail.sh && run "Client mail setup" 1 wp-mail.sh client setup || _missing wp-mail.sh ;;
     15) _have wp-mail.sh && { if ask "Send test to" _a; then run "Client mail test" 0 wp-mail.sh client test "$_a"; fi; } || _missing wp-mail.sh ;;
     16) _have wp-downloads.sh && run "Form downloads" 0 wp-downloads.sh list || _missing wp-downloads.sh ;;
     17) _have wp-downloads.sh && { if ask "File to offer (a path on this VM)" _a; then run "Offer a file through a form" 0 wp-downloads.sh add "$_a"; fi; } || _missing wp-downloads.sh ;;
     18) _have wp-downloads.sh && run "Can a file be had without the form?" 0 wp-downloads.sh check || _missing wp-downloads.sh ;;
     11) if _have wasp-alerts.sh; then
           if ask "on or off" _st && ask "Event (or all)" _ev; then
             case "$_st" in
               on)  run "Alert on" 1 wasp-alerts.sh on "$_ev" ;;
               off) run "Alert off" 1 wasp-alerts.sh off "$_ev" ;;
               *)   echo "    Type on or off." ; _pause ;;
             esac
           fi
         else _missing wasp-alerts.sh; fi ;;
      b|B) return ;;
    esac
  done
}

# =============================================================================
#  ALL TOOLS — every option, grouped by tool (the main menu until 10.61)
# =============================================================================
menu_all() {
  while :; do
    _banner
    cat <<EOF

  ${B}All tools${R}
    1) Health & status
    2) Backup & restore
    3) Security & hardening
    4) Updates
    5) Import a site
    6) Diagnostics & forensics
    7) Testing & validation
    8) Users: passwords & two-factor
    9) Site options: comments, WebP, maintenance page, statistics
   10) Search engines: check, business details, redirects

    ${DIM}Every action shows the command before it runs. Destructive ones${R}
    ${DIM}are marked ${R}${RED}[!]${R}${DIM} and ask you to type 'yes'.${R}

    ${CYN}g)${R} First time here? ${DIM}step by step: what to check first, run as you go${R}
    ${CYN}c)${R} Commission check ${DIM}is this VM fit to hand over?${R}

    ${DIM}Type ${R}${CYN}?N${R}${DIM} for help on any option — what it does, when to${R}
    ${DIM}use it, what it asks you, and an example answer.${R}

    b) back
EOF
    # A VM upgraded to 10.38 has the site options but has never set them.
    if _have wasp-site.sh && [ ! -f /home/wpuser/wp/secrets/site.ini ]; then
      printf '    %sNew:%s 9) Site options: comments, WebP, a maintenance page, Umami statistics
' "$YEL" "$R"
    fi
    _sel all
    case "$c" in
      1) menu_health ;;
      2) menu_backup ;;
      3) menu_security ;;
      4) menu_updates ;;
      5) menu_import ;;
      6) menu_diagnostics ;;
      7) menu_testing ;;
      8) menu_users ;;
      9) menu_site ;;
      10) menu_seo ;;
      g|G) guided_start ;;
      c|C) commission_check ;;
      b|B|q|Q) return ;;
    esac
  done
}

# =============================================================================
#  HOME — plain words first (10.61)
# =============================================================================
# The menus above are grouped by tool, for somebody who knows the tools. This is
# for everybody else: how the site is, what do you want to do, and afterwards
# what the answer means. It runs the same commands through the same run(), so
# nothing here is a second way of doing something. "All tools" is the full set.

_line() { printf '  %s────────────────────────────────────────────────────────────────%s\n' "$DIM" "$R"; }
# One light: colour, sign and word, so it reads without colour too.
_light() { # state(ok|warn|bad|off) name text
  case "$1" in
    ok)   printf '   %s●%s %-12s %s\n' "$GRN" "$R" "$2" "$3" ;;
    warn) printf '   %s▲%s %-12s %s%s%s\n' "$YEL" "$R" "$2" "$YEL" "$3" "$R"; _HL=$((_HL + 1)) ;;
    bad)  printf '   %s✗%s %-12s %s%s%s\n' "$RED" "$R" "$2" "$RED" "$3" "$R"; _HB=$((_HB + 1)) ;;
    *)    printf '   %s○ %-12s %s%s\n' "$DIM" "$2" "$3" "$R" ;;
  esac
}
_var() { sed -n "s/^$1=//p" "${WASP_VARS:-/etc/wp-install/vars.sh}" 2>/dev/null | tail -1 | sed -e "s/^[\"']//" -e "s/[\"']\$//"; }
_ago() { # epoch seconds -> words
  _s=$(( $(date +%s) - $1 ))
  if [ "$_s" -lt 5400 ]; then echo "$((_s / 60)) minutes ago"
  elif [ "$_s" -lt 172800 ]; then echo "$((_s / 3600)) hours ago"
  else echo "$((_s / 86400)) days ago"; fi
}

# Quick on purpose: files and one page load. The full answers are one key away.
_lights() {
  _HL=0; _HB=0
  _blk="${WASP_BLOCKERS:-/etc/wp-install/PRODUCTION-BLOCKERS}"
  _dom=$(_var WP_DOMAIN)
  if command -v curl >/dev/null 2>&1; then
    _code=$(curl -s -o /dev/null -m 8 -w '%{http_code}' ${_dom:+-H "Host: $_dom"} -H 'X-Forwarded-Proto: https' http://127.0.0.1/ 2>/dev/null)
  else
    _code=$(wget -S -O /dev/null -T 8 ${_dom:+--header "Host: $_dom"} http://127.0.0.1/ 2>&1 | awk '/HTTP\//{c=$2} END{print c}')
  fi
  case "$_code" in
    200|30[1278]) _light ok   "Site"    "answering" ;;
    503)          _light warn "Site"    "showing the maintenance page (choose 7 to open it)" ;;
    403)          _light ok   "Site"    "answering (this VM is not on its visitor list)" ;;
    ''|000)       _light bad  "Site"    "NOT ANSWERING. Choose 5" ;;
    *)            _light bad  "Site"    "answering with an error (${_code}). Choose 5" ;;
  esac
  _bf=$(ls -t "${WASP_DB_BACKUPS:-/root/wp-db-backups}"/*.gz 2>/dev/null | head -1)
  if [ -z "$_bf" ]; then _light warn "Backup" "none yet. The first runs tonight, or choose 3"
  else
    _bt=$(stat -c %Y "$_bf" 2>/dev/null || echo 0)
    if [ $(( $(date +%s) - _bt )) -gt 129600 ]; then _light bad "Backup" "the last one was $(_ago "$_bt"). Choose 3"
    else _light ok "Backup" "$(_ago "$_bt")"; fi
  fi
  if grep -q '^enforcement=upstream' "${WASP_CS_TOPOLOGY:-/etc/wp-install/crowdsec-topology}" 2>/dev/null; then
    _light ok "Attackers" "reported to your proxy, which blocks them"
  elif nft list table ip crowdsec >/dev/null 2>&1; then _light ok "Attackers" "blocked by this VM"
  else _light bad "Attackers" "NOT BEING BLOCKED. Choose 6, then 3"; fi
  _du=$(df -P / 2>/dev/null | awk 'NR==2 {sub("%","",$5); print $5}')
  case "$_du" in
    ''|*[!0-9]*) : ;;
    *) if [ "$_du" -ge 90 ]; then _light bad "Disk" "${_du}% full. The site stops when it is full"
       elif [ "$_du" -ge 80 ]; then _light warn "Disk" "${_du}% full"
       else _light ok "Disk" "${_du}% used"; fi ;;
  esac
  if [ -s "$_blk" ]; then _light bad "Setup" "not finished: $(wc -l < "$_blk" | tr -d ' ') thing(s) to fix. Choose 1, then 2"; fi
  if [ "$_HB" -gt 0 ]; then printf '\n   %sSomething needs you.%s\n' "$RED$B" "$R"
  elif [ "$_HL" -gt 0 ]; then printf '\n   %sWorking. %s thing(s) to look at when you can.%s\n' "$YEL" "$_HL" "$R"
  else printf '\n   %sAll is well.%s\n' "$GRN$B" "$R"; fi
}

_top() { # title [lead]
  clear 2>/dev/null || true
  printf '\n  %s%s%s\n' "$CYN$B" "$1" "$R"; _line
  [ -n "${2:-}" ] && printf '  %s\n' "$2"
  return 0
}
# An entry: number, what it does in plain words, and a dim second line.
_opt() {
  { [ "$1" = 1 ] || [ -n "${3:-}" ]; } && echo ""
  printf '   %s%2s%s  %s%s%s\n' "$CYN$B" "$1" "$R" "$B" "$2" "$R"
  [ -n "${3:-}" ] && printf '       %s%s%s\n' "$DIM" "$3" "$R"
  return 0
}
_pick() { # help-key
  printf '\n  %sType a number and press Enter%s   %s(b back, ? help)%s : ' "$B" "$R" "$DIM" "$R"
  read -r c || c=b
  case "$c" in '?'*|h|H|help) _help "$1"; c='' ;; esac
}
# Said before run() shows the command: what happens, and how long.
_about() { _ABOUT="$1"; }
_yes() { printf '  %s [y/N] : ' "$1"; read -r _y || _y=n; case "$_y" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac; }

# Said after it: what that answer means, for the tools whose exit code says so.
_means() { # tool rc args
  _mt="$1"; _mr="$2"; shift 2
  case "$_mt.$_mr" in
    validate-wordpress.sh.0) _say_ok "Everything that was checked is as it should be." ;;
    validate-wordpress.sh.2) _say_so "The site works. The lines marked with ! are worth doing, and each says how." ;;
    validate-wordpress.sh.*) _say_no "At least one protection is not working. Look for the lines marked ✗: each is followed by the command that fixes it." ;;
    wp-malware-scan.sh.0) _say_ok "Nothing suspicious was found." ;;
    wp-malware-scan.sh.1) _say_so "Nothing certain. Look at the lines marked HIGH: a new administrator you added yourself shows up here too." ;;
    wp-malware-scan.sh.2) _say_no "Something very likely harmful was found. Do not delete it yet: it shows how they got in. Take a snapshot in Proxmox, then get help or read the manual, chapter 15." ;;
    wp-db-backup.sh.0) _say_ok "A fresh copy of the database is saved and checked. It does NOT include pictures and plugins: only a Proxmox backup has those." ;;
    wp-db-backup.sh.*) _say_no "There is no new backup. Do not change or update anything until this works." ;;
    wasp-selftest.sh.0) _say_ok "The backup was really restored, in a separate place, and the content was there." ;;
    wasp-selftest.sh.*) _say_no "The backup could NOT be proven. Treat this as having no backup." ;;
    wasp-egress.sh.0) case "${1:-}" in test) _say_ok "The site can reach only what is on its list. A hacked plugin cannot send data away." ;; esac ;;
    wasp-host-scan.sh.0) _say_ok "The machine is up to date, with no known serious flaw." ;;
    wasp-host-scan.sh.1) _say_so "There are updates to make. Usually: go back, choose 4 (Update things)." ;;
    wasp-host-scan.sh.2) _say_no "A check could not finish, so the answer is not known. Try again later." ;;
    wp-hardening.sh.0) case "${1:-}" in crowdsec-doctor)
        if grep -q '^enforcement=upstream' "${WASP_CS_TOPOLOGY:-/etc/wp-install/crowdsec-topology}" 2>/dev/null; then
          _say_ok "Attackers seen here are reported to your proxy or firewall, which does the blocking. Whether it does is checked there: the lines above say how."
        else _say_ok "A test attacker was banned and really blocked."; fi ;; esac ;;
    wp-hardening.sh.*) case "${1:-}" in crowdsec-doctor) _say_no "Attackers may be getting through. Look for the lines that say NO or FAIL: each is followed by what to do." ;; esac ;;
    wp-plugins.sh.0) case "${1:-}" in vulns) _say_ok "No plugin or theme here has a published flaw." ;; esac ;;
    wp-plugins.sh.1) case "${1:-}" in vulns) _say_so "Read each line: a plugin with a fix needs an update (go back, 4). One without a fix is safer switched off." ;; esac ;;
    update.sh.0) case "${1:-}" in wp|db|all|crowdsec|squid|os) _say_ok "Updated and checked. Open the site in a browser and click around for a minute." ;; esac ;;
    update.sh.*) case "${1:-}" in all|os) _say_no "Not everything was updated. The lines above say what, and why. Check that the site opens." ;;
      wp|db|crowdsec|squid) _say_no "The update did not go through. The old version was kept, so the site should be as before: check that it opens." ;; esac ;;
  esac
}
_wrap() { printf '%s\n' "$1" | fold -s -w 66 | sed 's/^/     /'; }
_say_ok() { printf '\n  %s✔ What this means%s\n' "$GRN$B" "$R"; _wrap "$1"; }
_say_so() { printf '\n  %s▲ What this means%s\n' "$YEL$B" "$R"; _wrap "$1"; }
_say_no() { printf '\n  %s✗ What this means%s\n' "$RED$B" "$R"; _wrap "$1"; }

home_check() {
  while :; do
    _top "1  Check my site" "Looking changes nothing. Do it as often as you like."
    _opt 1 "A quick look"              "Is it up, and is the database answering?  A few seconds"
    _opt 2 "A full check"              "About 45 checks of every protection.  About a minute"
    _opt 3 "Is the machine up to date?" "Alpine, its kernel and the programs under the site.  A few minutes"
    _opt 4 "A report to send someone"  "Everything in one file, with passwords left out"
    _opt 5 "What do outsiders see?"    "What sites like web-check.xyz would say, and what to do about it"
    _pick home.check
    case "$c" in
      1) _about "Loads the site's front page and asks the database a question."; run "A quick look" 0 validate-wordpress.sh --check ;;
      2) _about "Goes through every protection, one by one. Read only the lines marked ✗ or !."; run "A full check" 0 validate-wordpress.sh ;;
      3) _about "Compares what is installed with the list of known flaws."; run "Is the machine up to date?" 0 wasp-host-scan.sh ;;
      4) _about "Writes a file and prints its name. Nothing is sent anywhere."; run "A report" 0 wasp-testreport.sh ;;
      5) _about "Opens the site's public address like a visitor and reads the domain's public records."; run "What outsiders see" 0 wasp-outside.sh check ;;
      b|B) return ;;
    esac
  done
}

home_people() {
  while :; do
    _top "2  Help someone sign in" "Always be sure who is asking. A phone call beats an email."
    _opt 1 "Who can sign in?"                  "Everyone with an administrator account, and their two-factor"
    _opt 2 "They forgot their password"        "Makes a link, valid once, for them to choose a new one"
    _opt 3 "It says they are locked out"       "Too many wrong passwords. Lets them try again at once"
    _opt 4 "They lost the phone with their codes" "Removes the old two-factor so they can set up a new one"
    _opt 5 "They ran out of time to set up two-factor" "Gives them as many days again as you chose at install"
    _opt 6 "Give somebody an account"          "They get a link to choose their own password"
    _opt 7 "Let someone reach wp-admin for a few days" "For a web designer or a contractor. Ends by itself"
    _pick home.people
    case "$c" in
      1) run "Who can sign in" 0 wasp-users.sh list ;;
      2) _about "You pick the person from a list. Send them the link yourself, by a route you trust."; run "A new password" 0 wasp-users.sh password ;;
      3) _about "You pick the person. This does not change their password."; run "Let them try again" 0 wasp-users.sh unlock ;;
      4) _about "Until they set it up again their password alone is enough, so do this only when you are sure who is asking."; run "Lost phone" 1 wasp-users.sh mfa-reset ;;
      5) run "More time for two-factor" 0 wasp-users.sh mfa-grace ;;
      6) echo ""; echo "  What should they be able to do?"
         echo "    1  Write and publish their own pages     2  Look after all pages"
         echo "    3  Everything, including settings (administrator)"
         printf '  1, 2 or 3 : '; read -r _ro || _ro=''
         case "$_ro" in 1) _role=author ;; 2) _role=editor ;; 3) _role=administrator ;; *) echo "    Nothing changed."; _pause; continue ;; esac
         if ask "A sign-in name for them (no spaces)" _lg && ask "Their email address" _em; then
           run "A new account" 0 wasp-users.sh add "$_lg" "$_em" --role "$_role"
         fi ;;
      7) echo ""; _wrap "They need the address the site sees them at. Ask them to open https://ifconfig.me in their browser and read you the number."
         if ask "A name for it (for example designer)" _lb && ask "Their address (for example 203.0.113.7)" _ip && ask "For how many days (1 to 30)" _dy; then
           run "Let them in" 1 wasp-temp-access.sh grant "$_lb" "$_dy" "$_ip"
         fi ;;
      b|B) return ;;
    esac
  done
}

home_backup() {
  while :; do
    _top "3  Backups" "A backup you have never restored is a hope. This can prove it."
    _opt 1 "Make one now"               "Do this before any big change.  A few seconds"
    _opt 2 "Prove the last one works"   "Restores it in a separate place and looks inside.  About a minute"
    _opt 3 "Is a copy kept somewhere else?" "If this server dies, that copy is what you have"
    _opt 4 "Send copies somewhere else" "Set it up. See also Connections"
    _opt 5 "This VM is backed up by Proxmox" "Tell WASP, so it can warn you when those backups stop"
    _opt 6 "Go back to an earlier copy" "Replaces the site's content with the copy's"
    _pick home.backup
    case "$c" in
      1) run "Make a backup" 0 wp-db-backup.sh ;;
      2) _about "The live site is not touched."; run "Prove the backup" 0 wasp-selftest.sh restore-test ;;
      3) run "Copies elsewhere" 0 wasp-offsite-backup.sh status ;;
      4) run "Send copies elsewhere" 1 wasp-offsite-backup.sh init ;;
      5) run "Backed up by Proxmox" 1 wasp-offsite-backup.sh proxmox ;;
      6) _about "Everything written since that copy is lost: posts, orders, messages, new accounts. If you can, take a snapshot in Proxmox first."; run "Go back to an earlier copy" 1 wasp-offsite-backup.sh restore ;;
      b|B) return ;;
    esac
  done
}

home_update() {
  while :; do
    _top "4  Update things" "In this order. Afterwards, open the site and click around."
    _opt 1 "See what is waiting"       "Changes nothing"
    _opt 2 "Make a backup first"       "Always worth the few seconds"
    _opt 3 "Plugins and themes"        "Most break-ins come through an old plugin"
    _opt 4 "WordPress"                 "The new one runs beside the site before it takes over"
    _opt 5 "WASP itself"               "New protections and fixes. Checks our signature first"
    _opt 6 "The machine's own programs" "Alpine. It does this every night by itself"
    _opt 7 "Remove themes nobody uses" "The ones WordPress brought. Shows them, then asks"
    _pick home.update
    case "$c" in
      1) run "What is waiting" 0 update.sh check; run "Plugins and themes" 0 wp-plugins.sh status ;;
      2) run "Make a backup" 0 wp-db-backup.sh ;;
      3) _about "Updates every plugin and theme that has a newer version. Look at the site afterwards."; run "Update the plugins" 1 wp-plugins.sh update-plugins
         [ "${_rc:-}" = 0 ] && run "Update the themes" 1 wp-plugins.sh update-themes ;;
      4) run "Update WordPress" 1 update.sh wp ;;
      5) _about "Fetches the newest release, checks it is really ours, and changes only WASP's own tools. Your pages are not touched."; run "Update WASP" 1 wasp-upgrade.sh apply; _after_upgrade ;;
      6) run "Update the machine" 1 update.sh os ;;
      7) run "Remove unused themes" 1 wp-plugins.sh shipped-themes --remove ;;
      b|B) return ;;
    esac
  done
}

home_wrong() {
  while :; do
    _top "5  Something is wrong" "Choose what you see. WASP looks, and tells you what it found."
    _opt 1 "The site does not open"
    _opt 2 "The site opens but is broken, or shows an error"
    _opt 3 "I cannot get into wp-admin (403, or \"forbidden\")"
    _opt 4 "Emails or contact forms do not arrive"
    _opt 5 "I cannot install or upload a plugin"
    _opt 6 "A map, a video or a form box is missing"
    _opt 7 "I think the site was hacked"
    _opt 8 "It is slow"
    _opt 9 "None of these"
    _pick home.wrong
    case "$c" in
      1) _wrap "First, is it the site or the way to it? This looks at the site from inside."
         run "Is WordPress running?" 0 wp-health-check.sh
         if [ "${_rc:-1}" = 0 ]; then
           _say_so "The site itself is fine, so the trouble is on the way to it: the domain's DNS, the certificate, or your reverse proxy. Try it from a phone with wifi off. Then the manual, chapter 9, When it goes wrong."
           _pause
         else
           run "Is the database running?" 0 mariadb-health-check.sh
           _wrap "Starting both again often helps, and loses nothing."
           if _yes "Restart the site now?"; then
             run "Restart the database" 0 rc-service mariadb-container restart
             run "Restart WordPress" 0 rc-service wp-container restart
             run "Is it back?" 0 wp-health-check.sh
           fi
         fi ;;
      2) _wrap "Usually the last thing that changed. This shows WordPress's own error messages, newest last."
         run "The last errors" 0 tail -n 15 /home/wpuser/wp/logs/php-errors.log
         _wrap "Look for a name after wp-content/plugins/ : that plugin is the likely cause. If an update caused it, Backups can go back."; _pause ;;
      3) _wrap "WASP lets only certain addresses reach wp-admin. This shows which, and which address the site sees you at."
         run "Who may reach wp-admin" 0 wp-hardening.sh admin-rule
         run "What address the site sees" 0 wp-hardening.sh proxy-check
         _wrap "If yours is not on the list: Help someone sign in, 7. If the page says only \"403 nginx\", it is your reverse proxy: the manual, chapter 9."; _pause ;;
      4) run "Can this VM send mail?" 0 wp-mail.sh doctor
         if _yes "Send a test message now?" && ask "Send it to" _a; then run "A test message" 0 wp-mail.sh test "$_a"; fi ;;
      5) _wrap "That is on purpose: if somebody steals a password, they cannot install a plugin from wp-admin. Install it here instead."
         if ask "The plugin's name on wordpress.org (for example contact-form-7)" _pl; then run "Install a plugin" 1 wp-plugins.sh install "$_pl"; fi ;;
      6) _wrap "Browsers only load outside services the site allows. This shows what was blocked lately."
         run "What was blocked" 0 wp-hardening.sh embeds report
         echo "  To allow one: google-maps  recaptcha  google-fonts  youtube"
         if _yes "Allow one now?" && ask "Which" _es; then run "Allow it" 1 wp-hardening.sh embeds allow "$_es"; fi ;;
      7) printf '\n  %sDo not delete anything yet.%s\n' "$RED$B" "$R"
         _wrap "Take a snapshot in Proxmox first: it keeps the traces of how they got in. Then WASP can look at the files, the accounts and what changed."
         if _yes "Look now?"; then
           run "Look for harmful files" 0 wp-malware-scan.sh full
           run "Administrators" 0 wp-forensics.sh admins
           run "What changed lately" 0 wp-forensics.sh timeline
           _wrap "What to do next, step by step: INCIDENT-PLAYBOOK.md, or the manual, chapter 15."; _pause
         fi ;;
      8) run "How busy is it?" 0 top -b -n 1
         _wrap "The first line shows free memory. Little free memory, or a disk nearly full on the home screen, makes a site slow. WASP has no page cache: one in front of it helps most."; _pause ;;
      9) _about "Checks for faults we know about, and says how to fix each."; run "Known faults" 0 wasp-triage.sh
         _wrap "Still stuck? Check my site, 4 makes a report without passwords that you can send to whoever helps you."; _pause ;;
      b|B) return ;;
    esac
  done
}

home_safe() {
  while :; do
    _top "6  Is my site safe?" "Worth asking once a month."
    _opt 1 "Is there anything harmful in it?"     "Looks through every file and the database.  A minute or more"
    _opt 2 "Does a plugin have a known flaw?"     "Compares yours with the published lists"
    _opt 3 "Are attackers really being blocked?"  "Bans a made-up address and checks that it is blocked"
    _opt 4 "Could a hacked plugin send data out?" "Tries it, from inside, and should fail"
    _opt 5 "Who gets the warnings?"               "And send a test one"
    _opt 6 "Lock the machine down further"        "All protections, on and off, one by one"
    _opt 7 "Are the paid plugins as their maker shipped them?" "Compares them with the zip you were given"
    _opt 8 "What was moved out of the way?"       "Files in quarantine, why, and how to undo it"
    _pick home.safe
    case "$c" in
      1) run "Look for harmful files" 0 wp-malware-scan.sh ;;
      2) run "Plugins with known flaws" 0 wp-plugins.sh vulns ;;
      3) run "Are attackers blocked?" 0 wp-hardening.sh crowdsec-doctor ;;
      4) run "Can it send data out?" 0 wasp-egress.sh test ;;
      5) run "Who gets the warnings" 0 wasp-alerts.sh status
         if _yes "Send a test warning?"; then run "A test warning" 0 wasp-alerts.sh test; fi ;;
      6) menu_security ;;
      7) run "Paid plugins and themes, next to their vendor's zip" 0 wasp-known-good.sh paid ;;
      8) run "What is in quarantine, and why" 0 wp-malware-scan.sh quarantined ;;
      b|B) return ;;
    esac
  done
}

home_site() {
  while :; do
    _top "7  Change the website" "Pages, text and pictures are changed in wp-admin, not here."
    _opt 1 "Show a \"We'll be right back\" page" "Visitors see it; you, signed in, still see the site"
    _opt 2 "Open the site again"
    _opt 3 "Comments, pictures, visitor statistics" "On and off"
    _opt 4 "Google and search"         "Can it be found? Business details, moved pages"
    _opt 5 "Install a plugin"          "By its name on wordpress.org"
    _opt 6 "Move a site onto this VM"  "From another host, or from a backup file"
    _opt 7 "Remove spam from the pages" "Looks first. Changes nothing until you say so"
    _pick home.site
    case "$c" in
      1) if ask "What should it say? (for example: Back at noon)" _mm; then run "Close the site to visitors" 1 wasp-site.sh maintenance on --message "$_mm"; fi ;;
      2) run "Open the site again" 0 wasp-site.sh maintenance off ;;
      3) menu_site ;;
      4) menu_seo ;;
      5) if ask "Its name on wordpress.org (for example contact-form-7)" _pl; then run "Install a plugin" 1 wp-plugins.sh install "$_pl"; fi ;;
      6) menu_import ;;
      7) run "Is there spam in the pages?" 0 wp-links.sh spam ;;
      b|B) return ;;
    esac
  done
}

# Accounts and keys: what is connected and what it is for. Where to get one is said when asked for.
_conn() { # n state name why
  if [ "$2" = 1 ]; then printf '\n   %s%2s%s  %s%s%s  %s● connected%s\n' "$CYN$B" "$1" "$R" "$B" "$3" "$R" "$GRN" "$R"
  else printf '\n   %s%2s%s  %s%s%s  %s○ not connected%s\n' "$CYN$B" "$1" "$R" "$B" "$3" "$R" "$DIM" "$R"; fi
  printf '       %s%s%s\n' "$DIM" "$4" "$R"
}
_is() { [ -s "$1" ] && grep -qE "$2" "$1" 2>/dev/null && echo 1 || echo 0; }
_secret() { # prompt varname : typed or pasted without showing
  printf '  %s (it will not show) : ' "$1"; stty -echo 2>/dev/null; read -r _ans || _ans=''; stty echo 2>/dev/null; echo ""
  [ -n "$_ans" ] || { echo "    Nothing entered, nothing changed."; _pause; return 1; }
  eval "$2=\$_ans"; _HIDE="$_ans"
}
home_connect() {
  _vc="${WASP_VULN_CONF:-/etc/wp-install/vuln-sources.conf}"
  while :; do
    _top "8  Connections" "None is required. Each one makes a protection stronger."
    _conn 1 "$(_is "${WASP_SMTP:-/home/wpuser/wp/secrets/smtp.ini}" '^host *=')" "Outgoing email" "Without it the site cannot send anything: forms, password resets, warnings"
    _conn 2 "$(_is "${WASP_ALERTS:-/home/wpuser/wp/secrets/alerts.ini}" '@')" "Warnings to my inbox" "Who is told when something is wrong"
    _conn 3 "$(_is "$_vc" '^WORDFENCE_API_KEY=.?[A-Za-z0-9]')" "Wordfence (free)" "A second list of plugin flaws, better than one"
    _conn 4 "$(timeout 8 podman exec crowdsec cscli capi status 2>&1 | grep -qi 'is enrolled' && echo 1 || echo 0)" "CrowdSec account (free)" "See attacks on a web page. Blocking works without it"
    _conn 5 "$([ -s "${WASP_OFFSITE:-/etc/wp-install/offsite.conf}" ] || [ -s /etc/wp-install/offsite-hypervisor ] && echo 1 || echo 0)" "Backups kept elsewhere" "A storage bucket, another server, or Proxmox Backup Server"
    _conn 6 "$([ -s /etc/wp-install/hive.conf ] && echo 1 || echo 0)" "WASP Hive" "Many sites on one page. Needs a Hive of your own"
    _pick home.connect
    case "$c" in
      1) _about "From your mail provider: use an app password made for this, not your own. It asks for the server, the account and its app password, then offers a test."; run "Outgoing email" 1 wp-mail.sh setup ;;
      2) if ask "Your email address" _em; then run "Warnings go to" 1 wasp-alerts.sh to "$_em"
           if _yes "Send a test warning?"; then run "A test warning" 0 wasp-alerts.sh test; fi; fi ;;
      3) _wrap "Free: on wordfence.com sign in, open Integrations, and make a token for the vulnerability database."
         if _secret "Paste the Wordfence token" _tk; then run "Save the Wordfence token" 0 wp-plugins.sh set-key wordfence "$_tk"; _HIDE=''; _tk=''
           run "Try it" 0 wp-plugins.sh vulns; fi ;;
      4) _wrap "Free: on app.crowdsec.net open Security Engines, Enroll, and copy the key at the end of the line it shows."
         if _secret "Paste the enrolment key" _tk; then run "Join your CrowdSec account" 1 podman exec crowdsec cscli console enroll "$_tk"; _HIDE=''; _tk=''
           _wrap "Now accept this machine on app.crowdsec.net. It shows up there within a minute."; _pause; fi ;;
      5) echo ""; echo "    1  Proxmox already backs up this VM     2  To a bucket or another server"
         printf '  1 or 2 : '; read -r _bk || _bk=''
         case "$_bk" in 1) run "Backed up by Proxmox" 1 wasp-offsite-backup.sh proxmox ;; 2) run "Backups elsewhere" 1 wasp-offsite-backup.sh init ;; esac ;;
      6) _wrap "Your Hive gives you one line to paste. Paste it under All tools, 3, option 24."; _pause ;;
      b|B) return ;;
    esac
  done
}

# Find: every option of every menu, by any word. The list is read out of this
# file, so it cannot go out of date; choosing one opens it where it lives.
_find_list() {
  awk -v sq="'" '
    /^menu_[a-z]+\(\) \{/ { m=$1; sub(/\(\)/,"",m) }
    /^main\(\)|^home_/ { m="" }
    m!="" && m!="menu_rotate" && /^ +[0-9]+\) .*\$\{DIM\}/ {
      l=$0; sub(/^ +/,"",l); n=l; sub(/\).*/,"",n); sub(/^[0-9]+\) */,"",l)
      t=l; sub(/\$\{DIM\}.*/,"",t); c=l; sub(/.*\$\{DIM\}/,"",c); sub(/\$\{R\}.*/,"",c)
      gsub(/\$\{[A-Z]+\}/,"",t); gsub(/\[!\]/,"",t); gsub(/^ +| +$/,"",t)
      printf "%s\t%s\t%s\t%s\n", m, n, t, c }' "$0"
}
home_find() {
  _FT=$(mktemp) || return
  while :; do
    _top "Find" "Type a word: password, backup, 403, email, certificate, spam ..."
    printf '\n  %sLooking for%s (Enter to go back) : ' "$B" "$R"; read -r _q || return
    [ -n "$_q" ] || { rm -f "$_FT"; return; }
    # Words people use, and the words the tools use.
    case "$(printf '%s' "$_q" | tr 'A-Z' 'a-z')" in
      login|"sign in"|signin) _re='password|locked|two-factor' ;; mail|email) _re='mail' ;; virus|hacked|malware) _re='malware|unexpected|spam' ;;
      https|ssl|certificate) _re='tls|certificate' ;; 403|forbidden) _re='403|apache think' ;; 2fa|mfa|codes) _re='two-factor|mfa' ;;
      pbs|proxmox) _re='proxmox' ;; google|seo) _re='search|google|redirect|seo' ;; phone) _re='device' ;; *) _re=$(printf '%s' "$_q" | sed 's/[][\\.*^$(){}+?|/]/./g') ;;
    esac
    _find_list | grep -iE "$_re" | head -18 > "$_FT"
    _nf=$(wc -l < "$_FT" | tr -d ' ')
    if [ "$_nf" = 0 ]; then echo ""; echo "  Nothing by that name. Try another word, or \"Something is wrong\"."; _pause; continue; fi
    echo ""; awk -F '\t' -v c="$CYN$B" -v d="$DIM" -v r="$R" '{printf "   %s%2d%s  %-40s %s%s%s\n", c, NR, r, $3, d, $4, r}' "$_FT"
    printf '\n  %sWhich one?%s (Enter to search again) : ' "$B" "$R"; read -r _w || return
    case "$_w" in ''|*[!0-9]*) continue ;; esac
    _hit=$(sed -n "${_w}p" "$_FT"); [ -n "$_hit" ] || continue
    _JUMP=$(printf '%s' "$_hit" | cut -f2)
    "$(printf '%s' "$_hit" | cut -f1)"
  done
}

main() {
  while :; do
    clear 2>/dev/null || true
    printf '\n  %s%sWASP%s   %s   %sversion %s%s\n' "$CYN" "$B" "$R" "$(_var WP_DOMAIN)" "$DIM" "$(_var WASP_VERSION)" "$R"
    _line; echo ""
    _lights
    _line
    printf '\n  %sWhat would you like to do?%s\n\n' "$B" "$R"
    _hm 1 "Check my site"           5 "Something is wrong"
    _hm 2 "Help someone sign in"    6 "Is my site safe?"
    _hm 3 "Backups"                 7 "Change the website"
    _hm 4 "Update things"           8 "Connections (email, keys)"
    echo ""
    _hm f "Find something"          g "New here? A guided first look"
    _hm a "All tools"               q "Leave"
    printf '\n  %sType a number or a letter, then Enter%s   %s(? help)%s : ' "$B" "$R" "$DIM" "$R"
    read -r c || c=q
    case "$c" in
      1) home_check ;; 2) home_people ;; 3) home_backup ;; 4) home_update ;;
      5) home_wrong ;; 6) home_safe ;; 7) home_site ;; 8) home_connect ;;
      f|F|/) home_find ;; g|G) guided_start ;; a|A|9) menu_all ;; c|C) commission_check ;;
      '?'*|h|H|help) _help main.menu ;;
      q|Q) clear 2>/dev/null || true; exit 0 ;;
    esac
  done
}
_hm() { printf '   %s%s%s  %-26s   %s%s%s  %s\n' "$CYN$B" "$1" "$R" "$2" "$CYN$B" "$3" "$R" "$4"; }

# If not on a TTY, a menu is meaningless — point the caller at the tools.
if [ "$IS_TTY" -ne 1 ]; then
  echo "wasp-menu is interactive; run it in a terminal."
  echo "The tools it launches are all in ${BIN} and can be run directly."
  exit 1
fi

main
