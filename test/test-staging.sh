#!/usr/bin/env bash
# =============================================================================
# test-staging.sh — a clone becomes a quiet staging copy (10.74)
# =============================================================================
# The real wasp-staging.sh over a small tree of a VM's settings, under the host's
# sh and BusyBox: refused with a network cable, on production's name or address;
# what production owns is gone first. The mu-plugin runs in real WordPress when
# WASP_TEST_WP and WASP_TEST_WPCLI are set.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"; PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo "A clone as a staging copy"
[ "$(id -u)" = 0 ] || { echo "  SKIPPED: needs root"; exit 0; }
command -v ssh-keygen >/dev/null 2>&1 || { _f "ssh-keygen is needed (Alpine: openssh-keygen)"; exit 1; }
T=$(mktemp -d); trap 'kill $(cat "$T/pids" 2>/dev/null) 2>/dev/null; sleep 0.5; rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/sys/eth0"
for t in wasp-wp-run.sh wasp-wp.sh wp-rotate-secrets.sh wasp-event.sh podman rc-update; do printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\ncase "$*" in *ImageName*) echo wordpress:x ;; esac\n' "$t" "$T" > "$T/bin/$t"; chmod +x "$T/bin/$t"; done
vm() { V="$T/vm"; rm -rf "$V"; : > "$T/calls"; mkdir -p "$V/etc/wp-install" "$V/etc/network" "$V/etc/ssh" "$V/home/wpuser/wp/secrets" "$V/home/wpuser/wp/html/wp-content/mu-plugins"
  cp "$REPO/payload/mu-plugins/12-wasp-staging.php" "$V/home/wpuser/wp/html/wp-content/mu-plugins/"
  printf 'WP_DOMAIN="www.shop.example"\nOTHER=eshop.example.net\n' > "$V/etc/wp-install/vars.sh"
  printf 'WP_CONFIG_EXTRA=define("WP_HOME","https://www.shop.example");define("X","https://shop.example/a");define("Y","shop.example.org");\n' > "$V/etc/wp-install/wp-run-extra.env"
  for f in offsite.conf offsite-key rclone.conf hive.conf hive.token heartbeat.conf; do echo SECRET > "$V/etc/wp-install/$f"; done; echo SECRET > "$V/home/wpuser/wp/secrets/smtp.ini"; echo old > "$V/etc/ssh/ssh_host_ed25519_key"
  printf 'auto lo\niface lo inet loopback\n\nauto eth0\niface eth0 inet static\n        address 10.0.0.9\n        netmask 255.255.255.0\n        gateway 10.0.0.1\n' > "$V/etc/network/interfaces"; echo 0 > "$T/sys/eth0/carrier"; }
S() { env WASP_ROOT="$T/vm" WASP_BIN="$T/bin" WASP_SYS_NET="$T/sys" PATH="$T/bin:$PP" $SH "$REPO/payload/bin/wasp-staging.sh" "$@" 2>&1; }
same() { (cd "$T/vm" && find . -type f -exec md5sum {} + | sort | md5sum); }
_suite() { L=$1; SH=$2; PP=$3
  vm; b=$(same); echo 1 > "$T/sys/eth0/carrier"; o=$(S make staging.shop.example 10.0.0.99/24 10.0.0.1 --yes); r=$?
  { [ $r != 0 ] && printf '%s' "$o" | grep -q "cable is plugged in, so this may be production" && [ "$b" = "$(same)" ]; } && _p "$L: refused while the cable is in; nothing changed" || _f "$L: cable" "$o"
  echo 0 > "$T/sys/eth0/carrier"; bad=""
  for a in "shop.example 10.0.0.99/24 10.0.0.1" "www.shop.example 10.0.0.99/24 10.0.0.1" "staging.shop.example 10.0.0.9/24 10.0.0.1" "staging.shop.example 10.0.0.999/24 10.0.0.1" "staging.shop.example 10.0.0.99 10.0.0.1" "x;id 10.0.0.99/24 10.0.0.1" "" ; do S make $a --yes >/dev/null && bad="$bad [$a]"; done
  [ -z "$bad" ] && [ "$b" = "$(same)" ] && _p "$L: production's name and address, and what is not one: refused" || _f "$L: names" "$bad"
  o=$(printf 'yes\n' | S make staging.shop.example 10.0.0.99/24 10.0.0.1); [ "$b" = "$(same)" ] && _p "$L: another word than STAGING changes nothing" || _f "$L: confirm" "$o"
  o=$(S make staging.shop.example 10.0.0.99/24 10.0.0.1 --yes); r=$?; E="$T/vm/etc/wp-install"
  { [ $r = 0 ] && ! grep -rq SECRET "$T/vm" && [ -s "$E/staging" ] && [ -s "$T/vm/home/wpuser/wp/secrets/staging" ]; } && _p "$L: production's off-site, Hive, heartbeat and mail are gone; the copy is marked" || _f "$L: secrets" "$r $o $(grep -rl SECRET "$T/vm")"
  { grep -q 'WP_HOME","https://staging.shop.example"' "$E/wp-run-extra.env" && grep -q '"https://staging.shop.example/a"' "$E/wp-run-extra.env" && grep -q '"shop.example.org"' "$E/wp-run-extra.env" && grep -q '^WP_DOMAIN="staging.shop.example"$' "$E/vars.sh" && grep -q 'eshop.example.net' "$E/vars.sh"; } && _p "$L: the site's address is the copy's, look-alike names are left" || _f "$L: domain" "$(cat "$E/vars.sh" "$E/wp-run-extra.env")"
  i="$T/vm/etc/network/interfaces"; { grep -q '^        address 10.0.0.99/24$' "$i" && ! grep -q netmask "$i" && grep -q 'gateway 10.0.0.1' "$i" && grep -q 'iface lo inet loopback' "$i" && [ "$(cat "$T/vm/etc/hostname")" = staging ] && [ -s "$T/vm/etc/ssh/ssh_host_ed25519_key" ] && ! grep -qx old "$T/vm/etc/ssh/ssh_host_ed25519_key"; } && _p "$L: its own address, name and SSH keys" || _f "$L: network" "$(cat "$i")"
  { grep -q 'podman rm -f wazuh-agent' "$T/calls" && grep -q 'wasp-wp-run.sh --image wordpress:x' "$T/calls" && grep -q 'wp-rotate-secrets.sh salts' "$T/calls" && [ "$(grep -c 'search-replace' "$T/calls")" = 4 ]; } && _p "$L: SIEM agent gone, container made again, new login keys, links rewritten" || _f "$L: calls" "$(cat "$T/calls")"
  S check >/dev/null && echo x > "$E/offsite.conf" && ! S check >/dev/null && _p "$L: check: quiet, and says when an off-site setting is back" || _f "$L: check" "$(S check)"
  S make other.example 10.0.0.98/24 10.0.0.1 --yes >/dev/null && _f "$L: made twice" || _p "$L: not twice"
}
_suite host sh "$PATH"
BB="${BUSYBOX:-$(command -v busybox || true)}"
if [ -n "$BB" ]; then mkdir -p "$T/bb"; for a in $("$BB" --list); do ln -sf "$BB" "$T/bb/$a"; done; _suite busybox "$T/bb/sh" "$T/bb:$PATH"; else _f "BusyBox not found"; fi
n=0; for f in wp-cron-run wp-notify wasp-offsite-backup wasp-hive-report; do grep -q '/etc/wp-install/staging' "$REPO/payload/bin/$f.sh" && n=$((n+1)); done; [ $n = 4 ] && _p "scheduled jobs, mail, off-site and Hive look for the marker" || _f "marker not looked for" "$n of 4"

