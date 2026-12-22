#!/usr/bin/env bash
# =============================================================================
# test-downloads-wordpress.sh — downloads behind a form, on REAL WordPress
# =============================================================================
#
# 05-wasp-contact.php 1.1 (WASP 10.37) hands a visitor a file in return for
# their name and email: the job Gravity Forms is often installed for. This
# runs the real handler in a real WordPress, served by PHP's own web server,
# and posts to it the way a browser does:
#
#   - a download form: the lead is emailed (subject "Download: ..."), the
#     visitor is sent to a signed link, and the link serves the file, as an
#     attachment, not cached, with nosniff
#   - the link cannot be changed: another file, another expiry, a broken
#     signature are all refused; an expired one says "expired"
#   - only a plain name of a handed-out type, a regular file in the folder:
#     no ../, no .php, no symlink, even with a valid signature
#   - nothing is handed out while the folder's .htaccess is missing
#   - honeypot, rate limit (10 downloads an hour, apart from enquiries),
#     WASP_DOWNLOAD_NOTIFY off, a relay failure (the visitor still gets it)
#   - "return" goes back to a path on this site and nowhere else
#   - the plain contact form behaves as before (message required, 5 minutes)
#
# PHP's web server does not read .htaccess, so that Apache refuses a direct
# request is `wp-downloads.sh check`'s job on the VM (test-downloads-tool.sh
# covers the tool).
#
# Needs: WASP_TEST_WP, WASP_TEST_WPCLI, mariadbd, php with mysqli, curl.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo ""
echo "Downloads behind a form on real WordPress"
WPSRC="${WASP_TEST_WP:-}"; WPCLI="${WASP_TEST_WPCLI:-}"
if [ -z "$WPSRC" ] || [ ! -f "$WPSRC/wp-load.php" ] || [ -z "$WPCLI" ] || [ ! -f "$WPCLI" ] \
   || ! command -v mariadbd >/dev/null 2>&1 || ! php -m | grep -qi mysqli || ! command -v curl >/dev/null 2>&1; then
  echo "  SKIPPED: set WASP_TEST_WP=<WordPress checkout> and WASP_TEST_WPCLI=<wp-cli.phar>; needs mariadbd, php-mysqli, curl"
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
SITE="http://127.0.0.1:$WEB"
W config create --dbname=wp --dbuser=wp --dbpass=wp --dbhost="127.0.0.1:$PORT" --skip-check >/dev/null 2>&1
W core install --url="$SITE" --title=School --admin_user=owner --admin_password="pw$RANDOM$RANDOM" \
  --admin_email=office@school.example --skip-email >/dev/null 2>&1 || { _f "WordPress did not install" "$(tail -5 "$T/m.log")"; exit 1; }
MU="$T/wp/wp-content/mu-plugins"; mkdir -p "$MU"
cp "$REPO/payload/mu-plugins/05-wasp-contact.php" "$MU/"
# Mail is captured, not sent: each message to a file. A "fail" file makes
# wp_mail() fail, the way an unreachable relay does.
cat > "$MU/zz-capture-mail.php" <<PHP
<?php
add_filter('pre_wp_mail', function (\$r, \$a) {
    if (file_exists('$T/mail-fail')) { return false; }
    file_put_contents('$T/mail.' . microtime(true), json_encode(\$a));
    return true;
}, 10, 2);
if (file_exists('$T/no-notify')) { define('WASP_DOWNLOAD_NOTIFY', false); }
PHP
D="$T/wp/wp-content/wasp-downloads"; mkdir -p "$D"
printf '# test\nRequire all denied\n' > "$D/.htaccess"
head -c 70000 /dev/urandom > "$D/brochure.pdf"
printf '<?php echo "x";\n' > "$D/secret.php"
printf 'top secret\n' > "$T/outside.txt"; ln -s "$T/outside.txt" "$D/link.txt"
php -S "127.0.0.1:$WEB" -t "$T/wp" > "$T/web.log" 2>&1 &
WSPID=$!
for _ in $(seq 1 30); do curl -s -o /dev/null "$SITE/" && break; sleep 0.3; done

