#!/usr/bin/env bash
# =============================================================================
# test-site-wordpress.sh — the site options, on REAL WordPress (WASP 10.38)
# =============================================================================
#
# 10-wasp-site.php in a real WordPress (its default theme), served by PHP's
# own web server, its settings written by the real wasp-site.sh:
#
#   - comments off: an approved comment and the comment form disappear from
#     the post, wp-comments-post.php refuses (403), the comment feed is gone,
#     pingback methods leave XML-RPC, no X-Pingback header, no comment support
#     in the editor; the comment is still in the database, and comments on
#     brings it back
#   - WebP on: an uploaded JPEG and PNG are shown as WebP, with WebP resized
#     copies, smaller, the file as uploaded kept unchanged; WebP off: JPEG
#   - maintenance on: 503 with Retry-After, noindex, not cached; the page
#     carries the site name and the operator's message escaped, and loads
#     nothing from anywhere; the login page, admin-post, REST still answer; a
#     signed-in editor sees the real site with an admin-bar reminder; preview
#     works for an editor only; off: the site is back
#   - Umami: the tag on public pages, not for a signed-in editor unless asked;
#     a hand-edited setting that could break out of the tag prints nothing;
#     off removes it
#   - no settings file at all: WordPress as it always was
#
# Needs: WASP_TEST_WP, WASP_TEST_WPCLI, mariadbd, php with mysqli and gd, curl.
# Runs as root (wasp-site.sh does).
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo ""
echo "Site options on real WordPress"
WPSRC="${WASP_TEST_WP:-}"; WPCLI="${WASP_TEST_WPCLI:-}"
if [ -z "$WPSRC" ] || [ ! -f "$WPSRC/wp-load.php" ] || [ -z "$WPCLI" ] || [ ! -f "$WPCLI" ] \
   || ! command -v mariadbd >/dev/null 2>&1 || ! php -m | grep -qi mysqli || ! php -m | grep -qi '^gd$' \
   || ! command -v curl >/dev/null 2>&1 || [ "$(id -u)" != 0 ]; then
  echo "  SKIPPED: set WASP_TEST_WP=<WordPress checkout> and WASP_TEST_WPCLI=<wp-cli.phar>; needs root, mariadbd, php-mysqli, php-gd, curl"
  exit 0
