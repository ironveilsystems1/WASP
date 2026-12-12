#!/bin/sh
# =============================================================================
# wasp-event.sh — one JSON line per security event, for a SIEM to read
# =============================================================================
#   wasp-event.sh <type> <severity> <message> [key=value ...]
#   wasp-event.sh test                 write a test event (checks the SIEM path)
#   wasp-event.sh show [count]         the last events, readable
#   wasp-event.sh status               where events go, how many today
#
# WHY A SECOND LOG
#
# Everything WASP reports already reaches syslog or the operator's inbox, in
# prose written for a person. Prose changes from one release to the next, and a
# SIEM rule that matches a sentence breaks silently when the sentence is
# reworded. This file is the machine-readable copy: one JSON object per line,
# with field names that are an interface and do not change within schema v1.
# A Wazuh agent reads it with <log_format>json</log_format> and needs no
# decoder at all. See docs/SIEM.md for every event type and field.
#
# WHERE
#
# /home/wpuser/wp/logs/wasp-events.log, beside the Apache logs. That folder is
# what a SIEM agent already mounts, it is rotated daily by the same logrotate
# rule (copytruncate, 14 days), and the WordPress container sees it as
# /var/log/apache2/wasp-events.log, so the login guard and the alerts
# mu-plugin append to the same file. Owned 33:33 (www-data) for that reason.
#
# LINE SHAPE (schema v1)
#
#   {"timestamp":"2026-11-22T09:14:03Z","srcip":"203.0.113.9",
#    "wasp":{"v":1,"type":"login.lockout","severity":"high","msg":"...",
#            "host":"wp01","site":"example.org","source":"wp-login-guard",
#            "release":"10.31", ...extra fields...}}
#
# srcip is top-level, and only present when the event has one, because that is
# the field name Wazuh's GeoIP enrichment and active response look for. Every
# other field sits under "wasp", so a rule matches on wasp.type and nothing a
# plugin writes elsewhere can collide with it.
#
# NEVER FAILS ITS CALLER
#
# This is called from scans, backups and the update path. A full disk or a
# missing folder must not turn a successful backup into a failed one, so the
# emit path always exits 0 and prints nothing. WASP_EVENTS=0 in vars.sh turns
# the file off entirely.
# =============================================================================
set -u

VARS="${WASP_VARS:-/etc/wp-install/vars.sh}"
# shellcheck disable=SC1090
[ -r "$VARS" ] && . "$VARS" 2>/dev/null
LOG="${WASP_EVENT_LOG:-/home/wpuser/wp/logs/wasp-events.log}"
OWNER="${WASP_EVENT_OWNER:-33:33}"
MAX_EXTRA=24

_usage() { sed -n '4,8p' "$0" | sed 's/^# \{0,1\}//'; }

# JSON string body, without the quotes. Backslash and quote escaped, every
# control character (newline, tab, escape sequences from coloured output)
# turned into a space: a SIEM line is one line.
_esc() {
  printf '%s' "$1" | tr '\000-\037\177' ' ' | sed 's/\\/\\\\/g; s/"/\\"/g'
}

# Byte cap, then drop a UTF-8 sequence the cap cut in half so the line stays
# valid JSON (a broken multibyte character makes the whole line unparseable).
_LEAD="$(printf '\300')-$(printf '\377')"   # first byte of a multibyte character
_CONT="$(printf '\200')-$(printf '\277')"   # its continuation bytes
_cap() {
  _c_s=$(printf '%s' "$1" | head -c "$2")
  if [ "$_c_s" = "$1" ]; then printf '%s' "$1"; return 0; fi
  # Cut: drop the last multibyte character, whole or cut in half. That loses
  # one good character when the cut fell between two, the cheaper mistake.
  printf '%s' "$_c_s" | LC_ALL=C sed "s/[${_LEAD}][${_CONT}]*\$//"
}

_sev() {
  case "$1" in
    info|low|medium|high|critical) printf '%s' "$1" ;;
    INFO|LOW|MEDIUM|HIGH|CRITICAL) printf '%s' "$1" | tr 'A-Z' 'a-z' ;;
    warn|warning) printf 'medium' ;;
    *) printf 'info' ;;
  esac
}

_valid_key() { case "$1" in ''|[!a-z]*|*[!a-z0-9_]*) return 1 ;; esac; [ "${#1}" -le 32 ]; }

_ensure_log() {
  [ -f "$LOG" ] && return 0
  _d=$(dirname "$LOG")
  [ -d "$_d" ] || return 1
  ( umask 027; : >> "$LOG" ) 2>/dev/null || return 1
  chown "$OWNER" "$LOG" 2>/dev/null || true
  chmod 0640 "$LOG" 2>/dev/null || true
  return 0
}

