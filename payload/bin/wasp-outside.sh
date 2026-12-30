#!/bin/sh
# =============================================================================
# wasp-outside.sh — the site as an outside checker sees it
# =============================================================================
#   wasp-outside.sh check      ask now, and say what to do about each point
#   wasp-outside.sh check --quiet     the same from cron, daily; nothing printed
#   wasp-outside.sh show       the last answer
#   wasp-outside.sh json       the last answer, as the Hive gets it
#
# WHY. Clients, insurers and competitors type a site's name into web-check.xyz,
# an attack-surface scanner or the like, and send you the picture. Those tools
# look at the same few dozen public things. This looks at them first, from the
# VM, every day, and says whose job each one is: WASP, the proxy in front, or
# the domain's DNS. Nothing is sent to any of those services.
#
# WHAT IT ASKS. The site's own public address, over HTTPS, a handful of times,
# as a browser would; and the domain's public DNS records, from Cloudflare's
# resolver. It attacks nothing and changes nothing.
#
# WHAT IT DOES NOT GRADE. "No firewall detected": checkers know the big names by
# their response headers, and WASP does not announce itself. A certificate of
# seven days, which some call an emergency: here it is late when a third of its
# life is left. Popularity, page speed and who else uses the address.
#
# STATES  pass | fix (worth doing) | weak (better, not urgent) | unknown
# =============================================================================
set -u
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
VARS=${WASP_VARS:-/etc/wp-install/vars.sh}
[ -r "$VARS" ] && . "$VARS"
STATE=${WASP_OUTSIDE_STATE:-/var/lib/wasp-outside}
DOH=${WASP_DOH:-https://cloudflare-dns.com/dns-query}
HOST=${WP_DOMAIN:-}
BARE=${HOST#www.}
W=""; ADDR=""; trap '[ -n "$W" ] && rm -rf "$W"' EXIT INT TERM

_put() { printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$(printf '%s' "$4" | tr '\t\n' '  ')" "$(printf '%s' "${5:-}" | tr '\t\n' '  ')" >> "$W/items"; }
# One DNS question: 0 answered (the data in $W/dns, one record a line), 1 no such
# record, 2 nobody answered. A question nobody answered is never "missing".
_dns() {  # name type [number]
  curl -sS --proto '=https' --max-time 12 -H 'accept: application/dns-json' "$DOH?name=$1&type=$2" > "$W/dj" 2>/dev/null || return 2
  _st=$(jq -r '.Status // "x"' "$W/dj" 2>/dev/null) || return 2
  case "$_st" in 0|3) ;; *) return 2 ;; esac
  jq -r --argjson t "$3" '(.Answer // [])[] | select(.type == $t) | .data' "$W/dj" 2>/dev/null \
    | sed 's/" "//g; s/^"//; s/"$//' > "$W/dns"
  [ -s "$W/dns" ]
}
_get() {  # name-of-output url [curl arguments]
  _go=$1; _gu=$2; shift 2
  curl -sS --max-time 25 --max-filesize 5000000 -A 'Mozilla/5.0 (X11; Linux x86_64) wasp-outside' "$@" ${ADDR:+--connect-to "::${ADDR}:"} \
    -D "$W/$_go.h" -o "$W/$_go.b" -w '%{http_code} %{redirect_url}' "$_gu" 2>/dev/null
}
_h() { tr -d '\r' < "$W/$1.h" 2>/dev/null | awk -v k="$2" 'BEGIN { k = tolower(k) ":" } /^HTTP\// { v = "" } tolower(substr($0, 1, length(k))) == k { v = substr($0, length(k) + 1); sub(/^[ \t]+/, "", v) } END { print v }'; }

check() {
  [ -n "$HOST" ] || { echo "This VM has no site address (WP_DOMAIN)." >&2; return 2; }
  command -v jq >/dev/null 2>&1 || { echo "jq is needed: apk add jq" >&2; return 2; }
  W=$(mktemp -d) || return 2; : > "$W/items"

  # ── the connection ─────────────────────────────────────────────────────────
  # The address the world gets, from DNS: this VM's own hosts file points the
  # name at itself (LOOPBACK_HOSTS), where there is no https. TLS_CHECK_ADDR is
  # the proxy's inside address, where the VLAN cannot reach the public one.
  ADDR=${TLS_CHECK_ADDR:-}
  if [ -z "$ADDR" ]; then _dns "$HOST" A 1 && ADDR=$(grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' "$W/dns" | head -1); fi
  _r=$(_get home "https://${HOST}/"); _code=${_r%% *}
  case "$_code" in
    2??) _put page site pass "The front page answers" ;;
    ''|000) _put page site unknown "The site did not answer over HTTPS from this VM" "See: doas wp-hardening.sh tls" ;;
    3??) _put page site fix "The front page sends visitors on: ${_r#* }" "Set WP_DOMAIN and the site address to the name visitors use" ;;
    *) _put page site fix "The front page answers with an error (${_code})" "Look at the site first; the points below describe an error page" ;;
  esac
  _live=0; case "$_code" in ''|000) ;; *) _live=1 ;; esac
  if [ "$_live" = 1 ]; then
    _r=$(_get plain "http://${HOST}/")
    case "$_r" in 30[1278]\ https://*) _put connection redirect pass "http:// leads to https://" ;;
      000*|' '*|'') _put connection redirect weak "http:// does not answer" "Forward port 80 to the proxy as well" ;;
      *) _put connection redirect fix "http:// does not lead to https://" "Turn on Force SSL at the proxy" ;; esac
    _v=$(_h home strict-transport-security | tr 'A-Z' 'a-z'); _age=$(printf '%s' "$_v" | sed -n 's/.*max-age[ ="]*\([0-9]*\).*/\1/p')
    if [ -z "$_v" ]; then _put connection hsts fix "Browsers are not told to stay on https (HSTS)" "Turn on HSTS at the proxy"
    elif [ "${_age:-0}" -lt 31536000 ]; then _put connection hsts weak "HSTS holds for less than a year" "Raise max-age to 63072000 at the proxy"
    elif ! printf '%s' "$_v" | grep -q includesubdomains; then _put connection hsts weak "HSTS leaves out the subdomains" "Add includeSubDomains, once every subdomain has https"
    else _put connection hsts pass "Browsers are told to stay on https (HSTS)"; fi
    if command -v openssl >/dev/null 2>&1; then
      _tl=$("${WASP_HARDENING:-/usr/local/bin/wp-hardening.sh}" tls "$HOST" 2>/dev/null | grep -E '✔|⚠|✗' | head -1 | sed 's/^[[:space:]]*//')
      case "$_tl" in
        *✔*) _put connection certificate pass "Certificate: $(printf '%s' "$_tl" | sed 's/.*✔ *//')" ;;
        '') _put connection certificate unknown "The certificate could not be read" "See: doas wp-hardening.sh tls" ;;
        *) _put connection certificate fix "Certificate: $(printf '%s' "$_tl" | sed 's/.*[⚠✗] *//')" "Renew it at the proxy, and look why it did not renew itself" ;;
      esac
    fi

    # ── headers ──────────────────────────────────────────────────────────────
    _hd() {  # id header what to-do
      if [ -n "$(_h home "$2")" ]; then _put headers "$1" pass "$3"; else _put headers "$1" "$5" "Missing: $2" "$4"; fi; }
    _px="WASP sends it; see that the proxy passes it on: doas wp-hardening.sh nginx-snippet"
    _hd csp Content-Security-Policy "Only named sources may run in the page (CSP)" "$_px" fix
    _hd nosniff X-Content-Type-Options "Files are not guessed to be scripts" "$_px" fix
    if [ -n "$(_h home x-frame-options)" ] || _h home content-security-policy | grep -q frame-ancestors; then _put headers framing pass "Other sites cannot put this one in a frame"
    else _put headers framing fix "Other sites can put this one in a frame" "$_px"; fi
    _hd referrer Referrer-Policy "Other sites are not told which page a visitor came from" "$_px" weak
    _hd permissions Permissions-Policy "Camera, microphone and location are switched off" "$_px" weak
    _hd coop Cross-Origin-Opener-Policy "A site that opens this one cannot reach into it" "doas wp-hardening.sh headers coop on" weak
    _hd corp Cross-Origin-Resource-Policy "Other sites cannot load this site's pages as data" "doas wp-hardening.sh headers apply" weak
    _sv=$(_h home server); _xp=$(_h home x-powered-by)
    if [ -n "$_xp" ] || printf '%s' "$_sv" | grep -q '[0-9]'; then _put headers versions weak "Response headers name software versions: $(printf '%.60s' "$_sv $_xp")" "Hide them at the proxy"
    else _put headers versions pass "No software version in the headers"; fi
    tr -d '\r' < "$W/home.h" | grep -i '^set-cookie:' > "$W/ck" || true
    _ck=$(awk '{ l = tolower($0); n = $2; sub(/=.*/, "", n); if (l !~ /; *secure/ || l !~ /; *httponly/ || l !~ /; *samesite/) printf "%s%s", s, n; s = " " }' "$W/ck")
    if [ -z "$_ck" ]; then _put headers cookies pass "$( [ -s "$W/ck" ] && echo "Cookies carry Secure, HttpOnly and SameSite" || echo "No cookie before a visitor does anything")"
    else _put headers cookies weak "Cookies without Secure, HttpOnly or SameSite: $(printf '%.80s' "$_ck")" "They come from a plugin: ask whether the site needs it, or its settings"; fi

    # ── the page ─────────────────────────────────────────────────────────────
    case "$_code" in 2??)
      tr '\n' ' ' < "$W/home.b" > "$W/one"
      _m() { grep -oiE "<meta[^>]*(name|property)=[\"']$1[\"'][^>]*>" "$W/one" | grep -qiE "content=[\"'][^\"']"; }
      _m description && _put page description pass "A description for search results" || _put page description weak "No description for search results" "Write one in the box Search & sharing, or: doas wasp-seo.sh home"
      _m og:title && _m og:image && _put page sharing pass "A title and a picture when the link is shared" || _put page sharing weak "No picture when the link is shared" "doas wasp-seo.sh share-image <address of a picture>"
      _mx=$(grep -oE '<(script|link|iframe|img|source|video|form)[^>]*(src|href|action)=["'"'"']http://[^"'"'"' >]+' "$W/one" | grep -vE '<link[^>]*rel=["'"'"'](profile|canonical|alternate|shortlink|pingback|dns-prefetch|preconnect|EditURI|https://api)' | sed 's/.*http:/http:/' | sort -u)
      if [ -z "$_mx" ]; then _put page mixed pass "Nothing in the page comes over plain http"
      else _put page mixed fix "$(printf '%s\n' "$_mx" | grep -c .) thing(s) in the page over plain http, such as $(printf '%s\n' "$_mx" | head -1 | cut -c1-90)" "Change the address to https in the page or the theme"; fi
      grep -qiE '<meta[^>]*name=["'"'"']generator["'"'"'][^>]*WordPress [0-9]' "$W/one" && _put page generator weak "The page names its WordPress version" "A plugin or theme prints it; WASP does not" || _put page generator pass "The page does not name its WordPress version" ;;
    esac
    _r=$(_get robots "https://${HOST}/robots.txt")
    if [ "${_r%% *}" = 200 ] && grep -qi '^user-agent' "$W/robots.b"; then _put page robots pass "robots.txt is there"; else _put page robots weak "No robots.txt" "WordPress makes one by itself; look what stops it: doas wasp-seo.sh check"; fi
    _r=$(_get map "https://${HOST}/wp-sitemap.xml" -L --proto-redir '=https')
    if [ "${_r%% *}" = 200 ] && grep -qE '<(sitemapindex|urlset)' "$W/map.b"; then _put page sitemap pass "A sitemap for search engines"; else _put page sitemap weak "No sitemap" "doas wasp-seo.sh check"; fi
    _r=$(_get sec "https://${HOST}/.well-known/security.txt")
    _ex=$(tr -d '\r' < "$W/sec.b" 2>/dev/null | sed -n 's/^[Ee]xpires: *\([0-9-]*\)T.*/\1/p' | head -1)
    if [ "${_r%% *}" != 200 ] || ! grep -qi '^contact:' "$W/sec.b" 2>/dev/null; then
      _put page security_txt fix "No security.txt: nobody can tell who to warn about a flaw" "doas wp-hardening.sh security-txt <a public address>"
    elif [ -z "$_ex" ] || [ "$(printf '%s' "$_ex" | tr -d -)" -lt "$(date -u +%Y%m%d)" ]; then
      _put page security_txt fix "security.txt has expired" "doas wp-hardening.sh security-txt renew"
    else _put page security_txt pass "security.txt says who to warn about a flaw (until ${_ex})"; fi
  fi

  # ── the domain ─────────────────────────────────────────────────────────────
  # The zone the name is in: a site on a subdomain has its mail records and its
  # signature there.
  _dns "$BARE" SOA 6 || true
  ZONE=$(jq -r '((.Answer // []) + (.Authority // []))[] | select(.type == 6) | .name' "$W/dj" 2>/dev/null | head -1 | sed 's/\.$//')
  [ -n "$ZONE" ] || ZONE=$BARE
  _n=$BARE; _caa=1
  while :; do _dns "$_n" CAA 257; _caa=$?; [ "$_caa" = 1 ] || break; [ "$_n" = "$ZONE" ] && break; case "$_n" in *.*.*) _n=${_n#*.} ;; *) break ;; esac; done
  case "$_caa" in
    0) _put domain caa pass "Only named authorities may issue certificates (CAA)" ;;
    1) _put domain caa weak "Any authority may issue a certificate for the domain (no CAA record)" "At the DNS provider: type CAA, name @, flags 0, tag issue, value letsencrypt.org (the one your proxy uses)" ;;
    *) _put domain caa unknown "CAA: no answer from DNS" ;; esac
  _dns "$ZONE" DS 43; case $? in
    0) _put domain dnssec pass "DNS answers are signed (DNSSEC)" ;;
    1) _put domain dnssec weak "DNS answers are not signed (no DNSSEC)" "Switch it on where the domain is registered. At one company for both name and DNS it is one button; otherwise ask them first" ;;
    *) _put domain dnssec unknown "DNSSEC: no answer from DNS" ;; esac
  _dns "$ZONE" MX 15; _mxr=$?
  _dns "$ZONE" TXT 16; _tr=$?
  if [ "$_tr" = 2 ]; then _put mail spf unknown "SPF: no answer from DNS"
  else
    _spf=$(grep -ic '^v=spf1' "$W/dns" 2>/dev/null) || _spf=0; _sp=$(grep -i '^v=spf1' "$W/dns" 2>/dev/null | head -1)
    if [ "$_spf" = 0 ]; then
      if [ "$_mxr" = 1 ]; then _put mail spf fix "Anybody can send mail as ${ZONE} (no SPF record)" "The domain receives no mail. If it sends none either: TXT, name @, value: v=spf1 -all"
      else _put mail spf fix "Anybody can send mail as ${ZONE} (no SPF record)" "TXT, name @, value: v=spf1 include:<your mail provider> ~all"; fi
    elif [ "$_spf" != 1 ]; then _put mail spf fix "${_spf} SPF records: receivers then use none" "Merge them into one TXT record"
    elif printf '%s' "$_sp" | grep -qiE '([-~]all|redirect=)'; then _put mail spf pass "The domain says who may send its mail (SPF)"
    else _put mail spf weak "The SPF record refuses nobody" "End it with ~all or -all"; fi
  fi
  _dns "_dmarc.${ZONE}" TXT 16; _dr=$?
  _dm=$(grep -i '^v=DMARC1' "$W/dns" 2>/dev/null); _dc=$(printf '%s' "$_dm" | grep -c .)
  if [ "$_dr" = 2 ]; then _put mail dmarc unknown "DMARC: no answer from DNS"
  elif [ "$_dc" = 0 ]; then _put mail dmarc fix "Nothing tells receivers what to do with false mail (no DMARC)" "TXT, name _dmarc, value: v=DMARC1; p=none; rua=mailto:<an address you read>. After some weeks of clean reports: p=quarantine"
  elif [ "$_dc" != 1 ]; then _put mail dmarc fix "${_dc} DMARC records: receivers then use none" "Keep one TXT record at _dmarc and delete the others"
  elif printf '%s' "$_dm" | tr -d ' ' | grep -qiE ';p=(quarantine|reject)'; then _put mail dmarc pass "False mail is refused or set aside (DMARC)"
  else _put mail dmarc weak "False mail is only reported, not refused (DMARC p=none)" "Once the reports show your own mail passing: p=quarantine"; fi

  mkdir -p "$STATE" && chmod 0755 "$STATE"
  jq -Rn --arg host "$HOST" --arg zone "$ZONE" --argjson at "$(date +%s)" '{at: $at, host: $host, zone: $zone,
    items: [inputs | split("\t") | {group: .[0], id: .[1], state: .[2], what: .[3][:200], do: .[4][:240]}]}' < "$W/items" > "$STATE/last.json.new" \
    && mv "$STATE/last.json.new" "$STATE/last.json"
}

