#!/bin/sh
# =============================================================================
# wasp-host-scan.sh — the VM under the site: is it patched, and is it vulnerable?
# =============================================================================
#   wasp-host-scan.sh                 check everything and say what to do
#   wasp-host-scan.sh --quick         the same without Trivy (seconds)
#   wasp-host-scan.sh --notify        the daily job: silent, emails what is new
#   wasp-host-scan.sh patch           install Alpine's updates (nightly), and say
#                                     so when that fails
#   wasp-host-scan.sh status          the last result
#
# 10.59. Trivy checked each container image before an update, and nothing checked
# what the containers run ON: Alpine's packages, the kernel, Podman, crun, SSH.
# They were updated nightly by a cron line that logged success and said nothing
# about failure. Nor was an image looked at again once it was running.
#
#   PATCHED?     when updates last went in; what is still waiting; whether the
#                running kernel is the installed one; which programs still run from
#                files an update replaced
#   VULNERABLE?  Alpine packages and the kernel, from Alpine's own advisories; the
#                libraries built into Podman and the other Go programs; the images
#                the containers are running
#
# WHAT IT CANNOT SEE. Alpine publishes an advisory when it has a fix, so a flaw
# with none yet is not listed, and it publishes few for its kernel: for that one,
# "the newest is installed and running" is the check. A flaw in a library inside Podman does not always
# reach Podman: those are named, with the only cure, a newer package. And nothing
# here covers the Proxmox host.
#
# Exit: 0 nothing to do   1 something to do   2 a check could not be completed
# =============================================================================
set -u
R="${WASP_ROOT:-}"
STATE="${WASP_HOST_STATE:-${R}/var/lib/wasp-host-scan}"
CACHE="${TRIVY_CACHE_DIR:-/var/cache/trivy}"
NOTIFY="${WASP_NOTIFY:-/usr/local/bin/wp-notify.sh}"
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "ERROR: must run as root" >&2; exit 1
fi
mkdir -p "$STATE" && chmod 700 "$STATE" || exit 2

_st() { sed -n "s/^$1=//p" "$STATE/last" 2>/dev/null | head -1; }
_log() { logger -t wasp-host "$1" 2>/dev/null || true; }
_date() { date -u -d "@$1" '+%Y-%m-%d %H:%M UTC' 2>/dev/null || echo "$1"; }

# ── patch: the nightly update ───────────────────────────────────────────────
if [ "${1:-}" = patch ]; then
  _o=$(mktemp); _rc=0
  { apk update -q && apk upgrade --no-cache; } > "$_o" 2>&1 || _rc=$?
  _n=$(grep -cE '^\([0-9]+/[0-9]+\) (Upgrading|Installing|Replacing)' "$_o") || _n=0
  if [ "$_rc" = 0 ]; then
    printf 'at=%s\nresult=ok\npackages=%s\n' "$(date +%s)" "$_n" > "$STATE/patch"; rm -f "$STATE/patch.failed"
    _log "Alpine updates installed: ${_n} package(s)"; echo "Alpine updates installed: ${_n} package(s)"
  else
    [ -f "$STATE/patch.failed" ] || date +%s > "$STATE/patch.failed"
    _log "Alpine update FAILED (exit ${_rc})"; echo "Alpine update FAILED (exit ${_rc}):" >&2; tail -5 "$_o" >&2
    # One bad night is a mirror having a bad night. The second is worth an email.
    if [ $(( $(date +%s) - $(cat "$STATE/patch.failed") )) -ge 72000 ] && [ -x "$NOTIFY" ]; then
      { echo "Alpine's security updates have failed since $(_date "$(cat "$STATE/patch.failed")")."; echo; tail -20 "$_o"; echo; echo "On the VM:  doas wasp-host-scan.sh patch"; } > "$_o.m"
      "$NOTIFY" host-patch "Security updates are not installing" "$_o.m" >/dev/null 2>&1; rm -f "$_o.m"
    fi
  fi
  rm -f "$_o"; exit "$_rc"
