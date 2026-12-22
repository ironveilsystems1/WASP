#!/usr/bin/env bash
# benchmark.sh — how long a small, a medium and a large site take (10.58)
#
#   test/benchmark.sh --corpus DIR [--sizes "small medium large"] [--markdown FILE]
#
# DIR is what malware-rates.sh --corpus DIR fetched: the sites are built from the
# same published plugins, with made-up photos and posts. The shipped wp-import.sh
# and wp-malware-scan.sh are timed on them, and a real WordPress on a real
# MariaDB serves its pages. Needs root, yara, mariadbd, php with opcache, and
# WASP_TEST_WP / WASP_TEST_WPCLI as the other WordPress tests do.
#
# The numbers belong to the machine they were taken on: compare two releases on
# one machine, or two machines on one release. Not timed: Apache, the network,
# Squid, and the database restore's container start.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; CORPUS=""; SIZES="small medium large"; MD=""
while [ $# -gt 0 ]; do case "$1" in --corpus) CORPUS=$2; shift 2 ;; --sizes) SIZES=$2; shift 2 ;; --markdown) MD=$2; shift 2 ;; *) sed -n '4p' "$0"; exit 2 ;; esac; done
for t in yara mariadbd php python3 curl; do command -v $t >/dev/null || { echo "needs $t"; exit 2; }; done
[ "$(id -u)" = 0 ] && [ -d "$CORPUS/WordPress_WordPress" ] && [ -n "${WASP_TEST_WP:-}" ] && [ -n "${WASP_TEST_WPCLI:-}" ] || { echo "see the top of this file for what it needs"; exit 2; }
T=$(mktemp -d "${TMPDIR:-/var/tmp}/wasp-bench.XXXXXX"); DBPID=""; WSPID=""
trap 'for p in $WSPID $DBPID; do kill "$p" 2>/dev/null; done; wait 2>/dev/null; rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/etc" "$T/inbox" "$T/state" "$T/quar"
for s in stty logger; do printf '#!/bin/sh\nexit 0\n' > "$T/bin/$s"; done
cat > "$T/bin/podman" <<'STUB'
#!/bin/sh
case "$*" in *WORDPRESS_TABLE_PREFIX*) printf 'wp_' ;; *stranded*|*'-N -B'*) [ -t 0 ] || cat >/dev/null; echo 'stranded-remaining:0' ;; *'ps '*) echo wordpress ;; *) [ -t 0 ] || cat >/dev/null ;; esac
exit 0
STUB
printf '#!/bin/sh\nexit 0\n' > "$T/ok.sh"; chmod +x "$T/bin/"* "$T/ok.sh"; printf 'WP_DOMAIN=new.example\nWP_SCHEME=https\n' > "$T/etc/vars.sh"; : > "$T/etc/pinned.env"
N='/^if \[ "\$(id -u)" -ne 0 \]; then$/,/^fi$/d'
sed -e "$N" -e "s#/etc/wp-install/#$T/etc/#g" -e "s#^QUARANTINE=.*#QUARANTINE=$T/quar#" -e "s#^STATE=.*#STATE=$T/state#" -e "s#^RULES=.*#RULES=$REPO/payload/malware/wp-malware.yar#" \
    -e "s#^RULES_UPLOADS=.*#RULES_UPLOADS=$REPO/payload/malware/wp-malware-uploads.yar#" -e "s#^RULES_PHP=.*#RULES_PHP=$REPO/payload/malware/wp-malware-php.yar#" \
    "$REPO/payload/bin/wp-malware-scan.sh" > "$T/scan.sh"; chmod +x "$T/scan.sh"
sed -e 's#^  if command -v doas.*##' -e "$N" -e "s#/etc/wp-install/#$T/etc/#g" -e "s#^INBOX=.*#INBOX=$T/inbox#" -e "s#^STAGING=.*#STAGING=$T/staging#" -e "s#^WP_ROOT=.*#WP_ROOT=$T/html#" \
    -e "s#/usr/local/bin/wp-malware-scan.sh#$T/scan.sh#g" -e "s#/usr/local/bin/wp-db-backup.sh#$T/ok.sh#g" -e "s#/usr/local/bin/wp-plugins.sh#$T/ok.sh#g" \
    -e "s#^THREATS=.*#THREATS=$REPO/payload/bin/wasp-threats.sh#" "$REPO/payload/bin/wp-import.sh" > "$T/imp.sh"
