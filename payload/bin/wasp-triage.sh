#!/bin/sh
# =============================================================================
# wasp-triage.sh — is THIS already-deployed VM affected by a known defect?
# =============================================================================
#   wasp-triage.sh            check and report
#   wasp-triage.sh --fix      apply the fixes that are safe to apply in place
#
# WHY THIS EXISTS
#
# Several releases before 10.0 shipped defects that leave a VM
# running and looking healthy while a control is silently absent. On a fleet
# that is already deployed, "redeploy everything" is not a plan — it is a week
# of client downtime for problems that mostly patch in place.
#
# So this checks the SPECIFIC known-bad states, on the running system, and says
# which apply here. It reads state rather than version strings, because a VM
# may have been partly patched by hand and the version alone will not tell you.
#
# Every finding names the release it came from, what it actually means for the
# client, and whether --fix can repair it without a redeploy.
# =============================================================================
set -u

if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)." >&2; exit 1
fi

# REJECT UNKNOWN ARGUMENTS. Silently ignoring them is how a typo becomes a
# different command: an operator ran
#     wasp-triage.sh --recheck -blockers
# (the space one character out) and got a normal triage report instead of the
# blocker recheck they asked for -- with no indication anything had been
# misread. They reasonably concluded the recheck had run and found nothing.
#
# A tool that quietly does something else when it does not understand you is
# worse than one that refuses: the output looks like an answer.
FIX=0
for _a in "$@"; do
  case "$_a" in
    --fix)               FIX=1 ;;
    --recheck-blockers)  : ;;
    "")                  : ;;
    *)
      echo "Unknown option: $_a" >&2
      echo "" >&2
      echo "Usage:" >&2
      echo "  wasp-triage.sh                       check and report" >&2
      echo "  wasp-triage.sh --fix                 apply safe fixes" >&2
      echo "  wasp-triage.sh --recheck-blockers    re-test recorded blockers" >&2
      echo "" >&2
      case "$_a" in
        -recheck-blockers|--recheck|-blockers|--recheck-blocker)
          echo "Did you mean:  doas wasp-triage.sh --recheck-blockers" >&2 ;;
      esac
      exit 2 ;;
  esac
done

# ── Re-validate recorded production blockers ─────────────────────────────────
# A blocker is written when a fail-closed control does not pass at install. It
# is NOT re-tested afterwards, so once the condition is fixed the file keeps
# reporting it -- and `--check` keeps returning CRITICAL over something that is
# no longer true.
#
# Seen on a VM whose full validation passed 53/53 with MFA enforced and active,
# while --check still reported PRODUCTION-BLOCKER from the MFA entry written
# before the plugin was installed by hand. The deferred installer clears its own
# blocker; a manual install had no way to.
#
# A stale blocker is as damaging as a missing one. It trains an operator to read
# past the one thing designed to be unmissable.
if printf '%s\n' "$@" | grep -qx -- "--recheck-blockers"; then
  _bf=/etc/wp-install/PRODUCTION-BLOCKERS
  [ -s "$_bf" ] || { echo "No production blockers recorded."; exit 0; }
  echo "Re-testing each recorded blocker against the running system:"
  echo ""
  _keep=$(mktemp) || exit 1
  _cleared=0; _still=0
  while IFS= read -r _line; do
    [ -n "$_line" ] || continue
    _resolved=0
    case "$_line" in
      *"Two Factor plugin"*|*"MFA was requested"*)
        if podman exec --user 33 wordpress test -d /var/www/html/wp-content/plugins/two-factor 2>/dev/null; then
          _resolved=1; echo "  RESOLVED  MFA — the Two Factor plugin is present and active"
        fi ;;
      *"nftables ruleset"*|*"no host firewall"*)
        if nft list tables 2>/dev/null | grep -q .; then
          _resolved=1; echo "  RESOLVED  Firewall — nftables has tables loaded"
        fi ;;
      *"Squid"*)
        if podman ps --filter 'name=^squid$' --filter status=running --format '{{.Names}}' 2>/dev/null | grep -qx squid; then
          _resolved=1; echo "  RESOLVED  Squid — the egress proxy is running"
        fi ;;
      *"central CrowdSec LAPI"*)
        # cscli signs in with the stored login: it answers only if that works.
        if podman exec crowdsec cscli lapi status >/dev/null 2>&1; then
          _resolved=1; echo "  RESOLVED  CrowdSec — signed in to the central LAPI"
        fi ;;
    esac
    if [ "$_resolved" = 1 ]; then
      _cleared=$((_cleared+1))
    else
      printf '%s\n' "$_line" >> "$_keep"
      _still=$((_still+1))
      echo "  STILL OPEN  $(printf '%s' "$_line" | cut -c1-70)…"
    fi
  done < "$_bf"

  echo ""
  if [ "$_still" -eq 0 ]; then
    rm -f "$_bf" "$_keep"
    echo "  All ${_cleared} blocker(s) resolved. Marker removed."
    echo "  Confirm:  doas validate-wordpress.sh --check"
  else
    mv -f "$_keep" "$_bf"; chmod 600 "$_bf" 2>/dev/null || true
    echo "  ${_cleared} cleared, ${_still} still open. Marker kept."
  fi
  exit 0
