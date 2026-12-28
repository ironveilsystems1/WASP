#!/bin/sh
# ============================================================================
# validate-wordpress.sh — live validation and self-service diagnostics
# ============================================================================
# Rewritten in v7-14. The previous version reported WHAT failed but never HOW
# to fix it, and most of its checks only confirmed a container was in state
# "running" — which says nothing about whether the site actually works. An
# operator hitting a problem after install had no path from "✗ something"
# to a resolution without reading the 6000-line provisioning script.
#
# This version:
#   • runs LIVE functional tests (real HTTP fetches, a real DB query through
#     WordPress's own credentials, a real gzip integrity check on the newest
#     backup, a real Skopeo digest resolution) rather than status lookups
#   • attaches a concrete remediation command to every single failure and
#     reprints them all in one block at the end, so fixing is copy-paste
#   • separates FAIL (something is broken) from WARN (works, but will bite
#     you later — disk filling, backup aging, verification degraded)
#   • can be scoped to one area while debugging, instead of all-or-nothing
#
# Usage:
#   validate-wordpress.sh                  run everything
#   validate-wordpress.sh --section web    run one section
#   validate-wordpress.sh --list           show section names
#   validate-wordpress.sh --quiet          only output failures/warnings
#   validate-wordpress.sh --quick          skip slow checks (network, backups)
#   validate-wordpress.sh --send-test-mail <addr>   also deliver a real test email
#
# Exit: 0 = all passed, 1 = one or more failures, 2 = warnings only
# ============================================================================

# v7-16: auto-elevate via doas. This tool reads /etc/wp-install/vars.sh (root-
# only, 0600) and pinned.env, and inspects containers and the firewall — all
# need root. Run as the unprivileged admin over SSH (the session where
# copy/paste actually works; the root console via `qm terminal` can't paste)
# it used to fail immediately with "can't open /etc/wp-install/vars.sh:
# Permission denied", and every check that reads a vars.sh value then saw an
# empty string and reported a FALSE result — "Digest pinning: 0/3 pinned"
# while `update.sh` correctly showed 3/3, and "No wp-admin IP restriction
# configured" when ADMIN_CIDR was in fact set. Re-exec through doas so the
# tool "just works" over SSH: doas prompts for the admin password once (permit
# persist :wheel), then everything runs as root with output in the copyable
# SSH session. --help/--list need no privileges, so they skip elevation.
_vwp_needs_root=1
case " $* " in
  *" --help "*|*" -h "*|*" --list "*|*" -l "*) _vwp_needs_root=0 ;;
esac
if [ "$_vwp_needs_root" = "1" ] && [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then
    exec doas "$0" "$@"
  fi
  echo "This tool needs root to read vars.sh and inspect the system." >&2
  echo "Run it as root, or as a wheel user with doas installed." >&2
  exit 1
fi

QUIET=0
QUICK=0
SEND_TEST_MAIL=""
ONLY=""

# --check / --check --prom are intercepted BEFORE the option loop below.
#
# BUG FIXED (found by the commission check on a live VM): the loop rejected
# --check with "Unknown option" and exited 2, so the machine-readable health
# path was unreachable -- and even without the rejection, the loop shifts every
# argument away, leaving $1 empty by the time the handler tested it. Both the
# monitoring integration and the menu's first health entry were broken by this,
# and nothing noticed because no test invoked the flag.
CHECK_MODE=0; CHECK_PROM=0
case "${1:-}" in
  --check)
    CHECK_MODE=1
    [ "${2:-}" = "--prom" ] && CHECK_PROM=1
    set -- ;;
esac

while [ $# -gt 0 ]; do
  case "$1" in
    --quiet|-q)   QUIET=1 ;;
    --quick)      QUICK=1 ;;
    --send-test-mail) SEND_TEST_MAIL="${2:-}"; shift ;;
    --section|-s) shift; ONLY="$1" ;;
    --list|-l)
      echo "Sections: containers database web security updates logs backups mail"
      exit 0 ;;
    --help|-h)
      sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) echo "Unknown option: $1  (try --help)" >&2; exit 2 ;;
  esac
  shift
done

[ -r /etc/wp-install/vars.sh ] && . /etc/wp-install/vars.sh
# v7-16: also source pinned.env — the image digests (WP_DIGEST/DB_DIGEST/
# CS_DIGEST) live HERE, not in vars.sh. Without this the digest-pinning check
# below saw three empty strings and reported "0/3 pinned" as a FALSE failure,
# while update.sh (which sources pinned.env) correctly showed 3/3. Both files
# are 0600 root-only, so this depends on the auto-doas elevation at the top.
[ -r /etc/wp-install/pinned.env ] && . /etc/wp-install/pinned.env
# Only the WORDPRESS_* values. The root password stays out of containers that
# run site code. A VM built before 10.10 has just the one file.
WP_ENV_FILE=/etc/wordpress/wp.env
[ -r "$WP_ENV_FILE" ] || WP_ENV_FILE=/etc/wordpress/env

# --- Machine-readable health for external monitoring (Nagios/Zabbix/cron) ---
# --check exits 0 (healthy), 1 (degraded), or 2 (critical) after one line, so a
# poller that only needs a number never parses the human report below. Kept
# deliberately cheap -- containers up, database answering, disk < 90%, newest
# backup < 26h -- because those are the conditions worth paging on; the rest of
# this script is diagnosis, not alerting, and mixing the two makes a check too
# chatty to alert on. See docs/FLEET.md (Layer 2) and SUPPORT-RUNBOOK.md.
if [ "$CHECK_MODE" = "1" ]; then
  _p=0; _msg=""; _age=9999
  for c in wordpress mariadb; do
    podman ps --format '{{.Names}}' 2>/dev/null | grep -qx "$c" || { _p=2; _msg="${_msg}${c}-down "; }
  done
  podman exec mariadb sh -c 'mariadb-admin ping --silent -uroot -p"$MARIADB_ROOT_PASSWORD"' >/dev/null 2>&1 \
    || { _p=2; _msg="${_msg}db-unreachable "; }
  _disk=$(df -P / | awk 'NR==2{gsub("%","",$5);print $5}')
  [ "${_disk:-0}" -ge 90 ] && { [ "$_p" -lt 2 ] && _p=2; _msg="${_msg}disk-${_disk}% "; }
  _newest=$(ls -t /root/wp-db-backups/*.sql.gz 2>/dev/null | head -1)
  if [ -n "$_newest" ]; then
    _age=$(( ( $(date +%s) - $(stat -c %Y "$_newest") ) / 3600 ))
    [ "$_age" -ge 26 ] && { [ "$_p" -lt 1 ] && _p=1; _msg="${_msg}backup-${_age}h-old "; }
  else
    [ "$_p" -lt 1 ] && _p=1; _msg="${_msg}no-backup "
  fi
  # An unverified install is a governance finding that should never be silent:
  # surface it in the machine-readable health so a fleet monitor flags it.
  [ -f /etc/wp-install/UNVERIFIED ] && { [ "$_p" -lt 1 ] && _p=1; _msg="${_msg}UNVERIFIED-build "; }
  # A production blocker means a fail-closed control did not pass at install.
  # CRITICAL, not warning: the VM completed its build but was explicitly not
  # certified, and that must not fade quietly into a green dashboard.
  # The remedy goes on its OWN LINE, not inside the status string.
  #
  # It was appended as "PRODUCTION-BLOCKER(run:wasp-triage.sh--recheck-blockers)"
  # to keep the one-line status free of spaces -- and an operator copy-pasted it
  # verbatim, producing:
  #     -sh: wasp-triage.sh--recheck-blockers: not found
  # A command printed without the space that makes it a command is worse than
  # printing no command at all: it looks authoritative and cannot work. This
  # whole series has one recurring lesson about suggestions that fail on paste.
  if [ -s /etc/wp-install/PRODUCTION-BLOCKERS ]; then
    _p=2; _msg="${_msg}PRODUCTION-BLOCKER "
    _blocker_hint=1
  fi
  # OFF-SITE STALENESS. A failed push is already reported, but a token that
  # EXPIRES fails every push silently from that day on -- and on a real fleet
  # that went unnoticed for a week, because nothing on the VM changed. The only
  # signal that survives a silent, ongoing failure is the AGE of the newest
  # remote copy, so that is what is checked. Nothing off-site for two days on a
  # daily schedule means the last two runs failed, whatever the reason.
  # Not when the operator recorded that the hypervisor makes the offsite
  # copies and this VM sends none (10.28): the last push only gets older.
  if [ -r /etc/wp-install/offsite-last-ok ] \
     && [ "$(/usr/local/bin/wasp-offsite-backup.sh mode 2>/dev/null)" != hypervisor ]; then
    _oo=$(cat /etc/wp-install/offsite-last-ok 2>/dev/null)
    _oa=$(( ( $(date +%s) - ${_oo:-0} ) / 86400 ))
    if [ "$_oa" -ge 2 ]; then
      [ "$_p" -lt 1 ] && _p=1
      [ "$_oa" -ge 7 ] && _p=2
      _msg="${_msg}offsite-stale-${_oa}d "
    fi
  fi
  # 10.33: backed up by Proxmox, and this VM sees each backup through the
  # guest agent. A backup that stops is the silent failure here too.
  _hvr=0; _hvc=$(/usr/local/bin/wasp-offsite-backup.sh hv-check 2>/dev/null) || _hvr=$?
  case "$_hvr" in
    1) [ "$_p" -lt 1 ] && _p=1; _msg="${_msg}proxmox-backup-$(printf '%s' "$_hvc" | sed -n 's/.*age_h=\([0-9]*\).*/\1/p')h-old " ;;
    2) _hvs=$(sed -n 's/^since=//p' /etc/wp-install/offsite-hypervisor 2>/dev/null)
       # Not on the day it was set up: the first backup may not have run yet.
       [ -n "$_hvs" ] && [ "$_hvs" != "$(date -u +%Y-%m-%d)" ] \
         && { [ "$_p" -lt 1 ] && _p=1; _msg="${_msg}no-proxmox-backup-seen "; } ;;
  esac

  # --check --prom : same signal as Prometheus text for a textfile collector or
  # scrape endpoint (docs/FLEET.md Layer C). Stable metric names so a Grafana
  # panel built against them keeps working.
  if [ "$CHECK_PROM" = "1" ]; then
    printf '# HELP wasp_health Overall WASP health (0 ok 1 warn 2 critical)\n# TYPE wasp_health gauge\nwasp_health %s\n' "$_p"
    printf '# HELP wasp_disk_percent Root filesystem usage percent\n# TYPE wasp_disk_percent gauge\nwasp_disk_percent %s\n' "${_disk:-0}"
    printf '# HELP wasp_backup_age_hours Age of the newest local backup\n# TYPE wasp_backup_age_hours gauge\nwasp_backup_age_hours %s\n' "${_age:-9999}"
    for c in wordpress mariadb crowdsec; do
      _u=0; podman ps --format '{{.Names}}' 2>/dev/null | grep -qx "$c" && _u=1
      printf 'wasp_container_up{name="%s"} %s\n' "$c" "$_u"
    done
    exit "$_p"
  fi
  case "$_p" in
    0) echo "OK - containers up, db answering, disk ${_disk}%, backup fresh" ;;
    1) echo "WARNING - ${_msg}" ;;
    2) echo "CRITICAL - ${_msg}"
       # On its own line, with the space that makes it runnable. Monitoring
       # reads the first line; a human reads both.
       [ "${_blocker_hint:-0}" = "1" ] && \
         echo "  A blocker may already be resolved. Re-test it with:" && \
         echo "    doas wasp-triage.sh --recheck-blockers"
       ;;
  esac
  exit "$_p"
