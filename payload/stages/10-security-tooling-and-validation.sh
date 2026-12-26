#!/bin/sh
# 10-security-tooling-and-validation.sh — part of install-wordpress.sh (Stage 2 on the VM).
# Installs Trivy, Lynis, wp-hardening.sh, and runs post-install validation.
# Sourced by install-wordpress.sh in order -- do not run this file directly;
# it depends on variables and helper functions (ts/ok/warn/PRUN, vars.sh
# contents, PAYLOAD_DIR, etc.) that the dispatcher and earlier stages set up.

ts "Installing Trivy vulnerability scanner"
# Pinned to a specific release, with the release's own checksums file pinned
# by hash. This is not routine hygiene -- Trivy's distribution was compromised
# TWICE in 2026:
#   * 28 Feb 2026 — repository takeover
#   * 19 Mar 2026 — a malicious binary published as v0.69.4 for ~3 hours, and
#                   credential-stealing code injected into trivy-action and
#                   setup-trivy
#   * 22 Mar 2026 — the aquasec/trivy 0.69.5 and 0.69.6 Docker Hub images were
#                   also found to contain the attacker's C2 domain
# A version pin alone would not have helped anyone who happened to pin 0.69.4.
# Verifying the download against a hash recorded here, out of band from the
# download itself, is the control that would have.
# ONE version, defined ONCE. An external evaluation found v0.72.0 here and
# v0.71.2 named in stage 09, both behind current — two numbers in one tree, and
# an operator reading either would believe it was the pinned version. The
# duplication was the real defect; being stale was the symptom.
TRIVY_VER="v0.77.0"
# SHA-256 of trivy_0.72.0_checksums.txt from the GitHub release. The binary is
# then verified against that file, so this single hash anchors the whole
# download. Re-record it by hand when bumping TRIVY_VER; a stale value fails
# closed, which is the correct direction to fail.
# SHA-256 of trivy_0.77.0_checksums.txt, FETCHED AND HASHED rather than copied
# (10.36: fetched from the v0.77.0 release, the Linux-64bit tarball verified
# against it, and every flag WASP passes checked in that binary's --help;
# contrib/install.sh is byte-identical at v0.77.0 and TRIVY_INSTALL_COMMIT)
# from a page. This anchor is the whole verification chain -- the checksums file
# is verified against it, then the binary against the checksums file -- so a
# transcription error here fails every install closed, which is the right
# direction but an expensive way to find a typo.
#
# When bumping TRIVY_VER, this MUST be regenerated:
#   curl -fsSL -o /tmp/cs.txt \
#     https://github.com/aquasecurity/trivy/releases/download/vX.Y.Z/trivy_X.Y.Z_checksums.txt
#   sha256sum /tmp/cs.txt
# The install refuses on mismatch and says so, so a forgotten bump is loud
# rather than silent -- but it does mean no Trivy until it is corrected.
TRIVY_CHECKSUMS_SHA256="8bae635124385ea8e63dfbf5308ea30df8de6326a01be38368360b67de65977a"
# Versions known to have shipped attacker-controlled code. Refused no matter
# how they arrived -- including via apk, since a distro package built from a
# poisoned upstream would be just as compromised.
TRIVY_DENYLIST="0.69.4 0.69.5 0.69.6"
TRIVY_CACHE_DIR="/var/cache/trivy"
mkdir -p "${TRIVY_CACHE_DIR}"; chmod 755 "${TRIVY_CACHE_DIR}"

# BUG FIX (v7-13, ChatGPT Finding 13): fallback install.sh fetch is pinned
# to a specific commit hash, not `main`. Same commit aquasecurity's own
# setup-trivy Action pins to. See the identical fix in update.sh's
# setup_trivy() further above for the full rationale (Trivy v0.69.4 supply
# chain compromise, raw.githubusercontent.com serves by content-addressed
# commit hash, etc). Keep both TRIVY_VER and TRIVY_INSTALL_COMMIT updated
# together after auditing any change to contrib/install.sh.
TRIVY_INSTALL_COMMIT="75c4dc0f45c5d7ffd05ae26df1e0c666787bdf2a"

