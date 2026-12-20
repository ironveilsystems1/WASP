#!/bin/sh
# 07-openrc-services.sh — part of install-wordpress.sh (Stage 2 on the VM).
# Creates the mariadb-container and wp-container OpenRC service definitions.
# Sourced by install-wordpress.sh in order -- do not run this file directly;
# it depends on variables and helper functions (ts/ok/warn/PRUN, vars.sh
# contents, PAYLOAD_DIR, etc.) that the dispatcher and earlier stages set up.

ts "Creating mariadb-container service"
# v8 (production fail-closed toggle): choose the nftables dependency strength
# by deployment profile. standard = "use" (soft): ordering is enforced when
# both are enabled, but a firewall problem can't stop the DB from coming up —
# availability first, matching lab/staging expectations. production = "need"
# (hard): if nftables fails to start, MariaDB does not start, and because
# wp-container needs mariadb-container and crowdsec needs wp-container, the
# whole publicly-exposed stack stays down rather than running unprotected —
# fail-closed security. DEPLOYMENT_PROFILE was sourced from vars.sh near the
# top of this installer. Only this service needs the toggle; the dependency
# propagates transitively to wp-container and crowdsec-container.
if [ "${DEPLOYMENT_PROFILE:-production}" = "production" ]; then
  NFT_SVC_DEP="need nftables"
else
  NFT_SVC_DEP="use nftables"
fi
sed -e "s|__DB_IMAGE__|${DB_IMAGE}|g" -e "s|__NFT_SVC_DEP__|${NFT_SVC_DEP}|g" \
  "${PAYLOAD_DIR}/templates/init.d-mariadb-container.tmpl" > /etc/init.d/mariadb-container
chmod +x /etc/init.d/mariadb-container
rc-update add mariadb-container default 2>/dev/null || true
ok "mariadb-container service registered"

# ── OpenRC: wp-container ──────────────────────────────────────────────────────
ts "Creating wp-container service"
# The mounts (headers.load, the 8G .htaccess, remoteip.conf when a trusted
# proxy was configured, GeoIP's when the image is the GeoIP build) are decided
# by wasp-wp-run.sh when the container is created, not baked in here.
cat > /etc/init.d/wp-container << ORCSVC_WP
#!/sbin/openrc-run
name="wp-container"
description="WordPress Apache (rootful Podman, wp-front, port 80)"
# Install-time snapshot — used only as a fallback if /etc/wp-install/
# pinned.env can't be read when this service needs to recreate the
# container from scratch (see start(), below).
WP_IMAGE="${WP_IMAGE}"

depend() {
  need net mariadb-container
  after sysfs mariadb-container
}

