#!/bin/sh
# step: say where to see where the site's links to other sites lead now
#
# Run by wasp-upgrade.sh, once, when a VM passes 10.34. Changes nothing: the
# daily check (wp-links.sh destinations --notify, from cron) starts tonight on
# its own. This says how to see it now, and that the registry and page checks
# come from a WASP Hive with LINKCHECK=1, in the upgrade's own output.
R="${WASP_ROOT:-}"
echo "new: where links to other sites lead now (a lapsed domain bought for gambling or adult content):"
echo "  doas wp-links.sh destinations      (daily from tonight; emails when something is found)"
if [ -r "${R}/etc/wp-install/hive.conf" ]; then
  echo "  this VM reports to a WASP Hive: with LINKCHECK=1 in its hive.conf (Hive 10.34) it also checks the registry and each page"
fi
exit 0
