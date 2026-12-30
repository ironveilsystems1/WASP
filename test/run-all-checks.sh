#!/usr/bin/env bash
# Runs every static check in this directory plus the syntax sweeps.
# Each of these exists because a specific bug reached a real deployment and
# `bash -n` / `sh -n` passed it. They are necessary, not sufficient -- a clean
# run here is not evidence the installer works, only that these particular
# failure modes are absent. Validate on real hardware.
set -u
cd "$(dirname "$0")/.." || exit 2
rc=0; BAD=""
# Every step that fails is named again at the end: a check that printed its
# reason 2,600 lines earlier kept CI red for five releases (10.56).
_bad() { rc=1; BAD="${BAD}  $1
"; }
echo "── static checks ─────────────────────────────────────────"
for c in test/check-*.py; do python3 "$c" || _bad "$c"; done
echo ""
echo "── syntax sweeps ─────────────────────────────────────────"
mapfile -t files < <(find . -type f -exec sh -c 'head -1 "$1" 2>/dev/null | grep -qE "^#!.*sh" && echo "$1"' _ {} \;)
f=0; for x in "${files[@]}"; do bash -n "$x" 2>/dev/null || { echo "  bash -n FAIL: $x"; f=1; _bad "syntax (bash -n): $x"; }; done
[ $f = 0 ] && echo "  bash -n: all ${#files[@]} files OK"
f=0; for x in "${files[@]}"; do case "$x" in ./payload/*) sh -n "$x" 2>/dev/null || { echo "  sh -n FAIL: $x"; f=1; _bad "syntax (sh -n): $x"; };; esac; done
[ $f = 0 ] && echo "  sh -n (payload/, POSIX): all OK"

# PHP mu-plugin checks, only when php is available. A syntax error in an
# mu-plugin is a site-wide fatal that cannot be cleared from wp-admin, and the
# MFA enforcement logic locks admins out if its grace maths is wrong -- so both
# are worth catching here when the toolchain allows.
if command -v php >/dev/null 2>&1; then
  echo ""
  echo "── php checks ────────────────────────────────────────────"
  pf=0
  for m in payload/mu-plugins/*.php; do
    sed -e 's/WPVM_SLUG_PLACEHOLDER/testslug/' \
        -e 's/WPVM_MFA_ENFORCE_PLACEHOLDER/1/' \
        -e 's/WPVM_MFA_GRACE_PLACEHOLDER/7/' "$m" > /tmp/.mulint.$$ 2>/dev/null
    php -l /tmp/.mulint.$$ >/dev/null 2>&1 || { echo "  php -l FAIL: $m"; pf=1; _bad "syntax (php -l): $m"; }
  done
  rm -f /tmp/.mulint.$$
  [ $pf = 0 ] && echo "  php -l: all mu-plugins OK"
  # 10.47: every shipped PHP file and every PHP test with all error levels on.
  # php -l above passes a file that is deprecated but still parses.
  bash test/test-php-compat.sh || _bad "test/test-php-compat.sh"
  if [ -f test/test-mfa-enforcement.php ]; then
    php test/test-mfa-enforcement.php || _bad "test/test-mfa-enforcement.php"
  fi
  if [ -f test/test-login-guard.php ]; then
    php test/test-login-guard.php 2>/dev/null | grep -v '^\[wpvm-login\]' || true
    php test/test-login-guard.php >/dev/null 2>&1 || _bad "test/test-login-guard.php"
  else
    echo "  test-login-guard.php MISSING"; rc=1
  fi
  if [ -f test/test-csp-report.php ]; then
    php test/test-csp-report.php || _bad "test/test-csp-report.php"
  else
    echo "  test-csp-report.php MISSING"; rc=1
  fi
  if [ -f test/test-siem-events.php ]; then
    php test/test-siem-events.php || _bad "test/test-siem-events.php"
  else
    echo "  test-siem-events.php MISSING"; rc=1
  fi
  if [ -f test/test-wpress-reader.php ]; then
    php test/test-wpress-reader.php || _bad "test/test-wpress-reader.php"
  else
    echo "  test-wpress-reader.php MISSING"; rc=1
  fi
  if [ -f test/test-wpress-import.sh ]; then
    bash test/test-wpress-import.sh || _bad "test/test-wpress-import.sh"
  else
    echo "  test-wpress-import.sh MISSING"; rc=1
  fi
else
  echo ""
  echo "── php checks ────────────────────────────────────────────"
  echo "  SKIPPED — php not installed. The mu-plugin lint, the MFA harness"
  echo "  and both .wpress suites did not run. A syntax error in an mu-plugin is a site-wide"
  echo "  fatal that cannot be cleared from wp-admin, so do not read a clean"
  echo "  run here as covering them."
fi

# ── Shell test harnesses ─────────────────────────────────────────────────────
# OUTSIDE the php block, which is where test-fail-closed.sh used to live.
# It is a bash script with no PHP dependency, and nesting it there meant that
# on any host without php the 57 negative tests were silently not run while the
# suite still printed ALL CHECKS PASSED. That is the exact failure this file
# exists to catch, in this file: a control present, correct, and not running.
echo ""
echo "── shell test harnesses ──────────────────────────────────"
if [ -f test/test-fail-closed.sh ]; then
  bash test/test-fail-closed.sh || _bad "test/test-fail-closed.sh"
else
  echo "  test-fail-closed.sh MISSING — the negative tests are gone"; rc=1
fi
if [ -f test/test-topology.sh ]; then
  bash test/test-topology.sh || _bad "test/test-topology.sh"
else
  echo "  test-topology.sh MISSING"; rc=1
fi
# The WASP Hive's server tests (test-hive.py, test-linkcheck.py) moved to the
# WASP-Hive repository with the Hive (10.51). test-hive-report.sh, below, runs
# this repository's reporter against that server when WASP_TEST_HIVE names a
# WASP-Hive checkout, and says SKIPPED otherwise.
python3 tools/screens.py --check || _bad "tools/screens.py --check: the pictures of the menu are out of date"
if [ -f test/test-menu-guided.py ]; then
  python3 test/test-menu-guided.py || _bad "test/test-menu-guided.py"
else
  echo "  test-menu-guided.py MISSING"; rc=1
fi
for _t in test-vuln-scan.sh test-import-source.sh test-import-findings.sh test-egress-temporary.sh test-egress-reconcile.sh test-threats.sh test-notify.sh test-hive-report.sh test-library.sh test-appsec.sh test-updraft-import.sh test-import-separate-db.sh test-remoteip-fix.sh test-embeds.sh test-headers.sh test-outside.sh test-8g-rules.sh test-smtp-config.sh test-malware-scan.sh test-known-good.sh test-core-version.sh test-malware-accept.sh test-tls-check.sh test-offsite-hypervisor.sh test-boot-wait.sh test-alerts.sh test-verify-integrity.sh test-links.sh test-link-destinations.sh test-triage-core.sh test-trivy-refresh.sh test-downloads-tool.sh test-site-tool.sh test-seo-tool.sh test-firewall-reload.sh test-review-1076.sh test-squid-image.sh test-code-lock.sh test-attack-map.sh test-pve-firewall-try.sh test-wp-run.sh test-field-fixes.sh test-proxmox-backup.sh test-logo.sh test-php-floor.sh test-trivy-gate.sh test-os-upgrade.sh test-pve-notes.sh test-ssh-kex.sh test-short-names.sh test-import-critical-paths.sh test-outside-check.sh test-one-profile.sh test-host-scan.sh test-kernel-flaws.sh test-nginx-snippet.sh test-age-key.sh test-temp-access.sh test-installer-host.sh test-schema1.sh test-alpine-image.sh test-update-wp-e2e.sh test-links-wordpress.sh test-mail-wordpress.sh test-users-wordpress.sh test-downloads-wordpress.sh test-site-wordpress.sh test-starter-wordpress.sh test-zap.sh test-transfer-wordpress.sh test-candidate-view.sh test-candidate-isolated.sh test-staging.sh test-seo-wordpress.sh test-upgrade.sh test-upgrade-from-old.sh test-siem-events.sh test-busybox-run.sh; do
  if [ -f "test/${_t}" ]; then
    bash "test/${_t}" || _bad "test/${_t}"
  else
    echo "  ${_t} MISSING"; rc=1
  fi
done
echo ""
if [ $rc = 0 ]; then echo "ALL CHECKS PASSED"; else echo "CHECKS FAILED"; printf '%s' "$BAD"; fi
exit $rc
