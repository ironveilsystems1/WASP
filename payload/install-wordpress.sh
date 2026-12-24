#!/bin/sh
# WordPress installer — runs via /etc/local.d on every boot until complete.
# Self-bootstraps bash. Two stages: 1=kernel switch, 2=containers.

if [ -z "${BASH_VERSION:-}" ]; then
  apk add --no-cache bash >/dev/null 2>&1 \
    || { echo "FATAL: apk failed — networking up?"; exit 1; }
  exec bash "$0" "$@"; exit 1
fi

set -e
LOG=/var/log/wp-install.log
exec >> "$LOG" 2>&1

ts()   { echo; echo "=== [$(date '+%H:%M:%S')] $* ==="; }
ok()   { echo "  ✔  $*"; }
warn() { echo "  ⚠  $*"; }
# A fail-closed exit for the VM side: the host's msg_error does not exist here.
err()  { echo "  ✗  $*" >&2; exit 1; }

# ── An install that stops says so (10.61) ────────────────────────────────────
# `set -e` ends the script without a word, and the site may already be up by
# then: a VM that serves WordPress and has nothing watching it. So any exit
# before stage 10 has finished is written down where somebody will look: this
# log, the login message, and the list of reasons not to hand the VM over.
STAGE="the start"
_install_stopped() {
  _rc=$?
  [ -f /var/log/wp-install.done ] && return 0
  [ "$_rc" -ne 0 ] || _rc="0, before the end"
  echo ""
  echo "  ✗  THE INSTALL STOPPED in ${STAGE} (exit ${_rc}). THIS VM IS NOT FINISHED."
  echo "     It may already serve a site, WITHOUT the protection of the later stages."
  echo "     The lines above say why. It starts again at the next boot:  reboot"
  mkdir -p /etc/wp-install 2>/dev/null
  printf '%s\tthe install stopped in %s (exit %s)\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$STAGE" "$_rc" >> /etc/wp-install/PRODUCTION-BLOCKERS 2>/dev/null
  printf '\n  THE WASP INSTALL DID NOT FINISH: it stopped in %s.\n  This VM is not protected. See: doas tail -40 /var/log/wp-install.log\n\n' "$STAGE" > /etc/motd 2>/dev/null
  return 0
}
trap _install_stopped EXIT
# A second try that works must not carry the first one's mark.
if grep -q 'the install stopped in' /etc/wp-install/PRODUCTION-BLOCKERS 2>/dev/null; then
  grep -v 'the install stopped in' /etc/wp-install/PRODUCTION-BLOCKERS > /etc/wp-install/PRODUCTION-BLOCKERS.new || true
  cat /etc/wp-install/PRODUCTION-BLOCKERS.new > /etc/wp-install/PRODUCTION-BLOCKERS; rm -f /etc/wp-install/PRODUCTION-BLOCKERS.new
fi

# ── Deferred production blockers ─────────────────────────────────────────────
# LEARNED FROM A REAL INSTALL. A fail-closed control (Squid not starting)
# called err() in the MIDDLE of stage 09. The
# install stopped there, so CrowdSec never started, backups were never
# installed, and stage 10 -- which carries validate-wordpress.sh,
# wp-hardening.sh and wp-malware-scan.sh -- never ran at all. The operator was
# left with FEWER tools to diagnose the problem precisely because a problem had
# occurred, and the box looked half-built for a reason that was not obvious.
#
# Refusing to certify a broken production install is right. Aborting mid-build
# is not. block_production() records the reason and lets the install FINISH, so
# every diagnostic tool exists; the install then refuses at the end, loudly,
# and leaves a durable marker that health checks and the report surface.
PRODUCTION_BLOCKERS=/etc/wp-install/PRODUCTION-BLOCKERS
block_production() {
  mkdir -p /etc/wp-install 2>/dev/null || true
  printf '%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >> "$PRODUCTION_BLOCKERS" 2>/dev/null || true
  warn "PRODUCTION BLOCKER: $*"
  warn "  The install will CONTINUE so the diagnostic tooling gets installed,"
  warn "  then refuse to certify this VM at the end."
}

