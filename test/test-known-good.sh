#!/usr/bin/env bash
# =============================================================================
# test-known-good.sh — a file nobody published is found whatever is in it
# =============================================================================
# The real wasp-known-good.sh and wp-malware-scan.sh over a small site, with
# wordpress.org stood in by a curl that serves the documented answers: a
# checksum list per plugin version, zips, 404 for what it does not have, and no
# answer at all. Every planted file here is harmless text: the point is that it
# is found without a rule.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; SH="${WASP_TEST_SH:-sh}"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo ""; echo "Known good: files compared with their published copies"
for c in yara jq unzip python3; do command -v $c >/dev/null 2>&1 || { _f "$c is required"; exit 1; }; done
[ "$(id -u)" -eq 0 ] || { _f "must run as root"; exit 1; }

H="$T/html"; W="$H/wp-content"
mkdir -p "$T/org" "$T/bin" "$T/rules" "$T/state" "$T/staged/mu-plugins" "$T/pristine/wp-includes" "$T/pristine/wp-admin" "$H" \
  "$W/uploads" "$W/mu-plugins" "$W/languages"
cp "$REPO"/payload/malware/*.yar "$T/rules/"
printf '<?php\n$wp_version = "7.2";\n' > "$T/pristine/wp-includes/version.php"
printf '<?php\n// load\n' > "$T/pristine/wp-includes/load.php"; printf '<?php\n// index\n' > "$T/pristine/index.php"
printf '<?php\n// admin\n' > "$T/pristine/wp-admin/admin.php"
mkdir -p "$T/pristine/wp-admin/includes" "$T/pristine/wp-includes/js"; echo 'jq()' > "$T/pristine/wp-includes/js/jquery.js"
printf '<?php\n$_old_files = array(\n\t%s,\n\t%s,\n);\n' "'wp-includes/class-old.php'" "'wp-includes/js/form/'" > "$T/pristine/wp-admin/includes/update-core.php"
mkdir -p "$T/pristine/wp-content/themes/bundled"; printf '<?php\n// b\n' > "$T/pristine/wp-content/themes/bundled/functions.php"; printf '/*\nTheme Name: B\nVersion: 1.6\n*/\n' > "$T/pristine/wp-content/themes/bundled/style.css"
cp -r "$T/pristine/." "$H/"

