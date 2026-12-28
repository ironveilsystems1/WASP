#!/bin/sh
# =============================================================================
# wasp-attack-map.sh -- where the attacks come from, on a map in the terminal (10.78)
# =============================================================================
#   doas wasp-attack-map.sh                      the last 24 hours
#   doas wasp-attack-map.sh --live [SECONDS]     the same, drawn again every 30 s; Ctrl-C ends it
#   doas wasp-attack-map.sh --since 7d           another period: 30m, 12h, 7d
#   doas wasp-attack-map.sh --site example.com   attacks on one site only
#   doas wasp-attack-map.sh --ascii              for a console that shows no dots
#   ... cscli alerts list -o json | wasp-attack-map.sh --file -    another machine's CrowdSec
#
# It asks the CrowdSec this VM reports to, not the CrowdSec website. The free
# account there hides alerts over its monthly quota; the engine keeps its own
# (CrowdSec's default: a week, at most 5000). Nothing leaves this VM, and nothing
# is changed. Community blocklists are not attacks on you and are not drawn.
#
# What it reads was partly written by attackers. Everything but plain text is
# taken out before it reaches the terminal.
# =============================================================================
set -u
SINCE=24h; LIVE=0; ASCII=0; SITE=""; FILE=""
_die() { echo "✗ $1" >&2; exit "${2:-1}"; }
while [ $# -gt 0 ]; do
  case "$1" in
    --since) SINCE="${2:-}"; shift; [ $# -gt 0 ] && shift ;;
    --live)  LIVE=30; shift
             case "${1:-}" in ''|-*) : ;; *[!0-9]*) _die "--live takes seconds: --live 30" 2 ;; *) LIVE=$1; shift ;; esac ;;
    --site)  SITE="${2:-}"; shift; [ $# -gt 0 ] && shift; [ -n "$SITE" ] || _die "--site takes a name: --site example.com" 2 ;;
    --file)  FILE="${2:-}"; shift; [ $# -gt 0 ] && shift; [ -n "$FILE" ] || _die "--file takes a file, or - for what is piped in" 2 ;;
    --ascii) ASCII=1; shift ;;
    -h|--help|help) sed -n '5,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) _die "Unknown option: $1   (wasp-attack-map.sh --help)" 2 ;;
  esac
done
case "$SINCE" in
  [0-9]*d) _d=${SINCE%d}; case "$_d" in *[!0-9]*) _die "--since takes 30m, 12h or 7d" 2 ;; esac; _span="$((_d * 24))h" ;;
  [0-9]*[mh]) case "${SINCE%?}" in *[!0-9]*) _die "--since takes 30m, 12h or 7d" 2 ;; esac; _span=$SINCE ;;
  *) _die "--since takes 30m, 12h or 7d" 2 ;;
esac
[ "$LIVE" = 0 ] || [ "$LIVE" -ge 10 ] || LIVE=10
command -v jq >/dev/null 2>&1 || _die "jq is needed:  doas apk add jq"
[ "$FILE" = - ] && [ "$LIVE" != 0 ] && _die "--live asks CrowdSec again each time, so it cannot read from a pipe." 2

if [ -z "$FILE" ]; then
  if [ "$(id -u)" -ne 0 ]; then
    command -v doas >/dev/null 2>&1 || _die "Run as root (or via doas)"
    set -- --since "$SINCE"
    [ "$LIVE" = 0 ] || set -- "$@" --live "$LIVE"
    [ -z "$SITE" ] || set -- "$@" --site "$SITE"
    [ "$ASCII" = 0 ] || set -- "$@" --ascii
    exec doas "$0" "$@"
  fi
  _cs=""
  if command -v podman >/dev/null 2>&1 && podman container exists crowdsec 2>/dev/null; then _cs="podman exec crowdsec cscli"
  elif command -v docker >/dev/null 2>&1 && docker inspect crowdsec >/dev/null 2>&1; then _cs="docker exec crowdsec cscli"
  elif command -v cscli >/dev/null 2>&1; then _cs="cscli"
  else _die "No CrowdSec on this machine. Another one's alerts can be piped in: --file -"; fi