# ── Pinned image versions ─────────────────────────────────────────────────────
# BUG FIX: mariadb:11.4-lts does NOT exist on Docker Hub.
# These are STARTING FLOORS, not the version you end up on. `update.sh check`
# compares each against the registry by digest and `update.sh wp|db` moves to
# the newest tag after a CVE scan and health check -- so the job of these
# values is only to be a safe, current-enough baseline at first boot.
#
# Verified against upstream (Dec 2026, 10.36):
#   - WordPress 7.2 (tagged 2026-12-08; image 7.2.0 published in Docker's
#     official-images the next day, for PHP 8.2 to 8.6) is the CURRENT branch.
#     Same reason as below: only the newest version is actively supported.
#     Every WASP test that runs real WordPress passes on 7.2 (links, mail,
#     accounts and Two Factor), under PHP 8.5.13.
#   - php8.5, not php8.4: PHP 8.4 leaves active support on 2026-12-31 and is
#     security-only after that; 8.5 has active support to 2027-12-31 and
#     security fixes to 2029-12-31. WordPress has documented FULL support for
#     PHP 8.5 since May 2026 (6.9 and 7.0 onward). WASP's own PHP (mu-plugins,
#     scanners, the AppSec hook) runs clean under 8.5.13 with every deprecation
#     reported; its one 8.5 deprecation, curl_close(), is gone. Same rule as
#     the 8.3 -> 8.4 move: new installs start on the line with bug fixes.
#     EXISTING VMs are not moved: pinned.env's WP_TAG is authoritative, and
#     `update.sh upgrade` offers 7.2 on the PHP line a VM already runs. A PHP
#     change is a deliberate step: update.sh wp 7.2-php8.5-apache.
#
#   (Aug 2026) WordPress 7.1 "Mary Lou" (2026-08-19) was then the CURRENT branch, and the
#     reason to be on it is support rather than features: WordPress states
#     that "only the most recent version of WordPress is actively supported".
#     7.0.4 will not receive future security fixes, so staying there is a
#     decaying position however well patched it is today. The 7.0.4 fix below
#     was backported into 7.1 RC3, so nothing is lost by moving.
#
#     TAG VERIFIED before this bump, by the operator, with:
#       skopeo inspect --format '{{.Digest}}' docker://docker.io/library/wordpress:7.2-php8.5-apache
#     -> sha256:dd1d6ff323bae668ebbfb0fce91042e1af7ee8d1568d4308f0f07ce3a4fe5140
#     That step is not ceremony. An earlier release in this series shipped
#     6.9.6-php8.4-apache, a tag that had never existed, and every install
#     died fifteen minutes in on "manifest unknown". Verify the TAG, not the
#     version number.
#
#     A three-day-old MAJOR on client sites is a real risk, and the mitigation
#     is already here: update.sh boots the new image as a candidate on
#     127.0.0.1:18080 and validates it before cutting production over, so a
#     plugin incompatibility surfaces before a visitor sees it.
#
#   - WordPress 7.0.4 (2026-08-12) fixed CVE-2026-65640, CVSS 8.8: an
#     authenticated Author+ REMOTE CODE EXECUTION via malicious file upload,
#     on sites where ImageMagick delegates to Ghostscript. ImageMagick
#     identifies a file by its CONTENT, not its extension; WordPress trusted
#     the extension. A file called holiday.png that is really PostScript became
#     code execution.
#
#     Exposure here is conditional -- it needs BOTH Imagick and Ghostscript on
#     the server -- and it needs an account with upload_files, which means
#     Author or above (Contributors cannot upload). Neither condition makes it
#     safe to skip: 7.0.4 shipped SIX DAYS after 7.0.3, WordPress backported
#     the fix to the 4.7 branch, and their own guidance is that only the most
#     recent release is actively supported.
#
#     It is also a reminder about the Author role specifically. This platform
#     spends most of its effort on the administrator, and this CVE turns
#     "permission to upload media" into code execution -- so a client's guest
#     contributors are worth reviewing, not just their admins.
#
#   - The previous release, 7.0.3 (2026-08-06), fixed 12 issues including
#     including CVE-2026-64638 -- a pre-authentication reflected XSS on the
#     LOGIN PAGE, CVSS 8.9, which can lead to PHP code execution via the
#     plugin/theme editor if an administrator is phished into clicking a
#     crafted link. That is precisely the surface this platform is built to
#     protect, so shipping 7.0.2 was not acceptable. (The custom login slug,
#     the wp-admin IP restriction and DISALLOW_FILE_MODS all
#     reduce the exposure, but none of them is the fix; the fix is 7.0.3.)
#
#     Context worth knowing: the PREVIOUS chain (CVE-2026-60137 /
#     CVE-2026-63030, fixed in 7.0.2) entered CISA's Known Exploited
#     Vulnerabilities catalog and saw exploitation attempts roughly 90 minutes
#     after disclosure. WordPress core CVEs are now weaponised in hours, which
#     is the argument for `update.sh check` being run often rather than
#     quarterly.
#
#   - The tag below is what the Docker official image publishes as current
#     (it is also what `latest` points at). LESSON LEARNED THE HARD WAY: an
#     earlier version of this file pinned 6.9.6-php8.4-apache, reasoning from
#     the WordPress *release* history. That tag never existed. The docker
#     library builds a specific set of version+variant combinations, and a
#     WordPress release number is NOT automatically a Docker tag. The install
#     died 15 minutes in with `manifest unknown`. Always verify the TAG, not
#     just the version.
#   - php8.4: 8.3 entered SECURITY-ONLY support on 2025-11-23 (full EOL
#     2027-12-31); 8.4 is the recommended production line, supported through
#     2028-12-31. New installs should start on the supported-with-bugfixes
#     line, not the security-only one.
#   - mariadb:11.4 is LTS, supported to May 2029 -- the longest runway of any
#     current release. The bare "11.4" branch tag tracks patch releases
#     (11.4.14 in Dec 2026); "11.4-lts" is NOT a real tag and must not be used.
#     Kept over 12.3 LTS (2026-05): 12.3 runs to June 2029, 11.4 to May 2029,
#     so moving gains a month for a database migration.
WP_IMAGE="docker.io/wordpress:7.2-php8.5-apache"
DB_IMAGE="docker.io/mariadb:11.4"
# BUG FIX (v7-5): v1.7.6 → v1.7.8. v1.7.8 (2026-05-11) is a security release
# patching CVE-2026-44982 (a HIGH-impact partial WAF bypass in the AppSec
# datasource — chunked-encoding/HTTP2-no-Content-Length requests were
# evaluated against an empty body, silently bypassing any WAF rule targeting
# body content; this directly affects the crowdsecurity/appsec-wordpress
# collection this script enables) and CVE-2026-44981 (a LAPI DoS via
# unbounded gzip decompression — lower impact here since LAPI is bound to
# 127.0.0.1 only, but still worth the patch).
#
# v1.7.8 → v1.8.1 in 10.6. The two DoS fixes in v1.8.0 are in the HTTP and
# Kubernetes audit datasources, which this stack does not acquire from, so this
# is not a security bump. It is fleet parity: agent-only v1.8.1 is what has run
# against a live attacker in production, and a new VM on v1.7.8 would be the
# only one on it.
#
# v1.8.1 -> v1.8.3 in 10.36 (v1.8.3 released 2026-12-07, marked Latest). Not a
# security release either. What applies here: the file datasource no longer
# sends half-written log lines or skips the lines after one (1.8.2: this stack
# reads Apache's logs from files), simulated decisions no longer suppress real
# bans (1.8.2), the WAF engine moves to Coraza 3.8.0 (1.8.2) and AppSec
# decompresses request bodies before matching (1.8.3), which closes the same
# class of gap as the 1.7.8 fix. The one behaviour change, metrics on their
# own listener and pprof opt-in, touches nothing WASP reads.
CROWDSEC_IMAGE="docker.io/crowdsecurity/crowdsec:v1.8.3"

