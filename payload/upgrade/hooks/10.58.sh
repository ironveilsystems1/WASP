#!/bin/sh
# step: one set of guarantees (the "standard" profile removed; Squid required)
#
# 10.58. No tool reads DEPLOYMENT_PROFILE any more. A VM installed as "standard"
# also had a database service that started without its firewall ("use" rather
# than "need" nftables); that is made the same as everywhere else. A VM with no
# Squid is only told: its firewall rules come from the installer, and switching
# the proxy on under a live site would break whatever is not on its list.
R="${WASP_ROOT:-}"; V="${R}/etc/wp-install/vars.sh"; I="${R}/etc/init.d/mariadb-container"; n=0
if grep -q '^DEPLOYMENT_PROFILE=' "$V" 2>/dev/null; then
  sed -i '/^DEPLOYMENT_PROFILE=/d' "$V" && n=$((n + 1))
fi
if grep -qE '^[[:space:]]*use nftables[[:space:]]*$' "$I" 2>/dev/null; then
  sed -i 's/^\([[:space:]]*\)use nftables[[:space:]]*$/\1need nftables/' "$I" || exit 1
  n=$((n + 1)); echo "the database now waits for the firewall, and does not start without it"
fi
if [ -f "$V" ] && ! grep -qE "^EGRESS_PROXY=[\"']?1[\"']?\$" "$V"; then
  echo "NOTE: this VM has no egress proxy (Squid). WordPress can reach any host, and"
  echo "  validate-wordpress.sh now fails for it. Build a new VM and import the site."
fi
[ "$n" -gt 0 ] || echo "nothing to change"
exit 0
