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
# =============================================================================
set -u
CACHE="${TRIVY_CACHE_DIR:-/var/cache/trivy}"
NAME=localhost/squid-patched
_e() { echo "$*" >&2; }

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
  *) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
