#!/usr/bin/env bash
# =============================================================================
# test-8g-rules.sh — what the 8G address rules refuse, on a real Apache (10.76)
# =============================================================================
# The .htaccess stage 04 writes, and the 10.75 one after its upgrade step, under
# a real Apache: attacks refused, ordinary names served. A page about a person
# called Chapman answered 403 until 10.76, because "pma" is in the name.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo "The 8G address rules"
AP=$(command -v apache2 2>/dev/null || command -v httpd 2>/dev/null || ls /usr/sbin/apache2 2>/dev/null)
MODS=/usr/lib/apache2/modules; ls /usr/lib/apache2/modules/mod_rewrite.so >/dev/null 2>&1 || MODS=/var/www/modules
T=$(mktemp -d); trap 'kill $(cat "$T/pid" 2>/dev/null) 2>/dev/null; rm -rf "$T"' EXIT
mkdir -p "$T/new/home/wpuser/wp/htaccess" "$T/old/home/wpuser/wp/htaccess"
N="$T/new/home/wpuser/wp/htaccess/.htaccess" O="$T/old/home/wpuser/wp/htaccess/.htaccess"
sed -n "/8GEOF'\$/,/^8GEOF\$/p" "$REPO/payload/stages/04-apache-hardening.sh" | sed '1d;$d' > "$N"
grep -q '8G FIREWALL' "$N" || { _f "the rules were not found in stage 04"; exit 1; }

# The upgrade step, on the file as 10.75 had it.
awk -v F="$REPO/test/fixtures/htaccess-uri-10.75" 'BEGIN { getline a < F; getline b < F } /RewriteCond %\{REQUEST_URI\} \(\/\\\.\(git/ { print a; next } /RewriteCond %\{REQUEST_URI\} \(\/phpmyadmin/ { print b; next } { print }' "$N" > "$O"; cp "$O" "$T/orig"
# -U0: BusyBox's diff has only the unified form (10.79; this failed on Alpine).
[ "$(diff -U0 "$N" "$O" | grep -c '^+ ')" = 2 ] || _f "the 10.75 file could not be made" "$(diff "$N" "$O")"
_hook() { # shell label
  cp "$T/orig" "$O"; i=$(stat -c %i "$O"); WASP_ROOT="$T/old" $1 "$REPO/payload/upgrade/hooks/10.76.sh" > "$T/h" 2>&1
  cmp -s "$N" "$O" && cmp -s "$T/orig" "$O.bak-10.76" && [ "$(stat -c %i "$O")" = "$i" ] && _p "$2: the upgrade step gives the new rules, in place, and keeps the old file" || _f "$2: hook" "$(cat "$T/h"; diff "$N" "$O")"
  WASP_ROOT="$T/old" $1 "$REPO/payload/upgrade/hooks/10.76.sh" | grep -q 'left alone' && cmp -s "$N" "$O" && _p "$2: ...a second run changes nothing" || _f "$2: twice"
  sed 's/^  Rewrite/# 8G DISABLED   Rewrite/' "$T/orig" > "$O"; WASP_ROOT="$T/old" $1 "$REPO/payload/upgrade/hooks/10.76.sh" >/dev/null; [ "$(grep -c '^# 8G DISABLED ' "$O")" = "$(grep -c '^  Rewrite' "$N")" ] && grep -q '/phpmyadmin' "$O" && _p "$2: ...rules that are switched off stay off" || _f "$2: disabled"
}
_hook sh host; BB="${BUSYBOX:-$(command -v busybox || true)}"
if [ -n "$BB" ]; then mkdir "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done; PATH="$T/bb:$PATH" _hook "$T/bb/sh" busybox; fi

