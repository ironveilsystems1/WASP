#!/usr/bin/env bash
# =============================================================================
# lib/logo.sh — the WASP seal and wordmark at the top of the installer
# =============================================================================
#
# 10.48. The seal is docs/wasp-seal.png scaled to 40 columns and drawn with
# half blocks: each character cell is two square pixels, the top one in the
# foreground colour of "▀" and the bottom one in its background. The drawing
# is too small to carry lettering, so the banner and the plate are drawn as
# plain bars and their words written over them in real characters. One
# letter per pixel below:
#
#   .  outside the seal (the terminal's own background shows through)
#   c  charcoal #2C2C2A     a  amber #BA7517     w  the seal's white face
#
# Colours: 24-bit when the terminal says it can (COLORTERM=truecolor or
# 24bit), the nearest of the 256 xterm colours otherwise. The white face is
# what keeps the charcoal visible on a black terminal.
#
# Nothing is drawn, and the plain title is printed instead, when output is
# not a terminal, TERM is dumb or unset, NO_COLOR is set, WASP_NO_LOGO=1, the
# terminal is narrower than 80 columns, or the locale is not UTF-8. Drawn,
# no line is wider than 79 columns.
#
# wasp_logo "<subtitle>" "<build>"   the banner
# wasp_support_links                 the two support lines, alone
# =============================================================================

_WASP_LOGO_MAP='..............cccccccccccc..............
...........wccwcccccccccccccc...........
..........ccccccwwwwwwwwccccwc..........
........cccccwwcwwwwcwwwcwwccccc........
.......cwccwwwwwcwwwcwwccwwwwccwc.......
......ccccwwcwwwcwwwcwwwwwwccwcccc......
.....ccccwwwcwwwwwwwwwwwwwwcwwwwccc.....
....cwcccwwwwcwwwwwwwwwwwwwwwwwawcwc....
....cccwwcwwwcwwwwwwwwwwwwwwwwawwwccc...
...cccwwwwwwwwwwwwwwwwwwwwwwwawwwwccc...
..wccwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwcwc..
..cccwccwwwwwwccccccccccccwwwwwwccwccc..
..ccwwwwcwwwwwccccccccccccwwwwwwwwwwccc.
.cwcwwwwwwwwwwcccaacccccccwwwwwwwwwwccc.
.ccccwwwwwwwwwcccaacccwcccwwwwwwwwwcwcc.
.ccwwccwwwwwwwcccaacccwcccwwwwwwwcccwcc.
.ccwwwwwwwwwwwcccaacccwcccwwwwwwwwwwwcw.
.ccwwwwwwwwwwwcccaacccwcccwwwwwwwwwwwcwc
.ccwwwwwwwwwwwcccaacccwcccwwwwwwwwwwwccc
.ccwccccwwwwwwwcccaccccccwwwwwwwwwwccccc
.ccwwwwwwwwwwwwwccccccccwwwwwwwwwwwwwcwc
.ccwwwwwwwwwwwwwwccccccwwwwwwwwwwwwwwcwc
.ccwwwwwwwwwwwwwwwccccwwwwwwwwwwcccwwcc.
.cccaawwwwwwwwwwwwwccwwwwwwwwwwwwwccwcc.
.cccwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwccc.
.ccccccccccccccccccccccccccccccccccccccc
cwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwwc
cccccccccccccccccccccccccccccccccccccccc
cccccccccccccccccccccccccccccccccccccccc
cccccccccccccccccccccccccccccccccccccccc
cccccccccccccccccccccccccccccccccccccccc
.....wwwwwwwwwwwwwwwwwwwwwwwwwwwwww.....
......cccaaaaaaaaaaaaaaaaaaaaaaccc......
.......cwaaaaaaaaaaaaaaaaaaaaaacc.......
........caaaaaaaaaaaaaaaaaaaaaac........
.........wwwwwwwwwwwwwwwwwwwwww.........
...........ccwccccccccccccwcc...........
.............ccccwwccwwcccc.............
..................ccccc.................
........................................'
# row (0-based terminal row) : first column : which colours : text
_WASP_LOGO_TEXT=(
  "14:4:wc:I R O N V E I L   S Y S T E M S"
  "16:16:ca:W A S P"
)

_wasp_logo_rgb() {   # letter -> "R;G;B 256-index"
  case "$1" in
    c) echo "44;44;42 236" ;;
    a) echo "186;117;23 172" ;;
    w) echo "250;250;250 255" ;;
  esac
}

_wasp_logo_fancy() {   # 0 when the banner can be drawn here
  [ "${WASP_NO_LOGO:-0}" = 1 ] && return 1
  [ -n "${NO_COLOR:-}" ] && return 1
  [ -t 1 ] || return 1
  case "${TERM:-dumb}" in dumb|"") return 1 ;; esac
  case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in *[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) ;; *) return 1 ;; esac
  local cols="${COLUMNS:-}"
  [ -n "$cols" ] || cols=$(tput cols 2>/dev/null || echo 80)
  [ "$cols" -ge 80 ] 2>/dev/null || return 1
  return 0
}

