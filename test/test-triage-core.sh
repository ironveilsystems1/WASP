#!/bin/sh
# =============================================================================
# test-triage-core.sh — wasp-triage.sh's WordPress core floor (10.36)
# =============================================================================
# Until 10.36 the check was a list (7.0.4, 7.0.5, 7.1.x): WordPress 7.2, and
# every 7.0 patch after 7.0.5, were reported CRITICAL "serving KNOWN
# VULNERABILITIES". It is a version comparison now. Host shell and BusyBox.
# =============================================================================
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed -n '/^_wp_floor_ok() {/,/^}/p' "$REPO/payload/bin/wasp-triage.sh" > "$T/fn.sh"
cat > "$T/run.sh" <<'EOS'
. "$1"
PASS=0; FAIL=0
for c in 7.0.8:yes 7.0.9:yes 7.1.4:yes 7.1.5:yes 7.1.10:yes 7.2:yes 7.2.0:yes 7.2.1:yes 7.10:yes 8.0:yes 7.2-RC1:yes \
         7.0.3:no 7.0.4:no 7.0.7:no 7.1:no 7.1.1:no 7.1.3:no 7.0:no 6.9.12:no 6.8.3:no 4.9:no abc:no :no; do
  v=${c%:*}; want=${c##*:}; got=$(_wp_floor_ok "$v")
  if [ "$got" = "$want" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "  [FAIL] '$v': want $want, got $got"; fi
done
echo "$PASS $FAIL"
EOS
rc=0
for SH in /bin/sh "${BUSYBOX:-$(command -v busybox 2>/dev/null)}"; do
  [ -n "$SH" ] || continue
  case "$SH" in */busybox) run="$SH sh" ;; *) run="$SH" ;; esac
  out=$($run "$T/run.sh" "$T/fn.sh"); res=$(printf '%s\n' "$out" | tail -1)
  printf '%s\n' "$out" | grep FAIL
  set -- $res
  echo "  triage core floor ($(basename "$SH")): $1 passed, $2 failed"
  [ "$2" = 0 ] || rc=1
done
[ -n "$(command -v busybox 2>/dev/null)${BUSYBOX:-}" ] || { echo "  [FAIL] BusyBox not found: the Alpine-shell pass did not run"; rc=1; }
grep -q '7.0.4|7.0.5|7.1\*' "$REPO/payload/bin/wasp-triage.sh" && { echo "  [FAIL] the version list is back"; rc=1; }
exit $rc
