#!/bin/sh
# step: say how to let this VM see its Proxmox backups, if it is recorded as backed up at the hypervisor
#
# Run by wasp-upgrade.sh, once, when a VM passes 10.33. Changes nothing: a VM
# recorded with `hypervisor "<where>"` (10.28) stays a note nobody can check
# until the operator says it is Proxmox, because only they know that. This
# says how, in the upgrade's own output, where it will be read.
R="${WASP_ROOT:-}"
HV="${R}/etc/wp-install/offsite-hypervisor"
if [ -r "$HV" ] && [ "$(sed -n 's/^kind=//p' "$HV" | tail -1)" != proxmox ]; then
  echo "recorded as backed up at the hypervisor ($(sed -n 's/^note=//p' "$HV" | tail -1));"
  echo "if that is Proxmox, let this VM see and check each backup: doas wasp-offsite-backup.sh proxmox"
else
  echo "nothing to do"
fi
exit 0