fi

if [ "${1:-}" = status ]; then
  [ -r "$STATE/last" ] || { echo "Never run on this VM:  doas wasp-host-scan.sh"; exit 2; }
  echo "Last checked $(_date "$(_st at)"): $(_st result)"; cat "$STATE/report" 2>/dev/null; exit 0
fi

QUICK=0; MAIL=0
case "${1:-}" in '') ;; --quick) QUICK=1 ;; --notify) MAIL=1 ;; *) sed -n '5,10p' "$0"; exit 2 ;; esac
command -v jq >/dev/null 2>&1 || QUICK=1
REP=$(mktemp); W=$(mktemp -d); trap 'rm -rf "$REP" "$W"' EXIT INT TERM
DO=0; MISS=0; NCRIT=0; NNA=0; NHIGH=0
_h()   { printf '\n%s\n' "$1" >> "$REP"; }
_ok()  { printf '  [ok]     %s\n' "$1" >> "$REP"; }
_do()  { DO=$((DO + 1)); printf '  [TO DO]  %s\n' "$1" >> "$REP"; [ -z "${2:-}" ] || printf '           %s\n' "$2" >> "$REP"; }
_no()  { MISS=$((MISS + 1)); printf '  [NOT CHECKED]  %s\n' "$1" >> "$REP"; }
_say() { printf '           %s\n' "$1" >> "$REP"; }

# ── Is it patched? ──────────────────────────────────────────────────────────
_h "UPDATES"
_pa=$(sed -n 's/^at=//p' "$STATE/patch" 2>/dev/null)
if [ -f "$STATE/patch.failed" ]; then
  _do "Alpine's updates have been failing since $(_date "$(cat "$STATE/patch.failed")")" "doas wasp-host-scan.sh patch"
elif [ -z "$_pa" ]; then
  _say "The nightly update has not reported yet (it runs at 03:00 UTC)."
elif [ $(( ($(date +%s) - _pa) / 3600 )) -gt 50 ]; then
  _do "The nightly update last ran $(_date "$_pa")" "Is cron running?  doas rc-service crond status"
else
  _ok "Updates last installed $(_date "$_pa")"
fi
if apk update -q >/dev/null 2>&1; then
  apk version -q -l '<' 2>/dev/null | grep . > "$W/pend"; _np=$(grep -c . "$W/pend") || _np=0
  if [ "$_np" -gt 0 ]; then
    _do "${_np} package(s) have an update waiting: $(head -8 "$W/pend" | tr '\n' ' ')" "doas wasp-host-scan.sh patch"
  else _ok "Every Alpine package is the newest its release offers"; fi
else _no "package updates: Alpine's servers could not be reached"; fi

# An Alpine kernel update removes the old kernel's modules. A running kernel with
# none on disk has been replaced, and only a reboot puts the new one to work.
_kr=$(uname -r)
if [ -d "${R}/lib/modules/${_kr}" ]; then _ok "The running kernel is the installed one (${_kr})"
else
  _do "A newer kernel is installed but not running (running ${_kr}; on disk: $(ls "${R}/lib/modules" 2>/dev/null | tr '\n' ' '))" \
      "Reboot at a quiet time. The site is down for about a minute:  doas reboot"
