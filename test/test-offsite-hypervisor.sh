#!/usr/bin/env bash
# =============================================================================
# test-offsite-hypervisor.sh — "the hypervisor makes the offsite copies"
# =============================================================================
#
# 10.28: a VM copied off-host by its hypervisor sent nothing itself, and every
# backup reported "Off-VM backup copy FAILED", mailed with no cooldown.
# `wasp-offsite-backup.sh hypervisor "<where>"` records the operator's
# statement; `mode` tells the other tools; the backup stops reporting a failure
# and the weekly report says where the copies are made. A VM that also pushes
# its own copies keeps doing so, failures and all.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo ""
echo "Offsite copies made at the hypervisor"
mkdir -p "$T/etc" "$T/bin"
sed -e '/^if \[ "\$(id -u)" -ne 0 \]; then$/,/^fi$/d' \
    -e "s#/etc/wp-install#$T/etc#g" \
    "$REPO/payload/bin/wasp-offsite-backup.sh" > "$T/off.sh"
_o() { ${WASP_TEST_SH:-sh} "$T/off.sh" "$@" 2>&1; }

echo ""
[ "$(_o mode)" = none ] && _p "nothing set up: mode none" || _f "mode none" "$(_o mode)"
out=$(_o status)
printf '%s' "$out" | grep -q 'NOT CONFIGURED' && printf '%s' "$out" | grep -q 'hypervisor "Proxmox Backup Server' \
  && _p "status says not configured, and how to record the hypervisor instead" || _f "status none" "$out"
printf 'at=x\nfile=y\n--- push output ---\nOff-VM backup is not configured\n' > "$T/etc/offsite-last-error"
date +%s > "$T/etc/offsite-last-ok"
out=$(_o hypervisor "Proxmox Backup Server, nightly, off-site"); rc=$?
[ "$rc" = 0 ] && [ "$(_o mode)" = hypervisor ] && _p "hypervisor \"<where>\": mode hypervisor" || _f "set" "rc=$rc $out"
grep -q '^note=Proxmox Backup Server, nightly, off-site$' "$T/etc/offsite-hypervisor" && grep -q '^since=20[0-9-]*$' "$T/etc/offsite-hypervisor" \
  && grep -q '^by=' "$T/etc/offsite-hypervisor" && _p "records where, when and by whom" || _f "record" "$(cat "$T/etc/offsite-hypervisor")"
[ ! -e "$T/etc/offsite-last-error" ] && [ ! -e "$T/etc/offsite-last-ok" ] \
  && _p "the record of pushes that will never run again is cleared" || _f "cleared" "$(ls "$T/etc")"
out=$(_o status)
printf '%s' "$out" | grep -q 'MADE AT THE HYPERVISOR' && printf '%s' "$out" | grep -q 'Proxmox Backup Server, nightly' \
  && printf '%s' "$out" | grep -q 'test a\|restore test there' && _p "status says so, and that restores are tested there" || _f "status hv" "$out"
out=$(_o push); rc=$?
[ "$rc" = 1 ] && _p "push itself still refuses (there is nothing to push to)" || _f "push" "rc=$rc $out"

grep -n 'wasp-offsite-backup.sh mode' "$REPO/payload/bin/wp-db-backup.sh" >/dev/null \
  && awk '/_OFFMODE" = hypervisor/ {h=NR} /wasp-offsite-backup.sh push/ {p=NR} END {exit !(h && p && h < p)}' "$REPO/payload/bin/wp-db-backup.sh" \
  && _p "the backup asks the mode before pushing, and does not push for 'hypervisor'" || _f "backup" ""

printf 'OFFSITE_METHOD=rclone\nOFFSITE_DEST=r2:bucket/x\n' > "$T/etc/offsite.conf"
[ "$(_o mode)" = rclone ] && _p "a VM that also pushes its own copies: mode is its method" || _f "mode both" "$(_o mode)"
out=$(_o hypervisor "PBS too")
printf '%s' "$out" | grep -q 'also sends its own copies' && _p "recording the hypervisor then says the VM's own pushes continue" || _f "both" "$out"
rm -f "$T/etc/offsite.conf"
out=$(_o hypervisor off)
[ "$(_o mode)" = none ] && [ ! -e "$T/etc/offsite-hypervisor" ] && printf '%s' "$out" | grep -q 'reports that again' \
  && _p "hypervisor off: back to none, and says what that means" || _f "off" "$out"

echo ""
echo "── the weekly report"
sed -e "s#/usr/local/bin/wp-notify.sh#$T/bin/notify#g" -e "s#/usr/local/bin/wp-plugins.sh#$T/bin/plug#g" \
    "$REPO/payload/bin/wp-vuln-cron.sh" > "$T/cron.sh"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/plug"; printf '#!/bin/sh\nexit 0\n' > "$T/bin/notify"; printf '#!/bin/sh\nexit 0\n' > "$T/bin/logger"
