#!/bin/sh
# step: Lynis, where the install could not find it
#
# 10.62. Lynis moved from Alpine's edge/testing to edge/community, so VMs built
# after that have no weekly audit.
R="${WASP_ROOT:-}"; P="${WASP_STAGED_PAYLOAD:-${R}/etc/wp-install/payload}"; CT="${R}/etc/crontabs/root"; n=0
if ! command -v lynis >/dev/null 2>&1; then
  if apk add --no-cache --repository https://dl-cdn.alpinelinux.org/alpine/edge/community lynis >/dev/null 2>&1; then
    echo "Lynis installed"; n=1
  else echo "NOTE: Lynis could not be installed. Later: doas apk add --repository https://dl-cdn.alpinelinux.org/alpine/edge/community lynis"; fi
fi
if command -v lynis >/dev/null 2>&1 && ! grep -q '^[^#].*lynis' "$CT" 2>/dev/null && [ -s "$P/cron/lynis-audit.cron" ]; then
  cat "$P/cron/lynis-audit.cron" >> "$CT" && echo "its weekly audit is scheduled"; n=1
fi
[ "$n" = 1 ] || echo "nothing to change"
exit 0