fi

PASS=0; FAIL=0; WARN=0
REMEDIES=""
CUR_SECTION=""

# ── output helpers ─────────────────────────────────────────────────────────
_c_ok=""; _c_bad=""; _c_warn=""; _c_dim=""; _c_off=""
if [ -t 1 ]; then
  _c_ok=$(printf '\033[32m'); _c_bad=$(printf '\033[31m')
  _c_warn=$(printf '\033[33m'); _c_dim=$(printf '\033[2m'); _c_off=$(printf '\033[0m')
fi

section() {
  CUR_SECTION="$1"
  [ "$QUIET" = "1" ] && return 0
  echo ""
  echo "── $2 ──────────────────────────────────────────"
}

# want_section: should this section run?
want_section() {
  [ -z "$ONLY" ] && return 0
  [ "$ONLY" = "$1" ] && return 0
  return 1
}

# Defined alongside the other reporters. It was previously declared far
# below its first use, so `note` was 'not found' at runtime while bash -n
# passed -- shell functions must exist before the line that calls them runs.
note() { printf "     %s\n" "$1"; }
pass() {
  PASS=$((PASS+1))
  [ "$QUIET" = "1" ] && return 0
  printf '  %s✔%s  %s\n' "$_c_ok" "$_c_off" "$1"
}

# fail <label> <detail> <remedy>
fail() {
  FAIL=$((FAIL+1))
  printf '  %s✗%s  %s\n' "$_c_bad" "$_c_off" "$1"
  [ -n "$2" ] && printf '     %s%s%s\n' "$_c_dim" "$2" "$_c_off"
  REMEDIES="${REMEDIES}
[FAIL] ${1}
       ${3}"
}

# warn <label> <detail> <remedy>
warn() {
  WARN=$((WARN+1))
  printf '  %s!%s  %s\n' "$_c_warn" "$_c_off" "$1"
  [ -n "$2" ] && printf '     %s%s%s\n' "$_c_dim" "$2" "$_c_off"
  REMEDIES="${REMEDIES}
[WARN] ${1}
       ${3}"
}

info() {
  [ "$QUIET" = "1" ] && return 0
  printf '     %s%s%s\n' "$_c_dim" "$1" "$_c_off"
}

# ── shared probes ──────────────────────────────────────────────────────────

# _http_code <url> — this server's own status, no redirect following.
# v8-1 fix (ChatGPT v8 finding 16): BusyBox wget on Alpine does NOT accept the
# GNU --max-redirect/--tries/--timeout options, so the old probe errored out
# and returned an empty code here — producing false "no response"/"blocked"
# results even while wp-health-check.sh passed. This now uses the identical
# PHP-from-container method as the health checker and the post-install
# validator: follow_location=0 pins the result to the server's OWN first
# response and ignore_errors=true lets 3xx/4xx come back as a status line
# instead of throwing. $1 is a full 127.0.0.1 URL; we probe its path against
# the container's own :80. The source address is the container loopback, which
# — like the old host-published probe — is not in ADMIN_CIDR, so the login
# paths still return 403 and the section's "cannot verify from this host"
# warning fires exactly as before.
_http_code() {
  _u_path="${1#http://127.0.0.1}"
  case "$_u_path" in ""|http*|"$1") _u_path="/" ;; esac
  podman exec --user www-data wordpress php -r '
    error_reporting(0);
    $ctx = stream_context_create(["http" => [
      "method"         => "GET",
      "timeout"        => 8,
      "follow_location"=> 0,
      "ignore_errors"  => true,
    "header"         => "User-Agent: wp-health-check/1.0\r\n",
    ]]);
    @file_get_contents("http://127.0.0.1:80'"${_u_path}"'", false, $ctx);
    $hdr = function_exists("http_get_last_response_headers") ? (http_get_last_response_headers() ?: []) : ($http_response_header ?? []);
    $code = "none";
    if (isset($hdr[0]) &&
        preg_match("#HTTP/[0-9.]+ ([0-9]{3})#", $hdr[0], $m)) {
      $code = $m[1];
    }
    echo $code;
  ' 2>/dev/null
}

_running() {
  podman inspect "$1" --format '{{.State.Status}}' 2>/dev/null
}

# ════════════════════════════════════════════════════════════════════════════
echo ""
echo "═══════════════════════════════════════════════════════════"
echo "  WordPress VM — Validation & Diagnostics"
echo "  $(date '+%Y-%m-%d %H:%M:%S')   build=${WASP_VERSION:-unknown}"
# The build line is not cosmetic. Behaviour that an operator interacts with
# has changed between builds -- most visibly the login slug moving from
# "/<slug>-login" to the bare "/<slug>" -- and a diagnostic that does not say
# which build produced it cannot be reasoned about. Several hours were spent
# on an imagined fault because of exactly that.
# This release's note only (10.45): a VM built before 10.45 carries every
# release's note in one string, back to 10.12, and printed all of it here.
[ -n "${WASP_VERSION_NOTE:-}" ] && echo "  $(printf '%s' "$WASP_VERSION_NOTE" | sed -E 's/\. 10\.[0-9]+: .*$/./')"
echo "═══════════════════════════════════════════════════════════"

# ── CONTAINERS ─────────────────────────────────────────────────────────────
if want_section containers; then
section containers "Containers"

for c in wordpress mariadb crowdsec; do
  st=$(_running "$c")
  case "$st" in
    running) pass "${c} is running" ;;
    "")      fail "${c} does not exist" \
                  "No container by that name — it was never created, or was removed." \
                  "podman ps -a | grep ${c}   # then recreate:  rc-service ${c}-container start" ;;
    *)       fail "${c} is '${st}', not running" \
                  "Container exists but is stopped or exited." \
                  "podman logs --tail 50 ${c}   # find the cause, then:  podman start ${c}" ;;
  esac
done

# Stale *-old containers mean a previous update was interrupted. Left in
# place they block the NEXT update outright (require_clean_container_state
# refuses to rename over them), so this is worth surfacing before someone
# hits it mid-update.
for c in wordpress-old mariadb-old crowdsec-old; do
  if podman container exists "$c" 2>/dev/null; then
    warn "Stale rollback container '${c}' present" \
         "Left by an update that did not finish. It will block the next update." \
         "podman inspect ${c}    # confirm it is not needed, then:  podman rm -f ${c}"
  fi
done

# A lock held by a dead PID wedges every future update until cleared.
if [ -d /run/lock/wordpress-update.lock ]; then
  lp=$(cat /run/lock/wordpress-update.lock/pid 2>/dev/null)
  if [ -n "$lp" ] && kill -0 "$lp" 2>/dev/null; then
    info "An update is currently running (PID ${lp}) — some checks may be transient"
  else
    warn "Stale update lock held by dead PID ${lp:-unknown}" \
         "update.sh will refuse to run until this is cleared." \
         "rm -rf /run/lock/wordpress-update.lock"
  fi
fi
fi

# ── DATABASE ───────────────────────────────────────────────────────────────
if want_section database; then
section database "Database"

if [ "$(_running mariadb)" = "running" ]; then
  if podman exec mariadb sh -c \
       'mariadbd-admin ping --silent -uroot -p"${MARIADB_ROOT_PASSWORD}" >/dev/null 2>&1 \
        || mariadb-admin ping --silent -uroot -p"${MARIADB_ROOT_PASSWORD}" >/dev/null 2>&1' \
       >/dev/null 2>&1; then
    pass "MariaDB responds to ping"
  else
    fail "MariaDB is running but not answering ping" \
         "The daemon is up but not accepting admin connections — often mid-crash-recovery." \
         "podman logs --tail 80 mariadb    # look for InnoDB recovery or a corrupt tablespace"
  fi

  if [ -x /usr/local/bin/mariadb-health-check.sh ] \
     && /usr/local/bin/mariadb-health-check.sh mariadb >/dev/null 2>&1; then
    pass "MariaDB deep health (real query + InnoDB engine active)"
  else
    fail "MariaDB deep health check failed" \
         "Ping succeeded but a real query or the InnoDB engine check did not." \
         "/usr/local/bin/mariadb-health-check.sh mariadb    # run it directly to see which gate failed"
  fi
else
  fail "MariaDB not running — database checks skipped" \
       "" \
       "podman logs --tail 50 mariadb ; podman start mariadb"
fi

# The query that matters: WordPress's OWN credentials, from inside the
# WordPress container, over the wp-db network. This is what a page load does.
if [ "$(_running wordpress)" = "running" ]; then
  # First: can WordPress even RESOLVE the mariadb hostname? This is the exact
  # failure seen in the field (v7-15) — MariaDB fully healthy, but WordPress
  # couldn't find it because the nftables input chain was dropping the
  # container's DNS query to the gateway. Checking resolution separately from
  # connection turns "database connection failed" (ambiguous) into "DNS is
  # broken, here's the specific firewall rule to check".
  if podman exec wordpress getent hosts mariadb >/dev/null 2>&1; then
    pass "WordPress resolves the 'mariadb' hostname (Aardvark DNS working)"
  else
    fail "WordPress cannot resolve the 'mariadb' hostname" \
         "Container DNS is broken. Aardvark-dns runs on the network gateway; the nftables input chain must allow the container subnet to reach the gateway on port 53. This is the classic 'MariaDB is healthy but WordPress can't find it' failure." \
         "nft list chain inet filter input | grep 'dport 53'   # must show accepts for 10.89.10.0/24 and 10.89.20.0/24 to their gateways; if absent, the ruleset predates the v7-15 DNS fix"
  fi
  dbq=$(podman exec --user www-data wordpress php -r '
    $db = @new mysqli(getenv("WORDPRESS_DB_HOST"), getenv("WORDPRESS_DB_USER"),
                      getenv("WORDPRESS_DB_PASSWORD"), getenv("WORDPRESS_DB_NAME"));
    if ($db->connect_errno) { echo "connect_fail"; exit(0); }
    $r = $db->query("SELECT 1");
    echo $r ? "ok" : "query_fail";' 2>/dev/null)
  case "$dbq" in
    ok) pass "WordPress can query the database with its own credentials" ;;
    connect_fail)
      fail "WordPress cannot connect to MariaDB" \
           "DNS, credentials, or the wp-db network path is broken (see the DNS check just above — if that failed, fix it first)." \
           "podman exec wordpress getent hosts mariadb   # if this fails it is DNS/network, not credentials" ;;
    query_fail)
      fail "WordPress connected but SELECT 1 failed" \
           "Authentication worked; the database itself rejected a trivial query." \
           "podman exec mariadb mariadb -uroot -p\"\$MARIADB_ROOT_PASSWORD\" -e 'SHOW DATABASES;'" ;;
    *)
      fail "WordPress DB check did not run" \
           "PHP or mysqli is unavailable inside the container." \
           "podman exec wordpress php -m | grep -i mysqli" ;;
  esac
fi
fi

# ── WEB ────────────────────────────────────────────────────────────────────
if want_section web; then
section web "Web server"

code=$(_http_code "http://127.0.0.1/")
case "$code" in
  200|301|302) pass "Site responds on :80 (HTTP ${code})" ;;
  403) warn "Site returns 403 on :80" \
            "Expected if WEB_CIDR or GeoIP filtering excludes this host's own address." \
            "Test from an allowed client IP. To inspect: tail -20 /home/wpuser/wp/logs/access.log" ;;
  "")  fail "No HTTP response on :80" \
            "Apache is not answering at all." \
            "doas podman logs --tail 50 wordpress ; netstat -tlnp | grep ':80 '" ;;
  *)   fail "Unexpected HTTP ${code} on :80" \
            "A working WordPress front page returns 200, 301, or 302." \
            "doas podman logs --tail 50 wordpress ; tail -30 /home/wpuser/wp/logs/error.log" ;;
