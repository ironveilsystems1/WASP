#!/usr/bin/env bash
# =============================================================================
# test-starter-wordpress.sh — the theme a new site begins with, on real WordPress
# =============================================================================
# WASP Starter and 13-wasp-starter.php (10.86), on a WordPress installed the way
# a new VM does it: WASP's theme there, WordPress's own gone. Checked:
#   - the installer picks WASP Starter by itself and makes the welcome page;
#     "Hello world!" and "Sample Page" are gone, the privacy draft stays
#   - every design: its own colours, title and menu, its page whole, nothing
#     loaded from another site, no PHP notice; and only for people who can edit
#   - "Use this design" needs a signed-in administrator and WordPress's token;
#     it makes a new page and deletes nothing
#   - sample details keep a page out of search engines and the sitemap, and
#     stop doing so when they are replaced
#   - the contact form block, with this theme and with another; the message
#     arrives; without WASP's handler a visitor sees no form
#   - an active theme that goes missing: WordPress uses WASP Starter
#   - wp-plugins.sh shipped-themes: what is kept, what goes, and the refusals
# Needs WASP_TEST_WP and WASP_TEST_WPCLI, mariadbd, php with mysqli, curl.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; SH="${WASP_TEST_SH:-sh}"
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
_t() { if [ "$2" = "$3" ]; then _p "$1"; else _f "$1" "wanted: $3 / got: $2"; fi; }
echo ""; echo "The starter theme on real WordPress"
WPSRC="${WASP_TEST_WP:-}"; WPCLI="${WASP_TEST_WPCLI:-}"; TH="$REPO/payload/themes/wasp-starter"

# Without WordPress: what the files themselves must keep.
grep -q '^Update URI: https://ironveil.systems/' "$TH/style.css" && _p "updates cannot come from wordpress.org (Update URI)" || _f "Update URI" "a theme of this name there would be offered as an update"
_o=$(grep -rnE "(src|href|url)[=(][\"']?https?://" "$TH" --include='*.css' --include='*.json' --include='*.svg' --include='*.html' | grep -v 'href="https://\|xmlns' || true)
_t "no file of the theme loads anything from outside" "$_o" ""
_o=$(for f in $(find "$TH" -name '*.php'); do grep -qE "defined\('ABSPATH'\)" "$f" || echo "$f"; done)
_t "every PHP file stops when it is opened by itself" "$_o" ""
_o=$(for s in $(sed -n "s/^        '\([a-z]*\)'  *=> array('[A-Z].*/\1/p" "$TH/inc/designs.php"); do for x in "styles/$s.json" "patterns/page-$s.php"; do [ -s "$TH/$x" ] || echo "$x"; done; done)
_t "every design has its colours, its page and its picture" "$_o" ""