POSTURL="$SITE/wp-admin/admin-post.php"
_post() { # field=value ... -> prints "code location"
  _a=(); for kv in "$@"; do _a+=(--data-urlencode "$kv"); done
  curl -s -o /dev/null -D "$T/h" "${_a[@]}" "$POSTURL"
  printf '%s %s' "$(awk 'NR==1{print $2}' "$T/h")" "$(sed -n 's/^[Ll]ocation: //p' "$T/h" | tr -d '\r')"
}
_mails() { ls "$T"/mail.* 2>/dev/null | wc -l | tr -d ' '; }
_lastmail() { cat "$(ls "$T"/mail.* | sort | tail -1)"; }
_reset() { rm -f "$T"/mail.* "$T/mail-fail" "$T/no-notify"
           W eval 'delete_transient("waspd_" . md5("127.0.0.1")); delete_transient("waspc_" . md5("127.0.0.1"));' >/dev/null 2>&1; }
_get() { curl -s -D "$T/gh" -o "$T/body" "$1"; awk 'NR==1{print $2}' "$T/gh"; }
_hdr() { sed -n "s/^$1: //Ip" "$T/gh" | tr -d '\r' | head -1; }

# ── a download form ──
_reset
r=$(_post action=wasp_contact website= name="Ana Lee" email=ana@parent.example download=brochure.pdf company="PTA")
code=${r%% *}; loc=${r#* }
{ [ "$code" = 303 ] && case "$loc" in "$SITE/wp-admin/admin-post.php?action=wasp_download&f=brochure.pdf&x="*"&t="*) true ;; *) false ;; esac; } \
  && _p "the form sends the visitor to a signed link for the file (303)" || _f "redirect" "$r"
m=$(_lastmail 2>/dev/null)
{ [ "$(_mails)" = 1 ] && printf '%s' "$m" | grep -q '"to":"office@school.example"' \
  && printf '%s' "$m" | grep -q 'Download: brochure.pdf by Ana Lee' && printf '%s' "$m" | grep -q 'File:    brochure.pdf' \
  && printf '%s' "$m" | grep -q 'company: PTA' && printf '%s' "$m" | grep -q 'Reply-To: Ana Lee <ana@parent.example>'; } \
  && _p "the lead is emailed to the site's contact address, with the file and every field, Reply-To the visitor" || _f "lead email" "$m"
c=$(_get "$loc")
{ [ "$c" = 200 ] && cmp -s "$T/body" "$D/brochure.pdf" && [ "$(_hdr Content-Disposition)" = 'attachment; filename="brochure.pdf"' ] \
  && [ "$(_hdr Content-Type)" = application/pdf ] && [ "$(_hdr X-Content-Type-Options)" = nosniff ] \
  && _hdr Cache-Control | grep -q 'no-store' && [ "$(_hdr Content-Length)" = 70000 ]; } \
  && _p "the link serves the file: every byte, as an attachment, not cached, nosniff" || _f "serve" "$c $(cat "$T/gh")"
grep -q '\[wasp-download\] served file=brochure.pdf' "$T/web.log" && grep -q 'issued file=brochure.pdf lead=sent' "$T/web.log" \
  && _p "both steps are logged" || _f "log" "$(tail -5 "$T/web.log")"

# ── the link cannot be changed ──
x=$(printf '%s' "$loc" | sed 's/.*&x=\([0-9]*\).*/\1/'); t=${loc##*&t=}
# The signature with its last character changed (never to the same one).
case "$t" in *0) tb="${t%?}1" ;; *) tb="${t%?}0" ;; esac
_redir() { curl -s -o /dev/null -D "$T/gh" "$1"; sed -n 's/^[Ll]ocation: //p' "$T/gh" | tr -d '\r'; }
[ "$(_redir "$POSTURL?action=wasp_download&f=secret.php&x=$x&t=$t")" = "$SITE/?download=invalid" ] \
 && [ "$(_redir "$POSTURL?action=wasp_download&f=brochure.pdf&x=$((x + 99999))&t=$t")" = "$SITE/?download=invalid" ] \
 && [ "$(_redir "$POSTURL?action=wasp_download&f=brochure.pdf&x=$x&t=$tb")" = "$SITE/?download=invalid" ] \
 && [ "$(_redir "$POSTURL?action=wasp_download&f=brochure.pdf")" = "$SITE/?download=invalid" ] \
 && _p "another file, a later expiry, a broken or missing signature: refused" || _f "tamper" "$(cat "$T/gh")"