fi
# The kernel flaws that matter here, by the release that fixed each (10.59). Alpine
# ships upstream's own numbers and publishes few advisories for its kernel, so
# Trivy does not list these. Columns: branch, then the first fixed release for
# CVE-2026-98432, CVE-2026-139281 and CVE-2026-145930.
_ker() { # kernel release -> the CVEs it has, or "?" for a branch not listed
  printf '%s\n' "$1" | sed 's/[^0-9.].*//' | awk -F. '
    BEGIN { split("6.1 6.6 6.12 6.18 7.2 7.3", b, " ")
      f["6.1"]="190 193 195"; f["6.6"]="159 163 165"; f["6.12"]="113 119 122"; f["6.18"]="56 65 68"; f["7.2"]="10 - -"; f["7.3"]="0 6 9"
      split("CVE-2026-98432 CVE-2026-139281 CVE-2026-145930", n, " ") }
    { k = $1 "." $2; if ($1 > 7 || ($1 == 7 && $2 > 3)) exit; if (!(k in f)) { print "?"; exit }
      split(f[k], v, " "); o = ""
      for (i = 1; i <= 3; i++) if (v[i] == "-" || $3 + 0 < v[i] + 0) o = o (o == "" ? "" : " ") n[i]
      print o }'
}
_kv=$(_ker "$_kr")
case "$_kv" in
  '')  _ok "The running kernel has the fixes for the kernel flaws WASP follows" ;;
  '?') _do "The running kernel (${_kr}) is from a branch WASP does not follow" "doas wasp-os-upgrade.sh check" ;;
  *)   _do "The running kernel (${_kr}) is open to ${_kv}" "doas wasp-host-scan.sh patch, then: doas reboot" ;;
esac
if ! command -v nft >/dev/null 2>&1; then :
elif nft list table inet filter 2>/dev/null | grep -q wasp-cve-2026-98432; then _ok "The firewall drops the packets CVE-2026-98432 and CVE-2026-139281 need"
else _do "The firewall does not drop the packets CVE-2026-98432 needs" "doas wasp-upgrade.sh apply"; fi
if grep -q '^tls ' "${R}/proc/modules" 2>/dev/null; then _do "The kernel's TLS module is loaded, which CVE-2026-145930 needs" "doas reboot   (WASP keeps it from loading again)"; fi
if command -v sshd >/dev/null 2>&1 && sshd -T 2>/dev/null | grep -qi '^passwordauthentication yes'; then
  _do "SSH accepts passwords (CVE-2026-123158 got past them on Alpine in November)" "Once your key works: set 'PasswordAuthentication no' in /etc/ssh/sshd_config, then doas rc-service sshd restart"
fi

_old=""
for _p in "${R}"/proc/[0-9]*; do
  # Not the programs inside containers: those are the images' business.
  grep -qE '/(libpod|containers|crun)' "$_p/cgroup" 2>/dev/null && continue
  case "$(readlink "$_p/exe" 2>/dev/null)" in *' (deleted)') _old="${_old}$(cat "$_p/comm" 2>/dev/null)
" ;; esac
done
_old=$(printf '%s' "$_old" | sort -u | grep . | tr '\n' ' ')
if [ -n "$_old" ]; then _do "Still running the version from before an update: ${_old}" "Restart the service, or reboot"
else _ok "No program is still running from a file an update replaced"; fi

