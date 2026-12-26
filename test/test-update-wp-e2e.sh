#!/bin/sh
# =============================================================================
# test-update-wp-e2e.sh — `update.sh wp`, the real script, end to end (10.41)
# =============================================================================
#
# Runs payload/bin/update.sh itself, `update.sh wp <tag>` from its own
# dispatcher through do_wp_update, the candidate, the health checks and the
# cutover, inside a private mount namespace (unshare -m) so the paths it uses
# (/etc/wordpress, /etc/wp-install, /home/wpuser, /run, /var/log, /var/cache,
# /usr/local/bin, /tmp) are scratch copies and nothing on this machine changes.
#
# Real: update.sh, wp-health-check.sh, MariaDB (no name resolution, as the
# official image), PHP with mysqli, the shell (host sh, then BusyBox).
# Stood in: podman (a small state machine: containers, env files, networks;
# `exec` runs the container's command here with that container's env), skopeo,
# trivy. The candidate reaches MariaDB over TCP from 127.0.0.1, its address;
# production's container over the socket, a different identity, as two
# containers on wp-db are.
#
#   - a good update: the account exists during the check, bound to the
#     candidate's address; the candidate's env holds its own login and not
#     production's; no password on any podman command line; afterwards no
#     account, no env file, no lock; production on the new image
#   - fails closed: root login broken; wp-config.php with its own login; the
#     production password in a docroot file; the account bound to the wrong
#     address; an account production's container can also use; nothing left
#   - a failed candidate: production untouched, nothing left
#   - kill -9 of the update: the account survives (nothing can run), and the
#     next `update.sh candidate-sweep` (daily) removes it and says so;
#     kill -9 of the parent wrapper: the update finishes and cleans up
#   - a drop that cannot be confirmed: exit 5, an event; the sweep clears it
#   - the override: only as --candidate-production-login, refused with no one
#     to confirm it; CANDIDATE_DB_READONLY=0 in the environment or pinned.env
#     changes nothing
# =============================================================================
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo ""
echo "update.sh wp, end to end"
if [ "$(id -u)" != 0 ] || ! command -v unshare >/dev/null 2>&1 || ! command -v mariadbd >/dev/null 2>&1 \
   || ! command -v php >/dev/null 2>&1 || ! php -m | grep -qi mysqli; then
  echo "  SKIPPED: needs root, unshare, mariadbd, php with mysqli"; exit 0
