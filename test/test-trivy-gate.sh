#!/usr/bin/env bash
# =============================================================================
# test-trivy-gate.sh — an image update argues only findings that have a fix
# =============================================================================
#
# 10.49. update.sh scans the image it is about to apply. Until 10.49 any
# HIGH/CRITICAL finding demanded a written exception. On the official
# WordPress image they are nearly all Debian packages with no fixed version
# released, so every update asked for one, and a field VM (2026-12-20) had 146
# findings of which none could be fixed by any image.
#
#   no fix released for any finding   reported, not argued: the update goes on
#   some have a fix                   named, and the exception is asked for and
#                                     records just those
#   the second scan fails             every finding argued, as before 10.49
#   all of them also in the running   the update goes on: it adds none (10.70)
#   image                             one of its own, or a running image that is
#                                     clean or cannot be scanned: argued
#   a short reason                    the update stops, nothing recorded
#
# scan_image and trivy_exception are cut out of update.sh and run against a
# stand-in trivy, under the host shell and BusyBox.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | head -12 | sed 's/^/         /'; return 0; }
U="$REPO/payload/bin/update.sh"

{ awk '/^trivy_exception\(\) \{/{f=1} f{print} f&&/^\}/{f=0}' "$U"
  awk '/^scan_image\(\) \{/{f=1} f{print} f&&/^\}/{f=0}' "$U"; } > "$T/fns.sh"
grep -q -- '--ignore-unfixed' "$T/fns.sh" || { _f "could not cut scan_image out of update.sh"; exit 1; }

mkdir -p "$T/bin"
# A stand-in trivy: the table scan says "findings" (10); the --ignore-unfixed
# scan answers as $GATE says, writing its JSON where --output points.
cat > "$T/bin/trivy" <<'EOF'
#!/bin/sh
all=" $* "
fixonly=0; out=""
while [ $# -gt 0 ]; do
  case "$1" in --ignore-unfixed) fixonly=1 ;; --output) out=$2; shift ;; esac; shift
done
if [ "$fixonly" = 1 ]; then
  case "$all" in *"@sha256:running "*)
    case "$CUR" in
      worse)  printf '{"VulnerabilityID": "CVE-2026-1111"}\n{"VulnerabilityID": "CVE-2026-2222"}\n{"VulnerabilityID": "CVE-2026-3333"}\n' > "$out"; exit 10 ;;
      other)  printf '{"VulnerabilityID": "CVE-2026-1111"}\n{"VulnerabilityID": "CVE-2026-3333"}\n{"VulnerabilityID": "CVE-2026-4444"}\n' > "$out"; exit 10 ;;
      clean)  echo '{}' > "$out"; exit 0 ;;
      *)      exit 1 ;;
    esac ;;
  esac
  case "$GATE" in
    none) [ -n "$out" ] && echo '{"Results":[]}' > "$out"; exit 0 ;;
    some) [ -n "$out" ] && printf '{"Results":[{"Vulnerabilities":[\n{"VulnerabilityID": "CVE-2026-1111"},\n{"VulnerabilityID": "CVE-2026-2222"}]}]}\n' > "$out"; exit 10 ;;
    broken) echo "db download failed" >&2; exit 1 ;;
  esac
fi
# the enumeration trivy_exception makes when it is not told which: all of them
case "$all" in *" --format json "*) printf '"VulnerabilityID": "CVE-2026-1111"\n"VulnerabilityID": "CVE-2026-9999"\n'; exit 0 ;; esac
echo "TABLE: 146 findings"; exit 10
EOF
chmod +x "$T/bin/trivy"
cat > "$T/run.sh" <<'EOF'
set -e
TRIVY_CACHE_DIR=/tmp/none; WP_TAG=7.2-php8.5-apache
. "$FNS"
scan_image "docker.io/wordpress@sha256:abc" ${CUR:+docker.io/wordpress@sha256:running}
EOF

echo "── update.sh: what an image scan asks of the operator"
for SH in "${WASP_TEST_SH:-sh}" "${BUSYBOX:+$BUSYBOX sh}"; do
  [ -n "$SH" ] || continue
  L=$(printf '%s' "$SH" | awk '{print $1}' | sed 's|.*/||')
  r() { rm -f "$T/ex.log"; env PATH="$T/bin:$PATH" FNS="$T/fns.sh" GATE="$1" CUR="${3:-}" WASP_VULN_EXCEPTIONS_LOG="$T/ex.log" \
          $SH "$T/run.sh" 2>&1 < "$2"; }
  : > "$T/no-input"
  printf 'No fixed image yet; vendor ticket 4411 open\n30\n\n' > "$T/reason"
  printf 'ok\n' > "$T/short"

  o=$(r none "$T/no-input"); rc=$?
  { [ "$rc" = 0 ] && printf '%s' "$o" | grep -q 'no fixed version released' && ! printf '%s' "$o" | grep -q 'Reason for accepting' && [ ! -e "$T/ex.log" ]; } \
    && _p "$L: no finding has a fix: reported, not argued; the update goes on, nothing recorded" || _f "$L: none fixable" "$o"

  o=$(r some "$T/reason"); rc=$?
  { [ "$rc" = 0 ] && printf '%s' "$o" | grep -q '2 HIGH/CRITICAL finding(s)' && printf '%s' "$o" | grep -q 'CVE-2026-2222' \
    && grep -q 'cves=CVE-2026-1111 CVE-2026-2222 ' "$T/ex.log" && ! grep -q 'CVE-2026-9999' "$T/ex.log"; } \
    && _p "$L: findings with a fix are named, argued, and the record holds just those" || _f "$L: some fixable" "$o"$'\n'"$(cat "$T/ex.log" 2>/dev/null)"
  grep -q 'until=' "$T/ex.log" 2>/dev/null && grep -q 'reason=No fixed image yet' "$T/ex.log" 2>/dev/null \
    && _p "$L: ...with its reason and expiry" || _f "$L: exception record"

  o=$(r some "$T/short"); rc=$?
  { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q 'update aborted' && [ ! -s "$T/ex.log" ]; } \
    && _p "$L: a reason of a word stops the update, nothing recorded" || _f "$L: short reason" "$o"

  o=$(r some "$T/no-input" worse); rc=$?
  { [ "$rc" = 0 ] && printf '%s' "$o" | grep -q 'running now has every one of them, 3 in all' && [ ! -e "$T/ex.log" ]; } \
    && _p "$L: the running image has all of them and more: the update goes on, nothing asked" || _f "$L: running image worse" "$o"
  for c in other clean broken; do
    o=$(r some "$T/no-input" $c); rc=$?
    { [ "$rc" != 0 ] && printf '%s' "$o" | grep -q 'Reason for accepting'; } \
      && _p "$L: running image '$c': argued as before" || _f "$L: running image $c" "$o"
  done
  o=$(r some "$T/no-input" other); printf '%s' "$o" | grep -q 'Not in the image running now: CVE-2026-2222$' \
    && _p "$L: ...and the new finding is named" || _f "$L: new finding named" "$o"

  o=$(r broken "$T/reason"); rc=$?
  { [ "$rc" = 0 ] && printf '%s' "$o" | grep -q 'could not be checked' && grep -q 'CVE-2026-9999' "$T/ex.log"; } \
    && _p "$L: the fix check fails: every finding argued, as before 10.49" || _f "$L: broken second scan" "$o"
done

printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