export THREATS="$REPO/payload/bin/wasp-threats.sh"
I() { PATH="$T/bin:$PATH" sh "$T/imp.sh" "$@"; }
now() { date +%s.%N; }; el() { python3 -c "print(f'{$2-$1:.1f}')"; }

mariadb-install-db --no-defaults --datadir="$T/db" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
mariadbd --no-defaults --datadir="$T/db" --socket="$T/m.sock" --skip-networking --user=root --innodb-buffer-pool-size=256M >"$T/m.log" 2>&1 & DBPID=$!
R() { mariadb --no-defaults -S "$T/m.sock" -u root -N -B "$@"; }
for _ in $(seq 1 40); do R -e 'SELECT 1' >/dev/null 2>&1 && break; sleep 0.5; done
W() { php "$WASP_TEST_WPCLI" --allow-root --path="$T/wp" "$@"; }

rows=""
for z in $SIZES; do
  case "$z" in
    small)  plugins="contact-form-7 two-factor"; photos=1000; kb=60; posts=200 ;;
    medium) plugins="contact-form-7 two-factor TablePress wordpress-seo polylang the-events-calendar"; photos=10000; kb=60; posts=5000 ;;
    large)  plugins="contact-form-7 two-factor TablePress wordpress-seo polylang the-events-calendar elementor jetpack-production woocommerce givewp easy-digital-downloads"; photos=40000; kb=60; posts=50000 ;;
    *) echo "no size called $z"; exit 2 ;;
  esac
  echo "── $z: $(echo $plugins | wc -w) plugins, $photos photos, $posts posts"
  rm -rf "$T/site" "$T/staging" "$T/html" "$T/inbox"/* "$T/wp"; mkdir -p "$T/site/wp-content/plugins" "$T/staging" "$T/html/wp-content"
  for d in "$CORPUS"/*; do n=${d##*/}
    if [ "$n" = WordPress_WordPress ]; then to="$T/site"
    else to=""; for p in $plugins; do case "$n" in *_"$p") to="$T/site/wp-content/plugins/$p" ;; esac; done; fi
    [ -z "$to" ] || { mkdir -p "$to"; tar -C "$d" --exclude=.git --exclude=node_modules --exclude=tests -cf - . | tar -C "$to" -xf -; }
  done
  find "$T/site" -type l -delete   # source trees hold a few; the import refuses links, and no real site needs one
  python3 -I - "$T/site/wp-content/uploads" $photos $kb "$T/posts.sql" $posts <<'PY'
import os, random, sys
up, n, kb, sql, posts = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4], int(sys.argv[5])
random.seed(10); pool = os.urandom(4 << 20)
for i in range(n):
    d = f"{up}/{2015 + i % 12}/{1 + i % 11:02d}"; os.makedirs(d, exist_ok=True)
    s = int(kb * 1024 * random.uniform(0.3, 1.7)); o = random.randrange(len(pool) - s)
    with open(f"{d}/photo-{i}.jpg", "wb") as f: f.write(b"\xff\xd8\xff\xe0"); f.write(pool[o:o + s].replace(b"<?", b"<!"))
words = "bread oven flour morning street garden window river market winter school music paper letter".split()
with open(sql, "w") as f:
    for a in range(0, posts, 500):
        r = []
        for i in range(a, min(a + 500, posts)):
            c = " ".join(random.choice(words) for _ in range(400)); d = f"20{10 + i % 16:02d}-{1 + i % 12:02d}-{1 + i % 28:02d} 09:00:00"
            r.append(f"(1,'{d}','{d}','<p>{c}</p>','Post {i} {random.choice(words)}','','publish','post-{i}','{d}','{d}','','','','post')")
        f.write("INSERT INTO wp_posts (post_author,post_date,post_date_gmt,post_content,post_title,post_excerpt,post_status,post_name,post_modified,post_modified_gmt,to_ping,pinged,post_content_filtered,post_type) VALUES " + ",".join(r) + ";\n")
