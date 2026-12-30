#!/usr/bin/env bash
# =============================================================================
# test-outside.sh — wasp-outside.sh and security.txt (10.86)
# =============================================================================
# The real tools, with a curl that serves a site and Cloudflare's DNS answers as
# they really look. Three sites: one in order, one with everything wrong, and one
# where nothing answers: silence must never read as "missing" or "in order".
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
_t() { if [ "$2" = "$3" ]; then _p "$1"; else _f "$1" "wanted: $3 / got: $2"; fi; }
echo ""; echo "The site as an outside checker sees it"
[ "$(id -u)" -eq 0 ] || { _f "must run as root"; exit 1; }
command -v jq >/dev/null || { _f "jq is required"; exit 1; }
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
mkdir -p "$T/good" "$T/bad" "$T/dead"
_dj() { printf '{"Status":%s,"Answer":[%s],"Authority":[%s]}' "$1" "$2" "${3:-}"; }
_rr() { printf '{"name":"%s","type":%s,"TTL":60,"data":"%s"}' "$1" "$2" "$3"; }
SOA=$(_rr site.example 6 'ns1. host. 1 2 3 4 5')
# ── in order
cd "$T/good"
printf 'HTTP/2 200 \r\nstrict-transport-security: max-age=63072000; includeSubDomains; preload\r\ncontent-security-policy: default-src '"'self'"'; frame-ancestors '"'self'"'\r\nx-content-type-options: nosniff\r\nreferrer-policy: x\r\npermissions-policy: x\r\nCross-Origin-Opener-Policy: x\r\ncross-origin-resource-policy: same-origin\r\nserver: nginx\r\n\r\n' > home.h
printf '<html><head><title>x</title><meta name="description" content="A shop"><meta property="og:title" content="x">\n<meta property="og:image" content="https://site.example/a.png"><link rel="profile" href="http://gmpg.org/xfn/11"></head><a href="http://other.example/">link</a></html>' > home.b; echo 200 > home.c
echo '301 https://www.site.example/' > plain.c; echo 200 > robots.c; echo 'User-agent: *' > robots.b; echo 200 > map.c; echo '<sitemapindex>' > map.b
echo 200 > sec.c; printf 'Contact: mailto:a@site.example\r\nExpires: 2099-01-01T00:00:00Z\r\n' > sec.b
_dj 0 "$(_rr www.site.example 5 'site.example.'),$(_rr site.example 1 192.0.2.9)" > www.site.example.A; _dj 0 "$SOA" > site.example.SOA
_dj 0 "$(_rr site.example 257 '0 issue \"letsencrypt.org\"')" > site.example.CAA; _dj 0 "$(_rr site.example 43 '1 13 2 abc')" > site.example.DS
_dj 0 "$(_rr site.example 15 '0 mail.site.example.')" > site.example.MX
_dj 0 "$(_rr site.example 16 '\"google-site=1\"'),$(_rr site.example 16 '\"v=spf1 include:_spf.x.example \" \"-all\"')" > site.example.TXT
_dj 0 "$(_rr _dmarc.site.example 16 '\"v=DMARC1; p=reject; rua=mailto:a@b.example\"')" > _dmarc.site.example.TXT
# ── everything wrong
cd "$T/bad"
printf 'HTTP/1.1 200 OK\r\nserver: Apache/2.4.1 (Debian)\r\nx-powered-by: PHP/8.1\r\nset-cookie: tracker=1; Path=/\r\nset-cookie: fine=1; Secure; HttpOnly; SameSite=Lax\r\n\r\n' > home.h
printf '<html><meta name="generator" content="WordPress 6.1"><img src="http://cdn.example/a.jpg"><script src='"'http://cdn.example/b.js'"'></script></html>' > home.b; echo 200 > home.c
echo '200 ' > plain.c; echo 404 > robots.c; echo 404 > map.c; echo 200 > sec.c; printf 'Contact: mailto:a@site.example\nExpires: 2020-01-01T00:00:00Z\n' > sec.b
_dj 0 "$(_rr site.example 1 192.0.2.9)" > www.site.example.A; _dj 0 "$SOA" > site.example.SOA; _dj 0 '' "$SOA" > site.example.CAA; _dj 0 '' "$SOA" > site.example.DS; _dj 0 '' > site.example.MX
_dj 0 "$(_rr site.example 16 '\"v=spf1 a ~all\"'),$(_rr site.example 16 '\"v=spf1 mx ~all\"')" > site.example.TXT
_dj 0 "$(_rr _dmarc.site.example 16 '\"v=DMARC1; p=none\"'),$(_rr _dmarc.site.example 16 '\"v=DMARC1; p=reject\"')" > _dmarc.site.example.TXT
cd "$T"
_suite() {
  L=$1; SH=$2; PP=$3; B="$T/bin-$L"; mkdir -p "$B"
  cat > "$B/curl" <<STUB
#!$SH
D="$T/\$SITE"; h=/dev/null; o=""; u=""; echo "\$*" >> "$T/curl.log"
while [ \$# -gt 0 ]; do case "\$1" in -D) h=\$2; shift 2 ;; -o) o=\$2; shift 2 ;; -H|-A|-w|--max-time|--max-filesize|--proto|--proto-redir|--connect-to) shift 2 ;; http*) u=\$1; shift ;; *) shift ;; esac; done
[ "\$SITE" = dead ] && { [ -n "\$o" ] && printf '000 '; exit 7; }
case "\$u" in
  *dns-query*) n=\$(printf '%s' "\$u" | sed 's/.*name=\([^&]*\)&type=\(.*\)/\1.\2/'); cat "\$D/\$n" 2>/dev/null || printf '{"Status":3}'; exit 0 ;;
  http://*) k=plain ;; */robots.txt) k=robots ;; */wp-sitemap.xml) k=map ;; */security.txt) k=sec ;; *) k=home ;;
esac
[ -f "\$D/\$k.h" ] && cat "\$D/\$k.h" > "\$h" || printf 'HTTP/2 200\r\n\r\n' > "\$h"
[ -f "\$D/\$k.b" ] && cat "\$D/\$k.b" > "\$o" || : > "\$o"
printf '%s' "\$(cat "\$D/\$k.c")"; case "\$(cat "\$D/\$k.c")" in *' '*) ;; *) printf ' ' ;; esac
STUB
  printf '#!%s\ncase "$SITE" in good) echo "    ✔ 5 day(s) left, chain and name verified (E1)" ;; bad) echo "    ✗ EXPIRED (2020)" ;; *) exit 1 ;; esac\n' "$SH" > "$B/hard"; chmod +x "$B"/*
  printf 'WP_DOMAIN="www.site.example"\nWASP_RELEASE=1\n' > "$T/vars.sh"
  O() { SITE=$1; shift; env SITE="$SITE" PATH="$B:$PP" WASP_VARS="$T/vars.sh" WASP_OUTSIDE_STATE="$T/st-$L-$SITE" WASP_HARDENING="$B/hard" "$SH" "$REPO/payload/bin/wasp-outside.sh" "$@" 2>&1; }
  S() { jq -r "[.items[] | select($2) | .id] | sort | join(\" \")" "$T/st-$L-$1/last.json"; }
  echo ""; echo "  ── under $L"; : > "$T/curl.log"
  o=$(O good check)
  _t "$L: a site in order: nothing to do" "$(S good '.state != "pass"')" ""
  _t "$L: and all points were asked" "$(jq '.items | length' "$T/st-$L-good/last.json")" 24
  printf '%s' "$o" | grep -q '24 of 24 in order' && _p "$L: said in one line" || _f "$L: summary" "$(printf '%s' "$o" | tail -3)"
  grep -v dns-query "$T/curl.log" | grep -vq -- '--connect-to ::192.0.2.9:' && _f "$L: asked something else than the public address" "$(grep -v dns-query "$T/curl.log" | head -2)" || _p "$L: it asks the address public DNS gives, not the VM's own hosts file"
  o=$(O bad check)
  _t "$L: everything wrong: worth fixing" "$(S bad '.state == "fix"')" "certificate csp dmarc framing hsts mixed nosniff redirect security_txt spf"
  _t "$L: everything wrong: better, not urgent" "$(S bad '.state == "weak"')" "caa cookies coop corp description dnssec generator permissions referrer robots sharing sitemap versions"
  printf '%s' "$o" | grep -q '2 thing(s) in the page over plain http, such as http://cdn.example/a.jpg' && _p "$L: names what comes over http" || _f "$L: mixed" "$(printf '%s' "$o" | grep http:)"
  printf '%s' "$o" | grep -q 'HttpOnly or SameSite: tracker$' && _p "$L: names the cookie, only that one" || _f "$L: cookie" "$(printf '%s' "$o" | grep -i cookie)"
  printf '%s' "$o" | grep -q '2 SPF records' && printf '%s' "$o" | grep -q '2 DMARC records' && _p "$L: two records are worse than one" || _f "$L: records" "$o"
  o=$(O dead check); rc=$?
  _t "$L: nothing answers: unknown, never missing and never in order" "$rc $(S dead '.state != "unknown"')|$(S dead 'true')" "0 |caa dmarc dnssec site spf"
  # ── security.txt
  H="$T/html-$L"; X() { env PATH="$PP" WASP_VARS="$T/vars.sh" WASP_WP_HTML="$H" "$SH" "$REPO/payload/bin/wp-hardening.sh" security-txt "$@" 2>&1; }
  printf 'WP_DOMAIN="www.site.example"\nWP_ADMIN_EMAIL="me@private.example"\n' > "$T/vars.sh"
  o=$(X); rc=$?; [ "$rc" = 1 ] && [ ! -e "$H/.well-known/security.txt" ] && _p "$L: security.txt: an address nobody chose is not published" || _f "$L: no contact" "$o"
  X renew; [ ! -e "$H/.well-known/security.txt" ] && _p "$L: renew makes no file that was not asked for" || _f "$L: renew without"
  X sec@site.example >/dev/null; F="$H/.well-known/security.txt"
  grep -qx 'Contact: mailto:sec@site.example' "$F" && grep -q '^Expires: 20' "$F" && _p "$L: written" || _f "$L: written" "$(cat "$F")"
  cp "$F" "$T/f1"; sed -i 's/^Preferred.*/&, de/' "$F"; cp "$F" "$T/f2"; X renew; cmp -s "$F" "$T/f2" && _p "$L: renew leaves a file with time left alone" || _f "$L: renew early"
  sed -i "s/^Expires: .*/Expires: $(date -u -d "@$(( $(date +%s) + 20*86400 ))" +%Y-%m-%dT%H:%M:%SZ)/" "$F"; X renew >/dev/null
  _t "$L: renew: the same contact, another year" "$(sed -n 's/^Contact: //p' "$F") $(sed -n 's/^Expires: \(.\{10\}\).*/\1/p' "$F")" "mailto:sec@site.example $(date -u -d "@$(( $(date +%s) + 365*86400 ))" +%Y-%m-%d)"
}
_suite host "$(command -v bash)" "$PATH"
if [ -n "$BB" ] && [ -x "$BB" ]; then mkdir -p "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done; _suite busybox "$T/bb/sh" "$T/bb:$PATH"; fi
echo ""; echo "  $PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