_pl() {  # <folder> <name> <version>
  mkdir -p "$W/plugins/$1/inc"
  printf '<?php\n/**\n * Plugin Name: %s\n * Version: %s\n */\n' "$2" "$3" > "$W/plugins/$1/$1.php"
  printf '<?php\nfunction %s_a() { $x = curl_exec( $h ); file_put_contents( $f, $x ); }\n' "$1" > "$W/plugins/$1/inc/a.php"
  printf 'console.log("%s");\n' "$1" > "$W/plugins/$1/app.js"
}
_publish() {  # <folder> <version>: what is there now becomes the published copy
  python3 -I - "$W/plugins/$1" "$T/org/plugin-checksums_$1_$2.json" "$T/org/plugin_$1.$2.zip" "$1" "${3:-}" <<'PY'
import hashlib, json, os, sys, zipfile
d, out, z, slug, omit = sys.argv[1:]
files = {}
with zipfile.ZipFile(z, "w") as zf:
    for r, _, fs in os.walk(d):
        for f in fs:
            p = os.path.join(r, f); rel = os.path.relpath(p, d); zf.write(p, f"{slug}/{rel}")
            if rel != omit:
                h = hashlib.sha256(open(p, "rb").read()).hexdigest()
                files[rel] = {"md5": "0", "sha256": [h, "f" * 64] if rel.startswith("inc/") else h}
json.dump({"plugin": slug, "files": files}, open(out, "w"))
PY
  : > "$T/org/plugin_$1.zip"
}
_pl shop Shop 2.0; _publish shop 2.0
_pl gappy Gappy 1.1; printf '<?php\n// in the zip, not in the list\n' > "$W/plugins/gappy/inc/omitted.php"; _publish gappy 1.1 inc/omitted.php
_pl paid "Paid Pro" 4.0
_pl liar Liar 1.0; _publish liar 1.0; sed -i 's/1\.0/9.9/' "$W/plugins/liar/liar.php"
_pl quiet Quiet 1.0; : > "$T/org/down_quiet"
mkdir -p "$W/plugins/cache-x" "$W/themes/sea"; printf '<?php\n// hello\n' > "$W/plugins/cache-x/x.php"; printf '<?php\n// Silence is golden.\n' > "$W/plugins/index.php"
printf '/*\nTheme Name: Sea\nVersion: 3.2\n*/\n' > "$W/themes/sea/style.css"; printf '<?php\n// theme\n' > "$W/themes/sea/functions.php"
(cd "$W/themes" && python3 -I -c 'import zipfile,os
z=zipfile.ZipFile("'"$T"'/org/theme_sea.3.2.zip","w")
for r,_,fs in os.walk("sea"):
    for f in fs: z.write(os.path.join(r,f))')
mkdir -p "$T/staged/themes"; cp -a "$REPO/payload/themes/wasp-starter" "$T/staged/themes/"; cp -a "$REPO/payload/themes/wasp-starter" "$W/themes/"
printf '<?php\n// ours\n' > "$T/staged/mu-plugins/10-wasp-site.php"; cp "$T/staged/mu-plugins/10-wasp-site.php" "$W/mu-plugins/"

cat > "$T/bin/curl" <<STUB
#!/bin/sh
o=/dev/null; u=""; echo "\$*" >> "$T/curl.log"
while [ \$# -gt 0 ]; do case "\$1" in -o) o=\$2; shift 2 ;; -w|--proto|--proto-redir|--max-time|--max-filesize) shift 2 ;; https://*) u=\$1; shift ;; *) shift ;; esac; done
[ -e "$T/org/offline" ] && { printf 000; exit 6; }
case "\$u" in *quiet*) [ -e "$T/org/down_quiet" ] && { printf 503; exit 0; } ;; esac
k=\$(printf '%s' "\$u" | sed 's#^https://downloads.wordpress.org/##; s#/#_#g')
if [ -e "$T/org/\$k" ]; then [ "\$o" = /dev/null ] || cp "$T/org/\$k" "\$o"; printf 200; else printf 404; fi
STUB
cat > "$T/bin/podman" <<STUB
#!/bin/sh
case "\$1" in inspect) echo wordpress:test ;; run) cd "$T/pristine" && find . \( -name '*.php' -o -name '*.js' \) -type f -exec md5sum {} + ;; *) exit 1 ;; esac
STUB
chmod +x "$T/bin/"*
sed -e "s#^WP_ROOT=.*#WP_ROOT=$H#" -e "s#^RULES=.*#RULES=$T/rules/wp-malware.yar#" -e "s#^RULES_UPLOADS=.*#RULES_UPLOADS=$T/rules/wp-malware-uploads.yar#" \
    -e "s#^RULES_PHP=.*#RULES_PHP=$T/rules/wp-malware-php.yar#" -e "s#^STATE=.*#STATE=$T/state#" -e "s#^QUARANTINE=.*#QUARANTINE=$T/q#" \
    "$REPO/payload/bin/wp-malware-scan.sh" > "$T/scan.sh"
