#!/bin/sh
# =============================================================================
# wasp-fsfreeze-hook.sh — note each Proxmox backup of this VM (10.33)
# =============================================================================
#   Run by the QEMU guest agent, never by hand: "freeze" just before Proxmox
#   freezes the filesystems for a backup or snapshot, "thaw" just after.
#
# Set up by `wasp-offsite-backup.sh proxmox`, which points qemu-ga at it
# (fsfreeze-hook= in /etc/qemu/qemu-ga.conf). It writes the time down, and
# that time is what every backup check on the VM tests: wasp-offsite-backup.sh
# verify, validate-wordpress.sh, the self-test, the triage, the weekly report
# and the Hive.
#
# KEPT TINY ON PURPOSE. The agent waits for this to finish before it freezes,
# and a hook that fails makes the freeze fail, so Proxmox takes the backup
# without a consistent filesystem. So: no network, no containers, nothing that
# can hang, and exit 0 whatever happens. "freeze" writes one small file while
# the filesystem is still writable; the event and syslog line wait for "thaw".
# =============================================================================
SEEN="${WASP_HV_SEEN:-/var/lib/wasp-backup/hypervisor-seen}"
now=$(date +%s)
_get() { sed -n "s/^$1=//p" "$SEEN" 2>/dev/null | tail -1; }
_put() {  # freeze thaw count
  mkdir -p "$(dirname "$SEEN")" 2>/dev/null
  printf 'freeze=%s\nthaw=%s\ncount=%s\n' "$1" "$2" "$3" > "${SEEN}.new" 2>/dev/null \
    && mv -f "${SEEN}.new" "$SEEN" 2>/dev/null
}
case "${1:-}" in
  freeze)
    _put "$now" "$(_get thaw)" "$(_get count)" ;;
  thaw)
    _f=$(_get freeze); _n=$(_get count)
    _n=$(( ${_n:-0} + 1 ))
    _put "${_f:-$now}" "$now" "$_n"
    _s=$(( now - ${_f:-$now} ))
    logger -t wasp-backup "Proxmox backup or snapshot of this VM: filesystem frozen ${_s}s" 2>/dev/null
    _e="${WASP_EVENT:-/usr/local/bin/wasp-event.sh}"
    [ -x "$_e" ] && WASP_EVENT_SOURCE=wasp-fsfreeze-hook "$_e" backup.hypervisor info \
      "Proxmox backup or snapshot of this VM seen" result=seen frozen_secs="$_s" >/dev/null 2>&1 ;;
esac
exit 0
