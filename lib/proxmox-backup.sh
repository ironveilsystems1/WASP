#!/usr/bin/env bash
# =============================================================================
# lib/proxmox-backup.sh — put the new VM in a Proxmox backup job (10.45)
# =============================================================================
#
# Sourced by lib/00-preflight.sh. The installer asks which of the host's
# backup jobs (Datacenter > Backup) should copy the new VM, adds it to that
# job once the VM exists, and tells the VM, which then records each backup
# through the guest agent (wasp-offsite-backup.sh proxmox) so its own checks
# show the last backup taken.
#
# WHY
# On the first 10.44 install the VM ran for a day with no backup but its own
# nightly database dump in the VM's own disk: putting it in a backup job was a
# step on a list, after the install, and the VM's checks said "Off-VM backup
# is not configured" until someone remembered. A backup is part of building a
# server, so it is asked with the rest, and saying no is a choice the summary
# shows.
#
# Read with `pvesh ... --output-format json` and lib/pve-backup-jobs.pl (Perl's
# JSON::PP, which every Proxmox VE host has; jq is not installed there).
# WASP_PVESH replaces pvesh (tests).
# =============================================================================

_wasp_pvesh() { ${WASP_PVESH:-pvesh} "$@"; }
_WASP_PVE_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# wasp_pve_backup_jobs
#   One line per backup job, tab-separated:
#   id  enabled(0|1)  schedule  storage  all(0|1)  vmids(comma)  exclude(comma)  pool  comment
#   Nothing (and status 1) if the jobs cannot be read.
wasp_pve_backup_jobs() {
  local json
  json=$(_wasp_pvesh get /cluster/backup --output-format json 2>/dev/null) || return 1
  [[ -n "$json" ]] || return 1
  printf '%s' "$json" | perl "${_WASP_PVE_LIB}/pve-backup-jobs.pl"
}

# wasp_pve_job_field <job-line> <n>   the n-th field (1-based) of a line above
wasp_pve_job_field() { printf '%s' "$1" | cut -f"$2"; }

# wasp_pve_job_line <id>   that job's line, or nothing
wasp_pve_job_line() { wasp_pve_backup_jobs | awk -F '\t' -v id="$1" '$1 == id'; }

# wasp_pve_job_covers <job-line> <vmid>
#   0 the job already backs this VM up (listed, or "all" without excluding it),
#   1 it does not, 2 it selects by pool (this VM's pool decides).
wasp_pve_job_covers() {
  local line="$1" vmid="$2" all vmids excl pool
  all=$(wasp_pve_job_field "$line" 5); vmids=$(wasp_pve_job_field "$line" 6)
  excl=$(wasp_pve_job_field "$line" 7); pool=$(wasp_pve_job_field "$line" 8)
  if [[ "$all" == 1 ]]; then
    [[ ",${excl}," == *",${vmid},"* ]] && return 1
    return 0
  fi
  [[ -n "$pool" ]] && return 2
  [[ ",${vmids// /}," == *",${vmid},"* ]] && return 0
  return 1
}

# wasp_pve_covering <job-lines> <vmid>
#   The enabled jobs that copy this VM without being asked, one id per line: an
#   "every VM" job copies a new VM too, whatever was answered in the installer.
wasp_pve_covering() {
  local l
  while IFS= read -r l; do
    [[ -n "$l" && "$(wasp_pve_job_field "$l" 2)" == 1 ]] || continue
    wasp_pve_job_covers "$l" "$2" && wasp_pve_job_field "$l" 1
  done <<< "$1"
  return 0
}

# wasp_pve_job_describe <job-line>   one line for a person
wasp_pve_job_describe() {
  local line="$1" id en sch st all vm ex pool cm what
  # Field by field: a tab is whitespace to `read`, so empty fields between
  # tabs would collapse and shift the rest.
  id=$(wasp_pve_job_field "$line" 1); en=$(wasp_pve_job_field "$line" 2); sch=$(wasp_pve_job_field "$line" 3)
  st=$(wasp_pve_job_field "$line" 4); all=$(wasp_pve_job_field "$line" 5); vm=$(wasp_pve_job_field "$line" 6)
  ex=$(wasp_pve_job_field "$line" 7); pool=$(wasp_pve_job_field "$line" 8); cm=$(wasp_pve_job_field "$line" 9)
  if [[ "$all" == 1 ]]; then what="every VM${ex:+ except ${ex}}"
  elif [[ -n "$pool" ]]; then what="pool ${pool}"
  else what="VMs ${vm:-none}"; fi
  printf '%s  %s to %s  (%s)%s%s' "$id" "${sch:-no schedule}" "${st:-?}" "$what" \
    "$([[ "$en" == 1 ]] || printf ' DISABLED')" "${cm:+  — ${cm}}"
}

# wasp_pve_backup_add <job-id> <vmid>
#   Puts the VM in the job's list. 0 added, or already covered (said);
#   2 the job selects by pool, nothing changed (said); 1 failed (said).
wasp_pve_backup_add() {
  local id="$1" vmid="$2" line vmids new rc
  line=$(wasp_pve_job_line "$id")
  [[ -n "$line" ]] || { echo "backup job ${id} not found"; return 1; }
  wasp_pve_job_covers "$line" "$vmid"; rc=$?
  case "$rc" in
    0) echo "backup job ${id} already covers VM ${vmid}"; return 0 ;;
    2) echo "backup job ${id} selects pool $(wasp_pve_job_field "$line" 8): add VM ${vmid} to that pool (Datacenter > Permissions > Pools)"; return 2 ;;
  esac
  if [[ "$(wasp_pve_job_field "$line" 5)" == 1 ]]; then
    echo "backup job ${id} backs up every VM but excludes ${vmid}: remove it from the job's exclusions (Datacenter > Backup)"
    return 2
  fi
  vmids=$(wasp_pve_job_field "$line" 6); vmids=${vmids// /}
  new="${vmids:+${vmids},}${vmid}"
  if _wasp_pvesh set "/cluster/backup/${id}" --vmid "$new" >/dev/null 2>&1; then
    wasp_pve_job_covers "$(wasp_pve_job_line "$id")" "$vmid" \
      || { echo "backup job ${id} was changed but does not list VM ${vmid}: check it in Datacenter > Backup"; return 1; }
    echo "VM ${vmid} added to backup job ${id}"
    return 0
  fi
  echo "could not change backup job ${id} (pvesh set /cluster/backup/${id} --vmid ${new})"
  return 1
}

# wasp_pve_schedule_hours <schedule>
#   How old the last backup may be before the VM calls it late: 36 hours for a
#   job that runs every day; 192 (eight days) for one that names weekdays --
#   "sat 02:00", or "mon..fri", whose weekend gap would otherwise read as late
#   every Monday.
wasp_pve_schedule_hours() {
  local s="${1,,}"
  if [[ "$s" =~ (mon|tue|wed|thu|fri|sat|sun) ]] && [[ ! "$s" =~ mon\.\.sun|sun\.\.sat ]]; then
    echo 192
  else
    echo 36
  fi
}
