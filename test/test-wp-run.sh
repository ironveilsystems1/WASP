#!/usr/bin/env bash
# =============================================================================
# test-wp-run.sh — the WordPress container has one definition, and a rebuild
#                  by the service is the container the installer made
# =============================================================================
#
# 10.45. On the first 10.44 install a database password rotation removed the
# container and the wp-container service created it again. The service's own
# `podman run` ended early (a doubled backslash from the remoteip mount: "requires
# at least 1 arg", then "-v: not found"), its output went to /dev/null and it
# reported success; once fixed by hand it came back without GeoIP's mounts.
#
#   wasp-wp-run.sh      the mounts for each case (stock, proxy, GeoIP image,
#                       GeoIP files with the stock image), --no-ip, a podman
#                       failure shown and returned, the wp-db connect
#   the service         as stage 07 now writes it, and as 10.44 wrote it on a
#                       proxied GeoIP VM (test/fixtures/wp-container-10.44.service,
#                       the field case): the old one is shown to fail the way
#                       the field did; the 10.45 upgrade step rewrites it and the
#                       rewritten one creates the container with every mount and
#                       reports podman's failure
#   one definition      no other script creates the production container
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
SH=${WASP_TEST_SH:-sh}
RUN="$REPO/payload/bin/wasp-wp-run.sh"
GEO=localhost/wordpress-geoip:7.2-php8.5-apache
STOCK=docker.io/wordpress@sha256:abc

W="$T/wp"; mkdir -p "$W/apache-mods" "$W/apache-conf" "$T/bin" "$T/etc"
cat > "$T/extra.env" <<'E'
WP_CONFIG_EXTRA='define("WP_HOME","https://site.example");'
WP_EXTRA_VOLS='-v /home/wpuser/wp/secrets:/var/www/private:ro -v /home/wpuser/wp/apache-conf/remoteip-masked.conf:/etc/apache2/conf-enabled/remoteip.conf:ro'
E
# podman: records every call; `run` fails unless its last argument is an image.
cat > "$T/bin/podman" <<STUB
#!/bin/sh
printf '%s\n' "\$*" >> "$T/calls"
case "\$1" in
  container) exit 1 ;;
  exec) exit 0 ;;
  run)
    [ -f "$T/runfail" ] && { echo "Error: image not known" >&2; exit 125; }
    for a in "\$@"; do last=\$a; done
    case "\$last" in $GEO|$STOCK) printf '%s\n' "\$*" > "$T/run-args"; exit 0 ;; esac
    echo "Error: requires at least 1 arg(s), only received 0" >&2; exit 125 ;;
  network) exit 0 ;;
