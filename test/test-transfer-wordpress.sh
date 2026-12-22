#!/usr/bin/env bash
# =============================================================================
# test-transfer-wordpress.sh — a live site pulled by wp-import.sh (WASP 10.50)
# =============================================================================
#
# A REAL WordPress (served by PHP's own web server, on real MariaDB) runs the
# WASP Site Transfer plugin from payload/lib/. The real wp-import.sh pulls it:
#
#   - the export is built in many short steps (2-second budget), the database
#     in batches across a 1,200-row table, the files archive cut into parts
#     of 300 KB, and every boundary is crossed
#   - the pair that lands in the inbox is exactly the site: every file byte for
#     byte (a binary upload, a path over 100 characters through a pax header,
#     wp-config.php), no cache, no link, no export directory; the dump imports
#     into an empty MariaDB with posts, a quoted and multi-line option, Unicode
#     and a BLOB with NUL bytes intact
#   - afterwards the old site holds no export and the code is used up
#   - refusals: no code, a wrong code (and the lockout after ten), plain HTTP
#     on both sides, a download name outside the manifest
#   - an interrupted export is resumed, not restarted
#   - wp-import.sh inspect reads the pulled archive
#
# Needs: WASP_TEST_WP, WASP_TEST_WPCLI, mariadbd, php with mysqli and zlib,
# curl, jq. Runs as root (wp-import.sh does).
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/         /' | head -25; }
echo ""
echo "Live site pull on real WordPress"
WPSRC="${WASP_TEST_WP:-}"; WPCLI="${WASP_TEST_WPCLI:-}"
if [ -z "$WPSRC" ] || [ ! -f "$WPSRC/wp-load.php" ] || [ -z "$WPCLI" ] || [ ! -f "$WPCLI" ] \
   || ! command -v mariadbd >/dev/null 2>&1 || ! php -m | grep -qi mysqli || ! command -v jq >/dev/null 2>&1 \
   || ! command -v curl >/dev/null 2>&1 || [ "$(id -u)" != 0 ]; then
  echo "  SKIPPED: set WASP_TEST_WP and WASP_TEST_WPCLI; needs root, mariadbd, php-mysqli, curl, jq"
  exit 0
