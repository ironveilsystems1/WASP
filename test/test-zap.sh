#!/usr/bin/env bash
# =============================================================================
# test-zap.sh — a new WASP site, looked at by ZAP (10.87)
# =============================================================================
# ZAP (zaproxy.org, Apache 2.0) is the scanner clients and auditors point at a
# site. This installs WordPress as a new VM does, with WASP's theme and contact
# form, behind an Apache with WASP's own header file, and has ZAP walk it. The
# PASSIVE scan only: it reads what the site sends and attacks nothing.
#   - High, or a Medium that test/zap-accepted.txt has no reason for: fails
#   - the rest is listed
#   - it is proven that ZAP walked the site, and that a missing header is noticed
# Half a gigabyte of memory, under a minute. An active scan (attacks) belongs on
# a test VM, never here and never on a client's site.
# Needs WASP_TEST_ZAP (an unpacked ZAP), WASP_TEST_WP, WASP_TEST_WPCLI, java 17,
# apache2, mariadbd, php with mysqli, curl. Root.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo ""; echo "A new site, looked at by ZAP"
T=$(mktemp -d); V="$REPO/test/zap-verdict.py"; A="$REPO/test/zap-accepted.txt"

# The judge first, without ZAP.
_r() { printf '{"site":[{"alerts":[%s]}]}' "$1" > "$T/r.json"; python3 "$V" "$T/r.json" "$A" >/dev/null; echo $?; }
_al() { printf '{"alertRef":"%s","pluginid":"1","riskcode":"%s","riskdesc":"x (y)","alert":"a","count":"1","instances":[]}' "$1" "$2"; }
[ "$(_r "$(_al 10202 2),$(_al 10055-5 2),$(_al 99 1)")" = 0 ] && _p "what is known and explained passes" || _f "judge: known"
[ "$(_r "$(_al 10202 2),$(_al 10038-1 2)")" = 1 ] && _p "a Medium nobody explained fails" || _f "judge: medium"
_ai() { _al "$1" 2 | sed "s/\"instances\":\[\]/\"instances\":[{\"otherinfo\":\"The directive(s): $2 do not fallback to default-src.\"}]/"; }
[ "$(_r "$(_ai 10055-13 form-action)")$(_r "$(_ai 10055-13 'form-action, base-uri')")" = 01 ] && _p "an explained rule covers only what it was explained for" || _f "judge: directives"
[ "$(_r "$(_al 10202 3)")" = 1 ] && _p "a High fails, explained or not" || _f "judge: high"
[ "$(_r "")" = 1 ] && _p "an empty report fails: nothing was looked at" || _f "judge: empty"

ZAP="${WASP_TEST_ZAP:-}"; WPSRC="${WASP_TEST_WP:-}"; WPCLI="${WASP_TEST_WPCLI:-}"; JAR=$(ls "$ZAP"/zap-*.jar 2>/dev/null | head -1)
if [ "$(id -u)" != 0 ] || [ -z "$JAR" ] || [ ! -f "$WPSRC/wp-load.php" ] || [ ! -f "$WPCLI" ] || ! command -v java >/dev/null 2>&1 \
   || ! command -v apache2 >/dev/null 2>&1 || ! command -v mariadbd >/dev/null 2>&1 || ! php -m | grep -qi mysqli; then
  echo "  SKIPPED (the rest): set WASP_TEST_ZAP, WASP_TEST_WP and WASP_TEST_WPCLI; needs root, java, apache2, mariadbd and php-mysqli"
  rm -rf "$T"; [ "$FAIL" = 0 ]; exit
