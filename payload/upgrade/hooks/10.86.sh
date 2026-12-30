#!/bin/sh
# step: keep other sites from loading this site's pages as data (Cross-Origin-Resource-Policy)
#
# Run by wasp-upgrade.sh, once, when a VM passes 10.86, after the new tools are
# installed. The header goes on pages only, in the block wp-hardening.sh headers
# owns; where opener isolation was switched off, it stays off with it. Keeps a
# copy of the file, asks Apache first, puts the old one back if Apache refuses,
# and restarts WordPress (10-20 seconds). Safe to repeat.
R="${WASP_ROOT:-}"
CONF="${R}/home/wpuser/wp/apache-conf/wp-security.conf"
TOOL="${R}/usr/local/bin/wp-hardening.sh"
[ -f "$CONF" ] || { echo "no wp-security.conf here; skipped"; exit 0; }
if grep -q '^Header always set Cross-Origin-Resource-Policy "same-origin"' "$CONF"; then echo "already in place; nothing to do"; exit 0; fi
if grep -qx 'coop=off' "${R}/etc/wp-install/headers" 2>/dev/null; then echo "opener isolation is off on this VM; left as it is"; exit 0; fi
[ -x "$TOOL" ] || { echo "wp-hardening.sh is not installed; skipped (run: doas wp-hardening.sh headers apply)"; exit 0; }
if WASP_APACHE_CONF="$CONF" WASP_HEADERS_STATE="${R}/etc/wp-install/headers" "$TOOL" headers apply; then exit 0; fi
echo "the header was not applied; the site is unchanged. Run by hand: doas wp-hardening.sh headers apply"
exit 1
