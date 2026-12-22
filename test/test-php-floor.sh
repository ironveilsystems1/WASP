#!/usr/bin/env bash
# =============================================================================
# test-php-floor.sh — validate-wordpress.sh's PHP version check
# =============================================================================
#
# 10.49. Two lines, read from the PHP the container actually runs:
#   fail   below the php2shell fix (CVE-2026-109618 / 109619, 21 October 2026)
#   warn   below the newest security release (17 December 2026: 8.6.1,
#          8.5.14, 8.4.29, 8.3.38, 8.2.37)
#   warn   a branch the table does not know
# Until 10.49 the check knew only the October line and called 8.5.13 fine.
# The block is cut out of the validator and run with stand-ins for podman and
# for pass/warn/fail, under the host shell and BusyBox.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n' "$1"; [ -n "${2:-}" ] && printf '         %s\n' "$2"; return 0; }
V="$REPO/payload/bin/validate-wordpress.sh"

# The block: from _php_floor() to the session.upload_progress check.
awk '/^_php_floor\(\) \{/{f=1} /^# session.upload_progress is the documented trigger/{f=0} f' "$V" > "$T/block.sh"
grep -q '_php_current' "$T/block.sh" || { _f "could not cut the PHP check out of validate-wordpress.sh"; exit 1; }

cat > "$T/run.sh" <<'EOF'
pass() { echo "PASS $1"; }
warn() { echo "WARN $1"; }
fail() { echo "FAIL $1"; }
podman() { printf '%s' "$PHPV"; }
. "$BLOCK"
EOF

echo "── validate-wordpress.sh: the PHP version check"
for SH in "${WASP_TEST_SH:-sh}" "${BUSYBOX:+$BUSYBOX sh}"; do
  [ -n "$SH" ] || continue
  L=$(printf '%s' "$SH" | awk '{print $1}' | sed 's|.*/||')
  # The block ends with the Alpine release check (10.49), which reads
  # /etc/alpine-release: on an Alpine runner it printed a PASS of its own after
  # every PHP line, and every case failed there. Pointed at nothing, it is
  # silent; test-pve-notes.sh and the validator's own run cover it.
  r() { PHPV="$1" BLOCK="$T/block.sh" WASP_ALPINE_RELEASE_FILE="$T/no-alpine-release" $SH "$T/run.sh" 2>&1; }
  chk() {   # version, expected PASS/WARN/FAIL pattern (in order), label
    o=$(r "$1" | cut -c1-4 | tr '\n' ' ')
    [ "$o" = "$2" ] && _p "$L: PHP $1 → $3" || _f "$L: PHP $1" "got: $o  wanted: $2"
  }
  chk 8.4.26 "FAIL " "fails: below the php2shell fix"
  chk 8.4.27 "PASS WARN " "passes php2shell, warns: older than 8.4.29"
  chk 8.4.29 "PASS " "current"
  chk 8.5.12 "PASS WARN " "passes php2shell, warns: older than 8.5.14"
  chk 8.5.13 "PASS WARN " "warns: the version 10.48 called fine"
  chk 8.5.14 "PASS " "current"
  chk 8.3.38 "PASS " "current"
  chk 8.2.36 "PASS WARN " "warns: older than 8.2.37"
  chk 8.6.0 "PASS WARN " "8.6: no php2shell gap, warns: older than 8.6.1"
  chk 8.6.1 "PASS " "current"
  chk 8.1.31 "WARN " "an unknown branch warns, never passes"
  o=$(r 8.5.13 | grep '^WARN')
  case "$o" in *"8.5.14"*"17 December 2026"*) _p "$L: the warning names the fixed release and its date" ;; *) _f "$L: warning text" "$o" ;; esac
done

printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
