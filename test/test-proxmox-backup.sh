#!/usr/bin/env bash
# =============================================================================
# test-proxmox-backup.sh — the installer puts the VM in a Proxmox backup job
# =============================================================================
#
# 10.45. lib/proxmox-backup.sh reads the host's backup jobs through pvesh (a
# stand-in here, holding jobs as Proxmox VE returns them), adds the new VM to
# the one chosen, and works out how old a backup may be before the VM calls it
# late. The question (lib/01), the add (lib/07), the variables (lib/06) and the
# VM's record (stage 10) are checked to be wired together.
#
#   jobs        read and described: a VM list, every VM with exclusions, a
#               pool, a disabled job; an unreadable answer is "none", not a crash
#   add         appended to the job's list and read back; already covered by
#               "all" or the list: unchanged, said; excluded from "all" or
#               chosen by pool: unchanged, said what to do; pvesh refusing:
#               said, status 1
#   schedule    daily jobs 36 hours, weekday jobs eight days
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo ""
echo "Proxmox backup job"
command -v perl >/dev/null 2>&1 && perl -MJSON::PP -e 1 2>/dev/null || { _f "perl with JSON::PP is required" "it is on every Proxmox VE host"; exit 1; }

# pvesh: get returns $T/jobs.json; set --vmid rewrites that job in it.
cat > "$T/pvesh" <<EOF
#!/bin/sh
case "\$1" in
  get) [ -f "$T/broken" ] && { echo "not json"; exit 0; }; cat "$T/jobs.json" ;;
  set)
    [ -f "$T/refuse" ] && exit 1
    id=\${2#/cluster/backup/}; [ "\$3" = --vmid ] || exit 2
    perl -MJSON::PP -e 'my (\$f, \$id, \$v) = @ARGV; open my \$h, "<", \$f; local \$/; my \$d = decode_json(<\$h>);
      \$_->{vmid} = \$v for grep { \$_->{id} eq \$id } @\$d; open \$h, ">", \$f; print \$h encode_json(\$d);' "$T/jobs.json" "\$id" "\$4" ;;
esac
EOF
chmod +x "$T/pvesh"
cat > "$T/jobs.json" <<'J'
[{"id":"backup-nightly","enabled":1,"schedule":"21:00","storage":"pbs01","vmid":"101,102","mode":"snapshot","comment":"client sites"},
 {"id":"backup-all","enabled":1,"schedule":"sat 02:00","storage":"local","all":1,"exclude":"999"},
 {"id":"backup-pool","schedule":"mon..fri 01:00","storage":"nfs","pool":"clients"},
 {"id":"backup-off","enabled":0,"schedule":"03:00","storage":"usb","vmid":""}]
J
. "$REPO/lib/proxmox-backup.sh"
export WASP_PVESH="$T/pvesh"

jobs=$(wasp_pve_backup_jobs)
[ "$(printf '%s\n' "$jobs" | grep -c .)" = 4 ] && _p "the host's four jobs are read" || _f "jobs" "$jobs"
l=$(wasp_pve_job_line backup-nightly)
[ "$(wasp_pve_job_field "$l" 4)" = pbs01 ] && [ "$(wasp_pve_job_field "$l" 6)" = 101,102 ] && [ "$(wasp_pve_job_field "$l" 2)" = 1 ] \
  && _p "a job's storage, VM list and state" || _f "fields" "$l"
d=$(wasp_pve_job_describe "$l")
[ "$d" = "backup-nightly  21:00 to pbs01  (VMs 101,102)  — client sites" ] && _p "described for a person: $d" || _f "describe" "$d"
d=$(wasp_pve_job_describe "$(wasp_pve_job_line backup-all)")
case "$d" in *"every VM except 999"*) _p "every VM, with its exclusions" ;; *) _f "describe all" "$d" ;; esac

