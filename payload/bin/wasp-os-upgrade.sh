#!/bin/sh
# =============================================================================
# wasp-os-upgrade.sh — move this VM to the next Alpine release (3.24 -> 3.25)
# =============================================================================
#   wasp-os-upgrade.sh check                 what would change; changes nothing
#   wasp-os-upgrade.sh apply [--yes] [--reboot|--no-reboot]
#                                            back up, stop the site, upgrade
#   wasp-os-upgrade.sh status                release, last OS upgrade, result
#   wasp-os-upgrade.sh after-boot            run once by /etc/local.d after the
#                                            reboot; checks the VM came back
#
# WHY
#
# Alpine supports a release's community repository only until the next release.
# Podman, crun, netavark, skopeo and the CrowdSec firewall bouncer live there,
# so a VM left on 3.24 after 3.25 (released 2026-12-03) gets no more fixes for
# the container runtime that holds the site. update.sh os upgrades packages
# within a release; this moves the release, the way Alpine documents it: point
# the repositories at the new branch, then apk upgrade --available.
#
# WHAT IT DOES, IN ORDER
#
#   check  1. This VM is on 3.24 (the one tested path), and every line in
#             /etc/apk/repositories is one it understands. An unknown line
#             (another mirror layout, a local repository) stops it: a guess
#             about a repository is how a VM ends up with two releases mixed.
#          2. Room on / and /boot.
#          3. What 3.25 would change, read with a temporary repositories file
#             (apk --repositories-file ... upgrade --available --simulate).
#             Nothing on the VM changes, apk's index cache aside.
#          4. Podman's database. Podman 6 (3.25) no longer reads BoltDB; a VM
#             still on it would come up with no containers. Podman 5.8 can
#             migrate, and does so on its own at boot, but that path has a
#             known race; apply migrates first, with everything stopped.
#          5. netavark uses nftables. Podman 6 has no iptables driver.
#   apply  6. Asks for the word UPGRADE once a Proxmox snapshot or backup of
#             this VM exists: that is the way back (the command is printed).
#          7. Keeps /etc/apk/repositories, /etc/apk/world, the installed
#             package list and the crontab in /var/lib/wasp-upgrade/os/<time>/.
#          8. Stops crond (the nightly apk upgrade must not run at the same
#             time) and the site's containers, so MariaDB shuts down cleanly.
#          9. Migrates Podman's database if needed and checks every container
#             is still there.
#         10. Points the repositories at v3.25 and runs apk upgrade --available.
#         11. Checks the result: the release, Podman, and a kernel and initramfs
#             for the boot loader.
#         12. Arranges a check after the reboot (/etc/local.d), and reboots
#             when told to. The check waits for the site, checks the kernel
#             running is the one installed, Podman's database, the containers,
#             the firewall tables and the site's health, records the result,
#             emails it and removes itself.
#
# WHAT IT DOES NOT DO
#
# Take the snapshot (the VM holds no Proxmox credential, by design), or undo
# itself: half an OS upgrade is not something to unpick by hand. The way back
# is the snapshot. A failure before step 10 changes nothing that a restart of
# the services does not put back, and the tool says so.
# =============================================================================
set -u
R="${WASP_ROOT:-}"                       # a filesystem prefix: the tests use one
if [ -z "$R" ] && [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
umask 022

FROM_BRANCH="3.24"
TO_BRANCH="3.25"
REPOS="${R}/etc/apk/repositories"
WORLD="${R}/etc/apk/world"
RELFILE="${R}/etc/alpine-release"
CRONTAB="${R}/etc/crontabs/root"
VARS="${R}/etc/wp-install/vars.sh"
STATE="${R}/var/lib/wasp-upgrade"
OSDIR="${STATE}/os"
PENDING="${OSDIR}/pending"
HISTORY="${STATE}/history.log"
LOCALD="${R}/etc/local.d/90-wasp-os-upgrade.start"
CONFD="${R}/etc/containers/containers.conf.d"
NEED_ROOT_MB="${WASP_OS_NEED_MB:-1024}"
NEED_BOOT_MB="${WASP_OS_NEED_BOOT_MB:-60}"
WAIT_SECS="${WASP_OS_WAIT:-600}"
SERVICES="wp-container squid-container crowdsec-container mariadb-container"  # stop order
CONTAINERS="wordpress mariadb crowdsec squid"

_ok()   { printf '  \033[32m✔\033[0m  %s\n' "$1"; }
_bad()  { printf '  \033[31m✗\033[0m  %s\n' "$1"; }
_warn() { printf '  \033[33m⚠\033[0m  %s\n' "$1"; }
_note() { printf '     %s\n' "$1"; }
_hdr()  { echo ""; echo "$1"; echo "$1" | sed 's/./━/g'; }

_LOCKED=0; _TMP=""
_cleanup() { [ -n "$_TMP" ] && rm -rf "$_TMP"; [ "$_LOCKED" = 1 ] && rmdir "${STATE}/oslock" 2>/dev/null; return 0; }
trap _cleanup EXIT
trap '_cleanup; exit 130' INT TERM
_die() { _bad "$1"; [ -n "${2:-}" ] && _note "$2"; exit "${3:-2}"; }
_lock() {
  mkdir -p "$OSDIR" && chmod 0700 "$STATE" "$OSDIR"
  mkdir "${STATE}/oslock" 2>/dev/null \
    || _die "Another OS upgrade is running (${STATE}/oslock)." "If none is, remove that directory and run this again." 3
  _LOCKED=1
}
_history() { mkdir -p "$STATE"; printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" >> "$HISTORY"; }

_EVBIN="${WASP_EVENT:-/usr/local/bin/wasp-event.sh}"
[ -n "$R" ] && [ -z "${WASP_EVENT:-}" ] && _EVBIN=""
_ev() { [ -n "$_EVBIN" ] && [ -x "$_EVBIN" ] && WASP_EVENT_SOURCE=wasp-os-upgrade "$_EVBIN" "$@" >/dev/null 2>&1; return 0; }
_NOTIFY="${WASP_NOTIFY:-/usr/local/bin/wp-notify.sh}"
[ -n "$R" ] && [ -z "${WASP_NOTIFY:-}" ] && _NOTIFY=""

[ -r "$VARS" ] && . "$VARS" 2>/dev/null
_release() { head -1 "$RELFILE" 2>/dev/null | tr -cd '0-9.'; }
_branch()  { _release | cut -d. -f1,2; }
_mb_free() { df -Pk "$1" 2>/dev/null | awk 'NR==2 { printf "%d", $4/1024 }'; }

# ── repositories ─────────────────────────────────────────────────────────────
# Writes the 3.25 file to $1. Returns 1 (and names the line) for a line it does
# not understand. Comments and blank lines are kept; edge lines are kept as they
# are (edge is not tied to a release) and named.
_EDGE=""
_rewrite_repos() {
  _out="$1"; : > "$_out"; _EDGE=""; _n=0; _rw=0
  while IFS= read -r _l || [ -n "$_l" ]; do
    _n=$((_n + 1))
    _t=$(printf '%s' "$_l" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
    case "$_t" in
      ''|'#'*) printf '%s\n' "$_l" >> "$_out"; continue ;;
    esac
    _tag=""; _url="$_t"
    case "$_t" in '@'*' '*) _tag="${_t%% *} "; _url="${_t#* }"; _url=$(printf '%s' "$_url" | sed 's/^[[:space:]]*//') ;; esac
    if printf '%s' "$_url" | grep -Eq '^https?://[^[:space:]]+/edge/(main|community|testing)/?$'; then
      printf '%s\n' "$_l" >> "$_out"; _EDGE="${_EDGE}${_t}
"; continue
    fi
    if printf '%s' "$_url" | grep -Eq "^https?://[^[:space:]]+/v${FROM_BRANCH}/(main|community)/?\$"; then
      _new=$(printf '%s' "$_url" | sed "s|/v${FROM_BRANCH}/|/v${TO_BRANCH}/|")
      printf '%s%s\n' "$_tag" "$_new" >> "$_out"; _rw=$((_rw + 1)); continue
    fi
    _BADLINE="line ${_n}: ${_t}"
    return 1
  done < "$REPOS"
  [ "$_rw" -gt 0 ] || { _BADLINE="no v${FROM_BRANCH} main or community line"; return 1; }
  return 0
}

_db_backend() { podman info --format '{{.Host.DatabaseBackend}}' 2>/dev/null | tr -d '[:space:]'; }
_containers() { podman ps -a --format '{{.Names}}' 2>/dev/null | sort; }
_nft_driver_ok() {
  grep -hqs '^[[:space:]]*firewall_driver[[:space:]]*=[[:space:]]*"nftables"' "$CONFD"/*.conf "${R}/etc/containers/containers.conf" 2>/dev/null
}
# The kernel flavour this VM boots: the running kernel's (uname -r ends -lts or
# -virt) when world holds that package, else the first in world. A VM can hold
# both (field VMs built from the 3.24.1 cloud image have linux-lts and
# linux-virt, and boot lts).
_kernel_flavor() {
  _rk=$(uname -r 2>/dev/null); _rk="${_rk##*-}"
  if [ -n "$_rk" ] && grep -qx "linux-${_rk}" "$WORLD" 2>/dev/null; then echo "$_rk"; return 0; fi
  grep -Eo '^linux-(lts|virt|edge)$' "$WORLD" 2>/dev/null | head -1 | sed 's/^linux-//'
}
# Installed version of linux-<flavour>, as uname -r spells it (6.18.69-r0 -> 6.18.69-0).
# apk-tools 3's "apk info -v <name>" prints the description, so the full list is read.
_kernel_installed() {
  apk info -v 2>/dev/null | sed -n "s/^linux-${1}-\([0-9][^ ]*\)-r\([0-9]*\)\$/\1-\2/p" | head -1
}

# ── check ────────────────────────────────────────────────────────────────────
# Sets _FAIL=1 on a blocker. Leaves the 3.25 repositories file in $_TMP/repos.
_check() {
  _FAIL=0; _MIGRATE=0; _DRIVER=0
  _TMP=$(mktemp -d "${TMPDIR:-/tmp}/wasp-os.XXXXXX") || _die "Cannot make a temporary directory."
  _hdr "Alpine ${FROM_BRANCH} → ${TO_BRANCH}: what would change"
  _rel=$(_release)
  case "$(_branch)" in
    "$FROM_BRANCH") _ok "This VM runs Alpine ${_rel}" ;;
    "$TO_BRANCH")   _ok "This VM already runs Alpine ${_rel}: nothing to do"
                    _note "For package updates within ${TO_BRANCH}: doas update.sh os"; _NOTHING=1; return 0 ;;
    *) _bad "This VM runs Alpine ${_rel:-unknown}. The tested path is ${FROM_BRANCH} → ${TO_BRANCH} only."; _FAIL=1; return 0 ;;
  esac
  [ -f "$PENDING" ] && { _bad "An OS upgrade is waiting for its after-reboot check ($(cat "$PENDING"))."
                         _note "Reboot, or see: wasp-os-upgrade.sh status"; _FAIL=1; }

  if _rewrite_repos "${_TMP}/repos"; then
    _ok "Repositories understood; ${FROM_BRANCH} lines would point at v${TO_BRANCH}"
    if [ -n "$_EDGE" ]; then
      _warn "Edge repositories are kept as they are (not tied to a release):"
      printf '%s' "$_EDGE" | sed 's/^/       /'
    fi
  else
    _bad "/etc/apk/repositories has a line this tool does not understand (${_BADLINE})."
    _note "Point it at an Alpine mirror's v${FROM_BRANCH}/main and v${FROM_BRANCH}/community, or remove it, then run this again."
    _FAIL=1
  fi

  _rf=$(_mb_free "${R}/"); _bf=$(_mb_free "${R}/boot")
  if [ -n "$_rf" ] && [ "$_rf" -lt "$NEED_ROOT_MB" ]; then _bad "${_rf} MB free on / (needs ${NEED_ROOT_MB})"; _FAIL=1
  else _ok "${_rf:-?} MB free on /"; fi
  if [ -n "$_bf" ] && [ "$_bf" -lt "$NEED_BOOT_MB" ]; then _bad "${_bf} MB free on /boot (a new kernel and initramfs need ${NEED_BOOT_MB})"; _FAIL=1; fi

  _be=$(_db_backend)
  case "$_be" in
    sqlite) _ok "Podman's database is SQLite (Podman 6 reads it)" ;;
    boltdb) _warn "Podman's database is BoltDB. Podman 6 cannot read it."
            _note "apply migrates it to SQLite first, with every container stopped (podman system migrate --migrate-db)."
            _MIGRATE=1 ;;
    *)      _bad "Cannot read Podman's database backend (podman info): ${_be:-no answer}"; _FAIL=1 ;;
  esac
  if _nft_driver_ok; then _ok "netavark uses nftables"
  else _warn "netavark's firewall driver is not set to nftables; Podman 6 has no iptables driver."
       _note "apply adds containers.conf.d/10-netavark-nftables.conf (as new VMs have)."; _DRIVER=1; fi

  if [ "$_FAIL" = 0 ]; then
    echo ""
    echo "  Reading Alpine ${TO_BRANCH}'s package lists (changes nothing here)…"
    if ! apk --repositories-file "${_TMP}/repos" update >"${_TMP}/update.log" 2>&1; then
      _bad "apk could not read the ${TO_BRANCH} repositories:"; tail -5 "${_TMP}/update.log" | sed 's/^/       /'; _FAIL=1
    elif ! apk --repositories-file "${_TMP}/repos" upgrade --available --simulate >"${_TMP}/sim.log" 2>&1; then
      _bad "apk would not upgrade cleanly to ${TO_BRANCH}:"; tail -8 "${_TMP}/sim.log" | sed 's/^/       /'
      _note "Usually a package installed from edge or by hand that ${TO_BRANCH} conflicts with."; _FAIL=1
      grep -q 'trivy' "${_TMP}/sim.log" && \
        _note "Trivy from edge/testing: doas apk del trivy && doas update.sh trivy   (the pinned, verified copy), then check again."
    else
      _cnt=$(grep -Ec '^\([0-9]+/[0-9]+\)' "${_TMP}/sim.log")   # apk 3 also lists same-version "Replacing" lines
      _ok "apk would change ${_cnt} packages, with no conflicts"
      grep -E '^\([0-9]+/[0-9]+\) (Upgrading|Installing) (podman|crun|netavark|aardvark-dns|linux-(lts|virt)|busybox|musl|openssl|openssh|nftables|cs-firewall-bouncer|skopeo|trivy|conmon) ' "${_TMP}/sim.log" \
        | sed 's/^([0-9]*\/[0-9]*) /       /'
    fi
  fi
  _kf=$(_kernel_flavor)
  [ -n "$_kf" ] && _note "Kernel: linux-${_kf} (running $(uname -r)); the new one runs after the reboot."
  return 0
}

_snapshot_advice() {
  echo ""
  echo "  The way back is a Proxmox snapshot or backup of this VM taken today. On the"
  echo "  Proxmox host, before typing UPGRADE:"
  echo "     qm snapshot ${PVE_VMID:-<vmid>} pre-alpine-${TO_BRANCH} --description \"before Alpine ${TO_BRANCH}\""
  echo "  (or a backup to Proxmox Backup Server). To go back:  qm rollback ${PVE_VMID:-<vmid>} pre-alpine-${TO_BRANCH}"
  _hv="${R}/usr/local/bin/wasp-offsite-backup.sh"
  if [ -z "$R" ] && [ -x "$_hv" ]; then
    _hl=$("$_hv" hv-check 2>/dev/null) && _note "This VM sees a recent Proxmox backup: ${_hl}" || :
  fi
}

_confirm() {
  [ "${_YES:-0}" = 1 ] && return 0
  [ -t 0 ] || _die "Not a terminal: re-run with --yes once a snapshot exists." "" 1
  printf '  Snapshot or backup taken? Type UPGRADE to continue: '
  read -r _ans || _ans=""
  _ans=$(printf '%s' "$_ans" | tr -d ' \t\r')
  [ "$_ans" = UPGRADE ] || _die "Not applied. Nothing was changed." "" 1
}

_svc() { rc-service "$1" "$2" >/dev/null 2>&1; }
_restart_all() {
  for _s in mariadb-container crowdsec-container squid-container wp-container; do _svc "$_s" start || _warn "Could not start ${_s}"; done
  _svc crond start || :
}

_install_after_boot() {
  mkdir -p "${R}/etc/local.d"
  cat > "$LOCALD" <<'LOCALD'
#!/bin/sh
# Written by wasp-os-upgrade.sh apply: one check after the reboot, then removed.
( sleep 20; /usr/local/bin/wasp-os-upgrade.sh after-boot >/dev/null 2>&1 ) &
LOCALD
  chmod 0755 "$LOCALD"
  rc-update add local default >/dev/null 2>&1 || _warn "Could not enable OpenRC's local service: run  doas wasp-os-upgrade.sh after-boot  after the reboot"
}

# ── apply ────────────────────────────────────────────────────────────────────
_apply() {
  _lock; _NOTHING=0
  _check
  [ "${_NOTHING:-0}" = 1 ] && exit 0
  [ "$_FAIL" = 0 ] || _die "Not applied: fix what is marked ✗ above. Nothing was changed." "" 1
  _snapshot_advice
  _confirm

  _ts=$(date -u +%Y%m%dT%H%M%SZ); _bk="${OSDIR}/${_ts}"
  mkdir -p "$_bk" && chmod 0700 "$_bk"
  cp -p "$REPOS" "${_bk}/repositories"; cp -p "$WORLD" "${_bk}/world" 2>/dev/null
  apk info -v 2>/dev/null | sort > "${_bk}/installed.txt"
  cp -p "$CRONTAB" "${_bk}/crontab" 2>/dev/null
  _release > "${_bk}/from-release"
  _containers > "${_bk}/containers.txt"
  _ok "Kept the repositories, world, package list and crontab in ${_bk}"
  _from=$(_release)
  _history "os-upgrade start ${_from} -> ${TO_BRANCH} (${_bk})"
  _ev update info "Alpine upgrade started: ${_from} -> ${TO_BRANCH}" phase=start component=alpine

  _hdr "Stopping the site"
  _svc crond stop || :
  for _s in $SERVICES; do
    if _svc "$_s" stop; then _ok "Stopped ${_s}"; else _warn "${_s} did not stop cleanly (or was not running)"; fi
  done

  if [ "$_MIGRATE" = 1 ]; then
    _hdr "Podman: BoltDB → SQLite"
    if ! podman system migrate --migrate-db >"${_bk}/migrate.log" 2>&1 || [ "$(_db_backend)" != sqlite ]; then
      _bad "The migration did not finish (log: ${_bk}/migrate.log). Nothing else was changed."
      _restart_all; _ev update high "Alpine upgrade stopped: Podman database migration failed" phase=end component=alpine
      _history "os-upgrade stopped: podman migrate failed"; exit 1
    fi
    if [ "$(_containers)" != "$(cat "${_bk}/containers.txt")" ]; then
      _bad "Containers differ after the migration:"; _containers | diff "${_bk}/containers.txt" - | sed 's/^/       /'
      _note "Nothing else was changed. Restore the snapshot, or look before going on."
      _history "os-upgrade stopped: containers differ after migrate"; exit 1
    fi
    _ok "Podman now uses SQLite; every container is still there"
  fi
  if [ "$_DRIVER" = 1 ]; then
    mkdir -p "$CONFD"
    printf '[network]\nfirewall_driver = "nftables"\n' > "${CONFD}/10-netavark-nftables.conf"
    _ok "netavark set to nftables"
  fi

  _hdr "Upgrading to Alpine ${TO_BRANCH}"
  cp "${_TMP}/repos" "${REPOS}.wasp-new" && chmod 0644 "${REPOS}.wasp-new" && mv "${REPOS}.wasp-new" "$REPOS" \
    || { _bad "Could not write ${REPOS}"; _restart_all; exit 1; }
  _ok "Repositories point at v${TO_BRANCH}"
  if ! apk update >"${_bk}/apk-update.log" 2>&1; then
    cp -p "${_bk}/repositories" "$REPOS"
    _bad "apk update failed; the ${FROM_BRANCH} repositories are back (log: ${_bk}/apk-update.log)."
    _restart_all; _history "os-upgrade stopped: apk update failed"
    _ev update high "Alpine upgrade stopped: apk update failed" phase=end component=alpine; exit 1
  fi
  echo "  Upgrading every package to ${TO_BRANCH} (log: ${_bk}/apk-upgrade.log)…"
  if ! apk upgrade --available >"${_bk}/apk-upgrade.log" 2>&1; then
    tail -10 "${_bk}/apk-upgrade.log" | sed 's/^/       /'
    _bad "apk upgrade did not finish. The VM may hold packages from both releases."
    _note "Run it again:  doas apk upgrade --available   — or restore the snapshot."
    _note "The site stays stopped until you choose. Do not reboot before one of those."
    _history "os-upgrade FAILED in apk upgrade (${_bk})"
    _ev update critical "Alpine upgrade FAILED during apk upgrade" phase=end component=alpine
    exit 1
  fi
  _to=$(_release)
  _probs=0
  case "$_to" in "$TO_BRANCH".*|"$TO_BRANCH") _ok "Alpine ${_to}" ;; *) _bad "/etc/alpine-release reads ${_to:-nothing}"; _probs=1 ;; esac
  _pv=$(podman --version 2>/dev/null | awk '{print $NF}'); [ -n "$_pv" ] && _ok "Podman ${_pv}" || { _bad "podman does not run"; _probs=1; }
  _kf=$(_kernel_flavor)
  if [ -n "$_kf" ]; then
    if [ -s "${R}/boot/vmlinuz-${_kf}" ] && [ -s "${R}/boot/initramfs-${_kf}" ]; then
      _ok "Kernel and initramfs for linux-${_kf} are in /boot"
    else _bad "/boot/vmlinuz-${_kf} or /boot/initramfs-${_kf} is missing: do NOT reboot; restore the snapshot"; _probs=1; fi
    for _bc in "${R}/boot/extlinux.conf" "${R}/boot/grub/grub.cfg"; do
      [ -f "$_bc" ] || continue
      grep -q "vmlinuz-${_kf}" "$_bc" && _ok "$(basename "$_bc") boots vmlinuz-${_kf}" \
        || { _bad "$(basename "$_bc") does not name vmlinuz-${_kf}: do NOT reboot"; _probs=1; }
    done
  fi
  if [ "$_probs" = 1 ]; then
    _history "os-upgrade FAILED post-checks (${_bk})"
    _ev update critical "Alpine upgrade to ${TO_BRANCH} failed its checks" phase=end component=alpine
    exit 1
  fi

  printf '%s %s %s\n' "$_from" "$_to" "$_bk" > "$PENDING"
  _install_after_boot
  _history "os-upgrade applied ${_from} -> ${_to}; reboot pending"
  _ev update info "Alpine upgrade applied: ${_from} -> ${_to}, reboot pending" phase=apply component=alpine

  echo ""
  _ok "Alpine ${_to} is installed. The new kernel and Podman run after a reboot."
  _note "After it, a check runs on its own (wasp-os-upgrade.sh status shows the result)."
  _note "Then bring the Proxmox notes up to date:  wasp-pve-notes.sh"
  _rb="${_REBOOT:-ask}"
  if [ "$_rb" = ask ]; then
    if [ -t 0 ]; then printf '  Reboot now? [Y/n] '; read -r _a || _a=n
      case "$_a" in n|N|no|NO) _rb=no ;; *) _rb=yes ;; esac
    else _rb=no; fi
  fi
  if [ "$_rb" = yes ]; then
    _ok "Rebooting"; _cleanup; sync; reboot; exit 0
  fi
  _warn "Not rebooting. The site is started again on the old kernel; reboot soon:"
  _note "the old kernel's modules are gone, so anything that needs a new module fails until then."
  _restart_all
  exit 0
}

# ── after-boot ───────────────────────────────────────────────────────────────
_after_boot() {
  [ -f "$PENDING" ] || { rm -f "$LOCALD"; exit 0; }
  read -r _from _to _bk < "$PENDING"
  _out="${_bk}/after-boot.txt"; mkdir -p "$_bk"
  _fails=0
  {
    echo "Alpine ${_from} -> ${_to}: after the reboot, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    _cur=$(_release)
    [ "$_cur" = "$_to" ] && echo "ok   release ${_cur}" || { echo "FAIL release reads ${_cur}, expected ${_to}"; _fails=1; }
    _kf=$(_kernel_flavor)
    if [ -n "$_kf" ]; then
      _kv=$(_kernel_installed "$_kf")
      _run=$(uname -r)
      case "$_run" in "${_kv}-${_kf}") echo "ok   kernel ${_run}" ;;
        *) echo "FAIL running kernel ${_run}, installed linux-${_kf} ${_kv}"; _fails=1 ;; esac
    fi
    _be=$(_db_backend)
    [ "$_be" = sqlite ] && echo "ok   podman $(podman --version 2>/dev/null | awk '{print $NF}'), database sqlite" \
      || { echo "FAIL podman database: ${_be:-no answer}"; _fails=1; }
    _w=0
    while :; do
      _up=$(podman ps --format '{{.Names}}' 2>/dev/null)
      _miss=""; for _c in $CONTAINERS; do printf '%s\n' "$_up" | grep -qx "$_c" || _miss="${_miss} ${_c}"; done
      [ -z "$_miss" ] || [ "$_w" -ge "$WAIT_SECS" ] && break
      sleep 10; _w=$((_w + 10))
    done
    [ -z "$_miss" ] && echo "ok   containers running: ${CONTAINERS}" || { echo "FAIL not running:${_miss}"; _fails=1; }
    _tables=$(nft list tables 2>/dev/null)
    printf '%s\n' "$_tables" | grep -q 'inet filter' && echo "ok   firewall: WASP's table loaded" || { echo "FAIL firewall: no inet filter table"; _fails=1; }
    printf '%s\n' "$_tables" | grep -q 'netavark' && echo "ok   firewall: container networking (netavark) loaded" || { echo "FAIL firewall: no netavark table"; _fails=1; }
    if [ -x "${R}/usr/local/bin/wp-health-check.sh" ]; then
      if "${R}/usr/local/bin/wp-health-check.sh" wordpress 80 >/dev/null 2>&1; then echo "ok   the site answers (wp-health-check)"
      else echo "FAIL wp-health-check fails"; _fails=1; fi
    fi
    [ "$_fails" = 0 ] && echo "RESULT ok" || echo "RESULT problems"
  } > "$_out" 2>&1
  chmod 0600 "$_out"
  rm -f "$PENDING" "$LOCALD"
  if grep -q '^RESULT ok' "$_out"; then
    _history "os-upgrade ${_from} -> ${_to} checked after reboot: ok"
    _ev update info "Alpine upgrade finished: ${_from} -> ${_to}, checked after reboot" phase=end component=alpine
    _subj="Alpine ${_to} upgrade finished"
  else
    _history "os-upgrade ${_from} -> ${_to} checked after reboot: PROBLEMS (${_out})"
    _ev update high "Alpine upgrade to ${_to}: problems after reboot" phase=end component=alpine
    _subj="Alpine ${_to} upgrade: PROBLEMS after the reboot"
  fi
  if [ -n "$_NOTIFY" ] && [ -x "$_NOTIFY" ]; then
    { cat "$_out"; echo ""; echo "Proxmox notes: run  wasp-pve-notes.sh  on the VM and paste its command on the host."; } > "${_out}.mail"
    NOTIFY_COOLDOWN_HOURS=0 "$_NOTIFY" wasp-os-upgrade "$_subj" "${_out}.mail" >/dev/null 2>&1 || :
    rm -f "${_out}.mail"
  fi
  logger -t wasp-os-upgrade "$_subj" 2>/dev/null || :
  exit 0
}

_status() {
  _hdr "Alpine"
  _note "Release: $(_release)   kernel: $(uname -r)"
  case "$(_branch)" in "$FROM_BRANCH") _warn "Alpine ${FROM_BRANCH}'s community repository (Podman, crun, the firewall bouncer) is no longer supported: wasp-os-upgrade.sh check" ;; esac
  [ -f "$PENDING" ] && _warn "Upgrade applied, reboot pending: $(cat "$PENDING")"
  _last=$(ls -1d "${OSDIR}"/2* 2>/dev/null | tail -1)
  if [ -n "$_last" ] && [ -f "${_last}/after-boot.txt" ]; then
    echo ""; echo "  Last after-reboot check (${_last}):"; sed 's/^/     /' "${_last}/after-boot.txt"
  fi
  grep ' os-upgrade ' "$HISTORY" 2>/dev/null | tail -5 | sed 's/^/     /'
  return 0
}

_cmd="${1:-}"; [ $# -gt 0 ] && shift
_YES=0; _REBOOT=ask
while [ $# -gt 0 ]; do
  case "$1" in
    --yes|-y) _YES=1 ;;
    --reboot) _REBOOT=yes ;;
    --no-reboot) _REBOOT=no ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac; shift
done
case "$_cmd" in
  check)      _NOTHING=0; _check; [ "$_FAIL" = 0 ] || exit 1
              [ "${_NOTHING:-0}" = 1 ] || { _snapshot_advice; echo ""; echo "  To apply:  doas wasp-os-upgrade.sh apply"; } ;;
  apply)      _apply ;;
  after-boot) _after_boot ;;
  status)     _status ;;
  *)          sed -n '4,10p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