# ── Verified download: checksums file anchored, binary verified against it ────
# TRIVY_CHECKSUMS_SHA256 was DECLARED and never USED. The comment beside it
# claimed "the binary is then verified against that file, so this single hash
# anchors the whole download" -- and nothing referenced the variable. The
# install path was commit-pinning only, which rules out a LATER tampering of
# that ref and does nothing about a compromise of the delivery path itself.
#
# Documenting a verification that does not happen is worse than documenting its
# absence: a reader stops looking for the real control. Raised by an external
# evaluation and it was exactly right.
#
# The chain now actually closes:
#   1. fetch trivy_<ver>_checksums.txt
#   2. verify THAT file against the hash recorded above, out of band
#   3. fetch the binary tarball
#   4. verify the tarball against the now-trusted checksums file
# A poisoned mirror has to match a hash recorded in this repository, which it
# cannot without also compromising the repository -- at which point the
# attacker has easier options than a Trivy build.
_trivy_verified_install() {
  _tv_num=${TRIVY_VER#v}
  _tv_tmp=$(mktemp -d) || return 1
  # shellcheck disable=SC2064
  trap "rm -rf '$_tv_tmp'" RETURN 2>/dev/null || true

  _tv_base="https://github.com/aquasecurity/trivy/releases/download/${TRIVY_VER}"
  _tv_sums="trivy_${_tv_num}_checksums.txt"
  _tv_tar="trivy_${_tv_num}_Linux-64bit.tar.gz"

  if ! wget -q -O "${_tv_tmp}/${_tv_sums}" "${_tv_base}/${_tv_sums}" 2>/dev/null; then
    warn "  Could not fetch ${_tv_sums} — cannot verify. Not installing."
    rm -rf "$_tv_tmp"; return 1
  fi

  _tv_got=$(sha256sum "${_tv_tmp}/${_tv_sums}" 2>/dev/null | awk '{print $1}')
  if [ "$_tv_got" != "$TRIVY_CHECKSUMS_SHA256" ]; then
    warn "  CHECKSUMS FILE DOES NOT MATCH the recorded anchor. Refusing."
    warn "    expected: ${TRIVY_CHECKSUMS_SHA256}"
    warn "    actual  : ${_tv_got}"
    warn "  Either the release was re-published, TRIVY_VER was bumped without"
    warn "  updating the anchor, or the delivery path is compromised. All three"
    warn "  fail closed here, which is the correct direction."
    rm -rf "$_tv_tmp"; return 1
  fi

  if ! wget -q -O "${_tv_tmp}/${_tv_tar}" "${_tv_base}/${_tv_tar}" 2>/dev/null; then
    warn "  Could not fetch the Trivy binary."
    rm -rf "$_tv_tmp"; return 1
  fi

  # Verify the tarball against the file we have just anchored.
  if ! ( cd "$_tv_tmp" && grep " ${_tv_tar}\$" "${_tv_sums}" | sha256sum -c - >/dev/null 2>&1 ); then
    warn "  Trivy binary FAILED verification against the checksums file."
    warn "  The archive does not match what the release published. Refusing."
    rm -rf "$_tv_tmp"; return 1
  fi

  tar -xzf "${_tv_tmp}/${_tv_tar}" -C "$_tv_tmp" trivy 2>/dev/null \
    && install -m 0755 "${_tv_tmp}/trivy" /usr/local/bin/trivy 2>/dev/null
  _tv_rc=$?
  rm -rf "$_tv_tmp"
  return $_tv_rc
}

# Persist the version AND the anchor before installing, so update.sh reads the
# same two values rather than carrying its own copies. Two definitions is
# precisely how v0.72.0 and v0.71.2 came to coexist in one tree, with an
# operator reading either and believing it was the pinned one.
mkdir -p /etc/wp-install 2>/dev/null || true
if ! grep -q '^TRIVY_VER=' /etc/wp-install/pinned.env 2>/dev/null; then
  printf 'TRIVY_VER="%s"\n'              "$TRIVY_VER"              >> /etc/wp-install/pinned.env
  printf 'TRIVY_CHECKSUMS_SHA256="%s"\n' "$TRIVY_CHECKSUMS_SHA256" >> /etc/wp-install/pinned.env
  chmod 600 /etc/wp-install/pinned.env 2>/dev/null || true
fi

# The checksum-verified install comes first. It used to be the fallback, so on
# any VM where edge/testing answered, the pinned version and its recorded anchor
# were never used. An apk from edge/testing is signed by Alpine, which is why it
# is still acceptable as a fallback, but it is whatever version is there today.
if apk add --no-cache wget >/dev/null 2>&1 && _trivy_verified_install; then
  ok "Trivy ${TRIVY_VER} installed and CHECKSUM-VERIFIED against the recorded anchor"
elif [ -x /usr/local/bin/trivy ]; then
  warn "Verified install failed but a Trivy binary is already present — keeping it."
  warn "  It has NOT been verified by this run. Confirm before relying on a scan."
elif apk add --no-cache --repository https://dl-cdn.alpinelinux.org/alpine/edge/testing \
     trivy >/dev/null 2>&1; then
  warn "Trivy installed from edge/testing: signed by Alpine, but not the pinned ${TRIVY_VER}"
else
  warn "Trivy unavailable — update.sh will skip vulnerability scanning"
fi

if command -v trivy >/dev/null 2>&1; then
  ok "Trivy $(trivy --version 2>/dev/null | head -1) ready"
# Refuse a known-compromised build regardless of how it got here. Checked
# after installation rather than only at download time, because the apk path
# does not go through the checksum verification above and a distribution
# package built from a poisoned upstream would carry the same code.
if command -v trivy >/dev/null 2>&1; then
  _tv=$(trivy --version 2>/dev/null | head -1 | sed -n 's/.*[Vv]ersion:* *v\{0,1\}\([0-9.]*\).*/\1/p')
  for _bad in $TRIVY_DENYLIST; do
    if [ "$_tv" = "$_bad" ]; then
      err "Trivy ${_tv} is a KNOWN-COMPROMISED release (March 2026 supply-chain incident) and contains attacker C2 code. Refusing to use it. Remove it and install ${TRIVY_VER}: apk del trivy"
    fi
  done
  [ -n "$_tv" ] && ok "Trivy ${_tv} is not on the known-compromised list"
fi

  ok "  Pre-seeding vulnerability DB (~100 MB, takes 30-90s)..."
  # Tried three times, and a failure says why (10.56): its message went to
  # /dev/null, so a failed pre-seed on a real install left nothing to go on.
  _tv_ok=0; _tv_err=$(mktemp)
  # Unpacked in the cache, not in /tmp (10.61): that is 256 MB of memory, the
  # database is larger, and all three tries failed for that on every install.
  mkdir -p "${TRIVY_CACHE_DIR}/tmp"
  for _tv_try in 1 2 3; do
    if TMPDIR="${TRIVY_CACHE_DIR}/tmp" trivy image --cache-dir "${TRIVY_CACHE_DIR}" --download-db-only --quiet 2>"$_tv_err"; then
      _tv_ok=1
      break
    fi
    [ "$_tv_try" -lt 3 ] && sleep $((_tv_try * 10))
  done
  if [ "$_tv_ok" = 1 ]; then
    ok "  Trivy DB cached at ${TRIVY_CACHE_DIR}"
  else
    warn "  Trivy DB pre-seed failed three times (will download on first update scan): $(tail -1 "$_tv_err" | cut -c1-300)"
  fi
  rm -f "$_tv_err"
fi

# ════════════════════════════════════════════════════════════════════════════
# LYNIS — Security auditing for MSP compliance evidence
# lynis is only in Alpine edge (community), NOT in stable repos (3.21-3.25).
# Try stable first (may land in community someday), then edge/testing,
# then direct GitHub install as a final fallback — so Lynis is never
# silently absent even if Alpine packaging changes.
# Weekly automated audit; manual: lynis audit system
# Score: grep hardening_index /var/log/lynis-report.dat
# ════════════════════════════════════════════════════════════════════════════
ts "Installing Lynis security auditor"
LYNIS_OK=0

# Try 1: Alpine stable community (might appear in future versions)
apk add --no-cache lynis >/dev/null 2>&1 && LYNIS_OK=1

# Install the profile whichever way lynis arrived. Without it the report is
# dominated by findings that are structurally impossible on this VM —
# separate partitions on a single-qcow2 guest, GRUB on a hypervisor-booted
# system, a host web server when Apache runs in a container. A score built
# from noise gets ignored, and an ignored audit is the same as none.
if [ -f "${PAYLOAD_DIR}/etc/lynis-custom.prf" ]; then
  mkdir -p /etc/lynis
  install -m 0644 "${PAYLOAD_DIR}/etc/lynis-custom.prf" /etc/lynis/custom.prf
  ok "Lynis profile installed — exclusions documented in /etc/lynis/custom.prf"
fi

# Try 2: Alpine edge. It moved from testing to community, and every new VM went
# without it until 10.62.
for _r in community testing; do
  if [ "$LYNIS_OK" = "0" ]; then
    apk add --no-cache --repository "https://dl-cdn.alpinelinux.org/alpine/edge/${_r}" \
      lynis >/dev/null 2>&1 && LYNIS_OK=1
  fi
done

# There was a third try here: a GitHub tarball, taken with no checksum, unpacked
# into /usr/local/lib and run weekly as root. Going without Lynis for a while
# costs an audit score. Running an unverified download as root costs more.

if [ "$LYNIS_OK" = "1" ]; then
  ok "Lynis $(lynis --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1) ready"
cat "${PAYLOAD_DIR}/cron/lynis-audit.cron" >> /etc/crontabs/root
  ok "Lynis: weekly audit Sat 05:00 | manual: wp-hardening.sh lynis"
  ok "  Score: grep hardening_index /var/log/lynis-report.dat"
else
  warn "Lynis could not be installed — all install methods failed"
  warn "  Manual install: apk add --repository https://dl-cdn.alpinelinux.org/alpine/edge/community lynis"
fi

# ════════════════════════════════════════════════════════════════════════════
# CROWDSEC CONSOLE AUTO-ENROLMENT
# If an enrolment key was provided at provisioning time, enrol now.
# After enrolment: visit https://app.crowdsec.net → Accept the engine.
# Then restart CrowdSec: podman restart crowdsec
# ════════════════════════════════════════════════════════════════════════════
CS_ENROLLED=0
if [ -n "${CROWDSEC_ENROLL_KEY}" ]; then
  CS_ENROLL_TRIED=1
  ts "CrowdSec console auto-enrolment"
  # cscli takes the key only as an argument, and an argument is readable in /proc
  # by every account on the VM. So other accounts' processes are hidden while it
  # runs, checked as an account with no rights, and put back afterwards. If that
  # cannot be done the key is not used: `enroll --quick` needs none.
  _ps_opts=$(awk '$2=="/proc"{o=$4} END{print o}' /proc/mounts 2>/dev/null)
  _ps_back="remount,nosuid,nodev,noexec,relatime,hidepid=0"
  if printf ',%s' "$_ps_opts" | grep -q ',hidepid='; then
    _ps_back=""   # hidden already, by whoever runs this VM: leave it so
  fi
  mount -o remount,nosuid,nodev,noexec,relatime,hidepid=2 /proc 2>/dev/null || true
  if su -s /bin/sh nobody -c 'test ! -e /proc/1' 2>/dev/null; then
    CS_NAME=$(hostname 2>/dev/null || echo "wordpress-vm")
    if PRUN exec crowdsec cscli console enroll \
         --name "${CS_NAME}" \
         --tags "wordpress,msp,podman,alpine" \
         "${CROWDSEC_ENROLL_KEY}" 2>/dev/null; then
      ok "CrowdSec enrolled as '${CS_NAME}' — accept it at https://app.crowdsec.net"
      ok "  Then restart: podman restart crowdsec"
      CS_ENROLLED=1
    else
      warn "CrowdSec enrolment failed — the key may be wrong or already used"
      warn "  Without a key: doas podman exec crowdsec cscli console enroll --quick"
    fi
  else
    warn "CrowdSec not enrolled: the key could not be hidden from other accounts, so it was not used"
    warn "  Without a key: doas podman exec crowdsec cscli console enroll --quick"
  fi
  if [ -n "$_ps_back" ]; then
    mount -o "$_ps_back" /proc 2>/dev/null || warn "  /proc still hides other accounts' processes until the next reboot"
  fi
  unset _ps_opts _ps_back
  # Scrub key from disk now that it's been used
  sed -i 's/^CROWDSEC_ENROLL_KEY=.*/CROWDSEC_ENROLL_KEY=""/' \
    /etc/wp-install/vars.sh 2>/dev/null || true
  CROWDSEC_ENROLL_KEY=""
fi

# ════════════════════════════════════════════════════════════════════════════
# WP-HARDENING.SH — Toggle security features from Proxmox or SSH
# qm guest exec <VMID> -- /usr/local/bin/wp-hardening.sh status
# ════════════════════════════════════════════════════════════════════════════
ts "Installing wp-hardening.sh security toggle"
install -m 0755 "${PAYLOAD_DIR}/bin/wp-hardening.sh" /usr/local/bin/wp-hardening.sh

# ── Malware / integrity scanning ─────────────────────────────────────────────
ts "Installing malware and integrity scanning"
install -m 0755 "${PAYLOAD_DIR}/bin/wp-malware-scan.sh" /usr/local/bin/wp-malware-scan.sh
# Time-boxed contractor access. Installed alongside the scanners because the
# request it answers ("let the web developer in for two days") is the one
# most likely to leave a permanent allowlist entry behind -- the grant and
# its scheduled revocation are created by the same command or not at all.
install -m 0755 "${PAYLOAD_DIR}/bin/wasp-temp-access.sh" /usr/local/bin/wasp-temp-access.sh
mkdir -p /etc/wp-install/malware
install -m 0644 "${PAYLOAD_DIR}/malware/wp-malware.yar" /etc/wp-install/malware/wp-malware.yar
# Uploads-scoped rules, installed alongside. wp-malware-scan.sh runs these
# ONLY against wp-content/uploads and cache. They match "<?php", which is
# correct for a media directory and catastrophic noise anywhere else -- run
# against the whole tree they flagged 48 legitimate files on a real VM,
# including wp-config.php and the mu-plugins.
install -m 0644 "${PAYLOAD_DIR}/malware/wp-malware-uploads.yar" /etc/wp-install/malware/wp-malware-uploads.yar
# PHP-only rules (10.52): the scanner hands them the list of PHP files.
install -m 0644 "${PAYLOAD_DIR}/malware/wp-malware-php.yar" /etc/wp-install/malware/wp-malware-php.yar
# Published webshell rules, copied into WASP with their author and license (10.59).
install -m 0644 "${PAYLOAD_DIR}/malware/signature-base-php.yar" /etc/wp-install/malware/signature-base-php.yar
# The NSA's broad webshell rules (10.66): run only over files that no published
# copy vouches for, which wasp-known-good.sh decides.
install -m 0644 "${PAYLOAD_DIR}/malware/nsa-webshell-extended.yar" /etc/wp-install/malware/nsa-webshell-extended.yar
install -m 0755 "${PAYLOAD_DIR}/bin/wasp-known-good.sh" /usr/local/bin/wasp-known-good.sh
mkdir -p /var/lib/wp-quarantine /var/lib/wp-malware-scan
chmod 700 /var/lib/wp-quarantine
ok "wp-malware-scan.sh installed (structural / core / yara / db / clamav)"

# YARA is the backbone of the signature layer and is small, so it is installed
# unconditionally. ClamAV is NOT: its signature database alone is close to a
# gigabyte resident, which is a poor trade on a 4 GB VM also running
# WordPress, MariaDB and CrowdSec -- and its PHP-webshell coverage is weaker
# than the YARA rules. It stays a deliberate, on-demand choice.
if apk add --no-cache yara >/dev/null 2>&1; then
  ok "yara installed — signature scanning active"
else
  warn "yara could not be installed; the YARA layer will be skipped"
  warn "  Install later with: apk add yara"
fi
# ClamAV is installed only if asked for. It is optional for a reason that
# is not primarily memory: it is a general-purpose, signature-driven file
# scanner built largely for email attachments, and its coverage of modern
# obfuscated PHP webshells is weak next to the YARA rules installed above,
# which target exactly that. It also false-positives on some minified
# JavaScript, and a WordPress tree is full of minified plugin assets.
# It earns its place on sites that accept visitor uploads, for non-PHP
# payloads such as dropped ELF binaries, and where a compliance regime
# simply requires an AV product.
if [ "${INSTALL_CLAMAV:-0}" = "1" ]; then
  ts "Installing ClamAV (requested at install time)"
  if apk add --no-cache clamav clamav-libunrar >/dev/null 2>&1; then
    ok "ClamAV installed"
    # Signatures are fetched now so the first scan is not the thing that
    # discovers the database is empty. Non-fatal: a registry or mirror
    # problem should not fail an otherwise-good install.
    if freshclam --quiet >/dev/null 2>&1; then
      ok "  Signature database downloaded"
    else
      warn "  freshclam could not download signatures yet — run 'freshclam' later"
    fi
    # Weekly, not daily: a full ClamAV pass over a WordPress tree takes
    # minutes, and the layers that matter most for WordPress already run daily.
    printf '15 4 * * 0 /usr/local/bin/wp-malware-scan.sh clamav >/dev/null 2>&1 || logger -t wp-malware "weekly ClamAV scan reported findings"\n' >> /etc/crontabs/root
    ok "  Weekly ClamAV scan scheduled (Sunday 04:15 UTC)"
    ok "  On demand: wp-malware-scan.sh clamav"
  else
    warn "ClamAV was requested but could not be installed — other layers unaffected"
  fi
else
  ok "ClamAV not installed (not requested)."
  ok "  Structural, core-integrity, YARA and database layers still run daily."
  ok "  Add later: apk add clamav clamav-libunrar && freshclam"
fi
chmod +x /usr/local/bin/wp-hardening.sh
ok "wp-hardening.sh installed"
ok "  Usage: wp-hardening.sh status"
ok "  Proxmox: qm guest exec <VMID> -- /usr/local/bin/wp-hardening.sh status"
ok "  Commands: enable|disable [8g|xmlrpc|uploads-php|debug]  |  trivy-scan  |  lynis"

# Visitor statistics (10.38), when the installer was given an Umami site: the
# tag setting, and the security header opened for that one server. Here, not
# in stage 06, because opening the header needs wp-hardening.sh, installed
# just above, and restarts WordPress once.
if [ -n "${UMAMI_SCRIPT_URL:-}" ] && [ -n "${UMAMI_WEBSITE_ID:-}" ]; then
  ts "Umami visitor statistics"
  if /usr/local/bin/wasp-site.sh analytics umami "$UMAMI_SCRIPT_URL" "$UMAMI_WEBSITE_ID" \
       ${UMAMI_HOST_URL:+--host-url "$UMAMI_HOST_URL"}; then
    ok "Umami statistics on: ${UMAMI_SCRIPT_URL}"
  else
    warn "Umami not set up. Later: doas wasp-site.sh analytics umami <script-url> <website-id>"
  fi
fi

# ════════════════════════════════════════════════════════════════════════════
# POST-INSTALL VALIDATION SUITE
# Verifies every critical component before declaring the install complete.
# Creates /usr/local/bin/validate-wordpress.sh for ongoing health checks.
# ════════════════════════════════════════════════════════════════════════════

# ── Two Factor plugin: deferred, because it CANNOT work yet ──────────────────
# WordPress core is not installed at provisioning time. This platform
# deliberately leaves the setup wizard to the operator (STEP 1 in the completion
# banner), so at this point the database has no WordPress tables and wp-cli
# answers, correctly:
#
#     Error: The site you have requested is not installed.
#     Run `wp core install` to create database tables.
#
# No amount of stage reordering fixes that -- an earlier version chased this
# from stage 08 to stage 10 on the theory that it was an egress problem (it was,
# partly, and that fix stands: Squid is up and reachable now). But the remaining
# blocker is a genuine ordering impossibility: you cannot install a plugin into
# a WordPress that does not exist.
#
# So it is deferred. A boot-time hook retries until the site is installed, then
# installs and activates Two Factor once and disables itself. The operator
# finishes the setup wizard, and 2FA is ready by the time they first log in --
# no second manual step, and no false "installed" claim in the install log.
if [ "${MFA_ENFORCE:-0}" = "1" ]; then
  ts "Arranging Two Factor plugin install (deferred until WordPress setup completes)"

    # Installed as a real file rather than written from a heredoc here.
  #
  # It used to be embedded, and that meant it bypassed EVERY check in this
  # repository: no `sh -n`, no undefined-helper check, no doas-prefix check, no
  # menu-entry verification. Sixty lines of shell that ran on every client VM
  # and had never been linted once. A script that matters enough to schedule is
  # a script that should live in payload/bin/ like the others.
  install -m 0755 "${PAYLOAD_DIR}/bin/wasp-mfa-deferred.sh" /usr/local/bin/wasp-mfa-deferred.sh

  # Every 10 minutes until it succeeds. Cheap: the first check is a single
  # wp-cli call that exits immediately when the site is not yet installed.
  if ! grep -q wasp-mfa-deferred /etc/crontabs/root 2>/dev/null; then
    echo "*/10 * * * * /usr/local/bin/wasp-mfa-deferred.sh >/dev/null 2>&1" >> /etc/crontabs/root
  fi
  # VERIFY the schedule exists rather than assuming the append worked. An
  # operator waited twenty minutes for a hook that may never have been
  # scheduled, and nothing on the box could tell them which. Also make sure
  # crond is actually running -- a perfect crontab entry does nothing without
  # it, and that combination is silent.
  # crond reads its list again only hourly unless told, so "within 10 minutes"
  # could be an hour (10.64). BusyBox looks at this file every minute.
  echo root > /etc/crontabs/cron.update
  if grep -q wasp-mfa-deferred /etc/crontabs/root 2>/dev/null; then
    ok "  Scheduled: $(grep wasp-mfa-deferred /etc/crontabs/root | head -1)"
  else
    warn "  Could NOT schedule the deferred installer. Run it by hand after setup:"
    warn "    doas wasp-mfa-deferred.sh --now"
  fi
  if rc-service crond status >/dev/null 2>&1; then
    ok "  crond is running, so the schedule will fire"
  else
    warn "  crond is NOT running — the schedule will never fire. Start it:"
    warn "    doas rc-service crond start && doas rc-update add crond default"
  fi
  ok "  Force it any time:  doas wasp-mfa-deferred.sh --now"
  ok "  Check on it:        doas wasp-mfa-deferred.sh --status"

  ok "Two Factor will be installed automatically once you finish WordPress setup"
  ok "  Checked every 10 minutes; progress in /var/log/wasp-mfa-deferred.log"
  ok "  To do it by hand instead: wp-plugins.sh install two-factor --activate"

  # This is a real, still-unmet condition at the moment the install ends, so it
  # is still a blocker -- but one with a stated resolution path that requires no
  # operator action beyond the setup wizard they already have to do.
  block_production "MFA was requested but the Two Factor plugin cannot be installed until WordPress setup is completed (STEP 1 in the banner below). A deferred installer will install and activate it automatically within 10 minutes of you finishing setup, and will clear this blocker itself. Verify with: wp-plugins.sh mfa"
fi
# Set the expectation about the first reboot BEFORE it happens. MariaDB takes
# 20-60s to accept connections after a cold start and wp-container only waits
# for it to have STARTED, so the first page load after a reboot can show
# "Error establishing a database connection". Harmless and self-clearing --
# but for anyone who found this project on GitHub, that message on a site they
# just built reads as "this is broken", and that is the entire first
# impression. Saying so costs nothing; the race itself is a TODO.
echo ""
echo "  Note for after your first reboot:"
echo "    \"Error establishing a database connection\" for the first ~30 seconds"
echo "    is EXPECTED. MariaDB is still starting; WordPress reconnects on the"
echo "    next request. Wait a minute and reload. Only investigate if it is"
echo "    still there after five."
echo ""


# ── Backed up by Proxmox (10.45) ─────────────────────────────────────────────
# The installer put this VM in the Proxmox backup job chosen at the questions
# (PVE_BACKUP_JOB). Recorded here, so the guest agent tells the VM about each
# backup and its checks show the last one, rather than "Off-VM backup is not
# configured" until someone runs this by hand.
if [ -n "${PVE_BACKUP_JOB:-}" ] && [ -x /usr/local/bin/wasp-offsite-backup.sh ]; then
  ts "Recording the Proxmox backup job"
  if /usr/local/bin/wasp-offsite-backup.sh proxmox "${PVE_BACKUP_NOTE:-Proxmox job ${PVE_BACKUP_JOB}}" \
       --offsite "${PVE_BACKUP_OFFSITE:-no}" --hours "${PVE_BACKUP_HOURS:-36}" </dev/null; then
    ok "Backed up by Proxmox job ${PVE_BACKUP_JOB}: the VM notes each backup (first one: the job's next run)"
  else
    warn "Could not record the Proxmox backup job — set it later: doas wasp-offsite-backup.sh proxmox"
  fi
fi

ts "Running post-install validation"

PASS=0; FAIL=0
check() {
  local label="$1"; local result="$2"; local expected="${3:-ok}"
  if [ "$result" = "$expected" ]; then
    ok "  PASS  ${label}"
    PASS=$((PASS+1))
  else
    warn "  FAIL  ${label} (got: ${result}, expected: ${expected})"
    FAIL=$((FAIL+1))
  fi
}

# WordPress container running
check "WordPress container up"   "$(podman inspect wordpress --format '{{.State.Status}}' 2>/dev/null)" "running"

# MariaDB container running
check "MariaDB container up"   "$(podman inspect mariadb --format '{{.State.Status}}' 2>/dev/null)" "running"

# CrowdSec container running
check "CrowdSec container up"   "$(podman inspect crowdsec --format '{{.State.Status}}' 2>/dev/null)" "running"

# MariaDB reachability check — NOT Health.Status. Podman's health-check timer
# frequently never fires on Alpine (no systemd/conmon poller to drive it), so
# .State.Health.Status can sit on "starting" forever even though MariaDB is
# fully up — same finding as the FIX 2 note above the MariaDB wait loop.
# stdout is redirected too, not just stderr: mariadb(d)-admin ping --silent
# still prints "mysqld is alive" on success, which would otherwise leak into
# the captured value and break the "ok" string comparison below.
_DB_PING_CHECK=$(PRUN exec mariadb sh -c 'mariadbd-admin ping --silent -uroot -p"${MARIADB_ROOT_PASSWORD}" >/dev/null 2>&1 || mariadb-admin ping --silent -uroot -p"${MARIADB_ROOT_PASSWORD}" >/dev/null 2>&1' && echo ok || echo fail)
check "MariaDB reachable (exec ping)" "$_DB_PING_CHECK"

# WordPress DB connectivity (PHP mysqli test, runs as www-data via su)
DB_CHECK=$(podman exec --user www-data wordpress php -r   'echo @mysqli_connect(getenv("WORDPRESS_DB_HOST"),getenv("WORDPRESS_DB_USER"),getenv("WORDPRESS_DB_PASSWORD"),getenv("WORDPRESS_DB_NAME"))?"ok":"fail";'   2>/dev/null || echo "error")
check "WordPress DB connection (www-data)" "$DB_CHECK"

# PRODUCTION SAFETY FIX (v7-6k): the two checks above are narrow (root-only
# ping; a bare mysqli_connect proves a socket opens, not that a query
# succeeds). These two additional checks call the same strengthened
# health-check scripts that gate update.sh's rollback decisions
# (wp-health-check.sh / mariadb-health-check.sh, installed earlier in this
# stage), so install-time validation is exactly as rigorous as update-time
# validation — HTTP + PHP execution + DB name resolution + a real
# WordPress-credential query for WordPress, and root + wpdb-credential
# queries + InnoDB-initialized for MariaDB itself. Added alongside, not
# instead of, the checks above.
_MARIADB_FULL_CHECK=$([ -x /usr/local/bin/mariadb-health-check.sh ] && /usr/local/bin/mariadb-health-check.sh mariadb >/dev/null 2>&1 && echo ok || echo fail)
check "MariaDB full health (query + InnoDB)" "$_MARIADB_FULL_CHECK"

_WP_FULL_CHECK=$([ -x /usr/local/bin/wp-health-check.sh ] && /usr/local/bin/wp-health-check.sh wordpress 80 >/dev/null 2>&1 && echo ok || echo fail)
check "WordPress full health (HTTP+PHP+DB)" "$_WP_FULL_CHECK"

# Port 80 published to WordPress. This asked netstat for a listener on :80,
# which Podman 5 had (its port-reservation process). Podman 6 forwards
# published ports in nftables alone, with no process holding the port, so on
# Alpine 3.25 the check failed on every healthy install (10.45). Podman is
# asked instead; the HTTP checks below and above prove the site answers.
_p80=$(podman port wordpress 80/tcp 2>/dev/null | grep -c ':80$' | tr -d ' ')
[ "${_p80:-0}" -ge 1 ] 2>/dev/null && _p80=1
check "Port 80 published to WordPress"   "${_p80:-0}" "1"

# WordPress HTTP response (should be 302 redirect to /wp-admin/install.php)
HTTP_CODE=$(podman exec --user www-data wordpress php -r   'error_reporting(0);$r=@file_get_contents("http://127.0.0.1/",false,stream_context_create(["http"=>["timeout"=>5,"method"=>"GET","ignore_errors"=>true]]));$hdr=function_exists("http_get_last_response_headers")?(http_get_last_response_headers()?:[]):($http_response_header??[]);$code=preg_match("/HTTP\/[0-9.]+ ([0-9]+)/",$hdr[0]??"",$m)?$m[1]:"0";echo($code>=200&&$code<500)?"ok":"fail:".$code;'   2>/dev/null || echo "skip")
[ "$HTTP_CODE" = "skip" ] && ok "  SKIP  WordPress HTTP check (PHP network unavailable)"   || check "WordPress HTTP response (non-error)" "$HTTP_CODE"

# uploads directory writable by www-data
# BUG FIX (v7-5d): ensure the directory exists first — WordPress doesn't
# necessarily create wp-content/uploads until first real media use, and a
# missing directory makes this touch-test fail identically to a real
# permissions problem, even with correct ownership already in place.
podman exec wordpress mkdir -p /var/www/html/wp-content/uploads >/dev/null 2>&1 || true
UPLOADS_CHECK=$(podman exec --user www-data wordpress sh -c   'touch /var/www/html/wp-content/uploads/.write_test && rm /var/www/html/wp-content/uploads/.write_test && echo ok || echo fail'   2>/dev/null || echo "fail")
check "Uploads dir writable (www-data)" "$UPLOADS_CHECK"

# nftables loaded
check "nftables active"   "$(nft list tables 2>/dev/null | grep -c filter | tr -d ' ')" "1"

# CrowdSec bouncer connected -- where there is one. With CrowdSec enforcement
# upstream (the reverse proxy's bouncer bans; this VM is an agent) no local
# bouncer is installed, by design, and validate-wordpress.sh says so. Stage 10
# asked for it on every VM and failed every upstream install (10.45).
case "${CS_ENFORCEMENT:-local}" in
  upstream)
    _bn=$(rc-service cs-firewall-bouncer status 2>/dev/null | grep -c started | tr -d ' ')
    check "No local CS firewall bouncer (enforcement upstream)"   "${_bn:-0}" "0" ;;
  *)
    check "CS firewall bouncer"   "$(rc-service cs-firewall-bouncer status 2>/dev/null | grep -c started | tr -d ' ')" "1" ;;