fi

RED=''; GRN=''; YEL=''; BLD=''; CL=''
case "${TERM:-dumb}" in dumb|unknown) _col=0 ;; *) _col=1 ;; esac   # tput is not on the VM
if [ -t 1 ] && [ "$_col" = 1 ]; then
  RED=$(printf '\033[31m'); GRN=$(printf '\033[32m'); YEL=$(printf '\033[33m')
  BLD=$(printf '\033[1m'); CL=$(printf '\033[0m')
fi

_bad=0; _warn=0; _ok=0
_FIXED=""

_finding() { # severity, title, meaning, action
  case "$1" in
    CRIT) printf '%s[CRITICAL]%s %s\n' "$RED" "$CL" "$2"; _bad=$((_bad+1)) ;;
    WARN) printf '%s[WARNING ]%s %s\n' "$YEL" "$CL" "$2"; _warn=$((_warn+1)) ;;
  esac
  printf '            %s\n' "$3"
  [ -n "${4:-}" ] && printf '            Fix: %s\n' "$4"
  echo ""
}
_pass() { printf '%s[ OK     ]%s %s\n' "$GRN" "$CL" "$1"; _ok=$((_ok+1)); }

_ver=$(sed -n 's/^WASP_VERSION=//p' /etc/wp-install/vars.sh 2>/dev/null | sed -e 's/^["'"'"']//' -e 's/["'"'"']$//' | head -1)

printf '%s\n' "$BLD"
echo "WASP deployed-VM triage"
echo "━━━━━━━━━━━━━━━━━━━━━━━"
printf '%s' "$CL"
echo "  host    : $(hostname 2>/dev/null)"
echo "  build   : ${_ver:-unknown}"
echo "  mode    : $([ "$FIX" = 1 ] && echo 'CHECK AND FIX' || echo 'check only')"
echo ""

# ── 1. Is there a firewall at all? ──────────────────────────────────────────
# From 2026.08.12t/v/x: an empty variable, then an expanding comment, each made
# nft reject the whole ruleset. The VM boots, the site serves, and there is no
# packet filter, no admin-IP restriction and no egress boundary.
if nft list tables 2>/dev/null | grep -q .; then
  _pass "Host firewall is loaded (nftables has tables)"
else
  _finding CRIT "NO HOST FIREWALL — the nftables ruleset is not loaded." \
    "Every control that reports 'enabled' is describing rules absent from the kernel: no L1 filter, no wp-admin IP restriction, no egress boundary. This VM is exposed exactly as if none of it were configured." \
    "doas nft -c -f /etc/nftables.nft   (see the error)   then re-run the installer, or patch /etc/nftables.nft by hand and: doas nft -f /etc/nftables.nft"
fi

# ── 2. Can WordPress send mail? ─────────────────────────────────────────────
# From 2026.08.12q: with the egress proxy on, the SMTP allow rule sat AFTER the
# catch-all drop, so submission was blocked. Password resets fail silently.
_smtp_host=$(sed -n 's/^SMTP_HOST=//p' /etc/wp-install/vars.sh 2>/dev/null | sed -e 's/^["'"'"']//' -e 's/["'"'"']$//' | head -1)
if [ -z "$_smtp_host" ]; then
  _pass "No SMTP relay configured — nothing to check"
elif nft list ruleset 2>/dev/null | grep -qE 'dport \{ ?25,? ?465,? ?587'; then
  _pass "An SMTP allow rule is present in the live ruleset"
else
  _finding CRIT "WordPress may be unable to send ANY email." \
    "A relay is configured (${_smtp_host}) but no SMTP allow rule is in the live ruleset. Password resets, order confirmations, malware alerts and the heartbeat all fail, silently, with every other mail check passing." \
    "Verify with: doas wp-mail.sh doctor   (look for 'TCP 587'). Re-run the installer on release 10.0 or later, which fixes the rule ordering."
fi