esac

if [ "$(_running wordpress)" = "running" ]; then
  if [ "$(podman exec wordpress php -r 'echo "ok";' 2>/dev/null)" = "ok" ]; then
    pass "PHP executes inside the container"
  else
    fail "PHP does not execute" \
         "The container is up but the PHP binary is not usable." \
         "doas podman logs --tail 50 wordpress"
  fi

  # Apache's own config parser is the authority on whether wp-security.conf
  # and the .htaccess-adjacent config are valid. A syntax error here means
  # Apache fell back to defaults or refused to reload.
  if podman exec wordpress apachectl -t >/dev/null 2>&1; then
    pass "Apache configuration parses cleanly"
  else
    fail "Apache configuration has a syntax error" \
         "Apache is running on an older config or failed to reload." \
         "podman exec wordpress apachectl -t    # prints the offending file and line"
  fi

  podman exec wordpress mkdir -p /var/www/html/wp-content/uploads >/dev/null 2>&1 || true
  if podman exec --user www-data wordpress sh -c \
       'touch /var/www/html/wp-content/uploads/.vtest && rm -f /var/www/html/wp-content/uploads/.vtest' \
       >/dev/null 2>&1; then
    pass "Uploads directory is writable by www-data"
  else
    fail "Uploads directory is not writable by www-data" \
         "Media uploads and plugin installs will fail with a permissions error." \
         "podman exec wordpress chown -R www-data:www-data /var/www/html/wp-content && chown -R 33:33 /home/wpuser/wp/html/wp-content"
  fi
fi

if [ -f /home/wpuser/wp/htaccess/.htaccess ] \
   && grep -q '8G FIREWALL' /home/wpuser/wp/htaccess/.htaccess 2>/dev/null; then
  pass ".htaccess present with 8G firewall rules"
else
  fail ".htaccess missing or missing its 8G rules" \
       "The request-filtering layer that runs before PHP is not in place." \
       "ls -l /home/wpuser/wp/htaccess/.htaccess ; grep -c '8G FIREWALL' /home/wpuser/wp/htaccess/.htaccess"
fi
fi

# ── SECURITY ───────────────────────────────────────────────────────────────
if want_section security; then
section security "Security"

# --- PHP version floor: CVE-2026-109618 / CVE-2026-109619 -------------------
#
# Two critical unauthenticated RCE flaws in PHP core, patched 21 October 2026
# and known publicly as "php2shell". Both are reachable over HTTP with no
# credentials; this stack runs Apache with mod_php, which upstream names as
# the highest-risk configuration because 109618 can be reached before any
# application code executes.
#
# This check exists because of how WASP pins images. Tags are resolved to a
# DIGEST at install time, which is the right call for reproducibility and
# supply-chain integrity -- and it means a VM installed before 21 October
# keeps running the pre-patch PHP indefinitely, no matter how many times the
# upstream tag is rebuilt. The pin that protects the install from a tampered
# image also holds it on a vulnerable one. Nothing else in this validator
# would notice.
#
# So the version is read from the running container rather than inferred from
# the tag: a tag says what was asked for, the binary says what is serving.
_php_floor() {   # branch -> first fixed patch release
  case "$1" in
    8.2) echo 35 ;;
    8.3) echo 36 ;;
    8.4) echo 27 ;;
    8.5) echo 12 ;;
    8.6) echo 0 ;;    # 8.6.0 (November 2026) came out after the fix
    *)   echo "" ;;
  esac
}
# The newest security releases (10.49): PHP 8.6.1, 8.5.14, 8.4.29, 8.3.38 and
# 8.2.37, 17 December 2026, fixing 15 CVEs, five critical. Two of them are in
# the Apache module this image serves through: a use-after-free during an
# internal redirect to a PHP error page, and memory corruption through
# virtual()/SSI. Neither is set up by WASP, and the gb18030 SQL injection needs
# that charset, so below this line is a warning, not a failure: the site should
# move to a fixed image soon, not tonight.
_php_current() {   # branch -> newest security release's patch number
  case "$1" in
    8.2) echo 37 ;;
    8.3) echo 38 ;;
    8.4) echo 29 ;;
    8.5) echo 14 ;;
    8.6) echo 1 ;;
    *)   echo "" ;;
  esac
}

_phpver=$(podman exec wordpress php -r 'echo PHP_VERSION;' 2>/dev/null \
          | tr -d '\r' | head -1)
if [ -z "$_phpver" ]; then
  warn "PHP version could not be read from the wordpress container" \
       "Without it this check cannot tell a patched runtime from a vulnerable one, so it reports nothing rather than passing." \
       "podman exec wordpress php -v"
else
  _branch=$(printf '%s' "$_phpver" | cut -d. -f1,2)
  _patch=$(printf '%s' "$_phpver" | cut -d. -f3 | tr -cd '0-9')
  _need=$(_php_floor "$_branch")
  if [ -z "$_need" ]; then
    # An unlisted branch is either older than everything patched (7.x, 8.0,
    # 8.1 — all end-of-life and unpatched upstream) or newer than this table.
    # Both deserve a human, and neither deserves a pass.
    warn "PHP ${_phpver} is on a branch this check does not know" \
         "Branches 8.2 / 8.3 / 8.4 / 8.5 / 8.6 have known fixed releases for CVE-2026-109618 and CVE-2026-109619. Anything else is either end-of-life and receiving no upstream fix, or newer than this validator." \
         "Confirm against https://www.php.net/ChangeLog-8.php"
  elif [ "${_patch:-0}" -lt "$_need" ]; then
    fail "PHP ${_phpver} is vulnerable to CVE-2026-109618 / CVE-2026-109619" \
         "Unauthenticated remote code execution, reachable over plain HTTP, executing as the web worker. This stack serves through Apache mod_php, where 109618 is reachable before any application code runs — no login slug, allow list or mu-plugin sits in front of it. Branch ${_branch} is fixed in ${_branch}.${_need}." \
         "update.sh digest-check   # the image digest is pinned; it must be re-resolved, not just re-pulled"
  else
    pass "PHP ${_phpver} carries the CVE-2026-109618 / 109619 fixes (${_branch}.${_need}+)"
    _cur=$(_php_current "$_branch")
    if [ -n "$_cur" ] && [ "${_patch:-0}" -lt "$_cur" ]; then
      warn "PHP ${_phpver} is older than ${_branch}.${_cur}, the 17 December 2026 security release" \
           "It fixes 15 CVEs, five critical, two of them in the Apache module this image serves through. WASP sets up neither of those two, but the image should move to a fixed PHP soon." \
           "update.sh wp 7.2-php8.5-apache   # or update.sh digest-check to re-resolve this VM's own tag"
    fi
  fi
fi

# MariaDB (10.59). Its image comes from MariaDB's own packages, which Trivy has no
# advisories for, so nothing else notices an old one. CVE-2026-92262 and
# CVE-2026-85746: code execution for anyone with a database login. A warning: only
# WordPress can reach this database, so it takes a hacked site first.
_mdb=$(podman exec mariadb mariadbd --version 2>/dev/null | sed -n 's/.*Ver \([0-9]*\.[0-9]*\.[0-9]*\).*/\1/p' | head -1)
_mdb_old() { # yes when older than the release that fixed both; "?" for another branch
  printf '%s\n' "$1" | awk -F. '{ f["10.6"] = 28; f["10.11"] = 19; f["11.4"] = 13; f["11.8"] = 9; f["12.3"] = 3; f["13.0"] = 2
    k = $1 "." $2; if ($1 > 13 || ($1 == 13 && $2 > 0)) print "no"; else if (!(k in f)) print "?"; else print ($3 + 0 < f[k] ? "yes" : "no") }'
}
if [ -n "$_mdb" ]; then
  case "$(_mdb_old "$_mdb")" in
    no)  pass "MariaDB ${_mdb} has the fixes for CVE-2026-92262 and CVE-2026-85746" ;;
    yes) warn "MariaDB ${_mdb} is open to CVE-2026-92262 and CVE-2026-85746" "A hacked site could go on to run code in the database container." "update.sh db    # after a snapshot" ;;
    *)   warn "MariaDB ${_mdb} is on a branch this check does not know" "" "update.sh check" ;;
  esac
fi

# 10.49: the Alpine release. Alpine supports a release's community repository
# (Podman, crun, netavark, the CrowdSec firewall bouncer) only until the next
# release, so a VM still on 3.24 after 3.25 gets no fixes for the runtime that
# holds the site. A warning: the move needs a snapshot and a reboot, so it is
# planned, not done tonight.
_alp=$(head -1 "${WASP_ALPINE_RELEASE_FILE:-/etc/alpine-release}" 2>/dev/null | tr -cd '0-9.')
case "$_alp" in
  3.25*) pass "Alpine ${_alp} (supported release)" ;;
  3.24*) warn "Alpine ${_alp}: 3.24's community repository is no longer supported" \
              "Podman, crun, netavark and the CrowdSec firewall bouncer come from it, so they get no more fixes on this VM." \
              "wasp-os-upgrade.sh check   # then, with a Proxmox snapshot: wasp-os-upgrade.sh apply" ;;
  '')    : ;;
  *)     warn "Alpine ${_alp} is a release WASP has not tested" "" "wasp-os-upgrade.sh status" ;;
esac

# 10.59: a kernel update does nothing until the VM restarts, and nothing said so.
# Alpine removes the old kernel's modules when it installs the new one.
if [ -d "/lib/modules/$(uname -r)" ]; then
  pass "The running kernel is the installed one ($(uname -r))"
else
  warn "A newer kernel is installed, and the old one is still running ($(uname -r))" \
       "Its security fixes take effect at the next restart." \
       "doas reboot    # at a quiet time; the site is down for about a minute"
fi
_hsl=/var/lib/wasp-host-scan
if [ -f "$_hsl/patch.failed" ]; then
  fail "Alpine's nightly updates are failing" "The kernel, SSH and Podman get no security fixes while this lasts." "wasp-host-scan.sh patch"
elif [ -r "$_hsl/last" ]; then
  case "$(sed -n 's/^rc=//p' "$_hsl/last")" in
    0) pass "Alpine, Podman and the running images: nothing to do at the last check" ;;
    *) warn "Alpine, Podman and the running images: $(sed -n 's/^result=//p' "$_hsl/last")" "" "wasp-host-scan.sh status" ;;
  esac
fi

# session.upload_progress is the documented trigger for 109619 and is on by
# default. Checked separately from the version because it is the one part a
# site can fix without a new image, and because an operator who cannot patch
# today still needs to know whether the hedge is actually in place.
_upl=$(podman exec wordpress php -r 'echo ini_get("session.upload_progress.enabled") ? "on" : "off";' 2>/dev/null | tr -d '\r')
case "$_upl" in
  off) pass "session.upload_progress is disabled (removes the CVE-2026-109619 trigger)" ;;
  on)  warn "session.upload_progress is enabled" \
            "It is the documented trigger for CVE-2026-109619 and is on by default. WordPress core does not use it. This is a hedge, not a fix — the fix is the PHP version above." \
            "Add 'session.upload_progress.enabled = Off' to /home/wpuser/wp/php-conf/security.ini, then: podman restart wordpress" ;;
  *)   : ;;   # unreadable; the version check above is the one that matters
esac

