#!/bin/sh
# step: firewall reloads replace WASP's own table only, not Podman's or CrowdSec's
#
# /etc/nftables.nft began with 'flush ruleset', which removes every table in
# the kernel: WASP's, and also Podman's (the containers' NAT and forwarding)
# and the CrowdSec bouncer's (its ban set). So every reload of the file
# (wp-hardening.sh web-allow and smtp-repin, or nft -f by hand) wiped them
# until each component re-added its own. 10.42 builds the file to replace
# only WASP's table. This makes the same change to the file this VM already
# has, keeps the previous one beside it, and checks the result with nft -c.
# The rules in the kernel are already right, so nothing is reloaded.
R="${WASP_ROOT:-}"
F="${WASP_NFT_FILE:-${R}/etc/nftables.nft}"   # WASP_NFT_FILE: tests
B="${F}.pre-10.42"

[ -f "$F" ] || { echo "no /etc/nftables.nft on this VM; nothing to change"; exit 0; }
if ! grep -qx 'flush ruleset' "$F"; then
  echo "the firewall file already replaces only its own table; unchanged"
  exit 0
fi
# The table this file defines: 'filter' on a WordPress VM, 'hive' on a Hive.
T=$(sed -n 's/^table inet \([A-Za-z0-9_-]*\) {.*/\1/p' "$F" | head -1)
if [ -z "$T" ]; then
  echo "no 'table inet <name> {' found in /etc/nftables.nft; left as it is (check it by hand)"
  exit 0
fi

cp -p "$F" "$B" || { echo "could not keep a copy of /etc/nftables.nft; left as it is"; exit 0; }
_tmp=$(mktemp "${F}.XXXXXX") || { echo "could not make a scratch file; left as it is"; exit 0; }
awk -v t="$T" '
  $0 == "flush ruleset" {
    print "# Replaces this table only (10.42): flush ruleset also removed Podman'"'"'s and"
    print "# the CrowdSec bouncer'"'"'s tables. In one nft -f this is one transaction."
    print "table inet " t
    print "delete table inet " t
    next
  }
  { print }' "$F" > "$_tmp" || { rm -f "$_tmp"; echo "could not rewrite /etc/nftables.nft; left as it is"; exit 0; }
# Written through the original file, so its owner and mode (0600) stay.
cat "$_tmp" > "$F"; rm -f "$_tmp"

if [ -z "$R" ] && command -v nft >/dev/null 2>&1; then
  if ! nft -c -f "$F" >/dev/null 2>&1; then
    cat "$B" > "$F"
    echo "the edited file did not pass nft -c; the previous one is back, unchanged."
    echo "  Until it is changed, reload with care: a reload also removes Podman's and CrowdSec's rules."
    exit 0
  fi
fi
echo "firewall file: reloads now replace only table inet ${T} (the previous file is ${B#"$R"})"
echo "  Nothing was reloaded; the rules running now are unchanged."
exit 0