fi
DBP=$((22000 + RANDOM % 8000)); PHPP=$((31000 + RANDOM % 8000)); WEB=$((41000 + RANDOM % 8000)); U="http://127.0.0.1:$WEB"
cleanup() { [ -s "$T/a.pid" ] && kill "$(cat "$T/a.pid")" 2>/dev/null; [ -n "${WEBPID:-}" ] && kill "$WEBPID" 2>/dev/null; [ -n "${DBPID:-}" ] && kill "$DBPID" 2>/dev/null; wait 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
mariadb-install-db --no-defaults --datadir="$T/db" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
mariadbd --no-defaults --datadir="$T/db" --socket="$T/m.sock" --port="$DBP" --bind-address=127.0.0.1 --user=root >"$T/m.log" 2>&1 &
DBPID=$!
for _ in $(seq 1 30); do mariadb --no-defaults -S "$T/m.sock" -u root -e 'SELECT 1' >/dev/null 2>&1 && break; sleep 1; done
mariadb --no-defaults -S "$T/m.sock" -u root -e "CREATE DATABASE wp; CREATE USER 'wp'@'127.0.0.1' IDENTIFIED BY 'wp'; GRANT ALL ON wp.* TO 'wp'@'127.0.0.1';"
cp -a "$WPSRC" "$T/wp"; rm -rf "$T/wp/.git" "$T/wp/wp-config.php"; D="$T/wp/wp-content"; rm -rf "${D:?}"/themes/*/
mkdir -p "$D/mu-plugins"; cp -a "$REPO/payload/themes/wasp-starter" "$D/themes/"; cp "$REPO"/payload/mu-plugins/{05-wasp-contact,10-wasp-site,13-wasp-starter}.php "$D/mu-plugins/"
printf "<?php\nadd_filter('pre_wp_mail', '__return_true');\nadd_filter('pre_http_request', function () { return new WP_Error('off', 'no network in this test'); });\n" > "$D/mu-plugins/zz-off.php"
W() { php -d error_log=/dev/null -d display_errors=stderr "$WPCLI" --allow-root --path="$T/wp" "$@" 2>/dev/null </dev/null; }
W config create --dbname=wp --dbuser=wp --dbpass=wp --dbhost="127.0.0.1:$DBP" --skip-check >/dev/null
W core install --url="$U" --title="Our firm" --admin_user=owner --admin_password="pw$RANDOM$RANDOM" --admin_email=owner@shop.example --skip-email >/dev/null \
  || { _f "WordPress did not install" "$(tail -5 "$T/m.log")"; exit 1; }
W rewrite structure '/%postname%/' >/dev/null
# A whole design too, and a link to it, so ZAP walks more than the welcome page.
W eval '$d = get_post(get_option("page_on_front")); $g = WP_Block_Patterns_Registry::get_instance(); $p = $g->get_registered("wasp-starter/page-accountant"); $p["content"] .= $g->get_registered("wasp-starter/page-accountant-contact")["content"]; $n = wp_insert_post(array("post_type"=>"page","post_status"=>"publish","post_title"=>"Design","post_name"=>"design","post_content"=>wp_slash($p["content"]))); wp_update_post(wp_slash(array("ID"=>$d->ID,"post_content"=>$d->post_content . "<!-- wp:paragraph --><p><a href=\"/design/\">Design</a></p><!-- /wp:paragraph -->")));' >/dev/null
# expose_php as security.ini has it on a VM.
(cd "$T/wp" && exec php -d expose_php=0 -d error_log="$T/php.log" -S "127.0.0.1:$PHPP" >/dev/null 2>&1) & WEBPID=$!
# WASP's own header file; the PHP switches in it are for mod_php, which is not here.
grep -vE '^[[:space:]]*php_(admin_)?(flag|value)' "$REPO/payload/apache-conf/wp-security-fallback.conf" > "$T/wasp.conf"
M=/usr/lib/apache2/modules
{ printf 'ServerRoot %s\nPidFile %s/a.pid\nListen 127.0.0.1:%s\nServerName 127.0.0.1\nErrorLog %s/a.err\nUser www-data\nGroup www-data\n' "$T" "$T" "$WEB" "$T"
  for m in mpm_prefork authz_core headers setenvif rewrite mime dir alias proxy proxy_http; do printf 'LoadModule %s_module %s/mod_%s.so\n' "$m" "$M" "$m"; done
  printf 'TypesConfig /etc/mime.types\nLogFormat "%%r %%>s" c\nCustomLog %s/a.log c\nInclude %s/wasp.conf\nProxyPreserveHost On\nProxyPass / http://127.0.0.1:%s/\n' "$T" "$T" "$PHPP"; } > "$T/a.conf"
chmod 755 "$T"
apache2 -f "$T/a.conf" 2>"$T/a.start" || { _f "Apache did not start with WASP's file" "$(cat "$T/a.start" "$T/a.err" 2>/dev/null | tail -3)"; exit 1; }
# Until a page comes, not until Apache answers: while PHP behind it is still
# starting, Apache answers 503, and curl without -f calls that an answer.
for _ in $(seq 1 60); do curl -sf --noproxy '*' -o /dev/null "$U/design/" && break; sleep 0.5; done
[ "$(curl -s --noproxy '*' -o /dev/null -w '%{http_code}' "$U/design/")" = 200 ] && _p "the site is up behind WASP's Apache rules" || _f "the design page does not answer" "$(tail -3 "$T/a.log" "$T/php.log" 2>/dev/null)"

_zap() {  # name
  cat > "$T/$1.yaml" <<YAML
env:
  contexts: [{name: wasp, urls: ["$U/"]}]
  parameters: {failOnError: true, progressToStdout: true}
jobs:
  - {type: passiveScan-config, parameters: {maxAlertsPerRule: 10}}
  - {type: spider, parameters: {maxDuration: 2, url: "$U/"}}
  - {type: passiveScan-wait, parameters: {maxDuration: 5}}
  - {type: report, parameters: {template: traditional-json, reportDir: "$T", reportFile: "$1.json"}}
YAML
  # -silent: ZAP asks nobody for updates, so a run depends on the pinned version only.
  (cd "$ZAP" && env -u JAVA_TOOL_OPTIONS timeout 600 java -Xmx512m -jar "$JAR" -cmd -silent -dir "$T/home" -autorun "$T/$1.yaml") > "$T/$1.out" 2>&1
  [ -s "$T/$1.json" ]
}
: > "$T/a.log"
if _zap site; then
  _n=$(grep -c . "$T/a.log")
  grep -q 'GET /design/ .* 200' "$T/a.log" && grep -q 'wp-login.php' "$T/a.log" && _p "ZAP walked it: the pages and the login ($_n requests)" || _f "ZAP did not walk the site" "$_n requests"
  if python3 "$V" "$T/site.json" "$A" > "$T/verdict"; then _p "nothing High, and no Medium without a reason"; else _f "ZAP found something new" "see below"; fi
  sed 's/^/      /' "$T/verdict"
  # The scan itself is proven: without the header it must say so.
  sed -i '/Content-Security-Policy/d' "$T/wasp.conf"; apache2 -f "$T/a.conf" -k graceful 2>/dev/null; sleep 2
  _zap bare && ! python3 "$V" "$T/bare.json" "$A" > "$T/verdict2" && grep -q '^BAD .*10038' "$T/verdict2" && _p "with the security header taken away, the same scan fails" || _f "a missing header was not noticed" "$(cat "$T/verdict2" 2>/dev/null | head -5)"
else _f "ZAP made no report" "$(tail -5 "$T/site.out")"; fi
echo ""; echo "  $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
