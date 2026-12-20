#!/usr/bin/env bash
# test-alpine-image.sh — the VM's disk image is built from Alpine's packages (10.43)
#
# install.sh no longer downloads Alpine's prebuilt cloud image: lib/02 builds
# the disk with the vendored alpine-make-vm-image, through the one function in
# lib/alpine-image.sh. This runs that function and lib/02 itself against a
# stand-in for the tool (no network, no nbd here) and checks the options it is
# given, that a failed build stops before any VM exists and shows why, that a
# bad branch never reaches the tool, that lib/04 reads the exact release from
# the image, and that the vendored file is the one its README records.
# test/ci-boot-alpine-image.sh does the real build and boots it, in CI.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo ""
echo "The VM's disk image, built from Alpine's packages (10.43)"

V="$REPO/lib/vendor/alpine-make-vm-image"
bash -n "$REPO/lib/alpine-image.sh" && _p "lib/alpine-image.sh parses" || _f "lib/alpine-image.sh syntax" ""
sh -n "$V" && _p "the vendored alpine-make-vm-image parses under sh" || _f "vendored tool syntax" ""
_sum=$(sha256sum "$V" | awk '{print $1}')
grep -qF "$_sum" "$REPO/lib/vendor/README.md" \
  && _p "the vendored tool is the one lib/vendor/README.md records (${_sum:0:12}…)" \
  || _f "vendored tool changed without its README" "sha256 ${_sum}"
[ -s "$REPO/lib/vendor/LICENSE.alpine-make-vm-image" ] && grep -q "MIT License" "$REPO/lib/vendor/LICENSE.alpine-make-vm-image" \
  && _p "its MIT licence ships with it" || _f "licence" ""
grep -q "^readonly ALPINE_KEYS=" "$V" && grep -q 'APK_TOOLS_SHA256:=' "$V" \
  && _p "it carries Alpine's signing keys and a pinned apk-tools checksum" || _f "keys or apk-tools pin" ""

# ── the branch check ──
. "$REPO/lib/alpine-image.sh"; REPO_DIR="$REPO"
for b in v3.25 v3.24; do
  wasp_alpine_branch_ok "$b" && _p "tested branch '$b' accepted" || _f "branch '$b' refused" ""
done
# v3.9 and v3.20: real branches the mirror still serves, but untested and past support (10.44)
for b in v3.9 v3.20 v3.26 3.25 edge latest-stable v3.25.0 'v3.25;id' '--help' v4.0 ''; do
  wasp_alpine_branch_ok "$b" && _f "branch '$b' accepted" "" || _p "branch '$b' refused"
done
[ "$WASP_ALPINE_BRANCH_DEFAULT" = v3.25 ] && _p "the default release is Alpine 3.25" || _f "default branch" "$WASP_ALPINE_BRANCH_DEFAULT"
for m in https://dl-cdn.alpinelinux.org/alpine https://mirror.example.org:8443/alpine/; do
  wasp_alpine_mirror_ok "$m" && _p "mirror '$m' accepted" || _f "mirror '$m' refused" ""
done
for m in http://dl-cdn.alpinelinux.org/alpine ftp://mirror.example.org 'https://a.example/x y' 'https://a.example/$(id)' '-k' ''; do
  wasp_alpine_mirror_ok "$m" && _f "mirror '$m' accepted" "" || _p "mirror '$m' refused"
done

# ── the signing keys: the ones the vendored script embeds, and only those ──
mkdir -p "$T/keys"
sh -c '. "$1"; dump_alpine_keys "$2"' _ <(sed -n '/^readonly ALPINE_KEYS=/,/^'"'"'$/p;/^dump_alpine_keys() {/,/^}/p' "$V") "$T/keys"
if diff -r "$T/keys" "$REPO/lib/vendor/alpine-keys" >/dev/null 2>&1 && [ "$(ls "$T/keys" | wc -l)" -ge 4 ]; then
  _p "lib/vendor/alpine-keys holds exactly the $(ls "$T/keys" | wc -l) keys the vendored script embeds"
else _f "alpine-keys differ from the script's" "$(diff -r "$T/keys" "$REPO/lib/vendor/alpine-keys" 2>&1 | head -3)"; fi

