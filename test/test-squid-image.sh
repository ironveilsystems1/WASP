#!/usr/bin/env bash
# =============================================================================
# test-squid-image.sh — Squid's image gets Ubuntu's fixes, or stays as it was
# =============================================================================
# The pinned digest had not moved in 13 months, so `update.sh squid` said
# "already on target" about an image with six HIGH flaws (10.82). The shipped
# functions run here against stand-ins for podman and Trivy.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0; _p() { PASS=$((PASS+1)); echo "  [PASS] $1"; }; _f() { FAIL=$((FAIL+1)); echo "  [FAIL] $1"; [ -z "${2:-}" ] || printf '%s\n' "$2" | sed 's/^/         /'; }
echo ""; echo "Squid's image"
D=sha256:$(printf 'a%.0s' $(seq 64)); mkdir -p "$T/bin" "$T/mnt/etc" "$T/cache"

cat > "$T/bin/podman" <<P
#!/bin/sh
echo "\$*" >> "$T/calls"
case "\$1" in
  build) [ ! -e "$T/nobuild" ] || { echo "E: Failed to fetch"; exit 100; }; for a; do [ "\$l" != -f ] || cp "\$a" "$T/Containerfile"; l=\$a; done ;;
  image) case "\$2" in inspect) echo "sha256:\$(printf '%s' "\$3" | sha256sum | cut -c1-64)" ;; *) echo "$T/mnt" ;; esac ;;
  ps) echo squid ;;
  inspect) echo "docker.io/ubuntu/squid@$D" ;;
  images) echo localhost/squid-patched:older; grep -o 'localhost/squid-patched:[0-9-]*' "$T/calls" | tail -1 ;;
  exec) case "\$*" in *curl*) ! { [ -e "$T/deaf" ] && grep -q '^run ' "$T/calls"; } ;; *) echo "Squid Cache: Version 6.14" ;; esac ;;
esac
P
_dpkg() { mkdir -p "$T/mnt/var/lib/dpkg"; printf 'Package: squid-openssl\nStatus: install ok installed\nVersion: 6.14-0ubuntu1\n\nPackage: gone\nStatus: deinstall ok config-files\nVersion: 1\n\nPackage: libssl3\nStatus: install ok installed\nVersion: 3.0\n' > "$T/mnt/var/lib/dpkg/status"; }; _dpkg
cat > "$T/bin/trivy" <<P
#!/bin/sh
[ ! -e "$T/noscan" ] || [ "\$1" = image ] || { echo "no space left on device" >&2; exit 1; }
for a; do [ "\$l" != --output ] || o=\$a; l=\$a; done
cat "$T/scan-\$1" > "\$o"
P
printf '#!/bin/sh\nexit 0\n' > "$T/bin/sleep"; printf '#!/bin/sh\nshift; exec "$@"\n' > "$T/bin/timeout"; chmod +x "$T/bin/"*
_scan() { local v="" i; for i in $2; do v="$v{\"VulnerabilityID\":\"$i\"},"; done; echo "{\"Results\":[{\"Class\":\"os-pkgs\",\"Vulnerabilities\":[${v%,}]}]}" > "$T/scan-$1"; }
TOOL="$REPO/payload/bin/wasp-squid-image.sh"
_t() { env PATH="$T/bin:$PATH" TRIVY_CACHE_DIR="$T/cache" WASP_BUILD_DIR="$T" WASP_SQUID_RECORDS="$T/rec" "${SH:-sh}" "$TOOL" "$@"; }