# ── Is it vulnerable? ───────────────────────────────────────────────────────
_jq='[.Results[]? | . as $r | .Vulnerabilities[]? | {s:.Severity, id:.VulnerabilityID, p:.PkgName, v:.InstalledVersion, f:(.FixedVersion // ""), c:$r.Class, t:$r.Target}] | unique_by([.id,.p,.t])'
_trivy() { # out, trivy arguments...
  _to="$1"; shift
  mkdir -p "$CACHE/tmp" 2>/dev/null   # not /tmp: 256 MB of memory, and an image or the database is larger (10.61)
  TMPDIR="$CACHE/tmp" timeout 1200 nice -n 10 trivy "$@" --cache-dir "$CACHE" --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed \
    --quiet --no-progress --format json --output "$W/raw" >/dev/null 2>"$W/err" || return 1
  jq -c "$_jq" "$W/raw" > "$_to" 2>/dev/null && [ -s "$_to" ]
}
_c() { jq "[.[] | select(.s == \"$2\")] | length" "$1"; }
_tally() { NCRIT=$((NCRIT + $(_c "$1" CRITICAL))); NHIGH=$((NHIGH + $(_c "$1" HIGH))); jq -r '.[] | select(.s == "CRITICAL") | "\(.id) \(.p) \(.t)"' "$1" >> "$W/crit"; }
_list() { jq -r '.[] | "\(.s) \(.id)  \(.p) \(.v) -> \(.f)"' "$1" | sort | head -12 | sed 's/^/           /' >> "$REP"; }
: > "$W/crit"; : > "$W/all"
# For the Hive: every flaw once per part, whichever of its programs carry it. It
# is "not affected" only if that holds for each of those programs.
_keep() { jq -c --arg w "$1" 'group_by([.id, .p, .v])[] | {where: $w, severity: .[0].s, cve: .[0].id, component: (.[0].p + " " + .[0].v), fix: .[0].f,
  na: (if all(.na // "" | length > 0) then ([.[].na] | unique | join(" ")) else "" end)}' "$2" >> "$W/all"; }

# ── Can anybody reach it? (10.82) ───────────────────────────────────────────
# A scanner reads what is in an image, not what runs. Some programs in there
# are never started, or are started once with nothing from outside. Their flaws
# are labelled "not affected", with the reason, and counted apart; they are never
# left out. Rules:
#   - the reason is checked on this VM, now. Not checked means no label;
#   - it is about a program, by its full path, not about a list of CVE numbers;
#   - nothing here can be set from outside this signed file.
_unused_prog() { # container, path in it: there, not running, and gives nobody more rights
  podman exec "$1" sh -c '[ -f "/$0" ] && [ ! -u "/$0" ] && [ ! -g "/$0" ]' "$2" >/dev/null 2>&1 || return 1
  _c15=$(printf '%.15s' "${2##*/}")
  for _p in "${R}"/proc/[0-9]*; do [ "$(cat "$_p/comm" 2>/dev/null)" = "$_c15" ] && return 1; done
  return 0
}
_why_not() { # container, program: why its flaws cannot be used here; nothing = they may be
  case "$1:$2" in
    mariadb:usr/local/bin/gosu)
      _unused_prog "$1" "$2" && echo "gosu runs once, when the database starts, on a fixed command. Nothing from outside reaches it." ;;
    crowdsec:usr/local/bin/yq)
      _unused_prog "$1" "$2" && echo "yq only reads CrowdSec's own settings, when it starts. Nothing from outside reaches it." ;;
    crowdsec:usr/local/lib/crowdsec/plugins/notification-*)
      # Started by CrowdSec only for a profile with a notifications list. A
      # profile that cannot be read is not a profile without one.
      _pf=$(podman exec "$1" sh -c 'cat /etc/crowdsec/profiles.yaml && { cat /etc/crowdsec/profiles.yaml.local 2>/dev/null || true; }' 2>/dev/null) || return 0
      printf '%s\n' "$_pf" | grep -q '^name:' || return 0
      printf '%s\n' "$_pf" | grep -qE '^[^#]*notifications["'"'"']?[[:space:]]*:' && return 0
      podman exec "$1" grep -qE '^[[:space:]]*profiles_path:[[:space:]]*/etc/crowdsec/profiles\.yaml[[:space:]]*$' /etc/crowdsec/config.yaml >/dev/null 2>&1 || return 0
      _unused_prog "$1" "$2" && echo "CrowdSec's notification add-ons are off: no profile uses one, so none is started." ;;
  esac
}
_label() { # container, file: adds .na to each flaw
  jq -r '[.[].t] | unique[]' "$2" | while IFS= read -r _t; do
    _w=$(_why_not "$1" "$_t") || _w=""
    [ -z "$_w" ] || jq -cn --arg t "$_t" --arg w "$_w" '{($t): $w}'
  done | jq -s 'add // {}' > "$W/why" && jq -c --slurpfile y "$W/why" 'map(. + {na: ($y[0][.t] // "")})' "$2" > "$W/lab" && [ -s "$W/lab" ] && mv "$W/lab" "$2"
}