STAGE_FILE=/var/lib/wp-install-stage
STAGE=$(cat "$STAGE_FILE" 2>/dev/null || echo 1)

echo "=================================================="
echo "  WordPress Installer — $(date)  [stage ${STAGE}]"
echo "  Alpine $(cat /etc/alpine-release 2>/dev/null)  Kernel $(uname -r)"
echo "  WordPress : ${WP_IMAGE}"
echo "  MariaDB   : ${DB_IMAGE}"
echo "  CrowdSec  : ${CROWDSEC_IMAGE}"
echo "=================================================="

# ════════════════════════════════════════════════════════════════════════════
# STAGE 1 — filesystem, updates, kernel switch
# ════════════════════════════════════════════════════════════════════════════
if [ "$STAGE" = "1" ]; then

  ts "Expanding root filesystem"
  apk add --no-cache e2fsprogs >/dev/null 2>&1 || true
  ROOT_DEV=$(df / | awk 'NR==2{print $1}')
  resize2fs "$ROOT_DEV" 2>/dev/null && ok "$(df -h / | awk 'NR==2{print $2}') total" \
    || ok "Already at full size"

  ts "Updating Alpine"
  VER=$(cut -d. -f1,2 /etc/alpine-release)
  cat > /etc/apk/repositories << REPOS