fi
T=$(mktemp -d); PORT=$((22000 + RANDOM % 8000)); WEB=$((PORT + 1))
cleanup() { for p in ${DBPID:-} ${WSPID:-}; do kill "$p" 2>/dev/null; done; wait 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
mariadb-install-db --no-defaults --datadir="$T/db" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
mariadbd --no-defaults --datadir="$T/db" --socket="$T/m.sock" --port="$PORT" --bind-address=127.0.0.1 --user=root >"$T/m.log" 2>&1 &
DBPID=$!
for _ in $(seq 1 30); do mariadb --no-defaults -S "$T/m.sock" -u root -e 'SELECT 1' >/dev/null 2>&1 && break; sleep 1; done
M() { mariadb --no-defaults -S "$T/m.sock" -u root "$@"; }
M -e "CREATE DATABASE wp; CREATE DATABASE restored; CREATE USER 'wp'@'127.0.0.1' IDENTIFIED BY 'wp'; GRANT ALL ON wp.* TO 'wp'@'127.0.0.1';"
cp -a "$WPSRC" "$T/wp"; rm -f "$T/wp/wp-config.php"
W() { php "$WPCLI" --allow-root --path="$T/wp" "$@"; }
SITE="http://127.0.0.1:$WEB"
W config create --dbname=wp --dbuser=wp --dbpass=wp --dbhost="127.0.0.1:$PORT" --dbprefix=old_ --skip-check \
  --extra-php <<'PHP' >/dev/null 2>&1
define('WASP_TRANSFER_PART_BYTES', 300000);
define('WASP_TRANSFER_ROWS', 500);
PHP
W core install --url="$SITE" --title="Harbour Bakery" --admin_user=owner --admin_password="pw$RANDOM$RANDOM" \
  --admin_email=office@bakery.example --skip-email >/dev/null 2>&1 || { _f "WordPress did not install" "$(tail -5 "$T/m.log")"; exit 1; }

# ── the old site's content ──
W post create --post_title="Fresh bread daily" --post_content="Sourdough at seven. «Crème» & 'quotes' \"double\"" --post_status=publish >/dev/null
W option add wasp_test_quote "It's a \"test\"
second line \\ backslash; 日本語 ✓" >/dev/null
M wp -e "CREATE TABLE old_blobtest (id INT PRIMARY KEY, b LONGBLOB, t TEXT);
         INSERT INTO old_blobtest VALUES (1, 0x00FF27225C0A0D1A00, 'nul\\'s'), (2, NULL, NULL), (3, '', '');
         CREATE TABLE old_many (id INT AUTO_INCREMENT PRIMARY KEY, v VARCHAR(40));"
M wp -e "INSERT INTO old_many (v) SELECT CONCAT('row-', seq) FROM seq_1_to_1200;" 2>/dev/null \
  || { for i in $(seq 1 1200); do echo "INSERT INTO old_many (v) VALUES ('row-$i');"; done | M wp; }
UP="$T/wp/wp-content/uploads/2026/12"; mkdir -p "$UP"
head -c 700000 /dev/urandom > "$UP/storefront-photo.jpg"         # crosses two 300 KB parts
LONGD="$T/wp/wp-content/uploads/a-very-long-directory-name-for-the-pax-header-test/and-another-level-of-depth-here"
mkdir -p "$LONGD"; printf 'long path' > "$LONGD/with-a-file-name-that-is-long-too.txt"
mkdir -p "$T/wp/wp-content/cache/page"; echo cached > "$T/wp/wp-content/cache/page/index.html"
ln -s /etc/passwd "$T/wp/wp-content/uploads/passwd-link"
# The plugin, as an operator installs it: from the zip.
mkdir -p "$T/zipx"; (cd "$T/zipx" && unzip -q "$REPO/payload/lib/wasp-transfer.zip")
cmp -s "$T/zipx/wasp-transfer/wasp-transfer.php" "$REPO/payload/lib/wasp-transfer.php" \
  && _p "the zip an operator uploads holds this plugin" || _f "zip differs from payload/lib/wasp-transfer.php"
cp -a "$T/zipx/wasp-transfer" "$T/wp/wp-content/plugins/"
W plugin activate wasp-transfer >/dev/null 2>&1 && _p "the plugin activates on WordPress $(W core version)" || _f "activate failed" "$(W plugin activate wasp-transfer 2>&1)"
CODE=$(W eval 'echo wasp_transfer_new_code();')
case "$CODE" in wtx1.?????????????????????????????????????????*) _p "a code is created (wtx1. + 43 characters)" ;; *) _f "code" "$CODE" ;; esac
W option get wasp_transfer_code --format=json | jq -e --arg c "$CODE" '.hash != $c and (.hash|length) == 64' >/dev/null \
  && _p "only its SHA-256 is stored" || _f "the code itself is stored"

# A web host firewall in front of WordPress, as on shared hosting: ModSecurity's
# core rule 920180 refuses a POST without Content-Length with Apache's own 403
# page. With $T/fence-all present it refuses every POST, as a stricter host does.
cat > "$T/fence.php" <<PHP
<?php
\$post = (\$_SERVER['REQUEST_METHOD'] ?? '') === 'POST';
if (\$post && (!isset(\$_SERVER['CONTENT_LENGTH']) || \$_SERVER['CONTENT_LENGTH'] === '' || file_exists('$T/fence-all'))) {
	http_response_code(403);
	header('Content-Type: text/html; charset=iso-8859-1');
	echo "<!DOCTYPE HTML PUBLIC \"-//IETF//DTD HTML 2.0//EN\">\n<html><head>\n<title>403 Forbidden</title>\n</head><body>\n<h1>Forbidden</h1>\n</body></html>\n";
	return true;
}
return false;
PHP
php -S "127.0.0.1:$WEB" -t "$T/wp" "$T/fence.php" > "$T/web.log" 2>&1 &
WSPID=$!
for _ in $(seq 1 30); do curl -s -o /dev/null "$SITE/" && break; sleep 0.3; done
API="$SITE/?rest_route=/wasp-transfer/v1"
_api() { curl -s -o "$T/body" -w '%{http_code}' "$@"; }

# ── refusals ──
c=$(_api "$API/status"); { [ "$c" = 403 ] && jq -e '.code == "wasp_transfer_https"' "$T/body" >/dev/null; } \
  && _p "plain HTTP refused while not allowed (before the code is even checked)" || _f "http" "$c $(cat "$T/body")"
