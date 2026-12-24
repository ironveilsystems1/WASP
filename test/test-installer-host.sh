#!/usr/bin/env bash
# test-installer-host.sh — the installer on a real, busy Proxmox host (10.61)
# Found by the first unattended install of a published release.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; PASS=0; FAIL=0
ok() { if [ "$1" = 1 ]; then PASS=$((PASS+1)); echo "  [PASS] $2"; else FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$2" "${3:-}"; fi; }
echo "The installer on the Proxmox host"
line=$(grep '^HASHED=' "$REPO/lib/04-nbd-mount-and-chroot.sh"); line2=$(grep 'ADMIN_HASHED=$(' "$REPO/lib/05-ssh-and-network-inject.sh")
for pw in '-GnKf j"$x' '--help' 'p%s\n!' 'plain'; do
  o=$(ROOT_PASS="$pw"; ADMIN_PASS="$pw"; eval "$line"; eval "$line2"; printf '%s\n%s\n' "$HASHED" "$ADMIN_HASHED") 2>"$T/err"
  good=1; while IFS= read -r h; do
    s=$(printf '%s' "$h" | cut -d'$' -f3); [ -n "$s" ] && [ "$(printf '%s\n' "$pw" | openssl passwd -6 -salt "$s" -stdin)" = "$h" ] || good=0
  done <<< "$o"
  ok "$([ $good = 1 ] && [ ! -s "$T/err" ] && echo 1)" "a password like '${pw}' becomes the right hash, and is not printed" "$(cat "$T/err")"
done
ok "$(! grep -rnE 'openssl passwd[^|]*"\$' "$REPO/lib" "$REPO/payload" | grep -q . && echo 1)" "no password is given to openssl as an argument"
mkdir -p "$T/pve/qemu-server" "$T/pve/lxc" "$T/bin"
for i in $(seq 100 139); do printf 'net0: virtio=AA,bridge=vmbr1,tag=%s\n[old]\nnet0: virtio=AA,tag=4000\n' "$i" > "$T/pve/qemu-server/$i.conf"; done
for c in qm pct; do printf '#!/bin/sh\necho called >> "%s/calls"\n' "$T" > "$T/bin/$c"; done
printf '#!/bin/sh\nprintf "1: vmbr0: <UP>\\n2: vmbr1: <UP>\\n3: fwbr900i0: <UP>\\n4: fwbr1: <UP>\\n"\n' > "$T/bin/ip"; chmod +x "$T"/bin/*
fn=$(sed -n '/^_pve_bridges()/,/^}/p;/^_guest_net_lines()/,/^_addr_in_use/p' "$REPO/lib/00-preflight.sh")
n=$(PATH="$T/bin:$PATH" WASP_PVE_DIR="$T/pve" bash -c "$fn; _vlan_tags_in_use | wc -l; _vlan_tag_in_use 4000 && echo snapshot")
ok "$([ "$n" = 40 ] && [ ! -e "$T/calls" ] && echo 1)" "40 guests' networks are read without starting qm once, snapshots left out" "$n $(cat "$T/calls" 2>/dev/null | wc -l) calls"
b=$(PATH="$T/bin:$PATH" bash -c "$fn; _pve_bridges" | sort -u | tr '\n' ' ')
ok "$(printf '%s' "$b" | grep -q 'fwbr1 .*vmbr0 vmbr1' && ! printf '%s' "$b" | grep -q fwbr900i0 && echo 1)" "Proxmox's own firewall bridges are not offered" "$b"
echo "Inside the VM: an install that stops"
M="$REPO/payload/install-wordpress.sh"; mkdir -p "$T/vm/stages"
{ sed -n '/^STAGE="the start"/,/^trap _install_stopped EXIT/p' "$M"; sed -n "/^if grep -q 'the install stopped in'/,/^fi/p" "$M"; echo 'STAGE_DIR=@/stages'; grep '^STAGE="stage' "$M"; echo 'touch @/done; echo END'; } \
  | sed "s|/etc/wp-install|@|g;s|/var/log/wp-install.done|@/done|g;s|/etc/motd|@/motd|g;s|@|$T/vm|g" > "$T/vm/main"
for f in "$REPO"/payload/stages/*.sh; do echo ':' > "$T/vm/stages/$(basename "$f")"; done
R() { bash -c "set -e; . '$T/vm/main'" 2>&1; }
echo '[ "${NOPE:-0}" = 1 ] && echo hi' > "$T/vm/stages/06-containers-mariadb-wordpress.sh"
o=$(R); rc=$?
ok "$([ $rc != 0 ] && printf '%s' "$o" | grep -q 'STOPPED in stage 6 of 10' && grep -q 'stage 6' "$T/vm/PRODUCTION-BLOCKERS" && grep -q 'not protected' "$T/vm/motd" && echo 1)" "a stage that ends on a false test: the log, the login message and the blocker list say where it stopped" "$rc $o"
echo ':' > "$T/vm/stages/06-containers-mariadb-wordpress.sh"; o=$(R)
ok "$([ "$o" = END ] && [ ! -s "$T/vm/PRODUCTION-BLOCKERS" ] && echo 1)" "the next try, which works, clears the mark and says nothing" "$o"
rm -f "$T/vm/done"; echo 'exit 0' > "$T/vm/stages/09-crowdsec-and-backup.sh"; o=$(R)
ok "$(printf '%s' "$o" | grep -q 'STOPPED in stage 9 of 10' && echo 1)" "leaving early without an error is reported too" "$o"
ok "$([ "$(grep -c '^STAGE="stage' "$M")" = "$(ls "$REPO"/payload/stages/*.sh | wc -l)" ] && grep -B1 'sync; sleep 2; reboot' "$M" | grep -q 'trap - EXIT' && echo 1)" "all ten stages are named, and the planned restart is not reported"
bad=""; for f in "$REPO"/payload/stages/*.sh; do l=$(grep -vE '^[[:space:]]*(#|$)' "$f" | tail -1); case "$l" in *' && '*) case "$l" in *' || '*|if*) ;; *) bad="$bad $(basename "$f")" ;; esac ;; esac; done
ok "$([ -z "$bad" ] && echo 1)" "no stage ends on a test that can be false: the installer would stop there" "$bad"
# Starting again: the database keeps the login it was made with.
fnC=$(sed -n '/^DB_ROOT_PASS=/,/^chmod 600 \/etc\/wordpress\/env/p' "$REPO/payload/stages/03-wordpress-user-and-secrets.sh" | sed "s|/etc/wordpress|$T/etc|g;s|/home/wpuser/wp/mysql|$T/mysql|g")
S() { bash -euc "ok() { :; }; $fnC"; }
S; cp "$T/etc/env" "$T/env1"; S
ok "$(! cmp -s "$T/env1" "$T/etc/env" && echo 1)" "no database yet: a second start makes new passwords"
cp "$T/etc/env" "$T/env1"; mkdir -p "$T/mysql/mysql"; S
ok "$(cmp -s "$T/env1" "$T/etc/env" && echo 1)" "a database exists: a second start keeps its passwords and table prefix" "$(diff "$T/env1" "$T/etc/env" | cut -c1-40)"
rm -f "$T/etc/env"; S; ok "$([ "$(grep -c '=..*' "$T/etc/env")" = 9 ] && echo 1)" "a database without its password file: new ones, all nine values set"
echo "The CrowdSec blocker, curl and Trivy"
B="$REPO/payload/stages/09-crowdsec-and-backup.sh"
fnB=$(sed -n '/^  # Proof, not "started"/,/^  if \[ "$BOUNCER_UP" = 1 \]/p' "$B")
printf '#!/bin/sh\n[ -e "%s/table" ]\n' "$T" > "$T/bin/nft"; printf '#!/bin/sh\n:\n' > "$T/bin/sleep"; chmod +x "$T"/bin/*
K() { PATH="$T/bin:$PATH" bash -euc "ok() { :; }; warn() { :; }; PRUN() { printf '%s\n' '$1'; }; $(printf %s "$fnB" | sed "\$d"); echo \$BOUNCER_UP\$BOUNCER_REGISTERED"; }
seen='firewall-bouncer,127.0.0.1,validated,2026-12-23T22:16:23Z,crowdsec-firewall-bouncer,v0.0.38,api-key'; never='firewall-bouncer,,validated,,,,api-key'
rm -f "$T/table"; a=$(K "$never"); touch "$T/table"; b=$(K "$never"); c=$(K "$seen")
ok "$([ "$a $b $c" = "00 10 11" ] && echo 1)" "the installer believes the blocker only with its table in the firewall and a fetch CrowdSec has seen" "$a $b $c"
ok "$(grep -q '^supervisor=supervise-daemon' "$REPO/payload/conf.d/cs-firewall-bouncer" && grep -q 'conf.d/cs-firewall-bouncer' "$B" && echo 1)" "it is supervised"
for SH in sh "${BUSYBOX:+$BUSYBOX sh}"; do [ -n "$SH" ] || continue
  R="$T/up"; rm -rf "$R"; mkdir -p "$R/etc/conf.d" "$R/etc/runlevels/default"; printf 'mine=1\n' > "$R/etc/conf.d/cs-firewall-bouncer"
  WASP_ROOT="$R" $SH "$REPO/payload/upgrade/hooks/10.61.sh" >/dev/null; x=$(cat "$R/etc/conf.d/cs-firewall-bouncer")
  : > "$R/etc/runlevels/default/cs-firewall-bouncer"; WASP_ROOT="$R" $SH "$REPO/payload/upgrade/hooks/10.61.sh" >/dev/null; WASP_ROOT="$R" $SH "$REPO/payload/upgrade/hooks/10.61.sh" >/dev/null
  ok "$([ "$x" = mine=1 ] && grep -q '^mine=1' "$R/etc/conf.d/cs-firewall-bouncer" && [ "$(grep -c supervise-daemon "$R/etc/conf.d/cs-firewall-bouncer")" = 1 ] && echo 1)" "$(basename "${SH%% *}"): the upgrade does it once, keeps what was there, and leaves a VM that reports upstream alone"
done
# 10.64: the kernel's lines reach syslog, and cron is told about new jobs.
R="$T/h64"; mkdir -p "$R/etc/init.d" "$R/etc/runlevels/boot"; : > "$R/etc/init.d/klogd"; H64="$REPO/payload/upgrade/hooks/10.64.sh"
a=$(WASP_ROOT="$R" sh "$H64"); b=$(WASP_ROOT="$R" sh "$H64")
ok "$([ -L "$R/etc/runlevels/boot/klogd" ] && case "$a|$b" in *started*'|nothing to change') true ;; *) false ;; esac && grep -q '^rc-update add klogd boot' "$REPO/payload/stages/05-logging.sh" && echo 1)" "klogd is started on new VMs, and once by the upgrade" "$a|$b"
ok "$(sed -n '/>> \/etc\/crontabs\/root/,/Scheduled:/p' "$REPO/payload/stages/10-security-tooling-and-validation.sh" | grep -q 'echo root > /etc/crontabs/cron.update' && [ "$(grep -c '^  _tell_cron$' "$REPO/payload/bin/wasp-upgrade.sh")" = 2 ] && echo 1)" "cron is told to read a changed schedule now"
# 10.63: the storage key is tried when it is typed. A curl that knows one key:
mkdir -p "$T/cb"; cat > "$T/cb/curl" <<'C'
#!/bin/sh
echo "$*" >> "$CB/args"; k=$(cat)
case "$k|$*" in *'"good:se\"cret/+="'*"aws:amz:$WANT:s3"*'/bkt?list-type=2'*) printf 200 ;; *) printf 401 ;; esac
C
chmod +x "$T/cb/curl"; fnS=$(sed -n '/^_s3_try()/,/^}/p' "$REPO/lib/01-interactive-setup.sh")
S3() { CB="$T/cb" WANT="$4" PATH="$T/cb:$PATH" S3_KEY=$1 S3_SECRET=$2 S3_BUCKET=bkt S3_ENDPOINT=$3 S3_REGION=$5 bash -euc "$fnS; _s3_try"; }
a="$(S3 good 'se"cret/+=' https://x.r2.cloudflarestorage.com auto auto) $(S3 dead x https://x.r2.cloudflarestorage.com auto auto) $(S3 good 'se"cret/+=' https://s3.us-west-004.backblazeb2.com us-west-004 '') $(S3 good 'se"cret/+=' '' eu-west-2 eu-west-2) $(S3 good 'se"cret/+=' https://minio.example.com x '')"
ok "$([ "$a" = '200 401 200 200 000' ] && ! grep -q 'cret' "$T/cb/args" && echo 1)" "a storage key is tried at once, for R2, B2 and AWS, and its secret is never an argument" "$a"
ok "$(sed -n '/^  remote-restore-drill)/,/Restoring the decrypted dump/p' "$REPO/payload/bin/wasp-offsite-backup.sh" | grep -v '^ *#' | { ! grep -q 'mariadb-admin'; } && grep -q "mariadb -h 127.0.0.1 -u root -p.*SELECT 1" "$REPO/payload/bin/wasp-offsite-backup.sh" && echo 1)" "the off-site restore drill waits for a database that accepts its password"
# 10.62: Lynis left edge/testing for edge/community. An apk that knows it only there:
mkdir -p "$T/lb" "$T/lv/etc/crontabs"; printf '#!/bin/sh\ncase "$*" in *edge/community*lynis*) printf "#!/bin/sh\\necho 3.1.7\\n" > "%s/lynis"; chmod +x "%s/lynis" ;; *) exit 1 ;; esac\n' "$T/lb" "$T/lb" > "$T/lb/apk"; chmod +x "$T/lb/apk"
fnL=$(sed -n '/^LYNIS_OK=0/,/^cat .*lynis-audit.cron/p' "$REPO/payload/stages/10-security-tooling-and-validation.sh" | sed 's#/etc/crontabs/root#$CT#; s#/etc/lynis#$T/lv/etc/lynis#g')
( export PATH="$T/lb:$PATH" T CT="$T/lv/etc/crontabs/root" PAYLOAD_DIR="$REPO/payload"; bash -euc "ok() { :; }; warn() { :; }; $fnL
fi" )
ok "$([ -x "$T/lb/lynis" ] && [ "$(grep -c '^[^#].*lynis audit' "$T/lv/etc/crontabs/root")" = 1 ] && echo 1)" "a new VM gets Lynis from where it lives now, and its weekly run"
rm -f "$T/lb/lynis"; echo '1 1 * * * other' > "$T/lv/etc/crontabs/root"
for _i in 1 2; do PATH="$T/lb:$PATH" WASP_ROOT="$T/lv" WASP_STAGED_PAYLOAD="$REPO/payload" sh "$REPO/payload/upgrade/hooks/10.62.sh" > "$T/lo"; done
ok "$([ -x "$T/lb/lynis" ] && [ "$(grep -c '^[^#].*lynis audit' "$T/lv/etc/crontabs/root")" = 1 ] && grep -q other "$T/lv/etc/crontabs/root" && grep -q 'nothing to change' "$T/lo" && echo 1)" "the upgrade does the same, once"
ok "$(grep -q 'apk add --no-cache curl' "$REPO/payload/stages/02-kernel-and-runtime.sh" && echo 1)" "curl is installed on every VM"
ok "$(grep -q 'TMPDIR="${TRIVY_CACHE_DIR}/tmp" trivy image' "$REPO/payload/stages/10-security-tooling-and-validation.sh" && grep -q 'TMPDIR="$CACHE/tmp" timeout' "$REPO/payload/bin/wasp-host-scan.sh" && echo 1)" "Trivy unpacks on the disk, not in the 256 MB /tmp"
if command -v yara >/dev/null 2>&1; then
  mkdir -p "$T/site/wp-content/mu-plugins" "$T/staged" "$T/st"; cp -r "$REPO/payload/mu-plugins" "$T/staged/"; cp "$REPO"/payload/mu-plugins/0[89]*.php "$T/site/wp-content/mu-plugins/"
  sed -e '/^if \[ "\$(id -u)" -ne 0 \]; then$/,/^fi$/d' -e "s#^WP_ROOT=.*#WP_ROOT=$T/site#;s#^STATE=.*#STATE=$T/st#;s#^QUARANTINE=.*#QUARANTINE=$T/st/q#;s#^RULES=.*#RULES=$REPO/payload/malware/wp-malware.yar#;s#^RULES_UPLOADS=.*#RULES_UPLOADS=$REPO/payload/malware/wp-malware-uploads.yar#;s#^RULES_PHP=.*#RULES_PHP=$REPO/payload/malware/wp-malware-php.yar#;s#/etc/wp-install/\(vars.sh\|pinned.env\)#$T/none#g" "$REPO/payload/bin/wp-malware-scan.sh" > "$T/scan.sh"
  Y() { WASP_STAGED_PAYLOAD="$T/staged" WP_IMAGE= sh "$T/scan.sh" yara 2>&1; }
  o=$(Y); ok "$(printf '%s' "$o" | grep -q "WASP's own plugins not reported" && ! printf '%s' "$o" | grep -q 'SUSPECT' && echo 1)" "the malware scan does not name WASP's own plugins" "$(printf '%s' "$o" | tail -8)"
  echo '@eval($x);' >> "$T/site/wp-content/mu-plugins/09-wasp-events.php"; o=$(Y)
  ok "$(printf '%s' "$o" | grep -q '09-wasp-events.php' && echo 1)" "and names one that was changed" "$(printf '%s' "$o" | tail -8)"
fi
# The closing summary, with the versions this release installs.
fnS=$(sed -n '/^_row()/,/After that the sign-in page/p' "$REPO/lib/07-vm-create-and-start.sh")
o=$(TMPDIR="$REPO/payload" VMID=9 HN=h CORES=2 RAM=4096 DISK=20G ALPINE_VER=3.25 VM_IP=192.0.2.9 VM_PREFIX=24 VM_MAC=aa ADMIN_USER=a ADMIN_USER_CREATED=1 DISABLE_PW_AUTH=1 SSH_CIDR=192.0.2.0/24 WP_DOMAIN=a.example WP_SCHEME=https PROXY_IP=192.0.2.2 WP_ADMIN_SLUG=desk GN='' BLD='' CL='' RD='' bash -euc "$fnS")
cs=$(sed -n 's/^CROWDSEC_IMAGE=.*:\(v[0-9.]*\)".*/\1/p' "$M")
ok "$([ -n "$cs" ] && printf '%s' "$o" | grep -q "CrowdSec $cs, Squid" && printf '%s' "$o" | grep -q 'https://a.example/wp-admin/install.php' && ! printf '%s' "$o" | grep -q '<' && echo 1)" "the closing summary has the real versions, address and next steps" "$o"
echo "  ${PASS} passed, ${FAIL} failed"; [ "$FAIL" = 0 ]