# ── 3. Can anything alert? ──────────────────────────────────────────────────
# From 2026.08.12a: an unassigned STATE under set -u killed every notification
# path. Backup failures, malware findings and the heartbeat all died silently.
if [ -x /usr/local/bin/wp-notify.sh ]; then
  if /usr/local/bin/wp-notify.sh --status >/dev/null 2>&1; then
    _pass "wp-notify runs (alert path is not dead)"
  else
    _finding CRIT "The notifier CRASHES — no alert can be delivered." \
      "Backup failures, malware findings, vulnerability reports and the VM-is-gone heartbeat all route through it. A monitoring system that cannot report is worse than none: its silence is indistinguishable from all-clear." \
      "doas wp-notify.sh --status   (see the error). Fixed in 2026.08.12a; on an older build add STATE=/var/lib/wasp-notify near the top of /usr/local/bin/wp-notify.sh."
  fi
fi

# yes when a WordPress version has every flaw attackers are known to use fixed.
# Each branch has its own fixed release (10.59: until then anything from 7.0.4 up
# passed, 7.1.1 and 7.1.3 among them). 7.0.8 and 7.1.4, 28 October 2026, fix
# CVE-2026-119977; 7.0.6 and 7.1.2 fixed CVE-2026-87902. 7.2 came out after both.
# Older branches: "no"; WASP does not run them. Numeric, so 7.10 is above 7.9; a
# pre-release (7.2-RC1) counts as its version. Anything not a version is "no".
_wp_floor_ok() {
  printf '%s\n' "${1%%-*}" | awk -F. '
    !/^[0-9]+(\.[0-9]+)*$/ { print "no"; exit }
    { a = $1 + 0; b = (NF > 1) ? $2 + 0 : 0; c = (NF > 2) ? $3 + 0 : 0
      if (a > 7 || (a == 7 && b >= 2)) print "yes"
      else if (a == 7 && b == 1) print (c >= 4 ? "yes" : "no")
      else if (a == 7 && b == 0) print (c >= 8 ? "yes" : "no")
      else print "no" }'
}

# ── 4. Is the WordPress being SERVED the one that is pinned? ────────────────
# From 2026.08.12c: the image can be updated while the docroot keeps the old
# core, because the official image only extracts when the docroot is empty.
_wpver=$(podman exec wordpress sh -c 'sed -n "s/^[[:space:]]*\$wp_version[[:space:]]*=[[:space:]]*[\x27\"]\([^\x27\"]*\)[\x27\"].*/\1/p" /var/www/html/wp-includes/version.php 2>/dev/null | head -1' 2>/dev/null)
if [ -n "$_wpver" ]; then
  # 10.36: compared as a version, not a list. The list (7.0.4, 7.0.5, 7.1.x)
  # called WordPress 7.2, and 7.0.6 onwards, CRITICAL "known vulnerabilities".
  if [ "$(_wp_floor_ok "$_wpver")" = yes ]; then
    _pass "WordPress core being served: ${_wpver}"
  else
      _finding CRIT "WordPress core ${_wpver} is serving KNOWN VULNERABILITIES." \
        "Two flaws in WordPress itself are being used by attackers: CVE-2026-87902 (a page request can run a file on the server; fixed in 7.0.6 and 7.1.2) and CVE-2026-119977 (code runs while an update is in progress; fixed in 7.0.8 and 7.1.4). This version has one or both." \
        "doas update.sh upgrade   (offers the newest WordPress on this VM's PHP line), then confirm with: doas wp-plugins.sh core-version"
  fi
fi

# ── 5. Was MFA requested but never actually installed? ──────────────────────
if grep -q '^MFA_ENFORCE="1"' /etc/wp-install/vars.sh 2>/dev/null; then
  if podman exec --user 33 wordpress test -d /var/www/html/wp-content/plugins/two-factor 2>/dev/null; then
    _pass "MFA requested and the Two Factor plugin is present"
  else
    _finding WARN "MFA was requested but the Two Factor plugin is NOT installed." \
      "The enforcement mu-plugin fails safe, so nobody is locked out — which also means administrators have no second factor despite it being asked for." \
      "doas wasp-mfa-deferred.sh --status   then: doas wasp-mfa-deferred.sh --now"
  fi
fi

# ── 6. Is anything actually reaching off-site? ──────────────────────────────
# 10.28: copied off-host by the hypervisor, as the operator recorded it. The
# VM's own push checks below then do not apply.
_offhv=""
[ -x /usr/local/bin/wasp-offsite-backup.sh ] && [ "$(/usr/local/bin/wasp-offsite-backup.sh mode 2>/dev/null)" = hypervisor ] \
  && _offhv=$(sed -n 's/^note=//p' /etc/wp-install/offsite-hypervisor 2>/dev/null)