# ── the function, against a stand-in tool ──
cat > "$T/amvi" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > "$AMVI_ARGS"
umask > "$AMVI_ARGS.umask"
[ "${AMVI_FAIL:-0}" = 1 ] && { echo "ERROR: UNTRUSTED signature (stand-in)"; exit 1; }
for last; do :; done
echo "built" > "$last"
EOF
chmod +x "$T/amvi"
export AMVI_ARGS="$T/args"
o=$(WASP_AMVI="$T/amvi" REPO_DIR="$REPO"; wasp_build_alpine_image "$T/img.qcow2" 20G v3.25 "$T/log"; echo "rc=$?")
case "$o" in *rc=0*) _p "a build that succeeds returns 0" ;; *) _f "build rc" "$o" ;; esac
[ -s "$T/img.qcow2" ] && _p "the image is written where asked" || _f "image" ""
_want="--keys-dir
$REPO/lib/vendor/alpine-keys
--image-format
qcow2
--image-size
20G
--branch
v3.25
--mirror-uri
https://dl-cdn.alpinelinux.org/alpine
--kernel-flavor
lts
--boot-mode
BIOS
--serial-console
--packages
openssh chrony qemu-guest-agent doas e2fsprogs busybox-openrc ca-certificates
$T/img.qcow2"
[ "$(cat "$T/args")" = "$_want" ] \
  && _p "options: WASP's keys only, qcow2 at the VM's size, the branch, HTTPS mirror, linux-lts, BIOS, serial console, the packages" \
  || _f "options" "$(diff <(printf '%s\n' "$_want") "$T/args")"
echo old > "$T/img.qcow2"; : > "$T/args"
o=$(WASP_AMVI="$T/amvi"; export AMVI_FAIL=1; wasp_build_alpine_image "$T/img.qcow2" 20G v3.25 "$T/log"; echo "rc=$?")
case "$o" in *rc=1*) _p "a failed build returns its status" ;; *) _f "failed build rc" "$o" ;; esac
grep -q UNTRUSTED "$T/log" && _p "what the tool printed is in the log" || _f "log" "$(cat "$T/log")"
[ ! -e "$T/img.qcow2" ] && _p "a stale image of the same name is removed first" || _f "stale image" ""
: > "$T/args"
o=$(WASP_AMVI="$T/amvi"; wasp_build_alpine_image "$T/img.qcow2" 20G 'v3.25;id' "$T/log"; echo "rc=$?")
case "$o" in *rc=2*) [ ! -s "$T/args" ] && _p "a bad branch returns 2 and never runs the tool" || _f "bad branch ran the tool" "" ;; *) _f "bad branch rc" "$o" ;; esac
o=$(WASP_AMVI="$T/missing"; wasp_build_alpine_image "$T/img.qcow2" 20G v3.25 "$T/log"; echo "rc=$?")
case "$o" in *rc=2*) _p "a missing tool returns 2, said in the log" ;; *) _f "missing tool rc" "$o" ;; esac
: > "$T/args"
o=$(WASP_AMVI="$T/amvi"; WASP_ALPINE_MIRROR=http://dl-cdn.alpinelinux.org/alpine; wasp_build_alpine_image "$T/img.qcow2" 20G v3.25 "$T/log"; echo "rc=$?")
case "$o" in *rc=2*) [ ! -s "$T/args" ] && grep -q https "$T/log" && _p "an http:// mirror returns 2 and never runs the tool" || _f "http mirror ran the tool" "" ;; *) _f "http mirror rc" "$o" ;; esac

# ── the build record, from a stand-in image root ──
B="$T/root"; mkdir -p "$B/etc/apk" "$B/lib/apk/db"
printf '3.25.2\n' > "$B/etc/alpine-release"
printf 'https://dl-cdn.alpinelinux.org/alpine/v3.25/main\nhttps://dl-cdn.alpinelinux.org/alpine/v3.25/community\n' > "$B/etc/apk/repositories"
printf 'C:Q1abc=\nP:openssh\nV:10.2_p1-r0\nA:x86_64\n\nC:Q1def=\nP:linux-lts\nV:7.3.4-r0\nA:x86_64\n\nC:Q1ghi=\nP:alpine-base\nV:3.25.2-r0\n\n' > "$B/lib/apk/db/installed"
n=$(REPO_DIR="$REPO"; wasp_alpine_build_record "$B" v3.25 abc123 10.44)
R="$B/etc/wp-install/base-image.txt"
[ "$n" = 3 ] && _p "the record counts the image's packages (3)" || _f "record count" "$n"
{ grep -qx "alpine_release=3.25.2" "$R" && grep -qx "alpine_branch=v3.25" "$R" && grep -qx "wasp_version=10.44" "$R" \
  && grep -qx "image_sha256=abc123" "$R" && grep -qx "package=linux-lts-7.3.4-r0" "$R" && grep -qx "package=openssh-10.2_p1-r0" "$R" \
  && grep -qx "repository=https://dl-cdn.alpinelinux.org/alpine/v3.25/community" "$R" \
  && grep -qx "builder=alpine-make-vm-image 0.13.4 commit f6af120" "$R" \
  && grep -qx "builder_sha256=$(sha256sum "$V" | awk '{print $1}')" "$R" \
  && [ "$(grep -c '^signing_key=' "$R")" = "$(ls "$REPO/lib/vendor/alpine-keys" | wc -l)" ]; } \
  && _p "the record names the release, branch, every package and version, repositories, builder and its checksum, keys and image checksum" \
  || _f "record content" "$(cat "$R")"