fi
T=$(mktemp -d); PORT=$((22000 + RANDOM % 8000)); WEB=$((PORT + 1))
cleanup() { for p in ${DBPID:-} ${WSPID:-}; do kill "$p" 2>/dev/null; done; wait 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
mariadb-install-db --no-defaults --datadir="$T/db" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
mariadbd --no-defaults --datadir="$T/db" --socket="$T/m.sock" --port="$PORT" --bind-address=127.0.0.1 --user=root >"$T/m.log" 2>&1 &
DBPID=$!
for _ in $(seq 1 30); do mariadb --no-defaults -S "$T/m.sock" -u root -e 'SELECT 1' >/dev/null 2>&1 && break; sleep 1; done
mariadb --no-defaults -S "$T/m.sock" -u root -e "CREATE DATABASE wp; CREATE USER 'wp'@'127.0.0.1' IDENTIFIED BY 'wp'; GRANT ALL ON wp.* TO 'wp'@'127.0.0.1';"
cp -a "$WPSRC" "$T/wp"; rm -f "$T/wp/wp-config.php"
W() { php "$WPCLI" --allow-root --path="$T/wp" "$@"; }
SITE="http://127.0.0.1:$WEB"; PW="pw$RANDOM$RANDOM$RANDOM"
W config create --dbname=wp --dbuser=wp --dbpass=wp --dbhost="127.0.0.1:$PORT" --skip-check >/dev/null 2>&1
W core install --url="$SITE" --title="Corner Bakery" --admin_user=owner --admin_password="$PW" \
  --admin_email=office@bakery.example --skip-email >/dev/null 2>&1 || { _f "WordPress did not install" "$(tail -5 "$T/m.log")"; exit 1; }
MU="$T/wp/wp-content/mu-plugins"; mkdir -p "$MU" "$T/secrets" "$T/bin"
cp "$REPO/payload/mu-plugins/10-wasp-site.php" "$MU/"
printf "<?php\ndefine('WASP_SITE_CONFIG', '%s');\n" "$T/secrets/site.ini" > "$MU/000-test-config.php"
printf '#!/bin/sh\necho "$*" >> "%s/harden.log"\n' "$T" > "$T/bin/wp-hardening.sh"; chmod +x "$T/bin/wp-hardening.sh"
S() { WASP_SECRETS_DIR="$T/secrets" WASP_WP_HTML="$T/wp" WASP_HARDENING="$T/bin/wp-hardening.sh" WASP_SITE_NO_CHECK=1 \
      WASP_WEBP_PROBE=yes sh "$REPO/payload/bin/wasp-site.sh" "$@" >"$T/tool.out" 2>&1 || { echo "wasp-site.sh $* failed:"; cat "$T/tool.out"; }; }
POST=$(W post create --post_title="Fresh bread daily" --post_content="Sourdough at seven." --post_status=publish --comment_status=open --ping_status=open --porcelain)
W comment create --comment_post_ID="$POST" --comment_content="Best croissants in town" --comment_author=Sam \
  --comment_author_email=sam@visitor.example --comment_approved=1 >/dev/null 2>&1
PURL=$(W post url "$POST" 2>/dev/null)
php -S "127.0.0.1:$WEB" -t "$T/wp" > "$T/web.log" 2>&1 &
WSPID=$!
for _ in $(seq 1 30); do curl -s -o /dev/null "$SITE/" && break; sleep 0.3; done

_get() { curl -s -D "$T/gh" -o "$T/body" "$@"; awk 'NR==1{print $2}' "$T/gh"; }
_hdr() { sed -n "s/^$1: //Ip" "$T/gh" | tr -d '\r' | head -1; }
_comment() { curl -s -o /dev/null -w '%{http_code}' --data-urlencode "comment_post_ID=$POST" --data-urlencode "author=Spam Bot" \
             --data-urlencode "email=bot@spam.example" --data-urlencode "comment=Buy now $1" "$SITE/wp-comments-post.php"; }
_form() { grep -qE 'id="commentform"|wp-block-post-comments-form|name="comment"' "$T/body"; }

# ── no settings at all: WordPress as it was ──
c=$(_get "$PURL")
{ [ "$c" = 200 ] && grep -q 'Best croissants in town' "$T/body" && _form; } \
  && _p "no site.ini: the post shows its comment and the comment form" || _f "baseline" "$c"
c=$(_comment one); [ "$c" = 302 ] && _p "no site.ini: a comment can be posted" || _f "baseline post" "$c"

# ── comments off ──
S defaults
c=$(_get "$PURL")
{ [ "$c" = 200 ] && ! grep -q 'Best croissants in town' "$T/body" && ! _form && [ -z "$(_hdr X-Pingback)" ]; } \
  && _p "comments off: the comment and the form are gone from the post, no X-Pingback" || _f "comments off page" "$c $(grep -o 'commentform\|comments-form\|croissants' "$T/body" | sort -u)"
c=$(_comment two); [ "$c" = 403 ] && _p "comments off: wp-comments-post.php refuses (403)" || _f "comments off post" "$c"
c=$(_get "$SITE/?feed=comments-rss2"); [ "$c" = 404 ] && _p "comments off: the comment feed is gone (404)" || _f "comment feed" "$c"
x=$(curl -s -H 'Content-Type: text/xml' --data '<?xml version="1.0"?><methodCall><methodName>system.listMethods</methodName></methodCall>' "$SITE/xmlrpc.php")
{ printf '%s' "$x" | grep -q 'system.listMethods' && ! printf '%s' "$x" | grep -q 'pingback.ping'; } \
  && _p "comments off: XML-RPC no longer offers pingbacks" || _f "xmlrpc" "$(printf '%s' "$x" | head -c 300)"
o=$(W eval "echo (post_type_supports('post','comments') ? 'y' : 'n') . (comments_open($POST) ? 'y' : 'n') . get_comments_number($POST);" 2>/dev/null)
n=$(W comment list --post_id="$POST" --status=approve --format=count 2>/dev/null)
{ [ "$o" = nn0 ] && [ "$n" -ge 1 ]; } && _p "comments off: no editor support, closed, counted 0, and the comment is still in the database" || _f "comments off wp" "$o n=$n"
S comments on
c=$(_get "$PURL"); { grep -q 'Best croissants in town' "$T/body" && _form; } \
  && _p "comments on: the comment and the form are back" || _f "comments on" "$c"
S comments off

# ── WebP ──
php -r '$i=imagecreatetruecolor(1600,1000); for($x=0;$x<1600;$x+=40){imagefilledrectangle($i,$x,0,$x+20,1000,imagecolorallocate($i,($x*7)%255,120,200));} imagejpeg($i,$argv[1],90); imagepng($i,$argv[2]);' "$T/loaf.jpg" "$T/logo.png"
# Line 1 the file pages use, line 2 the original kept, then each resized copy.
_sizes() { W eval "\$m = wp_get_attachment_metadata($1); echo get_attached_file($1), \"\n\", wp_get_original_image_path($1), \"\n\"; foreach (\$m['sizes'] as \$s) { echo \$s['mime-type'], ' ', \$s['file'], \"\n\"; }" 2>/dev/null; }
A=$(W media import "$T/loaf.jpg" --porcelain 2>/dev/null); o=$(_sizes "$A"); full=$(printf '%s\n' "$o" | sed -n 1p); orig=$(printf '%s\n' "$o" | sed -n 2p)
{ case "$full" in *loaf.webp) true ;; *) false ;; esac && case "$orig" in *loaf.jpg) true ;; *) false ;; esac \
  && cmp -s "$orig" "$T/loaf.jpg" && [ "$(printf '%s\n' "$o" | sed 1,2d | grep -c '^image/webp .*\.webp$')" -ge 4 ] \
  && ! printf '%s\n' "$o" | sed 1,2d | grep -q 'image/jpeg'; } \
  && _p "webp on: a JPEG upload is shown as WebP with WebP copies; the file as uploaded is kept, unchanged" || _f "webp jpeg" "$o"