W option update wasp_transfer_allow_http 1 >/dev/null
c=$(_api "$API/status"); [ "$c" = 403 ] && jq -e '.code == "wasp_transfer_denied"' "$T/body" >/dev/null \
  && _p "no code: 403" || _f "no code" "$c $(cat "$T/body")"
c=$(_api -H "X-WASP-Transfer: wtx1.wrong" "$API/status"); [ "$c" = 403 ] && _p "a wrong code: 403" || _f "wrong code" "$c"
c=$(_api "$API/status&x_wasp_transfer=$CODE"); [ "$c" = 403 ] && _p "the code in the URL is not accepted" || _f "code in URL accepted" "$c"
c=$(_api -H "X-WASP-Transfer: $CODE" "$API/status")
[ "$c" = 200 ] && jq -e '.table_prefix == "old_" and .tables > 10' "$T/body" >/dev/null \
  && _p "the right code: the site's status (prefix old_, $(jq -r .tables "$T/body") tables)" || _f "status" "$c $(cat "$T/body")"

# ── VM side refuses plain http:// without saying so ──
IMP() { env WASP_IMPORT_INBOX="$T/inbox" WASP_IMPORT_STAGING="$T/staging" WASP_IMPORT_PULL="$T/pull" \
        WASP_TRANSFER_CODE="$CODE" WASP_TRANSFER_BUDGET=2 sh "$REPO/payload/bin/wp-import.sh" "$@"; }
out=$(IMP pull "$SITE" 2>&1); rc=$?
[ "$rc" != 0 ] && printf '%s' "$out" | grep -q 'readable' && _p "wp-import.sh refuses http:// unless --insecure-http" || _f "vm http" "$out"

# ── an interrupted export is resumed ──
c=$(_api -X POST -H "X-WASP-Transfer: $CODE" "$API/export/start")
[ "$c" = 403 ] && grep -q '<title>403 Forbidden' "$T/body" && _p "the host firewall in this test refuses a POST without Content-Length" || _f "fence" "$c $(head -c 200 "$T/body")"
F0=$(W option get wasp_transfer_code --format=json | jq -r .fails)
touch "$T/fence-all"
out=$(IMP pull "$SITE" --insecure-http 2>&1); rc=$?
rm -f "$T/fence-all"
[ "$rc" != 0 ] && printf '%s' "$out" | grep -q 'HTTP 403 from the web server, not WordPress (403 Forbidden)' \
  && printf '%s' "$out" | grep -q 'blocked the request before WordPress saw it' && printf '%s' "$out" | grep -q 'not used up' \
  && _p "a host firewall refusing the export is named as such, with what to ask the host" || _f "fence message" "$out"
[ "$(W option get wasp_transfer_code --format=json | jq -r .fails)" = "$F0" ] && [ -z "$(W option get wasp_transfer_job 2>/dev/null)" ] \
  && _p "...and the code is untouched: no failure counted, no export begun" || _f "code touched by fenced pull"
_api -X POST -d '' -H "X-WASP-Transfer: $CODE" "$API/export/start" >/dev/null
_api -X POST -d '' -H "X-WASP-Transfer: $CODE" "$API/export/step&budget=2" >/dev/null
JOBDIR=$(W option get wasp_transfer_job --format=json | jq -r .dir)
[ -d "$JOBDIR" ] && case "$JOBDIR" in "$T/wp/wp-content/wasp-transfer-"????????????????????????????????) true ;; *) false ;; esac \
  && _p "the export directory has a 128-bit random name in wp-content" || _f "job dir" "$JOBDIR"
[ -f "$JOBDIR/.htaccess" ] && grep -q 'Require all denied' "$JOBDIR/.htaccess" && [ -f "$JOBDIR/web.config" ] && [ -f "$JOBDIR/index.php" ] \
  && _p "...refused to the web (.htaccess, web.config, index.php)" || _f "job dir protection"

# ── the pull, kept on the old site for the checks after ──
out=$(IMP pull "$SITE" --insecure-http --keep-remote 2>&1); rc=$?
printf '%s\n' "$out" > "$T/pull1.log"
[ "$rc" = 0 ] && _p "wp-import.sh pull finishes" || _f "pull failed (rc $rc)" "$out"
printf '%s' "$out" | grep -q 'Resuming the export already on the old site' && _p "...resuming the export started before" || _f "not resumed" "$out"
printf '%s' "$out" | grep -q 'refused a POST without a body (a firewall rule). Sending one from now on' \
  && _p "...past the host firewall: its refusal noticed, the request sent again with a body" || _f "firewall fallback not said" "$out"
