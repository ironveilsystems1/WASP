#!/bin/sh
# =============================================================================
# wasp-squid-image.sh — Squid's image, with Ubuntu's security updates in it
# =============================================================================
# Canonical's `ubuntu/squid:latest` was last built on 2025-11-24. Thirteen
# months later it carried six HIGH flaws that Ubuntu had long fixed in its
# packages: the packages move, the image does not. So the packages are updated
# on this VM, in a layer over the pinned image:
#
#   FROM docker.io/ubuntu/squid@sha256:...    the digest in pinned.env
#   RUN  apt-get update && apt-get upgrade    signed by Ubuntu, checked by apt
#
# update.sh and the installer call this. It never touches a running container.
#
#   wasp-squid-image.sh build <image@digest>   builds; prints the image's name
#   wasp-squid-image.sh flaws <image>          HIGH/CRITICAL flaws with a fix,
#                                              one per line; exit 3 = not scanned
#   wasp-squid-image.sh builds                 what was built here, and when
#
# Two builds of the same pinned image on different days are different images. So
# each leaves a record (10.83): its own image ID, the base, the time, and every
# package with its version, in /var/lib/wasp-squid-image/. Newest ten kept.
# =============================================================================
set -u
CACHE="${TRIVY_CACHE_DIR:-/var/cache/trivy}"
NAME=localhost/squid-patched
REC="${WASP_SQUID_RECORDS:-/var/lib/wasp-squid-image}"
_e() { echo "$*" >&2; }

_record() { # image, base. A build without its record is still a good build, and says so.
  _st="${1##*:}"
  mkdir -p "$REC" && chmod 755 "$REC" || return 1
  _id=$(podman image inspect "$1" --format '{{.Id}}' 2>/dev/null) && [ -n "$_id" ] || return 1
  # Read from the image's files. Nothing in it is started for this.
  _rm=$(podman image mount "$1" 2>/dev/null) || return 1
  awk '/^Package: /{p=$2} /^Status: /{i=($0 ~ / installed$/)} /^Version: /{v=$2} /^$/{if(p!="" && i) print p, v; p=""; i=0} END{if(p!="" && i) print p, v}' \
    "$_rm/var/lib/dpkg/status" 2>/dev/null | sort > "$REC/$_st.packages.new"
  podman image unmount "$1" >/dev/null 2>&1
  grep -q '^squid[a-z-]* ' "$REC/$_st.packages.new" || { rm -f "$REC/$_st.packages.new"; return 1; }
  mv "$REC/$_st.packages.new" "$REC/$_st.packages" || return 1
  printf 'built=%s\nimage=%s\nid=%s\nbase=%s\npackages=%s\npackages_sha256=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$_id" "$2" \
    "$(grep -c . "$REC/$_st.packages")" "$(sha256sum "$REC/$_st.packages" | cut -c1-64)" > "$REC/$_st.build" || return 1
  for _o in $(ls -1 "$REC" | sed -n 's/\.build$//p' | sort -r | tail -n +11); do rm -f "$REC/$_o.build" "$REC/$_o.packages"; done
}

builds() {
  ls "$REC"/*.build >/dev/null 2>&1 || { echo "  No patched Squid image was recorded on this VM."; return 0; }
  _run=$(podman inspect squid --format '{{.Image}}' 2>/dev/null); _run=${_run#sha256:}
  for _b in $(ls -1 "$REC" | sed -n 's/\.build$//p' | sort -r); do
    _id=$(sed -n 's/^id=//p' "$REC/$_b.build"); _id=${_id#sha256:}
    echo "  $(sed -n 's/^built=//p' "$REC/$_b.build")  image $(printf '%.12s' "$_id")  squid $(awk '/^squid[a-z-]* /{print $2; exit}' "$REC/$_b.packages")$([ -n "$_run" ] && [ "$_run" = "$_id" ] && echo '  <- running')"
  done
  echo "  Every package of each: ${REC}/"
}

build() {
  _base="$1"
  # Only a digest: a layer over a moving tag would be a layer over anything.
  printf '%s\n' "$_base" | grep -qE '^docker\.io/ubuntu/squid@sha256:[0-9a-f]{64}$' || { _e "  ✗  Not a pinned Squid image: ${_base}"; return 2; }
  _d=$(mktemp -d "${WASP_BUILD_DIR:-/var/lib}/.wasp-squid.XXXXXX") || return 1
  # Error-Mode=any: without it apt-get update calls an unreachable server a
  # warning, the upgrade then finds nothing to do, and the build "succeeds".
  cat > "$_d/Containerfile" <<EOF
FROM ${_base}
RUN apt-get -q -o APT::Update::Error-Mode=any update \\
 && DEBIAN_FRONTEND=noninteractive apt-get -qy -o Dpkg::Options::=--force-confold upgrade \\
 && rm -rf /var/lib/apt/lists/*
LABEL systems.ironveil.wasp.base="${_base}"
EOF
  _ref="${NAME}:$(date -u +%Y%m%d-%H%M%S)"
  # --no-cache: a cached layer is the last build's packages.
  # --network host: DNS inside a build container does not work here (stage 06).
  if ! timeout 900 podman build --no-cache --network host -t "$_ref" -f "$_d/Containerfile" "$_d" > "$_d/log" 2>&1; then
    _e "  ✗  The patched Squid image could not be built:"; tail -5 "$_d/log" | sed 's/^/       /' >&2
    rm -rf "${_d:?}"; return 1
  fi
  rm -rf "${_d:?}"
  _record "$_ref" "$_base" || _e "  !  Built, but what is in it could not be recorded in ${REC}"
  printf '%s\n' "$_ref"
}

flaws() {
  command -v trivy >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || { _e "  ✗  Trivy or jq is missing"; return 3; }
  _w=$(mktemp -d) || return 3
  mkdir -p "$CACHE/tmp" 2>/dev/null
  _how=image; _what="$1"; _mt=""
  # An image built here is in no registry, and Podman has no socket for Trivy
  # to ask: its files are mounted read-only and scanned.
  case "$1" in localhost/*)
    _mt=$(podman image mount "$1" 2>/dev/null) && [ -d "$_mt/etc" ] || { rm -rf "${_w:?}"; return 3; }
    _how=rootfs; _what="$_mt" ;;
  esac
  TMPDIR="$CACHE/tmp" timeout 1200 trivy "$_how" --cache-dir "$CACHE" --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed \
    --quiet --no-progress --format json --output "$_w/raw" "$_what" >/dev/null 2>"$_w/err"; _rc=$?
  [ -z "$_mt" ] || podman image unmount "$1" >/dev/null 2>&1
  # No system recognised in it means nothing was compared, not "no flaws".
  if [ "$_rc" != 0 ] || ! jq -e '[.Results[]? | select(.Class == "os-pkgs")] | length > 0' "$_w/raw" >/dev/null 2>&1; then
    _e "  ✗  ${1} could not be scanned. $(grep . "$_w/err" | tail -1 | cut -c1-160)"; rm -rf "${_w:?}"; return 3
  fi
  jq -r '[.Results[]?.Vulnerabilities[]?.VulnerabilityID] | unique[]' "$_w/raw"
  rm -rf "${_w:?}"
}

case "${1:-}" in
  build) build "${2:-}" ;;
  flaws) [ -n "${2:-}" ] || { _e "Which image?"; exit 2; }; flaws "$2" ;;
  builds) builds ;;
  *) sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