_o=$(for s in $(cat "$TH"/patterns/page-*.php "$TH/assets/theme.css" | grep -oE "(images|designs|photos)/[a-z-]+\.(svg|webp)" | sort -u); do [ -s "$TH/assets/$s" ] || echo "$s"; done)
_t "every picture a page asks for is there" "$_o" ""
_o=$(cd "$TH/assets/photos" && for x in *.webp; do grep -q "^$x .*https://unsplash.com/photos/" LICENSE.txt && [ "$(wc -c < "$x")" -lt 200000 ] || echo "$x"; done)
_t "every photo has its photographer and page in LICENSE.txt, and is under 200 KB" "$_o" ""
# Federal tax dates (10.88): the days the IRS itself used or announced.
_o=$(php -r 'define("ABSPATH", 1); function add_filter() {} require $argv[1];
  $rows = json_decode(file_get_contents(dirname($argv[1]) . "/next-date/block.json"), true)["attributes"]["rows"]["default"];
  foreach (array("2022-04-01", "2023-04-01", "2027-01-15", "2027-01-16", "2027-12-30", "2028-04-01") as $d) {
    $x = wasp_dates_next($rows, 1, true, new DateTimeImmutable("$d 23:30", new DateTimeZone("America/Chicago")))[0];
    echo $x[0]->format("Y-m-d"), ":", $x[3], " "; }
  $x = wasp_dates_next("junk\n02-30 | never\n12-31 | last {year} {last}\n<b> | x", 5, true, new DateTimeImmutable("2028-01-02")); echo count($x), $x[0][0]->format("Y-m-d"), $x[0][1];' "$TH/blocks/dates.php" 2>&1)
_t "tax dates: weekends, federal holidays and Emancipation Day move them; today counts; junk is left out" "$_o" "2022-04-18:17 2023-04-18:17 2027-01-15:0 2027-02-01:16 2028-01-18:19 2028-04-18:17 12028-01-03last 2027 2026"

if [ -z "$WPSRC" ] || [ ! -f "$WPSRC/wp-load.php" ] || [ -z "$WPCLI" ] || [ ! -f "$WPCLI" ] \
   || ! command -v mariadbd >/dev/null 2>&1 || ! php -m | grep -qi mysqli; then
  echo "  SKIPPED (the rest): set WASP_TEST_WP=<WordPress checkout> and WASP_TEST_WPCLI=<wp-cli.phar>; needs mariadbd and php-mysqli"
  [ "$FAIL" = 0 ]; exit
fi
T=$(mktemp -d); PORT=$((22000 + RANDOM % 8000)); WEB=$((31000 + RANDOM % 8000)); U="http://127.0.0.1:$WEB"
cleanup() { [ -n "${WEBPID:-}" ] && kill "$WEBPID" 2>/dev/null; [ -n "${DBPID:-}" ] && kill "$DBPID" 2>/dev/null; wait 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
mariadb-install-db --no-defaults --datadir="$T/db" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
mariadbd --no-defaults --datadir="$T/db" --socket="$T/m.sock" --port="$PORT" --bind-address=127.0.0.1 --user=root >"$T/m.log" 2>&1 &
DBPID=$!
for _ in $(seq 1 30); do mariadb --no-defaults -S "$T/m.sock" -u root -e 'SELECT 1' >/dev/null 2>&1 && break; sleep 1; done
mariadb --no-defaults -S "$T/m.sock" -u root -e "CREATE DATABASE wp; CREATE USER 'wp'@'127.0.0.1' IDENTIFIED BY 'wp'; GRANT ALL ON wp.* TO 'wp'@'127.0.0.1';"
cp -a "$WPSRC" "$T/wp"; rm -rf "$T/wp/.git" "$T/wp/wp-config.php"; D="$T/wp/wp-content"
mkdir -p "$T/shipped" "$D/mu-plugins"; mv "$D"/themes/*/ "$T/shipped/"
cp -a "$TH" "$D/themes/"; cp "$REPO"/payload/mu-plugins/{05-wasp-contact,13-wasp-starter}.php "$D/mu-plugins/"
cat > "$D/mu-plugins/zz-mail.php" <<PHP
<?php
add_filter('pre_wp_mail', function (\$n, \$a) { file_put_contents('$T/mail', \$a['to'] . "\n" . \$a['message']); return true; }, 10, 2);
add_filter('pre_http_request', function () { return new WP_Error('off', 'no network in this test'); });
PHP
W() { php -d error_log=/dev/null -d display_errors=stderr "$WPCLI" --allow-root --path="$T/wp" "$@" 2>/dev/null </dev/null; }
W config create --dbname=wp --dbuser=wp --dbpass=wp --dbhost="127.0.0.1:$PORT" --skip-check --extra-php <<<"" >/dev/null
W config set WP_DEBUG true --raw >/dev/null; W config set WP_DEBUG_LOG "$T/debug.log" >/dev/null; W config set WP_DEBUG_DISPLAY false --raw >/dev/null
PW="pw$RANDOM$RANDOM"
W core install --url="$U" --title="Our firm" --admin_user=owner --admin_password="$PW" --admin_email=owner@shop.example --skip-email >/dev/null \
  || { _f "WordPress did not install" "$(tail -5 "$T/m.log")"; exit 1; }

echo "── a new site"
_t "WordPress took WASP Starter as its default" "$(W option get stylesheet)" wasp-starter
_front=$(W option get page_on_front)
_t "the front page is the welcome page" "$(W option get show_on_front) $(W post get "$_front" --field=post_title)" "page Welcome"
_t "WordPress's own samples are gone, the privacy draft is not" "$(W post list --post_type=post,page --post_status=any --field=post_title --orderby=ID --order=ASC | tr '\n' ',')" "Privacy Policy,Welcome,"
W rewrite structure '/%postname%/' >/dev/null
(cd "$T/wp" && exec php -d error_log="$T/debug.log" -S "127.0.0.1:$WEB" >/dev/null 2>&1) & WEBPID=$!
C() { curl -s --noproxy '*' "$@"; }
for _ in $(seq 1 20); do C -o /dev/null "$U/" && break; sleep 0.5; done
C "$U/" > "$T/home"
grep -q 'wasp-welcome' "$T/home" && grep -q 'https://ko-fi.com/ironveilsystems' "$T/home" && grep -q 'https://ironveil.systems' "$T/home" && _p "it says what it is, with the links" || _f "welcome page" "$(head -c 300 "$T/home")"
grep -qE "name='robots' content='[^']*noindex" "$T/home" && _p "search engines are asked to stay away" || _f "robots" "$(grep -o "<meta name='robots'[^>]*" "$T/home")"
C "$U/wp-sitemap-posts-page-1.xml" | grep -q "<loc>$U/</loc>" && _f "the welcome page is in the sitemap" || _p "and it is not in the sitemap"

echo "── designs"
C "$U/?wasp_design=cpa" | grep -q 'Halvorsen' && _f "a visitor can open a preview" || _p "a visitor who asks for a preview gets the site"
J="$T/jar"; C -c "$J" -b "wordpress_test_cookie=WP%20Cookie%20check" -o /dev/null --data-urlencode "log=owner" --data-urlencode "pwd=$PW" -d testcookie=1 "$U/wp-login.php"
_bad=""; _n=0; _pp=""; : > "$T/fields"
for s in $(sed -n "s/^        '\([a-z]*\)'  *=> array('[A-Z].*/\1/p" "$TH/inc/designs.php"); do
  _n=$((_n+1)); C -b "$J" "$U/?wasp_design=$s" > "$T/d"
  _name=$(sed -n "s/^        '$s'  *=> array('[^']*', '\([^']*\)'.*/\1/p" "$TH/inc/designs.php")
  _field=$(python3 -c "import json,sys; print([c['color'] for c in json.load(open(sys.argv[1]))['settings']['color']['palette'] if c['slug']=='field'][0])" "$TH/styles/$s.json")
  grep -q "$_name" "$T/d" || _bad="$_bad $s:name"
  grep -q -- "--wp--preset--color--field: $_field" "$T/d" || _bad="$_bad $s:colour"
  [ "$(grep -c '<h1' "$T/d")" = 1 ] || _bad="$_bad $s:h1"
  grep -q '<!-- wp:' "$T/d" && _bad="$_bad $s:unrendered"
  for k in $(cd "$TH/patterns" && ls "page-$s-"*.php 2>/dev/null | sed "s/^page-$s-//; s/\.php$//"); do   # the other pages of a design
    _pp="$_pp $s-$k"; C -b "$J" "$U/?wasp_design=$s&wasp_page=$k" > "$T/d2"; cat "$T/d2" >> "$T/d2all"
    [ "$(grep -c '<h1' "$T/d2")" = 1 ] && grep -q "wasp_page=$k" "$T/d2" && grep -q 'current-menu-item' "$T/d2" || _bad="$_bad $s-$k:page"
    grep -oE '555-01[0-9][0-9]|example\.(com|org)' "$TH/patterns/page-$s-$k.php" | grep -q . || _bad="$_bad $s-$k:nothing marks it as a sample"
    grep -oE '<(img|script|link rel=.stylesheet.)[^>]*(src|href)=["'"'"']https?://[^"'"'"' ]*' "$T/d2" | grep -v "$U" | grep -vq gravatar && _bad="$_bad $s-$k:outside"
  done
  cat "$T/d" "$T/d2all" 2>/dev/null > "$T/dd"; grep -q 'class="wp-element-button">' "$T/dd" && grep -q 'name="action" value="wasp_contact"' "$T/dd" || _bad="$_bad $s:form"; rm -f "$T/d2all"
  for a in $(grep -oE '<a [^>]*href="#[a-z-]+"' "$T/d" | sed 's/.*#//; s/"//' | sort -u); do grep -q "id=\"$a\"" "$T/d" || _bad="$_bad $s:#$a"; done
  grep -oE '<(img|script|link rel=.stylesheet.)[^>]*(src|href)=["'"'"']https?://[^"'"'"' ]*' "$T/d" | grep -v "$U" | grep -vq gravatar && _bad="$_bad $s:outside"
  echo "$_field" >> "$T/fields"
done
_t "all $_n designs: name, colours, form, one title, menu links that lead somewhere, nothing from outside" "$_bad" ""
_t "...and their other pages, reached from the menu" "$(echo $_pp | wc -w | tr -d ' ')" 9
_t "no two look alike: $_n brand colours" "$(sort -u "$T/fields" | wc -l | tr -d ' ')" "$_n"
C -b "$J" "$U/?wasp_design=law" | grep -q "We read the clause" && _p "a link to a design by its first name, as in welcome pages of 10.86, shows the new one" || _f "first name"
_t "a preview changes nothing" "$(W option get page_on_front) $(W option get blogname) $(W option get wasp_starter_design)" "$_front Our firm "
C -b "$J" -L "$U/?wasp_design=../../x" > "$T/d"; grep -q wasp-welcome "$T/d" && _p "a made-up design name is ignored" || _f "made-up name" "$(head -c 200 "$T/d")"

C -b "$J" "$U/wp-admin/themes.php?page=wasp-designs" > "$T/a"
_nonce=$(grep -oE 'name="_wpnonce" value="[a-f0-9]+"' "$T/a" | head -1 | grep -oE '[a-f0-9]{8,}')
[ -n "$_nonce" ] &&  _o=$(for i in $(grep -o '[^"]*designs/[a-z]*.webp' "$T/a"); do C -o /dev/null -w '%{http_code} ' "$U${i#"$U"}"; done) && [ "$_o" = "$(printf '200 %.0s' $(seq $_n))" ] && grep -q 'You need no compression plugin\|wasp-site.sh webp on' "$T/a" && _p "the designs screen, with what is built in" || _f "designs screen" "$(head -c 300 "$T/a")"
_c=$(C -b "$J" -o /dev/null -w '%{http_code}' -d action=wasp_use_design -d design=lawfirm "$U/wp-admin/admin-post.php")
_t "choosing without WordPress's token is refused" "$_c $(W option get page_on_front)" "403 $_front"
W user create ed ed@shop.example --role=editor --user_pass="$PW" >/dev/null
C -c "$T/ej" -b "wordpress_test_cookie=WP%20Cookie%20check" -o /dev/null --data-urlencode "log=ed" --data-urlencode "pwd=$PW" -d testcookie=1 "$U/wp-login.php"
_c=$(C -b "$T/ej" -o /dev/null -w '%{http_code}' "$U/wp-admin/themes.php?page=wasp-designs"); _t "an editor does not get the screen" "$_c" 403
C -b "$J" -o /dev/null -d action=wasp_use_design -d design=lawfirm -d "_wpnonce=$_nonce" "$U/wp-admin/admin-post.php"
_new=$(W option get page_on_front)
[ "$_new" != "$_front" ] && [ "$(W post get "$_front" --field=post_status)" = publish ] && _p "it makes a new page; the old one is still there" || _f "use a design" "$_front -> $_new"
C "$U/" > "$T/h"; grep -q '#fbee9a' "$T/h" && grep -q 'Our firm' "$T/h" && grep -q "content='[^']*noindex" "$T/h" && _p "visitors get it, under the site's own name, still hidden from search" || _f "chosen design" "$(grep -o "<title>[^<]*" "$T/h")"
C -b "$J" "$U/wp-admin/" | grep -q 'still has sample details' && _p "the dashboard says which sample details are left" || _f "notice"
W eval '$p=get_post('"$_new"'); $c=preg_replace("/\(\d{3}\) 555-01\d\d/","(312) 444-0000",$p->post_content); $c=str_replace("Okafor Lindqvist Law","Our firm",$c); wp_update_post(wp_slash(array("ID"=>$p->ID,"post_content"=>$c)));'
# The other pages of the design (10.88).
_ids=$(W eval 'echo implode(" ", get_option("wasp_starter_pages"));'); set -- $_ids
_t "three more pages, in the menu, each on its own address" "$(C "$U/" | grep -oE '<a class="wp-block-navigation-item__content"[^>]*href="[^"]*' | sed 's/.*="//' | tr '\n' ' ')" "/services/ /lawyers/ /contact/ "
_t "they are hidden from search too, and not in the sitemap" "$(for x in services lawyers contact; do C "$U/$x/" | grep -cE "name='robots' content='[^']*noindex"; done | tr '\n' ' ')$(C "$U/wp-sitemap-posts-page-1.xml" | grep -cE '/(services|lawyers|contact)/')" "1 1 1 0"
W post update "$2" --post_title="Our lawyers" >/dev/null; W post delete "$1" >/dev/null; C "$U/" > "$T/h"
grep -q 'Our lawyers</span>' "$T/h" && ! grep -q 'What we do</span>' "$T/h" && _p "a renamed page is renamed in the menu, a deleted one leaves it" || _f "menu"
C "$U/" > "$T/h"; grep -q "noindex" "$T/h" && _f "still hidden after the details were replaced" "$(grep -o "<meta name='robots'[^>]*" "$T/h")" || _p "replaced: search engines may come"

C -b "$J" "$U/wp-admin/themes.php?page=wasp-designs" > "$T/a"; _nonce=$(grep -oE 'name="_wpnonce" value="[a-f0-9]+"' "$T/a" | head -1 | grep -oE '[a-f0-9]{8,}')
C -b "$J" -o /dev/null -d action=wasp_use_design -d design=pantry -d "_wpnonce=$_nonce" "$U/wp-admin/admin-post.php"
_t "another design: pages somebody worked on stay, untouched samples go to the bin" "$(W post get "$_new" --field=post_status) $(W post get "$2" --field=post_status) $(W post get "$3" --field=post_status) $(W option get wasp_starter_design)" "publish publish trash pantry"
_y=$(date +%Y); _d() { W eval '$GLOBALS["d"]="'"$1"'"; add_filter("wasp_dates_now", function () { return new DateTimeImmutable($GLOBALS["d"] . " 12:00", wp_timezone()); }); echo do_blocks("<!-- wp:wasp/open-today {\"hours\":\"Tuesday | 10 to 1\\nSaturday | <i>9</i> to 12\"} /--><!-- wp:paragraph {\"className\":\"x until-2027-12-31 from-2027-11-20\"} -->NOTICE<!-- /wp:paragraph -->");' | sed 's/<[^>]*>//g' | tr '\n' ' '; }
_t "open today, tomorrow or later; a notice with an end date goes by itself; hours are text, not HTML" "$(_d 2027-11-16)|$(_d 2027-12-31)|$(_d 2028-01-02)" "Today, Tuesday: 10 to 1|Closed today. Next: tomorrow, &lt;i&gt;9&lt;/i&gt; to 12NOTICE|Closed today. Next: Tuesday, 10 to 1"
W option update wasp_starter_design law >/dev/null; C "$U/" > "$T/h"
grep -q '#4d0f1c' "$T/h" && grep -q 'href="/#practice"' "$T/h" && _p "a site made with a design of 10.86 keeps its colours and menu" || _f "retired design" "$(grep -o 'field: #[0-9a-f]*' "$T/h" | head -1)"
W option update wasp_starter_design pantry >/dev/null

echo "── the contact form, with any theme"
W eval '$i=wp_insert_post(array("post_type"=>"page","post_status"=>"publish","post_title"=>"Form","post_content"=>"<!-- wp:wasp/contact-form /-->")); update_option("page_on_front",$i);'
_c=$(C -o /dev/null -w '%{redirect_url}' -d action=wasp_contact --data-urlencode 'return=/#contact-form' -d name=Ann -d email=ann@x.example -d message=hello "$U/wp-admin/admin-post.php")
_t "sent, and back on the page" "$_c $(head -1 "$T/mail")" "$U/?sent=1#contact-form owner@shop.example"
C "$U/?sent=1" | grep -q 'class="form-note" role="status">Thank you' && _p "and the page says so" || _f "answer"
C "$U/?sent=%3Cscript%3Ex" | grep -q 'form-note' && _f "an unknown answer was printed" || _p "an unknown answer prints nothing"
mkdir -p "$D/themes/other/templates"; printf '/*\nTheme Name: Other\nVersion: 1\n*/\n' > "$D/themes/other/style.css"
printf '<!-- wp:post-content /-->\n' > "$D/themes/other/templates/index.html"; W theme activate other >/dev/null
C "$U/" > "$T/h"; grep -q 'value="wasp_contact"' "$T/h" && grep -q 'blocks/contact-form/style.css\|\.contact-form form' "$T/h" && _p "with another theme the block still works, styled" || _f "other theme" "$(head -c 400 "$T/h")"
# What spammers and strangers try (10.87).
_q() { rm -f "$T/mail"; W transient delete --all >/dev/null; }
_s() { C -o /dev/null -w '%{redirect_url}' -d action=wasp_contact --data-urlencode 'return=/' "$@" "$U/wp-admin/admin-post.php" | sed 's/.*sent=//'; }
_q; _a=$(_s -d name=Bot -d email=b@x.example -d message=buy -d website=http://spam.example); _t "a robot that fills the hidden field hears yes, and nothing is sent" "$_a $(ls "$T/mail" 2>/dev/null)" "1 "
_q; _a=$(_s -d name=Ann -d email=ann@x.example -d message=hi -d _wpnonce=0123456789); _b=$(_s -d name=Ann -d email=ann@x.example -d message=hi -d '_wpnonce[]=x'); _t "a made-up token is refused, whatever its shape" "$_a $_b $(ls "$T/mail" 2>/dev/null)" "invalid invalid "
_q; _s --data-urlencode "name=Ann
Bcc: all@x.example" -d email=ann@x.example -d message=hi -d to=evil@x.example -d recipient=evil@x.example >/dev/null
_t "a line break in the name adds no recipient, and no field changes who gets it" "$(head -1 "$T/mail") $(grep -ci '^bcc' "$T/mail")" "owner@shop.example 0"
_q; _a=$(_s -d name=Ann -d email=ann@x -d message=hi); _b=$(_s -d name=Ann -d email=ann@x.example -d message=hi); _c=$(_s -d name=Ann -d email=ann@x.example -d message=again)
_t "a typo in the address can be corrected at once; the second message waits" "$_a $_b $_c" "invalid 1 slow"
printf "<?php add_filter('pre_wp_mail', '__return_false', 99);" > "$D/mu-plugins/zz-relay-down.php"
_q; _a=$(_s -d name=Ann -d email=ann@x.example -d message=hi); _b=$(_s -d name=Ann -d email=ann@x.example -d message=hi)
_t "the mail relay is down: the visitor is told it did not go, and a loop is slowed" "$_a $_b" "error slow"
C "$U/?sent=error" | grep -q 'class="form-note"' && grep -q '\[wasp-contact\] FAILED' "$T/debug.log" && _p "...on the page, and the log has it" || _f "relay down" "$(grep wasp-contact "$T/debug.log" | tail -2)"
rm -f "$D/mu-plugins/zz-relay-down.php"; _q
mv "$D/mu-plugins/05-wasp-contact.php" "$T/"; C "$U/" | grep -q 'wasp_contact' && _f "a form that cannot send is shown" || _p "without WASP's handler a visitor sees no form"; mv "$T/05-wasp-contact.php" "$D/mu-plugins/"

echo "── the safety net"
mv "$D/themes/other" "$T/"
# Nobody has opened Appearance yet: WordPress by itself serves an empty page, 200.
_c=$(C -o "$T/h" -w '%{http_code}' "$U/")
[ "$_c" = 200 ] && grep -q 'wasp-starter' "$T/h" && [ "$(wc -c < "$T/h")" -gt 5000 ] && _p "the active theme goes missing: the next visitor gets the pages in WASP Starter" || _f "a missing theme" "$_c, $(wc -c < "$T/h") bytes"
_raw=$(mariadb --no-defaults -S "$T/m.sock" -u root -N -e "SELECT option_value FROM wp.wp_options WHERE option_name='stylesheet'")
_t "the setting still names the lost theme" "$_raw" other
_t "and the log says so, once" "$(C -o /dev/null "$U/"; grep -c '\[wasp-theme\] the active theme other' "$T/debug.log")" 1
C -b "$J" "$U/wp-admin/" | grep -q 'The theme &quot;other&quot; is missing' && _p "the dashboard says which theme is lost" || _f "notice"
mkdir -p "$D/themes/other"; C "$U/" | grep -q 'wp-content/themes/wasp-starter\|wasp-starter' && _p "an empty folder of that name is no theme" || _f "empty folder"; rmdir "$D/themes/other"
cp -a "$T/other" "$D/themes/"; C "$U/" > "$T/h"; grep -q 'wasp-starter/assets/theme.css' "$T/h" && _f "the theme is back, the site is not" || _p "the folder is back: the site is as it was"; rm -rf "$D/themes/other"
mv "$D/themes/wasp-starter" "$T/ws"
_c=$(C -o "$T/h" -w '%{http_code}' "$U/"); [ "$_c" = 503 ] && grep -q 'being repaired' "$T/h" && _p "no theme left at all: a 503 with a sentence, not an empty 200" || _f "no theme" "$_c $(head -c 200 "$T/h")"
_t "and the dashboard still opens" "$(C -b "$J" -o /dev/null -w '%{http_code}' "$U/wp-admin/")" 200
mv "$T/ws" "$D/themes/wasp-starter"
for f in theme.json parts/header.html templates/page.html templates/page-wide.html styles/pantry.json; do
  [ -f "$D/themes/wasp-starter/$f" ] || continue; cp "$D/themes/wasp-starter/$f" "$T/keep"; printf '{broken <!-- wp:' > "$D/themes/wasp-starter/$f"
  _c=$(C -o "$T/h" -w '%{http_code}' "$U/"); [ "$_c" = 200 ] && [ "$(wc -c < "$T/h")" -gt 2000 ] || _f "$f damaged" "$_c $(wc -c < "$T/h")"; cp "$T/keep" "$D/themes/wasp-starter/$f"
done; _p "one damaged file of WASP Starter costs looks, not the page (the malware scan finds it)"
W eval 'require_once ABSPATH . "wp-admin/includes/admin.php"; validate_current_theme();' >/dev/null
_t "the active theme goes missing: WordPress uses WASP Starter" "$(W option get stylesheet) $(C -o /dev/null -w '%{http_code}' "$U/")" "wasp-starter 200"
_t "a WordPress update will not bring its new theme" "$(W eval 'var_export(CORE_UPGRADE_SKIP_NEW_BUNDLED);')" true
_t "no PHP notice or warning along the way" "$(grep -E 'PHP (Warning|Notice|Deprecated|Fatal)' "$T/debug.log" 2>/dev/null | grep -v 'WordPress.org\|wp_json_file_decode(): Error when decoding' | head -3)" ""

echo "── wp-plugins.sh shipped-themes"
mkdir -p "$T/bin"; cp -a "$T/shipped/." "$D/themes/"; mv "$T/other" "$D/themes/"
_child=$(ls "$T/shipped" | grep '^twenty' | tail -1); mkdir -p "$D/themes/kid"; printf '/*\nTheme Name: Kid\nTemplate: %s\n*/\n' "$_child" > "$D/themes/kid/style.css"
cat > "$T/bin/podman" <<STUB
#!/bin/sh
case "\$*" in
  *"ps --filter"*) echo wordpress; exit 0 ;;
  "exec wordpress ls -1 /usr/src/wordpress/wp-content/themes") ls -1 "$T/shipped"; exit 0 ;;
esac
while [ \$# -gt 0 ] && [ "\$1" != --path=/var/www/html ]; do shift; done; shift
exec php -d error_log=/dev/null "$WPCLI" --allow-root --path="$T/wp" "\$@"
STUB
chmod +x "$T/bin/podman"
S() { PATH="$T/bin:${WASP_TEST_TOOLS:+$WASP_TEST_TOOLS:}$PATH" WP_HTML_DIR="$T/wp" $SH "$REPO/payload/bin/wp-plugins.sh" shipped-themes "$@" 2>&1; }
W theme activate other >/dev/null
_all=$(ls "$T/shipped" | wc -l); _o=$(S); rc=$?
[ "$rc" = 0 ] && [ "$(printf '%s\n' "$_o" | grep -c '^  unused ')" = $((_all-1)) ] && printf '%s\n' "$_o" | grep -q "keep    $_child .*built on it" && _p "lists the unused ones, keeps a parent of another theme" || _f "list" "$_o"
_t "listing deletes nothing" "$(ls "$D/themes" | grep -cxF -f <(ls "$T/shipped"))" "$_all"
_o=$(printf 'n\n' | S --remove); [ -d "$D/themes/$(ls "$T/shipped" | head -1)" ] && printf '%s' "$_o" | grep -q 'Nothing was deleted' && _p "anything but yes deletes nothing" || _f "no" "$_o"
mv "$D/themes/wasp-starter" "$T/"; _o=$(S --remove --yes); rc=$?
[ "$rc" = 1 ] && [ "$(ls "$D/themes" | grep -cxF -f <(ls "$T/shipped"))" = "$_all" ] && _p "without WASP Starter it refuses" || _f "refusal" "rc=$rc $_o"; mv "$T/wasp-starter" "$D/themes/"
_o=$(S --remove --yes); rc=$?
_t "--remove: only the used, the parent and WASP Starter are left" "$rc $(cd "$D/themes" && ls -d */ | tr -d '/\n' )" "0 $(printf '%s\n' kid other "$_child" wasp-starter | sort | tr -d '\n')"
_o=$(S); printf '%s' "$_o" | grep -q 'No unused WordPress theme' && _p "again: nothing to do" || _f "again" "$_o"
echo ""; echo "  $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
