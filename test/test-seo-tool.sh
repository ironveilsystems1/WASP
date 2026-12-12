#!/bin/sh
# =============================================================================
# test-seo-tool.sh — wasp-seo.sh (WASP 10.39)
# =============================================================================
# The operator's side, against stand-in folders, with wp-cli stood in:
#   - business details: every field checked before anything is written; free
#     text kept exactly (base64); the terminal questions keep and clear
#   - share image, front page text, separator, attachment pages
#   - redirects: paths normalised (own address, trailing slash), WordPress's
#     own addresses, the login slug, query strings, odd characters and
#     targets that could break out of Apache's quotes refused; loops refused,
#     chains warned; one rule per path; 410; remove; Apache's block written
#     in place, and put back when Apache refuses it
#   - with Apache installed: the block served by a real Apache, inside a
#     virtual host, case and trailing slash ignored, dots literal
#   - indexing on/off through wp-cli
# Host shell and BusyBox. Runs as root (the tool re-executes through doas).
# =============================================================================
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"; [ -n "${APID:-}" ] && kill "$APID" 2>/dev/null' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
TOOL="$REPO/payload/bin/wasp-seo.sh"
[ "$(id -u)" = 0 ] || { echo "  SKIPPED: runs as root"; exit 0; }
TAB=$(printf '\t')

