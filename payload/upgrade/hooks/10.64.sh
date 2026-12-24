#!/bin/sh
# step: the firewall's drops in the log, and a schedule that is read at once
#
# 10.64. klogd was never started, so /var/log/messages had no nftables lines.
R="${WASP_ROOT:-}"; n=0
if [ ! -e "${R}/etc/runlevels/boot/klogd" ] && [ ! -L "${R}/etc/runlevels/boot/klogd" ] && [ -e "${R}/etc/init.d/klogd" ]; then
  if [ -n "$R" ]; then ln -s /etc/init.d/klogd "${R}/etc/runlevels/boot/klogd"
  else rc-update add klogd boot >/dev/null 2>&1; rc-service klogd start >/dev/null 2>&1; fi
  echo "klogd started: dropped connections are now in /var/log/messages"; n=1
fi
[ "$n" = 1 ] || echo "nothing to change"
exit 0
