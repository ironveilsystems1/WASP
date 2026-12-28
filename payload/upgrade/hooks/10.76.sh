#!/bin/sh
# step: the 8G address rules match whole names: "pma" no longer refuses a page called chapman, ".log" no longer a picture called my.logo.png
#
# 10.76. Two conditions in /home/wpuser/wp/htaccess/.htaccess, replaced where
# they stand exactly as WASP wrote them, switched on or off. The file is written
# in place: it is mounted into the container by itself, and a renamed copy would
# leave the container on the old one. Apache reads it at each request.
F="${WASP_ROOT:-}/home/wpuser/wp/htaccess/.htaccess"
[ -f "$F" ] || { echo "no .htaccess here; skipped"; exit 0; }
T=$(mktemp) || exit 0
OLDE='(\.(asp|bak|cfg|cgi|config|dat|dll|exe|git|gz|hta|ini|jsp|log|old|orig|sql|svn|swp|tar|tgz|zip))' NEWE='(/\.(git|svn|ht)|\.(aspx?|bak|cfg|cgi|config|dat|dll|exe|gz|ini|jspx?|log|old|orig|sql|sqlite3?|swp|tar|tgz|zip)[0-9~_-]*(\.(txt|gz|bz2|xz|php|html?|[0-9]+))?(/|$))' \
OLDP='(phpmyadmin|myadmin|pma|mysql)' NEWP='(/phpmyadmin|/(myadmin|pma|mysql|mysqladmin|mysql-admin)[0-9._-]*(\.php)?(/|$))' \
awk 'BEGIN { a[1] = ENVIRON["OLDE"]; b[1] = ENVIRON["NEWE"]; a[2] = ENVIRON["OLDP"]; b[2] = ENVIRON["NEWP"] }
  /RewriteCond %\{REQUEST_URI\}/ { for (i = 1; i <= 2; i++) if ((k = index($0, " " a[i] " ")) > 0) $0 = substr($0, 1, k) b[i] substr($0, k + 1 + length(a[i])) }
  { print }' "$F" > "$T"
if [ ! -s "$T" ] || [ "$(wc -l < "$T")" != "$(wc -l < "$F")" ]; then
  echo "the 8G rules could not be read; left alone"
elif cmp -s "$T" "$F"; then
  echo "the 8G address rules are not WASP's older ones; left alone"
else
  cp -p "$F" "$F.bak-10.76" && cat "$T" > "$F" && echo "the 8G address rules match whole names now (previous file: .htaccess.bak-10.76)"
fi
rm -f "$T"
exit 0