PY
  # the site's own database, made by WordPress
  R -e "DROP DATABASE IF EXISTS wp; CREATE DATABASE wp"; cp -a "$WASP_TEST_WP" "$T/wp"; rm -f "$T/wp/wp-config.php"; WEB=$((22000 + RANDOM % 8000)); SITE="http://127.0.0.1:$WEB"
  W config create --dbname=wp --dbuser=root --dbpass= --dbhost="localhost:$T/m.sock" --skip-check >/dev/null 2>&1
  W core install --url="$SITE" --title=Bench --admin_user=owner --admin_password=correct-horse --admin_email=o@bakery.example --skip-email >/dev/null 2>&1 || { echo "WordPress did not install"; exit 1; }
  # as on a WASP VM: cron runs from the host, and no page waits for the internet
  W config set DISABLE_WP_CRON true --raw >/dev/null 2>&1; W config set WP_HTTP_BLOCK_EXTERNAL true --raw >/dev/null 2>&1
  R wp < "$T/posts.sql" 2>"$T/e" || { echo "posts:"; tail -c 300 "$T/e"; exit 1; }; mariadb-dump --no-defaults -S "$T/m.sock" -u root wp > "$T/site/backup.sql"
  files=$(find "$T/site" -type f | wc -l); mb=$(du -sm "$T/site" | cut -f1); dbmb=$(du -m "$T/site/backup.sql" | cut -f1)
  tar -C "$T/site" -czf "$T/inbox/site.tar.gz" .

  a=$(now); I extract site.tar.gz > "$T/o1" 2>&1; b=$(now); id=$(cat "$T/staging/.latest" 2>/dev/null); [ -n "$id" ] || { echo "unpacking was refused:"; tail -c 1500 "$T/o1"; exit 1; }; t_ex=$(el $a $b)
  a=$(now); I scan "$id" > "$T/o2" 2>&1; b=$(now); t_sc=$(el $a $b)
  a=$(now); printf 'IMPORT\n' | I apply "$id" --force > "$T/o3" 2>&1; b=$(now); t_ap=$(el $a $b)
  [ -d "$T/html/wp-content/uploads" ] || { echo "the import did not complete:"; tail -5 "$T/o3"; exit 1; }
  R -e "CREATE DATABASE restore"; a=$(now); R restore < "$T/site/backup.sql"; b=$(now); t_db=$(el $a $b); R -e "DROP DATABASE restore"
  a=$(now); PATH="$T/bin:$PATH" python3 -I -c 'import resource,subprocess,sys
subprocess.run(sys.argv[1:],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL); print(resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss//1024)' sh "$T/scan.sh" --path "$T/html" yara > "$T/rss"; b=$(now); t_y=$(el $a $b)

  PHP_CLI_SERVER_WORKERS=2 php -d opcache.enable_cli=1 -d opcache.enable=1 -d memory_limit=256M -S "127.0.0.1:$WEB" -t "$T/wp" > "$T/web.log" 2>&1 & WSPID=$!
  for _ in $(seq 1 40); do curl -s -o /dev/null "$SITE/" && break; sleep 0.3; done
  pg() { for _ in $(seq 1 25); do curl -s -o /dev/null -w '%{http_code} %{time_total}\n' "$1"; done | tail -20 | awk '$1!=200{print "bad"; exit} {print $2*1000}' | sort -n | awk '{v[NR]=$1} END{printf "%.0f", v[int((NR+1)/2)]}'; }
  f=$(pg "$SITE/"); s=$(pg "$SITE/?p=$(R wp -e "SELECT MAX(ID) FROM wp_posts WHERE post_type='post'")&x=1"); q=$(pg "$SITE/?s=garden")
  kill $WSPID; wait $WSPID 2>/dev/null; WSPID=""
  tot=$(python3 -c "print(f'{$t_ex+$t_sc+$t_ap+$t_db:.0f}')")
  row="| $z | $files files, $mb MB, database $dbmb MB | $t_ex | $t_sc | $t_ap | $t_db | $tot | $t_y ($(cat "$T/rss") MB) | $f | $s | $q |"; echo "$row"; rows="$rows$row
"
done
{ echo "| Site | Holds | Unpack (s) | Scan (s) | Copy in (s) | Database (s) | Import, all (s) | Signature scan alone (s, memory) | Front page (ms) | A post (ms) | Search (ms) |"
  echo "|---|---|---|---|---|---|---|---|---|---|---|"; printf '%s' "$rows"; echo
  echo "$(nproc) CPU(s) ($(sed -n 's/^model name.*: //p' /proc/cpuinfo | head -1)), $(free -m | awk 'NR==2{print $2}') MB RAM, PHP $(php -r 'echo PHP_VERSION;'), MariaDB $(mariadbd --version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1). Page times: median of 20, after 5 to warm up, no page cache."; } | tee ${MD:+"$MD"}
