#!/usr/bin/env bash
# =============================================================================
# test-import-critical-paths.sh — a CRITICAL file stays out, whatever the format
# =============================================================================
# 10.57. 10.55 fixed a backdoor inside a plugin being imported, and tested it on
# one archive shape. Here the same site, with one backdoor in a plugin and one in
# a theme, comes in through every format wp-import.sh takes: a tar.gz, a zip, a
# cPanel export (nested), two separate files (also what a live pull leaves in
# the inbox), an UpdraftPlus set and a .wpress. For each: the scan calls it
# CRITICAL, apply without --force refuses, apply with --force leaves both
# files out, keeps them as evidence, and brings the rest of the site in.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo "CRITICAL files stay out of the site, through every import format"
for t in yara python3 php unzip; do command -v $t >/dev/null 2>&1 || { echo "  SKIPPED: needs $t"; exit 0; }; done
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/inbox" "$T/staging" "$T/etc" "$T/scan-state" "$T/quar"
for s in chown stty logger; do printf '#!/bin/sh\nexit 0\n' > "$T/bin/$s"; done
cat > "$T/bin/podman" <<'STUB'
#!/usr/bin/env bash
# The .wpress reader runs in a container on a VM; the same PHP runs here.
if [[ "$*" == *reader.php* ]]; then
  a=""; o=""; r=""; args=()
  while [ $# -gt 0 ]; do
    case "$1" in
      -v) case "$2" in
            *:/wasp/reader.php:ro) r="${2%%:*}" ;;
            *:/wasp/archive.wpress:ro) a="${2%%:*}" ;;
            *:/wasp/out/files) o="${2%%:*}"; o="${o%/files}" ;;
          esac; shift ;;
      /wasp/reader.php) shift
          for x in "$@"; do x="${x//\/wasp\/archive.wpress/$a}"; args+=("${x//\/wasp\/out/$o}"); done
          exec php "$r" "${args[@]}" ;;
    esac
    shift
  done
fi
# Like podman -i: anything given on standard input is read.
case "$*" in
  *WORDPRESS_TABLE_PREFIX*) printf 'wp_' ;;
  *stranded*|*'-N -B'*) [ -t 0 ] || cat >/dev/null; echo 'stranded-remaining:0' ;;
  *'ps '*) echo wordpress ;;
  *) [ -t 0 ] || cat >/dev/null ;;
esac
exit 0
STUB
printf '#!/bin/sh\nexit 0\n' > "$T/ok.sh"; chmod +x "$T/bin/"* "$T/ok.sh"
printf 'WP_DOMAIN=new.example\nWP_SCHEME=https\n' > "$T/etc/vars.sh"; : > "$T/etc/pinned.env"
N='/^if \[ "\$(id -u)" -ne 0 \]; then$/,/^fi$/d'
sed -e "$N" -e "s#/etc/wp-install/#$T/etc/#g" -e "s#^QUARANTINE=.*#QUARANTINE=$T/quar#" -e "s#^STATE=.*#STATE=$T/scan-state#" \
    -e "s#^RULES=.*#RULES=$REPO/payload/malware/wp-malware.yar#" -e "s#^RULES_UPLOADS=.*#RULES_UPLOADS=$REPO/payload/malware/wp-malware-uploads.yar#" \
    -e "s#^RULES_PHP=.*#RULES_PHP=$REPO/payload/malware/wp-malware-php.yar#" -e "s#/usr/local/bin/wp-[pfn][a-z]*.sh#$T/nope#g" \
    "$REPO/payload/bin/wp-malware-scan.sh" > "$T/scan.sh"; chmod +x "$T/scan.sh"