chmod +x "$T/bin/"*
printf '#!/bin/sh\nexec %s "%s" "$@"\n' "${WASP_TEST_SH:-sh}" "$T/off.sh" > "$T/bin/off"; chmod +x "$T/bin/off"
_dig() { env PATH="$T/bin:$PATH" OFFSITE_ETC="$T/etc" VULN_STATE="$T/none" MALWARE_STATE="$T/none" WASP_OFFSITE_TOOL="$T/bin/off" \
         ${WASP_TEST_SH:-sh} "$T/cron.sh" --digest --print 2>&1; }
out=$(_dig)
printf '%s' "$out" | grep -A1 '^OFF-VM BACKUPS' | grep -q 'None: backups exist only on this VM' && _p "none: said" || _f "digest none" "$out"
_o hypervisor "Proxmox Backup Server, nightly" >/dev/null
out=$(_dig)
printf '%s' "$out" | grep -A1 '^OFF-VM BACKUPS' | grep -q 'Made at the hypervisor: Proxmox Backup Server, nightly' && _p "hypervisor: said, with where" || _f "digest hv" "$out"
_o hypervisor off >/dev/null; date +%s > "$T/etc/offsite-last-ok"; printf 'x\n' > "$T/etc/offsite-last-error"
out=$(_dig)
printf '%s' "$out" | grep -q 'Last copy sent from this VM: 0h ago' && printf '%s' "$out" | grep -q 'The last push FAILED' \
  && _p "the VM's own pushes: last copy and a failed push" || _f "digest own" "$out"

echo ""
echo "── backed up by Proxmox: each backup seen through the guest agent (10.33)"
rm -f "$T/etc/offsite-last-ok" "$T/etc/offsite-last-error" "$T/etc/offsite.conf"
mkdir -p "$T/qemu" "$T/seen"
printf '#!/bin/sh\necho "$*" >> "%s/rc.log"\nexit 0\n' "$T" > "$T/bin/rc-service"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/pgrep"; chmod +x "$T/bin/rc-service" "$T/bin/pgrep"
: > "$T/qga-port"
export WASP_HV_SEEN="$T/seen/hypervisor-seen" WASP_QGA_CONF="$T/qemu/qemu-ga.conf" WASP_QGA_PORT="$T/qga-port" \
       WASP_FREEZE_HOOK="$REPO/payload/bin/wasp-fsfreeze-hook.sh" WASP_EVENT=/nonexistent
_px() { env PATH="$T/bin:$PATH" ${WASP_TEST_SH:-sh} "$T/off.sh" "$@" 2>&1; }
_hook() { env PATH="$T/bin:$PATH" ${WASP_TEST_SH:-sh} "$REPO/payload/bin/wasp-fsfreeze-hook.sh" "$1"; }
printf '[general]\nverbose=false\n' > "$WASP_QGA_CONF"
out=$(_px proxmox "PBS pbs01, datastore wasp" --offsite yes --daily); rc=$?
{ [ "$rc" = 0 ] && grep -qx 'kind=proxmox' "$T/etc/offsite-hypervisor" && grep -qx 'offsite=yes' "$T/etc/offsite-hypervisor" \
  && grep -qx 'max_hours=36' "$T/etc/offsite-hypervisor" && [ "$(_px mode)" = hypervisor ]; } \
  && _p "proxmox \"<where>\" --offsite yes --daily: recorded, mode hypervisor" || _f "proxmox set" "rc=$rc $out"
{ grep -qx 'verbose=false' "$WASP_QGA_CONF" && grep -qx "fsfreeze-hook=$WASP_FREEZE_HOOK" "$WASP_QGA_CONF" \
  && [ "$(grep -c '^\[general\]' "$WASP_QGA_CONF")" = 1 ] && grep -q 'qemu-guest-agent restart' "$T/rc.log"; } \
  && _p "the guest agent is pointed at the hook, its own settings kept, and restarted" || _f "qga conf" "$(cat "$WASP_QGA_CONF")"
printf '%s' "$out" | grep -q 'Freeze/thaw guest' && printf '%s' "$out" | grep -q 'vzdump <vmid>' \
  && _p "...and it says what to set on Proxmox, and how to check" || _f "proxmox side" "$out"
out=$(_px verify); rc=$?
{ [ "$rc" = 1 ] && printf '%s' "$out" | grep -q 'NO Proxmox backup seen yet'; } && _p "no backup seen yet: verify fails, and says so" || _f "verify never" "rc=$rc $out"
_px hv-check >/dev/null; [ $? = 2 ] && _p "hv-check: 2 for never seen" || _f "hv-check never" ""
_hook freeze; _hook thaw
grep -q '^thaw=[0-9]*$' "$WASP_HV_SEEN" && grep -qx 'count=1' "$WASP_HV_SEEN" && _p "the hook writes each freeze and thaw down" || _f "hook" "$(cat "$WASP_HV_SEEN")"
out=$(_px verify); rc=$?
{ [ "$rc" = 0 ] && printf '%s' "$out" | grep -q 'Proxmox backed this VM up 0h ago' && printf '%s' "$out" | grep -q 'dumps in .* went with it' \
  && printf '%s' "$out" | grep -q 'Kept away from this Proxmox host'; } \
  && _p "after a backup: verify passes, and says the local dumps went with it" || _f "verify fresh" "rc=$rc $out"
