#!/bin/sh
# step: site options (comments, WebP, maintenance page, Umami): say how; change nothing
#
# Run by wasp-upgrade.sh, once, when a VM passes 10.38. The upgrade installs
# 10-wasp-site.php and wasp-site.sh like any other release file. It does NOT
# write site.ini: with no settings file the plugin leaves WordPress exactly
# as it was, so comments that were open stay open and uploads keep their
# format until the operator chooses. (A new install and an import start with
# comments off and WebP on.) This prints the choices and where they live.
R="${WASP_ROOT:-}"
INI="${R}/home/wpuser/wp/secrets/site.ini"

if [ -f "$INI" ]; then
  echo "site options already set on this VM; unchanged (doas wasp-site.sh status)"
  exit 0
fi
echo "New: site options. Nothing on this site has changed. To choose:"
echo "  doas wasp-site.sh comments off     close comments, hide existing ones (kept, not deleted)"
echo "  doas wasp-site.sh webp on          save new JPEG/PNG uploads as WebP (originals kept)"
echo "  doas wasp-site.sh maintenance on   a 'back soon' page for visitors; editors still see the site"
echo "  doas wasp-site.sh analytics umami <script-url> <website-id>   visitor statistics, no cookies"
echo "  or: wasp-menu -> Change the website"
exit 0