# The image's own remoteip.conf declares every RFC1918 range an internal proxy.
# It is masked by a bind mount carried in wp-run-extra.env. Asked of the running
# container because the install log is not evidence: 10.5 printed "masked" and
# then rebuilt the container without the mount. Output-based, so a failed exec
# cannot read as a pass.
_rim=$(podman exec wordpress sh -c \
  'if [ -s /etc/apache2/conf-enabled/remoteip.conf ]; then echo active; else echo masked; fi' \
  2>/dev/null | tr -d '\r') || _rim=""
case "$_rim" in
  masked) pass "Image default remoteip.conf is masked" ;;
  active) fail "The image's default remoteip.conf is active" \
               "It trusts 10/8, 172.16/12 and 192.168/16 as internal proxies, so Apache accepts X-Forwarded-For from any private address, not only ${PROXY_IP:-the configured proxy}, and an internal client can present any address it likes to the wp-admin allow list." \
               "wp-hardening.sh proxy-check   # the remedy is the mount in /etc/wp-install/wp-run-extra.env" ;;
  *)      warn "Could not read remoteip.conf from the wordpress container" \
               "Without it this check cannot tell a masked file from an active one, so it reports nothing rather than passing." \
               "podman ps ; podman exec wordpress ls -l /etc/apache2/conf-enabled/remoteip.conf" ;;
esac

# 10.16: security alerts. Not a failure when absent -- an install without an
# operator email has nowhere to send them -- but said, because the absence is
# silent otherwise: nothing arrives, which looks the same as nothing happening.
if [ -r /home/wpuser/wp/secrets/alerts.ini ] && \
   grep -qE '^[[:space:]]*to[[:space:]]*=[[:space:]]*[^[:space:]]+@' /home/wpuser/wp/secrets/alerts.ini; then
  pass "Security alerts set up ($(sed -n 's/^[[:space:]]*to[[:space:]]*=[[:space:]]*//p' /home/wpuser/wp/secrets/alerts.ini | head -1))"
else
  warn "Security alerts are not set up — no one is told when an administrator is added" \
       "WordPress can email you when an administrator is added or signs in from a new address, when passwords, two-factor, plugins or key settings change, and when the site goes down." \
       "wasp-alerts.sh setup you@example.com"
fi

# 10.15: the proxy is declared ONCE, as RemoteIPInternalProxy. A VM built by
# 10.14 or earlier declared it with RemoteIPTrustedProxy (in two files), which
# discards a private client address -- so an administrator on the LAN or an
# overlay is seen as the proxy and refused at wp-admin, while every internet
# visitor is substituted correctly and the site looks healthy. Asked of the
# running container: the 10.14 hand fix looked right on disk and did not take
# effect until the second file was masked too. Only the files Apache loads are
# read (10.69): the image keeps a disabled copy in conf-available. The END marker separates "the
# exec ran and found nothing" from "the exec failed".
if [ -n "${PROXY_IP:-}" ]; then
  _rid_raw=$(podman exec wordpress sh -c \
    'grep -hE "^[[:space:]]*RemoteIP(Internal|Trusted)Proxy[[:space:]]" $(apache2ctl -t -D DUMP_INCLUDES 2>/dev/null | sed -n "s/^[[:space:]]*([0-9*]*)[[:space:]]*//p") /dev/null; echo END' \
    2>/dev/null | tr -d '\r') || _rid_raw=""
  _rid=$(printf '%s\n' "$_rid_raw" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep -v '^END$' | grep -v '^$' | sort -u)
  if ! printf '%s\n' "$_rid_raw" | grep -q '^END$'; then
    warn "Could not read the mod_remoteip declaration from the wordpress container" \
         "Without it this check cannot tell which proxy Apache trusts, so it reports nothing rather than passing." \
         "wp-hardening.sh proxy-check"
  elif [ "$_rid" = "RemoteIPInternalProxy ${PROXY_IP}" ]; then
    pass "mod_remoteip: one declaration, RemoteIPInternalProxy ${PROXY_IP}"
  elif printf '%s\n' "$_rid" | grep -q '^RemoteIPTrustedProxy'; then
    fail "mod_remoteip uses the pre-10.15 RemoteIPTrustedProxy declaration" \
         "It discards private client addresses, so an administrator arriving through ${PROXY_IP} from the LAN or an overlay (NetBird) is seen as the proxy and refused at wp-admin." \
         "wp-hardening.sh remoteip-fix"
  else
    fail "mod_remoteip does not declare exactly the one proxy address" \
         "Apache reads: $(printf '%s' "${_rid:-nothing}" | tr '\n' ';'). The trusted proxy must be ${PROXY_IP}, once; a range lets any host inside it forge the client address, and none means every visitor looks like the proxy." \
         "wp-hardening.sh remoteip-fix"
  fi
fi

# The daily vulnerability scan alerts when it fails, but only if it can tell, and
# a VM with no source at all has nothing to fail. Read from the scan's own record.
_vsc=/etc/wp-install/vuln-sources.conf
_vst=/var/cache/wp-vulns/.last-scan
if ! grep -qE '^WORDFENCE_API_KEY=.' "$_vsc" 2>/dev/null \
   && grep -qE '^WPVULNERABILITY=0' "$_vsc" 2>/dev/null; then
  warn "No vulnerability data source is configured" \
       "The daily plugin and theme scan cannot run, so nothing here watches for known vulnerabilities." \
       "wp-plugins.sh set-key wordfence <token>   # or: wp-plugins.sh vuln-source wpvulnerability on"
elif [ -r "$_vst" ]; then
  _vat=$(sed -n 's/^at=//p' "$_vst" | head -1)
  _vres=$(sed -n 's/^result=//p' "$_vst" | head -1)
  case "$_vat" in ''|*[!0-9]*) _vat=0 ;; esac
  if [ "$_vres" != complete ]; then
    warn "The last vulnerability scan did not complete" \
         "$(sed -n 's/^reason=//p' "$_vst" | head -1)" \
         "wp-plugins.sh vulns"
  elif [ $(( $(date +%s) - _vat )) -gt 259200 ]; then
    warn "The last vulnerability scan is over three days old" \
         "It runs daily from cron, so it has stopped running." \
         "wp-plugins.sh vulns ; crontab -l | grep vuln"
  else
    pass "Vulnerability scan completed within three days"
  fi
fi

# --- Custom login slug: the end-to-end test this script never had ---
if [ -n "${WP_ADMIN_SLUG}" ]; then
  # The BARE slug is the login URL. The "-login" suffix was removed because a
  # path matching *login* is found by the same wordlist that finds
  # wp-login.php, so it hid the page from nobody. This probe was not updated
  # at the time and kept testing the old path — meaning on a current build it
  # would have reported a 404 for a slug that works, and on an older build it
  # printed a URL that no longer exists. Both are how an operator ends up
  # locked out of a working site.
  slug_code=$(_http_code "http://127.0.0.1/${WP_ADMIN_SLUG}")
  dflt_code=$(_http_code "http://127.0.0.1/wp-login.php")

  if [ "$slug_code" = "403" ] && [ "$dflt_code" = "403" ] \
     && { [ -n "${ADMIN_CIDR}" ] || [ -n "${ALLOWED_ADMIN_IP}" ]; }; then
    warn "Login slug cannot be verified from this host" \
         "Both paths return 403 because ADMIN_CIDR/ALLOWED_ADMIN_IP excludes this host's own source address. That is correct behaviour, not a fault." \
         "Re-test from an allowed client:  curl -o /dev/null -w '%{http_code}\\n' http://<vm-ip>/${WP_ADMIN_SLUG}"
  else
    case "$slug_code" in
      200|302) pass "Login slug /${WP_ADMIN_SLUG} serves the login page (HTTP ${slug_code})" ;;
      404)     fail "Login slug /${WP_ADMIN_SLUG} returns 404" \
                    "The rewrite is not firing. Usually AllowOverride, a missing .htaccess mount, or mod_rewrite disabled." \
                    "grep -A6 'Custom wp-admin slug' /home/wpuser/wp/htaccess/.htaccess ; podman exec wordpress apachectl -M | grep rewrite" ;;
      "")      fail "Login slug /${WP_ADMIN_SLUG} gave no response" "" \
                    "podman logs --tail 30 wordpress" ;;
      *)       fail "Login slug returned unexpected HTTP ${slug_code}" "" \
                    "tail -20 /home/wpuser/wp/logs/error.log" ;;
    esac

    case "$dflt_code" in
      403) pass "Default /wp-login.php is blocked (HTTP 403)" ;;
      200) fail "Default /wp-login.php is NOT blocked (HTTP 200)" \
                "The slug is decorative — bots hitting the standard path reach the real login form." \
                "grep -A5 'wp-login' /home/wpuser/wp/htaccess/.htaccess    # the RewriteCond block should be present" ;;
      *)   warn "Default /wp-login.php returned HTTP ${dflt_code:-none}" \
                "Expected 403 when a slug is configured." \
                "grep -A5 'wp-login' /home/wpuser/wp/htaccess/.htaccess" ;;
    esac
  fi

  # Without the mu-plugin, WordPress emits /wp-login.php in the login form
  # action — which the block above rejects — and login becomes impossible.
  MU=/home/wpuser/wp/html/wp-content/mu-plugins/00-wpvm-login-slug.php
  if [ -f "$MU" ]; then
    if grep -q "WPVM_SLUG_PLACEHOLDER" "$MU" 2>/dev/null; then
      fail "Login slug mu-plugin still contains an unsubstituted placeholder" \
           "WordPress will generate login URLs pointing at a path that does not exist." \
           "sed -i 's|WPVM_SLUG_PLACEHOLDER|${WP_ADMIN_SLUG}|g' ${MU}"
    elif podman exec wordpress php -l /var/www/html/wp-content/mu-plugins/00-wpvm-login-slug.php >/dev/null 2>&1; then
      pass "Login slug mu-plugin installed and parses"
    else
      fail "Login slug mu-plugin has a PHP syntax error" \
           "An mu-plugin fatal takes the whole site down and cannot be disabled from the admin UI." \
           "rm -f ${MU}    # removes the fatal; then also remove the wp-login block from .htaccess or you will be locked out"
    fi
  else
    fail "Login slug configured but mu-plugin is missing" \
         "The login form will POST to the blocked default path — login will fail." \
         "Remove the wp-login block from /home/wpuser/wp/htaccess/.htaccess to restore access, then re-run provisioning"
  fi
else
  info "No custom login slug configured (default /wp-login.php in use)"
fi

# --- WordPress core version actually being served ---
# The image tag and the core files on disk can disagree, because the official
# WordPress image only extracts core when the docroot is empty. An image update
# alone leaves the OLD core in place, so a VM can report a patched tag while
# serving a version with a known login-page CVE. Read the files, not the tag.
_wpver=$(podman exec wordpress sh -c 'sed -n "s/^[[:space:]]*\\\$wp_version[[:space:]]*=[^0-9]*\\([0-9][0-9A-Za-z.-]*\\).*/\\1/p" /var/www/html/wp-includes/version.php 2>/dev/null | head -1' 2>/dev/null)
_wptag=$(sed -n 's/^WP_TAG=//p' /etc/wp-install/pinned.env 2>/dev/null | sed -e 's/^["'"'"']//' -e 's/["'"'"']$//' | head -1)
# The version the image carries, from the image's own copy (10.65). A tag names
# a release line ("7.1-php8.4-apache" holds 7.1.5), so comparing core with the
# tag's text called an up-to-date site outdated.
_wpimg=$(podman exec wordpress sh -c 'sed -n "s/^[[:space:]]*\\\$wp_version[[:space:]]*=[^0-9]*\\([0-9][0-9A-Za-z.-]*\\).*/\\1/p" /usr/src/wordpress/wp-includes/version.php 2>/dev/null | head -1' 2>/dev/null)
case "$_wpimg" in [0-9]*) : ;; *) _wpimg="" ;; esac
if [ -n "$_wpver" ] && [ -n "$_wptag" ]; then
  _wpold=1
  if [ -n "$_wpimg" ]; then
    # Core as new as the image or newer (WordPress applies minor updates itself).
    [ "$(printf '%s\n%s\n' "$_wpver" "$_wpimg" | sort -V | head -1)" = "$_wpimg" ] && _wpold=0
  else
    _wpline=${_wptag%%-*}
    case "$_wpver" in "$_wpline"|"$_wpline".*) _wpold=0 ;; esac
  fi
  if [ "$_wpold" = 0 ]; then pass "WordPress core ${_wpver} matches the pinned image"
  else fail "WordPress core files (${_wpver}) are older than the pinned image (${_wptag}${_wpimg:+, WordPress ${_wpimg}})" \
            "The image was updated but core was not, so the site is serving the OLDER version. Any CVE fixed in the newer release is still exploitable here." \
            "update.sh wp ${_wptag}"
  fi