f=$(printf '%s\n' "$o" | sed -n '3p' | awk '{print $2}'); d=$(dirname "$full")
{ [ "$(head -c 12 "$full" | tail -c 4)" = WEBP ] && [ "$(head -c 12 "$d/$f" | tail -c 4)" = WEBP ] \
  && [ "$(stat -c %s "$full")" -lt "$(stat -c %s "$orig")" ]; } \
  && _p "webp on: they really are WebP files, and smaller than the upload" || _f "webp magic" "$full $d/$f"
A=$(W media import "$T/logo.png" --porcelain 2>/dev/null); o=$(_sizes "$A")
{ printf '%s\n' "$o" | sed -n 1p | grep -q 'logo.webp$' && printf '%s\n' "$o" | sed -n 2p | grep -q 'logo.png$' \
  && [ "$(printf '%s\n' "$o" | sed 1,2d | grep -c '^image/webp')" -ge 4 ]; } \
  && _p "webp on: a PNG upload the same, its original kept" || _f "webp png" "$o"
S webp off
A=$(W media import "$T/loaf.jpg" --porcelain 2>/dev/null); o=$(_sizes "$A")
{ [ "$(printf '%s\n' "$o" | sed 1,2d | grep -c '^image/jpeg')" -ge 4 ] && ! printf '%s\n' "$o" | grep -q webp; } \
  && _p "webp off: a new upload stays JPEG" || _f "webp off" "$o"

