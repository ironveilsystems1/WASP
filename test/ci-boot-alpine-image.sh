#!/usr/bin/env bash
# ci-boot-alpine-image.sh — build the disk image install.sh would, and boot it (10.43, 10.44)
#
# CI only: needs root, network to Alpine's mirror and GitLab, nbd, QEMU and an
# SSH client. It calls the same functions as lib/02 and lib/04, so the image
# is built with the options a Proxmox install uses and carries the same build
# record. It then boots it on the hardware a WASP VM gets from Proxmox (an
# i440fx machine with SeaBIOS, the disk on a virtio-scsi controller, a virtio
# NIC, the console on the first serial port) and checks:
#   - the serial console reaches a login prompt, on linux-lts, on the branch;
#   - the network comes up and sshd accepts a key: the image's openssh and
#     networking work. WASP's own network and SSH settings come from lib/05,
#     which needs a Proxmox install; here a DHCP interface and a test key are
#     written into the image the way lib/05 writes its files, from outside.
#   - over SSH: the release, the kernel, the services, and that the build
#     record lists exactly the packages apk has installed.
#
#   sudo bash test/ci-boot-alpine-image.sh [branch]
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
BRANCH="${1:-}"
W=$(mktemp -d)
NBD="" MNT=""
fin() {
  [ -n "$MNT" ] && umount "$MNT" 2>/dev/null
  [ -n "$NBD" ] && qemu-nbd --disconnect "$NBD" >/dev/null 2>&1
  pkill -f "qemu-system-x86_64.*${W}" 2>/dev/null
  rm -rf "$W"
}
trap fin EXIT
REPO_DIR="$REPO"
# Build as install.sh does: under its umask 027 (lib/00), so the build is
# tested with the umask a real install has (10.45).
umask 027
# shellcheck source=lib/alpine-image.sh
. "$REPO/lib/alpine-image.sh"
BRANCH="${BRANCH:-$WASP_ALPINE_BRANCH_DEFAULT}"
fail() { echo "FAIL: $*"; exit 1; }
ok() { echo "ok: $*"; }

modprobe nbd max_part=8 2>/dev/null || true
wasp_alpine_branch_on_mirror "$BRANCH" || fail "${BRANCH} is not on ${WASP_ALPINE_MIRROR}"
echo "Building Alpine ${BRANCH} with WASP's options..."
start=$(date +%s)
if ! wasp_build_alpine_image "$W/disk.qcow2" 2G "$BRANCH" "$W/build.log"; then
  tail -n 40 "$W/build.log"; fail "the image did not build"
fi
IMG_SHA256=$(sha256sum "$W/disk.qcow2" | awk '{print $1}')
ok "built in $(( $(date +%s) - start ))s: $(qemu-img info "$W/disk.qcow2" | grep -E 'virtual size')"

# ── into the image, as lib/04 and lib/05 do: the record, a DHCP NIC, a key ──
NBD=/dev/nbd15; qemu-nbd --connect="$NBD" "$W/disk.qcow2" || fail "qemu-nbd"
sleep 1; MNT="$W/mnt"; mkdir -p "$MNT"; mount "$NBD" "$MNT" || fail "mount the image's root"
n=$(wasp_alpine_build_record "$MNT" "$BRANCH" "$IMG_SHA256" ci)
R="$MNT/etc/wp-install/base-image.txt"
grep -q "^alpine_release=${BRANCH#v}\." "$R" || fail "build record: alpine_release $(grep alpine_release "$R")"
for p in openssh chrony qemu-guest-agent doas linux-lts alpine-base; do
  grep -q "^package=${p}-[0-9]" "$R" || fail "build record does not list ${p}"