old=$(( $(date +%s) - 10 )); sig=$(W eval "echo wasp_download_sig('brochure.pdf', $old);" 2>/dev/null)
[ "$(_redir "$POSTURL?action=wasp_download&f=brochure.pdf&x=$old&t=$sig")" = "$SITE/?download=expired" ] \
  && _p "an expired link says so (?download=expired)" || _f "expired" "$(cat "$T/gh")"
ok=1
for f in ../wp-config.php ../../wp-config.php secret.php link.txt .htaccess brochure.PDF.php "brochure pdf"; do
  s=$(W eval "echo wasp_download_sig('$f', $((x)));" 2>/dev/null)
  c=$(_get "$POSTURL?action=wasp_download&f=$(printf '%s' "$f" | sed 's/ /%20/g')&x=$x&t=$s")
  if [ "$c" = 200 ]; then ok=0; echo "    served: $f"; fi
  grep -q "top secret\|DB_PASSWORD\|echo \"x\"" "$T/body" && { ok=0; echo "    leaked: $f"; }
done
[ "$ok" = 1 ] && _p "even with a valid signature: no path, no .php, no symlink out, no .htaccess" || _f "file rules" ""

# ── the form's own checks ──
_reset
r=$(_post action=wasp_contact website= name=Ana email=ana@parent.example download=../wp-config.php)
r2=$(_post action=wasp_contact website= name=Ana email=ana@parent.example download=secret.php)
r3=$(_post action=wasp_contact website= name=Ana email=ana@parent.example download=missing.pdf)
{ [ "$r" = "303 $SITE/?sent=invalid" ] && [ "$r2" = "303 $SITE/?sent=invalid" ] && [ "$r3" = "303 $SITE/?sent=invalid" ] && [ "$(_mails)" = 0 ]; } \
  && _p "a form naming a path, a .php or a missing file is refused before anything is sent" || _f "form file" "$r / $r2 / $r3"
r=$(_post action=wasp_contact website=http://spam.example name=Bot email=b@b.example download=brochure.pdf)
[ "$r" = "303 $SITE/?sent=1" ] && [ "$(_mails)" = 0 ] && _p "honeypot: no file, no mail, told it worked" || _f "honeypot" "$r"
r=$(_post action=wasp_contact website= name=Ana email=not-an-email download=brochure.pdf)
r2=$(_post action=wasp_contact website= name= email=ana@parent.example download=brochure.pdf)
[ "$r" = "303 $SITE/?sent=invalid" ] && [ "$r2" = "303 $SITE/?sent=invalid" ] \
  && _p "name and a real email address are required; a message is not" || _f "required" "$r / $r2"
mv "$D/.htaccess" "$D/.htaccess.off"
r=$(_post action=wasp_contact website= name=Ana email=ana@parent.example download=brochure.pdf)
c=$(_get "$loc")
{ [ "$r" = "303 $SITE/?sent=invalid" ] && [ "$c" = 303 ] && [ "$(_hdr Location)" = "$SITE/?download=missing" ] \
  && grep -q 'open to direct requests' "$T/web.log"; } \
  && _p "with the folder's .htaccess gone, nothing is handed out, and the log says why" || _f "htaccess" "$r $c"
mv "$D/.htaccess.off" "$D/.htaccess"

# ── limits, notify off, a relay failure ──
_reset; n=0
for i in 1 2 3 4 5 6 7 8 9 10; do r=$(_post action=wasp_contact website= name=Ana email=ana@parent.example download=brochure.pdf); [ "${r%% *}" = 303 ] && case "$r" in *wasp_download*) n=$((n+1)) ;; esac; done
r=$(_post action=wasp_contact website= name=Ana email=ana@parent.example download=brochure.pdf)
r2=$(_post action=wasp_contact website= name=Ana email=ana@parent.example message="A question")
{ [ "$n" = 10 ] && [ "$r" = "303 $SITE/?sent=slow" ] && [ "$r2" = "303 $SITE/?sent=1" ]; } \
  && _p "ten downloads an hour from one address, and an enquiry still goes through" || _f "rate" "$n / $r / $r2"
