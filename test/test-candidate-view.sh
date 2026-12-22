#!/usr/bin/env bash
# =============================================================================
# test-candidate-view.sh — real WordPress on the candidate's filtered view (10.57)
# =============================================================================
# _cand_views is cut out of update.sh and run against a real MariaDB holding a
# real WordPress. The same WordPress then serves its pages through the views
# with a SELECT-only account, as the update candidate does, and that account is
# used to look for what it must not find.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo "The update candidate's filtered view, on real WordPress"
WPSRC="${WASP_TEST_WP:-}"; WPCLI="${WASP_TEST_WPCLI:-}"
if [ -z "$WPSRC" ] || [ -z "$WPCLI" ] || ! command -v mariadbd >/dev/null 2>&1 || ! php -m | grep -qi mysqli || [ "$(id -u)" != 0 ]; then
  echo "  SKIPPED: set WASP_TEST_WP and WASP_TEST_WPCLI; needs root, mariadbd, php-mysqli, curl"; exit 0
fi
T=$(mktemp -d); PORT=$((22000 + RANDOM % 8000)); WEB=$((PORT + 1))
cleanup() { for p in ${DBPID:-} ${WSPID:-}; do kill "$p" 2>/dev/null; done; wait 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
mariadb-install-db --no-defaults --datadir="$T/db" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
mariadbd --no-defaults --datadir="$T/db" --socket="$T/m.sock" --port="$PORT" --bind-address=127.0.0.1 --user=root >"$T/m.log" 2>&1 &
DBPID=$!
R() { mariadb --no-defaults -S "$T/m.sock" -u root -N -B "$@"; }
for _ in $(seq 1 30); do R -e 'SELECT 1' >/dev/null 2>&1 && break; sleep 1; done
R -e "CREATE DATABASE wp; CREATE USER 'wp'@'127.0.0.1' IDENTIFIED BY 'wp'; GRANT ALL ON wp.* TO 'wp'@'127.0.0.1';"
cp -a "$WPSRC" "$T/wp"; rm -f "$T/wp/wp-config.php"; SITE="http://127.0.0.1:$WEB"
W() { php "$WPCLI" --allow-root --path="$T/wp" "$@"; }
W config create --dbname=wp --dbuser=wp --dbpass=wp --dbprefix=wx7_ --dbhost="127.0.0.1:$PORT" --skip-check >/dev/null 2>&1
W core install --url="$SITE" --title="Corner Bakery" --admin_user=owner --admin_password=correct-horse --admin_email=office@bakery.example --skip-email >/dev/null 2>&1 \
  || { _f "WordPress did not install" "$(tail -5 "$T/m.log")"; exit 1; }
ID=$(W post create --post_title="Fresh bread daily" --post_content="Sourdough at seven." --post_status=publish --post_author=1 --porcelain)
W comment create --comment_post_ID="$ID" --comment_content="Best croissants" --comment_author=Sam --comment_author_email=sam@visitor.example --comment_author_IP=192.0.2.44 --comment_approved=1 >/dev/null 2>&1
W option add my_plugin_api_key SENTINEL-KEY >/dev/null; W option add shop_colour green >/dev/null
W user meta add 1 billing_phone SENTINEL-PHONE >/dev/null; W user session list 1 >/dev/null 2>&1
R wp -e "CREATE TABLE wx7_gf_entry_meta (id int PRIMARY KEY, v text); INSERT INTO wx7_gf_entry_meta VALUES (1,'SENTINEL-FORM');
         CREATE TABLE wx7_2_posts LIKE wx7_posts; CREATE TABLE other_app (x text); INSERT INTO other_app VALUES ('SENTINEL-OTHER');"
awk '/^_cand_views\(\) \{/{f=1} f{print} f&&/^}/{exit}' "$REPO/payload/bin/update.sh" > "$T/fn.sh"
grep -q 'CV_SQL' "$T/fn.sh" || _f "could not cut _cand_views out of update.sh"
for SH in sh "${BUSYBOX:+$BUSYBOX sh}"; do
  [ -n "$SH" ] || continue; L=${SH##*/}
  R -e "DROP DATABASE IF EXISTS wp_cand_77"
  { printf '_db_root() { mariadb --no-defaults -S "%s" -u root -N -B; }\n' "$T/m.sock"; cat "$T/fn.sh"; echo '_cand_views wp wp_cand_77 wx7_'; } > "$T/go.sh"
  $SH "$T/go.sh" >"$T/o" 2>&1; rc=$?
  n=$(R -e "SELECT COUNT(*) FROM information_schema.views WHERE table_schema='wp_cand_77'")
  t=$(R -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='wp' AND table_name LIKE 'wx7%'")
  [ "$rc" = 0 ] && [ "$n" = "$t" ] && [ "$n" -gt 12 ] && _p "$L: every table of the site has its view ($n)" || _f "$L: views" "rc=$rc $n of $t $(cat "$T/o")"
done
R -e "CREATE USER 'cand'@'127.0.0.1' IDENTIFIED BY 'c'; GRANT SELECT ON \`wp\\_cand\\_77\`.* TO 'cand'@'127.0.0.1';"
C() { mariadb --no-defaults -h 127.0.0.1 -P "$PORT" -u cand -pc -N -B "$@" 2>&1; }
C -e "SELECT 1 FROM wp.wx7_options LIMIT 1" | grep -qi denied && _p "the account is refused the live tables" || _f "live tables"
C wp_cand_77 -e "DELETE FROM wx7_posts WHERE 1=0" | grep -qi denied && _p "...and any write to the views" || _f "write"
all=$(for v in $(C wp_cand_77 -e "SHOW TABLES"); do C wp_cand_77 -e "SELECT * FROM \`$v\`"; done)
bad=""; for s in SENTINEL-KEY SENTINEL-PHONE SENTINEL-FORM SENTINEL-OTHER sam@visitor.example '\$wp\$' '\$P\$'; do printf '%s' "$all" | grep -q -- "$s" && bad="$bad $s"; done
[ -z "$bad" ] && _p "no password hash, API key, form entry, phone, visitor e-mail or other application's table in anything it can read" || _f "readable" "$bad"
printf '%s' "$all" | grep -q 'shop_colour' && printf '%s' "$all" | grep -q 'Sourdough at seven' && _p "ordinary options and content are there" || _f "content"
# The same WordPress, now as the candidate.
W config set DB_NAME wp_cand_77 >/dev/null 2>&1; W config set DB_USER cand >/dev/null 2>&1; W config set DB_PASSWORD c >/dev/null 2>&1
php -S "127.0.0.1:$WEB" -t "$T/wp" > "$T/web.log" 2>&1 & WSPID=$!
for _ in $(seq 1 30); do curl -s -o /dev/null "$SITE/" && break; sleep 0.3; done
c=$(curl -s -o "$T/b" -w '%{http_code}' "$SITE/"); [ "$c" = 200 ] && grep -q 'Fresh bread daily' "$T/b" && _p "the front page is served through the views" || _f "front page" "$c $(head -c 300 "$T/b")"
c=$(curl -s -o "$T/b" -w '%{http_code}' "$SITE/?p=$ID" -L); [ "$c" = 200 ] && grep -q 'Sourdough at seven' "$T/b" && grep -q 'Best croissants' "$T/b" && _p "a post with its comment is served" || _f "post" "$c"
c=$(curl -s -o "$T/b" -w '%{http_code}' "$SITE/wp-login.php"); [ "$c" = 200 ] && grep -q 'user_pass' "$T/b" && _p "the login page is served" || _f "login page" "$c"
curl -s "$SITE/" "$SITE/?p=$ID" | grep -qiE 'fatal error|critical error' && _f "PHP error" || _p "no PHP error on them"
R -e "SELECT COUNT(*) FROM wp.wx7_users WHERE user_pass LIKE '\$%'" | grep -qx 1 && _p "the live table is untouched" || _f "live hash"
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"; [ "$FAIL" = 0 ]