# 10.83: an "every VM" job copies a new VM whatever was answered: said, not "no backup".
c=$(wasp_pve_covering "$jobs" 955); [ "$c" = backup-all ] && _p "a new VM is covered by the every-VM job alone" || _f "covering 955" "$c"
c=$(wasp_pve_covering "$jobs" 999); [ -z "$c" ] && _p "...not one that job excludes" || _f "covering 999" "$c"
c=$(wasp_pve_covering "$(printf '%s\n' "$jobs" | awk -F'\t' -v OFS='\t' '$1=="backup-all"{$2=0} 1')" 955); [ -z "$c" ] && _p "...nor by a job that is switched off" || _f "covering off" "$c"
o=$(msg_warn() { echo "$*"; }; VMID=955; _PVJ="$jobs"; _c=n; eval "$(sed -n "/^ *''|n|N|no|none)\$/,/unset _cov ;;/p" "$REPO/lib/01-interactive-setup.sh" | sed '1s/.*//;$s/ ;;$//')"; echo "[$PVE_BACKUP_COVERED]")
case "$o" in *"Job backup-all copies every VM"*"exclude VM 955"*"[job backup-all, which copies every VM]") _p "answering n to that says so, in the summary too" ;; *) _f "answer n" "$o" ;; esac
d=$(wasp_pve_job_describe "$(wasp_pve_job_line backup-off)")
case "$d" in *DISABLED*) _p "a disabled job says so" ;; *) _f "describe off" "$d" ;; esac
[ "$(wasp_pve_job_field "$(wasp_pve_job_line backup-pool)" 2)" = 1 ] && _p "no 'enabled' field means enabled, as Proxmox does" || _f "enabled default" ""
touch "$T/broken"; o=$(wasp_pve_backup_jobs); rc=$?; rm -f "$T/broken"
[ "$rc" != 0 ] && [ -z "$o" ] && _p "an answer that is not JSON: no jobs, status 1, no crash" || _f "broken" "rc=$rc $o"

echo ""
o=$(wasp_pve_backup_add backup-nightly 506); rc=$?
[ "$rc" = 0 ] && [ "$o" = "VM 506 added to backup job backup-nightly" ] && [ "$(wasp_pve_job_field "$(wasp_pve_job_line backup-nightly)" 6)" = 101,102,506 ] \
  && _p "added to the job's list, and read back" || _f "add" "rc=$rc $o"
cp "$T/jobs.json" "$T/before"
o=$(wasp_pve_backup_add backup-nightly 506); rc=$?
[ "$rc" = 0 ] && cmp -s "$T/before" "$T/jobs.json" && case "$o" in *"already covers"*) true ;; *) false ;; esac \
  && _p "already in it: unchanged, said" || _f "again" "rc=$rc $o"
o=$(wasp_pve_backup_add backup-all 506); rc=$?
[ "$rc" = 0 ] && cmp -s "$T/before" "$T/jobs.json" && _p "a job for every VM already covers it" || _f "all" "rc=$rc $o"
o=$(wasp_pve_backup_add backup-all 999); rc=$?
[ "$rc" = 2 ] && case "$o" in *"excludes 999"*) true ;; *) false ;; esac && _p "excluded from 'every VM': unchanged, and what to do" || _f "excluded" "rc=$rc $o"
o=$(wasp_pve_backup_add backup-pool 506); rc=$?
[ "$rc" = 2 ] && case "$o" in *"pool clients"*) true ;; *) false ;; esac && cmp -s "$T/before" "$T/jobs.json" \
  && _p "a job that selects a pool: unchanged, said which pool" || _f "pool" "rc=$rc $o"
o=$(wasp_pve_backup_add backup-off 507); rc=$?
[ "$rc" = 0 ] && [ "$(wasp_pve_job_field "$(wasp_pve_job_line backup-off)" 6)" = 507 ] && _p "an empty list gets just this VM" || _f "empty" "rc=$rc $o"
touch "$T/refuse"; o=$(wasp_pve_backup_add backup-nightly 600); rc=$?; rm -f "$T/refuse"
[ "$rc" = 1 ] && case "$o" in *"could not change backup job"*) true ;; *) false ;; esac && _p "pvesh refusing: said, status 1" || _f "refuse" "rc=$rc $o"
o=$(wasp_pve_backup_add no-such-job 506); rc=$?
[ "$rc" = 1 ] && _p "a job that does not exist: status 1" || _f "missing" "rc=$rc $o"