start() {
  ebegin "Starting WordPress"
  # Wait for MariaDB to ACCEPT CONNECTIONS, not merely to have started.
  #
  # "need mariadb-container" makes OpenRC wait for that service, and podman
  # start returns as soon as the container is running -- which is 20-60s
  # before MariaDB is ready. A live VM was observed at
  # "mariadb Up 22 minutes (starting)".
  #
  # WordPress reconnects per request, so this is usually self-healing and the
  # visible symptom is "Error establishing a database connection" for the
  # first minute after a reboot. That is a message which sends people looking
  # for a database fault that does not exist, and it appears at exactly the
  # moment someone is checking whether the reboot worked.
  #
  # 60s cap, then start anyway: if MariaDB is genuinely broken, a WordPress
  # container that is up and erroring is more diagnosable than one that never
  # started, and the health checks will report the real problem.
  #
  # 10.28: ready means WordPress could connect -- its own user, its database,
  # InnoDB answering -- not that root's ping answers, which it does first.
  # mariadb-health-check.sh --wait checks exactly that, for up to 120s. The
  # ping loop below is kept for a VM whose tool predates it, and passes at
  # once when the wait above has.
  if [ -x /usr/local/bin/mariadb-health-check.sh ] && grep -q -- '--wait' /usr/local/bin/mariadb-health-check.sh 2>/dev/null; then
    /usr/local/bin/mariadb-health-check.sh --wait "\${WASP_DB_WAIT:-120}" >/dev/null 2>&1 \
      || einfo "MariaDB not ready for WordPress after \${WASP_DB_WAIT:-120}s — starting anyway; check: mariadb-health-check.sh"
  fi
  _wait=0
  while [ \$_wait -lt 60 ]; do
    if podman exec mariadb sh -c \
         'mariadb-admin ping --silent -uroot -p"\$MARIADB_ROOT_PASSWORD" 2>/dev/null || \
          mariadbd-admin ping --silent -uroot -p"\$MARIADB_ROOT_PASSWORD" 2>/dev/null' \
         >/dev/null 2>&1; then
      break
    fi
    sleep 3
    _wait=\$(( _wait + 3 ))
  done
  [ \$_wait -ge 60 ] && einfo "MariaDB not ready after 60s — starting anyway; check: mariadb-health-check.sh"
  export PODMAN_IGNORE_CGROUPSV1_WARNING=1
  lsmod | grep -q '^overlay' || modprobe overlay 2>/dev/null || true
  lsmod | grep -q '^fuse'    || modprobe fuse    2>/dev/null || true
  if [ "\$(stat -fc %T /sys/fs/cgroup 2>/dev/null)" != "cgroup2fs" ] \\
     && [ "\$(stat -fc %T /sys/fs/cgroup 2>/dev/null)" != "UNKNOWN" ]; then
    mountpoint -q /sys/fs/cgroup 2>/dev/null && umount /sys/fs/cgroup 2>/dev/null
    mount -t cgroup2 cgroup2 /sys/fs/cgroup 2>/dev/null
  fi
  mount --make-shared / 2>/dev/null || true
  if podman container exists wordpress 2>/dev/null; then
    podman start wordpress >/dev/null
    _rc=\$?
    # Fix uploads ownership after every start (entrypoint creates dirs as root)
    [ "\$_rc" = 0 ] && sleep 3 && { podman exec wordpress chown -R www-data:www-data /var/www/html/wp-content >/dev/null 2>&1 || true; }
  else
    podman rm -f wordpress 2>/dev/null || true
    # Prefer the live pin over the install-time WP_IMAGE snapshot above —
    # same rationale as mariadb-container — but ONLY when WP_IMAGE isn't
    # already a locally-built GeoIP image (localhost/wordpress-geoip:...):
    # a GeoIP layer has no upstream registry digest of its own to
    # reconstruct from pinned.env (WP_DIGEST there is always the upstream
    # wordpress image, not the local GeoIP build). Recreating from the
    # existing GeoIP tag as-is is still correct here; re-run
    # wp-geoip-setup.sh afterwards if you want it rebuilt on a newer base.
    _WP_RUN_IMAGE="\$WP_IMAGE"
    case "\$WP_IMAGE" in
      localhost/wordpress-geoip:*) : ;;
      *)
        if [ -f /etc/wp-install/pinned.env ]; then
          . /etc/wp-install/pinned.env
          [ -n "\$WP_DIGEST" ] && _WP_RUN_IMAGE="docker.io/wordpress@\${WP_DIGEST}"
        fi
        ;;
    esac
    # 10.45: created by wasp-wp-run.sh, the one definition stage 06,
    # wp-geoip-setup.sh and update.sh also use. This service had its own copy
    # (a third, then a fourth): a doubled backslash from the remoteip mount cut
    # its podman run short, its output went to /dev/null, eend reported the
    # network-connect line's success, and it had none of GeoIP's mounts. So a
    # rebuild through here (a database password rotation, a removed container)
    # took the site down and said it was running. Errors now reach the screen
    # and OpenRC gets podman's own exit status.
    /usr/local/bin/wasp-wp-run.sh --image "\$_WP_RUN_IMAGE"
    _rc=\$?
  fi
  eend \$_rc
}

stop() {
  ebegin "Stopping WordPress"
  podman stop wordpress >/dev/null 2>&1
  eend \$?
}
ORCSVC_WP
chmod +x /etc/init.d/wp-container
rc-update add wp-container default 2>/dev/null || true
ok "wp-container service registered"

# ── WP-Cron runner ─────────────────────────────────────────────────────────────
install -m 0755 "${PAYLOAD_DIR}/bin/wp-cron-run.sh" /usr/local/bin/wp-cron-run.sh
chmod +x /usr/local/bin/wp-cron-run.sh
ok "wp-cron-run.sh installed"

# ── Update script ─────────────────────────────────────────────────────────────