_h "KNOWN VULNERABILITIES: ALPINE AND PODMAN"
if [ "$QUICK" = 1 ]; then _say "Skipped (--quick)."
elif ! command -v trivy >/dev/null 2>&1; then _no "Trivy is not installed: doas update.sh trivy"
else
  # The sites' files, the containers' storage and staged imports are other
  # scans' work, and would take this one from seconds to an hour.
  if _trivy "$W/host" rootfs --skip-dirs /var/lib/containers --skip-dirs /home --skip-dirs /var/lib/wasp-import \
       --skip-dirs /var/lib/wp-quarantine --skip-dirs /var/cache --skip-dirs /proc --skip-dirs /sys --skip-dirs /dev "${R:-/}"; then
    jq -c '[.[] | select(.c == "os-pkgs")]' "$W/host" > "$W/os"; jq -c '[.[] | select(.c != "os-pkgs")]' "$W/host" > "$W/lib"
    # A scan that did not recognise the system finds nothing and looks clean.
    if [ "$(jq '[.Results[]? | select(.Class == "os-pkgs")] | length' "$W/raw")" = 0 ]; then
      _no "Alpine's packages: Trivy did not recognise this release"
    elif [ "$(jq length "$W/os")" = 0 ]; then _ok "Alpine packages: no HIGH or CRITICAL flaw with a fix"
    else
      _do "Alpine packages: $(_c "$W/os" CRITICAL) critical, $(_c "$W/os" HIGH) high, all with a fix" "doas wasp-host-scan.sh patch   (then reboot if the kernel is among them)"
      _list "$W/os"; _tally "$W/os"; _keep "Alpine packages" "$W/os"
    fi
    if [ "$(jq length "$W/lib")" = 0 ]; then _ok "Podman and the other programs: no HIGH or CRITICAL flaw in what is built into them"
    else
      # Named, not counted as something to do: the operator cannot patch a library
      # inside a program, and most never reach the program's own use of it.
      printf '  [note]   Flaws in libraries built into programs. The cure is a newer package, which the nightly update installs once Alpine has it:\n' >> "$REP"
      jq -r 'group_by(.t)[] | "\(.[0].t): \([.[] | select(.s == "CRITICAL")] | length) critical, \([.[] | select(.s == "HIGH")] | length) high"' "$W/lib" | sed 's/^/           /' >> "$REP"
    fi
  else _no "Alpine and Podman: $(tail -1 "$W/err" | cut -c1-160)"; fi
fi

