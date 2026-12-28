#!/bin/sh
# step: firewall: the Proxmox management ports are always closed to this VM, and mail leaves only to the relay
#
# 10.77. Two rules in /etc/nftables.nft did less than they said:
#  1. "limit rate 5/minute drop" on the management ports dropped five packets a
#     minute and let the rest through to the next rule.
#  2. On a VM built without a relay, or when its name did not resolve, mail was
#     allowed to any host.
# The file is changed, checked with nft -c, and loaded. The previous one is kept
# beside it, and put back if anything is wrong.
R="${WASP_ROOT:-}"
F="${WASP_NFT_FILE:-${R}/etc/nftables.nft}"; B="${F}.pre-10.77"
[ -f "$F" ] || { echo "no /etc/nftables.nft on this VM; firewall not changed"; exit 0; }
_hard=${WASP_HARDENING:-${R}/usr/local/bin/wp-hardening.sh}
_can=0; { [ -z "$R" ] || [ -n "${WASP_NFT_LIVE:-}" ]; } && command -v nft >/dev/null 2>&1 && _can=1
T=$(mktemp) || exit 0; trap 'rm -f "$T"' EXIT

awk '
  /tcp dport \{ 8006, 8007, 3128, 5900-5999 \} counter log prefix "nft-drop-pve-mgmt " level warn limit rate 5\/minute drop$/ {
    match($0, /^[ \t]*/); in_ = substr($0, 1, RLENGTH)
    m = "ip daddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 } ip daddr != { 10.89.10.0/24, 10.89.20.0/24 } tcp dport { 8006, 8007, 3128, 5900-5999 }"
    print in_ m " limit rate 5/minute log prefix \"nft-drop-pve-mgmt \" level warn"
    print in_ m " counter drop"; next
  } { print }' "$F" > "$T"
[ -s "$T" ] || { echo "/etc/nftables.nft could not be read; firewall not changed"; exit 0; }

_open='ip saddr 10.89.10.0/24 tcp dport { 25, 465, 587 } ct state new limit rate [^"]* accept$'
_mail=ok
if grep -q "$_open" "$T"; then
  _relay=$(sed -n "s/^SMTP_HOST=//p" "${WASP_VARS:-${R}/etc/wp-install/vars.sh}" 2>/dev/null | tr -d "\"'" | head -1)
  [ -s "${WASP_CLIENT_MAIL:-${R}/home/wpuser/wp/secrets/client-mail.ini}" ] && _relay="${_relay:-client}"
  _used=0
  [ "$_can" = 1 ] && _used=$(nft list chain inet filter forward 2>/dev/null | grep -v 'ip daddr' | grep 'tcp dport { 25, 465, 587 }' | grep 'accept$' | sed -n 's/.*counter packets \([0-9]*\) .*/\1/p' | head -1)
  if [ -n "$_relay" ]; then _mail=repin
  elif [ "${_used:-0}" -gt 0 ]; then _mail=used
  else
    sed -i "/$(printf '%s' "$_open" | sed 's/[/]/\\&/g')/s/ip saddr 10.89.10.0\/24 tcp/ip saddr 10.89.10.0\/24 ip daddr { 0.0.0.0 } tcp/" "$T"; _mail=closed
  fi
fi

if cmp -s "$T" "$F"; then [ "$_mail" = ok ] && echo "the firewall rules are already right"
else
  cp -p "$F" "$B" && cat "$T" > "$F" || { echo "could not write /etc/nftables.nft; firewall not changed"; exit 1; }
  if [ "$_can" = 1 ]; then
    if ! nft -c -f "$F" >/dev/null 2>&1 || ! nft -f "$F" 2>/dev/null; then
      cat "$B" > "$F"; nft -f "$F" 2>/dev/null
      echo "the changed firewall file did not load; the previous one is back"; exit 1
    fi
  fi
  grep -q 'ip daddr != { 10.89.10.0/24, 10.89.20.0/24 } tcp dport { 8006' "$F" \
    && echo "the Proxmox management ports are always closed to this VM now (previous file: $(basename "$B"))"
fi
case "$_mail" in
  closed) echo "no mail relay is set up, so no mail leaves this VM. After wp-mail.sh setup it does, to that relay" ;;
  used)   echo "NOTE: mail leaves this VM to any host, and something uses that (a mail plugin of its own?). Not closed."
          echo "  Set the relay with doas wp-mail.sh setup, and the firewall is closed to all others" ;;
  repin)  if "$_hard" smtp-repin >/dev/null 2>&1; then echo "mail leaves this VM only to its relay now"
          else echo "NOTE: mail leaves this VM to any host: the relay's address could not be found just now."
               echo "  Close it with:  doas wp-hardening.sh smtp-repin"; fi ;;
esac
exit 0
