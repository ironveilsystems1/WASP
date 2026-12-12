#!/usr/bin/env bash
# 02-image-and-disk.sh — part of install.sh (host-side, runs on the Proxmox VE host).
# Storage type detection, and the VM's disk image built from Alpine's signed packages (lib/alpine-image.sh, 10.43).
# Sourced by install.sh in order -- do not run this file directly; it
# depends on variables and functions (msg_*, TMPDIR, REPO_DIR, MNT, etc.)
# that install.sh and earlier lib files set up.

# ── Storage type ──────────────────────────────────────────────────────────────
STYPE=$(pvesm status -storage "$STORAGE" 2>/dev/null | awk 'NR>1{print $2}')
case "$STYPE" in
  nfs|dir)  DISK_EXT=".qcow2"; DISK_REF="${VMID}/"; DISK_FMT="-format qcow2" ;;
  btrfs)    DISK_EXT=".raw";   DISK_REF="${VMID}/"; DISK_FMT="-format raw"   ;;
  *)        DISK_EXT="";       DISK_REF="";          DISK_FMT="-format raw"   ;;
esac
DISK0="vm-${VMID}-disk-0${DISK_EXT}"
DISK0_REF="${STORAGE}:${DISK_REF}${DISK0}"
case "$STYPE" in
  nfs|dir|btrfs) DISK_OPTS="${DISK0_REF},size=${DISK}"                 ;;
  *)             DISK_OPTS="${DISK0_REF},discard=on,ssd=1,size=${DISK}" ;;
esac

# ── Build the VM's disk image from Alpine's packages (10.43) ────────────────
# Until 10.42 this downloaded Alpine's prebuilt BIOS cloud image and checked
# it against a .sha512 fetched from the same server. Alpine stopped making
# that image for x86_64 after 3.24.1, so the image is now built here, by the
# vendored alpine-make-vm-image (lib/vendor/README.md), at the VM's full disk
# size. Every package is verified against Alpine's signing keys as it is
# installed, which is stronger than a hash from the same server, and holds
# under either deployment profile; a package that fails it stops the build.
WORK_IMG="/tmp/wp-vm-${VMID}-alpine.qcow2"
_IMG_LOG=$(mktemp "${TMPDIR:-/tmp}/wasp-image-build.XXXXXX")
msg_info "Building the Alpine ${ALPINE_MINOR} disk image (${DISK}) from Alpine's signed packages…"
modprobe nbd max_part=8 2>/dev/null || true
if wasp_build_alpine_image "$WORK_IMG" "$DISK" "$ALPINE_BRANCH" "$_IMG_LOG"; then
  msg_ok "Disk image built: Alpine ${ALPINE_MINOR}, linux-lts, ${DISK}"
  rm -f "$_IMG_LOG"
  # The builder's output, before WASP adds anything; kept in the VM's build
  # record (lib/04). It names this one build: a rebuild gives another value.
  IMG_SHA256=$(sha256sum "$WORK_IMG" | awk '{print $1}')
  msg_ok "Built image sha256: ${IMG_SHA256} (kept in the VM's build record)"
else
  echo ""
  tail -n 25 "$_IMG_LOG" | sed 's/^/    /'
  rm -f "$WORK_IMG"
  msg_error "Building the Alpine ${ALPINE_MINOR} image failed (the last lines are above; the full log is ${_IMG_LOG}). A refused package signature or a mirror that did not answer both end here, before any VM exists."
fi

# ── Build nftables ruleset (host-side substitution) ───────────────────────────
