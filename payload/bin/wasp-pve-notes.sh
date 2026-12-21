#!/bin/sh
# =============================================================================
# wasp-pve-notes.sh — bring the VM's Proxmox notes up to date with what it runs
# =============================================================================
#
#   wasp-pve-notes.sh [<vmid>]     print the command to run on the Proxmox host
#   wasp-pve-notes.sh values       the build, Alpine release and date it uses
#
# 10.49. The installer writes the VM's notes on the Proxmox host (lib/07):
# "Build 10.4, Alpine 3.24.1, Installed ...". Nothing changed them after that,
# so a VM upgraded to 10.48 still read "Build 10.4" in the Proxmox panel
# (a client VM, 2026-12-20). The VM cannot change them itself, by
# design: it holds no Proxmox credential. So this prints the one command that
# does, with this VM's values in it, for the operator to run on the host.
#
# The command, run on the host as root:
#   - reads the notes as they are (pvesh, JSON, decoded with perl's JSON::PP,
#     both on every Proxmox VE host)
#   - sets the "**Build**" line to this VM's build and the release number on
#     the "**Alpine**" line to the running Alpine; adds or replaces a single
#     "**Upgraded**" line under "**Installed**"
#   - leaves every other line alone, the operator's own notes included
#   - writes them back with qm set, and says so; nothing is written if the
#     notes could not be read
#
# The VM's Proxmox ID is recorded at install from 10.49 (PVE_VMID in vars.sh);
# an older VM names it: wasp-pve-notes.sh 500.
# =============================================================================
set -u
VARS="${WASP_VARS:-/etc/wp-install/vars.sh}"
REL_FILE="${WASP_ALPINE_RELEASE_FILE:-/etc/alpine-release}"
[ -r "$VARS" ] && . "$VARS" 2>/dev/null

BUILD="${WASP_VERSION:-unknown}"
ALPINE=$(head -1 "$REL_FILE" 2>/dev/null | tr -cd '0-9.')
DATE=$(date -u +%Y-%m-%d)

case "${1:-}" in
  values)
    printf 'build=%s alpine=%s date=%s vmid=%s\n' "$BUILD" "${ALPINE:-unknown}" "$DATE" "${PVE_VMID:-unknown}"
    exit 0 ;;
  -h|--help)
    sed -n '4,7p' "$0"; exit 0 ;;
esac

VMID="${1:-${PVE_VMID:-}}"
case "$VMID" in
  ''|*[!0-9]*)
    echo "This VM's Proxmox ID is not recorded (VMs installed before 10.49). Name it:" >&2
    echo "  wasp-pve-notes.sh <vmid>        (the number in the Proxmox tree, e.g. 500)" >&2
    exit 1 ;;
esac
case "$BUILD$ALPINE" in *[!0-9.a-z]*) echo "Unexpected build or Alpine value; not printing a command." >&2; exit 1 ;; esac
[ -n "$ALPINE" ] || { echo "Cannot read ${REL_FILE}." >&2; exit 1; }

echo "Run this on the Proxmox host, as root (it changes only this VM's notes):"
echo ""
# One line, single-quoted program, no single quote inside it.
cat <<CMD
VMID=${VMID} B=${BUILD} A=${ALPINE} U=${DATE}; F=/tmp/wasp-notes-\$VMID; pvesh get "/nodes/\$(hostname)/qemu/\$VMID/config" --output-format json | B=\$B A=\$A U=\$U perl -MJSON::PP -0777 -ne '\$d = decode_json(\$_)->{description} // ""; (\$b, \$a, \$u) = @ENV{qw(B A U)}; \$d =~ s/^\\*\\*Build\\*\\*[ \\t].*\$/**Build** \$b/m or \$d = "**Build** \$b\\n\$d"; \$d =~ s/^(\\*\\*Alpine\\*\\*[ \\t]+)[0-9][0-9.]*/\$1\$a/m; \$d =~ s/^\\*\\*Upgraded\\*\\*[^\\n]*\\n?//mg; \$d =~ s/^(\\*\\*Installed\\*\\*[^\\n]*)\$/\$1\\n**Upgraded** \$u/m or \$d =~ s/^(\\*\\*Build\\*\\*[^\\n]*)\$/\$1\\n**Upgraded** \$u/m; print \$d' > "\$F" && [ -s "\$F" ] && qm set "\$VMID" --description "\$(cat "\$F")" && echo "VM \$VMID notes: Build \$B, Alpine \$A, Upgraded \$U" || echo "VM \$VMID notes not changed"; rm -f "\$F"
CMD
echo ""
echo "It reads the notes first and writes nothing if it cannot; every other line is kept."
