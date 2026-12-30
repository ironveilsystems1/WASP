#!/bin/sh
# step: remove three files of WASP Starter that redrawn designs replaced
#
# Run by wasp-upgrade.sh, once, when a VM passes 10.88. The upgrader of 10.87
# adds and replaces theme files but does not remove any, and what stays behind
# would be reported by the malware scan, which compares the theme with the
# release. Only files that are exactly as WASP shipped them. No page uses them:
# a page made from a design is a copy in the database, and its pictures stay.
T="${WASP_ROOT:-}/home/wpuser/wp/html/wp-content/themes/wasp-starter"
[ -d "$T" ] || { echo "WASP Starter is not here; nothing to do"; exit 0; }
_n=0; _rc=0
while read -r _sum _f; do
  [ -f "$T/$_f" ] || continue
  if [ "$(sha256sum < "$T/$_f" | cut -c1-64)" != "$_sum" ]; then echo "kept, changed on this VM: $_f"; continue; fi
  if rm -f "$T/$_f"; then _n=$((_n+1)); else _rc=1; fi
done <<'OLD'
0008780642bdc942379ad64f81e9b4f9d79ea26cb4b0e19a61398cfd938c4552 patterns/page-cpa.php
78c45763479e690c788880eccff0a55c83779502af77fa9fd9397287c1716309 patterns/page-law.php
850dcb55e7e195404ec6e83fab576c60c5af7300c275e038ed79859c9c717a15 patterns/page-nonprofit.php
OLD
if [ "$_n" = 0 ]; then echo "already gone; nothing to do"; else echo "removed ${_n} files"; fi
exit $_rc