# ── maintenance ──
S maintenance on --message 'Ovens are being serviced. <script>alert(1)</script> "Back" soon & fresh' --until 2h
c=$(_get "$PURL"); ra=$(_hdr Retry-After)
# WASP_TEST_KEEP_PAGE=<file>: keep the page, to look at it in a browser.
[ -n "${WASP_TEST_KEEP_PAGE:-}" ] && cp "$T/body" "$WASP_TEST_KEEP_PAGE"
{ [ "$c" = 503 ] && [ "$ra" -gt 7000 ] && [ "$ra" -le 7200 ] && _hdr X-Robots-Tag | grep -q noindex \
  && _hdr Cache-Control | grep -q 'no-cache' && grep -q 'Corner Bakery' "$T/body" \
  && grep -q 'Ovens are being serviced. &lt;script&gt;alert(1)&lt;/script&gt; &quot;Back&quot; soon &amp; fresh' "$T/body" \
  && ! grep -q '<script' "$T/body" && grep -q 'Expected back <b>' "$T/body"; } \
  && _p "maintenance on: 503, Retry-After, noindex, no-cache; site name and the message escaped, no script" || _f "maint page" "$c ra=$ra $(head -c 400 "$T/body")"
{ ! grep -Eqi '(src|href)="[^"#]' "$T/body" && ! grep -qi '@import\|url(http' "$T/body" && grep -q 'prefers-reduced-motion' "$T/body"; } \
  && _p "maintenance page: loads nothing from anywhere, and stills its animation for reduced motion" || _f "maint self-contained" "$(grep -Eo '(src|href)="[^"]*"' "$T/body" | head -3)"
c1=$(_get "$SITE/wp-login.php"); c2=$(_get "$SITE/?rest_route=/"); c3=$(_get "$SITE/wp-admin/admin-post.php")
{ [ "$c1" = 200 ] && [ "$c2" = 200 ] && [ "$c3" != 503 ]; } \
  && _p "maintenance on: the login page, REST and admin-post still answer" || _f "maint passthrough" "$c1 $c2 $c3"
curl -s -c "$T/jar" -b 'wordpress_test_cookie=WP%20Cookie%20check' -o /dev/null --data-urlencode log=owner --data-urlencode "pwd=$PW" \
  --data-urlencode testcookie=1 "$SITE/wp-login.php"
c=$(_get -b "$T/jar" "$PURL")
{ [ "$c" = 200 ] && grep -q 'Sourdough at seven' "$T/body" && grep -q 'Maintenance page is ON' "$T/body"; } \
  && _p "maintenance on: a signed-in editor sees the real site, with the admin-bar reminder" || _f "maint editor" "$c"
c=$(_get -b "$T/jar" "$SITE/?wasp-maintenance=preview")
{ [ "$c" = 200 ] && grep -q 'Preview: visitors see this' "$T/body" && grep -q "We'll be right back" "$T/body"; } \
  && _p "preview: an editor sees the page (200, marked as a preview)" || _f "preview editor" "$c"
S maintenance off
c=$(_get "$SITE/?wasp-maintenance=preview")
{ [ "$c" = 200 ] && ! grep -q "We'll be right back" "$T/body"; } && _p "preview: nobody else can call it up" || _f "preview anon" "$c"
c=$(_get "$PURL"); { [ "$c" = 200 ] && grep -q 'Sourdough at seven' "$T/body"; } && _p "maintenance off: the site is back" || _f "maint off" "$c"
S maintenance on
c=$(_get "$PURL"); { [ "$c" = 503 ] && [ "$(_hdr Retry-After)" = 3600 ] && grep -q 'Back shortly' "$T/body" && grep -q 'behind the scenes' "$T/body"; } \
  && _p "maintenance with no message or time: the standard text, Retry-After one hour" || _f "maint plain" "$c $(_hdr Retry-After)"
S maintenance off

# ── Umami ──
UUID=94db1cb1-74f4-4a40-ad6c-962362670409
S analytics umami https://stats.bakery.example/script.js "$UUID"
_get "$SITE/" >/dev/null
grep -q "<script defer src=\"https://stats.bakery.example/script.js\" data-website-id=\"$UUID\"></script>" "$T/body" \
  && _p "umami: the tag is on public pages" || _f "umami tag" "$(grep -o '<script[^>]*umami[^>]*>' "$T/body")"
_get -b "$T/jar" "$SITE/" >/dev/null
! grep -q 'stats.bakery.example' "$T/body" && _p "umami: a signed-in editor is not counted" || _f "umami editor" ""
S analytics umami https://stats.bakery.example/script.js "$UUID" --host-url https://collect.bakery.example --track-editors
_get -b "$T/jar" "$SITE/" >/dev/null
grep -q "data-website-id=\"$UUID\" data-host-url=\"https://collect.bakery.example\"></script>" "$T/body" \
  && _p "umami: --host-url and --track-editors reach the tag" || _f "umami host" "$(grep -o '<script[^>]*bakery[^>]*>' "$T/body")"
cp "$T/secrets/site.ini" "$T/site.good"
sed -i 's#^umami_script = .*#umami_script = https://stats.bakery.example/s.js" onload="alert(1)#' "$T/secrets/site.ini"
_get "$SITE/" >/dev/null
{ ! grep -q 'onload=' "$T/body" && ! grep -q 'stats.bakery.example' "$T/body"; } \
  && _p "umami: a hand-edited setting that could break out of the tag prints nothing" || _f "umami tamper" "$(grep -o '<script[^>]*bakery[^>]*>' "$T/body")"
cat "$T/site.good" > "$T/secrets/site.ini"
S analytics umami https://stats.bakery.example/script.js "$UUID"
_get "$SITE/" >/dev/null; ! grep -q 'recorder.js\|wasp-replay' "$T/body" && _p "replay: without the switch no question and no recorder" || _f "replay default" ""
S analytics replay on; _get "$SITE/" >/dev/null
{ grep -q 'id="wasp-replay-ask"[^>]* hidden' "$T/body" && grep -q 'bakery.example\\/recorder.js' "$T/body" && ! grep -q '<script[^>]*recorder' "$T/body"; } \
  && _p "replay on: the page asks, and does not load the recorder by itself" || _f "replay on" "$(grep -o '.\{60\}recorder.\{40\}' "$T/body")"
_get "$SITE/" >/dev/null; grep -q '#wasp-replay-ask p,#wasp-replay-ask a{color:#1c1c1c!important}' "$T/body" && _p "replay: a theme's white text does not reach the question (10.91)" || _f "replay question colour" ""
_get -b "$T/jar" "$SITE/" >/dev/null; ! grep -q 'wasp-replay-ask' "$T/body" && _p "replay: nobody who is signed in is asked or recorded" || _f "replay signed in" ""
S analytics replay off; _get "$SITE/" >/dev/null; ! grep -q 'wasp-replay' "$T/body" && _p "replay off: the question is gone" || _f "replay off" ""
S analytics off
_get "$SITE/" >/dev/null; ! grep -q 'bakery.example/script' "$T/body" && _p "umami off: the tag is gone" || _f "umami off" ""

# ── stored form submissions ──
cat > "$T/forms.php" <<'PHP'
<?php
function mk($type, $status, $days, $last = null) {
    $d = gmdate('Y-m-d H:i:s', time() - $days * 86400);
    $id = wp_insert_post(array('post_type' => $type, 'post_status' => $status, 'post_title' => "$type $status $days", 'post_date' => get_date_from_gmt($d), 'post_date_gmt' => $d));
    add_post_meta($id, '_field_your-name', 'Someone');
    if ($last !== null) { add_post_meta($id, '_last_contacted', get_date_from_gmt(gmdate('Y-m-d H:i:s', time() - $last * 86400))); }
}
mk('flamingo_inbound', 'publish', 40); mk('flamingo_inbound', 'flamingo-spam', 40); mk('flamingo_inbound', 'trash', 40);
mk('flamingo_inbound', 'publish', 20);
mk('flamingo_contact', 'publish', 40, 40); mk('flamingo_contact', 'publish', 41, 5); mk('flamingo_contact', 'publish', 42);
mk('page', 'publish', 400);
PHP
W eval-file "$T/forms.php" >/dev/null 2>&1
_left() { W db query "SELECT GROUP_CONCAT(post_title ORDER BY post_title SEPARATOR '|') FROM wp_posts WHERE post_title REGEXP '^(flamingo|page publish)'" --skip-column-names 2>/dev/null \
  || mariadb --no-defaults -S "$T/m.sock" -u root -N wp -e "SELECT GROUP_CONCAT(post_title ORDER BY post_title SEPARATOR '|') FROM wp_posts WHERE post_title REGEXP '^(flamingo|page publish)'"; }
W eval 'do_action("wasp_site_forms_expire");' >/dev/null 2>&1; n=$(_left | tr '|' '\n' | grep -c .)
{ [ "$n" = 8 ] && ! W cron event list --fields=hook 2>/dev/null | grep -q wasp_site_forms; } \
  && _p "forms: with no limit set nothing is deleted or scheduled" || _f "forms, no limit" "$n left"
S forms keep 30
W eval 'echo 1;' >/dev/null 2>&1
W cron event list --fields=hook,recurrence 2>/dev/null | grep -q 'wasp_site_forms_expire.*1 day' && _p "forms keep 30: a daily job is scheduled" || _f "forms cron" "$(W cron event list 2>&1 | head -5)"
W cron event run wasp_site_forms_expire >/dev/null 2>&1; o=$(_left)
[ "$o" = "flamingo_contact publish 41|flamingo_inbound publish 20|page publish 400" ] \
  && _p "forms keep 30: old messages go (spam and trash too), a recent one, a contact who wrote again and ordinary pages stay" || _f "forms expiry" "$o"
S forms keep forever; W eval 'echo 1;' >/dev/null 2>&1
! W cron event list --fields=hook 2>/dev/null | grep -q wasp_site_forms && _p "forms keep forever: the job is gone" || _f "forms forever" ""

grep -qiE 'PHP (Fatal|Warning|Deprecated|Notice)' "$T/web.log" && _f "PHP warnings in the server log" "$(grep -iE 'PHP (Fatal|Warning|Deprecated|Notice)' "$T/web.log" | head -3)" \
  || _p "no PHP warnings, notices or deprecations ($(php -r 'echo PHP_VERSION;'), WordPress $(W core version 2>/dev/null))"
echo ""
echo "  site options on WordPress: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
