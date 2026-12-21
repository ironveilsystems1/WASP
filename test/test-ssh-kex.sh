#!/usr/bin/env bash
# test-ssh-kex.sh — post-quantum SSH key exchange (10.50)
#
# The installer's sshd_config offers mlkem768x25519-sha256 first, and upgrade
# step 10.50 puts it first on an existing VM, keeping the rest of the line,
# only after sshd -t accepts the new file. A stand-in sshd accepts or refuses
# ML-KEM; where a real sshd is installed, its own check is used as well.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
HOOK="$REPO/payload/upgrade/hooks/10.50.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { echo "  [PASS] $1"; PASS=$((PASS + 1)); }
_f() { echo "  [FAIL] $1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/         /'; FAIL=$((FAIL + 1)); }

grep -q '^KexAlgorithms mlkem768x25519-sha256,' "$REPO/lib/05-ssh-and-network-inject.sh" \
  && _p "new VMs offer ML-KEM first" || _f "lib/05 KexAlgorithms does not start with ML-KEM"
grep -q '^KexAlgorithms .*curve25519-sha256' "$REPO/lib/05-ssh-and-network-inject.sh" \
  && _p "...and keep curve25519 for clients without post-quantum" || _f "lib/05 lost curve25519"

OLDLINE='KexAlgorithms sntrup761x25519-sha512@openssh.com,curve25519-sha256,curve25519-sha256@libssh.org'
_vm() { # dir
  rm -rf "$1"; mkdir -p "$1/etc/ssh" "$1/bin"
  printf 'PermitRootLogin no\n%s\nAllowUsers admin\n' "$OLDLINE" > "$1/etc/ssh/sshd_config"; chmod 600 "$1/etc/ssh/sshd_config"
  printf '#!/bin/sh\n[ -f "%s/old-openssh" ] && grep -q mlkem "$3" && exit 255\nexit 0\n' "$1" > "$1/bin/sshd"; chmod +x "$1/bin/sshd"
}
for SH in /bin/sh "${BUSYBOX:-$(command -v busybox || echo /none)} sh"; do
  L=$(printf '%s' "$SH" | awk '{print ($2=="sh") ? "busybox" : "host"}')
  $SH -c 'exit 0' 2>/dev/null || { _f "$L: shell missing"; continue; }
  V="$T/$L"; _vm "$V"
  out=$(PATH="$V/bin:$PATH" WASP_ROOT="$V" $SH "$HOOK")
  [ "$(grep '^KexAlgorithms' "$V/etc/ssh/sshd_config")" = "KexAlgorithms mlkem768x25519-sha256,${OLDLINE#KexAlgorithms }" ] \
    && [ "$(sed -n 1p "$V/etc/ssh/sshd_config")" = "PermitRootLogin no" ] && [ "$(sed -n 3p "$V/etc/ssh/sshd_config")" = "AllowUsers admin" ] \
    && [ "$(stat -c %a "$V/etc/ssh/sshd_config")" = 600 ] && [ -f "$V/etc/ssh/sshd_config.pre-10.50" ] \
    && _p "$L: ML-KEM put first, the rest of the line and the file kept, 0600, old file kept" || _f "$L: rewrite" "$out $(cat "$V/etc/ssh/sshd_config")"
  cp "$V/etc/ssh/sshd_config" "$V/once"
  out=$(PATH="$V/bin:$PATH" WASP_ROOT="$V" $SH "$HOOK")
  cmp -s "$V/once" "$V/etc/ssh/sshd_config" && printf '%s' "$out" | grep -q 'already offers' \
    && _p "$L: run again, nothing changes" || _f "$L: twice" "$out"
  _vm "$V"; touch "$V/old-openssh"; cp "$V/etc/ssh/sshd_config" "$V/before"
  out=$(PATH="$V/bin:$PATH" WASP_ROOT="$V" $SH "$HOOK")
  cmp -s "$V/before" "$V/etc/ssh/sshd_config" && [ ! -f "$V/etc/ssh/sshd_config.pre-10.50" ] && ! ls "$V/etc/ssh/" | grep -q '10.50\.' \
    && printf '%s' "$out" | grep -q 'left as it is' \
    && _p "$L: an OpenSSH that refuses ML-KEM keeps its file untouched" || _f "$L: old openssh" "$out"
  _vm "$V"; sed -i '/^KexAlgorithms/d' "$V/etc/ssh/sshd_config"; cp "$V/etc/ssh/sshd_config" "$V/before"
  out=$(PATH="$V/bin:$PATH" WASP_ROOT="$V" $SH "$HOOK")
  cmp -s "$V/before" "$V/etc/ssh/sshd_config" && _p "$L: no KexAlgorithms line (OpenSSH's defaults): left alone" || _f "$L: no line" "$out"
done
# A real sshd, where there is one: its own check decides.
if [ -x /usr/sbin/sshd ]; then
  V="$T/real"; _vm "$V"; rm -f "$V/bin/sshd"; ln -s /usr/sbin/sshd "$V/bin/sshd"
  printf 'KexAlgorithms mlkem768x25519-sha256,curve25519-sha256\n' > "$T/k"
  if /usr/sbin/sshd -t -f "$T/k" >/dev/null 2>&1; then want=mlkem; else want=unchanged; fi
  cp "$V/etc/ssh/sshd_config" "$V/before"
  PATH="$V/bin:$PATH" WASP_ROOT="$V" sh "$HOOK" >/dev/null
  if [ "$want" = unchanged ]; then
    cmp -s "$V/before" "$V/etc/ssh/sshd_config" && _p "real sshd ($(/usr/sbin/sshd -V 2>&1 | head -1 | cut -d, -f1)) refuses the file: left as it is" || _f "real sshd: changed a file it refused"
  else
    grep -q '^KexAlgorithms mlkem768x25519-sha256,' "$V/etc/ssh/sshd_config" && _p "real sshd accepts ML-KEM: rewritten" || _f "real sshd: not rewritten"
  fi
fi
echo ""
echo "  ssh kex: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