done
grep -q "^image_sha256=${IMG_SHA256}$" "$R" || fail "build record: image checksum"
ok "build record: ${n} packages, $(grep '^alpine_release=' "$R")"
grep -h "^repository=" "$R"
# The modes lib/07 checks (10.45): built under install.sh's own umask, as a
# real install is, /etc and the account files must still be world-readable.
_modes=$(wasp_alpine_root_modes_ok "$MNT") || fail "root filesystem modes: ${_modes}"
ok "root filesystem modes: /etc $(stat -c %a "$MNT/etc"), /etc/passwd $(stat -c %a "$MNT/etc/passwd")"
# No key from the host: every key in the image is one WASP ships.
for k in "$MNT"/etc/apk/keys/*; do
  cmp -s "$k" "$REPO/lib/vendor/alpine-keys/$(basename "$k")" || fail "image key $(basename "$k") is not one of lib/vendor/alpine-keys"
done
ok "the image trusts only the signing keys WASP ships ($(ls "$MNT/etc/apk/keys" | wc -l))"
printf 'auto lo\niface lo inet loopback\n\nauto eth0\niface eth0 inet dhcp\n' > "$MNT/etc/network/interfaces"
for s in networking sshd; do ln -sf "/etc/init.d/$s" "$MNT/etc/runlevels/default/$s"; done
ssh-keygen -q -t ed25519 -N '' -f "$W/key"
mkdir -p "$MNT/root/.ssh"; cp "$W/key.pub" "$MNT/root/.ssh/authorized_keys"
chmod 700 "$MNT/root/.ssh"; chmod 600 "$MNT/root/.ssh/authorized_keys"
umount "$MNT"; MNT=""; qemu-nbd --disconnect "$NBD" >/dev/null; NBD=""

# ── boot it on the hardware Proxmox gives a WASP VM ──
accel=tcg; cpu=qemu64; [ -w /dev/kvm ] && { accel=kvm; cpu=host; }
qemu-system-x86_64 -machine "pc,accel=${accel}" -cpu "$cpu" -m 1024 -smp 2 \
  -device virtio-scsi-pci,id=scsihw0 \
  -drive "file=$W/disk.qcow2,if=none,id=drive-scsi0,format=qcow2" \
  -device scsi-hd,bus=scsihw0.0,drive=drive-scsi0 \
  -nic "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22" \
  -display none -serial "file:$W/console.log" -no-reboot &
for i in $(seq 1 120); do
  grep -q "login:" "$W/console.log" 2>/dev/null && break
  sleep 3
done
grep -q "login:" "$W/console.log" || { tail -n 60 "$W/console.log"; fail "no login prompt on the serial console within 6 minutes"; }
ok "serial login prompt (${accel}, SeaBIOS, virtio-scsi)"
grep -aq "Welcome to Alpine Linux ${BRANCH#v}" "$W/console.log" \
  || { grep -a "Welcome to Alpine" "$W/console.log"; fail "the console does not show Alpine ${BRANCH#v}"; }
grep -aqE "Linux version [0-9.]+-[0-9]+-lts" "$W/console.log" \
  || { grep -a "Linux version" "$W/console.log"; fail "the kernel is not linux-lts"; }

S="ssh -i $W/key -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 -o BatchMode=yes root@127.0.0.1"
for i in $(seq 1 30); do $S true 2>/dev/null && break; sleep 3; done
$S true 2>/dev/null || { tail -n 30 "$W/console.log"; fail "sshd did not accept the key over the network"; }
ok "network up and sshd accepting a key"
out=$($S 'cat /etc/alpine-release; uname -r; rc-service sshd status; rc-service networking status; echo "installed=$(apk info 2>/dev/null | wc -l) recorded=$(grep -c "^package=" /etc/wp-install/base-image.txt)"')
echo "$out" | sed 's/^/    /'
echo "$out" | grep -q "^${BRANCH#v}\." || fail "release over SSH"
echo "$out" | grep -qE -- '-lts$' || fail "kernel over SSH"
inst=$(echo "$out" | sed -n 's/^installed=\([0-9]*\) recorded=.*/\1/p'); rec=$(echo "$out" | sed -n 's/.* recorded=\([0-9]*\)$/\1/p')
[ -n "$inst" ] && [ "$inst" = "$rec" ] || fail "the build record lists ${rec} packages, apk has ${inst} installed"
ok "the build record matches what apk has installed (${inst} packages)"
# As an ordinary user (10.45): on the first 10.44 install /etc was 0750, so
# only root could resolve a name -- "scp: unknown user 1000", id printed numbers.
nu=$($S 'adduser -D -u 1000 ciuser >/dev/null 2>&1; su ciuser -s /bin/sh -c "id -un; ls /etc >/dev/null && echo etc-readable; cat /etc/resolv.conf >/dev/null && echo resolv-readable"')
echo "$nu" | grep -qx ciuser && echo "$nu" | grep -qx etc-readable && echo "$nu" | grep -qx resolv-readable \
  || fail "an ordinary user cannot read /etc or resolve its own name: ${nu}"
ok "an ordinary user resolves its own name and reads /etc"
ok "Alpine ${BRANCH#v} built with WASP's options boots on Proxmox-like hardware and takes SSH"