nparts=$(W option get wasp_transfer_job --format=json | jq '[.artifacts[] | select(.name|startswith("files.tar."))] | length')
[ "${nparts:-0}" -ge 3 ] && _p "the files archive came in ${nparts} parts, each SHA-256 checked" || _f "parts" "$nparts $out"
printf '%s' "$out" | grep -q 'link wp-content/uploads/passwd-link' && _p "a link is left out, and named" || _f "link not reported" "$out"
FF=$(ls "$T/inbox/"*-files.tar.gz 2>/dev/null | head -1); DF=$(ls "$T/inbox/"*-db.sql.gz 2>/dev/null | head -1)
[ -n "$FF" ] && [ -n "$DF" ] && _p "the pair lands in the inbox: $(basename "$FF"), $(basename "$DF")" || _f "no files in inbox" "$(ls -la "$T/inbox")"
[ "$(stat -c %a "$FF")" = 640 ] && _p "...mode 640" || _f "mode $(stat -c %a "$FF")"
[ ! -d "$T/pull/127.0.0.1" ] && _p "the working copies are removed" || _f "pull dir left"

mkdir -p "$T/x"; tar -xzf "$FF" -C "$T/x" 2>"$T/tar.err" && _p "the archive extracts with tar ($(tar -tzf "$FF" | wc -l) members)" || _f "tar" "$(cat "$T/tar.err")"
cmp -s "$UP/storefront-photo.jpg" "$T/x/wp-content/uploads/2026/12/storefront-photo.jpg" && _p "a binary upload is byte for byte the same" || _f "upload differs"
cmp -s "$LONGD/with-a-file-name-that-is-long-too.txt" "$T/x/${LONGD#$T/wp/}/with-a-file-name-that-is-long-too.txt" \
  && _p "a path over 100 characters survives (pax header)" || _f "long path"
cmp -s "$T/wp/wp-config.php" "$T/x/wp-config.php" && [ -f "$T/x/wp-includes/version.php" ] && _p "wp-config.php and core are there" || _f "core/config missing"
[ ! -e "$T/x/wp-content/cache" ] && [ ! -e "$T/x/wp-content/uploads/passwd-link" ] && ! ls "$T/x/wp-content" | grep -q wasp-transfer- \
  && _p "no cache, no link, no export directory in the archive" || _f "excluded items present" "$(ls "$T/x/wp-content")"
bb=$(command -v busybox || true)
if [ -n "$bb" ]; then
  mkdir -p "$T/bx"; "$bb" tar -xzf "$FF" -C "$T/bx" 2>"$T/btar.err" \
    && cmp -s "$LONGD/with-a-file-name-that-is-long-too.txt" "$T/bx/${LONGD#$T/wp/}/with-a-file-name-that-is-long-too.txt" \
    && _p "BusyBox tar (Alpine's) reads it too, long path included" || _f "busybox tar" "$(cat "$T/btar.err")"
fi

gzip -dc "$DF" | M restored 2>"$T/imp.err" && _p "the dump imports into an empty MariaDB" || _f "import" "$(head -5 "$T/imp.err")"
Q() { M -N restored -e "$1"; }
[ "$(Q "SELECT COUNT(*) FROM old_many")" = 1200 ] && _p "1,200 rows across three batches" || _f "rows $(Q 'SELECT COUNT(*) FROM old_many')"
[ "$(Q "SELECT post_content FROM old_posts WHERE post_title='Fresh bread daily'")" = "$(M -N wp -e "SELECT post_content FROM old_posts WHERE post_title='Fresh bread daily'")" ] \
  && _p "a post with Unicode and both quotes is the same" || _f "post differs"
[ "$(Q "SELECT HEX(option_value) FROM old_options WHERE option_name='wasp_test_quote'")" = "$(M -N wp -e "SELECT HEX(option_value) FROM old_options WHERE option_name='wasp_test_quote'")" ] \
  && _p "an option with quotes, a newline, a backslash and Unicode is the same" || _f "option differs"
