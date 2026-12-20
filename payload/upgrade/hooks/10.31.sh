#!/bin/sh
# step: create the security event log a SIEM reads (wasp-events.log, docs/SIEM.md)
#
# Run by wasp-upgrade.sh, once, when a VM passes 10.31, after the new tools and
# mu-plugins are installed. The file would be created by its first event in
# any case; creating it here gives it the owner and mode it is meant to have
# (33:33, 0640: WordPress appends to it, other local accounts cannot read it)
# rather than whatever umask the first writer had, and records the upgrade as
# its first line. Safe to repeat: an existing file is only re-owned.
R="${WASP_ROOT:-}"
LOG="${R}/home/wpuser/wp/logs/wasp-events.log"
TOOL="${R}/usr/local/bin/wasp-event.sh"
[ -d "$(dirname "$LOG")" ] || { echo "no /home/wpuser/wp/logs here; skipped"; exit 0; }
if [ ! -f "$LOG" ]; then
  ( umask 027; : >> "$LOG" ) || { echo "could not create ${LOG}"; exit 1; }
fi
chown 33:33 "$LOG" 2>/dev/null || true
chmod 0640 "$LOG" 2>/dev/null || true
if [ -x "$TOOL" ]; then
  WASP_EVENT_LOG="$LOG" WASP_EVENT_SOURCE=wasp-upgrade "$TOOL" system.events_enabled info \
    "Security event log enabled by the 10.31 upgrade" >/dev/null 2>&1 || true
fi
echo "security events are written to ${LOG#"$R"}: wasp-event.sh status"
exit 0