fi

if [ -t 1 ] || [ -n "${WASP_MAP_COLOR:-}" ]; then _esc=$(printf '\033'); else _esc=""; fi
T=$(mktemp -d) || exit 1; chmod 700 "$T"
trap 'rm -rf "$T"' EXIT; trap 'rm -rf "$T"; [ -z "$_esc" ] || printf "%s[?25h\n" "$_esc"; exit 0' INT TERM HUP

# Natural Earth, public domain. Written by tools/landmask.py.
_LAND='
0000000000000000000000e0edd2d240f2f99affeb40080909bbffffffffffff7f000000000000000100000000000080741200c0c0e0e4f6f6f6fff6c6c0c0400092c2c0000000000000
50b6f6fefffff7f6f6f6f6f6f6fffffff6fffefffffffff6f6f6fffffffffffff7f6f6f6f6f6f67602894901c07232121202180b0f090909090909090909090909090909090900000100
0000003eff7f1f3fbfffffffffffffffffdf010901f6edc10000183b03000000080100000000f6ff6f39ffffffffffffffffffffffffffffffffffffffffffffffff3f3f7f9b7f3f1f09
00000010080000000008bbfffffffffffffff7f6e0fffffff7440000000000000000006ce7c0f0ffe5feffffffffffffffffffffffffffffffffffffffffffffffe54400007f03000000
0000000000000000000008bbffffffffffffffffffffffef413300000000000000000000bbffffffffffff3fffffffbfffffffffffffffffffffffffffffffffff1f0700000000000000
0000000000000000000000b8ffffffffffffffffff7f03000000000000000000000000fefe0b21194dffbbf4e6fdf708ffffffffffffffffffffffffff7fbf5f09b00900000000000000
0000000000000000000000003bffffffffffffff7f0300000000000000000000000000f8f7feffc600c80809fdfffff7ffffffffffffffffffffffffffef00a3361b0000000000000000
0000000000000000000000000039bbffff0b09090700000000000000000000000000f4ffffffffffffffffffbbffff5d3fffffffffffffffffffffffff7f000000000000000000000000
000000000000000000000000000000bbffc0e0001004c000000000000000000000b8ffffffffffffffffffffc7bfffffff02001bffff7f0bbfffff3b0b08000000000000000000000000
0000000000000000000000000000000008093bf600004000000000000000000000b8fffffffffffffffffffffffe3f4b00000000bb4f0000087fff460038840000000000000000000000
000000000000000000000000000000000000000812feffffe7c040000000000000003bffff3fffffffffffffffffff03000000000831000080a348008040310000000000000000000000
0000000000000000000000000000000000000000b0ffffffffffe7c00000000000000000000000ffffffffffff7f0b00000000000000000000bb47b0ff86000440000000000000000000
0000000000000000000000000000000000000000baffffffffffffffffe6000000000000000000b9ffffffffff010000000000000000000000003ba44918020009bb7744020000000000
000000000000000000000000000000000000000000bfffffffffffffff03000000000000000000b8ffffffffff478044000000000000000000000000000080e0e600c608000000000000
00000000000000000000000000000000000000000000b9ffffffffff7f0000000000000000000039ffffffff4f01ff0100000000000000000000000080e0fffffff7ffc4000000000000
00000000000000000000000000000000000000000000b8ffffffff0b000000000000000000000000ffffff7f01000b00000000000000000000000000b8ffffffffffffff460000000000
00000000000000000000000000000000000000000000feffff7f0b00000000000000000000000000383f1f0100000000000000000000000000000000387f1f1b3bbfffff030000000000
00000000000000000000000000000000000000000080ffff1f01000000000000000000000000000000000000000000000000000000000000000000000000000000089b4b00000000c006
000000000000000000000000000000000000000000b0ff470000000000000000000000000000000000000000000000000000000000000000000000000000000000000001000000100100
00000000000000000000000000000000000000000018bf401000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
'