echo ""
for c in "21:00|36" "daily|36" "mon..sun 03:00|36" "sat 02:00|192" "mon..fri 01:00|192" "sun,wed 04:00|192"; do
  s=${c%|*}; w=${c#*|}; g=$(wasp_pve_schedule_hours "$s")
  [ "$g" = "$w" ] || _f "schedule '$s'" "got $g, want $w"
done
_p "a daily job may be 36 hours old before it is late; one on named weekdays, eight days"

echo ""
echo "the question"
sed -n '/^# ── Proxmox backup (10.45)/,/^unset _PVJ$/p' "$REPO/lib/01-interactive-setup.sh" > "$T/q.sh"
cp "$T/before" "$T/jobs.json"
_q() {  # answers -> the variables the question sets
  printf "$1" | bash -c 'msg_ok() { echo "OK: $*"; }; msg_warn() { echo "WARN: $*"; }; BLD=; CL=; YW=
    . "$1"; . "$2"; echo "JOB=$PVE_BACKUP_JOB ST=$PVE_BACKUP_STORAGE OFF=$PVE_BACKUP_OFFSITE H=$PVE_BACKUP_HOURS"; echo "NOTE=$PVE_BACKUP_NOTE"' \
    _ "$REPO/lib/proxmox-backup.sh" "$T/q.sh" 2>&1
}
o=$(_q '1\ny\n')
printf '%s' "$o" | grep -q '^JOB=backup-nightly ST=pbs01 OFF=yes H=36$' && printf '%s' "$o" | grep -q '1) backup-nightly' \
  && _p "job 1, kept off this host: the job, its storage, off-site yes, 36 hours" || _f "q 1" "$o"
o=$(_q '2\n\n')
printf '%s' "$o" | grep -q '^JOB=backup-all ST=local OFF=no H=192$' && _p "a weekly job: eight days; Enter means not off-site" || _f "q 2" "$o"
o=$(_q 'backup-off\nn\n')
printf '%s' "$o" | grep -q '^JOB=backup-off ' && printf '%s' "$o" | grep -q 'DISABLED' && _p "chosen by id; a disabled job is warned about" || _f "q id" "$o"
o=$(_q 'n\n')
printf '%s' "$o" | grep -q '^JOB= ' && printf '%s' "$o" | grep -q 'backup-all copies every VM' && _p "n, beside an every-VM job: said that it is copied all the same" || _f "q n, every VM" "$o"
cp "$T/jobs.json" "$T/keep"; printf '%s' '[{"id":"backup-nightly","enabled":1,"schedule":"21:00","storage":"pbs01","vmid":"101"}]' > "$T/jobs.json"; o=$(_q 'n\n'); cp "$T/keep" "$T/jobs.json"
printf '%s' "$o" | grep -q '^JOB= ' && printf '%s' "$o" | grep -q 'only its own nightly database dump' && _p "n: no job, and what that leaves, said" || _f "q n" "$o"
o=$(_q '9\n')
printf '%s' "$o" | grep -q '^JOB= ' && printf '%s' "$o" | grep -q 'is not one of the jobs' && _p "a number that is not listed: no job, said" || _f "q 9" "$o"
o=$(printf '' | WASP_PVE_BACKUP_JOB=backup-nightly WASP_PVE_BACKUP_OFFSITE=no bash -c 'msg_ok() { :; }; msg_warn() { :; }; BLD=; CL=; YW=
    . "$1"; . "$2"; echo "JOB=$PVE_BACKUP_JOB OFF=$PVE_BACKUP_OFFSITE"' _ "$REPO/lib/proxmox-backup.sh" "$T/q.sh" 2>&1)
printf '%s' "$o" | grep -q '^JOB=backup-nightly OFF=no$' && _p "presettable: WASP_PVE_BACKUP_JOB and WASP_PVE_BACKUP_OFFSITE" || _f "preset" "$o"
echo '[]' > "$T/jobs.json"
o=$(_q '\n')
printf '%s' "$o" | grep -q 'No backup jobs on this host' && printf '%s' "$o" | grep -q '^JOB= ' && _p "a host with no jobs: said, with what to do" || _f "q none" "$o"
cp "$T/before" "$T/jobs.json"

echo ""
echo "wired together"
grep -q 'wasp_pve_backup_jobs' "$REPO/lib/01-interactive-setup.sh" && grep -q '"Proxmox backup:"' "$REPO/lib/01-interactive-setup.sh" \
  && _p "the questions list the jobs and the summary says which, or NONE" || _f "lib/01" ""
grep -q 'wasp_pve_backup_add "$PVE_BACKUP_JOB" "$VMID"' "$REPO/lib/07-vm-create-and-start.sh" \
  && awk '/wasp_pve_backup_add/ {a=NR} /^qm create/ {c=NR} END {exit !(a && c && c < a)}' "$REPO/lib/07-vm-create-and-start.sh" \
  && _p "lib/07 adds the VM once it exists" || _f "lib/07" ""
for v in PVE_BACKUP_JOB PVE_BACKUP_NOTE PVE_BACKUP_OFFSITE PVE_BACKUP_HOURS; do
  grep -q "^${v}=\$(_vars_q" "$REPO/lib/06-vars-and-payload-inject.sh" || _f "vars.sh lacks $v" ""
done
_p "the choice reaches the VM in vars.sh"
grep -q 'wasp-offsite-backup.sh proxmox "${PVE_BACKUP_NOTE:-' "$REPO/payload/stages/10-security-tooling-and-validation.sh" \
  && _p "and stage 10 records it with wasp-offsite-backup.sh proxmox" || _f "stage 10" ""
grep -q '\. "${REPO_DIR}/lib/proxmox-backup.sh"' "$REPO/lib/00-preflight.sh" && _p "lib/00 loads it" || _f "lib/00" ""

echo ""
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
