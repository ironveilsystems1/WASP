#!/bin/sh
# =============================================================================
# test-trivy-refresh.sh — update.sh replaces an older Trivy it installed (10.36)
# =============================================================================
# Until 10.36 setup_trivy() returned as soon as any `trivy` was on PATH, so a
# VM kept the Trivy it was built with forever: a release could pin v0.77.0 and
# a 10.4 VM would still scan with v0.71.2. Now a Trivy that update.sh itself
# installed (WASP_TRIVY_BIN, /usr/local/bin) older than pinned.env's TRIVY_VER
# is replaced through the same verified chain (anchor -> checksums -> binary).
#
# Drives the real functions from update.sh with wget stood in by a file copy:
#   - older self-installed copy -> replaced, verified
#   - same or newer -> left alone, nothing fetched
#   - a Trivy that is not ours (another path on PATH) -> left alone
#   - a refresh that fails verification -> the old binary kept, rc 0
#   - a refresh whose download fails -> the old binary kept, rc 0
# Host shell and BusyBox.
# =============================================================================
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
U="$REPO/payload/bin/update.sh"
{ for fn in _trivy_tmp_warn _ver_cmp setup_trivy _setup_trivy_install _setup_trivy_verified; do
    sed -n "/^${fn}() {/,/^}/p" "$U"
  done; } > "$T/fns.sh"
grep -q '^_setup_trivy_install() {' "$T/fns.sh" || { echo "  [FAIL] functions not found in update.sh"; exit 1; }

# A fake release: a tarball holding a `trivy` that reports 0.77.0, its
# checksums file, and the anchor (the checksums file's own hash).
mkdir -p "$T/rel/pkg"
printf '#!/bin/sh\necho "Version: 0.77.0"\n' > "$T/rel/pkg/trivy"; chmod +x "$T/rel/pkg/trivy"
tar -czf "$T/rel/trivy_0.77.0_Linux-64bit.tar.gz" -C "$T/rel/pkg" trivy
( cd "$T/rel" && sha256sum trivy_0.77.0_Linux-64bit.tar.gz > trivy_0.77.0_checksums.txt )
ANCHOR=$(sha256sum "$T/rel/trivy_0.77.0_checksums.txt" | awk '{print $1}')