fi
if ! unshare -m true 2>/dev/null; then echo "  SKIPPED: this kernel/container will not make a mount namespace"; exit 0; fi
T=$(mktemp -d -p /var/tmp wasp-e2e.XXXXXX)
PORT=$((23000 + $$ % 1000)); WEB=$((PORT + 1000)); DEAD=$((PORT + 1500))
cleanup() { for p in ${DBPID:-} ${WSPID:-}; do kill "$p" 2>/dev/null; done; wait 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
S="$T/state"; mkdir -p "$S/c" "$T/dbbin"
MDB=$(command -v mariadb); PHP=$(command -v php)

# ── MariaDB: production's login on the socket, the site's database ──
mariadb-install-db --no-defaults --datadir="$T/db" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
mariadbd --no-defaults --datadir="$T/db" --socket="$T/m.sock" --port="$PORT" --bind-address=127.0.0.1 \
  --skip-name-resolve --user=root >"$T/m.log" 2>&1 &
DBPID=$!
for _ in $(seq 1 30); do "$MDB" --no-defaults -S "$T/m.sock" -u root -e 'SELECT 1' >/dev/null 2>&1 && break; sleep 1; done
ROOTPW="root$$x"; PRODPW="prodPW$$-not-a-real-one"
"$MDB" --no-defaults -S "$T/m.sock" -u root -e "
  ALTER USER 'root'@'localhost' IDENTIFIED BY '$ROOTPW';
  CREATE DATABASE wordpress; CREATE TABLE wordpress.wp_options (option_id int PRIMARY KEY, option_value text);
  INSERT INTO wordpress.wp_options VALUES (1, 'live');
  CREATE TABLE wordpress.wp_users (ID int PRIMARY KEY, user_login varchar(60), user_pass varchar(255), user_email varchar(100));
  INSERT INTO wordpress.wp_users VALUES (1, 'owner', 'HASH-SECRET', 'owner@shop.example');
  CREATE TABLE wordpress.wp_gf_entry (id int PRIMARY KEY, ip varchar(39)); INSERT INTO wordpress.wp_gf_entry VALUES (1, '192.0.2.9');
  CREATE USER 'wpdb'@'localhost' IDENTIFIED BY '$PRODPW'; GRANT ALL ON wordpress.* TO 'wpdb'@'localhost';
  CREATE USER 'wpdb'@'127.0.0.1' IDENTIFIED BY '$PRODPW'; GRANT ALL ON wordpress.* TO 'wpdb'@'127.0.0.1';"
Q() { "$MDB" --no-defaults -S "$T/m.sock" -u root -p"$ROOTPW" -N -e "$1" 2>/dev/null; }
cands() { Q "SELECT CONCAT(user,'@',host) FROM mysql.user WHERE user LIKE 'wp\\_cand\\_%'"; Q "SELECT CONCAT('db:',schema_name) FROM information_schema.schemata WHERE schema_name LIKE 'wp\\_cand\\_%'"; }
printf '#!/bin/sh\nexec "%s" --no-defaults -S "%s" "$@"\n' "$MDB" "$T/m.sock" > "$T/dbbin/mariadb"; chmod +x "$T/dbbin/mariadb"

# "Apache inside a container": the in-container HTTP probe lands here.
mkdir -p "$T/web"; printf '<?php echo "ok";\n' > "$T/web/index.php"
"$PHP" -S "127.0.0.1:$WEB" -t "$T/web" >/dev/null 2>&1 &
WSPID=$!

# ── the scratch tree the namespace will show at the real paths ──
UL="$T/ulb"; mkdir -p "$UL"
cp "$REPO/payload/bin/wp-health-check.sh" "$REPO/payload/bin/wasp-wp-run.sh" "$UL/"; chmod +x "$UL/wp-health-check.sh" "$UL/wasp-wp-run.sh"
printf '#!/bin/sh\ncase "$1" in --version) echo "Version: 0.77.0" ;; *) exit 0 ;; esac\n' > "$UL/trivy"
printf '#!/bin/sh\necho "$*" >> "%s/events"\n' "$S" > "$UL/wasp-event.sh"
cat > "$UL/skopeo" <<'SK'
#!/bin/sh
case "$*" in *--version*) echo "skopeo version 1.20.1"; exit 0 ;; esac
for a in "$@"; do case "$a" in docker://*) t=${a#docker://} ;; esac; done
printf 'sha256:%s\n' "$(printf '%s' "$t" | sha256sum | cut -c1-64)"
SK
chmod +x "$UL/trivy" "$UL/wasp-event.sh" "$UL/skopeo"
# podman, a state machine. State in $S/c/<name>/{image,env,state,nets,args}.
cat > "$UL/podman" <<STUB
#!/bin/sh
S="$S"; PORT=$PORT; WEB=$WEB; DEAD=$DEAD; SOCK="$T/m.sock"; ROOTPW="$ROOTPW"; DB="$T/dbbin"
STUB
cat >> "$UL/podman" <<'STUB'
echo "podman $*" >> "$S/log"
C="$S/c"
_ip() { if [ "$1" = wordpress-candidate ]; then cat "$S/cand_ip" 2>/dev/null || echo 127.0.0.1; else echo 10.89.20.2; fi; }
case "$1" in
  ps)
    all=0; want=""
    for a in "$@"; do case "$a" in -a) all=1 ;; name=*) want=$(printf '%s' "${a#name=}" | tr -d '^$') ;; esac; done
    for d in "$C"/*/; do [ -d "$d" ] || continue; n=$(basename "$d")
      [ -n "$want" ] && [ "$n" != "$want" ] && continue
      [ "$all" = 1 ] || [ "$(cat "$d/state")" = running ] && echo "$n"; done ;;
  container) [ "$2" = exists ] && [ -d "$C/$3" ] ;;
  image) exit 0 ;;
  pull) exit 0 ;;
  logs) exit 0 ;;
  inspect)
    shift; fmt=""; obj=""
    while [ $# -gt 0 ]; do case "$1" in --format|-f) fmt="$2"; shift 2 ;; *) obj="$1"; shift ;; esac; done
    case "$fmt" in
      *RepoDigests*) case "$obj" in *@sha256:*) echo "$obj" ;; *) echo "${obj%%:*}@sha256:$(printf '%s' "$obj" | sha256sum | cut -c1-64)" ;; esac ;;
      *Config.Image*) [ -d "$C/$obj" ] && cat "$C/$obj/image" || exit 1 ;;
      *IPAddress*) [ -d "$C/$obj" ] && _ip "$obj" || exit 1 ;;
      *) [ -d "$C/$obj" ] && echo '{}' || exit 1 ;;
    esac ;;
  rm) shift; for a in "$@"; do case "$a" in -*) ;; *) rm -rf "$C/$a" ;; esac; done ;;
  rename) [ -d "$C/$2" ] && [ ! -d "$C/$3" ] && mv "$C/$2" "$C/$3" ;;
  stop) shift; for a in "$@"; do case "$a" in --time) shift ;; -*) ;; *) [ -d "$C/$a" ] && echo stopped > "$C/$a/state" ;; esac; done ;;
  start) [ -d "$C/$2" ] && echo running > "$C/$2/state" ;;
  network) [ "$2" = connect ] && [ -d "$C/$4" ] && echo "$3" >> "$C/$4/nets" ;;
  run)
    shift; name=""; img=""; envf=""; tmpe=$(mktemp)
    while [ $# -gt 0 ]; do
      case "$1" in
        --name) name="$2"; shift 2 ;;
        --env-file) envf="$2"; shift 2 ;;
        -e) printf '%s\n' "$2" >> "$tmpe"; shift 2 ;;
        --network) echo "$2" > "$tmpe.nets"; shift 2 ;;
        -p|--restart|--cap-add|--cap-drop|--security-opt|--pids-limit|--memory|--cpu-shares|--tmpfs|-v|--label|--ip|--user) shift 2 ;;
        -*) shift ;;
        *) img="$1"; shift ;;
      esac
    done
    [ -n "$name" ] && [ ! -d "$C/$name" ] || { rm -f "$tmpe" "$tmpe.nets"; exit 125; }
    mkdir -p "$C/$name"; echo "$img" > "$C/$name/image"; echo running > "$C/$name/state"
    { [ -n "$envf" ] && cat "$envf"; cat "$tmpe"; } > "$C/$name/env"
    cp "$C/$name/env" "$S/env-at-run.$name"
    cat "$tmpe.nets" > "$C/$name/nets" 2>/dev/null; rm -f "$tmpe" "$tmpe.nets" ;;
  exec)
    shift; inp=0
    while [ $# -gt 0 ]; do case "$1" in -i) inp=1; shift ;; --user) shift 2 ;; -*) shift ;; *) break ;; esac; done
    n="$1"; shift
    if [ "$n" = mariadb ]; then
      [ -f "$S/root_down" ] && exit 1
      sq=$(mktemp); [ "$inp" = 1 ] && cat > "$sq" || : > "$sq"
      if [ -f "$S/drop_fails" ] && grep -q 'DROP USER' "$sq"; then rm -f "$sq"; exit 1; fi
      if [ -f "$S/view_fails" ] && grep -q 'CREATE SQL SECURITY' "$sq"; then rm -f "$sq"; exit 1; fi
      [ -f "$S/live_grant" ] && sed -i 's/^GRANT SELECT ON .* TO \(.*\);$/&\nGRANT SELECT ON `wordpress`.* TO \1;/' "$sq"
      if [ -f "$S/grant_fails" ] && grep -q 'CREATE USER' "$sq"; then rm -f "$sq"; exit 1; fi
      [ -f "$S/grant_all" ] && sed -i 's/GRANT SELECT ON/GRANT ALL ON/' "$sq"
      MARIADB_ROOT_PASSWORD="$ROOTPW" PATH="$DB:$PATH" "$@" < "$sq"; rc=$?; rm -f "$sq"; exit $rc
    fi
    [ -d "$C/$n" ] && [ "$(cat "$C/$n/state")" = running ] || exit 125
    [ "$1" = getent ] && { grep -qx wp-db "$C/$n/nets"; exit $?; }
    [ "$1" = chown ] && exit 0
    # Copying WordPress's files out of the image: there is no image here.
    case "$*" in *"cd /usr/src/wordpress"*) exit 0 ;; esac
    # The container's view: its env, its own address to MariaDB, Apache on :80.
    http=$WEB; sock=""
    if [ "$n" = wordpress-candidate ]; then
      dbh="127.0.0.1:$PORT"; [ -f "$S/cand_http_dead" ] && http=$DEAD
      # What MariaDB holds while the candidate is being checked.
      PATH="$DB:$PATH" mariadb -u root -p"$ROOTPW" -N -e "SELECT CONCAT(user,'@',host) FROM mysql.user WHERE user LIKE 'wp\\_cand\\_%'" > "$S/accounts-during" 2>/dev/null
      if [ -f "$S/kill_at_probe" ]; then touch "$S/at_probe"; i=0; while [ ! -f "$S/release" ] && [ $i -lt 100 ]; do sleep 0.2; i=$((i+1)); done; fi
    elif [ -f "$S/prod_same_ip" ]; then dbh="127.0.0.1:$PORT"
    else dbh="localhost"; sock="$SOCK"; fi
    cnt=$#
    for x in "$@"; do
      set -- "$@" "$(printf '%s' "$x" | sed -e "s#http://127.0.0.1:80/#http://127.0.0.1:$http/#g" -e "s#/var/www/html#/home/wpuser/wp/html#g")"
    done
    shift "$cnt"
    if [ "$1" = php ] && [ -n "$sock" ]; then shift; set -- php -d "mysqli.default_socket=$sock" "$@"; fi
    (
      while IFS= read -r line; do case "$line" in [A-Z_]*=*) export "$line" ;; esac; done < "$C/$n/env"
      export WORDPRESS_DB_HOST="$dbh"
      if [ "$inp" = 1 ]; then exec "$@"; else exec "$@" < /dev/null; fi
    ) ;;
  *) exit 0 ;;
esac
STUB
chmod +x "$UL/podman"

# The site as WASP builds it, written into the scratch tree before each run.
_fresh() {
  rm -rf "$T/etc" "$T/home" "$T/run" "$T/varlog" "$T/varcache" "$T/tmp" "$S/c" "$S/log" "$S/events" \
         "$S"/env-at-run.* "$S/accounts-during" "$S/at_probe" "$S/release"
  rm -f "$S/root_down" "$S/drop_fails" "$S/cand_http_dead" "$S/kill_at_probe" "$S/prod_same_ip" "$S/cand_ip" "$S/grant_fails" "$S/grant_all" "$S/view_fails" "$S/live_grant"
  cp -a /etc "$T/etc" 2>/dev/null
  mkdir -p "$T/etc/wordpress" "$T/etc/wp-install" "$T/home/wpuser/wp/html/wp-includes" "$T/home/wpuser/wp/html/wp-content/uploads" \
           "$T/run/lock" "$T/varlog" "$T/varcache" "$T/tmp" "$S/c/wordpress" "$S/c/mariadb"
  chmod 1777 "$T/tmp"
  printf 'WORDPRESS_DB_HOST=mariadb:3306\nWORDPRESS_DB_USER=wpdb\nWORDPRESS_DB_PASSWORD=%s\nWORDPRESS_DB_NAME=wordpress\nWORDPRESS_TABLE_PREFIX=wp_\n' "$PRODPW" > "$T/etc/wordpress/wp.env"
  chmod 600 "$T/etc/wordpress/wp.env"
  printf 'WP_TAG="7.1-php8.5-apache"\nWP_DIGEST="sha256:%s"\nTRIVY_VER="0.77.0"\n' "$(printf old | sha256sum | cut -c1-64)" > "$T/etc/wp-install/pinned.env"
  printf 'WP_DOMAIN=shop.example\n' > "$T/etc/wp-install/vars.sh"
  cat > "$T/home/wpuser/wp/html/wp-config.php" <<'CFG'
<?php
define( 'DB_NAME', getenv_docker('WORDPRESS_DB_NAME', 'wordpress') );
define( 'DB_USER', getenv_docker('WORDPRESS_DB_USER', 'example username') );
define( 'DB_PASSWORD', getenv_docker('WORDPRESS_DB_PASSWORD', 'example password') );
CFG
  printf "<?php\n\$wp_version = '7.1';\n" > "$T/home/wpuser/wp/html/wp-includes/version.php"
  echo "docker.io/wordpress:7.1-php8.5-apache" > "$S/c/wordpress/image"; echo running > "$S/c/wordpress/state"
  cp "$T/etc/wordpress/wp.env" "$S/c/wordpress/env"; printf 'wp-front\nwp-db\n' > "$S/c/wordpress/nets"
  echo "docker.io/library/mariadb:11" > "$S/c/mariadb/image"; echo running > "$S/c/mariadb/state"; echo wp-db > "$S/c/mariadb/nets"
  Q "DROP USER IF EXISTS 'wp_cand_1'@'127.0.0.1'" >/dev/null
  for a in $(cands); do case "$a" in db:*) Q "DROP DATABASE \`${a#db:}\`"; continue ;; esac; Q "DROP USER '${a%@*}'@'${a#*@}'"; done
}
# Run a command with the scratch tree in place of the real paths.
# An operator at a terminal answering yes to update.sh's own questions.
printf 'y\ny\ny\ny\n' > "$T/yes"
NS="$T/ns.sh"
cat > "$NS" <<NSS
#!/bin/sh
mount --make-rprivate / 2>/dev/null
for m in etc:/etc home:/home run:/run varlog:/var/log varcache:/var/cache ulb:/usr/local/bin tmp:/tmp; do
  mount --bind "$T/\${m%%:*}" "\${m#*:}" || { echo "NS: cannot mount \${m#*:}"; exit 97; }
done
exec "\$@"
NSS
chmod +x "$NS"
# /home is replaced in the namespace, so the script runs from here: the same
# bytes as payload/bin/update.sh, checked.
U="$T/update.sh"; cp "$REPO/payload/bin/update.sh" "$U"
cmp -s "$U" "$REPO/payload/bin/update.sh" || { echo "  could not copy update.sh"; exit 1; }

_suite() { # label shell PATH
  L=$1; SH=$2; PP=$3
  # upd: a fresh site, $SETUP (a function, optional), then the real update.sh.
  upd() { _fresh; for f in ${PRE:-}; do touch "$S/$f"; done; [ -n "${SETUP:-}" ] && $SETUP
          env -i PATH="/usr/local/bin:$PP" HOME=/root WASP_CANDIDATE_TRIES=2 WASP_CANDIDATE_WAIT=1 ${XENV:-} \
            unshare -m "$NS" "$SH" "$U" "$@" > "$T/out" 2>&1 < "${IN:-$T/yes}"; _rc=$?
          sed 's/\x1b\[[0-9;]*m//g' "$T/out"; return $_rc; }
  # again: the same site as it was left, no reset.
  again() { env -i PATH="/usr/local/bin:$PP" HOME=/root WASP_CANDIDATE_TRIES=2 WASP_CANDIDATE_WAIT=1 \
              unshare -m "$NS" "$SH" "$U" "$@" > "$T/out" 2>&1 < /dev/null; _rc=$?
            sed 's/\x1b\[[0-9;]*m//g' "$T/out"; return $_rc; }
  updated() { ! grep -q '7.1-php8.5-apache' "$S/c/wordpress/image" && grep -q "WP_TAG=\"*$TAG" "$T/etc/wp-install/pinned.env"; }
  nothing_left() { [ -z "$(cands)" ] && [ ! -e "$T/run/lock/wordpress-update.lock" ] && ! ls "$T/run" 2>/dev/null | grep -q wasp-cand-env; }
  untouched() { grep -q '7.1-php8.5-apache' "$S/c/wordpress/image" && ! grep -q 'rename wordpress wordpress-old' "$S/log"; }
  TAG=7.2-php8.5-apache

  # ── a good update ──
  printf '#!/bin/sh\necho "$*" >> /tmp/kg.log\necho "✔ 6 file(s) of older WordPress versions moved to /var/lib/wp-quarantine/old-core-x"\n' > "$T/ulb/wasp-known-good.sh"; chmod +x "$T/ulb/wasp-known-good.sh"; rm -f "$T/tmp/kg.log"
  o=$(upd wp $TAG); rc=$?
  ce="$S/env-at-run.wordpress-candidate"
  { [ "$rc" = 0 ] && printf '%s' "$o" | grep -q "reads this database, was refused a write, and is refused" \
    && grep -qx 'wp_cand_[0-9]*@127.0.0.1' "$S/accounts-during" && [ "$(grep -c . "$S/accounts-during")" = 1 ] \
    && nothing_left && updated; } \
    && _p "$L: a good update: the account bound to the candidate's address during the check, nothing left after; production on the new image" \
    || _f "$L: good update" "rc=$rc / during: $(cat "$S/accounts-during" 2>/dev/null) / left: $(cands) / $(printf '%s' "$o" | tail -12)"
  { [ -f "$ce" ] && grep -q '^WORDPRESS_DB_USER=wp_cand_[0-9]*$' "$ce" && grep -qE '^WORDPRESS_DB_PASSWORD=[0-9a-f]{64}$' "$ce" \
    && ! grep -qF "$PRODPW" "$ce" && [ "$(grep -c '^WORDPRESS_DB_USER=' "$ce")" = 1 ] \
    && ! grep -qF "$PRODPW" "$S/log" && ! grep -q 'WORDPRESS_DB_PASSWORD=' "$S/log" \
    && ! grep 'run .*--name wordpress-candidate' "$S/log" | grep -q '/var/www/private\|/etc/wordpress'; } \
    && _p "$L: the candidate's env holds its own login only; no password on any podman command line; no secrets mounted" \
    || _f "$L: candidate env" "$(cat "$ce" 2>/dev/null) / $(grep -n 'PASSWORD\|private' "$S/log" | head -3)"
  [ "$(Q "SELECT option_value FROM wordpress.wp_options WHERE option_id=1")" = live ] && _p "$L: ... production's data unchanged" || _f "$L: data" ""

  { grep -qx 'leftovers --remove' "$T/tmp/kg.log" 2>/dev/null && printf '%s' "$o" | grep -q '6 file(s) of older WordPress versions moved'; } \
    && _p "$L: files the new WordPress dropped are moved to quarantine (10.70)" || _f "$L: leftovers" "$(printf '%s' "$o" | tail -8)"
  rm -f "$T/ulb/wasp-known-good.sh"
  printf '%s' "$o" | grep -q "It sees a filtered view" && grep -q '^WORDPRESS_DB_NAME=wp_cand_[0-9]*$' "$ce" && [ "$(grep -c '^WORDPRESS_DB_NAME=' "$ce")" = 1 ] \
    && _p "$L: the candidate is pointed at its filtered view, not the live database (10.57)" || _f "$L: view" "$(cat "$ce") $o"
  o=$(PRE=view_fails upd wp $TAG); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "filtered view of the database could not be made" && untouched && nothing_left; } \
    && _p "$L: the view cannot be made: stops, nothing left" || _f "$L: view fails" "rc=$rc $o / $(cands)"
  o=$(PRE=live_grant upd wp $TAG); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "the live tables can be read" && untouched && nothing_left; } \
    && _p "$L: an account that can also read the live tables: caught, stops" || _f "$L: live grant" "rc=$rc $o / $(cands)"

  # ── fails closed, nothing left, production untouched ──
  o=$(PRE=root_down upd wp $TAG); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "root login does not work" && ! grep -q 'name wordpress-candidate' "$S/log" \
    && untouched && nothing_left; } && _p "$L: MariaDB's root login broken: stops before any candidate" || _f "$L: root down" "rc=$rc $o"
  lit() { sed -i "s/getenv_docker('WORDPRESS_DB_PASSWORD', 'example password')/'$PRODPW'/" "$T/home/wpuser/wp/html/wp-config.php"; }
  o=$(SETUP=lit upd wp $TAG); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "sets a database login of its own" && ! grep -q 'name wordpress-candidate' "$S/log" \
    && untouched && nothing_left; } && _p "$L: wp-config.php with a login of its own: stops before any candidate" || _f "$L: literal config" "rc=$rc $o"
  stray() { printf 'old host: db pass %s\n' "$PRODPW" > "$T/home/wpuser/wp/html/wp-content/uploads/migration-notes.txt"; }
  o=$(SETUP=stray upd wp $TAG); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "password is written in file(s) the candidate can read" \
    && printf '%s' "$o" | grep -q 'wp-content/uploads/migration-notes.txt' && ! printf '%s' "$o" | grep -qF "$PRODPW" \
    && ! grep -q 'name wordpress-candidate' "$S/log" && untouched && nothing_left; } \
    && _p "$L: the production password in a docroot file: named (the password is not printed), stops before any candidate" || _f "$L: stray password" "rc=$rc $o"
  o=$(PRE=cand_ip SETUP="eval echo 10.89.20.77 > $S/cand_ip" upd wp $TAG); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "could not use its read-only account" && untouched && nothing_left; } \
    && _p "$L: the account bound to an address the candidate does not have: MariaDB refuses it, stops, account dropped" || _f "$L: wrong address" "rc=$rc $o / $(cands)"
  o=$(PRE=prod_same_ip upd wp $TAG); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "Production's container could log in with the candidate's account" && untouched && nothing_left; } \
    && _p "$L: an account production's container can also use: caught, stops, dropped" || _f "$L: not bound" "rc=$rc $o"
  o=$(PRE=grant_fails upd wp $TAG); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "MariaDB refused the candidate's read-only account" && untouched && nothing_left; } \
    && _p "$L: MariaDB refuses the account: stops, nothing left" || _f "$L: grant refused" "rc=$rc $o"
  o=$(PRE=grant_all upd wp $TAG); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "ALLOWED to write" && untouched && nothing_left \
    && [ "$(Q "SELECT option_value FROM wordpress.wp_options WHERE option_id=1")" = live ]; } \
    && _p "$L: an account that turns out able to write: caught by the probe, nothing written, stops" || _f "$L: write allowed" "rc=$rc $o"
  o=$(PRE=cand_http_dead upd wp $TAG); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "Candidate failed validation" && printf '%s' "$o" | grep -q "temporary database account is already gone" \
    && untouched && nothing_left; } \
    && _p "$L: a candidate that fails its check: production untouched, the account gone" || _f "$L: candidate fails" "rc=$rc $(printf '%s' "$o" | tail -8)"

  # ── killed outright ──
  _fresh; touch "$S/kill_at_probe"
  env -i PATH="/usr/local/bin:$PP" HOME=/root WASP_CANDIDATE_TRIES=2 WASP_CANDIDATE_WAIT=1 \
    unshare -m "$NS" "$SH" "$U" wp $TAG > "$T/out" 2>&1 < "$T/yes" &
  BG=$!; i=0; while [ ! -f "$S/at_probe" ] && [ $i -lt 150 ]; do sleep 0.2; i=$((i+1)); done
  ipid=$(cat "$T/run/lock/wordpress-update.lock/pid" 2>/dev/null)
  [ -n "$ipid" ] && kill -9 "$ipid" 2>/dev/null; touch "$S/release"; wait "$BG" 2>/dev/null
  left=$(cands)
  { [ -n "$ipid" ] && printf '%s' "$left" | grep -q 'wp_cand_' && [ -d "$T/run/lock/wordpress-update.lock" ]; } \
    && _p "$L: kill -9 of the update: the account and the lock survive it (no handler can run)" || _f "$L: kill -9 setup" "pid=$ipid left=$left"
  rm -f "$S/release" "$S/at_probe" "$S/kill_at_probe"
  o=$(again candidate-sweep); rc=$?
  { [ "$rc" = 0 ] && printf '%s' "$o" | grep -q "Removed 1 temporary database account(s) left by an update that was killed outright" \
    && nothing_left && grep -q 'update.candidate_account low' "$S/events"; } \
    && _p "$L: ... the daily candidate-sweep takes over the dead run's lock, removes the account and says so (event)" || _f "$L: sweep" "rc=$rc $o / $(cands)"
  _fresh; touch "$S/kill_at_probe"; Q "CREATE USER 'wp_cand_1'@'127.0.0.1' IDENTIFIED BY 'x'"
  env -i PATH="/usr/local/bin:$PP" HOME=/root WASP_CANDIDATE_TRIES=2 WASP_CANDIDATE_WAIT=1 \
    unshare -m "$NS" "$SH" "$U" wp $TAG > "$T/out" 2>&1 < "$T/yes" &
  BG=$!; i=0; while [ ! -f "$S/at_probe" ] && [ $i -lt 150 ]; do sleep 0.2; i=$((i+1)); done
  ipid=$(cat "$T/run/lock/wordpress-update.lock/pid" 2>/dev/null); ppid=$(awk '{print $4}' "/proc/$ipid/stat" 2>/dev/null)
  [ -n "$ppid" ] && kill -9 "$ppid" 2>/dev/null; touch "$S/release"
  i=0; while kill -0 "$ipid" 2>/dev/null && [ $i -lt 150 ]; do sleep 0.2; i=$((i+1)); done; wait "$BG" 2>/dev/null
  o=$(sed 's/\x1b\[[0-9;]*m//g' "$T/out")
  { [ -n "$ppid" ] && nothing_left && updated; } \
    && _p "$L: kill -9 of the parent wrapper: the update finishes, and a killed run's old account is swept first" || _f "$L: parent killed" "pid=$ipid ppid=$ppid left=$(cands)"

  for sig in TERM INT; do
    _fresh; touch "$S/kill_at_probe"
    env -i PATH="/usr/local/bin:$PP" HOME=/root WASP_CANDIDATE_TRIES=2 WASP_CANDIDATE_WAIT=1 \
      python3 -c 'import os,signal,sys; signal.signal(signal.SIGINT, signal.SIG_DFL); os.execvp(sys.argv[1], sys.argv[1:])' \
      unshare -m "$NS" "$SH" "$U" wp $TAG > "$T/out" 2>&1 < "$T/yes" &
    BG=$!; i=0; while [ ! -f "$S/at_probe" ] && [ $i -lt 150 ]; do sleep 0.2; i=$((i+1)); done
    ipid=$(cat "$T/run/lock/wordpress-update.lock/pid" 2>/dev/null)
    [ -n "$ipid" ] && kill -"$sig" "$ipid" 2>/dev/null; touch "$S/release"
    wait "$BG" 2>/dev/null; rc=$?
    want=143; [ "$sig" = INT ] && want=130
    { [ -n "$ipid" ] && [ "$rc" = "$want" ] && nothing_left && untouched; } \
      && _p "$L: $sig mid-update: stops ($want), does not go on to the cutover, nothing left" || _f "$L: $sig" "pid=$ipid rc=$rc left=$(cands) $(tail -5 "$T/out")"
    rm -f "$S/release" "$S/at_probe" "$S/kill_at_probe"
  done

  # ── a drop that cannot be confirmed ──
  o=$(PRE=drop_fails upd wp $TAG); rc=$?
  { [ "$rc" = 5 ] && printf '%s' "$o" | grep -q "could not be confirmed removed" && printf '%s' "$o" | grep -q "update itself finished" \
    && grep -q 'update.candidate_account medium .*result=left' "$S/events" && [ -n "$(cands)" ] && updated; } \
    && _p "$L: a drop that cannot be confirmed: said, an event, exit 5 though the update finished" || _f "$L: drop fails" "rc=$rc $(printf '%s' "$o" | tail -6)"
  rm -f "$S/drop_fails"; o=$(again candidate-sweep); rc=$?
  { [ "$rc" = 0 ] && nothing_left; } && _p "$L: ... and the sweep removes it" || _f "$L: sweep after drop" "rc=$rc $o"

  # ── the override ──
  o=$(IN=/dev/null upd wp $TAG --candidate-production-login); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q "No input available" && ! grep -q 'name wordpress-candidate' "$S/log" && untouched; } \
    && _p "$L: --candidate-production-login with no one to confirm it: refused" || _f "$L: override no tty" "rc=$rc $o"
  o=$(upd wp $TAG --candidate-production-login); rc=$?
  { [ "$rc" = 0 ] && grep -qF "WORDPRESS_DB_PASSWORD=$PRODPW" "$S/env-at-run.wordpress-candidate" \
    && grep -q 'update.candidate_account medium .*result=override' "$S/events" && nothing_left; } \
    && _p "$L: ... confirmed: production's login for that one run, with an event" || _f "$L: override yes" "rc=$rc $(printf '%s' "$o" | tail -5)"
  persist() { printf 'CANDIDATE_DB_READONLY=0\n_CAND_PROD_LOGIN=1\n' >> "$T/etc/wp-install/pinned.env"; printf 'CANDIDATE_DB_READONLY=0\n' >> "$T/etc/wp-install/vars.sh"; }
  o=$(XENV="CANDIDATE_DB_READONLY=0" SETUP=persist upd wp $TAG); rc=$?
  { [ "$rc" = 0 ] && grep -q '^WORDPRESS_DB_USER=wp_cand_' "$S/env-at-run.wordpress-candidate" \
    && printf '%s' "$o" | grep -q "CANDIDATE_DB_READONLY is no longer read" && nothing_left; } \
    && _p "$L: CANDIDATE_DB_READONLY=0 (environment, vars.sh, pinned.env) and _CAND_PROD_LOGIN=1 change nothing" || _f "$L: persistence" "rc=$rc $(printf '%s' "$o" | tail -5)"
}

_suite host /bin/sh "/usr/bin:/bin:/usr/sbin:/sbin"
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
if [ -n "$BB" ] && "$BB" --list >/dev/null 2>&1; then
  mkdir -p "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done
  rm -f "$T/bb/mariadb" "$T/bb/php" "$T/bb/unshare" "$T/bb/mount"
  _suite busybox "$T/bb/sh" "$T/bb:$(dirname "$PHP"):$(dirname "$MDB"):/usr/bin:/bin:/usr/sbin:/sbin"
else
  _f "BusyBox not found: the Alpine-shell pass did not run" "set BUSYBOX=/path/to/busybox"
fi
# ── read from the source: one exit handler, nothing replacing it ──
t=$(grep -n "^[^#]*trap " "$REPO/payload/bin/update.sh" | grep -v "_update_cleanup\|_update_exit")
[ -z "$t" ] && _p "update.sh: one exit handler; nothing else sets a trap that could replace it" || _f "update.sh: another trap" "$t"
echo ""
echo "  update.sh wp end to end: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
