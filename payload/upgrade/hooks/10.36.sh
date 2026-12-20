#!/bin/sh
# step: record the new Trivy pin, and say how to take WordPress 7.2, PHP 8.5 and CrowdSec v1.8.3
#
# Run by wasp-upgrade.sh, once, when a VM passes 10.36. A VM's versions live in
# /etc/wp-install/pinned.env, which an upgrade does not replace: it is what
# this VM was built with and has since chosen. So:
#   - Trivy: the version and its anchor (the checksums file's hash) move
#     TOGETHER to 10.36's pair, only when the recorded version is older. The
#     next update.sh run replaces the binary through the verified chain; until
#     10.36 nothing ever replaced it.
#   - WordPress, PHP and CrowdSec change the site, so they stay the operator's
#     step; this prints the commands.
R="${WASP_ROOT:-}"
PIN="${R}/etc/wp-install/pinned.env"
NEW_TV="v0.77.0"
NEW_TV_SHA="8bae635124385ea8e63dfbf5308ea30df8de6326a01be38368360b67de65977a"

_older() { # a b: a older than b (dotted numbers)
  [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -t. -k1,1n -k2,2n -k3,3n | head -1)" = "$1" ]
}

if [ -f "$PIN" ]; then
  cur=$(sed -n 's/^TRIVY_VER=//p' "$PIN" | tr -d '"' | head -1)
  if [ -n "$cur" ] && _older "${cur#v}" "${NEW_TV#v}"; then
    tmp="${PIN}.10.36.$$"
    sed -e "s/^TRIVY_VER=.*/TRIVY_VER=\"${NEW_TV}\"/" \
        -e "s/^TRIVY_CHECKSUMS_SHA256=.*/TRIVY_CHECKSUMS_SHA256=\"${NEW_TV_SHA}\"/" "$PIN" > "$tmp" \
      && grep -q "^TRIVY_CHECKSUMS_SHA256=\"${NEW_TV_SHA}\"" "$tmp" \
      && chmod 600 "$tmp" && mv "$tmp" "$PIN" \
      && echo "Trivy pin ${cur} -> ${NEW_TV}: the next update.sh run replaces the binary (checksum-verified)" \
      || { rm -f "$tmp"; echo "Trivy pin left at ${cur} (could not rewrite pinned.env)"; }
  else
    echo "Trivy pin: ${cur:-not recorded}, left as it is"
  fi
  wp=$(sed -n 's/^WP_TAG=//p' "$PIN" | tr -d '"' | head -1)
  cs=$(sed -n 's/^CS_TAG=//p' "$PIN" | tr -d '"' | head -1)
  case "$wp" in 7.2-*|*-7.2-*) : ;; *)
    echo "WordPress 7.2 is out (this VM: ${wp:-unknown}): doas update.sh upgrade   offers it on this VM's PHP line" ;; esac
  case "$wp" in *php8.5*|*php8.6*) : ;; *)
    echo "PHP 8.4 leaves active support on 2026-12-31. To move this site to PHP 8.5, after checking its plugins:"
    echo "  doas update.sh wp 7.2-php8.5-apache" ;; esac
  case "$cs" in v1.8.3|v1.8.[4-9]*|v1.9*|v2*) : ;; *)
    echo "CrowdSec v1.8.3 (this VM: ${cs:-unknown}): doas update.sh crowdsec v1.8.3" ;; esac
else
  echo "no pinned.env here; nothing to do"
fi
exit 0
