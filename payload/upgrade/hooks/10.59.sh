#!/bin/sh
# step: close the paths to four flaws of autumn 2026: two in the kernel's network code, one in its TLS, one in WordPress's updater
#
# Run by wasp-upgrade.sh, once, when a VM passes 10.59. The firewall file, the
# Apache rules and the kernel settings were written at build time and an upgrade
# does not replace them, so the same lines new VMs get are added here:
#   * a firewall chain ahead of everything that drops IPv4 TCP with IP options
#     (CVE-2026-98432) and IPv6 fragments (CVE-2026-139281). Loaded at once:
#     adding a chain disturbs no rule and no connection;
#   * the kernel's TLS module is not loaded again (CVE-2026-145930), and
#     multipath TCP is off;
#   * wp-content/upgrade is closed to browsers (CVE-2026-119977).
# None of it replaces the fixed kernel: doas wasp-host-scan.sh says if a restart
# is due. Safe to repeat; each file changed keeps a copy beside it.
R="${WASP_ROOT:-}"; rc=0; n=0
F="${WASP_NFT_FILE:-${R}/etc/nftables.nft}"
CHAIN='    chain early {
        type filter hook prerouting priority -450; policy accept;
        ip protocol tcp ip hdrlength > 5 counter drop comment "wasp-cve-2026-98432"
        meta nfproto ipv6 exthdr frag exists counter drop comment "wasp-cve-2026-139281"
    }'
if [ ! -f "$F" ]; then echo "no /etc/nftables.nft on this VM; firewall not changed"
elif grep -q 'wasp-cve-2026-98432' "$F"; then :
elif ! grep -q '^table inet filter {$' "$F"; then echo "no 'table inet filter {' in /etc/nftables.nft: add the chain by hand (CHANGELOG 10.59)"; rc=1
else
  cp -p "$F" "$F.pre-10.59" || exit 1
  _t=$(mktemp "$F.XXXXXX") || exit 1
  C="$CHAIN" awk '{ print } $0 == "table inet filter {" && !d { print "    # 10.59: packets no visitor sends, dropped before the kernel handles them."; print ENVIRON["C"]; d = 1 }' "$F" > "$_t"
  cat "$_t" > "$F"; rm -f "$_t"
  if [ -z "$R" ] && ! nft -c -f "$F" >/dev/null 2>&1; then
    cat "$F.pre-10.59" > "$F"; echo "the edited firewall file did not pass nft -c; the previous one is back"; rc=1
  else
    n=$((n + 1)); echo "the firewall drops the packets CVE-2026-98432 and CVE-2026-139281 need"
    if [ -z "$R" ]; then
      printf 'table inet filter {\n%s\n}\n' "$CHAIN" | nft -f - || { echo "  saved, but not loaded now: it applies at the next restart"; rc=1; }
    fi
  fi
fi

M="$R/etc/modprobe.d/wasp-unused.conf"
if [ ! -f "$M" ]; then
  mkdir -p "$R/etc/modprobe.d"
  printf '# Kernel TLS: unused here, and CVE-2026-145930 needs it loaded.\nblacklist tls\ninstall tls /bin/false\n' > "$M" && n=$((n + 1))
  echo "kernel TLS will not load"
fi
if [ -e "${R}/proc/sys/net/mptcp/enabled" ] && [ ! -f "$R/etc/sysctl.d/98-wasp-mptcp.conf" ]; then
  mkdir -p "$R/etc/sysctl.d"
  printf '# Multipath TCP: unused here, and the published way to use CVE-2026-98432.\nnet.mptcp.enabled=0\n' > "$R/etc/sysctl.d/98-wasp-mptcp.conf" && n=$((n + 1))
  [ -n "$R" ] || sysctl -p /etc/sysctl.d/98-wasp-mptcp.conf >/dev/null 2>&1
  echo "multipath TCP is off"
fi

A="$R/home/wpuser/wp/apache-conf/wp-security.conf"
if [ -f "$A" ] && ! grep -q 'wp-content/(upgrade' "$A"; then
  cp -p "$A" "$A.pre-10.59" || exit 1
  printf '\n# 10.59: updates are unpacked here, and nothing in it is for a browser (CVE-2026-119977).\n<DirectoryMatch "^/var/www/html/wp-content/(upgrade|upgrade-temp-backup)(/|$)">\n    Require all denied\n</DirectoryMatch>\n' >> "$A"
  if [ -n "$R" ]; then n=$((n + 1)); echo "wp-content/upgrade is closed to browsers"
  elif podman exec wordpress apache2ctl -t >/dev/null 2>&1; then
    podman exec wordpress apache2ctl graceful >/dev/null 2>&1 || true
    n=$((n + 1)); echo "wp-content/upgrade is closed to browsers"
  else
    cat "$A.pre-10.59" > "$A"; echo "Apache did not accept the new rule; the previous file is back"; rc=1
  fi
fi
V="$R/etc/wp-install/vars.sh"
if [ "$n" -gt 0 ] && grep -qE "^PROXY_IP=.?[0-9]" "$V" 2>/dev/null; then
  echo "NOTE: if you pasted WASP's settings into Nginx Proxy Manager or NPMplus, print them"
  echo "  again and replace them: doas wp-hardening.sh nginx-snippet. The old ones removed"
  echo "  security headers from the site's pages on NPM, and could block wp-admin."
fi
[ "$n" -gt 0 ] || [ "$rc" != 0 ] || echo "nothing to change"
exit "$rc"