elif [ -n "$_wpver" ]; then
  info "WordPress core ${_wpver} (no pinned tag recorded to compare against)"
fi

# --- MFA enforcement (mu-plugin + Two Factor plugin) ---
# Three things can be wrong and each matters: the mu-plugin could have a syntax
# error (site-wide fatal), enforcement could be ON while the Two Factor plugin
# is absent (every admin blocked with no way to enrol -> lockout), or it could
# be present and healthy. Distinguish them.
# 10.78: optional, so "off" is information. Said to be on and not in force is a failure.
if grep -qx 'lock=on' /etc/wp-install/code-lock 2>/dev/null; then
  if /usr/local/bin/wasp-code-lock.sh test >/dev/null 2>&1; then
    pass "Code lock: the running site cannot change plugins, themes, WordPress or .htaccess"
  else
    fail "Code lock is set, but the running site can still change its code (or uploads fail)" \
         "A hacked plugin could leave code in other plugins, which survives its removal." \
         "doas wasp-code-lock.sh test ; doas wasp-code-lock.sh on"
  fi
else
  info "Code lock is off: a hacked plugin could change other code (doas wasp-code-lock.sh check)"
fi

MU_MFA=/home/wpuser/wp/html/wp-content/mu-plugins/03-wpvm-mfa-enforce.php
if [ -f "$MU_MFA" ]; then
  if grep -q "WPVM_MFA_.*_PLACEHOLDER" "$MU_MFA" 2>/dev/null; then
    fail "MFA mu-plugin has an unsubstituted placeholder" \
         "It will PHP-fatal and take the site down." \
         "Re-run provisioning or set the constants by hand in ${MU_MFA}"
  elif ! podman exec wordpress php -l /var/www/html/wp-content/mu-plugins/03-wpvm-mfa-enforce.php >/dev/null 2>&1; then
    fail "MFA mu-plugin has a PHP syntax error" \
         "An mu-plugin fatal takes the whole site down and cannot be disabled from the admin UI." \
         "rm -f ${MU_MFA} from the console to restore the site, then re-provision"
  else
    # Is enforcement actually turned on in the installed copy?
    if grep -q "define( 'WPVM_MFA_ENFORCE', 1 )" "$MU_MFA" 2>/dev/null; then
      # Enforcement ON -> the Two Factor plugin MUST be active or admins lock out.
      # via the wp-cli CONTAINER: the wordpress image has no wp binary.
      _wpcli_img=$(sed -n 's/^WPCLI_IMAGE=//p' /etc/wp-install/pinned.env 2>/dev/null | tr -d '"' | head -1)
      [ -n "$_wpcli_img" ] || _wpcli_img="docker.io/library/wordpress:cli"
      if podman run --rm --network "container:wordpress" --user 33:33 \
           --env-file "$WP_ENV_FILE" -e WORDPRESS_DB_HOST=mariadb:3306 \
           -v /home/wpuser/wp/html:/var/www/html:ro \
           "$_wpcli_img" wp --path=/var/www/html plugin is-active two-factor >/dev/null 2>&1; then
        pass "MFA enforced for admins and the Two Factor plugin is active"
      else
        fail "MFA is ENFORCED but the Two Factor plugin is not active" \
             "Enforcement depends on that plugin, so right now administrators have no second factor." \
             "wp-plugins.sh install two-factor --activate"
      fi
    else
      pass "MFA mu-plugin installed and parses (enforcement is off)"
    fi
  fi
else
  info "MFA enforcement mu-plugin not installed"
fi

# --- wp-admin IP restriction ---
# v7-16: check the Apache config as the SOURCE OF TRUTH, not the ADMIN_CIDR
# variable. The old logic only looked for 'Require ip' when ${ADMIN_CIDR} was
# non-empty — but ADMIN_CIDR was never written to vars.sh, so it was always
# empty and this always fell through to the WARN, reporting "No wp-admin IP
# restriction configured" even on installs that HAD one (the exact false
# warning from the field). The enforcement lives in the Apache config, so
# that's what we test; the variable (now also in vars.sh) is only for display.
APACHE_CONF=/home/wpuser/wp/apache-conf/wp-security.conf
if grep -q 'Require ip' "$APACHE_CONF" 2>/dev/null; then
  # Pull the actual value(s) from the config so the message is accurate even
  # when the variable isn't set in this shell.
  # DEDUPLICATE. The same allow list appears in more than one <Directory>
  # block (wp-admin and the custom login slug), and an allow list can now hold
  # several addresses, so a naive concatenation printed
  # "192.168.100.0/24 203.0.113.42 192.168.100.0/24 203.0.113.42" and read
  # like a config bug when the config was correct. Split on whitespace, keep
  # first occurrences, and strip any trailing comment the sed picked up.
  _cfg_ips=$(grep 'Require ip' "$APACHE_CONF" 2>/dev/null \
             | sed 's/#.*$//' | sed 's/.*Require ip//' \
             | tr -s ' \t' '\n' | grep -v '^$' \
             | awk '!seen[$0]++' | tr '\n' ' ' | sed 's/ *$//')
  pass "wp-admin IP restriction present (${_cfg_ips:-see ${APACHE_CONF}})"
elif [ -n "${ADMIN_CIDR}${ALLOWED_ADMIN_IP}" ]; then
  # Variable says one was requested, but the config doesn't have it — a real
  # inconsistency worth failing on.
  fail "ADMIN_CIDR is set but no 'Require ip' rule is in the Apache config" \
       "wp-admin is reachable from any source IP despite a restriction being configured." \
       "grep -n 'Require ip' ${APACHE_CONF}    # re-run provisioning if absent"
else
  warn "No wp-admin IP restriction configured" \
       "wp-admin is reachable from any source address that can reach port 80." \
       "Re-run provisioning with an ADMIN_CIDR, or add a 'Require ip' block to ${APACHE_CONF}"
fi

for pat in 'xmlrpc.php' 'wp-config' 'wp-content/uploads'; do
  if grep -q "$pat" "$APACHE_CONF" 2>/dev/null; then
    pass "Hardening rule present for ${pat}"
  else
    warn "No hardening rule for ${pat}" "" \
         "grep -n '${pat}' ${APACHE_CONF}    # re-run provisioning to regenerate"
  fi
done

# Live, because a rule can read correctly and do nothing. A handler override is
# planted the way an attacker would plant one, then fetched. The marker is built
# at run time, so a file served as plain text cannot match it.
_wup=/home/wpuser/wp/html/wp-content/uploads
if [ -d "$_wup" ]; then
  _wpd="${_wup}/wasp-probe-$$"
  mkdir -p "$_wpd" 2>/dev/null
  printf 'AddType application/x-httpd-php .jpg\n' > "${_wpd}/.htaccess" 2>/dev/null
  printf "<?php echo 'WASP' . 'PROBE';" > "${_wpd}/p.jpg" 2>/dev/null
  chown -R 33:33 "$_wpd" 2>/dev/null
  _wpb=$(wget -qO- -U "wp-health-check/1.0" \
    "http://127.0.0.1:${WEB_CHECK_PORT:-80}/wp-content/uploads/$(basename "$_wpd")/p.jpg" 2>/dev/null)
  rm -rf "$_wpd"
  if ! printf '%s' "$_wpb" | grep -q 'PROBE'; then
    warn "Could not test PHP execution in uploads" \
         "The probe file could not be fetched, so this says nothing either way." \
         "wget -S -O- http://127.0.0.1/wp-content/uploads/"
  elif printf '%s' "$_wpb" | grep -q 'WASPPROBE'; then
    fail "PHP ran from uploads through a .htaccess handler override" \
         "Blocking .php by name is not enough: one .htaccess turns shell.jpg into PHP. wp-security.conf should set 'php_admin_flag engine off' for uploads." \
         "grep -n 'php_admin_flag' ${APACHE_CONF}    # then: doas wp-hardening.sh enable uploads-php"
  else
    pass "PHP does not run from uploads, even with a .htaccess handler override"
  fi
fi

# The root password has no business in a container that runs plugin code.
if podman exec wordpress sh -c 'test -z "${MARIADB_ROOT_PASSWORD:-}"' 2>/dev/null; then
  pass "The database root password is not in the WordPress container"
else
  warn "The database root password is in the WordPress container's environment" \
       "Any PHP on the site can read it. VMs built before 10.10 are like this until the container is recreated." \
       "doas update.sh    # creates /etc/wordpress/wp.env; WordPress uses it from its next recreate"
fi

if nft list tables 2>/dev/null | grep -q filter; then
  pass "nftables ruleset loaded"
  # v7-15: confirm the container-DNS accept rules are present. Their absence
  # is exactly the field failure — WordPress can't resolve 'mariadb' because
  # its DNS query to the gateway is dropped by the input chain's drop policy.
  if nft list chain inet filter input 2>/dev/null | grep -q 'dport 53'; then
    pass "nftables permits container DNS to the gateway (port 53 accept present)"
  else
    fail "nftables input chain has no port-53 accept for container DNS" \
         "Containers can't reach Aardvark-dns on the gateway, so WordPress can't resolve 'mariadb'. This ruleset predates the v7-15 DNS fix." \
         "Re-run provisioning, or add to the input chain: ip saddr 10.89.20.0/24 ip daddr 10.89.20.1 udp dport 53 accept (and tcp, and the same for 10.89.10.0/24)"
  fi
else
  fail "nftables has no filter table" \
       "The host firewall is not active — all ports are exposed." \
       "nft -c -f /etc/nftables.nft && nft -f /etc/nftables.nft ; nft list ruleset | head -40   (not rc-service nftables restart: stopping the service flushes every table, Podman's and CrowdSec's too)"
fi

# Judged against what this VM was BUILT to do. Stage 09 installs this bouncer
# only under CS_ENFORCEMENT=local, so asking the same question of every VM
# warned on every agent-only tenant, about a service that does not exist there,
# with a restart command that could not work.
_bouncer_up=0
rc-service cs-firewall-bouncer status 2>/dev/null | grep -q started && _bouncer_up=1
case "${CS_ENFORCEMENT:-local}" in
  upstream)
    if [ "$_bouncer_up" = "1" ]; then
      warn "A local CrowdSec firewall bouncer is running on an agent-only VM" \
           "Client addresses reach this VM only inside X-Forwarded-For; packets arrive from the proxy. A ban here matches nothing and looks like enforcement." \
           "rc-service cs-firewall-bouncer stop ; rc-update del cs-firewall-bouncer default"
    else
      pass "No local firewall bouncer — enforcement is upstream, by design"
    fi ;;
  detect-only)
    warn "CrowdSec is detect-only" \
         "Detections are recorded and nothing enforces them. Fix the LAPI credentials, then this VM reports upstream." \
         "wp-hardening.sh cs-doctor" ;;
  *)
    if [ "$_bouncer_up" = "1" ]; then
      pass "CrowdSec firewall bouncer running"
    else
      warn "CrowdSec firewall bouncer is not running" \
           "Detections are logged but bans are never enforced at the firewall." \
           "rc-service cs-firewall-bouncer restart ; tail -30 /var/log/crowdsec/crowdsec.log"
    fi ;;