show() {
  [ -s "$STATE/last.json" ] || { echo "  Not looked at yet: doas wasp-outside.sh check"; return 1; }
  echo ""; echo "The site as an outside checker sees it"; echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  jq -r '
    def mark: {pass: "✔", fix: "✗", weak: "⚠", unknown: "·"}[.state];
    . as $r | ["\($r.host), \($r.at | strftime("%Y-%m-%d %H:%M")) UTC", ""]
    + ([["connection","The connection"],["headers","Headers"],["page","The page"],["domain","The domain, at your DNS provider"],["mail","Mail, at your DNS provider"]]
       | map(. as $g | [$r.items[] | select(.group == $g[0])] | select(length > 0)
         | ["  " + $g[1]] + map("  \(mark)  \(.what)" + (if .do != "" and .state != "pass" then "\n        → \(.do)" else "" end)) + [""]) | add // [])
    + ["  \([$r.items[] | select(.state == "pass")] | length) of \([$r.items[] | select(.state != "unknown")] | length) in order"] | .[]' "$STATE/last.json"
  echo ""
}

case "${1:-check}" in
  check) check; _rc=$?; [ "$_rc" = 0 ] || exit "$_rc"
         [ "${2:-}" = --quiet ] || show ;;
  show) show ;;
  json) cat "$STATE/last.json" 2>/dev/null || { echo null; exit 1; } ;;
  *) sed -n '5,8p' "$0"; exit 2 ;;
esac
