#!/usr/bin/env bash
# =============================================================================
# test-logo.sh — the seal at the top of the installer, and its plain fallback
# =============================================================================
#
# 10.48. lib/logo.sh draws the WASP seal and wordmark in a terminal and prints
# a plain title everywhere else. What must hold:
#
#   plain       no escape codes when output is not a terminal, NO_COLOR is
#               set, TERM is dumb, the terminal is under 80 columns, the
#               locale is not UTF-8 or WASP_NO_LOGO=1 — install logs and
#               serial consoles get text, not noise
#   drawn       256 colours by default, 24-bit when COLORTERM says so; every
#               line fits 79 columns; the seal's words and the wordmark are
#               there; nothing is left coloured after it
#   links       Ko-fi and ironveil.systems, drawn and plain, and after both
#               install summaries
#   the map     40 columns on every row, only its own letters, rows in pairs
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | head -8 | sed 's/^/         /'; return 0; }
LOGO="$REPO/lib/logo.sh"
ESC=$'\033'
export LANG=C.UTF-8 LC_ALL=C.UTF-8

# On a terminal: script(1) gives the command a pseudo-terminal.
on_tty() {   # $@ env assignments, then the subtitle
  local sub="${*: -1}" envs=("${@:1:$#-1}")
  env "${envs[@]}" script -qec "bash -c '. \"$LOGO\"; wasp_logo \"$sub\" 10.48'" /dev/null 2>/dev/null | tr -d '\r'
}
plain_ok() {   # $1 label, $2 output
  case "$2" in
    *"$ESC"*) _f "$1: escape codes in plain output" "$(printf '%s' "$2" | cat -v | head -3)" ;;
    *"WASP — WordPress Alpine Security Platform"*"ko-fi.com/ironveilsystems"*"https://ironveil.systems"*)
      _p "$1: the plain title, the build and both links" ;;
    *) _f "$1: plain output incomplete" "$2" ;;
  esac
}

echo "── The seal at the top of the installer"

# --- the map ------------------------------------------------------------------
map=$(sed -n "/^_WASP_LOGO_MAP='/,/'$/p" "$LOGO" | sed "1s/^_WASP_LOGO_MAP='//; \$s/'$//")
rows=$(printf '%s\n' "$map" | wc -l)
bad=$(printf '%s\n' "$map" | awk 'length($0) != 40 || /[^.caw]/' | wc -l)
if [ "$bad" -eq 0 ] && [ $((rows % 2)) -eq 0 ] && [ "$rows" -ge 30 ]; then
  _p "the map: $rows pixel rows of 40, only . c a w"
else
  _f "the map: $bad bad row(s), $rows rows"
fi

# --- plain ----------------------------------------------------------------------
o=$(bash -c ". '$LOGO'; wasp_logo 'WordPress Alpine Security Platform' 10.48" 2>&1)
plain_ok "not a terminal (an install log)" "$o"
case "$o" in *"build 10.48"*) _p "...with the build" ;; *) _f "plain: no build" "$o" ;; esac

if command -v script >/dev/null 2>&1; then
  plain_ok "NO_COLOR" "$(on_tty TERM=xterm-256color COLUMNS=100 NO_COLOR=1 'WordPress Alpine Security Platform')"
  plain_ok "TERM=dumb" "$(on_tty TERM=dumb COLUMNS=100 'WordPress Alpine Security Platform')"
  plain_ok "79 columns" "$(on_tty TERM=xterm-256color COLUMNS=79 'WordPress Alpine Security Platform')"
  plain_ok "not UTF-8" "$(on_tty TERM=xterm-256color COLUMNS=100 LANG=C LC_ALL=C 'WordPress Alpine Security Platform')"
  plain_ok "WASP_NO_LOGO=1" "$(on_tty TERM=xterm-256color COLUMNS=100 WASP_NO_LOGO=1 'WordPress Alpine Security Platform')"

  # --- drawn ----------------------------------------------------------------------
  o=$(on_tty TERM=xterm-256color COLUMNS=100 COLORTERM= 'WordPress Alpine Security Platform')
  case "$o" in
    *"${ESC}[0;38;5;236m"*) case "$o" in *"38;2;"*) _f "256 colours: 24-bit codes too" ;; *) _p "256 colours by default" ;; esac ;;
    *) _f "256 colours: the charcoal is not drawn" "$(printf '%s' "$o" | cat -v | head -3)" ;;
  esac
  wide=0
  while IFS= read -r l; do
    l=$(printf '%s' "$l" | sed "s/${ESC}\[[0-9;]*m//g")
    [ "${#l}" -gt 79 ] && wide=$((wide+1))
  done <<EOF
$o
EOF
  [ "$wide" -eq 0 ] && _p "every drawn line fits 79 columns" || _f "$wide line(s) wider than 79 columns"
  case "$o" in
    *"I R O N V E I L   S Y S T E M S"*"W A S P"*) _p "the banner and the plate carry their words" ;;
    *) _f "the seal's words are missing" ;;
  esac
  case "$o" in
    *"██╗    ██╗"*"WORDPRESS ALPINE SECURITY PLATFORM"*"SECURE"*"MONITOR"*"build 10.48"*) _p "the wordmark, the subtitle, the four words and the build beside it" ;;
    *) _f "the wordmark side is incomplete" ;;
  esac
  case "$o" in
    *"https://ko-fi.com/ironveilsystems"*"https://ironveil.systems"*) _p "both links under the seal" ;;
    *) _f "links missing under the seal" ;;
  esac
  # Nothing left coloured: on every line, the last colour code is a reset.
  left=0
  while IFS= read -r l; do
    case "$l" in *"$ESC"*) ;; *) continue ;; esac
    last=$(printf '%s' "$l" | grep -o "${ESC}\[[0-9;]*m" | tail -1)
    [ "$last" = "${ESC}[0m" ] || left=$((left+1))
  done <<LINES
$o
LINES
  [ "$left" -eq 0 ] && _p "no line leaves a colour on" || _f "$left line(s) leave a colour on"

  o=$(on_tty TERM=xterm-256color COLUMNS=100 COLORTERM=truecolor 'WordPress Alpine Security Platform')
  case "$o" in *"38;2;44;44;42"*"38;2;186;117;23"*) _p "24-bit colours when COLORTERM=truecolor" ;; *) _f "COLORTERM=truecolor: no 24-bit colours" ;; esac

  o=$(on_tty TERM=xterm-256color COLUMNS=100 'Hive · fleet console for WASP VMs')
  case "$o" in *"HIVE · FLEET CONSOLE FOR WASP VMS"*) _p "the Hive's subtitle" ;; *) _f "the Hive's subtitle" ;; esac
else
  echo "  [skip] script(1) not installed: the drawn banner was not checked"
fi

# --- where it is used -------------------------------------------------------------
n=$(grep -c '^ *wasp_logo "' "$REPO/lib/01-interactive-setup.sh")
[ "$n" -eq 1 ] && _p "the installer opens with it (the Hive's own installer is WASP-Hive's since 10.51)" || _f "lib/01 calls wasp_logo $n time(s), not 1"
n=$(grep -c '^ *wasp_support_links$' "$REPO/lib/07-vm-create-and-start.sh")
[ "$n" -eq 1 ] && _p "the install summary ends with the links" || _f "lib/07 shows the links $n time(s), not 1"
grep -q '^\. "${REPO_DIR}/lib/logo.sh"' "$REPO/lib/00-preflight.sh" && _p "lib/00 loads lib/logo.sh" || _f "lib/00 does not load lib/logo.sh"

printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