_h "KNOWN VULNERABILITIES: THE CONTAINER IMAGES NOW RUNNING"
if [ "$QUICK" = 1 ] || ! command -v trivy >/dev/null 2>&1; then _say "Skipped."
else
  for _n in $(podman ps --format '{{.Names}}' 2>/dev/null | sort); do
    _im=$(podman inspect "$_n" --format '{{.ImageName}}' 2>/dev/null)
    # An image built on this VM (country filtering, localhost/...) is in no
    # registry, and Podman has no socket here for Trivy to ask. Its files are
    # mounted read-only and scanned instead (10.74): until then the WordPress
    # image of every site with country filtering was "not checked".
    _how=image; _mt=""
    case "$_im" in localhost/*) _mt=$(podman image mount "$_im" 2>/dev/null) && [ -d "$_mt/etc" ] && { _how=rootfs; } ;; esac
    _sc=0; _trivy "$W/img" "$_how" "${_mt:-$_im}" || _sc=1
    [ -z "$_mt" ] || podman image unmount "$_im" >/dev/null 2>&1
    # A folder without an operating system in it is not a clean result.
    [ "$_how" = image ] || [ "$_sc" = 1 ] || jq -e '[.Results[]? | select(.Class == "os-pkgs")] | length > 0' "$W/raw" >/dev/null 2>&1 || { _sc=1; echo "Trivy did not recognise the system in it" > "$W/err"; }
    if [ "$_sc" = 0 ]; then
      _label "$_n" "$W/img" || true
      _keep "$_n" "$W/img"
      jq -c 'map(select(.na // "" | length == 0))' "$W/img" > "$W/aff"; _nn=$(( $(jq length "$W/img") - $(jq length "$W/aff") )); NNA=$((NNA + _nn))
      if [ "$(jq length "$W/aff")" = 0 ]; then
        _ok "${_n}: no HIGH or CRITICAL flaw with a fix$([ "$_nn" = 0 ] || echo " that anybody could use")"
      else
        case "$_n" in wordpress) _u="update.sh wp" ;; mariadb) _u="update.sh db" ;; crowdsec) _u="update.sh crowdsec" ;; squid) _u="update.sh squid" ;; *) _u="update.sh check" ;; esac
        _do "${_n}: $(_c "$W/aff" CRITICAL) critical, $(_c "$W/aff" HIGH) high, with a fix upstream" "See whether a newer image has it:  doas ${_u}"
        _list "$W/aff"; _tally "$W/aff"
      fi
      [ "$_nn" = 0 ] || jq -r 'map(select(.na // "" | length > 0)) | group_by(.na)[] | "           Not affected by \(length) more: \(.[0].na)"' "$W/img" >> "$REP"
    else _no "${_n}: $(grep . "$W/err" | tail -1 | cut -c1-160)"; fi
  done
fi

# ── The answer ──────────────────────────────────────────────────────────────
if [ "$MISS" -gt 0 ]; then RES="INCOMPLETE: ${MISS} check(s) did not finish; ${DO} thing(s) to do"; RC=2
elif [ "$DO" -gt 0 ]; then RES="${DO} thing(s) to do"; RC=1
else RES="nothing to do"; RC=0; fi
if [ "$QUICK" = 0 ]; then
  { printf 'at=%s\nresult=%s\nrc=%s\ntodo=%s\nmissed=%s\ncritical=%s\nhigh=%s\nnot_affected=%s\n' "$(date +%s)" "$RES" "$RC" "$DO" "$MISS" "$NCRIT" "$NHIGH" "$NNA"; } > "$STATE/last"
  cp "$REP" "$STATE/report"
  jq -s . "$W/all" > "$STATE/.findings.new" 2>/dev/null && mv "$STATE/.findings.new" "$STATE/findings.json" || rm -f "$STATE/.findings.new" "$STATE/findings.json"
fi
_log "host scan: ${RES} (critical ${NCRIT}, high ${NHIGH})"
if [ "$MAIL" = 1 ]; then
  # Mailed when what there is to do changes, and once a week while it stands: the
  # same list every morning is how a list stops being read.
  [ "$RC" = 0 ] && { rm -f "$STATE/mailed"; exit 0; }
  _sum=$({ grep -E '^  \[(TO DO|NOT CHECKED)\]' "$REP" | sed 's/[0-9][0-9]*//g'; sort -u "$W/crit"; } | md5sum | cut -d' ' -f1)
  _m=$(cat "$STATE/mailed" 2>/dev/null); _mt=${_m#* }; case "$_mt" in ''|*[!0-9]*) _mt=0 ;; esac
  if [ "${_m%% *}" != "$_sum" ] || [ $(( $(date +%s) - _mt )) -ge 604800 ]; then
    { echo "The VM under the site: ${RES}."; cat "$REP"; echo; echo "Again at any time:  doas wasp-host-scan.sh"; } > "$W/mail"
    if [ -x "$NOTIFY" ] && "$NOTIFY" host-scan "The server needs attention: ${RES}" "$W/mail" >/dev/null 2>&1; then echo "${_sum} $(date +%s)" > "$STATE/mailed"; fi
  fi
  exit "$RC"
fi
printf '\nThe VM under the site\n━━━━━━━━━━━━━━━━━━━━━\n'; cat "$REP"; printf '\n  %s\n\n' "$RES"
exit "$RC"