for SH in dash "busybox sh"; do command -v ${SH%% *} >/dev/null 2>&1 || continue
  printf '#!/bin/sh\nexec %s "$@"\n' "$SH" > "$T/sh"; chmod +x "$T/sh"; L="$SH"; SH="$T/sh"; : > "$T/calls"; rm -f "$T/nobuild"
  _t build docker.io/ubuntu/squid:latest >/dev/null 2>&1 && _f "$L: a tag was built on" || _p "$L: only a pinned digest is built on, never a tag"
  o=$(_t build "docker.io/ubuntu/squid@$D"); case "$o" in localhost/squid-patched:2*) grep -q "^FROM docker.io/ubuntu/squid@$D" "$T/Containerfile" && grep -q 'Error-Mode=any' "$T/Containerfile" && grep -q -- '--no-cache' "$T/calls" && _p "$L: built over that digest, fresh, and an unreachable Ubuntu server is an error" || _f "$L: Containerfile" "$(cat "$T/Containerfile")" ;; *) _f "$L: build" "$o" ;; esac
  r=$(ls "$T"/rec/*.build | tail -1); { grep -q "^base=docker.io/ubuntu/squid@$D" "$r" && grep -qE '^id=sha256:[0-9a-f]{64}$' "$r" && grep -q '^packages=2$' "$r" && grep -q '^squid-openssl 6.14' "${r%.build}.packages"; } && _p "$L: the build is recorded: image ID, base, packages (10.83)" || _f "$L: record" "$(cat "$r")"
  _t builds | grep -q 'squid 6.14-0ubuntu1' && _p "$L: builds lists it" || _f "$L: builds" "$(_t builds)"
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do cp "$r" "$T/rec/2020010$i.build"; : > "$T/rec/2020010$i.packages"; done; rm -f "$r"; sleep 0
  o=$(_t build "docker.io/ubuntu/squid@$D"); [ "$(ls "$T/rec" | grep -c build)" = 10 ] && ls "$T/rec" | grep -q "^${o##*:}.build" && _p "$L: the newest ten records stay" || _f "$L: ten" "$(ls "$T/rec")"
  rm -rf "$T/rec"; rm -f "$T/mnt/var/lib/dpkg/status"; o=$(_t build "docker.io/ubuntu/squid@$D" 2>"$T/err"); _dpkg; [ -n "$o" ] && grep -q 'could not be recorded' "$T/err" && ! ls "$T"/rec/*.build >/dev/null 2>&1 && _p "$L: no package list: the image is used, no half record, and it says so" || _f "$L: unrecorded" "$o $(cat "$T/err")"
  touch "$T/nobuild"; o=$(_t build "docker.io/ubuntu/squid@$D" 2>"$T/err") && _f "$L: a failed build passed" || { [ -z "$o" ] && grep -q 'Failed to fetch' "$T/err" && _p "$L: a build that fails names no image and says why"; }; rm -f "$T/nobuild"
  _scan image "CVE-1 CVE-2 CVE-1"; [ "$(_t flaws img)" = "$(printf 'CVE-1\nCVE-2')" ] && _p "$L: each flaw once" || _f "$L: flaws" "$(_t flaws img)"
  echo '{"Results":[]}' > "$T/scan-image"; _t flaws img >/dev/null 2>&1; [ $? = 3 ] && _p "$L: an image Trivy recognised nothing in is not a clean image" || _f "$L: empty scan"
done
ls -d "$T"/.wasp-squid.* >/dev/null 2>&1 && _f "a build folder was left behind" || _p "no build folder is left behind"

{ echo 'set -e'; sed -n '/^do_squid_update() {/,/^}/p' "$REPO/payload/bin/update.sh"; } > "$T/fn"
_u() { # <yes|no>
  : > "$T/calls"; env PATH="$T/bin:$PATH" TRIVY_CACHE_DIR="$T/cache" WASP_BUILD_DIR="$T" WASP_SQUID_RECORDS="$T/rec" WASP_SQUID_IMAGE="$TOOL" bash -c '
    SQUID_REGISTRY=docker.io/ubuntu/squid SQUID_TAG=latest SQUID_DIGEST='"$D"' PINNED_SQUID_VER=latest USE_DIGEST_PINNING=1 ANS='"$1"'
    _check_component() { _UPD_ACTION=skip; _UPD_DIGEST=$SQUID_DIGEST; _UPD_PULL_REF=$SQUID_REGISTRY@$SQUID_DIGEST; }
    setup_trivy() { :; }; require_clean_container_state() { :; }; ask_yn() { echo "ASK $1"; [ $ANS = yes ]; }; trivy_exception() { echo EXCEPTION; return 1; }; _save_pinned() { echo "SAVED $SQUID_DIGEST"; }
    . '"$T/fn"'; rc=0; do_squid_update "" || rc=$?; echo "rc=$rc"' 2>&1; }
_untouched() { ! grep -qE '^(stop|rename|run|rm) ' "$T/calls"; }
_scan image ""; _scan rootfs ""
o=$(_u yes); grep -q 'rc=0' <<<"$o" && ! grep -q ASK <<<"$o" && _untouched && _p "same digest, no flaw with a fix: nothing to do" || _f "clean" "$o"
_scan image "CVE-1 CVE-2"
o=$(_u no); grep -q 'fixed 2 ' <<<"$o" && _untouched && _p "same digest, two flaws with a fix: it says so, and asks" || _f "ask" "$o"
o=$(_u yes); grep -q 'rc=0' <<<"$o" && grep -q "SAVED $D" <<<"$o" && grep -qE '^run .*localhost/squid-patched:2' "$T/calls" && grep -q '^rmi localhost/squid-patched:older' "$T/calls" && ! grep -qE '^rmi localhost/squid-patched:2' "$T/calls" && _p "yes: the patched image runs, the pin stays Canonical's digest, older patched images go" || _f "patched" "$o"
touch "$T/deaf"; o=$(_u yes); grep -q 'rc=1' <<<"$o" && grep -q '^rename squid-old squid' "$T/calls" && ! grep -q SAVED <<<"$o" && _p "WordPress got out before and does not after: the old Squid is back" || _f "rollback" "$o"; rm "$T/deaf"
touch "$T/nobuild"; o=$(_u yes); grep -q 'rc=1' <<<"$o" && _untouched && _p "the build fails: nothing is touched" || _f "build fails" "$o"; rm "$T/nobuild"
touch "$T/noscan"; o=$(_u yes); grep -q 'rc=1' <<<"$o" && _untouched && _p "the new image cannot be scanned: nothing is touched" || _f "no scan" "$o"; rm "$T/noscan"
_scan rootfs "CVE-2 CVE-9"; o=$(_u yes); grep -q EXCEPTION <<<"$o" && grep -q 'rc=1' <<<"$o" && _untouched && _p "a flaw the running image does not have needs a written exception" || _f "new flaw" "$o"
_scan rootfs "CVE-2"; o=$(_u yes); grep -q 'rc=0' <<<"$o" && ! grep -q EXCEPTION <<<"$o" && _p "one it already has does not" || _f "subset" "$o"
echo ""; echo "  $PASS passed, $FAIL failed"; [ "$FAIL" = 0 ]