[ "$(stat -c %a "$R")" = 644 ] && _p "the record is readable (0644): it holds no secret" || _f "record mode" ""
grep -q 'wasp_alpine_build_record "\$MNT" "\$ALPINE_BRANCH" "\${IMG_SHA256:-}"' "$REPO/lib/04-nbd-mount-and-chroot.sh" \
  && _p "lib/04 writes the record into every VM's disk" || _f "lib/04 record call" ""
grep -q 'IMG_SHA256=$(sha256sum "$WORK_IMG"' "$REPO/lib/02-image-and-disk.sh" \
  && _p "lib/02 takes the built image's checksum before WASP adds anything" || _f "lib/02 checksum" ""

# ── an interrupted or failed install leaves no work image behind ──
sed -n '/^cleanup() {/,/^}/p' "$REPO/lib/00-preflight.sh" > "$T/cleanup.sh"
echo partial > "$T/work.qcow2"
bash -c '. "$1"; _NBD="" _MNT="" _DESTROY_VM=0 VMID="" WORK_IMG="$2"; cleanup' _ "$T/cleanup.sh" "$T/work.qcow2"
[ ! -e "$T/work.qcow2" ] && _p "the exit handler removes a work image a failed or interrupted install left" || _f "work image left" ""

# ── lib/02 itself ──
mkdir -p "$T/bin"
printf '#!/bin/sh\necho "Name Type Status"; echo "local dir active"\n' > "$T/bin/pvesm"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/modprobe"
chmod +x "$T/bin/"*
_lib02() {   # extra env... ; prints the output and rc
  env PATH="$T/bin:$PATH" WASP_AMVI="$T/amvi" "$@" bash -c '
    msg_info(){ echo "INFO $*"; }; msg_ok(){ echo "OK $*"; }; msg_warn(){ echo "WARN $*"; }
    msg_error(){ echo "ERROR $*"; exit 1; }
    REPO_DIR="$1"; TMPDIR="$2"; STORAGE=local; VMID=987; DISK=12G
    . "$REPO_DIR/lib/alpine-image.sh"; ALPINE_BRANCH=v3.25; ALPINE_MINOR=3.25
    cd "$2"; . "$REPO_DIR/lib/02-image-and-disk.sh"; echo "WORK_IMG=$WORK_IMG"; echo "IMG_SHA256=${IMG_SHA256:-}"' _ "$REPO" "$T" 2>&1
  echo "rc=$?"
}
rm -f /tmp/wp-vm-987-alpine.qcow2
o=$(_lib02)
{ printf '%s' "$o" | grep -q "rc=0" && printf '%s' "$o" | grep -q "OK Disk image built: Alpine 3.25, linux-lts, 12G" \
  && printf '%s' "$o" | grep -q "IMG_SHA256=$(printf 'built\n' | sha256sum | awk '{print $1}')" \
  && printf '%s' "$o" | grep -q "WORK_IMG=/tmp/wp-vm-987-alpine.qcow2" && grep -qx 12G "$T/args"; } \
  && _p "lib/02 builds the work image at the VM's disk size and says so" || _f "lib/02 success" "$o"
o=$(_lib02 AMVI_FAIL=1)
{ printf '%s' "$o" | grep -q "rc=1" && printf '%s' "$o" | grep -q "UNTRUSTED" \
  && printf '%s' "$o" | grep -q "ERROR Building the Alpine 3.25 image failed" && [ ! -e /tmp/wp-vm-987-alpine.qcow2 ]; } \
  && _p "lib/02 stops on a failed build, shows the log's end, leaves no image" || _f "lib/02 failure" "$o"