# One terminal row of the seal from two pixel rows.
_wasp_logo_row() {   # $1 top pixels, $2 bottom pixels, $3 24|256, $4 row number
  local t="$1" b="$2" mode="$3" rowno="$4" i ct cb out="" cur="" want ch spec
  local tx_col=-1 tx_fg="" tx_bg="" tx=""
  local -A FG BG
  for ch in c a w; do
    set -- $(_wasp_logo_rgb "$ch")
    if [ "$mode" = 24 ]; then FG[$ch]="38;2;$1"; BG[$ch]="48;2;$1"
    else FG[$ch]="38;5;$2"; BG[$ch]="48;5;$2"; fi
  done
  for spec in "${_WASP_LOGO_TEXT[@]}"; do
    [ "${spec%%:*}" = "$rowno" ] || continue
    spec=${spec#*:}; tx_col=${spec%%:*}; spec=${spec#*:}
    tx_fg=${spec:0:1}; tx_bg=${spec:1:1}; tx=${spec#*:}
  done
  for (( i = 0; i < ${#t}; i++ )); do
    if [ "$tx_col" -ge 0 ] && [ "$i" -ge "$tx_col" ] && [ "$i" -lt $(( tx_col + ${#tx} )) ]; then
      want="0;1;${FG[$tx_fg]};${BG[$tx_bg]}"; ch=${tx:i-tx_col:1}
    else
      ct=${t:i:1}; cb=${b:i:1}
      if [ "$ct" = . ] && [ "$cb" = . ]; then
        want="0"; ch=" "
      elif [ "$ct" = "$cb" ]; then
        want="0;${FG[$ct]}"; ch="█"
      elif [ "$ct" = . ]; then
        want="0;${FG[$cb]}"; ch="▄"
      elif [ "$cb" = . ]; then
        want="0;${FG[$ct]}"; ch="▀"
      else
        want="0;${FG[$ct]};${BG[$cb]}"; ch="▀"
      fi
    fi
    [ "$want" != "$cur" ] && { out+=$'\033['"${want}m"; cur="$want"; }
    out+="$ch"
  done
  printf '%s\033[0m' "$out"
}

wasp_support_links() {
  if _wasp_logo_fancy; then
    printf '  \033[38;5;203m♥\033[0m  Support WASP:      \033[4mhttps://ko-fi.com/ironveilsystems\033[0m\n'
    printf '  \033[38;5;172m◆\033[0m  IronVeil Systems:  \033[4mhttps://ironveil.systems\033[0m\n'
  else
    echo "  Support WASP:      https://ko-fi.com/ironveilsystems"
    echo "  IronVeil Systems:  https://ironveil.systems"
  fi
}

wasp_logo() {   # $1 subtitle, $2 build
  local sub="${1:-WordPress Alpine Security Platform}" build="${2:-}"
  if ! _wasp_logo_fancy; then
    echo ""
    echo "  WASP — ${sub}"
    [ -n "$build" ] && echo "    build ${build}"
    wasp_support_links
    echo ""
    return 0
  fi
  local mode=256
  case "${COLORTERM:-}" in truecolor|24bit) mode=24 ;; esac
  local -a px right
  mapfile -t px <<< "$_WASP_LOGO_MAP"
  local B=$'\033[1m' D=$'\033[2m' A=$'\033[1;38;5;172m' G=$'\033[38;5;172m' R=$'\033[0m'
  local up; up=$(printf '%s' "$sub" | tr '[:lower:]' '[:upper:]')
  # The wordmark: W, S and P in the terminal's own bold colour, A in amber.
  right=(
    "" "" "" "" ""
    "${B}██╗    ██╗${A} █████╗ ${R}${B}███████╗██████╗ ${R}"
    "${B}██║    ██║${A}██╔══██╗${R}${B}██╔════╝██╔══██╗${R}"
    "${B}██║ █╗ ██║${A}███████║${R}${B}███████╗██████╔╝${R}"
    "${B}██║███╗██║${A}██╔══██║${R}${B}╚════██║██╔═══╝ ${R}"
    "${B}╚███╔███╔╝${A}██║  ██║${R}${B}███████║██║     ${R}"
    "${B} ╚══╝╚══╝ ${A}╚═╝  ╚═╝${R}${B}╚══════╝╚═╝     ${R}"
    ""
    "${B}${up}${R}"
    "SECURE ${G}▪${R} HARDEN ${G}▪${R} PROTECT ${G}▪${R} MONITOR"
    ""
    "${D}build ${build:-unknown}${R}"
  )
  echo ""
  local r n=$(( ${#px[@]} / 2 ))
  for (( r = 0; r < n; r++ )); do
    printf ' '
    _wasp_logo_row "${px[2*r]}" "${px[2*r+1]}" "$mode" "$r"
    printf '  %s\n' "${right[r]:-}"
  done
  echo ""
  wasp_support_links
  echo ""
}