_run() { # label shell bb-dir-or-empty
  L=$1; SH=$2; PP=$3
  W="$T/$L"; rm -rf "$W"; mkdir -p "$W/bin" "$W/inst" "$W/cache"
  # wget -q -O dest url  ->  copy from the fake release (or fail on request)
  cat > "$W/bin/wget" <<EOF
#!$SH
while [ \$# -gt 0 ]; do case "\$1" in -O) out=\$2; shift 2 ;; -q) shift ;; *) url=\$1; shift ;; esac; done
echo "\$url" >> "$W/fetched"
[ -f "$W/nonet" ] && exit 4
cp "$T/rel/\${url##*/}" "\$out" 2>/dev/null
EOF
  printf '#!%s\nexit 1\n' "$SH" > "$W/bin/apk"
  chmod +x "$W/bin/"*
  _case() { # installed-version pinned-version [anchor]
    printf '#!/bin/sh\necho "Version: %s"\n' "$1" > "$W/inst/trivy"; chmod +x "$W/inst/trivy"
    printf 'TRIVY_VER="v%s"\nTRIVY_CHECKSUMS_SHA256="%s"\n' "$2" "${3:-$ANCHOR}" > "$W/pinned.env"
    rm -f "$W/fetched"
    env -i PATH="$W/bin:$W/inst:$PP" HOME="$W" TRIVY_CACHE_DIR="$W/cache" TRIVY_TMPDIR=x \
      WASP_TRIVY_BIN="$W/inst/trivy" WASP_PINNED_ENV="$W/pinned.env" \
      $SH -c ". '$T/fns.sh'; setup_trivy" > "$W/out" 2>&1
    echo $?
  }
  rc=$(_case 0.74.0 0.77.0)
  [ "$rc" = 0 ] && [ "$("$W/inst/trivy" --version)" = "Version: 0.77.0" ] && grep -q 'CHECKSUM-VERIFIED' "$W/out" \
    && grep -q 'trivy_0.77.0_checksums.txt' "$W/fetched" \
    && _p "$L: an older Trivy WASP installed is replaced, checksum-verified" || _f "$L: replace" "rc=$rc $(cat "$W/out")"
  rc=$(_case 0.77.0 0.77.0)
  [ "$rc" = 0 ] && [ ! -f "$W/fetched" ] && _p "$L: the pinned version: nothing fetched" || _f "$L: same" "$(cat "$W/out")"
  rc=$(_case 0.78.1 0.77.0)
  [ "$rc" = 0 ] && [ ! -f "$W/fetched" ] && [ "$("$W/inst/trivy" --version)" = "Version: 0.78.1" ] \
    && _p "$L: a newer one is never downgraded" || _f "$L: newer" "$(cat "$W/out")"
  rc=$(_case 0.74.0 0.77.0 0000000000000000000000000000000000000000000000000000000000000000)
  [ "$rc" = 0 ] && [ "$("$W/inst/trivy" --version)" = "Version: 0.74.0" ] && grep -q 'does not match the recorded anchor' "$W/out" \
    && grep -q 'keeping 0.74.0' "$W/out" \
    && _p "$L: a refresh that fails verification keeps the working copy, and the update goes on" || _f "$L: bad anchor" "rc=$rc $(cat "$W/out")"
  touch "$W/nonet"; rc=$(_case 0.74.0 0.77.0); rm -f "$W/nonet"
  [ "$rc" = 0 ] && [ "$("$W/inst/trivy" --version)" = "Version: 0.74.0" ] && grep -q 'keeping 0.74.0' "$W/out" \
    && _p "$L: ...and so does one that cannot download" || _f "$L: no network" "rc=$rc $(cat "$W/out")"
  # A Trivy that is not ours: another one first on PATH.
  mkdir -p "$W/other"; printf '#!/bin/sh\necho "Version: 0.50.0"\n' > "$W/other/trivy"; chmod +x "$W/other/trivy"
  printf '#!/bin/sh\necho "Version: 0.74.0"\n' > "$W/inst/trivy"; chmod +x "$W/inst/trivy"
  printf 'TRIVY_VER="v0.77.0"\nTRIVY_CHECKSUMS_SHA256="%s"\n' "$ANCHOR" > "$W/pinned.env"; rm -f "$W/fetched"
  env -i PATH="$W/bin:$W/other:$W/inst:$PP" HOME="$W" TRIVY_CACHE_DIR="$W/cache" TRIVY_TMPDIR=x \
    WASP_TRIVY_BIN="$W/inst/trivy" WASP_PINNED_ENV="$W/pinned.env" $SH -c ". '$T/fns.sh'; setup_trivy" > "$W/out" 2>&1
  [ ! -f "$W/fetched" ] && _p "$L: a Trivy WASP did not install (apk's, another path) is left to its owner" || _f "$L: not ours" "$(cat "$W/out")"
  # 10.49: no Trivy at all, and edge/testing would answer. The verified,
  # pinned download is used; apk is not asked.
  rm -f "$W/inst/trivy" "$W/fetched" "$W/apk-called"
  printf '#!%s\necho "$*" >> "%s/apk-called"\nexit 0\n' "$SH" "$W" > "$W/bin/apk"; chmod +x "$W/bin/apk"
  env -i PATH="$W/bin:$W/inst:$PP" HOME="$W" TRIVY_CACHE_DIR="$W/cache" TRIVY_TMPDIR=x \
    WASP_TRIVY_BIN="$W/inst/trivy" WASP_PINNED_ENV="$W/pinned.env" $SH -c ". '$T/fns.sh'; setup_trivy" > "$W/out" 2>&1
  [ "$("$W/inst/trivy" --version 2>/dev/null)" = "Version: 0.77.0" ] && ! grep -q 'edge/testing' "$W/apk-called" 2>/dev/null \
    && _p "$L: a first install is the pinned, verified one; edge/testing is not asked" || _f "$L: first install" "$(cat "$W/out"; cat "$W/apk-called" 2>/dev/null)"
  # ...and edge/testing only when the verified download cannot be had.
  rm -f "$W/inst/trivy" "$W/apk-called"; touch "$W/nonet"
  env -i PATH="$W/bin:$W/inst:$PP" HOME="$W" TRIVY_CACHE_DIR="$W/cache" TRIVY_TMPDIR=x \
    WASP_TRIVY_BIN="$W/inst/trivy" WASP_PINNED_ENV="$W/pinned.env" $SH -c ". '$T/fns.sh'; setup_trivy" > "$W/out" 2>&1
  rm -f "$W/nonet"
  grep -q 'edge/testing' "$W/apk-called" 2>/dev/null && grep -q 'not the pinned version' "$W/out" \
    && _p "$L: ...edge/testing is the fallback, and says it is not the pinned version" || _f "$L: fallback" "$(cat "$W/out")"
  printf '#!%s\nexit 1\n' "$SH" > "$W/bin/apk"; chmod +x "$W/bin/apk"
}

_run host /bin/sh "/usr/local/bin:/usr/bin:/bin"
BB="${BUSYBOX:-$(command -v busybox 2>/dev/null || true)}"
if [ -n "$BB" ] && "$BB" --list >/dev/null 2>&1; then
  mkdir -p "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done
  rm -f "$T/bb/wget"
  # Alpine's BusyBox has `install`; some distro builds of BusyBox do not.
  if [ ! -e "$T/bb/install" ]; then
    printf '#!%s\n[ "$1" = -m ] && { m=$2; shift 2; }\ncp "$1" "$2" && chmod "${m:-0755}" "$2"\n' "$T/bb/sh" > "$T/bb/install"
    chmod +x "$T/bb/install"
  fi
  _run busybox "$T/bb/sh" "$T/bb"
else
  _f "BusyBox not found: the Alpine-shell pass did not run" "set BUSYBOX=/path/to/busybox"
fi
# The 10.36 upgrade hook moves the recorded version and anchor together.
H="$REPO/payload/upgrade/hooks/10.36.sh"
HS=$(sed -n 's/^NEW_TV_SHA="\(.*\)"/\1/p' "$H")
SS=$(sed -n 's/^TRIVY_CHECKSUMS_SHA256="\(.*\)"/\1/p' "$REPO/payload/stages/10-security-tooling-and-validation.sh")
SV=$(sed -n 's/^TRIVY_VER="\(.*\)"/\1/p' "$REPO/payload/stages/10-security-tooling-and-validation.sh")
[ "$HS" = "$SS" ] && [ "$(sed -n 's/^NEW_TV="\(.*\)"/\1/p' "$H")" = "$SV" ] \
  && _p "hook: carries exactly the installer's version and anchor" || _f "hook pair differs from stage 10" "$HS / $SS"
for SH in /bin/sh ${BB:+"$BB sh"}; do
  V="$T/root"; rm -rf "$V"; mkdir -p "$V/etc/wp-install"
  printf 'WP_TAG="7.1-php8.4-apache"\nCS_TAG="v1.8.1"\nTRIVY_VER="v0.74.0"\nTRIVY_CHECKSUMS_SHA256="bc70"\nDB_TAG="11.4"\n' > "$V/etc/wp-install/pinned.env"
  o=$(WASP_ROOT="$V" $SH "$H")
  { grep -qx "TRIVY_VER=\"$SV\"" "$V/etc/wp-install/pinned.env" && grep -qx "TRIVY_CHECKSUMS_SHA256=\"$SS\"" "$V/etc/wp-install/pinned.env" \
    && grep -qx 'DB_TAG="11.4"' "$V/etc/wp-install/pinned.env" && grep -qx 'WP_TAG="7.1-php8.4-apache"' "$V/etc/wp-install/pinned.env" \
    && [ "$(stat -c %a "$V/etc/wp-install/pinned.env")" = 600 ] \
    && printf '%s' "$o" | grep -q 'update.sh upgrade' && printf '%s' "$o" | grep -q 'update.sh wp 7.2-php8.5-apache' \
    && printf '%s' "$o" | grep -q 'update.sh crowdsec v1.8.3'; } \
    && _p "hook ($SH): moves the Trivy pair, leaves WordPress, PHP, MariaDB and CrowdSec to the operator, with the commands" \
    || _f "hook ($SH)" "$o / $(cat "$V/etc/wp-install/pinned.env")"
  printf 'WP_TAG="7.2-php8.5-apache"\nCS_TAG="v1.8.3"\nTRIVY_VER="v0.78.0"\nTRIVY_CHECKSUMS_SHA256="ffff"\n' > "$V/etc/wp-install/pinned.env"
  o=$(WASP_ROOT="$V" $SH "$H")
  { grep -qx 'TRIVY_VER="v0.78.0"' "$V/etc/wp-install/pinned.env" && ! printf '%s' "$o" | grep -q 'doas update.sh'; } \
    && _p "hook ($SH): a VM already newer is left alone, and told nothing to do" || _f "hook newer ($SH)" "$o"
done

echo ""
echo "  trivy refresh: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