sed -e 's#^  if command -v doas.*##' -e "$N" -e "s#/etc/wp-install/#$T/etc/#g" -e "s#^INBOX=.*#INBOX=$T/inbox#" -e "s#^STAGING=.*#STAGING=$T/staging#" \
    -e "s#^WP_ROOT=.*#WP_ROOT=$T/html#" -e "s#/usr/local/bin/wp-malware-scan.sh#$T/scan.sh#g" -e "s#/usr/local/bin/wp-db-backup.sh#$T/ok.sh#g" \
    -e "s#/usr/local/bin/wp-plugins.sh#$T/ok.sh#g" -e "s#^THREATS=.*#THREATS=$REPO/payload/bin/wasp-threats.sh#" \
    -e "s#^WPRESS_READER=.*#WPRESS_READER=$REPO/payload/lib/wasp-wpress-reader.php#" "$REPO/payload/bin/wp-import.sh" > "$T/imp.sh"
export THREATS="$REPO/payload/bin/wasp-threats.sh"
I() { PATH="$T/bin:${WASP_TEST_TOOLS:+$WASP_TEST_TOOLS:}$PATH" ${WASP_TEST_SH:-sh} "$T/imp.sh" "$@" 2>&1; }

# The site, once, then packed every way. The backdoors are inert: never run.
B1=wp-content/plugins/pro/vendor/index.php; B2=wp-content/themes/shop/inc/cache.php
S="$T/site"; mkdir -p "$S/wp-includes" "$S/wp-content/uploads/2026" "$S/${B1%/*}" "$S/${B2%/*}"
printf '<?php $wp_version = "7.2";\n' > "$S/wp-includes/version.php"; printf 'jpg' > "$S/wp-content/uploads/2026/a.jpg"
printf '<?php /* Plugin Name: Pro */\n' > "$S/wp-content/plugins/pro/pro.php"; printf '/* Theme Name: Shop */\n' > "$S/wp-content/themes/shop/style.css"
printf '<?php eval($_POST["x"]);\n' > "$S/$B1"; printf '<?php eval($_POST["y"]);\n' > "$S/$B2"
printf "CREATE TABLE \`wp_options\` (option_id int);\nINSERT INTO \`wp_options\` VALUES (1,'siteurl','https://old.example','yes');\n-- Dump completed on 2026-12-01 10:00:00\n" > "$T/db.sql"
cat > "$T/pack.py" <<'PY'
import sys, os, zipfile, gzip
kind, s, out, sql = sys.argv[1:5]
files = [os.path.relpath(os.path.join(d, f), s) for d, _, fs in os.walk(s) for f in fs]
if kind == "zip":
    with zipfile.ZipFile(out + "/site.zip", "w", zipfile.ZIP_DEFLATED) as z:
        for f in files: z.write(os.path.join(s, f), f)
        z.write(sql, "backup.sql")
else:
    p = out + "/backup_2026-12-01-0300_Shop_0a1b2c3d4e5f"
    for part in ("plugins", "themes", "uploads"):
        with zipfile.ZipFile(p + "-" + part + ".zip", "w") as z:
            for f in files:
                if f.startswith("wp-content/" + part + "/"): z.write(os.path.join(s, f), f[len("wp-content/"):])
    with zipfile.ZipFile(p + "-others.zip", "w") as z: z.writestr("index.php", "<?php // Silence is golden.\n")
    with gzip.open(p + "-db.gz", "wb") as g: g.write(open(sql, "rb").read())
PY
cat > "$T/wpress.php" <<'PHP'
<?php
function e($p,$c){return pack('a255a14a12a4088a8',basename($p),(string)strlen($c),'1700000000',dirname($p),hash('crc32b',$c)).$c;}
[$x,$s,$out]=$argv; $b=e('package.json',json_encode(['SiteURL'=>'https://old.example','HomeURL'=>'https://old.example','Plugin'=>['Version'=>'7.112'],
 'WordPress'=>['Version'=>'7.2'],'Database'=>['Prefix'=>'wp_'],'Plugins'=>['pro/pro.php'],'Template'=>'shop','Stylesheet'=>'shop']));