https://dl-cdn.alpinelinux.org/alpine/v${VER}/main
https://dl-cdn.alpinelinux.org/alpine/v${VER}/community
REPOS
  apk update  >/dev/null 2>&1
  apk upgrade --no-cache >/dev/null 2>&1
  ok "Alpine ${VER} up to date"

  ts "Enabling nightly security updates (crond)"
  apk add --no-cache busybox-openrc >/dev/null 2>&1 || true
  rc-update add crond default 2>/dev/null || true
  rc-service crond start 2>/dev/null || true
  echo "0 3 * * * apk update -q && apk upgrade --no-cache -q && logger -t alpine-autoupdate done" \
    >> /etc/crontabs/root
  ok "Nightly apk upgrade @ 03:00 UTC"

  ts "QEMU Guest Agent"
  apk add --no-cache qemu-guest-agent >/dev/null
  rc-update add qemu-guest-agent default 2>/dev/null || true
  rc-service qemu-guest-agent start      2>/dev/null || true
  ok "Agent running"

  ts "Admin account doas (redundant safety net)"
  # The admin account, its wheel-group membership, and doas.conf normally
  # already exist by this point — created host-side before first boot in
  # create-wordpress-vm.sh's pre-boot chroot (see ADMIN_USER_CREATED in
  # /etc/wp-install/vars.sh). That chroot only needs local filesystem
  # writes for the account/group itself, so it's virtually guaranteed to
  # succeed regardless of network — but installing the `doas` PACKAGE from
  # that same chroot did depend on the PROXMOX HOST reaching Alpine's CDN
  # at provisioning time. This VM now has its own real networking (Stage 1
  # already ran a full apk update/upgrade above), so retry here — cheap,
  # fully idempotent, and closes the one plausible network-dependent gap
  # in an otherwise network-independent setup.
  command -v doas >/dev/null 2>&1 || apk add --no-cache doas >/dev/null 2>&1 || true
  if command -v doas >/dev/null 2>&1; then
    ok "doas present"
  else
    warn "doas still unavailable — install manually: apk add doas"
  fi

  ts "Clock sync"
  apk add --no-cache chrony >/dev/null
  # Bounded (10.45): chronyd -q waits until it has samples, with no limit of
  # its own. On the first 10.44 install chronyd (which drops to its own user)
  # could not read resolv.conf -- /etc was built 0750 -- so it never resolved a
  # server and the install sat at "Clock sync" until chronyd was killed by
  # hand. -t gives it 20s per server; timeout(1) is there in case -t is not
  # honoured. A clock left unset is said, and the chronyd service started
  # below keeps trying.
  _synced=0
  for s in pool.ntp.org time.cloudflare.com time.google.com; do
    if timeout 30 chronyd -q -t 20 "server $s iburst maxsamples 4" >/dev/null 2>&1; then
      _synced=1; break
    fi
  done
  [ "$_synced" = 1 ] || warn "Clock not synchronised at install (no NTP server answered in 20s); chronyd keeps trying in the background"
  hwclock --systohc 2>/dev/null || true
  rc-update add chronyd default 2>/dev/null || true
  rc-service chronyd start      2>/dev/null || true
  ok "$(date '+%Y-%m-%d %H:%M:%S %Z')"

  ts "Kernel check — switching to linux-lts if needed"
  CURRENT_FLAVOR=$(uname -r | grep -oE '[a-z]+$')
  KERNEL_SWITCH_OK=0
  if [ "$CURRENT_FLAVOR" = "lts" ]; then
    ok "Already linux-lts ($(uname -r))"
  else
    warn "Running linux-${CURRENT_FLAVOR} — installing linux-lts"
    apk add --no-cache linux-lts >/dev/null 2>&1 || warn "linux-lts install failed"
    if [ -f /boot/vmlinuz-lts ]; then
      apk add --no-cache syslinux >/dev/null 2>&1 || true
      if [ -f /etc/update-extlinux.conf ]; then
        grep -qE '^[# ]*default=' /etc/update-extlinux.conf \
          && sed -i -E 's|^[# ]*default=.*|default=lts|' /etc/update-extlinux.conf \
          || echo 'default=lts' >> /etc/update-extlinux.conf
        update-extlinux 2>&1 | sed 's/^/    /'
        grep -q 'vmlinuz-lts' /boot/extlinux.conf 2>/dev/null \
          && { ok "Bootloader → linux-lts"; KERNEL_SWITCH_OK=1; } \
          || warn "extlinux.conf has no vmlinuz-lts — staying on current kernel"
      else
        warn "/etc/update-extlinux.conf not found"
      fi
    else
      warn "/boot/vmlinuz-lts missing after install"
    fi
  fi

  echo 2 > "$STAGE_FILE"
  if [ "$KERNEL_SWITCH_OK" = "1" ]; then
    ts "Rebooting into linux-lts"
    trap - EXIT      # planned: the install goes on after this restart
    sync; sleep 2; reboot; exit 0
  fi