export WASP_KG_ROOT="$H" WASP_KG_STATE="$T/kg" WASP_STAGED_PAYLOAD="$T/staged" KNOWN="$REPO/payload/bin/wasp-known-good.sh"
P2="$T/bin:${WASP_TEST_TOOLS:+$WASP_TEST_TOOLS:}$PATH"; export PATH="$T/bin:$PATH"
_scan() { rm -f "$T/out"; WASP_FINDINGS_OUT="$T/out" PATH="$P2" $SH "$T/scan.sh" "$@" > "$T/log" 2>&1; touch "$T/out"; }
_has() { grep -qF "$1" "$T/out"; }
_is()  { _has "$1" && _p "$2" || _f "$2" "$(cut -f1,2 "$T/out" | sed "s#$W/##" | tr '\n' ';' | cut -c1-900)"; }
_not() { _has "$1" && _f "$2" "$(grep -F "$1" "$T/out" | head -2)" || _p "$2"; }

_scan known
_not "plugins/shop"   "a plugin that is as published says nothing, with one sum per file or several"
_not "plugins/gappy"  "a file the list omits but the zip holds is not called planted"
_not "themes/sea"     "a theme is compared with its zip"
grep -q "bundled 1.6" "$T/log" && _f "a theme that ships with WordPress is called unpublished" || _p "a theme that ships with WordPress is compared with the image, and nothing is said"
_not "wasp-starter"   "WASP's own theme as released says nothing: no rule, no record, no question to wordpress.org"
grep -q wasp-starter "$T/curl.log" && _f "wordpress.org was asked about WASP's theme" || _p "...and wordpress.org is not asked about it"
_not "paid"           "a paid plugin is not a finding"
grep -q "recorded from today" "$T/log" && _p "...it is recorded, and the report says so" || _f "no word about the first record"
_is  "Version its author never published: $W/plugins/liar" "a version WordPress.org never published"
grep -q "did not answer for quiet" "$T/log" && _p "no answer is said, not passed off as clean" || _f "silent about no answer"
_not "plugins/quiet"  "...and its files are not called planted either"
_is  "Folder under plugins without a plugin: $W/plugins/cache-x" "a folder under plugins that is no plugin"
_not "plugins/index.php" "the directory guard is not"

: > "$T/curl.log"; _scan known
grep -v quiet "$T/curl.log" | grep -q . && _f "published lists were fetched again" "$(head -3 "$T/curl.log")" || _p "the second scan asks only for what had no answer"

printf '<?php\n// harmless words\n' > "$W/plugins/shop/inc/class-cache.php"
printf '\n// one more line\n' >> "$W/plugins/shop/inc/a.php"
printf '\n// edited\n' >> "$W/themes/sea/functions.php"
printf '\n// edited\n' >> "$W/plugins/paid/inc/a.php"; printf '<?php\n// new\n' > "$W/plugins/paid/inc/b.php"
printf '<?php\n// words\n' > "$H/wp-includes/class-wp-cache2.php"; printf '<?php\n// words\n' > "$H/radio.php"
printf '\n// edited\n' >> "$W/themes/wasp-starter/functions.php"; printf '<?php\n// words\n' > "$W/themes/wasp-starter/inc/cache.php"
printf 'x()\n' >> "$W/plugins/shop/app.js"
printf 'ndsw()\n' >> "$H/wp-includes/js/jquery.js"; mkdir -p "$H/wp-includes/js/form"
printf '<?php\n// 6.9\n' > "$H/wp-includes/class-old.php"; echo 'v()' > "$H/wp-includes/js/form/view.js"
_scan quick
_is "HIGH	Not part of the published copy: $W/plugins/shop/inc/class-cache.php" "a planted file in a plugin, with nothing suspicious in it"
_is "HIGH	Changed from the published copy: $W/plugins/shop/inc/a.php" "one added line in a published plugin file"
_is "HIGH	Changed from the published copy: $W/plugins/shop/app.js" "...and in its JavaScript"
_is "HIGH	Changed from the published copy: $W/themes/sea/functions.php" "...and in a theme"
_is "HIGH	Changed from the published copy: $W/themes/wasp-starter/functions.php" "...and in WASP's own theme"
_is "HIGH	Not part of the published copy: $W/themes/wasp-starter/inc/cache.php" "...and a file planted in it"
rm -rf "${W:?}/themes/wasp-starter"; cp -a "$REPO/payload/themes/wasp-starter" "$W/themes/"
_is "HIGH	Changed without a new version: $W/plugins/paid/inc/a.php" "a paid plugin's file changed since the first record"
_is "HIGH	Changed without a new version: $W/plugins/paid/inc/b.php" "...and a file added to it"
_is "CRITICAL	Not part of WordPress: $H/wp-includes/class-wp-cache2.php" "a file added to wp-includes, which the core check never looked for"
_is "CRITICAL	Core file MODIFIED: wp-includes/js/jquery.js" "WordPress's own JavaScript changed, where injected redirects go"
_is "SUSPICIOUS	Files of older WordPress versions: $H/wp-includes" "files an update left behind are one line"
_not "Not part of WordPress: $H/wp-includes/class-old.php" "...and not called planted"
_is "SUSPICIOUS	PHP at the top of the site that is not WordPress's: $H/radio.php" "a stranger beside index.php"

# The signature scan knows whose file it is reading.
cat > "$W/plugins/shop/inc/class-cache.php" <<'P'
<?php
$k = base64_decode($_POST['z']); $f = str_rot13($k); if (function_exists($f)) { $f(gzinflate(base64_decode($_COOKIE['a']))); }
P
cp "$W/plugins/shop/inc/class-cache.php" "$W/languages/loose.php"
_scan yara
grep -q "remote_fetch_then_write: $W/plugins/gappy" "$T/out" && _f "a broad rule reported a file identical to its published copy" || _p "a broad rule says nothing about a published file"
grep -q "remote_fetch_then_write: $W/plugins/paid" "$T/out" && _p "...and still does about a paid one" || _f "the paid plugin's match is gone" "$(cut -f1,2 "$T/out" | head -5)"
grep "^CRITICAL" "$T/out" | grep -q "plugins/shop/inc/class-cache.php" && _p "planted AND looks like malware: CRITICAL, so an import keeps it out" || _f "not critical" "$(grep class-cache "$T/out")"
grep -qE "obfuscatedFunctionality|possibleIndicator" "$T/out" && _p "the broad rules run over what nobody vouches for" || _f "the broad rules did not run"
grep -E "obfuscatedFunctionality|possibleIndicator" "$T/out" | grep -qE 'plugins/(gappy|quiet)' && _f "...but also over published or unanswered files" || _p "...and over nothing else"

# An old backup with the infection still in it: said as what it is.
mkdir -p "$W/uploads/old"; { printf 'PK\003\004junk'; cat "$W/plugins/shop/inc/class-cache.php"; echo '<?php eval(base64_decode($_POST["x"]));'; } > "$W/uploads/old/backup.zip"
_scan yara; _is "HIGH	malware_inside_an_archive: $W/uploads/old/backup.zip" "an infected archive is an archive, not a backdoor"
[ "$(grep -c 'malware_inside_an_archive' "$T/out")" = 1 ] && _p "...once, however many of the certain rules match" || _f "archive listed more than once" "$(grep backup.zip "$T/out" | cut -f1,2)"
rm -f "$T/out"; WASP_FINDINGS_OUT="$T/out" $SH "$T/scan.sh" --path "$H" yara >/dev/null 2>&1
_is "CRITICAL	malware_inside_an_archive: $W/uploads/old/backup.zip" "...and kept out of an import"
# An import runs the two checks one after the other over the same tree.
: > "$T/curl.log"; rm -f "$T/map"; WASP_KG_MAP="$T/map" $SH "$T/scan.sh" --path "$H" known > /dev/null 2>&1; [ -s "$T/map" ] && : > "$T/curl.log"
WASP_KG_MAP="$T/map" $SH "$T/scan.sh" --path "$H" yara > /dev/null 2>&1
[ -s "$T/map" ] && [ ! -s "$T/curl.log" ] && _p "the signature scan reads the answer already made" || _f "compared twice"
rm -rf "$W/uploads/old"

# A rule can be wrong about a published file (TCPDF inside GiveWP, 10.67).
echo '<?php eval(base64_decode($_POST["x"]));' > "$W/plugins/gappy/inc/own.php"; rm -f "$T/kg/lists/plugins_gappy"*; _publish gappy 1.1
rm -f "$T/out"; WASP_FINDINGS_OUT="$T/out" PATH="$P2" $SH "$T/scan.sh" --path "$H" yara > /dev/null 2>&1
grep "^CRITICAL" "$T/out" | grep -q "gappy" && _f "an import would take a published file out of its plugin" || _p "a published file is never CRITICAL, so an import keeps it"
grep "^HIGH" "$T/out" | grep -q "gappy/inc/own.php" && _p "...and a match of the strongest rules is still said" || _f "a poisoned release would be silent"
rm "$W/plugins/gappy/inc/own.php"; rm -f "$T/kg/lists/plugins_gappy"*; _publish gappy 1.1 inc/omitted.php

# Deciding what a paid plugin should look like.
$SH "$KNOWN" record plugins/paid > /dev/null && _scan known; _not "plugins/paid" "a reviewed change, recorded, is quiet"
printf 'x' > "$W/uploads/n"; touch "$W/uploads/a
b.php"; _scan known; _is "File name with a line break in it" "a file name with a line break"; rm -f "$W/uploads/a
b.php"
sed -i 's/4\.0/4.1/' "$W/plugins/paid/paid.php"; _scan known
grep -q "paid 4.1 is a new version with no published copy" "$T/log" && _p "a new version of it is named as not checked" || _f "the new version passed in silence"
(cd "$W/plugins" && python3 -I -c 'import zipfile,os
z=zipfile.ZipFile("'"$T"'/v.zip","w")
for r,_,fs in os.walk("paid"):
    for f in fs: z.write(os.path.join(r,f))'); printf '<?php\n// slipped in\n' > "$W/plugins/paid/inc/c.php"
_o=$($SH "$KNOWN" vendor plugins/paid "$T/v.zip"); printf '%s' "$_o" | grep -q "added  $W/plugins/paid/inc/c.php" && _p "the vendor's zip shows what is not in it" || _f "vendor zip" "$_o"

WASP_KG_QUARANTINE="$T/q" $SH "$KNOWN" leftovers --remove > "$T/lo"
grep -q '2 file(s) of older' "$T/lo" && [ ! -e "$H/wp-includes/class-old.php" ] && [ -e "$H/wp-includes/load.php" ] && _p "leftovers are moved away, and nothing else" || _f "leftovers" "$(cat "$T/lo")"

# Another product under a known name; and a site with no way out.
mkdir -p "$W/plugins/twin"; _pl twin Twin 1.0; for i in $(seq 15); do echo "<?php // $i" > "$W/plugins/twin/$i.php"; done; _publish twin 1.0
for i in $(seq 15); do echo "<?php // other $i" > "$W/plugins/twin/$i.php"; done; _scan known
[ "$(grep -c 'plugins/twin/' "$T/out")" = 0 ] && _has "Not the plugin or theme its folder is named after: $W/plugins/twin" && _p "another product under that name is one line, not fifteen" || _f "twin" "$(grep twin "$T/out" | head -3)"
rm -rf "$T/kg/lists"; mkdir "$T/kg/lists"; : > "$T/org/offline"; _scan known
grep "Not part of the published copy\|Changed from" "$T/out" | grep -qv plugins/paid/ && _f "offline: files called planted" "$(grep -v plugins/paid "$T/out" | cut -f1,2 | head -4)" || _p "no way to WordPress.org: nothing is called planted, and it is said"
_is "Not part of the published copy: $W/plugins/paid/inc/c.php" "...while the vendor's zip still answers"
rm -f "$T/org/offline"
# An import being checked must not become the record of this site.
rm -rf "$T/kg/seen"; mkdir "$T/kg/seen"; $SH "$T/scan.sh" --path "$H" known >/dev/null 2>&1
[ -z "$(ls "$T/kg/seen")" ] && _p "a scan of another tree records nothing" || _f "an import was recorded as this site" "$(ls "$T/kg/seen")"
$SH "$KNOWN" status | grep -q "plugins/shop 2.0 .*wordpress.org's published copy" && _p "status names what each is compared with" || _f "status" "$($SH "$KNOWN" status | head -3)"

# Many planted files are not "another product" (a gap a review found in 10.66).
_pl five Five 1.0; for i in 1 2; do echo "<?php // $i" > "$W/plugins/five/$i.php"; done; _publish five 1.0
for i in $(seq 11); do echo "<?php // words $i" > "$W/plugins/five/inc/class-p$i.php"; done; _scan known
[ "$(grep -c "^HIGH	Not part of the published copy: $W/plugins/five/inc/class-p" "$T/out")" = 11 ] && _p "eleven files planted in a five-file plugin are eleven HIGH findings" || _f "a crowd of planted files is played down" "$(grep five "$T/out" | cut -f1,2 | head -3)"
for f in 1.php 2.php inc/a.php; do echo '<?php // other' > "$W/plugins/five/$f"; done; _scan known
_is "HIGH	Not the plugin or theme its folder is named after: $W/plugins/five" "most of the published files replaced: said at HIGH"
_scan known; echo '<?php // later' > "$W/plugins/five/later.php"; _scan known
_is "HIGH	Changed without a new version: $W/plugins/five/later.php" "...and held against its first record from then on"
$SH "$KNOWN" record plugins/five >/dev/null; _scan known; _not "plugins/five" "...until somebody approves it"
echo '<?php // after' > "$W/plugins/five/after.php"; _scan known; _is "Not part of the published copy: $W/plugins/five/after.php" "...and a file added after that is found"

# WASP's own files: by what they are, not by what they are called.
cp "$REPO"/payload/mu-plugins/*.php "$T/staged/mu-plugins/"; cp "$REPO"/payload/mu-plugins/*.php "$W/mu-plugins/"
sed -i 's|WPVM_SLUG_PLACEHOLDER|team-door|g' "$W/mu-plugins/00-wpvm-login-slug.php"
sed -i -e 's|WPVM_MFA_ENFORCE_PLACEHOLDER|1|g' -e 's|WPVM_MFA_GRACE_PLACEHOLDER|7|g' "$W/mu-plugins/03-wpvm-mfa-enforce.php"
mkdir -p "$W/plugins/wasp-transfer"; unzip -p "$REPO/payload/lib/wasp-transfer.zip" wasp-transfer/wasp-transfer.php > "$W/plugins/wasp-transfer/wasp-transfer.php"
export THREATS="$REPO/payload/bin/wasp-threats.sh" WASP_TRANSFER_PLUGIN="$REPO/payload/lib/wasp-transfer.zip"
_scan full; grep -qE "mu-plugins/|wasp-transfer" "$T/out" && _f "the scan reports WASP's own files" "$(grep -E 'mu-plugins/|wasp-transfer' "$T/out" | cut -f1,2 | head -5)" || _p "nothing WASP ships is reported by any layer, this VM's settings filled in"
sed -i "s|'team-door'|'team-door'.eval(\$_GET[1])|" "$W/mu-plugins/00-wpvm-login-slug.php"; echo '// one more line' >> "$W/mu-plugins/05-wasp-contact.php"; echo '<?php // x' > "$W/mu-plugins/09-wasp-event.php"; echo '// y' >> "$W/plugins/wasp-transfer/wasp-transfer.php"
_scan quick
_is "HIGH	WASP's own plugin was changed: $W/mu-plugins/00-wpvm-login-slug.php" "code where the sign-in address goes is a change"
_is "HIGH	WASP's own plugin was changed: $W/mu-plugins/05-wasp-contact.php" "...and so is one more line in another"
_is "mu-plugin not installed by WASP: $W/mu-plugins/09-wasp-event.php" "a name that only looks like ours"
# 10.74: a paid plugin next to its vendor's zip, and what to do, in words.
sed -i 's/4\.1/4.0/' "$W/plugins/paid/paid.php"; rm -rf "$W/plugins/five" "$W/plugins/twin" "$T"/kg/vendor/* "$W/plugins/paid/inc/c.php"
_o=$($SH "$KNOWN" paid); _r=$?; [ "$_r" = 1 ] && printf '%s' "$_o" | grep -q "paid 4.0 has no vendor's zip: WASP knows only the files it found here" && _p "a paid plugin without a zip: said, with what that means" || _f "paid, no zip" "$_r $_o"
(cd "$W/plugins" && rm -f "$T/v.zip" && python3 -I -c 'import zipfile,os
z=zipfile.ZipFile("'"$T"'/v.zip","w")
for r,_,fs in os.walk("paid"):
    for f in fs: z.write(os.path.join(r,f))')
_o=$($SH "$KNOWN" installed plugins/paid "$T/v.zip"); printf '%s' "$_o" | grep -q "paid 4.0: this zip is kept" && _p "a zip installed with install-file is kept as the list" || _f "installed" "$_o"
$SH "$KNOWN" installed plugins/shop "$T/v.zip" | grep -q . && _f "a published plugin took a zip for its list" || _p "...not for a plugin WordPress.org publishes"
# 10.77: install-file read the zip's folder with unzip -Z1, which BusyBox lacks.
_awk=$(sed -n 's/^  _zd=$(unzip -l "$_zip" 2>\/dev\/null | \(awk .*\))$/\1/p' "$REPO/payload/bin/wp-plugins.sh")
_l=$(printf 'Archive:  v.zip\n  Length      Date    Time    Name\n---------  ---------- -----   ----\n        2  12-27-2026 10:00   __MACOSX/x\n        2  12-27-2026 10:00   paid/paid.php\n---------                     -------\n        4                     2 files\n' | eval "$_awk")
[ -n "$_awk" ] && [ "$_l" = paid ] && ! grep -v '^ *#' "$REPO/payload/bin/wp-plugins.sh" | grep -q 'unzip -Z' && _p "...and its folder is found without Info-ZIP" || _f "the zip's folder" "$_l"
_o=$($SH "$KNOWN" paid | grep -A3 paid); printf '%s' "$_o" | grep -q "paid 4.0: every file is as in its vendor's zip" && _p "as its vendor shipped it: one line" || _f "paid clean" "$_o"
_o=$($SH "$KNOWN" fingerprint plugins/paid "$T/v.zip"); [ "$(printf '%s\n' "$_o" | cut -c1-16 | sort -u | wc -l)" = 1 ] && [ "$(printf '%s\n' "$_o" | wc -l)" = 2 ] && $SH "$KNOWN" fingerprint | grep -q "  shop 2.0$" && _p "the fingerprint of a plugin is that of its zip" || _f "fingerprint" "$_o"
echo '// x' >> "$W/plugins/paid/app.js"; [ "$($SH "$KNOWN" fingerprint plugins/paid | cut -c1-16)" != "$(printf '%s' "$_o" | head -1 | cut -c1-16)" ] && _p "...and another one after a change" || _f "fingerprint blind"; sed -i '$d' "$W/plugins/paid/app.js"
for i in 1 2 3; do echo "<?php // $i" > "$W/plugins/paid/extra$i.php"; done; echo '// more' >> "$W/plugins/paid/inc/a.php"
_o=$($SH "$KNOWN" paid); printf '%s' "$_o" | grep -q "This paid plugin has 3 file(s) that are not in its vendor's zip: paid 4.0" && printf '%s' "$_o" | grep -q "has 1 file(s) that differ" && printf '%s' "$_o" | grep -q "wp-content/plugins/paid/extra2.php" \
  && _p "three files too many and one changed: counted and named" || _f "paid drift" "$_o"
_scan known; grep "extra1.php" "$T/out" | grep -q "The vendor's zip of paid 4.0 came without this file" && _p "the scan says whose list it is, not that it was published" || _f "scan wording" "$(grep extra1 "$T/out")"
sed -i 's/4\.0/4.2/' "$W/plugins/paid/paid.php"; _o=$($SH "$KNOWN" paid); printf '%s' "$_o" | grep -q "paid is now 4.2, and the zip WASP has is of 4.0" && _p "updated since: it asks for the new zip" || _f "stale zip" "$_o"
rm -f "$W"/plugins/paid/extra*.php
printf '<?php\n// planted\n' > "$H/wp-admin/z.php"; mkdir -p "$T/q"; _scan quick
_w=$(sed 's/\x1b\[[0-9;]*m//g' "$T/log" | sed -n '/What it means, and what to do/,/Summary/p')
printf '%s' "$_w" | grep -q "CRITICAL: An added file in wp-admin. Only WordPress's own files belong there" && printf '%s' "$_w" | grep -q "timeline --around '$H/wp-admin/z.php'" && printf '%s' "$_w" | grep -q "update nothing yet" \
  && _p "a file added to wp-admin: what it is, what not to do, and the first command" || _f "what now" "$_w"
$SH "$T/scan.sh" --path "$H" known 2>&1 | grep -q "Do not put this copy live" && _p "...in a copy being checked: do not put it live" || _f "what now, import"
$SH "$T/scan.sh" quarantine "$H/wp-admin/z.php" | grep -q "Why: CRITICAL: Not part of WordPress" && _p "quarantine writes down why" || _f "quarantine why" "$(tail -1 "$T/q/manifest.tsv")"
_o=$($SH "$T/scan.sh" quarantined); printf '%s' "$_o" | grep -q "Why:   CRITICAL. An added file in wp-admin" && printf '%s' "$_o" | grep -q "Undo:  doas mv '$T/q/.*' '$H/wp-admin/z.php'" && _p "quarantined: what, why in words, and how to undo it" || _f "quarantined" "$_o"
echo "  known-good: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
