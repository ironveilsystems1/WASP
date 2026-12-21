#!/bin/sh
# step: post-quantum SSH: put ML-KEM first in sshd's key exchange
#
# 10.50. The installer pinned sshd's KexAlgorithms to sntrup761x25519 and
# curve25519. mlkem768x25519-sha256, the post-quantum hybrid NIST standardised
# and OpenSSH 10's own default, was not in the list, so a current client fell
# back to the older hybrid. This step puts it first and keeps the rest of the
# line as this VM has it.
#
#   - only the KexAlgorithms line changes; a VM without one already uses
#     OpenSSH's defaults (ML-KEM first) and is left alone
#   - the new file is checked with sshd -t before it replaces the old one; an
#     OpenSSH too old for ML-KEM fails that check and keeps its file
#   - the previous file is kept as sshd_config.pre-10.50
#   - sshd is reloaded (SIGHUP: open sessions stay), only after the check
# Run again, it finds ML-KEM there and changes nothing.
R="${WASP_ROOT:-}"
CFG="${R}/etc/ssh/sshd_config"
KEX="mlkem768x25519-sha256"

[ -f "$CFG" ] || { echo "no sshd_config here; skipped"; exit 0; }
_line=$(grep -m1 '^[[:space:]]*KexAlgorithms[[:space:]]' "$CFG")
if [ -z "$_line" ]; then
  echo "sshd uses OpenSSH's default key exchange (ML-KEM first where supported); nothing to change"
  exit 0
fi
case ",$(printf '%s' "$_line" | awk '{print $2}')," in
  *",${KEX},"*) echo "sshd key exchange already offers ${KEX}"; exit 0 ;;
esac

_tmp="${CFG}.10.50.$$"
awk -v k="$KEX" '
  !done && /^[[:space:]]*KexAlgorithms[[:space:]]/ { print "KexAlgorithms " k "," $2; done = 1; next }
  { print }' "$CFG" > "$_tmp" || { rm -f "$_tmp"; echo "could not write ${_tmp}; sshd_config left as it is"; exit 0; }
chmod 600 "$_tmp"

if ! sshd -t -f "$_tmp" >/dev/null 2>&1; then
  rm -f "$_tmp"
  echo "this VM's OpenSSH did not accept ${KEX} (sshd -t); sshd_config left as it is"
  exit 0
fi
cp -p "$CFG" "${CFG}.pre-10.50" && mv "$_tmp" "$CFG" || { rm -f "$_tmp"; echo "could not replace sshd_config; left as it is"; exit 0; }
echo "sshd key exchange: ${KEX} first (post-quantum); previous file kept as sshd_config.pre-10.50"
if [ -z "$R" ]; then
  if rc-service sshd reload >/dev/null 2>&1; then echo "sshd reloaded; open sessions are unaffected"
  else echo "reload sshd to use it:  doas rc-service sshd reload"; fi
fi
exit 0