foreach(new RecursiveIteratorIterator(new RecursiveDirectoryIterator("$s/wp-content",FilesystemIterator::SKIP_DOTS)) as $f) $b.=e(substr($f,strlen("$s/wp-content/")),file_get_contents($f));
$b.=e('database.sql',"INSERT INTO `SERVMASK_PREFIX_options` VALUES (1,'siteurl','https://old.example','yes');\n");
file_put_contents($out,$b.pack('a255a14a4100a8','',(string)strlen($b),'',hash('crc32b',$b)));
PHP
_make() {
  case "$1" in
    tar.gz) cp "$T/db.sql" "$S/backup.sql"; tar -czf "$T/inbox/site.tar.gz" -C "$S" .; rm "$S/backup.sql"; A=site.tar.gz ;;
    zip) python3 -I "$T/pack.py" zip "$S" "$T/inbox" "$T/db.sql"; A=site.zip ;;
    cPanel) mkdir -p "$T/acct/shop"; cp -a "$S" "$T/acct/shop/public_html"; cp "$T/db.sql" "$T/acct/shop/"; tar -czf "$T/inbox/cpmove.tar.gz" -C "$T/acct" shop; rm -rf "$T/acct"; A=cpmove.tar.gz ;;
    two-files) tar -czf "$T/inbox/shop-files.tar.gz" -C "$S" .; gzip -c "$T/db.sql" > "$T/inbox/shop-db.sql.gz"; A=shop-files.tar.gz ;;
    UpdraftPlus) python3 -I "$T/pack.py" updraft "$S" "$T/inbox" "$T/db.sql"; A=backup_2026-12-01-0300_Shop_0a1b2c3d4e5f ;;
    .wpress) php "$T/wpress.php" "$S" "$T/inbox/shop.wpress"; A=shop.wpress ;;
  esac
}
for k in tar.gz zip cPanel two-files UpdraftPlus .wpress; do
  rm -rf "$T/inbox"/* "$T/staging" "$T/html"; mkdir -p "$T/staging" "$T/html/wp-content"
  _make "$k"
  o=$(I extract "$A"); id=$(cat "$T/staging/.latest" 2>/dev/null)
  [ -n "$id" ] || { _f "$k: extract" "$o"; continue; }
  [ "$k" = two-files ] && I add-db "$id" shop-db.sql.gz >/dev/null
  o=$(I scan "$id"); n=$(grep -c '^CRITICAL' "$T/staging/$id/meta/file-findings.tsv" 2>/dev/null)
  [ "${n:-0}" -ge 2 ] && _p "$k: the scan calls both backdoors CRITICAL" || _f "$k: scan" "$(printf '%s' "$o" | tail -15)"
  o=$(printf 'IMPORT\n' | I apply "$id"); rc=$?
  [ "$rc" = 2 ] && [ ! -e "$T/html/wp-content/plugins" ] && _p "$k: refused without --force, nothing copied" || _f "$k: gate" "rc=$rc $(printf '%s' "$o" | tail -4)"
  o=$(printf 'IMPORT\n' | I apply "$id" --force); rc=$?
  h="$T/html/wp-content"
  left=$(grep -rl 'eval(' "$T/html" 2>/dev/null)
  [ -z "$left" ] && _p "$k: with --force, neither is in the site" || _f "$k: IMPORTED" "$left"
  [ -f "$h/plugins/pro/pro.php" ] && [ -f "$h/themes/shop/style.css" ] && [ -f "$h/uploads/2026/a.jpg" ] && _p "$k: the rest of the site is" || _f "$k: site" "rc=$rc $(printf '%s' "$o" | tail -12)"
  q="$T/staging/$id/quarantined/critical"
  [ -f "$q/$B1" ] && [ -f "$q/$B2" ] && _p "$k: both kept as evidence, paths intact" || _f "$k: evidence" "$(find "$T/staging/$id" -type f | head)"
done
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"; [ "$FAIL" = 0 ]