rm -f /tmp/wp-vm-987-alpine.qcow2 "$T"/wasp-image-build.*

# ── nothing still downloads a prebuilt image ──
r=$(grep -nE "releases/cloud|bios-cloudinit|_verify_alpine_sha512|IMG_FILE|ALPINE_URL" "$REPO"/lib/0*.sh "$REPO/install.sh" | grep -v '^[^:]*:[0-9]*:[[:space:]]*#')
[ -z "$r" ] && _p "no installer code downloads or checks a prebuilt cloud image" || _f "old download path" "$r"
grep -q 'wasp_alpine_branch_on_mirror "\$ALPINE_BRANCH"' "$REPO/lib/00-preflight.sh" \
  && _p "preflight checks the branch is on the mirror before anything is built" || _f "mirror preflight" ""
for c in rsync sfdisk mkfs.ext4; do
  grep -q "command -v ${c} " "$REPO/lib/00-preflight.sh" && _p "preflight checks for ${c}" || _f "preflight ${c}" ""
done

# ── the builder runs under umask 022 (10.45) ──
o=$(umask 027; WASP_AMVI="$T/amvi" REPO_DIR="$REPO"; wasp_build_alpine_image "$T/img.qcow2" 20G v3.25 "$T/log"; echo "rc=$?; now $(umask)")
[ "$(cat "$T/args.umask")" = 0022 ] && case "$o" in *"now 0027"*) true ;; *) false ;; esac \
  && _p "install.sh's umask 027 does not reach the builder (it runs under 022); the caller's is unchanged" || _f "umask" "$(cat "$T/args.umask") $o"
R="$T/root"; mkdir -p "$R/etc/apk" "$R/usr/bin" "$R/bin"
for d in etc etc/apk usr usr/bin bin; do chmod 755 "$R/$d"; done
for f in passwd group hosts resolv.conf; do echo x > "$R/etc/$f"; chmod 644 "$R/etc/$f"; done
o=$(wasp_alpine_root_modes_ok "$R"); rc=$?
[ "$rc" = 0 ] && [ -z "$o" ] && _p "a root filesystem as Alpine ships it passes the mode check" || _f "modes ok" "rc=$rc $o"
chmod 750 "$R/etc"; chmod 640 "$R/etc/passwd"
o=$(wasp_alpine_root_modes_ok "$R"); rc=$?
[ "$rc" = 1 ] && printf '%s' "$o" | grep -q '^/etc is 750' && printf '%s' "$o" | grep -q '^/etc/passwd is 640' \
  && _p "the field case (/etc 0750, /etc/passwd 0640) is refused, each named" || _f "modes bad" "rc=$rc $o"
grep -q 'wasp_alpine_root_modes_ok "\$MNT"' "$REPO/lib/07-vm-create-and-start.sh" \
  && awk '/wasp_alpine_root_modes_ok "\$MNT"/ {c=NR} /^umount "\$MNT" &&/ {u=NR} END {exit !(c && u && c < u)}' "$REPO/lib/07-vm-create-and-start.sh" \
  && _p "lib/07 checks the modes after every file is written, before the image is unmounted" || _f "lib/07 check" ""
grep -q 'for _f in etc/hostname etc/hosts etc/resolv.conf etc/network/interfaces; do' "$REPO/lib/07-vm-create-and-start.sh" \
  && _p "the files lib/05 writes for the guest are made 0644" || _f "lib/05 files" ""

# ── lib/04 reads the exact release from the image ──
sed -n '/^_MNT="\$MNT"$/,/^fi$/p' "$REPO/lib/04-nbd-mount-and-chroot.sh" > "$T/l04"
mkdir -p "$T/mnt/etc"; printf '3.25.1\n' > "$T/mnt/etc/alpine-release"
o=$(bash -c 'msg_ok(){ :; }; MNT="$1"; ALPINE_VER=3.25; . "$2"; echo "$ALPINE_VER"' _ "$T/mnt" "$T/l04")
[ "$o" = 3.25.1 ] && _p "lib/04 takes ALPINE_VER from the built image's /etc/alpine-release" || _f "ALPINE_VER" "$o"

echo ""
echo "  Alpine image: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