if [ -z "$AP" ] || [ ! -f "$MODS/mod_rewrite.so" ]; then echo "  SKIPPED: no Apache here for the addresses"; echo "  8g rules: ${PASS} passed, ${FAIL} failed"; [ "$FAIL" = 0 ]; exit; fi
P=$((20000 + RANDOM % 9000)); mkdir -p "$T/w/new" "$T/w/old"; cp "$N" "$T/w/new/.htaccess"; cp "$T/orig" "$T/w/old/.htaccess"
for d in new old; do printf '\nRewriteEngine On\nRewriteRule !^ok$ ok [L]\n' >> "$T/w/$d/.htaccess"; echo served > "$T/w/$d/ok"; done; chmod -R a+rX "$T"
{ echo "ServerName t"; echo "PidFile $T/pid"; echo "ErrorLog $T/err"; echo "DocumentRoot $T/w"
  for m in mpm_event authn_core authz_core rewrite unixd; do f="$MODS/mod_$m.so"; [ -f "$f" ] && echo "LoadModule ${m}_module $f"; done
  echo "Listen 127.0.0.1:$P"; echo "Listen 127.0.0.1:$((P+1))"; [ "$(id -u)" = 0 ] && echo "User nobody"
  for d in new old; do [ $d = new ] && q=$P || q=$((P+1)); printf '<VirtualHost 127.0.0.1:%s>\nDocumentRoot %s/w/%s\n<Directory %s/w/%s>\nAllowOverride All\nOptions FollowSymLinks\nRequire all granted\n</Directory>\n</VirtualHost>\n' "$q" "$T" "$d" "$T" "$d"; done; } > "$T/c"
"$AP" -f "$T/c" 2>"$T/start" || { _f "Apache did not start" "$(cat "$T/start" "$T/err" 2>/dev/null | tail -3)"; echo "  8g rules: ${PASS} passed, ${FAIL} failed"; exit 1; }
sleep 1; C() { curl -s -o /dev/null -w '%{http_code}' --path-as-is -A Mozilla/5.0 "http://127.0.0.1:$1$2"; }
GOOD="/paul-chapman/ /index.php/paul-chapman/ /pic-72-Paul-Chapman-.png /shipman-award/ /wp-content/uploads/2026/my.logo.png /a.original.jpg /jquery.dataTables.min.js /theme.config.min.js /app.data.js /mysqli-tips/ /learn-mysql-basics/ /wp-content/uploads/report.golden.pdf /catalog/ /hot.tarts/ /john.oldham/ /v1.gzipped.css /"
bad=""; was=0; for u in $GOOD; do [ "$(C "$P" "$u")" = 200 ] || bad="$bad $u"; [ "$(C $((P+1)) "$u")" = 403 ] && was=$((was+1)); done
[ -z "$bad" ] && [ "$was" -ge 10 ] && _p "17 ordinary addresses are served ($was of them were refused before)" || _f "ordinary addresses" "refused:$bad / before: $was"
EVIL="/phpmyadmin/ /phpMyAdmin/index.php /phpmyadmin5/ /PMA/ /pma2020/ /pma.php /blog/pma/ /mysql/ /mysqladmin/ /mysql-admin/ /myadmin/ /wp-config.php /wp-config.php.bak /wp-config-sample.php /.git/config /.git/HEAD /.gitignore /.svn/entries /.htaccess /.htpasswd /backup.sql /backup.sql.gz /site.tar.gz /db.sql.bz2 /dump.sql.zip /debug.log /wp-content/debug.log /error.log.1 /error.log-20261227 /index.php.old /index.php.bak /index.php.orig /x.php.swp /settings.ini /web.config /shell.aspx /cmd.jsp /cmd.jspx /a.cgi /a.cfg /a.exe /data.sqlite /data.sqlite3 /site.zip /index.old.php /old.bak/x /etc/passwd /wp-content/uploads/x.php /webshell.txt"
open=""; n=0; for u in $EVIL; do n=$((n+1)); [ "$(C "$P" "$u")" = 403 ] || open="$open $u"; done
[ -z "$open" ] && _p "$n addresses attackers ask for are refused" || _f "let through" "$open"
echo "  8g rules: ${PASS} passed, ${FAIL} failed"; [ "$FAIL" = 0 ]