esac

# AppSec is optional; when it is on, a listener that is not answering means
# every request passes uninspected (fail-open), which must not look healthy.
if grep -q '^enabled = 1' /home/wpuser/wp/secrets/appsec.ini 2>/dev/null; then
  _as_code=$(curl -s --noproxy '*' -o /dev/null -w '%{http_code}' --max-time 3 http://127.0.0.1:7422/ 2>/dev/null)
  case "$_as_code" in
    ''|000) warn "CrowdSec AppSec is on but its listener is not answering" \
                 "Requests pass to WordPress uninspected (fail-open) until it is back." \
                 "wasp-appsec.sh status ; podman logs --tail 30 crowdsec" ;;
    *) pass "CrowdSec AppSec on: requests are inspected before WordPress runs" ;;
  esac
fi

if [ "${GEOIP_ENABLED:-0}" = "1" ]; then
  if podman exec wordpress apachectl -M 2>/dev/null | grep -q maxminddb; then
    pass "GeoIP: mod_maxminddb loaded in Apache"
  else
    fail "GeoIP enabled but mod_maxminddb is not loaded" \
         "Country filtering is silently inactive — all traffic is being allowed through." \
         "/usr/local/bin/wp-geoip-setup.sh ; tail -40 /var/log/wp-geoip.log"
  fi
fi

# ── What the site's own pages load, against that header (10.70) ─────────────
if [ -x /usr/local/bin/wp-hardening.sh ]; then
  _ebs_rc=0; _ebs=$(/usr/local/bin/wp-hardening.sh embeds scan 2>/dev/null) || _ebs_rc=$?
  case "$_ebs_rc" in
    0) pass "The security header blocks no script, frame or style sheet the site's pages load" ;;
    1) warn "The security header blocks what the site's own pages load" \
            "$(printf '%s\n' "$_ebs" | sed -n '2,7p' | sed 's/^ *//' | tr '\n' ' ') A blocked reCAPTCHA means a contact form loses every message." \
            "wp-hardening.sh embeds scan ; then embeds allow <service>" ;;
    *) warn "Could not read the site's own pages to check them against the security header" "" "wp-hardening.sh embeds scan" ;;
  esac
fi

# ── Security header exceptions (wp-hardening.sh embeds, 10.28) ─────────────
if [ -f /etc/wp-install/embeds ] && [ -x /usr/local/bin/wp-hardening.sh ]; then
  _emb_rc=0
  _emb_out=$(/usr/local/bin/wp-hardening.sh embeds check 2>/dev/null) || _emb_rc=$?
  case "$_emb_rc" in
    0) pass "Security header matches its settings (${_emb_out})" ;;
    2) warn "Security header is in REPORT-ONLY mode: nothing is blocked" "${_emb_out}" \
            "wp-hardening.sh embeds report ; then wp-hardening.sh embeds mode enforce" ;;
    1) warn "The live security header differs from its settings" "${_emb_out}" \
            "wp-hardening.sh embeds status ; wp-hardening.sh embeds apply" ;;
    *) info "Security header not checked: ${_emb_out:-the site did not answer}" ;;
  esac
elif grep -qE 'www\.gstatic\.com|maps\.google\.com|fonts\.googleapis\.com' /home/wpuser/wp/apache-conf/wp-security.conf 2>/dev/null; then
  info "The security header was edited by hand to allow Google embeds; record it as a setting: wp-hardening.sh embeds status"
fi
# ── Cross-origin headers (wp-hardening.sh headers, 10.29) ─────────────────
if [ -x /usr/local/bin/wp-hardening.sh ]; then
  if grep -q '^# BEGIN WASP managed headers' /home/wpuser/wp/apache-conf/wp-security.conf 2>/dev/null; then
    _hd_rc=0
    _hd_out=$(/usr/local/bin/wp-hardening.sh headers check 2>/dev/null) || _hd_rc=$?
    case "$_hd_rc" in
      0) pass "Cross-origin headers match their settings (${_hd_out})" ;;
      1) warn "The live cross-origin headers differ from their settings" "${_hd_out}" \
              "wp-hardening.sh headers status ; wp-hardening.sh headers apply" ;;
      *) info "Cross-origin headers not checked: ${_hd_out:-the site did not answer}" ;;
    esac
  else
    info "No opener-isolation header (COOP) yet: wp-hardening.sh headers apply"
  fi
fi
fi

# ── UPDATES ────────────────────────────────────────────────────────────────
if want_section updates; then
section updates "Update machinery"

if [ -x /usr/local/bin/update.sh ]; then
  pass "update.sh present and executable"
else
  fail "update.sh is missing or not executable" \
       "No supported path to update WordPress, MariaDB, or CrowdSec." \
       "ls -l /usr/local/bin/update.sh ; chmod +x /usr/local/bin/update.sh"
fi

if [ -f /etc/wp-install/pinned.env ]; then
  perm=$(stat -c '%a' /etc/wp-install/pinned.env 2>/dev/null)
  if [ "$perm" = "600" ]; then
    pass "pinned.env present with 0600 permissions"
  else
    warn "pinned.env permissions are ${perm}, expected 600" \
         "Image state is readable by non-root users." \
         "chmod 600 /etc/wp-install/pinned.env"
  fi
else
  warn "pinned.env not present" \
       "update.sh will rebuild it from the running containers on next run." \
       "update.sh check    # regenerates it"
fi

# Squid is not optional (10.58). Three things make it a boundary: it runs, the
# VM was built for it, and the firewall sends WordPress nowhere else.
if [ "${EGRESS_PROXY:-0}" != "1" ]; then
  fail "No egress proxy: WordPress can reach any host on the internet" \
       "This VM was built before 10.58 with the proxy answered 'no'. A compromised plugin can send the database anywhere." \
       "Build a new VM with this release and import the site: the firewall rules are made by the installer"
elif [ "$(_running squid)" != "running" ]; then
  fail "The egress proxy (Squid) is not running" \
       "WordPress has no way out: updates, licence checks and every API call fail until it is back." \
       "rc-service squid-container start ; podman logs --tail 30 squid"
elif ! nft list ruleset 2>/dev/null | grep -qE 'ip saddr 10\.89\.10\.0/24 counter.* drop'; then
  fail "The firewall does not hold WordPress to the egress proxy" \
       "Squid runs, but nothing stops a plugin going round it." \
       "doas nft -c -f /etc/nftables.nft && doas nft -f /etc/nftables.nft ; wasp-egress test"
else
  pass "Egress proxy: Squid is running and the firewall holds WordPress to it"
fi

if [ "${USE_DIGEST_PINNING:-1}" = "1" ]; then
  pinned=0
  for v in WP_DIGEST DB_DIGEST CS_DIGEST SQUID_DIGEST; do
    eval "d=\${$v:-}"
    case "$d" in sha256:*) pinned=$((pinned+1)) ;; esac
  done
  if [ "$pinned" = "4" ]; then
    pass "Digest pinning: 4/4 images pinned"
  else
    fail "Digest pinning: only ${pinned}/4 pinned" \
         "Every image must be pinned to a digest; the others run from a mutable tag." \
         "update.sh digest-check    # re-resolves and re-pins; /var/log/wp-digest-pinning.log says what failed"
  fi

  # Live test of the Skopeo path itself. This is what silently regressed in
  # every version before v7-14: the digest parser returned a multi-line value
  # (manifest digest plus every layer digest), which made digest-check report
  # "newer digest available" forever and forced a full pull on every install.
  if [ "$QUICK" = "0" ] && command -v skopeo >/dev/null 2>&1; then
    probe=$(skopeo inspect --format '{{.Digest}}' \
              "docker://docker.io/library/wordpress:latest" 2>/dev/null | head -1)
    if [ -z "$probe" ]; then
      warn "Skopeo could not reach the registry" \
           "Digest checks will fall back to a full image pull." \
           "skopeo inspect docker://docker.io/library/wordpress:latest    # check egress/DNS"
    elif [ "$(printf '%s\n' "$probe" | wc -l | tr -d ' ')" = "1" ] \
         && printf '%s' "$probe" | grep -qE '^sha256:[0-9a-f]{64}$'; then
      pass "Skopeo resolves a single well-formed digest"
    else
      fail "Skopeo returned a malformed digest" \
           "Digest comparison will never match, so every check reports a false update." \
           "skopeo inspect --format '{{.Digest}}' docker://docker.io/library/wordpress:latest"
    fi
  fi
else
  info "Digest pinning disabled (USE_DIGEST_PINNING=0)"
fi

if command -v trivy >/dev/null 2>&1; then
  pass "Trivy available for image scanning"
else
  warn "Trivy is not installed" \
       "Updates proceed without a CVE scan of the new image." \
       "update.sh trivy    # attempts install, or: apk add trivy"
fi

for job in wp-db-backup.sh wp-cron-run.sh logrotate; do
  if grep -q "$job" /etc/crontabs/root 2>/dev/null; then
    pass "Cron entry present: ${job}"
  else
    fail "No cron entry for ${job}" \
         "That scheduled task will never run." \
         "crontab -l -u root    # then add the missing line, or re-run provisioning"
  fi
done
fi

# ── LOGS ───────────────────────────────────────────────────────────────────
if want_section logs; then
section logs "Logging and disk"

if command -v logrotate >/dev/null 2>&1; then
  pass "logrotate installed"
  if [ -f /etc/logrotate.d/wordpress-vm ]; then
    # Validate OUR file specifically (via a wrapper), not the whole
    # /etc/logrotate.conf tree which may include distro fragments we don't
    # control — same approach the installer uses.
    _v_lr=$(mktemp)
    printf 'include /etc/logrotate.d/wordpress-vm\n' > "$_v_lr"
    if logrotate --debug "$_v_lr" >/dev/null 2>&1; then
      pass "logrotate configuration validates"
    else
      fail "logrotate configuration has an error" \
           "Nothing is being rotated — logs will grow until the disk fills." \
           "logrotate --debug /etc/logrotate.d/wordpress-vm    # prints the offending directive"
    fi
    rm -f "$_v_lr"
    if grep -q copytruncate /etc/logrotate.d/wordpress-vm 2>/dev/null; then
      pass "logrotate uses copytruncate (required for containerised Apache)"
    else
      fail "logrotate config is missing copytruncate" \
           "Apache holds an open fd on these files; without copytruncate it keeps writing to the unlinked inode and the rotated file stays empty forever." \
           "Add 'copytruncate' to /etc/logrotate.d/wordpress-vm"
    fi
  else
    fail "No logrotate config for this VM's logs" \
         "Apache and CrowdSec logs grow without bound until the disk fills." \
         "Re-run provisioning, or create /etc/logrotate.d/wordpress-vm"
  fi
else
  fail "logrotate is not installed" \
       "Nothing bounds log growth. A busy site will fill the disk and corrupt MariaDB." \
       "apk add --no-cache logrotate    # then re-run provisioning to install the config"
fi

