#!/bin/sh
# step: record the Trivy pin where it is missing; say what is next for Alpine and the Proxmox notes
#
# 10.49.
#
# Trivy. A VM whose Trivy came from apk (edge/testing) before 10.36 has no
# TRIVY_VER or anchor in pinned.env, so update.sh can never install the pinned,
# checksum-verified Trivy on it, even after that copy is removed. The pair is
# recorded here, the same values stage 10 records on a new VM. Nothing is
# downloaded and the Trivy in use is not touched: one from apk belongs to apk.
#
# Alpine. A VM still on 3.24 is told about wasp-os-upgrade.sh, which needs a
# snapshot and a reboot, so it is never run from an upgrade.
#
# Proxmox notes. The notes on the host still name the build the VM was
# installed with. The VM cannot change them (it holds no Proxmox credential),
# so the command that does is printed for the operator to run on the host.
R="${WASP_ROOT:-}"
PIN="${R}/etc/wp-install/pinned.env"
VARS="${R}/etc/wp-install/vars.sh"
TV="v0.77.0"
TV_SHA="8bae635124385ea8e63dfbf5308ea30df8de6326a01be38368360b67de65977a"

if [ -f "$PIN" ]; then
  if grep -q '^TRIVY_VER=' "$PIN" && grep -q '^TRIVY_CHECKSUMS_SHA256=' "$PIN"; then
    echo "Trivy pin: $(sed -n 's/^TRIVY_VER=//p' "$PIN" | tr -d '"' | head -1), already recorded"
  else
    tmp="${PIN}.10.49.$$"
    grep -v '^TRIVY_VER=\|^TRIVY_CHECKSUMS_SHA256=' "$PIN" > "$tmp"
    printf 'TRIVY_VER="%s"\nTRIVY_CHECKSUMS_SHA256="%s"\n' "$TV" "$TV_SHA" >> "$tmp"
    if chmod 600 "$tmp" && mv "$tmp" "$PIN"; then
      echo "Trivy pin recorded: ${TV} with its checksum anchor (nothing downloaded)"
    else
      rm -f "$tmp"; echo "Could not record the Trivy pin in pinned.env"
    fi
  fi
else
  echo "no pinned.env here; Trivy pin not recorded"
fi
_tb=$(PATH="${R}/usr/local/bin:${R}/usr/bin:${R}/bin" command -v trivy 2>/dev/null)
case "$_tb" in
  */usr/local/bin/trivy) : ;;
  */usr/bin/trivy)
    echo "Trivy in use is apk's (/usr/bin/trivy), not the pinned copy. To move to the pinned one:"
    echo "  doas apk del trivy && doas update.sh trivy     # installs ${TV}, checksum-verified, then scans" ;;
esac

_rel=$(head -1 "${R}/etc/alpine-release" 2>/dev/null | tr -cd '0-9.')
case "$_rel" in
  3.24*)
    echo "Alpine ${_rel}: 3.24's community repository (Podman, crun, the firewall bouncer) is no"
    echo "longer supported. Moving to 3.25 needs a Proxmox snapshot and a reboot:"
    echo "  doas wasp-os-upgrade.sh check" ;;
esac

_vmid=$(sed -n "s/^PVE_VMID=//p" "$VARS" 2>/dev/null | tr -d "'\"" | head -1)
echo "The Proxmox notes still name the build this VM was installed with. To update them:"
if [ -n "$_vmid" ]; then
  echo "  wasp-pve-notes.sh          # prints the command to run on the Proxmox host"
else
  echo "  wasp-pve-notes.sh <vmid>   # this VM's number in Proxmox; prints the command for the host"
fi
exit 0