fi

# ════════════════════════════════════════════════════════════════════════════
# STAGE 2 — Podman, MariaDB, WordPress, CrowdSec
# ════════════════════════════════════════════════════════════════════════════
ts "Stage 2 — kernel: $(uname -r)"

# ── Source installer variables (slug, CS key, GeoIP, network) ────────────────
# These were injected at provisioning time into /etc/wp-install/vars.sh
# because the INSTALLER_EOF heredoc is single-quoted (no host var expansion).
if [ -f /etc/wp-install/vars.sh ]; then
  . /etc/wp-install/vars.sh
  ok "Installer vars loaded: slug=${WP_ADMIN_SLUG:-default}, cs-enroll=${CROWDSEC_ENROLL_KEY:+provided}, net=${NET_MODE:-dhcp}, geoip=${GEOIP_ENABLED:-0}"
else
  WP_ADMIN_SLUG=""
  CROWDSEC_ENROLL_KEY=""
  NET_MODE="dhcp"
  VM_STATIC_IP=""
  GEOIP_ENABLED="0"
  GEOIP_MODE=""
  GEOIP_WHITELIST=""
  GEOIP_BLOCKLIST=""
  MAXMIND_ACCOUNT_ID=""
  MAXMIND_LICENSE_KEY=""
  ADMIN_USER=""
  ADMIN_USER_CREATED="0"
  warn "/etc/wp-install/vars.sh not found — new features default off"
fi
# Defensive defaults in case vars.sh exists but is missing newer keys
# (e.g. a VM re-provisioned from an older version of this script's injection)
GEOIP_ENABLED="${GEOIP_ENABLED:-0}"
USE_DIGEST_PINNING="${USE_DIGEST_PINNING:-1}"
ADMIN_USER="${ADMIN_USER:-}"
ADMIN_USER_CREATED="${ADMIN_USER_CREATED:-0}"
# MFA keys default OFF when missing (older vars.sh, re-provision). Off is the
# safe direction: a site that should enforce but doesn't is recoverable; a site
# that unexpectedly enforces with no plugin installed would lock admins out.
MFA_ENFORCE="${MFA_ENFORCE:-0}"
MFA_GRACE_DAYS="${MFA_GRACE_DAYS:-7}"

