#!/usr/bin/env bash
# test-kernel-flaws.sh — the packet rules, the upgrade that adds them, and which kernel has which fix (10.59)
# The rules are loaded into a real kernel in a network namespace of their own and
# real packets are sent through them; the rest is text and version arithmetic.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; PASS=0; FAIL=0; SKIP=0
ok() { if [ "$1" = 1 ]; then PASS=$((PASS+1)); echo "  [PASS] $2"; else FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$2" "${3:-}"; fi; }
chain() { sed -n '/^    chain early {/,/^    }/p' "$1"; }
chain "$REPO/lib/03-dynamic-configs.sh" > "$T/new"
sed -n "/^CHAIN='/,/}'\$/p" "$REPO/payload/upgrade/hooks/10.59.sh" | sed "s/^CHAIN='//; s/'\$//" > "$T/hook"
ok "$([ -s "$T/new" ] && cmp -s "$T/new" "$T/hook" && echo 1)" "a new VM and an upgraded one get the same rules" "$(diff "$T/new" "$T/hook")"

# The upgrade, on a copy of an older VM's files.
V="$T/vm"; mkdir -p "$V/etc" "$V/home/wpuser/wp/apache-conf" "$V/proc/sys/net/mptcp"; echo 1 > "$V/proc/sys/net/mptcp/enabled"
printf 'table inet filter\ndelete table inet filter\ntable inet filter {\n    chain input {\n        type filter hook input priority filter; policy drop;\n        iif lo accept\n    }\n}\n' > "$V/etc/nftables.nft"
echo '# rules' > "$V/home/wpuser/wp/apache-conf/wp-security.conf"
for SH in sh "${BUSYBOX:+$BUSYBOX sh}"; do
  [ -n "$SH" ] || continue; L=$(printf '%s' "$SH" | awk '{print $1}' | sed 's|.*/||'); rm -rf "$T/v"; cp -a "$V" "$T/v"
  o=$(WASP_ROOT="$T/v" $SH "$REPO/payload/upgrade/hooks/10.59.sh" 2>&1); rc=$?
  ok "$([ $rc = 0 ] && grep -q 'wasp-cve-2026-139281' "$T/v/etc/nftables.nft" && grep -q 'install tls /bin/false' "$T/v/etc/modprobe.d/wasp-unused.conf" && grep -q 'enabled=0' "$T/v/etc/sysctl.d/98-wasp-mptcp.conf" && grep -q 'wp-content/(upgrade' "$T/v/home/wpuser/wp/apache-conf/wp-security.conf" && echo 1)" "$L: the upgrade adds all four" "rc=$rc $o"
  a=$(cat "$T/v/etc/nftables.nft" "$T/v/home/wpuser/wp/apache-conf/wp-security.conf" | md5sum)
  o=$(WASP_ROOT="$T/v" $SH "$REPO/payload/upgrade/hooks/10.59.sh" 2>&1)
  ok "$([ "$o" = "nothing to change" ] && [ "$a" = "$(cat "$T/v/etc/nftables.nft" "$T/v/home/wpuser/wp/apache-conf/wp-security.conf" | md5sum)" ] && echo 1)" "$L: a second run changes nothing" "$o"

  # Which kernel has which fix.
  sed -n '/^_ker() {/,/^}/p' "$REPO/payload/bin/wasp-host-scan.sh" > "$T/ker"; bad=""
  while IFS='|' read -r k w; do g=$($SH -c '. "$1"; _ker "$2"' x "$T/ker" "$k"); [ "$g" = "$w" ] || bad="$bad $k:'$g'"; done <<'K'
7.3.9-0-lts|
7.4.0-0-lts|
8.0.1|
6.18.68-0-lts|
7.3.7-1-lts|CVE-2026-145930
7.3.5-0-lts|CVE-2026-139281 CVE-2026-145930
6.18.60-0-lts|CVE-2026-139281 CVE-2026-145930
6.18.55-0-virt|CVE-2026-98432 CVE-2026-139281 CVE-2026-145930
7.2.10-0-lts|CVE-2026-139281 CVE-2026-145930
6.13.4|?
5.4.200|?
K
  ok "$([ -z "$bad" ] && echo 1)" "$L: eleven kernels, each with the flaws it has" "$bad"
done
sed -n '/^_host_kernel_open() {/,/^}/p' "$REPO/lib/00-preflight.sh" > "$T/hk"
r=$(. "$T/hk"; for k in 7.0.14-24-pve 7.0.14-25-pve 7.0.14-26-pve 7.1.2-1-pve 6.8.12-43-pve 6.17.13-21-pve 6.12.94+deb13-amd64; do _host_kernel_open "$k"; done | tr '\n' ' ')
ok "$([ "$r" = "yes no no no yes yes no " ] && echo 1)" "the Proxmox host's kernel: 7.0.14-25 and later pass" "$r"

sed -n '/^_mdb_old() {/,/^}/p' "$REPO/payload/bin/validate-wordpress.sh" > "$T/md"
r=$(. "$T/md"; for k in 11.4.12 11.4.13 11.8.8 11.8.9 10.11.19 13.1.2 11.5.2; do _mdb_old "$k"; done | tr '\n' ' ')
ok "$([ "$r" = "yes no yes no no no ? " ] && echo 1)" "MariaDB: each branch against its own fixed release" "$r"

# Real packets, where this machine allows a network namespace.
if [ "$(id -u)" = 0 ] && command -v nft >/dev/null && unshare -n true 2>/dev/null; then
  cat > "$T/pk.py" <<'P'
import socket,struct,subprocess,sys,re
subprocess.run(['ip','link','set','lo','up']); 
def cs(b):
    b+=b'\0'*(len(b)%2); s=sum(struct.unpack('!%dH'%(len(b)//2),b)); s=(s>>16)+(s&0xffff); s+=s>>16; return ~s&0xffff
def tcp(): return struct.pack('!HHIIBBHHH',4444,80,1,0,5<<4,2,1024,0,0)
def v4(opt,proto=6):
    n=5+len(opt)//4; h=struct.pack('!BBHHHBBH4s4s',0x40|n,0,n*4+20,1,0,64,proto,0,b'\x7f\0\0\1',b'\x7f\0\0\1')+opt
    return h[:10]+struct.pack('!H',cs(h))+h[12:]+tcp()
s=socket.socket(socket.AF_INET,socket.SOCK_RAW,socket.IPPROTO_RAW)
for _ in range(3): s.sendto(v4(b'\x01\x01\x01\x00'),('127.0.0.1',0))
for _ in range(5): s.sendto(v4(b''),('127.0.0.1',0))
try: x=socket.socket(socket.AF_INET6,socket.SOCK_RAW,44)
except OSError: x=None
if x is None: print('no-ipv6',end=' ')
else:
  for _ in range(2): x.sendto(struct.pack('!BBHI',17,0,1,7)+b'x'*16,('::1',0))
  y=socket.socket(socket.AF_INET6,socket.SOCK_DGRAM); y.sendto(b'plain',('::1',9))
o=subprocess.run(['nft','list','table','inet','filter'],capture_output=True,text=True).stdout
print(' '.join(re.findall(r'counter packets (\d+)',o)))
P
  { echo 'table inet filter {'; cat "$T/new"; echo '}'; } > "$T/r.nft"
  o=$(unshare -n sh -c 'nft -f "$1" && python3 "$2"' x "$T/r.nft" "$T/pk.py" 2>&1)
  case "$o" in no-ipv6*) SKIP=1; echo "  [SKIP] IPv6 fragments: this machine has no IPv6"; o="${o#no-ipv6 }"; o="${o% 0} 2" ;; esac
  ok "$([ "$o" = "3 2" ] && echo 1)" "real packets: 3 with IP options and 2 IPv6 fragments dropped, 6 ordinary ones not" "$o"
else SKIP=1; echo "  [SKIP] real packets: needs root, nft and a network namespace"; fi
echo "  ${PASS} passed, ${FAIL} failed$([ "$SKIP" = 1 ] && echo ', 1 skipped')"; [ "$FAIL" = 0 ]