esac
exit 0
STUB
# What the service touches on a real VM, made inert here.
for c in mount umount mountpoint modprobe; do printf '#!/bin/sh\nexit 0\n' > "$T/bin/$c"; done
printf '#!/bin/sh\necho cgroup2fs\n' > "$T/bin/stat"
printf '#!/bin/sh\necho overlay; echo fuse\n' > "$T/bin/lsmod"
chmod +x "$T/bin"/*
E="env PATH=$T/bin:$PATH WASP_WP_ROOT=$W WASP_WP_RUN_EXTRA=$T/extra.env"

_mounts() { $E $SH "$RUN" --image "$1" --print-mounts; }

echo ""
echo "wasp-wp-run.sh: what it mounts"
m=$(_mounts "$STOCK")
for want in "$W/html:/var/www/html" "$W/logs:/var/log/apache2" "/etc/apache2/conf-enabled/wp-security.conf:ro" \
            "wp-security.ini:ro" "/etc/apache2/mods-enabled/headers.load:ro" "/var/www/html/.htaccess:rw" \
            "/home/wpuser/wp/secrets:/var/www/private:ro" "remoteip-masked.conf:/etc/apache2/conf-enabled/remoteip.conf:ro"; do
  printf '%s\n' "$m" | grep -qF -- "$want" || _f "stock: $want" "$m"
done
printf '%s\n' "$m" | grep -q -- '-v' && _f "stock: a bare -v from WP_EXTRA_VOLS leaked into the list" "$m"
[ "$(printf '%s\n' "$m" | wc -l)" = 8 ] && _p "stock image, no proxy: the six base mounts and the two recorded at install" || _f "stock count" "$m"
printf '%s\n' "$m" | grep -q 'remoteip.conf:/etc/apache2/mods-enabled\|geoip\|maxminddb' && _f "stock: proxy or GeoIP mounts without cause" "$m" || _p "no remoteip.conf and no GeoIP mounts without cause"

touch "$W/apache-mods/remoteip.conf"
_mounts "$STOCK" | grep -qx "$W/apache-mods/remoteip.conf:/etc/apache2/mods-enabled/remoteip.conf:ro" \
  && _p "a trusted proxy configured: remoteip.conf is mounted" || _f "proxy" "$(_mounts "$STOCK")"

touch "$W/apache-conf/geoip.conf" "$W/apache-mods/maxminddb.load"
m=$(_mounts "$GEO")
printf '%s\n' "$m" | grep -q 'geoip.conf:/etc/apache2/conf-enabled/geoip.conf:ro' \
  && printf '%s\n' "$m" | grep -q 'maxminddb.load:/etc/apache2/mods-enabled/maxminddb.load:ro' \
  && printf '%s\n' "$m" | grep -q 'geoip-db:/usr/share/GeoIP:ro' \
  && _p "the GeoIP image: geoip.conf, maxminddb.load and the database are mounted" || _f "geoip" "$m"
_mounts "$STOCK" | grep -q 'maxminddb' && _f "stock image got mod_maxminddb (Apache would not start)" "" \
  || _p "the stock image never gets mod_maxminddb, even with GeoIP's files present"

echo ""
echo "wasp-wp-run.sh: creating it"
rm -f "$T/calls"
out=$($E $SH "$RUN" --image "$GEO" 2>&1); rc=$?
[ "$rc" = 0 ] && grep -q -- "--ip 10.89.10.3" "$T/run-args" && grep -q -- "--env-file /etc/wordpress/wp.env" "$T/run-args" \
  && grep -q 'WORDPRESS_CONFIG_EXTRA=define("WP_HOME","https://site.example");' "$T/run-args" \
  && _p "created: its address, the WordPress environment, the wp-config extras recorded at install" || _f "create" "rc=$rc $out $(cat "$T/run-args" 2>/dev/null)"
grep -qx 'network connect --ip 10.89.20.3 wp-db wordpress' "$T/calls" && _p "then attached to wp-db at 10.89.20.3" || _f "wp-db" "$(cat "$T/calls")"
rm -f "$T/calls"
$E $SH "$RUN" --image "$STOCK" --no-ip >/dev/null 2>&1
! grep -q -- '--ip' "$T/calls" && grep -qx 'network connect wp-db wordpress' "$T/calls" \
  && _p "--no-ip (update.sh, while wordpress-old holds the addresses): none asked for" || _f "no-ip" "$(cat "$T/calls")"
rm -f "$T/calls"; touch "$T/runfail"
out=$($E $SH "$RUN" --image "$GEO" 2>&1); rc=$?
[ "$rc" = 125 ] && printf '%s' "$out" | grep -q 'image not known' && printf '%s' "$out" | grep -q 'could not create the WordPress container' \
  && ! grep -q 'network connect' "$T/calls" \
  && _p "podman fails: its error is shown, its status returned, nothing attached" || _f "fail" "rc=$rc $out"
rm -f "$T/runfail"
out=$($E $SH "$RUN" 2>&1); rc=$?
[ "$rc" = 2 ] && printf '%s' "$out" | grep -q -- '--image is required' && _p "no image: refused" || _f "no image" "rc=$rc $out"
out=$(env PATH="$T/bin:$PATH" WASP_WP_ROOT="$W" WASP_WP_RUN_EXTRA="$T/none" $SH "$RUN" --image "$STOCK" 2>&1)
printf '%s' "$out" | grep -q 'is missing' && _p "the install record missing: said, not silent" || _f "no record" "$out"

echo ""
echo "the service"
_start() {  # service file -> runs its start(); prints eend's status
  sed "s#/usr/local/bin/wasp-wp-run.sh#$SH $RUN#g" "$1" > "$T/svc.run"
  { echo 'ebegin() { :; }; einfo() { :; }; eend() { echo "EEND=$1"; }'
    cat "$T/svc.run"; echo 'start'; } > "$T/svc.sh"
  rm -f "$T/calls" "$T/run-args"
  $E $SH "$T/svc.sh" 2>&1
}
_render() {
  sed -n '/^cat > \/etc\/init.d\/wp-container << ORCSVC_WP$/,/^ORCSVC_WP$/p' "$REPO/payload/stages/07-openrc-services.sh" \
    | sed '1s|.*|cat <<ORCSVC_WP|' > "$T/r.sh"
  WP_IMAGE="$GEO" bash "$T/r.sh"
}
_render > "$T/new.service"
sh -n "$T/new.service" && _p "the service stage 07 writes parses" || _f "new parse" ""
grep -q 'podman run -d --name wordpress' "$T/new.service" && _f "the new service still has its own podman run" "" \
  || _p "it has no podman run of its own; it calls wasp-wp-run.sh"
out=$(_start "$T/new.service")
printf '%s' "$out" | grep -qx 'EEND=0' && grep -q 'geoip.conf' "$T/run-args" && grep -q 'mods-enabled/remoteip.conf' "$T/run-args" \
  && _p "no container: it creates one with GeoIP's and the proxy's mounts, and says so" || _f "new start" "$out $(cat "$T/run-args" 2>/dev/null)"
touch "$T/runfail"; out=$(_start "$T/new.service"); rm -f "$T/runfail"
printf '%s' "$out" | grep -q 'image not known' && printf '%s' "$out" | grep -q 'EEND=125' \
  && _p "podman fails: OpenRC is told (eend 125) and the error is on screen" || _f "new fail" "$out"

OLD="$REPO/test/fixtures/wp-container-10.44.service"
out=$(_start "$OLD")
printf '%s' "$out" | grep -q 'requires at least 1 arg' && printf '%s' "$out" | grep -qx 'EEND=0' \
  && _p "the 10.44 service on a proxied GeoIP VM fails the way the field did, and reports success" || _f "fixture" "$out"

mkdir -p "$T/root/etc/init.d"; S="$T/root/etc/init.d/wp-container"
cp "$OLD" "$S"
out=$(WASP_ROOT="$T/root" $SH "$REPO/payload/upgrade/hooks/10.45.sh" 2>&1); rc=$?
[ "$rc" = 0 ] && sh -n "$S" && grep -q 'wasp-wp-run.sh --image "$_WP_RUN_IMAGE"' "$S" && ! grep -q 'podman run -d --name wordpress' "$S" \
  && _p "the 10.45 upgrade step rewrites it; it parses" || _f "hook" "rc=$rc $out"
cmp -s "$OLD" "$S.bak-10.45" && _p "the previous file is kept beside it" || _f "backup" ""
out=$(_start "$S")
printf '%s' "$out" | grep -qx 'EEND=0' && grep -q 'geoip-db:/usr/share/GeoIP:ro' "$T/run-args" && grep -q 'mods-enabled/remoteip.conf' "$T/run-args" \
  && _p "the upgraded service creates the container with every mount" || _f "upgraded start" "$out"
touch "$T/runfail"; out=$(_start "$S"); rm -f "$T/runfail"
printf '%s' "$out" | grep -q 'EEND=125' && _p "and reports podman's failure" || _f "upgraded fail" "$out"
grep -q '^    _rc=\$?$' "$S" && grep -q '\[ "\$_rc" = 0 \] && sleep 3' "$S" && _p "an existing container's start status is kept too" || _f "exists branch" "$(grep -n 'podman start' "$S")"
cp "$S" "$T/once"
out=$(WASP_ROOT="$T/root" $SH "$REPO/payload/upgrade/hooks/10.45.sh" 2>&1)
cmp -s "$T/once" "$S" && printf '%s' "$out" | grep -q 'nothing to do' && _p "run again: nothing changes" || _f "repeat" "$out"
printf '#!/sbin/openrc-run\nstart() { podman start wordpress; }\n' > "$S"; cp "$S" "$T/odd"
out=$(WASP_ROOT="$T/root" $SH "$REPO/payload/upgrade/hooks/10.45.sh" 2>&1); rc=$?
[ "$rc" = 0 ] && cmp -s "$T/odd" "$S" && printf '%s' "$out" | grep -q 'left alone' && _p "a service edited out of shape is left alone, said" || _f "odd" "rc=$rc $out"
rm -f "$S"
mkdir -p "$T/root/home/wpuser/wp/html"; echo "define('DB_PASSWORD','x');" > "$T/root/home/wpuser/wp/html/wp-config.php.pre-inject"
out=$(WASP_ROOT="$T/root" $SH "$REPO/payload/upgrade/hooks/10.45.sh" 2>&1)
printf '%s' "$out" | grep -q 'skipped' && _p "no wp-container service: skipped" || _f "none" "$out"
[ ! -e "$T/root/home/wpuser/wp/html/wp-config.php.pre-inject" ] && [ -f "$T/root/etc/wp-install/wp-config.php.pre-inject" ] \
  && [ "$(stat -c %a "$T/root/etc/wp-install/wp-config.php.pre-inject")" = 600 ] && printf '%s' "$out" | grep -q 'wp-rotate-secrets.sh db' \
  && _p "the installer's wp-config copy leaves the web root (0600 in /etc/wp-install), and a rotation is suggested" || _f "pre-inject" "$out"
mkdir -p "$T/root/etc/containers"; printf '[registries.search]\nregistries = ["docker.io"]\n[registries.insecure]\nregistries = []\n' > "$T/root/etc/containers/registries.conf"
out=$(WASP_ROOT="$T/root" $SH "$REPO/payload/upgrade/hooks/10.45.sh" 2>&1)
[ "$(cat "$T/root/etc/containers/registries.conf")" = 'unqualified-search-registries = ["docker.io"]' ] && [ -f "$T/root/etc/containers/registries.conf.bak-10.45" ] \
  && _p "registries.conf as WASP wrote it (v1) is rewritten in the v2 format Podman 6 requires" || _f "registries" "$out"
printf '[registries.search]\nregistries = ["docker.io", "quay.io"]\n' > "$T/root/etc/containers/registries.conf"; cp "$T/root/etc/containers/registries.conf" "$T/reg"
out=$(WASP_ROOT="$T/root" $SH "$REPO/payload/upgrade/hooks/10.45.sh" 2>&1)
cmp -s "$T/reg" "$T/root/etc/containers/registries.conf" && printf '%s' "$out" | grep -q 'left alone' && _p "an edited v1 file is left alone and named" || _f "registries edited" "$out"
grep -q '^unqualified-search-registries = \["docker.io"\]$' "$REPO/payload/stages/02-kernel-and-runtime.sh" && ! grep -q '^\[registries.search\]' "$REPO/payload/stages/02-kernel-and-runtime.sh" \
  && _p "new VMs get the v2 file" || _f "stage 02" ""
grep -q '<FilesMatch "\^wp-config">' "$REPO/lib/03-dynamic-configs.sh" && grep -q '(\^wp-config|' "$REPO/payload/apache-conf/wp-security-fallback.conf" \
  && _p "Apache refuses every wp-config copy, whatever it ends in" || _f "FilesMatch" ""
grep -q '_WPCFG_BAK=/etc/wp-install/wp-config.php.pre-inject' "$REPO/payload/stages/06-containers-mariadb-wordpress.sh" \
  && ! grep -q 'cp -a "$_WPCFG" "${_WPCFG}.pre-inject"' "$REPO/payload/stages/06-containers-mariadb-wordpress.sh" \
  && _p "the installer now keeps its copy outside the web root" || _f "stage 06 copy" ""

echo ""
echo "one definition"
_others=$(grep -rln 'podman run -d.*--name wordpress\b\|podman run -d \\$' "$REPO/payload" "$REPO/lib" 2>/dev/null \
  | while read -r f; do
      awk '/^[[:space:]]*#/ {next} /podman run -d/ {r=1} r && /--name +wordpress( |\\|$)/ {print FILENAME; exit} r && !/\\$/ {r=0}' "$f"
    done | grep -v 'payload/bin/wasp-wp-run.sh$')
[ -z "$_others" ] && _p "only wasp-wp-run.sh creates the production WordPress container" || _f "other definitions" "$_others"
for f in payload/stages/06-containers-mariadb-wordpress.sh payload/stages/07-openrc-services.sh payload/bin/wp-geoip-setup.sh payload/bin/update.sh; do
  grep -q '/usr/local/bin/wasp-wp-run.sh' "$REPO/$f" || _f "$f does not use wasp-wp-run.sh" ""
done
_p "stage 06, the service, wp-geoip-setup.sh and update.sh all call it"
grep -q 'install -m 0755 "${PAYLOAD_DIR}/bin/wasp-wp-run.sh" /usr/local/bin/wasp-wp-run.sh' "$REPO/payload/stages/01-health-checks.sh" \
  && _p "installed in stage 01, before any of them runs" || _f "install" ""

echo ""
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
