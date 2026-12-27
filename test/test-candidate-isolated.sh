#!/usr/bin/env bash
# =============================================================================
# test-candidate-isolated.sh — update.sh wp --isolated and --rehearse (10.74)
# =============================================================================
# The real update.sh, in a private mount namespace, against a real WordPress with
# real content, a real MariaDB as production's and a second real one as the
# throwaway. The site's schema version is set back, so the upgrade has work to do.
# podman is stood in: `run` starts the MariaDB or PHP's web server on the mounts
# it is given (bind mounts, in the namespace), `exec` runs the command here.
# Not shown here: podman's own network isolation. The proof from inside the
# candidate is, by making an address reachable that must not be.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo "The isolated update candidate, on real WordPress"
WPSRC="${WASP_TEST_WP:-}"; WPCLI="${WASP_TEST_WPCLI:-}"
if [ -z "$WPSRC" ] || [ -z "$WPCLI" ] || ! command -v mariadbd >/dev/null 2>&1 || ! php -m | grep -qi mysqli || [ "$(id -u)" != 0 ] || ! unshare -m true 2>/dev/null; then
  echo "  SKIPPED: set WASP_TEST_WP and WASP_TEST_WPCLI; needs root, unshare, mariadbd, php-mysqli"; exit 0
fi
# A network of its own: the machine's way out must not decide what the proof says.
if [ -z "${WASP_ISO_NS:-}" ] && unshare -n true 2>/dev/null; then WASP_ISO_NS=1 exec unshare -n bash -c 'ip link set lo up 2>/dev/null || ifconfig lo up; exec bash "$0"' "$(readlink -f "$0")"; fi
T=$(mktemp -d -p /var/tmp wasp-iso.XXXXXX); PORT=$((24000 + RANDOM % 3000)); ISOP=$((PORT + 3000)); WEB=$((PORT + 6000))
S="$T/s"; UL="$T/ulb"; mkdir -p "$S/c" "$UL"
cleanup() { pkill -f "$T/" 2>/dev/null; sleep 0.5; pkill -9 -f "$T/" 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
ROOTPW=rootpw-prod; PRODPW=prodpw-not-real-1
mariadb-install-db --no-defaults --datadir="$T/db" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
mariadbd --no-defaults --datadir="$T/db" --socket="$T/m.sock" --port="$PORT" --bind-address=127.0.0.1 --user=root >"$T/m.log" 2>&1 &
R() { mariadb --no-defaults -S "$T/m.sock" -u root -p"$ROOTPW" -N -B "$@" 2>/dev/null; }
for _ in $(seq 1 40); do mariadb --no-defaults -S "$T/m.sock" -u root -e 'SELECT 1' >/dev/null 2>&1 && break; sleep 0.5; done
mariadb --no-defaults -S "$T/m.sock" -u root -e "DELETE FROM mysql.global_priv WHERE User=''; FLUSH PRIVILEGES; CREATE DATABASE wordpress; CREATE USER 'wpdb'@'%' IDENTIFIED BY '$PRODPW'; GRANT ALL ON wordpress.* TO 'wpdb'@'%'; ALTER USER 'root'@'localhost' IDENTIFIED BY '$ROOTPW';"

H="$T/home/wpuser/wp"; mkdir -p "$H/htaccess" "$H/html" "$T/etc" "$T/run/lock" "$T/varlog" "$T/varcache" "$T/tmp"; chmod 1777 "$T/tmp"
cp -a "$WPSRC/." "$H/html/"; cp -a "$WPSRC" "$T/image-core"; WPSRC="$T/image-core"; rm -f "$H/html/wp-config.php"; : > "$H/htaccess/.htaccess"
cat > "$H/html/wp-config.php" <<'CFG'
<?php
// define('AUTH_KEY', 'in a comment');
if (!function_exists('getenv_docker')) { function getenv_docker($e, $d) { $v = getenv($e); return $v === false || $v === '' ? $d : $v; } }
define( 'DB_NAME', getenv_docker('WORDPRESS_DB_NAME', 'wordpress') );
define( 'DB_USER', getenv_docker('WORDPRESS_DB_USER', 'example username') );
define( 'DB_PASSWORD', getenv_docker('WORDPRESS_DB_PASSWORD', 'example password') );
define( 'DB_HOST', getenv_docker('WORDPRESS_DB_HOST', 'mysql') );
define( 'DB_CHARSET', 'utf8mb4' ); define( 'DB_COLLATE', '' );
define( 'AUTH_KEY',         getenv_docker('WORDPRESS_AUTH_KEY',         'SENTINEL-SALT-1') ); define('NONCE_SALT', 'SENTINEL-SALT-2');
define(	"ACME_LICENSE_KEY" , implode('', ['SENTINEL', '-LICENCE']) );
define( 'WP_MEMORY_LIMIT', '128M' );
$table_prefix = getenv_docker('WORDPRESS_TABLE_PREFIX', 'wp_');
if (!defined('ABSPATH')) define('ABSPATH', __DIR__ . '/');
require_once ABSPATH . 'wp-settings.php';
CFG
W() { WORDPRESS_DB_NAME=wordpress WORDPRESS_DB_USER=wpdb WORDPRESS_DB_PASSWORD=$PRODPW WORDPRESS_DB_HOST="127.0.0.1:$PORT" WORDPRESS_TABLE_PREFIX=wx7_ php "$WPCLI" --allow-root --path="$H/html" "$@" 2>/dev/null; }
W core install --url="http://shop.example" --title="Corner Bakery" --admin_user=owner --admin_password=correct-horse --admin_email=office@bakery.example --skip-email >/dev/null || { _f "WordPress did not install" "$(tail -3 "$T/m.log")"; exit 1; }
ID=$(W post create --post_title="Fresh bread daily" --post_content="Sourdough at seven." --post_status=publish --porcelain)
W comment create --comment_post_ID="$ID" --comment_content="Best" --comment_author=Sam --comment_author_email=sam@visitor.example --comment_approved=1 >/dev/null
W option add my_plugin_api_key SENTINEL-KEY >/dev/null; W option add shop_colour green >/dev/null
R wordpress -e "CREATE TABLE wx7_gf_entry (id int PRIMARY KEY, v text); INSERT INTO wx7_gf_entry VALUES (1,'SENTINEL-FORM'); CREATE TABLE other_app (x text); INSERT INTO other_app VALUES ('SENTINEL-OTHER'); CREATE TABLE wx7_calc (a int, b int AS (a * 2) STORED); INSERT INTO wx7_calc (a) VALUES (21);"
WANT=$(php -r 'include $argv[1]; echo $wp_db_version;' "$WPSRC/wp-includes/version.php"); OLD=57155
old_schema() { R wordpress -e "UPDATE wx7_options SET option_value='$OLD' WHERE option_name='db_version'; ALTER TABLE wx7_comments DROP INDEX comment_author_email" ; }
old_schema; BEFORE=$(R wordpress -e "CHECKSUM TABLE wx7_options, wx7_posts, wx7_users, wx7_comments, wx7_gf_entry" | md5sum)

cp -a /etc/. "$T/etc/" 2>/dev/null; rm -rf "$T/etc/mysql" "$T/etc/my.cnf"   # its socket would win over MYSQL_UNIX_PORT
mkdir -p "$T/etc/wordpress" "$T/etc/wp-install"
printf 'WORDPRESS_DB_HOST=mariadb:3306\nWORDPRESS_DB_USER=wpdb\nWORDPRESS_DB_PASSWORD=%s\nWORDPRESS_DB_NAME=wordpress\nWORDPRESS_TABLE_PREFIX=wx7_\nWORDPRESS_NONCE_KEY=SENTINEL-ENVKEY\n' "$PRODPW" > "$T/etc/wordpress/wp.env"
printf 'WP_TAG="7.2-php8.5-apache"\nWP_DIGEST="sha256:%s"\nTRIVY_VER="0.77.0"\n' "$(printf 'docker.io/library/wordpress:7.2-php8.5-apache' | sha256sum | cut -c1-64)" > "$T/etc/wp-install/pinned.env"
printf 'WP_DOMAIN=shop.example\n' > "$T/etc/wp-install/vars.sh"
cp "$REPO/payload/bin/wp-health-check.sh" "$REPO/payload/bin/wasp-wp-run.sh" "$UL/"
printf '#!/bin/sh\ncase "$1" in --version) echo "Version: 0.77.0" ;; esac\nexit 0\n' > "$UL/trivy"; printf '#!/bin/sh\necho "$*" >> "%s/events"\n' "$S" > "$UL/wasp-event.sh"
printf '#!/bin/sh\ncase "$*" in *--version*) echo "skopeo version 1.20.1"; exit 0 ;; esac\nfor a in "$@"; do case "$a" in docker://*) t=${a#docker://} ;; esac; done\nprintf "sha256:%%s\\n" "$(printf %%s "$t" | sha256sum | cut -c1-64)"\n' > "$UL/skopeo"
{ printf '#!/bin/bash\nT="%s" S="%s" PORT=%s ISOP=%s WEB=%s ROOTPW=%s WPSRC="%s"\n' "$T" "$S" "$PORT" "$ISOP" "$WEB" "$ROOTPW" "$WPSRC"; cat <<'STUB'
echo "podman $*" >> "$S/log"; C="$S/c"; CR="$S/cr"
case "$1" in
  container) [ -d "$C/$3" ]; exit ;;
  image|pull|logs) exit 0 ;;
  ps) want=""; for a in "$@"; do case "$a" in name=*) want=$(printf %s "${a#name=}" | tr -d '^$') ;; esac; done
      for d in "$C"/*/; do n=$(basename "$d"); [ -z "$want" ] || [ "$n" = "$want" ] || continue; echo "$n"; done; exit 0 ;;
  inspect) shift; fmt=""; while [ $# -gt 0 ]; do case "$1" in --format|-f) fmt=$2; shift 2 ;; *) o=$1; shift ;; esac; done
      case "$fmt" in *Config.Image*) cat "$C/$o/image" ;; *RepoDigests*) echo "$o" ;;
        *IPAddress*) if [ "$o" = mariadb ]; then cat "$S/prod_ip" 2>/dev/null || echo 192.0.2.1; else echo 127.0.0.1; fi ;; esac; exit ;;
  rm) for n in "$@"; do [ -d "$C/$n" ] || continue; [ -f "$S/rm_fails" ] && [ "$n" = wordpress-candidate-db ] && exit 1
        [ -f "$C/$n/pid" ] && kill "$(cat "$C/$n/pid")" 2>/dev/null && sleep 1; [ "$n" = wordpress-candidate ] && umount -R -l "$CR" 2>/dev/null; rm -rf "${C:?}/$n"; done; exit 0 ;;
  network) exit 0 ;;
  rename|stop|start) echo "$1" >> "$S/touched-production"; exit 1 ;;
  run) shift; name=""; img=""; envf=""; e=(); v=(); post=()
    while [ $# -gt 0 ]; do case "$1" in
      --name) name=$2; shift 2 ;; --env-file) envf=$2; shift 2 ;; -e) e+=("$2"); shift 2 ;; -v) v+=("$2"); shift 2 ;;
      -p|--restart|--cap-add|--cap-drop|--security-opt|--pids-limit|--tmpfs|--network|--add-host|--entrypoint) shift 2 ;;
      -*) shift ;; *) if [ -z "$img" ]; then img=$1; else post+=("$1"); fi; shift ;; esac; done
    if [ -z "$name" ]; then [ -f "$S/no_core" ] && exit 1; cd "$WPSRC" && exec tar cf - .; fi
    mkdir -p "$C/$name"; echo "$img" > "$C/$name/image"; { cat "$envf"; printf '%s\n' "${e[@]}"; } > "$C/$name/env"
    if [ "$name" = wordpress-candidate-db ]; then
      d=${v[0]%%:*}; pw=$(sed -n 's/^MARIADB_ROOT_PASSWORD=//p' "$envf"); echo "$pw" > "$C/$name/pw"
      mariadb-install-db --no-defaults --datadir="$d" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
      printf "DELETE FROM mysql.global_priv WHERE User='';\nFLUSH PRIVILEGES;\nALTER USER 'root'@'localhost' IDENTIFIED BY '%s';\n" "$pw" > "$S/init.sql"
      mariadbd --no-defaults --datadir="$d" --socket="$S/iso.sock" --port="$ISOP" --bind-address=127.0.0.1 --user=root --init-file="$S/init.sql" "${post[@]}" >"$S/iso.log" 2>&1 & echo $! > "$C/$name/pid"
    else
      mkdir -p "$CR"
      for m in "${v[@]}"; do src=${m%%:*}; dst=${m#*:}; dst=${dst%:ro}; case "$dst" in /var/www/html*) mount --bind "$src" "$CR${dst#/var/www/html}" || exit 125 ;; esac; done
      ( set -a; while IFS= read -r l; do case "$l" in [A-Z_]*=*) export "$l" ;; esac; done < "$C/$name/env"; export WORDPRESS_DB_HOST="127.0.0.1:$ISOP"
        exec php -S "127.0.0.1:$WEB" -t "$CR" "$T/router.php" ) >"$S/web.log" 2>&1 & echo $! > "$C/$name/pid"; sleep 1
      cp "$C/$name/env" "$S/cand.env"; cp "$CR/wp-config.php" "$S/cand.cfg"
    fi; exit 0 ;;
  exec) shift; inp=0; x=()
    while [ $# -gt 0 ]; do case "$1" in -i) inp=1; shift ;; --user) shift 2 ;; -e) x+=("$2"); shift 2 ;; *) break ;; esac; done; n=$1; shift
    [ "$inp" = 1 ] || exec < /dev/null
    case "$n" in
      mariadb) [ "$1" = sh ] || exit 1; [ -f "$S/dump_dies" ] && case "$*" in *mariadb-dump*) mariadb-dump --no-defaults -S "$T/m.sock" -u root -p"$ROOTPW" wordpress wx7_posts; exit 2 ;; esac
        MARIADB_ROOT_PASSWORD=$ROOTPW MYSQL_UNIX_PORT="$T/m.sock" exec "$@" ;;
      wordpress-candidate-db) if [ "$1" = mariadb-admin ]; then shift; exec mariadb-admin -P "$ISOP" "$@"; fi
        if [ -f "$S/kill_now" ] && [ ! -f "$S/killed" ]; then : > "$S/killed"; kill -9 "$(cat /run/lock/wordpress-update.lock/pid)"; fi
        MARIADB_ROOT_PASSWORD=$(cat "$C/$n/pw") MYSQL_UNIX_PORT="$S/iso.sock" exec "$@" ;;
      wordpress) exec "$@" ;;
      wordpress-candidate) [ -d "$C/$n" ] || exit 125
        [ "$1" = getent ] && exit 0
        [ -f "$S/front_dead" ] && case "$*" in *file_get_contents*) echo 500; exit 0 ;; esac
        a=(); for y in "$@"; do y=${y//http:\/\/127.0.0.1:80\//http://127.0.0.1:$WEB/}; y=${y//\/var\/www\/html/$CR}; y=${y//mysqli_connect(\"mariadb\"/mysqli_connect(\"127.0.0.1\"}; a+=("$y"); done
        while IFS= read -r l; do case "$l" in [A-Z_]*=*) export "$l" ;; esac; done < "$C/$n/env"; for y in "${x[@]}"; do export "$y"; done
        export WORDPRESS_DB_HOST="127.0.0.1:$ISOP" WASP_ISO_PORT="$ISOP"; exec "${a[@]}" ;;
    esac ;;
esac
STUB
} > "$UL/podman"
printf '<?php $p = parse_url($_SERVER["REQUEST_URI"], PHP_URL_PATH); if ($p !== "/" && is_file($_SERVER["DOCUMENT_ROOT"] . $p)) return false; $_SERVER["HTTP_HOST"] = "shop.example"; chdir($_SERVER["DOCUMENT_ROOT"]); require $_SERVER["DOCUMENT_ROOT"] . "/index.php";' > "$T/router.php"
chmod +x "$UL"/*
printf '#!/bin/sh\nmount --make-rprivate /\nfor m in etc:/etc home:/home run:/run varlog:/var/log varcache:/var/cache ulb:/usr/local/bin tmp:/tmp; do mount --bind "%s/${m%%%%:*}" "${m#*:}" || exit 97; done\nexec "$@"\n' "$T" > "$T/ns.sh"; chmod +x "$T/ns.sh"
cp "$REPO/payload/bin/update.sh" "$T/update.sh"; printf 'MemAvailable: 900000 kB\n' > "$T/mem"; printf 'y\ny\ny\n' > "$T/yes"
fresh() { rm -rf "$S/c" "$S"/{log,events,touched-production,prod_ip,rm_fails,no_core,dump_dies,front_dead,kill_now,killed,cand.env,cand.cfg}; mkdir -p "$S/c/wordpress" "$S/c/mariadb"; echo docker.io/library/mariadb:11.4.10 > "$S/c/mariadb/image"; echo docker.io/library/wordpress:7.2-php8.5-apache > "$S/c/wordpress/image"; for f in ${PRE:-}; do : > "$S/$f"; done; [ -z "${PRODIP:-}" ] || echo "$PRODIP" > "$S/prod_ip"; }
run() { env -i PATH="/usr/local/bin:$PP" HOME=/root WASP_CANDIDATE_TRIES=2 WASP_CANDIDATE_WAIT=1 WASP_MEMINFO="${MEM:-$T/mem}" WASP_PROD_DB_PORT="$PORT" unshare -m "$T/ns.sh" $SH "$T/update.sh" "$@" < "$T/yes" 2>&1 | sed 's/\x1b\[[0-9;]*m//g'; return "${PIPESTATUS[0]}"; }
clean() { [ ! -e "$H/candidate-iso" ] && [ ! -d "$S/c/wordpress-candidate-db" ] && [ ! -d "$S/c/wordpress-candidate" ] && ! ls "$T/run" | grep -q wasp-cand && [ ! -e "$S/touched-production" ] && [ ! -e "$T/run/lock/wordpress-update.lock" ]; }
same() { [ "$(R wordpress -e "CHECKSUM TABLE wx7_options, wx7_posts, wx7_users, wx7_comments, wx7_gf_entry" | md5sum)" = "$BEFORE" ]; }
TAG=7.2-php8.5-apache
_suite() { L=$1; SH=$2; PP=$3
  # The masked database, looked at by the test when the candidate's proof runs.
  cat > "$T/spy.sh" <<SPY
#!/bin/sh
case "\$*" in *"password hashes can be read"*) for d in \$(mariadb --no-defaults -S "$S/iso.sock" -u root -p"\$(cat "$S/c/wordpress-candidate-db/pw")" -N -e 'SHOW DATABASES' 2>/dev/null | grep -vE '^(mysql|sys|information_schema|performance_schema|test)\$'); do echo "DB \$d"; mariadb-dump --no-defaults -S "$S/iso.sock" -u root -p"\$(cat "$S/c/wordpress-candidate-db/pw")" "\$d" 2>/dev/null; done > "$S/seen" ;; esac
exec "$UL/podman.real" "\$@"
SPY
  [ -f "$UL/podman.real" ] || mv "$UL/podman" "$UL/podman.real"; cp "$T/spy.sh" "$UL/podman"; chmod +x "$UL/podman"; sed -i "s#exec \"$UL/#exec \"/usr/local/bin/#" "$UL/podman"
  fresh; o=$(run wp $TAG --rehearse); rc=$?
  { [ "$rc" = 0 ] && printf '%s' "$o" | grep -q "Rehearsal passed" && printf '%s' "$o" | grep -q "upgraded the copy's schema: $OLD → $WANT" && printf '%s' "$o" | grep -q 'The front page answers after it' && clean; } \
    && _p "$L: rehearsal: WordPress's own schema upgrade ($OLD to $WANT) runs on the copy, the front page answers, nothing is left" || _f "$L: rehearse" "rc=$rc $(printf '%s' "$o" | tail -14) / $(tail -3 "$S/web.log" "$S/iso.log" 2>/dev/null)"
  same && _p "$L: ... production's database is byte for byte what it was, its containers untouched" || _f "$L: production changed"
  bad=""; for x in SENTINEL-KEY SENTINEL-FORM SENTINEL-OTHER sam@visitor.example '\$wp\$' '\$P\$'; do grep -q -- "$x" "$S/seen" 2>/dev/null && bad="$bad $x"; done
  [ -z "$bad" ] && [ "$(grep -c '^DB ' "$S/seen")" = 1 ] && grep -q 'Sourdough at seven' "$S/seen" && grep -q shop_colour "$S/seen" && grep -q '(21,42)' "$S/seen" \
    && _p "$L: ... when the candidate starts, the throwaway server holds one database: the content, no password hash, key, form entry, visitor address or other application" || _f "$L: masking" "$bad / $(grep '^DB ' "$S/seen" | tr '\n' ' ')"
  { ! grep -q 'SENTINEL' "$S/cand.cfg" && ! grep -q "SENTINEL\|$PRODPW" "$S/cand.env" && grep -q "define('AUTH_KEY', '[0-9a-f]\{48\}')" "$S/cand.cfg" && grep -q "WP_MEMORY_LIMIT', '128M'" "$S/cand.cfg" && grep -q "getenv_docker('WORDPRESS_DB_PASSWORD'" "$S/cand.cfg" && grep -q 'in a comment' "$S/cand.cfg"; } \
    && _p "$L: ... its wp-config.php and environment hold none of the site's keys; ordinary settings and the login's getenv stay" || _f "$L: config" "$(grep -n 'KEY\|SALT\|PASS' "$S/cand.cfg" "$S/cand.env" | head)"
  { grep -q 'network create --internal wp-candidate-iso' "$S/log" && grep 'run .*--name wordpress-candidate ' "$S/log" | grep -q -- '--network wp-candidate-iso --add-host mariadb:' && ! grep 'wordpress-candidate' "$S/log" | grep -q 'wp-front\|wp-db ' && ! grep -q "$PRODPW\|MARIADB_ROOT_PASSWORD=[0-9a-f]" "$S/log"; } \
    && _p "$L: ... only on the internal network; no password on a command line" || _f "$L: network" "$(grep 'name wordpress-candidate' "$S/log" | cut -c1-300)"
  grep -q 'update.candidate low .*mode=isolated result=ok' "$S/events" && _p "$L: ... recorded as an event" || _f "$L: event" "$(cat "$S/events" 2>/dev/null)"

  fresh; PRODIP=127.0.0.1; fresh; o=$(run wp $TAG --rehearse); rc=$?; PRODIP=""
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "not isolated.*it can reach 127.0.0.1:$PORT" && clean; } && _p "$L: production's database reachable from the candidate: caught, stops, nothing left" || _f "$L: reach" "rc=$rc $(printf '%s' "$o" | tail -5)"
  PRE=dump_dies fresh; o=$(run wp $TAG --isolated --rehearse); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "copy is not complete" && clean; } && _p "$L: a dump that breaks off: caught" || _f "$L: dump" "rc=$rc $(printf '%s' "$o" | tail -5)"
  PRE=no_core fresh; o=$(run wp $TAG --rehearse); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "files could not be read out" && clean; } && _p "$L: an image without WordPress's files: stops" || _f "$L: core" "rc=$rc $(printf '%s' "$o" | tail -5)"
  PRE=front_dead fresh; o=$(run wp $TAG --rehearse); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "Candidate failed validation" && clean && grep -q 'mode=isolated result=failed' "$S/events"; } && _p "$L: a front page that fails: said, an event, nothing left (the copy is not kept for inspection)" || _f "$L: front" "rc=$rc $(printf '%s' "$o" | tail -5)"
  mkdir -p "$H/html/wp-content/mu-plugins"; printf '<?php if (PHP_SAPI === "cli" && getenv("WASP_ISO_PORT")) { wasp_no_such_function(); }' > "$H/html/wp-content/mu-plugins/zz.php"
  fresh; o=$(run wp $TAG --rehearse); rc=$?; rm -f "$H/html/wp-content/mu-plugins/zz.php"
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "schema upgrade stopped .*wasp_no_such_function" && clean && same; } && _p "$L: a plugin that dies during the upgrade: named, stops" || _f "$L: fatal" "rc=$rc $(printf '%s' "$o" | tail -6)"
  printf 'MemAvailable: 300000 kB\n' > "$T/mem2"; fresh; o=$(MEM="$T/mem2" run wp $TAG --rehearse); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "needs 600 MB of memory; 292 MB" && ! grep -q 'name wordpress-candidate-db' "$S/log" && clean; } && _p "$L: too little memory: refused before anything is made" || _f "$L: memory" "rc=$rc $o"
  PRE=kill_now fresh; o=$(run wp $TAG --rehearse); rc=$?
  [ -d "$H/candidate-iso" ] && [ -d "$S/c/wordpress-candidate-db" ] || _f "$L: kill setup" "$(printf '%s' "$o" | tail -3)"
  o=$(run candidate-sweep); rc=$?
  { [ "$rc" = 0 ] && printf '%s' "$o" | grep -q "Removed the throwaway database of an update that was killed" && clean; } && _p "$L: killed outright with the unmasked copy on disk: the daily sweep removes it and says so" || _f "$L: sweep" "rc=$rc $o"
  fresh; o=$(run wp $TAG --isolated --candidate-production-login); [ $? != 0 ] && printf '%s' "$o" | grep -q 'exclude each other' && _p "$L: not together with production's login" || _f "$L: both" "$o"
}
_suite host /bin/sh "/usr/bin:/bin:/usr/sbin:/sbin"
BB="${BUSYBOX:-$(command -v busybox || true)}"
if [ -n "$BB" ]; then mkdir -p "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done; rm -f "$T/bb"/{unshare,mount,umount}
  _suite busybox "$T/bb/sh" "$T/bb:/usr/bin:/bin:/usr/sbin:/sbin"; else _f "BusyBox not found"; fi
echo ""; echo "  isolated candidate: ${PASS} passed, ${FAIL} failed"; [ "$FAIL" = 0 ]
