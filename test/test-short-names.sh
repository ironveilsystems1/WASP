#!/usr/bin/env bash
# test-short-names.sh — every tool has its short name after an upgrade (10.56)
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo "Short names for tools an upgrade brought"
for SH in sh "${BUSYBOX:+$BUSYBOX sh}"; do
  [ -n "$SH" ] || continue
  B="$T/r/usr/local/bin"; rm -rf "$T/r"; mkdir -p "$B"
  for t in wasp-wp update wp-links own; do printf '#!/bin/sh\n' > "$B/$t.sh"; done
  printf 'a real program\n' > "$B/update"; ln -s /elsewhere "$B/wp-links"
  o=$(WASP_ROOT="$T/r" $SH "$REPO/payload/upgrade/hooks/10.56.sh"); rc=$?
  [ "$rc" = 0 ] && [ "$(readlink "$B/wasp-wp")" = /usr/local/bin/wasp-wp.sh ] && _p "${SH##*/}: a missing name is linked to the installed tool" || _f "link" "$o"
  [ ! -L "$B/update" ] && [ "$(readlink "$B/wp-links")" = /elsewhere ] && _p "a real program and an existing link are left alone" || _f "clobbered" "$(ls -l "$B")"
  WASP_ROOT="$T/r" $SH "$REPO/payload/upgrade/hooks/10.56.sh" | grep -q 'already has' && _p "a second run changes nothing" || _f "idempotent"
done
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"; [ "$FAIL" = 0 ]
