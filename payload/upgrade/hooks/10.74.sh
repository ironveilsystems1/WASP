#!/bin/sh
# step: look for code in the database again (the old check missed it on WordPress 6.6 and later); say what is new
#
# 10.74. Reads only. A finding is shown here and by the next daily scan.
R="${WASP_ROOT:-}"; BIN="${WASP_HOOK_BIN:-${R}/usr/local/bin}"   # WASP_HOOK_BIN: tests only
if [ -x "${BIN}/wp-malware-scan.sh" ]; then
  _o=$("${BIN}/wp-malware-scan.sh" db 2>/dev/null) || true
  _l=$(printf '%s\n' "$_o" | grep -iE 'option contains code|No code found in the site') || _l=""
  printf '%s\n' "${_l:-  The database could not be read now; the daily scan will.}"
fi
echo "New: doas wasp-known-good.sh paid                which paid plugins lack their vendor's zip"
echo "     doas update.sh wp <version> --rehearse      try a WordPress update on a copy first"
exit 0
