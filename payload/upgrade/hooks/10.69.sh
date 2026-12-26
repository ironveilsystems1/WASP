#!/bin/sh
# step: put back the mask over the image's own proxy list, where turning the request filter on had lost it
#
# 10.69. On a VM built before 10.6 the mask is a line of its own in
# wp-run-extra.env, and wasp-appsec.sh rewrote that line. Apache then took
# X-Forwarded-For from any private address again. An already-correct VM is
# reported and left alone.
BIN="${WASP_HOOK_BIN:-${WASP_ROOT:-}/usr/local/bin}"   # WASP_HOOK_BIN: tests only
[ -x "${BIN}/wp-hardening.sh" ] || { echo "wp-hardening.sh not installed; skipped"; exit 0; }
if "${BIN}/wp-hardening.sh" remoteip-fix --check >/dev/null 2>&1; then
  echo "already correct; nothing to do"
  exit 0
fi
"${BIN}/wp-hardening.sh" remoteip-fix
