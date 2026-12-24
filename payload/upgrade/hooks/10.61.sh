#!/bin/sh
# step: CrowdSec and its blocker stay up; curl present on every VM
#
# 10.61. The blocker exits for good when CrowdSec does not answer at once, and
# nothing started it again. curl came only with the country filter, though
# upgrades, alerts and imports use it.
R="${WASP_ROOT:-}"; C="${R}/etc/conf.d/cs-firewall-bouncer"; n=0
if ! command -v curl >/dev/null 2>&1; then
  if apk add --no-cache curl >/dev/null 2>&1; then echo "curl installed"; n=1
  else echo "NOTE: curl could not be installed. Later: doas apk add curl"; fi
fi
# Only where this VM does its own blocking: one behind a proxy reports upstream.
if [ -e "${R}/etc/runlevels/default/cs-firewall-bouncer" ]; then
  if ! grep -q '^supervisor=supervise-daemon' "$C" 2>/dev/null; then
    [ -s "$C" ] && cp -p "$C" "$C.pre-10.61"
    mkdir -p "${R}/etc/conf.d"
    { [ -s "$C" ] && cat "$C"
      printf '\n# WASP (10.61): started again whenever it stops\nrc_after="crowdsec-container"\nsupervisor=supervise-daemon\nrespawn_delay=5\nrespawn_max=0\n'
    } > "$C.new" && cat "$C.new" > "$C" && rm -f "$C.new" || exit 1
    n=1
    # Stopped the way it was started, then started the new way.
    if [ -z "$R" ]; then
      pkill -f '^/usr/bin/crowdsec-firewall-bouncer' 2>/dev/null; sleep 2
      rc-service cs-firewall-bouncer zap >/dev/null 2>&1
      rc-service cs-firewall-bouncer start >/dev/null 2>&1; sleep 6
      if nft list table ip crowdsec >/dev/null 2>&1; then echo "the CrowdSec blocker is running, and starts again if it stops"
      else echo "NOTE: the CrowdSec blocker has no table in the firewall. See: tail /var/log/crowdsec-firewall-bouncer.log"; fi
    fi
  fi
fi
# Stopping WordPress no longer takes CrowdSec down with it.
S="${R}/etc/init.d/crowdsec-container"
if grep -q '^  need net wp-container$' "$S" 2>/dev/null; then
  sed -i 's/^  need net wp-container$/  need net/' "$S" && echo "CrowdSec keeps running when WordPress is restarted"; n=1
  [ -n "$R" ] || rc-update -u >/dev/null 2>&1
fi
# AppSec on: its own test asks for a rule the ruleset did not load.
A="${R}/opt/crowdsec/config/appsec-configs/wasp-appsec-light.yaml"
if [ -f "$A" ] && ! grep -q 'appsec-generic-' "$A"; then
  sed -i 's|^  - crowdsecurity/generic-\*.*|&\n  - crowdsecurity/appsec-generic-*|' "$A" && echo "AppSec's test rule is loaded from the next CrowdSec start"; n=1
fi
[ "$n" = 1 ] || echo "nothing to change"
exit 0