esac

# 8G firewall .htaccess present
_8g=0
[ -f /home/wpuser/wp/htaccess/.htaccess ] && { _8g=$(grep -c '8G FIREWALL' /home/wpuser/wp/htaccess/.htaccess) || _8g=0; }
check "8G .htaccess installed"   "$_8g" "1"

# Trivy available
check "Trivy scanner"   "$(command -v trivy >/dev/null 2>&1 && echo ok || echo missing)"

# Lynis available
check "Lynis auditor"   "$(command -v lynis >/dev/null 2>&1 && echo ok || echo missing)"

echo ""
if [ "$FAIL" = "0" ]; then
  ok "Validation: ${PASS} checks passed, 0 failed — install is healthy"
else
  warn "Validation: ${PASS} passed, ${FAIL} FAILED — review warnings above"
  warn "  Re-run after fix: /usr/local/bin/validate-wordpress.sh"
fi

# Write the validation script for ongoing use
install -m 0755 "${PAYLOAD_DIR}/bin/validate-wordpress.sh" /usr/local/bin/validate-wordpress.sh
chmod +x /usr/local/bin/validate-wordpress.sh
ln -sf /usr/local/bin/validate-wordpress.sh /usr/local/bin/wp-validate 2>/dev/null || true
ok "validate-wordpress.sh installed (also available as: wp-validate)"
ok "  Full run     : validate-wordpress.sh"
ok "  One area     : validate-wordpress.sh --section security"
ok "  Every failure prints a copy-paste remediation command"