[ "$(Q "SELECT CONCAT_WS('|', HEX(b), IFNULL(t,'N')) FROM old_blobtest ORDER BY id")" = "$(M -N wp -e "SELECT CONCAT_WS('|', HEX(b), IFNULL(t,'N')) FROM old_blobtest ORDER BY id")" ] \
  && _p "a BLOB with NUL and quote bytes, NULL and empty values are the same" || _f "blob differs" "$(Q 'SELECT HEX(b) FROM old_blobtest')"
[ "$(Q "SELECT COUNT(*) FROM information_schema.TABLES WHERE table_schema='restored'")" = "$(M -N -e "SELECT COUNT(*) FROM information_schema.TABLES WHERE table_schema='wp'")" ] \
  && _p "every table came across" || _f "table count"
gzip -dc "$DF" | head -4 | grep -q '^-- table_prefix: old_' && _p "the dump names its table prefix" || _f "prefix header"

# ── downloads only by manifest name ──
for bad in "../wp-config.php" "files.lst" ".htaccess" "manifest.json"; do
  c=$(_api -H "X-WASP-Transfer: $CODE" "$API/export/download&name=$bad")
  [ "$c" = 404 ] || { _f "download of '$bad' answered $c"; continue; }
done
[ "$c" = 404 ] && _p "a name outside the manifest is refused (../wp-config.php, files.lst, .htaccess)"
c=$(curl -s -o "$T/part" -w '%{http_code}' -H "X-WASP-Transfer: $CODE" -H 'Range: bytes=100-' "$API/export/download&name=database.sql.gz")
[ "$c" = 206 ] && [ "$(stat -c %s "$T/part")" = "$(( $(stat -c %s "$JOBDIR/database.sql.gz") - 100 ))" ] \
  && _p "a download resumes from a byte offset (206)" || _f "range" "$c"

# ── inspect reads the pulled archive ──
out=$(env WASP_IMPORT_INBOX="$T/inbox" WASP_IMPORT_STAGING="$T/staging" sh "$REPO/payload/bin/wp-import.sh" inspect "$FF" 2>&1)
printf '%s' "$out" | grep -qi 'wordpress' && ! printf '%s' "$out" | grep -q '✗' \
  && _p "wp-import.sh inspect reads the pulled archive without objection" || _f "inspect" "$out"

# ── the second pull finishes the transfer ──
rm -f "$T/inbox/"*
out=$(IMP pull "$SITE" --insecure-http --host-firewall 2>&1); rc=$?
[ "$rc" = 0 ] && printf '%s' "$out" | grep -q 'deleted its export; the code is used up' && _p "a pull without --keep-remote tells the old site to delete its export" || _f "finish" "$out"
printf '%s' "$out" | grep -q 'Sending one from now on' && _f "--host-firewall still met the refusal first" "$out" \
  || _p "--host-firewall sends the body from the first request"
[ ! -d "$JOBDIR" ] && [ -z "$(W option get wasp_transfer_job 2>/dev/null)" ] && [ -z "$(W option get wasp_transfer_code 2>/dev/null)" ] \
  && _p "...the export directory, the job and the code are gone" || _f "left on old site" "$(ls -d "$JOBDIR" 2>&1)"
c=$(_api -H "X-WASP-Transfer: $CODE" "$API/status"); [ "$c" = 403 ] && jq -e '.code == "wasp_transfer_no_code"' "$T/body" >/dev/null \
  && _p "the used code no longer opens anything" || _f "code still works" "$c"

# ── lockout after ten wrong codes ──
CODE2=$(W eval 'echo wasp_transfer_new_code();')
for i in $(seq 1 10); do _api -H "X-WASP-Transfer: wtx1.nope$i" "$API/status" >/dev/null; done
c=$(_api -H "X-WASP-Transfer: $CODE2" "$API/status"); [ "$c" = 403 ] && jq -e '.code == "wasp_transfer_locked"' "$T/body" >/dev/null \
  && _p "after ten wrong codes even the right one is locked out" || _f "lockout" "$c $(cat "$T/body")"
W plugin deactivate wasp-transfer >/dev/null 2>&1
[ -z "$(W option get wasp_transfer_code 2>/dev/null)" ] && _p "deactivating the plugin removes the code" || _f "code kept after deactivate"
grep -iE 'PHP (Warning|Notice|Deprecated|Fatal)' "$T/web.log" | grep -q wasp-transfer && _f "PHP raised in the plugin" "$(grep -i wasp-transfer "$T/web.log" | head -5)" \
  || _p "no PHP warning, notice or deprecation from the plugin"
echo ""
echo "  transfer: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