out=$(_px status); rc=$?
{ [ "$rc" = 0 ] && printf '%s' "$out" | grep -q 'BACKED UP BY PROXMOX' && printf '%s' "$out" | grep -q 'Last seen   : Proxmox backed this VM up'; } \
  && _p "status: backed up by Proxmox, last seen" || _f "status px" "rc=$rc $out"
out=$(_px doctor); rc=$?
{ [ "$rc" = 0 ] && printf '%s' "$out" | grep -q 'guest agent channel is there' && printf '%s' "$out" | grep -q 'Backups seen: 1'; } \
  && _p "doctor: agent, hook and backups seen all good" || _f "doctor" "rc=$rc $out"
out=$(_px list); [ $? = 0 ] && printf '%s' "$out" | grep -q 'kept by Proxmox, not here' && _p "list: where to see the copies instead of 'not configured'" || _f "list" "$out"
printf 'freeze=%s\nthaw=%s\ncount=4\n' "$(( $(date +%s) - 50 * 3600 ))" "$(( $(date +%s) - 50 * 3600 ))" > "$WASP_HV_SEEN"
out=$(_px verify); rc=$?
{ [ "$rc" = 1 ] && printf '%s' "$out" | grep -q 'LATE: the last Proxmox backup seen was 50h ago'; } && _p "a backup 50h old on a daily job: late, and verify fails" || _f "late" "rc=$rc $out"
_px hv-check >/dev/null; [ $? = 1 ] && _p "hv-check: 1 for late" || _f "hv-check late" ""
_hook freeze; _hook thaw
out=$(_px remote-restore-drill); rc=$?
{ [ "$rc" = 1 ] && printf '%s' "$out" | grep -q 'qmrestore' && printf '%s' "$out" | grep -q 'No restore test recorded'; } \
  && _p "the restore drill gives the Proxmox steps; none recorded yet fails" || _f "drill none" "rc=$rc $out"
_px proxmox drill "restored to 9001, validate passed" >/dev/null
out=$(_px remote-restore-drill); rc=$?
{ [ "$rc" = 0 ] && printf '%s' "$out" | grep -q 'restored to 9001, validate passed'; } && _p "...recorded with 'proxmox drill', it passes" || _f "drill rec" "rc=$rc $out"
_px proxmox "PBS pbs01, datastore wasp" --offsite no --weekly >/dev/null
grep -qx 'drill=restored to 9001, validate passed' "$T/etc/offsite-hypervisor" && grep -qx 'max_hours=192' "$T/etc/offsite-hypervisor" \
  && _p "set up again: the recorded restore test is kept" || _f "keep drill" "$(cat "$T/etc/offsite-hypervisor")"
out=$(_px verify); rc=$?
{ [ "$rc" = 1 ] && printf '%s' "$out" | grep -q 'not off-site'; } && _p "a copy kept on the Proxmox host is a backup, and not off-site" || _f "not offsite" "rc=$rc $out"
out=$(_dig)
printf '%s' "$out" | grep -A2 '^OFF-VM BACKUPS' | grep -q 'Proxmox backed this VM up' && _p "the weekly report gives the last backup seen" || _f "digest px" "$out"
printf '[general]\nfsfreeze-hook=/etc/qemu/my-db-flush\n' > "$WASP_QGA_CONF"
out=$(_px proxmox "PBS" --offsite yes); rc=$?
{ [ "$rc" = 1 ] && grep -qx 'fsfreeze-hook=/etc/qemu/my-db-flush' "$WASP_QGA_CONF" && printf '%s' "$out" | grep -q 'also run'; } \
  && _p "an existing hook of the operator's own is kept, and they are told how to add WASP's" || _f "own hook" "rc=$rc $out"
printf '[general]\nfsfreeze-hook=%s\n' "$WASP_FREEZE_HOOK" > "$WASP_QGA_CONF"
_px proxmox off >/dev/null
{ [ ! -e "$T/etc/offsite-hypervisor" ] && ! grep -q fsfreeze-hook "$WASP_QGA_CONF"; } && _p "proxmox off: record and hook removed" || _f "off" "$(cat "$WASP_QGA_CONF")"
WASP_HV_SEEN="$T/seen/frozen" _hook freeze; WASP_HV_SEEN=/nonexistent/dir/x _hook freeze; rc=$?
[ "$rc" = 0 ] && _p "the hook exits 0 even when it cannot write (a failing hook would fail the freeze)" || _f "hook rc" "rc=$rc"

echo ""
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