# Actual on-disk sizes — config can be perfect and a log still be huge if
# rotation was added after the log had already grown.
for lf in /home/wpuser/wp/logs/access.log /home/wpuser/wp/logs/error.log; do
  [ -f "$lf" ] || continue
  sz=$(du -m "$lf" 2>/dev/null | awk '{print $1}')
  [ -z "$sz" ] && continue
  if [ "$sz" -ge 200 ]; then
    warn "$(basename "$lf") is ${sz}MB" \
         "Larger than one rotation cycle should allow." \
         "logrotate -f /etc/logrotate.conf    # force a rotation now"
  else
    pass "$(basename "$lf") size OK (${sz}MB)"
  fi
done

use=$(df -P / 2>/dev/null | awk 'NR==2{gsub("%","",$5); print $5}')
if [ -n "$use" ]; then
  if [ "$use" -ge 90 ]; then
    fail "Root filesystem is ${use}% full" \
         "At 100% MariaDB can corrupt its data directory and backups will fail." \
         "du -sh /home/wpuser/wp/logs /root/wp-db-backups /var/lib/containers | sort -h"
  elif [ "$use" -ge 75 ]; then
    warn "Root filesystem is ${use}% full" "" \
         "du -sh /home/wpuser/wp/logs /root/wp-db-backups /var/lib/containers | sort -h"
  else
    pass "Disk usage healthy (${use}%)"
  fi
fi
fi

# ── BACKUPS ────────────────────────────────────────────────────────────────
# CrowdSec whitelist visibility. A ban applies at nftables and drops SSH as
# well as HTTP, so "am I about to lock myself out" is a question the validator
# should answer rather than leave to be discovered the hard way.
# ── Is mod_remoteip actually substituting the real client address? ──────────
# One root cause with four symptoms, so it is checked once, explicitly, rather
# than left to be inferred from four separate oddities:
#   wp-admin restriction — would allow everyone if the proxy is inside the
#                          admin CIDR (now fails closed, but still wrong)
#   login rate limiting  — every visitor shares one counter; five failures
#                          from anyone lock out everyone
#   CrowdSec             — bans the proxy (site-wide outage) or, if the proxy
#                          is whitelisted, detects nothing at all
#   GeoIP                — sees an RFC1918 address and exempts it, so country
#                          filtering does nothing
# ── Is WEB_CIDR actually enforced, or merely present? ────────────────────────
# Checked in the FORWARD chain specifically. Podman DNATs a published port
# before the filter input hook, so an input-chain rule on dport 80 matches
# nothing — verified on a live VM where a host outside WEB_CIDR connected
# while the input rule claimed to allow only the proxy.
#
# This is why the check looks for the rule in the chain that traffic actually
# traverses rather than anywhere in the ruleset: "present somewhere" was
# exactly the evidence that made the broken version look correct.
if [ -n "${WEB_CIDR:-}" ]; then
  if nft list chain inet filter forward 2>/dev/null | grep -q "nft-web-cidr-drop"; then
    pass "WEB_CIDR enforced in the forward chain (where published ports pass)"
  elif nft list chain inet filter input 2>/dev/null | grep -q "tcp dport { 80, 443 }"; then
    fail "WEB_CIDR is configured but only enforced in the INPUT chain" \
         "Published container ports are DNAT'd and traverse FORWARD, so an input-chain rule never matches them. Any host on the LAN can reach the site despite the restriction." \
         "Re-run the installer, or add the forward-chain rule by hand — see lib/03-dynamic-configs.sh"
  else
    note "WEB_CIDR is set to ${WEB_CIDR} but no matching rule was found in the live ruleset"
  fi
fi

if [ -n "${PROXY_IP:-}" ]; then
  _dbg=/home/wpuser/wp/logs/remoteip-debug.log
  if [ -s "$_dbg" ]; then
    # Anchored with ( |$) rather than a bare trailing space: the space is
    # present in this log format today, but relying on it means a format
    # change silently turns this check into "always passes". The alternation
    # also stops 192.168.100.11 matching 192.168.100.112.
    _tot=$(grep -cE "peer=${PROXY_IP}( |\$)" "$_dbg" 2>/dev/null) || _tot=0
    _bad=$(grep -E "peer=${PROXY_IP}( |\$)" "$_dbg" 2>/dev/null | grep -cE "interpreted=${PROXY_IP}( |\$)") || _bad=0
    if [ "${_tot:-0}" -eq 0 ]; then
      note "No requests seen from the configured proxy ${PROXY_IP} yet — browse the site through the domain, then re-run"
    elif [ "${_bad:-0}" -gt 0 ]; then
      fail "mod_remoteip is NOT substituting the client address on ${_bad} of ${_tot} proxied requests" \
           "Every visitor then appears to be the proxy. That defeats the wp-admin restriction, the login rate limiter, CrowdSec and GeoIP simultaneously — all four key off this address." \
           "wp-hardening.sh proxy-check   # then enable X-Forwarded-For on the proxy"
    else
      pass "mod_remoteip is substituting real client addresses (${_tot} proxied requests checked)"
    fi
  else
    note "remoteip-debug.log is empty — cannot confirm client-IP handling yet"
  fi
  if grep -q "REMOTEIP-BROKEN" /home/wpuser/wp/logs/error.log 2>/dev/null; then
    fail "The login guard has logged REMOTEIP-BROKEN" \
         "PHP saw the proxy as the client. Rate limiting is counting every visitor as one." \
         "grep REMOTEIP-BROKEN /home/wpuser/wp/logs/error.log | tail -5"
  fi
fi

_CSWL=/opt/crowdsec/config/postoverflows/s01-whitelist/wpvm-operator.yaml
if [ -r "$_CSWL" ]; then
  _n=$(grep -c '^    - "' "$_CSWL" 2>/dev/null) || _n=0
  pass "CrowdSec whitelist present (${_n} address(es) never banned)"
else
  warn "No CrowdSec whitelist configured" \
       "CrowdSec bans at nftables, which drops SSH too. A mistyped admin password five times can lock you out of the VM entirely; recovery is via the Proxmox console." \
       "wp-hardening.sh crowdsec-whitelist add <your-admin-ip>"
fi
_CSBAN=$(podman exec crowdsec cscli decisions list -o raw 2>/dev/null | tail -n +2 | grep -c .) || _CSBAN=0
if [ "${_CSBAN:-0}" -gt 0 ]; then
  note "CrowdSec is currently banning ${_CSBAN} address(es) — wp-hardening.sh crowdsec-whitelist list"
fi

if want_section mail; then
section mail "Outbound email"

# Config and wiring checks run every time -- they are free and catch the
# failure modes that matter. A LIVE send is opt-in via --send-test-mail
# because it leaves this VM and lands in a real mailbox: a validation command
# someone runs repeatedly should not mail a person each time.
SMTP_FILE=/home/wpuser/wp/secrets/smtp.ini
MU_SMTP=/home/wpuser/wp/html/wp-content/mu-plugins/01-wpvm-smtp.php
if [ -r "$SMTP_FILE" ]; then
  pass "SMTP relay is configured"

  _pm=$(stat -c '%a %u %g' "$SMTP_FILE" 2>/dev/null)
  case "$_pm" in
    "440 0 33") pass "Credential file is 0440 root:www-data" ;;
    *) fail "Credential file is '${_pm}', expected '440 0 33'" \
            "Too open exposes the relay password; too closed and PHP cannot read it." \
            "chown root:33 ${SMTP_FILE} ; chmod 440 ${SMTP_FILE}" ;;
  esac
  # The DIRECTORY is what actually broke this in the field: root:root 0700
  # meant the PHP worker could not traverse it, so the file's own mode was
  # irrelevant and mail silently fell back to sendmail. Checked explicitly,
  # because the failure it causes points nowhere near permissions.
  _dm=$(stat -c '%a %u %g' "$(dirname "$SMTP_FILE")" 2>/dev/null)
  case "$_dm" in
    "750 0 33") pass "Credential directory is 0750 root:www-data (PHP can traverse)" ;;
    *) fail "Credential directory is '${_dm}', expected '750 0 33'" \
            "If www-data cannot traverse this directory, wp_mail() silently falls back to sendmail and every message fails." \
            "chown root:33 $(dirname "$SMTP_FILE") ; chmod 750 $(dirname "$SMTP_FILE")" ;;
  esac
  # Prove it end to end rather than inferring from modes: ask PHP, as the
  # user it actually runs as, whether it can read the file.
  if [ -f /home/wpuser/wp/secrets/smtp.php ]; then
    warn "An executable smtp.php credentials file is still present" \
         "A .php config is include()d, so any write access to it becomes code execution. The INI form removes that entirely." \
         "wp-mail.sh setup   # rewrites as INI and removes the .php"
  fi
  if podman exec --user 33 wordpress test -r /var/www/private/smtp.ini 2>/dev/null; then
    pass "PHP (uid 33) can actually read the credential file"
  else
    fail "PHP (uid 33) CANNOT read /var/www/private/smtp.php" \
         "This is the condition that makes wp_mail() fall back to sendmail and fail. Modes may look right while directory traversal is denied." \
         "chown root:33 /home/wpuser/wp/secrets ; chmod 750 /home/wpuser/wp/secrets"
  fi

  if [ -e /home/wpuser/wp/html/smtp.php ]; then
    fail "A copy of smtp.php exists inside the web root" \
         "A secret under the docroot is HTTP-readable the moment PHP execution breaks." \
         "rm -f /home/wpuser/wp/html/smtp.php"
  else
    pass "Credential file is outside the web root"
  fi

  if [ -r "$MU_SMTP" ]; then
    pass "SMTP mu-plugin is installed"
  else
    fail "SMTP mu-plugin is missing" \
         "wp_mail() falls back to PHP mail(), which has no sendmail in this image, so every message fails SILENTLY." \
         "install -m 0644 -o 33 -g 33 /etc/wp-install/payload/mu-plugins/01-wpvm-smtp.php ${MU_SMTP}"
  fi

  _mnt=$(podman inspect wordpress --format '{{range .Mounts}}{{.Destination}}={{.RW}} {{end}}' 2>/dev/null | tr ' ' '\n' | grep /var/www/private)
  case "$_mnt" in
    *=false) pass "Credential mount is read-only in the container" ;;
    *=true)  fail "Credential mount is WRITABLE in the container" \
                  "A compromised PHP process could repoint the relay at a server it controls." \
                  "Recreate the container with :ro on the /var/www/private mount" ;;
    *)       warn "Credential mount not found on the wordpress container" \
                  "wp_mail() cannot read the relay settings, so mail will fail." \
                  "rc-service wp-container restart" ;;
  esac

  if nft list ruleset 2>/dev/null | grep -q nft-smtp-ratelimit; then
    pass "Outbound SMTP rate limit is in the live ruleset"
  else
    warn "Outbound SMTP rate limit is not in the live ruleset" \
         "A compromised site could send unbounded mail through your relay, harming the sending domain's reputation." \
         "nft -c -f /etc/nftables.nft && nft -f /etc/nftables.nft"
  fi
  # 10.77: a mail rule without a destination is a way out to any host.
  if nft list chain inet filter forward 2>/dev/null | grep 'dport { 25, 465, 587 }' | grep 'accept' | grep -qv 'ip daddr'; then
    fail "Mail may leave this VM to any host, not only to its relay" \
         "A compromised plugin could send data to a mail server of its own, past the egress proxy." \
         "doas wp-hardening.sh smtp-repin   (no relay yet?  doas wp-mail.sh setup)"
  else
    pass "Mail can leave only to the relay's addresses"
  fi

  if [ "$SEND_TEST_MAIL" != "" ]; then
    # The live check goes through wp_mail() itself, which is what every plugin
    # and core feature calls -- testing the relay any other way would prove the
    # relay works while saying nothing about whether WordPress can use it.
    if /usr/local/bin/wp-mail.sh test "$SEND_TEST_MAIL" >/dev/null 2>&1; then
      pass "Live test message accepted by the relay (sent to ${SEND_TEST_MAIL})"
    else
      fail "Live test message was NOT accepted by the relay" \
           "Credentials, TLS, DNS or reachability. Delivery beyond the relay is a separate question (SPF/DKIM)." \
           "wp-mail.sh doctor ; wp-mail.sh test ${SEND_TEST_MAIL}"
    fi
  else
    note "Live send not attempted — add --send-test-mail <addr> to actually deliver one"
  fi