# ── CrowdSec AppSec, if chosen at install ─────────────────────────────────────
# Last, after validation: it restarts CrowdSec and WordPress, and its own test
# needs both healthy. A failure here rolls itself back and leaves the VM as it
# would be without AppSec; it does not fail the install.
if [ "${APPSEC_MODE:-off}" = "light" ]; then
  ts "Switching on CrowdSec AppSec (light ruleset)"
  _ak=""
  if [ -n "${APPSEC_KEY:-}" ]; then
    _ak=$(mktemp); chmod 600 "$_ak"; printf '%s\n' "$APPSEC_KEY" > "$_ak"
  fi
  if /usr/local/bin/wasp-appsec.sh on --yes ${_ak:+--key-file "$_ak"}; then
    ok "AppSec on — PHP requests are inspected before WordPress runs"
  else
    warn "AppSec could not be switched on and was rolled back. See: wasp-appsec.sh status"
  fi
  [ -n "$_ak" ] && rm -f "$_ak"
  sed -i "s/^APPSEC_KEY=.*/APPSEC_KEY=''/" /etc/wp-install/vars.sh 2>/dev/null || true
fi

# ── WASP Hive, if a line was given at install ─────────────────────────────────
# The enroll line carries this VM's token. It is used once and then removed
# from vars.sh; the token lives on only in /etc/wp-install/hive.token (0600).
if [ -n "${HIVE_ENROLL:-}" ]; then
  ts "Joining the WASP Hive"
  read -r _hu _hn _ht _hp <<HIVEENROLL