# One line per alert: time, country, lat, lon, address, network, what, site, blocked
_JQ='.[]? | select((.source.scope // "") | ascii_downcase | . == "ip" or . == "range")
  | [ .created_at, (.source.cn // "??"), (.source.latitude // 0), (.source.longitude // 0),
      (.source.value // .source.ip // ""), (.source.as_name // ""), (.scenario // ""),
      ([ .events[]?.meta[]? | select(.key == "target_fqdn") | .value ] | first // ""),
      (if ([ .decisions[]? | select(.origin != "CAPI" and .origin != "lists") ] | length) > 0 then "blocked" else "seen" end) ]
  | map(tostring | gsub("[^ -~]"; " ")) | join("\t")'

_fetch() {
  if [ -n "$FILE" ]; then
    if [ "$FILE" = - ]; then cat > "$T/in"; else cat "$FILE" > "$T/in" 2>/dev/null || _die "Cannot read $FILE"; fi
  else
    # shellcheck disable=SC2086
    $_cs alerts list --since "$_span" --limit 0 -o json > "$T/in" 2> "$T/err" || { _why=$(tail -1 "$T/err" | tr -cd ' -~' | cut -c1-160); return 1; }
  fi
  # "null" is what cscli prints when there are none.
  jq -r "$_JQ" < "$T/in" > "$T/rows" 2>/dev/null || { _why="CrowdSec's answer was not JSON"; return 1; }
  rm -f "$T/in"
  if [ -n "$SITE" ]; then
    awk -F '\t' -v s="$SITE" 'BEGIN { s = tolower(s); sub(/^www\./, "", s) } { h = tolower($8); sub(/^www\./, "", h) } h == s' "$T/rows" > "$T/r2" && mv "$T/r2" "$T/rows"
  fi
  return 0
}

_draw() {
  printf '%s\n' "$_LAND" | sed '/^$/d' > "$T/land"
  [ -e "$T/last" ] || : > "$T/last"
  sort -r "$T/rows" > "$T/sorted"
  LC_ALL=C awk -F '\t' -v E="$_esc" -v ascii="$ASCII" -v since="$SINCE" -v site="$SITE" -v live="$LIVE" -v now="$(date -u +%H:%M:%S)" -v lastf="$T/last" '
    function hex(c) { return index("0123456789abcdef", c) - 1 }
    function col(c, s) { return E == "" ? s : E "[" c "m" s E "[0m" }
    function pad(s, n) { s = substr(s, 1, n); while (length(s) < n) s = s " "; return s }
    function top(arr, k,   i, b) { b = ""; for (i in arr) if (!(i in used) && (b == "" || arr[i] > arr[b] || (arr[i] == arr[b] && i < b))) b = i; if (b != "") used[b] = 1; return b }
    function clear_used(   i) { for (i in used) delete used[i] }
    BEGIN { C = 74; R = 20; N = 78; S = -56; if ((getline mark < lastf) <= 0) mark = "" }
    FILENAME ~ /land$/ { land[FNR] = $0; next }
    { n++; if (n == 1) newest = $1
      if ($9 == "blocked") nb++
      ip[$5]++; cn[$2]++; if ($8 != "") { h = tolower($8); sub(/^www\./, "", h); st[h]++ }
      w = $7; sub(/^crowdsecurity\//, "", w); sc[w]++
      if ($6 != "") as[$6]++
      fresh = (mark != "" && $1 > mark)
      if (fresh) nf++
      if ($3 != 0 || $4 != 0) {
        c = int(($4 + 180) / 360 * C) + 1; r = int((N - $3) / (N - S) * R) + 1
        if (c < 1) c = 1; if (c > C) c = C; if (r < 1) r = 1; if (r > R) r = R
        hit[r, c]++; if (fresh) hot[r, c] = 1
      } else nowhere++
      if (n <= 6) feed[n] = (fresh ? "*" : " ") " " substr($1, 12, 5) "  " pad($2, 2) "  " (length($5) > 15 ? substr($5, 1, 43) : pad($5, 15)) "  " pad(w, 24) " " ($8 != "" ? substr(h, 1, 40) : "-")
    }
    END {
      print ""
      print "  " col("1", "Attacks on " (site == "" ? "your sites" : site)) ", last " since (live > 0 ? "        live, every " live " s, Ctrl-C ends" : "") "        " now " UTC"
      print ""
      for (r = 1; r <= R; r++) {
        line = "  "
        for (c = 1; c <= C; c++) {
          if ((r, c) in hit) {
            v = hit[r, c]; g = v >= 100 ? "@" : v >= 10 ? "O" : "o"
            line = line col((r, c) in hot ? "1;37;41" : v >= 100 ? "1;31" : v >= 10 ? "1;33" : "33", g)
          } else {
            b = hex(substr(land[r], c * 2 - 1, 1)) * 16 + hex(substr(land[r], c * 2, 1))
            if (b == 0) line = line " "
            else if (ascii) line = line col("2", ".")
            else line = line col("2", sprintf("%c%c%c", 226, 160 + int(b / 64), 128 + b % 64))
          }
        }
        print line
      }
      print ""
      print "  " col("33", "o") " 1-9   " col("1;33", "O") " 10-99   " col("1;31", "@") " 100 and more" (live > 0 ? "   " col("1;37;41", "o") " new since the last look" : "")
      print ""
      if (!n) { print "  No attacks in this time."; print ""; exit }
      ni = 0; for (i in ip) ni++
      print "  " n " attack" (n == 1 ? "" : "s") " from " ni " address" (ni == 1 ? "" : "es") ", " nb + 0 " led to a ban" (live > 0 && mark != "" ? ", " nf + 0 " new" : "") (nowhere ? "  (" nowhere " without a place on the map)" : "")
      print ""
      print "  " col("1", pad("Countries", 18)) col("1", pad("What they try", 34)) col("1", "        Your sites")
      for (k = 1; k <= 5; k++) { a[k] = top(cn, k) } clear_used()
      for (k = 1; k <= 5; k++) { b2[k] = top(sc, k) } clear_used()
      for (k = 1; k <= 5; k++) { d[k] = top(st, k) }
      for (k = 1; k <= 5; k++) {
        if (a[k] == "" && b2[k] == "" && d[k] == "") break
        print "  " pad(a[k] == "" ? "" : sprintf("%-4s%6d", a[k], cn[a[k]]), 18) pad(b2[k] == "" ? "" : sprintf("%-26s%5d", substr(b2[k], 1, 26), sc[b2[k]]), 34) (d[k] == "" ? "" : sprintf("%6d  %s", st[d[k]], substr(d[k], 1, 40)))
      }
      print ""
      print "  " col("1", "Latest (UTC)")
      for (k = 1; k <= 6 && k <= n; k++) print "  " (substr(feed[k], 1, 1) == "*" ? col("1", feed[k]) : feed[k])
      print ""
      print newest > lastf
    }' "$T/land" "$T/sorted" 2> "$T/awk" || { cat "$T/awk" >&2; return 1; }
}

_why=""
if [ "$LIVE" = 0 ]; then
  _fetch || _die "CrowdSec did not answer: ${_why}"
  _draw
  exit $?
fi
[ -z "$_esc" ] || printf '%s[?25l' "$_esc"
while :; do
  if _fetch; then _draw > "$T/screen"
  else { echo ""; echo "  ⚠ CrowdSec did not answer: ${_why}"; echo "    Trying again in ${LIVE} s. Ctrl-C ends."; } > "$T/screen"; fi
  # Drawn in one go, from the top: clearing first makes the screen flicker.
  if [ -n "$_esc" ]; then printf '%s[H' "$_esc"; sed "s/\$/${_esc}[K/" "$T/screen"; printf '%s[J' "$_esc"; else cat "$T/screen"; fi
  [ -z "${WASP_MAP_ONCE:-}" ] || break
  sleep "$LIVE"
done
[ -z "$_esc" ] || printf '%s[?25h' "$_esc"
