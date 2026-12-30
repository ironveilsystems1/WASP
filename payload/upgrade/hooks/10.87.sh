#!/bin/sh
# step: the security header says where a page's forms may send, and which address its links start from (form-action, base-uri)
#
# Run by wasp-upgrade.sh, once, when a VM passes 10.87. Adds two directives to
# the header lines WASP wrote, before frame-ancestors, where wp-hardening.sh
# embeds writes them too. Everything else on those lines stays, hand-made
# exceptions included; a line that names either already, or has no
# frame-ancestors, is left alone. Forms may still send to any https address.
# Keeps a copy, asks Apache first, puts the old file back if Apache refuses,
# and restarts WordPress (10-20 seconds). Safe to repeat.
CONF="${WASP_ROOT:-}/home/wpuser/wp/apache-conf/wp-security.conf"
[ -f "$CONF" ] || { echo "no wp-security.conf here; skipped"; exit 0; }
_new=$(mktemp) || exit 1
sed "/^[[:space:]]*Header[[:space:]]*always[[:space:]]*set[[:space:]]*Content-Security-Policy/{
/form-action/b
/base-uri/b
s/; frame-ancestors /; base-uri 'self'; form-action 'self' https:; frame-ancestors /
}" "$CONF" > "$_new" || { rm -f "$_new"; echo "could not read ${CONF}; nothing changed"; exit 1; }
if cmp -s "$_new" "$CONF"; then rm -f "$_new"; echo "already in place, or the header was written by hand; nothing to do"; exit 0; fi
_bak="${CONF}.bak-10.87"
cp -p "$CONF" "$_bak" || { rm -f "$_new"; echo "could not keep a copy of ${CONF}; nothing changed"; exit 1; }
# In place: the container is given this one file and reads it by inode.
cat "$_new" > "$CONF"; rm -f "$_new"
if ! podman exec wordpress apache2ctl -t >/dev/null 2>&1; then
  cat "$_bak" > "$CONF"
  echo "Apache did not accept the new header, or WordPress is not running; the previous file is back. Later: doas wp-hardening.sh embeds apply"
  exit 1
fi
podman restart wordpress >/dev/null 2>&1 || { echo "the header is written, but WordPress did not restart: doas podman restart wordpress"; exit 1; }
echo "added; forms may send to this site and to any https address. A form that sends over plain http stops: doas wp-hardening.sh embeds scan"