# ── PRUN: podman dispatch wrapper ─────────────────────────────────────────────
# BUG FIX (v7-6d): PRUN used to have a rootless branch that rebuilt the whole
# command as a single string — su -s /bin/sh wpuser -c "podman $*" — and "$*"
# joins every argument on IFS, discarding the argument boundaries "$@" would
# have preserved. That string was then RE-PARSED by the inner `sh -c`, so any
# argument containing shell metacharacters (spaces, quotes, ;, $()) got
# reinterpreted instead of passed through intact — exactly what happens to
# WORDPRESS_CONFIG_EXTRA's 'define("WP_DEBUG",false);define(...);...' value.
# Now that this script is rootful-only, that dispatch — and the vulnerable
# reconstruction it required — is gone. PRUN is kept as a thin wrapper (so
# every "PRUN <cmd>" call site elsewhere in this installer, update.sh,
# wp-hardening.sh, and validate-wordpress.sh needs no changes), but it now
# ALWAYS calls podman directly with "$@", which preserves argument
# boundaries exactly.
PRUN() {
  podman "$@"
}


# ── Payload + stage locations (populated by create-wordpress-vm.sh) ──────────
PAYLOAD_DIR=/etc/wp-install/payload
STAGE_DIR=/etc/wp-install/stages

# ── Run stages 01-10 in order, in THIS shell (so every variable and function
#    defined above -- and by each stage in turn -- stays in scope for every
#    later stage, exactly as it would in one unsplit script). ─────────────────
STAGE="stage 1 of 10 (health-checks)"; . "${STAGE_DIR}/01-health-checks.sh"
STAGE="stage 2 of 10 (kernel-and-runtime)"; . "${STAGE_DIR}/02-kernel-and-runtime.sh"
STAGE="stage 3 of 10 (wordpress-user-and-secrets)"; . "${STAGE_DIR}/03-wordpress-user-and-secrets.sh"
STAGE="stage 4 of 10 (apache-hardening)"; . "${STAGE_DIR}/04-apache-hardening.sh"
STAGE="stage 5 of 10 (logging)"; . "${STAGE_DIR}/05-logging.sh"
STAGE="stage 6 of 10 (containers-mariadb-wordpress)"; . "${STAGE_DIR}/06-containers-mariadb-wordpress.sh"
STAGE="stage 7 of 10 (openrc-services)"; . "${STAGE_DIR}/07-openrc-services.sh"
STAGE="stage 8 of 10 (update-tooling)"; . "${STAGE_DIR}/08-update-tooling.sh"
STAGE="stage 9 of 10 (crowdsec-and-backup)"; . "${STAGE_DIR}/09-crowdsec-and-backup.sh"
STAGE="stage 10 of 10 (security-tooling-and-validation)"; . "${STAGE_DIR}/10-security-tooling-and-validation.sh"

# ── Final gate ───────────────────────────────────────────────────────────────
# Everything is installed by now, which is the point: if a fail-closed control
# tripped earlier, the operator still has the full toolset to diagnose it with.
# Now, and only now, refuse to certify the VM.
if [ -s "${PRODUCTION_BLOCKERS:-/etc/wp-install/PRODUCTION-BLOCKERS}" ]; then
  echo ""
  echo "════════════════════════════════════════════════════════════════"
  echo "  INSTALL COMPLETED, BUT THIS VM IS NOT PRODUCTION-READY"
  echo "════════════════════════════════════════════════════════════════"
  echo ""
  echo "  The following fail-closed controls did not pass:"
  sed 's/^/    /' "${PRODUCTION_BLOCKERS:-/etc/wp-install/PRODUCTION-BLOCKERS}"
  echo ""
  echo "  Every tool is installed, so you can diagnose from here:"
  echo "    wasp-menu                     # then c: the commission check"
  echo "    doas podman logs squid             # if the blocker was the egress proxy"
  echo "    validate-wordpress.sh         # full validation"
  echo ""
  echo "  This marker persists at ${PRODUCTION_BLOCKERS:-/etc/wp-install/PRODUCTION-BLOCKERS}"
  echo "  and is surfaced by --check and the test report until it is resolved"
  echo "  and removed. Do not hand this VM to a client until it is empty."
  echo "════════════════════════════════════════════════════════════════"
  exit 1
fi