else
  warn "No SMTP relay configured — WordPress cannot send mail" \
       "Password resets, new-user notices and WooCommerce receipts fail SILENTLY: the UI reports success and nothing is logged." \
       "wp-mail.sh setup"
fi

  # ── The client's own server for the site's mail (10.27) ──────────────────
  # Optional. When it is set, a failure is not lost mail (the relay takes the
  # message instead) but it is mail arriving from the wrong sender, which a
  # client's filter may quarantine, so it is worth knowing early.
  _cmf=/home/wpuser/wp/secrets/client-mail.ini
  if [ -r "$_cmf" ]; then
    _cm_t=$(sed -n 's/^[[:space:]]*transport[[:space:]]*=[[:space:]]*//p' "$_cmf" | head -1 | tr -d ' \r')
    _cm_t="${_cm_t:-smtp}"
    _cm_p=$(stat -c '%a %u %g' "$_cmf" 2>/dev/null)
    case "$_cm_p" in
      "440 0 33") pass "Client mail settings ($_cm_t) are 0440 root:www-data" ;;
      *) fail "Client mail settings are '${_cm_p}', expected '440 0 33'" \
              "They hold the client's Microsoft 365 secret or mailbox password." \
              "chown 0:33 ${_cmf} && chmod 0440 ${_cmf}" ;;
    esac
    if [ "$_cm_t" = m365 ]; then
      _cm_x=$(sed -n 's/^[[:space:]]*secret_expires[[:space:]]*=[[:space:]]*//p' "$_cmf" | head -1 | tr -d ' \r')
      _cm_soon=$(date -u -d "@$(( $(date +%s) + 30*86400 ))" +%Y-%m-%d 2>/dev/null)
      if [ -z "$_cm_x" ]; then
        info "Client mail: the Microsoft 365 secret's expiry is not recorded (wp-mail.sh client setup records it)"
      elif [ ! "$_cm_x" \> "$(date -u +%Y-%m-%d)" ]; then
        fail "Client mail: the Microsoft 365 secret expired on ${_cm_x}" \
             "The site's mail is going through the operator relay, from the relay's address." \
             "Ask the client's admin for a new secret, then: wp-mail.sh client setup"
      elif [ -n "$_cm_soon" ] && [ "$_cm_x" \< "$_cm_soon" ]; then
        warn "Client mail: the Microsoft 365 secret expires on ${_cm_x}" \
             "After that the site's mail goes through the operator relay." \
             "Ask the client's admin for a new secret, then: wp-mail.sh client setup"
      else
        pass "Client mail: the Microsoft 365 secret is valid until ${_cm_x}"
      fi
      _cm_al=/opt/squid/config/allowlist-runtime.txt
      if [ -r "$_cm_al" ]; then
        _cm_miss=""
        for _cm_h in login.microsoftonline.com graph.microsoft.com; do
          grep -v '^[[:space:]]*#' "$_cm_al" | tr -d ' \t\r' | grep -qxF -e "$_cm_h" -e ".${_cm_h#*.}" || _cm_miss="${_cm_miss} ${_cm_h}"
        done
        if [ -z "$_cm_miss" ]; then
          pass "Client mail: Microsoft sign-in and Graph are on the egress allowlist"
        else
          fail "Client mail: not on the egress allowlist:${_cm_miss}" \
               "WordPress cannot reach Microsoft, so the site's mail goes through the operator relay." \
               "wasp-egress.sh reconcile"
        fi
      fi
    fi
    _cm_fb=$(grep -h 'wpvm-smtp\] client mail failed' /home/wpuser/wp/logs/*.log 2>/dev/null | tail -1)
    if [ -n "$_cm_fb" ]; then
      warn "Client mail: a recent message went through the operator relay instead" \
           "$(printf '%s' "$_cm_fb" | sed 's/.*client mail failed (//; s/); sent through.*//' | cut -c1-160)" \
           "wp-mail.sh client status ; wp-mail.sh client test <address>"
    fi
  fi

fi

if want_section backups; then
section backups "Backups"

BK=/root/wp-db-backups
if [ -x /usr/local/bin/wp-db-backup.sh ]; then
  pass "Backup script present"
else
  fail "wp-db-backup.sh is missing" \
       "The daily backup cron has nothing to run." \
       "ls -l /usr/local/bin/wp-db-backup.sh    # re-run provisioning to reinstall"
fi

# 10.66: a backup counts once it has been restored. One line per weekly run.
_str="${WASP_SELFTEST_RECORD:-/var/lib/wasp-records/selftest.jsonl}"
if [ -s "$_str" ]; then
  _std=$(tail -1 "$_str" | jq -r '.ran_at' 2>/dev/null | cut -c1-10); _stf=$(tail -1 "$_str" | jq -r '.failed' 2>/dev/null)
  _sta=$(( ( $(date +%s) - $(date -r "$_str" +%s 2>/dev/null || echo 0) ) / 86400 ))
  if [ "$_stf" != 0 ]; then
    fail "The last self-test (${_std}) failed" "The newest backup did not restore, or an update candidate could read production." "wasp-selftest.sh history"
  elif [ "$_sta" -gt 9 ]; then
    warn "The last self-test was ${_sta} days ago" "It runs on Sundays at 05:30." "wasp-selftest.sh all"
  else pass "The newest backup was restored and checked on ${_std}"; fi
fi

if [ -d "$BK" ]; then
  newest=$(ls -t "$BK"/wp-db-*.sql.gz 2>/dev/null | head -1)
  if [ -z "$newest" ]; then
    # v7-16: WARN, not FAIL. The directory exists but is empty — normal on a
    # VM that hasn't reached its first scheduled 02:00 backup. A truly broken
    # backup system surfaces as a FAIL via the >48h staleness check below once
    # a backup exists, so this stays a WARN to avoid a false alarm on fresh
    # installs while still prompting the operator to verify.
    warn "No backups exist yet in ${BK}" \
         "Expected on a fresh VM — the backup runs daily at 02:00. Not yet verified end-to-end." \
         "/usr/local/bin/wp-db-backup.sh    # run one now and watch for errors"
  else
    age_h=$(( ( $(date +%s) - $(date -r "$newest" +%s 2>/dev/null || echo 0) ) / 3600 ))
    if [ "$age_h" -le 48 ]; then
      pass "Most recent backup is ${age_h}h old"
    else
      fail "Most recent backup is ${age_h}h old" \
           "The daily backup has not succeeded in over two days." \
           "/usr/local/bin/wp-db-backup.sh ; logger -t check 'manual run' ; tail -50 /var/log/messages | grep wp-db-backup"
    fi

    if [ "$QUICK" = "0" ]; then
      # A backup that exists but does not restore is worse than no backup,
      # because it produces false confidence. Verify the archive and the
      # dump's own completion marker, exactly as the backup script does.
      if gzip -t "$newest" 2>/dev/null; then
        pass "Newest backup passes gzip integrity check"
        if gunzip -c "$newest" 2>/dev/null | tail -c 200 | grep -q "Dump completed"; then
          pass "Newest backup contains mariadb-dump's completion marker"
        else
          fail "Newest backup has no completion marker" \
               "The dump was truncated — it will not restore cleanly." \
               "/usr/local/bin/wp-db-backup.sh    # take a fresh one and verify"
        fi
      else
        fail "Newest backup fails gzip integrity check" \
             "The archive is corrupt and cannot be restored." \
             "rm -f ${newest} ; /usr/local/bin/wp-db-backup.sh"
      fi
    fi

    cnt=$(ls "$BK"/wp-db-*.sql.gz 2>/dev/null | wc -l | tr -d ' ')
    info "${cnt} backup(s) retained in ${BK}"
  fi
else
  # v7-16: WARN, not FAIL — same fresh-install reasoning as above. The daily
  # backup creates this directory on its first run (02:00); its absence on a
  # brand-new VM is expected, not a fault. If the backup script itself is
  # missing that's caught as a FAIL by the "Backup script present" check above.
  warn "Backup directory ${BK} does not exist yet" \
       "Expected on a fresh VM — it's created by the first scheduled backup (daily 02:00)." \
       "/usr/local/bin/wp-db-backup.sh    # run one now to create it and verify"
fi
  # 10.33: the copy off this VM, when Proxmox makes it and this VM sees it.
  _hvr=0; _hvc=$(/usr/local/bin/wasp-offsite-backup.sh hv-check 2>/dev/null) || _hvr=$?
  _hvl=$(/usr/local/bin/wasp-offsite-backup.sh status 2>/dev/null | sed -n 's/^  Last seen   : //p' | head -1)
  case "$_hvr" in
    0) pass "${_hvl}"
       if printf '%s' "$_hvc" | grep -q 'offsite=yes'; then
         pass "The Proxmox copy is kept away from the Proxmox host (as recorded)"
       else
         warn "The Proxmox copy is on or beside this Proxmox host" \
              "It survives losing this VM, not losing the host." \
              "doas wasp-offsite-backup.sh proxmox \"<where>\" --offsite yes    # if a PBS sync or remote does copy it away"
       fi
       # Reported, not warned: the same as a VM's own copies, whose drill is
       # also the operator's to run (wasp-offsite-backup.sh remote-restore-drill).
       if printf '%s' "$_hvc" | grep -q 'drill=yes'; then pass "A restore test of the Proxmox copy is recorded"
       else info "No restore test of the Proxmox copy recorded in 90 days: wasp-offsite-backup.sh remote-restore-drill"; fi ;;
    1) fail "${_hvl}" "Proxmox has not backed this VM up when it should have." "doas wasp-offsite-backup.sh doctor" ;;
    2) warn "No Proxmox backup of this VM seen yet" \
            "Expected until the job first runs. After that, the guest agent or the job is not set up." \
            "doas wasp-offsite-backup.sh doctor" ;;
  esac
fi

# ── SUMMARY ────────────────────────────────────────────────────────────────
echo ""
echo "═══════════════════════════════════════════════════════════"
printf '  Passed: %s%d%s   Warnings: %s%d%s   Failed: %s%d%s\n' \
  "$_c_ok" "$PASS" "$_c_off" "$_c_warn" "$WARN" "$_c_off" "$_c_bad" "$FAIL" "$_c_off"
echo "═══════════════════════════════════════════════════════════"

if [ -n "$REMEDIES" ]; then
  echo ""
  echo "  HOW TO FIX WHAT WAS FLAGGED"
  echo "  ─────────────────────────────────────────────────────────"
  printf '%s\n' "$REMEDIES"
  echo ""
  echo "  Re-run a single area while fixing:  validate-wordpress.sh --section <name>"
  echo "  Sections: containers database web security updates logs backups mail"
fi

if [ "$FAIL" -gt 0 ]; then
  echo ""
  echo "  Result: FAILED — ${FAIL} issue(s) need attention."
  exit 1
fi
if [ "$WARN" -gt 0 ]; then
  echo ""
  echo "  Result: PASSED WITH WARNINGS — nothing is broken, but see above."
  exit 2
fi
echo ""
echo "  Result: ALL CHECKS PASSED"
exit 0