if [ -n "${WASP_TEST_WP:-}" ] && [ -n "${WASP_TEST_WPCLI:-}" ] && command -v mariadbd >/dev/null 2>&1 && unshare -m true 2>/dev/null; then
  W="$T/wp"; cp -a "$WASP_TEST_WP" "$W"; rm -f "$W/wp-config.php"; mkdir -p "$W/wp-content/mu-plugins" "$T/private"
  mariadb-install-db --no-defaults --datadir="$T/db" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
  mariadbd --no-defaults --datadir="$T/db" --socket="$T/m.sock" --skip-networking --user=root >"$T/db.log" 2>&1 & echo $! > "$T/pids"
  for _ in $(seq 40); do mariadb --no-defaults -S "$T/m.sock" -u root -e 'CREATE DATABASE IF NOT EXISTS w' 2>/dev/null && break; sleep 0.5; done
  C() { php -d display_errors=0 -d error_log="$T/err" "$WASP_TEST_WPCLI" --allow-root --path="$W" "$@" 2>/dev/null; }
  C config create --dbname=w --dbuser=root --dbhost="localhost:$T/m.sock" --skip-check >/dev/null; C core install --url=http://s.example --title=x --admin_user=a --admin_password=b --admin_email=a@s.example --skip-email >/dev/null
  cp "$REPO/payload/mu-plugins/12-wasp-staging.php" "$W/wp-content/mu-plugins/"
  cat > "$T/q.php" <<'PHP'
<?php $m = wp_mail('a@b.example', 'Your order', 'x') ? 1 : 0; $e = is_wp_error($r = wp_remote_get('https://api.pay.example/v1', ['timeout' => 1])) ? $r->get_error_code() : 'sent';
echo "mail=$m call=$e public=", get_option('blog_public'), "\n";
PHP
  cat > "$T/n.sh" <<SH
#!/bin/sh
mount --make-rprivate /; mkdir -p /var/www; mount -t tmpfs t /var/www; mkdir /var/www/private; [ "\$1" = live ] || echo x > /var/www/private/staging
php -d display_errors=0 -d error_log="$T/err" "$WASP_TEST_WPCLI" --allow-root --path="$W" eval-file "$T/q.php" 2>/dev/null
SH
  o=$(unshare -m sh "$T/n.sh" staging); [ "$o" = "mail=1 call=wasp_staging public=0" ] && grep -q 'mail not sent: Your order' "$T/err" && _p "real WordPress, staging: mail is swallowed and logged, no call goes out, hidden from Google" || _f "mu-plugin staging" "$o"
  o=$(unshare -m sh "$T/n.sh" live); printf '%s' "$o" | grep -q "call=http_request_failed public=1" && _p "real WordPress, live: the same plugin does nothing" || _f "mu-plugin live" "$o"
fi
echo "  staging: ${PASS} passed, ${FAIL} failed"; [ "$FAIL" = 0 ]