_suite() { # label shell PATH
  L=$1; SH=$2; PP=$3
  W="$T/$L"; rm -rf "$W"; mkdir -p "$W/secrets" "$W/html/wp-content/mu-plugins" "$W/html/wp-content/uploads/2026" "$W/bin"
  S="$W/secrets/seo.ini"; R="$W/redirects"; A="$W/wp-security.conf"
  cp "$REPO/payload/mu-plugins/11-wasp-seo.php" "$W/html/wp-content/mu-plugins/"
  touch "$W/html/wp-content/uploads/2026/share.jpg"
  printf 'Header always set X-Test "1"\n' > "$A"
  # wp-cli stand-in: blog_public kept in a file.
  echo 1 > "$W/blog_public"
  printf '#!%s\necho "$*" >> "%s/wp.log"\ncase "$*" in "option get blog_public") cat "%s/blog_public" ;; "option update blog_public "*) echo "$4" > "%s/blog_public" ;; esac\n' \
    "$SH" "$W" "$W" "$W" > "$W/bin/wpstub"; chmod +x "$W/bin/wpstub"
  _s() { env PATH="$PP" WASP_SECRETS_DIR="$W/secrets" WASP_WP_HTML="$W/html" WASP_SEO_REDIRECTS="$R" WASP_APACHE_CONF="$A" \
           WASP_SEO_STATE="$W/state" WASP_APACHE_TEST="${AT:-true}" WASP_APACHE_RELOAD="${ARL:-true}" WASP_WP_CMD="$W/bin/wpstub" \
           WP_DOMAIN=shop.example WP_ADMIN_SLUG=staff-door WASP_EVENT=/nonexistent "$SH" "$TOOL" "$@" > "$W/out" 2>&1 < "${IN:-/dev/null}"
         _src=$?; sed 's/\x1b\[[0-9;]*m//g' "$W/out"; return "$_src"; }
  _k() { sed -n "s/^$1 = //p" "$S" | tail -1; }
  _kt() { _k "$1_b64" | base64 -d 2>/dev/null; }

  # ── business ──────────────────────────────────────────────────────────────
  o=$(_s business set --name 'Corner "Bakery"; & Co' --type Bakery --phone "+1 (555) 010-0100" --street "12 Main St; Unit 4" \
        --city Springfield --region IL --postcode 62701 --country us --hours "Mo-Fr 07:00-18:00" --hours "Sa,Su 08:00-14:00" \
        --logo https://cdn.bakery.example/logo.png --profile https://www.facebook.com/bakery.example --profile https://www.linkedin.com/company/bakery-example)
  rc=$?
  { [ "$rc" = 0 ] && [ "$(_kt business_name)" = 'Corner "Bakery"; & Co' ] && [ "$(_k business_country)" = US ] \
    && [ "$(_kt business_street)" = "12 Main St; Unit 4" ] && [ "$(_kt business_hours)" = "$(printf 'Mo-Fr 07:00-18:00\nSa,Su 08:00-14:00')" ] \
    && [ "$(_kt business_same_as | grep -c https)" = 2 ] && [ "$(stat -c '%a' "$S")" = 440 ]; } \
    && _p "$L: business set: punctuation kept exactly (base64), country upper-cased, two hours lines, two profiles, 0440" || _f "$L: business set" "rc=$rc $o"
  cp "$S" "$W/before"; n=0
  for a in "--phone|call-me" "--type|bakery" "--type|Local_Business" "--country|USA" "--email|not-an-email" \
           "--logo|http://x.example/l.png" "--hours|Mon-Fri 9-5" "--hours|Mo-Fr 25:00-26:00" "--profile|javascript:alert(1)"; do
    _s business set --city Elsewhere "${a%%|*}" "${a#*|}" >/dev/null; [ $? = 1 ] && n=$((n+1))
  done
  _s business set --city Elsewhere --name >/dev/null; [ $? = 1 ] && n=$((n+1))
  { [ "$n" = 10 ] && cmp -s "$S" "$W/before"; } && _p "$L: ten bad values refused, and nothing written, not even the good one beside them" || _f "$L: business refuse" "n=$n $(diff "$S" "$W/before")"
  printf '\n-\n\n\n\nShelbyville\n\n\n\n\n\n\n' > "$W/in"
  o=$(IN="$W/in" WASP_SEO_ASK=1 _s business set)
  { [ "$(_kt business_name)" = 'Corner "Bakery"; & Co' ] && [ -z "$(_k business_type)" ] && [ "$(_kt business_city)" = Shelbyville ] \
    && [ "$(_k business_phone)" = "+1 (555) 010-0100" ]; } \
    && _p "$L: asked at a terminal: Enter keeps, - clears, an answer replaces" || _f "$L: business ask" "$(cat "$S") $o"
  o=$(_s business show); printf '%s' "$o" | grep -q 'hours      Sa,Su 08:00-14:00' && _p "$L: business show" || _f "$L: business show" "$o"
  _s business clear >/dev/null
  { [ -z "$(_k business_name_b64)" ] && [ -z "$(_k business_phone)" ] && [ -z "$(_k business_hours_b64)" ]; } && _p "$L: business clear" || _f "$L: clear" "$(cat "$S")"

  # ── share image, home, separator, attachments ─────────────────────────────
  o1=$(_s share-image /wp-content/uploads/2026/share.jpg); r1=$?; o2=$(_s share-image /etc/passwd); r2=$?
  o3=$(_s share-image "https://cdn.example/x.jpg\" onerror=\"x"); r3=$?
  { [ "$r1" = 0 ] && [ "$(_k share_image)" = /wp-content/uploads/2026/share.jpg ] && [ "$r2" = 1 ] && [ "$r3" = 1 ]; } \
    && _p "$L: share image: an upload or an https URL; anything else refused" || _f "$L: share" "$o1 $o2 $o3"
  o=$(_s home --title "Corner Bakery | Springfield" --description "$(printf 'Bread;\nevery "day"')")
  { [ "$(_kt home_title)" = "Corner Bakery | Springfield" ] && [ "$(_kt home_description)" = 'Bread;every "day"' ]; } \
    && _p "$L: home title and description (one line)" || _f "$L: home" "$o"
  o=$(_s home --description "$(head -c 600 /dev/zero | tr '\0' x)"); [ $? = 1 ] && _p "$L: a description over 500 characters is refused" || _f "$L: home long" "$o"
  _s separator pipe >/dev/null; _s separator '<script>' >/dev/null; r=$?
  { [ "$(_k separator)" = pipe ] && [ "$r" = 1 ]; } && _p "$L: separator from a fixed list" || _f "$L: separator" "$(_k separator)"
  _s attachment-pages keep >/dev/null; a1=$(_k attachment_pages); _s attachment-pages redirect >/dev/null
  { [ "$a1" = keep ] && [ -z "$(_k attachment_pages)" ]; } && _p "$L: attachment pages keep/redirect" || _f "$L: attachments" "$a1"

  # ── redirects ─────────────────────────────────────────────────────────────
  o=$(_s redirect add https://www.shop.example/Old-Page/ /new-page/); rc=$?
  { [ "$rc" = 0 ] && grep -qx "301${TAB}/Old-Page${TAB}/new-page/" "$R" \
    && grep -qxF 'RedirectMatch 301 "(?i)^/Old-Page/?$" "https://shop.example/new-page/"' "$A" && grep -q 'X-Test' "$A"; } \
    && _p "$L: add: the site's own address and the trailing slash taken off; Apache's block added, the rest of the file kept" || _f "$L: add" "$o $(cat "$A")"
  _s redirect add /old-page.html https://elsewhere.example/menu --code 302 >/dev/null
  grep -qxF 'RedirectMatch 302 "(?i)^/old-page\.html/?$" "https://elsewhere.example/menu"' "$A" \
    && _p "$L: a dot in a path is literal in Apache's pattern; 302 kept" || _f "$L: dot" "$(cat "$A")"
  _s redirect add /old-page /newer/ >/dev/null
  [ "$(grep -ci "${TAB}/old-page${TAB}" "$R")" = 1 ] && grep -q "${TAB}/newer/$" "$R" && _p "$L: one rule per path (any case): a second replaces it" || _f "$L: replace" "$(cat "$R")"
  n=0
  for bad in "/wp-admin/x /y" "/wp-login.php /y" "/staff-door /y" "/staff-door/x /y" "/?p=12 /y" "/old%20page /y" "/ /y" \
             "/a /b\"c" "/a /b\$1" "/a javascript:alert(1)" "/a /b\\c" "/a /b<c" "/a"; do
    # shellcheck disable=SC2086
    _s redirect add $bad >/dev/null; [ $? = 1 ] && n=$((n+1))
  done
  [ "$n" = 13 ] && _p "$L: WordPress's own addresses, the login slug, query strings, odd characters and unsafe targets refused" || _f "$L: refuse" "n=$n"
  o1=$(_s redirect add /loop-a /loop-b); o2=$(_s redirect add /loop-b /loop-a/); r2=$?; o3=$(_s redirect add /self https://shop.example/SELF/); r3=$?
  { [ "$r2" = 1 ] && printf '%s' "$o2" | grep -q 'round in a circle' && [ "$r3" = 1 ] && ! grep -q "^301${TAB}/loop-b" "$R"; } \
    && _p "$L: a loop (a->b->a, or to itself) is refused" || _f "$L: loop" "$o2 / $o3"
  o=$(_s redirect add /older-page /loop-a)
  printf '%s' "$o" | grep -q 'two hops' && _p "$L: a chain is warned about" || _f "$L: chain" "$o"
  _s redirect gone /closed-shop >/dev/null
  { grep -qx "410${TAB}/closed-shop${TAB}" "$R" && grep -qxF 'RedirectMatch 410 "(?i)^/closed-shop/?$"' "$A"; } && _p "$L: gone: 410" || _f "$L: gone" "$(cat "$A")"
  o=$(_s redirect list); { printf '%s' "$o" | grep -q '410  /closed-shop  (gone)' && printf '%s' "$o" | grep -q 'a chain: /loop-a'; } \
    && _p "$L: list, with the chain marked" || _f "$L: list" "$o"
  _s redirect remove /OLDER-PAGE/ >/dev/null; o=$(_s redirect remove /never); r=$?
  { ! grep -q 'older-page' "$R" && ! grep -q 'older-page' "$A" && [ "$r" = 1 ]; } && _p "$L: remove (any case); an unknown path is said" || _f "$L: remove" "$o"
  cp "$A" "$W/a.before"
  o=$(AT=false _s redirect add /refused /x); r=$?
  { [ "$r" = 1 ] && printf '%s' "$o" | grep -q 'Apache refused' && cmp -s "$A" "$W/a.before"; } \
    && _p "$L: Apache refuses the file: the previous one is put back" || _f "$L: rollback" "$o"
  cp "$W/a.before" "$A"; _s redirect remove /refused >/dev/null
  printf '%s\n' "# BEGIN WASP SEO redirects -- written by wasp-seo.sh; change them with it, not here" >> "$A"
  o=$(_s redirect add /another /x); r=$?
  { [ "$r" = 1 ] && printf '%s' "$o" | grep -q 'damaged'; } && _p "$L: a damaged block is not touched" || _f "$L: damaged" "$o"
  cp "$W/a.before" "$A"; _s redirect apply >/dev/null
  [ "$(grep -c 'BEGIN WASP SEO' "$A")" = 1 ] && _p "$L: apply: one block, however often" || _f "$L: one block" "$(cat "$A")"

  # ── indexing ──────────────────────────────────────────────────────────────
  echo 0 > "$W/blog_public"; o=$(_s indexing status)
  printf '%s' "$o" | grep -q DISCOURAGED && _p "$L: indexing status: discouraged" || _f "$L: idx status" "$o"
  o=$(_s indexing on); { [ "$(cat "$W/blog_public")" = 1 ] && printf '%s' "$o" | grep -q 'may index'; } && _p "$L: indexing on" || _f "$L: idx on" "$o"
  printf 'nope\n' > "$W/in"; o=$(IN="$W/in" WASP_SEO_ASK=1 _s indexing off)
  [ "$(cat "$W/blog_public")" = 1 ] && _p "$L: indexing off needs HIDE typed" || _f "$L: idx off" "$o"

  # Kept for the Apache pass below.
  cp "$A" "$T/apache-block.conf"
}

_suite host /bin/sh "/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
if [ -n "$BB" ] && "$BB" --list >/dev/null 2>&1; then
  mkdir -p "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done
  _suite busybox "$T/bb/sh" "$T/bb"
else
  _f "BusyBox not found: the Alpine-shell pass did not run" "set BUSYBOX=/path/to/busybox"
fi

# ── a real Apache serving the block ─────────────────────────────────────────
AP=$(command -v apache2 2>/dev/null || command -v httpd 2>/dev/null || ls /usr/sbin/apache2 2>/dev/null)
MODS=/usr/lib/apache2/modules
if [ -n "$AP" ] && [ -f "$MODS/mod_alias.so" ] && command -v curl >/dev/null 2>&1; then
  P=$((46000 + $$ % 2000)); D="$T/apache"; mkdir -p "$D/docroot"; chmod 755 "$T" "$D" "$D/docroot"
  cat > "$D/httpd.conf" <<CONF
ServerRoot $MODS
LoadModule mpm_event_module $MODS/mod_mpm_event.so
LoadModule authz_core_module $MODS/mod_authz_core.so
LoadModule alias_module $MODS/mod_alias.so
User nobody
Group nogroup
Listen 127.0.0.1:$P
PidFile $D/httpd.pid
ErrorLog $D/error.log
ServerName localhost
DocumentRoot $D/docroot
Include $T/apache-block.conf
<VirtualHost *:$P>
  ServerName shop.example
  DocumentRoot $D/docroot
</VirtualHost>
CONF
  sed -i '/^Header /d' "$T/apache-block.conf"
  if "$AP" -t -f "$D/httpd.conf" >"$D/t.out" 2>&1; then
    _p "Apache accepts the generated block ($("$AP" -v | sed -n 's/^Server version: //p'))"
    "$AP" -f "$D/httpd.conf" -k start >/dev/null 2>&1
    for _ in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "http://127.0.0.1:$P/" && break; sleep 0.3; done
    q() { curl -s -o /dev/null -H 'Host: shop.example' -w '%{http_code} %{redirect_url}' "http://127.0.0.1:$P$1"; }
    { [ "$(q /old-page)" = "301 https://shop.example/newer/" ] && [ "$(q /OLD-PAGE/)" = "301 https://shop.example/newer/" ] \
      && [ "$(q /old-page/?utm=x)" = "301 https://shop.example/newer/?utm=x" ] && [ "$(q /old-page/more | cut -c1-3)" != 301 ] \
      && [ "$(q /old-page.html)" = "302 https://elsewhere.example/menu" ] && [ "$(q /old-pageXhtml | cut -c1-3)" != 302 ] \
      && [ "$(q /closed-shop/ | cut -c1-3)" = 410 ]; } \
      && _p "a real Apache, inside a virtual host: case and trailing slash ignored, the query string carried on, longer paths and look-alikes untouched, 410 served" \
      || _f "apache serving" "$(q /old-page) | $(q /OLD-PAGE/) | $(q /old-page/?utm=x) | $(q /old-page/more) | $(q /old-page.html) | $(q /old-pageXhtml) | $(q /closed-shop/)"
    "$AP" -f "$D/httpd.conf" -k stop >/dev/null 2>&1
  else
    _f "Apache refused the generated block" "$(cat "$D/t.out")"
  fi
else
  echo "  (no Apache here: the block's syntax and serving were not tried; CI installs apache2)"
fi
echo ""
echo "  seo tool: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