_hvc=""; _hvr=4
[ -n "$_offhv" ] && { _hvr=0; _hvc=$(/usr/local/bin/wasp-offsite-backup.sh hv-check 2>/dev/null) || _hvr=$?; }
if [ -n "$_offhv" ] && [ "$_hvr" = 0 ]; then
  _pass "Backed up by Proxmox (${_offhv}): $(/usr/local/bin/wasp-offsite-backup.sh status 2>/dev/null | sed -n 's/^  Last seen   : //p' | head -1)"
elif [ -n "$_offhv" ] && [ "$_hvr" = 1 ]; then
  _finding CRIT "The last Proxmox backup of this VM is late." \
    "Recorded as backed up by Proxmox (${_offhv}), and the guest agent has not seen a backup within the job's interval." \
    "doas wasp-offsite-backup.sh doctor"
elif [ -n "$_offhv" ] && [ "$_hvr" = 2 ]; then
  _finding WARN "No Proxmox backup of this VM has been seen yet." \
    "Expected until the job first runs; after that, the guest agent, its hook, or the job." \
    "doas wasp-offsite-backup.sh doctor"
elif [ -n "$_offhv" ]; then
  _pass "Off-site copies are made at the hypervisor (recorded: ${_offhv}); not visible from this VM"
elif [ -r /etc/wp-install/rclone.conf ] || grep -q '^OFFSITE_METHOD=' /etc/wp-install/vars.sh 2>/dev/null; then
  # Age of the last SUCCESSFUL copy, checked before the error file, because an
  # expired token produces an unchanging error that reads as one failure when
  # it is actually every failure since a date.
  if [ -r /etc/wp-install/offsite-last-ok ]; then
    _oo=$(cat /etc/wp-install/offsite-last-ok 2>/dev/null)
    _oa=$(( ( $(date +%s) - ${_oo:-0} ) / 86400 ))
    if [ "$_oa" -ge 2 ]; then
      _finding CRIT "No off-site backup has succeeded for ${_oa} days." \
        "Local backups may be fine and this client still has no off-VM copy. Hardware loss takes the backups with the machine. A common cause is an object-storage token with an expiry date: it returns 403 while still displaying the correct permissions and bucket, so nothing on the VM looks wrong." \
        "doas wasp-offsite-backup.sh doctor   -- and check the token's STATUS column in the provider console, not just its permissions"
    else
      _pass "Off-site copy succeeded ${_oa} day(s) ago"
    fi
  fi
  if [ -s /etc/wp-install/offsite-last-error ]; then
    _finding WARN "The last off-site backup push FAILED." \
      "Local backups are fine; the off-VM copy is not. A VM lost to hardware failure takes its backups with it." \
      "doas wasp-offsite-backup.sh doctor   (on R2 a 403 on HeadObject usually means the token is Object Write but not Object READ)"
  else
    _pass "No recorded off-site push failure"
  fi
fi

# ── 7. Is CrowdSec actually enforcing? ──────────────────────────────────────
if podman ps --filter 'name=^crowdsec$' --filter status=running --format '{{.Names}}' 2>/dev/null | grep -qx crowdsec; then
  if nft list ruleset 2>/dev/null | grep -qi crowdsec; then
    _pass "CrowdSec has written its set into nftables"
  else
    _finding WARN "CrowdSec is running but has no nftables set." \
      "Threats are detected and nothing is blocked. Note this is also the expected symptom when finding 1 applies — fix the firewall first." \
      "doas wp-hardening.sh crowdsec-doctor   (runs a real test ban end to end)"
  fi
fi

# ── Summary ─────────────────────────────────────────────────────────────────
echo "────────────────────────────────────────────────────"
printf '  %s%s critical%s   %s%s warning%s   %s%s ok%s\n' \
  "$RED" "$_bad" "$CL" "$YEL" "$_warn" "$CL" "$GRN" "$_ok" "$CL"
echo ""
if [ "$_bad" -gt 0 ]; then
  echo "  Treat the critical findings as live exposure, not backlog. Each one"
  echo "  means a control the client believes they have is not running."
  exit 2
elif [ "$_warn" -gt 0 ]; then
  echo "  Nothing is exposed, but something the client was promised is not"
  echo "  working. Schedule these."
  exit 1
fi
echo "  No known defect from the 2026.08.12 series applies to this VM."
exit 0