r=$(_post action=wasp_contact website= name=Ana email=ana@parent.example message="Again")
[ "$r" = "303 $SITE/?sent=slow" ] && _p "the enquiry limit is unchanged: one in five minutes" || _f "contact rate" "$r"
_reset; touch "$T/no-notify"
r=$(_post action=wasp_contact website= name=Ana email=ana@parent.example download=brochure.pdf)
case "$r" in "303 $SITE/wp-admin/admin-post.php?action=wasp_download"*) [ "$(_mails)" = 0 ] ;; *) false ;; esac \
  && grep -q 'lead=off' "$T/web.log" && _p "WASP_DOWNLOAD_NOTIFY off: the file, no email" || _f "notify off" "$r"
_reset; touch "$T/mail-fail"
r=$(_post action=wasp_contact website= name=Ana email=ana@parent.example download=brochure.pdf)
case "$r" in "303 $SITE/wp-admin/admin-post.php?action=wasp_download"*) true ;; *) false ;; esac \
  && grep -q 'lead=FAILED' "$T/web.log" && _p "a relay failure still gives the visitor the file, and logs FAILED" || _f "mail fail" "$r"
r=$(_post action=wasp_contact website= name=Ana email=ana@parent.example message="Hello")
[ "$r" = "303 $SITE/?sent=error" ] && _p "...while an enquiry that could not be sent still says error" || _f "contact error" "$r"

# ── return ──
_reset
a=$(_post action=wasp_contact website=x return=/thank-you/)
b=$(_post action=wasp_contact website=x return=//evil.example/)
c=$(_post action=wasp_contact website=x return=https://evil.example/)
d=$(_post action=wasp_contact website=x return='/\evil.example')
e=$(_post action=wasp_contact website=x "return=/a
Location: https://evil.example/")
{ [ "$a" = "303 $SITE/thank-you/?sent=1" ] && [ "$b" = "303 $SITE/?sent=1" ] && [ "$c" = "303 $SITE/?sent=1" ] \
  && [ "$d" = "303 $SITE/?sent=1" ] && [ "$e" = "303 $SITE/?sent=1" ]; } \
  && _p "return: a path on this site; another host, //host, a URL, a backslash or a line break go home" || _f "return" "$a | $b | $c | $d | $e"

# ── the plain contact form, as before ──
_reset
r=$(_post action=wasp_contact website= name=Ben email=ben@parent.example message="When is the fair?")
m=$(_lastmail 2>/dev/null)
{ [ "$r" = "303 $SITE/?sent=1" ] && printf '%s' "$m" | grep -q 'Enquiry from Ben' && printf '%s' "$m" | grep -q 'When is the fair?'; } \
  && _p "an enquiry is emailed as before" || _f "contact" "$r $m"
_reset
r=$(_post action=wasp_contact website= name=Ben email=ben@parent.example)
[ "$r" = "303 $SITE/?sent=invalid" ] && _p "...and still needs a message" || _f "contact message" "$r"
grep -qiE "PHP (Warning|Deprecated|Notice|Fatal)" "$T/web.log" && _f "PHP warned" "$(grep -iE 'PHP (Warning|Deprecated|Notice|Fatal)' "$T/web.log" | head -3)" \
  || _p "no PHP warning, notice or deprecation ($(php -r 'echo PHP_VERSION;'))"

echo ""
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