emit() {
  [ "${WASP_EVENTS:-1}" = 0 ] && return 0
  _type="$1"; _severity=$(_sev "$2"); _msg="$3"; shift 3
  case "$_type" in ''|*[!a-z0-9._-]*) _type="unknown" ;; esac
  _ensure_log || return 0
  _src="${WASP_EVENT_SOURCE:-wasp}"
  _srcip=""
  _extra=""
  _n=0
  for _kv in "$@"; do
    case "$_kv" in *=*) ;; *) continue ;; esac
    _k=${_kv%%=*}; _v=${_kv#*=}
    _valid_key "$_k" || continue
    case "$_k" in
      source) _src=$_v; continue ;;
      srcip)  case "$_v" in *[!0-9a-fA-F.:]*|'') ;; *) _srcip=$_v ;; esac; continue ;;
      v|type|severity|msg|host|site|release|timestamp) _k="x_$_k" ;;
    esac
    _n=$((_n + 1)); [ "$_n" -le "$MAX_EXTRA" ] || break
    _extra="${_extra},\"${_k}\":\"$(_esc "$(_cap "$_v" 1000)")\""
  done
  case "$_src" in ''|*[!a-z0-9._-]*) _src="wasp" ;; esac
  _host="${HOSTNAME:-$(hostname 2>/dev/null || echo wordpress-vm)}"
  _line=$(printf '{"timestamp":"%s"%s,"wasp":{"v":1,"type":"%s","severity":"%s","msg":"%s","host":"%s","site":"%s","source":"%s","release":"%s"%s}}' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    "${_srcip:+,\"srcip\":\"$_srcip\"}" \
    "$_type" "$_severity" "$(_esc "$(_cap "$_msg" 500)")" \
    "$(_esc "$_host")" "$(_esc "${WP_DOMAIN:-}")" "$_src" "$(_esc "${WASP_RELEASE:-${WASP_VERSION:-}}")" \
    "$_extra")
  # One write of one line under the pipe-buffer size is atomic with O_APPEND,
  # so a scan and the login guard writing at the same moment cannot interleave.
  _line=$(_cap "$_line" 3800)
  case "$_line" in *'}}') ;; *) _line=$(printf '{"timestamp":"%s","wasp":{"v":1,"type":"%s","severity":"%s","msg":"(event too large; fields dropped)","source":"%s"}}' \
                                   "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$_type" "$_severity" "$_src") ;; esac
  printf '%s\n' "$_line" >> "$LOG" 2>/dev/null || true
  return 0
}

_root() {
  if [ "$(id -u)" -ne 0 ]; then
    if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
    echo "Run as root (or via doas)" >&2; exit 1
  fi
}

case "${1:-}" in
  test)
    _root "$@"
    _ensure_log || { echo "✗ Cannot write ${LOG}: does $(dirname "$LOG") exist?" >&2; exit 1; }
    _id="t$(date +%s)"
    emit siem.test info "WASP SIEM test event — if your SIEM shows this, the path works" test_id="$_id" source=wasp-event
    grep -qF "\"test_id\":\"$_id\"" "$LOG" 2>/dev/null \
      || { echo "✗ The event was not written to ${LOG}" >&2; exit 1; }
    echo "✔ Test event written to ${LOG}"
    echo "    wasp.type=siem.test  wasp.test_id=${_id}"
    echo "  Search for that id on the SIEM. Nothing arriving within a minute means"
    echo "  the agent is not reading this file or cannot reach its manager:"
    echo "    wp-hardening.sh siem-status" ;;
  show)
    _root "$@"
    _c="${2:-20}"; case "$_c" in ''|*[!0-9]*) _c=20 ;; esac
    [ -s "$LOG" ] || { echo "  No events yet (${LOG})."; exit 0; }
    if command -v jq >/dev/null 2>&1; then
      tail -n "$_c" "$LOG" | jq -r '[.timestamp, (.wasp.severity|ascii_upcase), .wasp.type, .wasp.msg] | @tsv' 2>/dev/null \
        | awk -F '\t' '{ printf "  %s  %-8s %-22s %s\n", $1, $2, $3, $4 }'
    else
      tail -n "$_c" "$LOG"
    fi ;;
  status)
    _root "$@"
    echo ""
    echo "WASP security events"
    echo "━━━━━━━━━━━━━━━━━━━━"
    if [ "${WASP_EVENTS:-1}" = 0 ]; then
      echo "  OFF (WASP_EVENTS=0 in ${VARS})"; exit 0
    fi
    echo "  File     : ${LOG}"
    echo "  In WP    : /var/log/apache2/$(basename "$LOG")  (the login guard and alerts write here)"
    if [ -f "$LOG" ]; then
      _today=$(date -u +%Y-%m-%d)
      _nt=$(grep -cF "\"timestamp\":\"${_today}" "$LOG" 2>/dev/null) || _nt=0
      _nh=$(grep -F "\"timestamp\":\"${_today}" "$LOG" 2>/dev/null | grep -cE '"severity":"(high|critical)"') || _nh=0
      echo "  Today    : ${_nt} event(s), ${_nh} high or critical"
      echo "  Owner    : $(stat -c '%u:%g %a' "$LOG" 2>/dev/null)"
    else
      echo "  Not created yet: the first event creates it (wasp-event.sh test)."
    fi
    echo "  Format   : JSON lines, schema v1 — docs/SIEM.md"
    echo "  SIEM     : wp-hardening.sh siem-status" ;;
  ''|-h|--help|help) _usage; exit 2 ;;
  *)
    [ $# -ge 3 ] || { _usage >&2; exit 2; }
    emit "$@" ;;
esac
exit 0