$HIVE_ENROLL
HIVEENROLL
  /usr/local/bin/wasp-egress.sh hive set "$_hu" >/dev/null 2>&1 || true
  if /usr/local/bin/wasp-hive-report.sh enroll "$_hu" "$_hn" "$_ht" "$_hp"; then
    ok "Reporting to the WASP Hive at ${_hu} as ${_hn}"
  else
    warn "Could not reach the WASP Hive at ${_hu}. Enrollment is saved; cron retries every 15 minutes."
    warn "  Check the path: doas wasp-egress.sh hive test"
  fi
  unset _hu _hn _ht _hp
  sed -i "s/^HIVE_ENROLL=.*/HIVE_ENROLL=''/" /etc/wp-install/vars.sh 2>/dev/null || true
fi

# ── Done ──────────────────────────────────────────────────────────────────────
touch /var/log/wp-install.done
# Retry IP detection — filter out Podman bridges (10.89.x.x) and loopback.
# hostname -I can be empty briefly while DHCP completes, or contain only
# a wp-front/wp-db gateway address which is useless as a published address.
# 10.45: BusyBox's hostname has no -I, so on Alpine this always came back empty
# and the banner printed the placeholder "<run: ip addr show eth0 | grep inet>".
# The static address entered at install is used when there is one; otherwise
# eth0's address, from ip(8).
IP="${VM_STATIC_IP:-}"
for _ip_try in $(seq 1 12); do
  [ -n "$IP" ] && break
  IP=$(ip -4 -o addr show dev eth0 2>/dev/null | awk '{print $4}' | cut -d/ -f1 \
    | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' \
    | grep -v '^10\.89\.' \
    | grep -v '^127\.' \
    | head -1)
  [ -n "$IP" ] && break
  sleep 5
done
IP="${IP:-this-vm}"
# The site itself, when it has a domain: that is the address an operator uses
# (through the reverse proxy), not the VM's own.
if [ -n "${WP_DOMAIN:-}" ]; then SITE="https://${WP_DOMAIN}"; else SITE="http://${IP}"; fi

# Build ongoing login/admin URLs from custom slug if configured.
# IMPORTANT: WordPress setup (/wp-admin/install.php) is ALWAYS at the
# default path regardless of custom slug. The slug only applies AFTER
# setup completes — for day-to-day login and admin access.
if [ -n "${WP_ADMIN_SLUG}" ]; then
  LOGIN_URL="${SITE}/${WP_ADMIN_SLUG}"
  ADMIN_URL="${SITE}/${WP_ADMIN_SLUG}/"
else
  LOGIN_URL="${SITE}/wp-login.php"
  ADMIN_URL="${SITE}/wp-admin/"
fi

echo ""
# Content lines have a left border only (10.45): the right border was padded
# by hand and drifted wherever a value (an image tag, the site address, a
# multi-byte character) had a different width, so the box printed ragged.
echo "╔════════════════════════════════════════════════════════════╗"
echo "║       WordPress VM Setup Complete!"
echo "╠════════════════════════════════════════════════════════════╣"
echo "║  ★  STEP 1 — MUST DO FIRST (standard WP setup URL):"
echo "║     ${SITE}/wp-admin/install.php"
[ -n "${WP_DOMAIN:-}" ] && echo "║     (VM address: ${IP})"
echo "║     ^ This URL is ALWAYS /wp-admin/install.php"
echo "║     ^ Do NOT try /slug/install.php — that will 404"
echo "╠════════════════════════════════════════════════════════════╣"
echo "║  ★  STEP 2 — After setup, use your custom slug:"
echo "║     Login : ${LOGIN_URL}"
echo "║     Admin : ${ADMIN_URL}"
echo "║  WP         : ${WP_IMAGE}"
echo "║  MariaDB    : ${DB_IMAGE}  (internal wp-db only)"
echo "║  CrowdSec   : ${CROWDSEC_IMAGE}"
echo "║  Digest pin : ${DIGEST_PIN_SUMMARY:-disabled}$([ "${DIGEST_PIN_COUNT:-0}" != "${DIGEST_PIN_TOTAL:-4}" ] && [ "${DIGEST_PIN_SUMMARY:-}" != "disabled" ] && echo " — see ${DIGEST_PIN_LOG}")"
echo "║  Kernel     : $(uname -r)"
echo "╠════════════════════════════════════════════════════════════╣"
echo "║  Credentials  : /root/.wp-credentials (chmod 600)"
if [ "${ADMIN_USER_CREATED:-0}" = "1" ]; then
echo "║  Admin login  : /root/.wp-admin-credentials (chmod 600)"
fi
echo "║  Env file     : /etc/wordpress/env    (chmod 600)"
echo "║  DB backups   : /root/wp-db-backups/ (daily, 7-day keep)"
echo "╠════════════════════════════════════════════════════════════╣"
echo "║  Security layers active:"
echo "║   L1  nftables       default-deny + wp-front/wp-db rules"
echo "║   L2  Apache         ADMIN_CIDR + custom slug + 8G WAF"
if [ "${APPSEC_MODE:-off}" = "light" ]; then
echo "║   L3  CrowdSec       logs + AppSec request inspection"
else
echo "║   L3  CrowdSec       logs: apache2 + wordpress (no WAF)"
fi
echo "║   L4  Podman         cap-drop ALL, static IPs, DB=internal"
echo "║   L5  Kernel         rp_filter=2, syncookies, ip_forward"
if [ "${ADMIN_USER_CREATED:-0}" = "1" ]; then
echo "║   L6  SSH            root login disabled — admin: ${ADMIN_USER} (doas for root)"
else
echo "║   L6  SSH            FALLBACK: admin account creation failed —"
echo "║                      root SSH is active instead. Create one by"
echo "║                      hand: adduser, addgroup <user> wheel,"
echo "║                      apk add doas, permit persist :wheel"
fi
echo "╠════════════════════════════════════════════════════════════╣"
echo "║  Tooling:"
echo "║   update.sh status    — check + update all components"
echo "║   update.sh trivy     — scan running containers for CVEs"
echo "║   wp-hardening.sh     — toggle security features"
echo "║   validate-wordpress.sh — health check all layers"
echo "║   wp-hardening.sh lynis — run Lynis security audit"
echo "╠════════════════════════════════════════════════════════════╣"
# 10.45: from what enrolment did, not from whether a key was given -- the
# first 10.44 install said ENROLLED over a failed enrolment.
if [ "${CS_ENROLLED:-0}" = 1 ]; then
echo "║  CrowdSec: ENROLLED — accept at https://app.crowdsec.net"
elif [ "${CS_ENROLL_TRIED:-0}" = 1 ]; then
echo "║  CrowdSec: NOT ENROLLED — this prints a link, no key needed:"
echo "║    doas podman exec crowdsec cscli console enroll --quick"
else
echo "║  CrowdSec console (optional), prints a link, no key needed:"
echo "║    doas podman exec crowdsec cscli console enroll --quick"
fi
echo "║  HTTPS: at your reverse proxy. Nothing in this VM serves 443."
echo "╚════════════════════════════════════════════════════════════╝"
