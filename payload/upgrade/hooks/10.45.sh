#!/bin/sh
# step: the wp-container service creates WordPress through wasp-wp-run.sh, says when that fails, and keeps GeoIP's mounts; the installer's wp-config copy leaves the web root; registries.conf in Podman 6's format
#
# Run by wasp-upgrade.sh, once, when a VM passes 10.45. /etc/init.d/wp-container
# was written at build time and is not replaced by an upgrade. Its own copy of
# `podman run` had three faults, found when a database password rotation had it
# create the container again on the first 10.44 install:
#   * on every VM with a trusted proxy, a doubled backslash from the remoteip
#     mount ended the run line early: podman ran with no image and the site
#     stayed down;
#   * podman's output went to /dev/null and eend reported the last line's
#     success, so OpenRC said WordPress was running;
#   * it had none of GeoIP's mounts, so a GeoIP site came back with country
#     filtering silently off.
# This replaces that run line (and the wp-db connect after it) with
# wasp-wp-run.sh, the one definition stage 06, wp-geoip-setup.sh and update.sh
# use, and has eend report what podman returned. A running container is not
# touched: the service only creates one when none exists. Safe to repeat; the
# previous file is kept beside it.
#
# Also: the installer kept a copy of wp-config.php beside it as
# wp-config.php.pre-inject, with the database password in it, in the web root.
# The 8G rules refuse any address containing "wp-config.php", but the file
# does not belong there: it moves to /etc/wp-install/ (0600). Its password is
# the one still in use only if it was never rotated: wp-rotate-secrets.sh db.
_R="${WASP_ROOT:-}"
_PRE="$_R/home/wpuser/wp/html/wp-config.php.pre-inject"
if [ -f "$_PRE" ]; then
  mkdir -p "$_R/etc/wp-install"
  if mv "$_PRE" "$_R/etc/wp-install/wp-config.php.pre-inject" && chmod 600 "$_R/etc/wp-install/wp-config.php.pre-inject"; then
    echo "moved wp-config.php.pre-inject out of the web root to /etc/wp-install/ (it holds the database password: consider wp-rotate-secrets.sh db)"
  else
    echo "could not move wp-config.php.pre-inject out of the web root; move it by hand: $_PRE"
  fi
fi

# And: registries.conf as WASP wrote it before 10.45 is the v1 format, which
# Podman 6 (Alpine 3.25) refuses, so every pull fails once the VM moves to
# 3.25. Only the file exactly as WASP wrote it is rewritten.
_REG="$_R/etc/containers/registries.conf"
if [ -f "$_REG" ] && grep -q '^\[registries.search\]$' "$_REG" \
   && [ "$(grep -cv '^\[registries.search\]$\|^registries = \["docker.io"\]$\|^\[registries.insecure\]$\|^registries = \[\]$\|^$' "$_REG")" = 0 ]; then
  cp -p "$_REG" "${_REG}.bak-10.45" \
    && printf 'unqualified-search-registries = ["docker.io"]\n' > "$_REG" \
    && echo "registries.conf rewritten in the v2 format Podman 6 requires (previous file: registries.conf.bak-10.45)"
elif [ -f "$_REG" ] && grep -q '^\[registries.search\]' "$_REG"; then
  echo "registries.conf is in the v1 format Podman 6 refuses, and was edited here; left alone: rewrite it as unqualified-search-registries = [\"docker.io\"]"
fi

SVC="$_R/etc/init.d/wp-container"
[ -f "$SVC" ] || { echo "no wp-container service here; skipped"; exit 0; }
if grep -q 'wasp-wp-run.sh --image' "$SVC"; then
  echo "already creates WordPress through wasp-wp-run.sh; nothing to do"
  exit 0
fi
grep -q '^[[:space:]]*podman run -d --name wordpress' "$SVC" \
  && grep -q 'podman network connect --ip 10.89.20.3 wp-db wordpress' "$SVC" \
  || { echo "wp-container does not have the expected podman run; left alone (see CHANGELOG 10.45)"; exit 0; }
# The image variable the service resolves: _WP_RUN_IMAGE since the pinned
# digest was preferred, WP_IMAGE before that.
if grep -q '_WP_RUN_IMAGE=' "$SVC"; then _img='$_WP_RUN_IMAGE'; else _img='$WP_IMAGE'; fi
_bak="${SVC}.bak-10.45"
cp -p "$SVC" "$_bak" || { echo "could not back up $SVC; left alone"; exit 1; }
_tmp="${SVC}.tmp.$$"
awk -v img="$_img" '
  # The exists branch: keep podman start'"'"'s own status.
  /^[[:space:]]*podman start wordpress >\/dev\/null 2>&1$/ && !s {
    print "    podman start wordpress >/dev/null"
    print "    _rc=$?"
    s = 1; next
  }
  /^[[:space:]]*sleep 3 && podman exec wordpress chown -R www-data:www-data \/var\/www\/html\/wp-content >\/dev\/null 2>&1 \|\| true$/ {
    print "    [ \"$_rc\" = 0 ] && sleep 3 && { podman exec wordpress chown -R www-data:www-data /var/www/html/wp-content >/dev/null 2>&1 || true; }"
    next
  }
  /^[[:space:]]*podman run -d --name wordpress/ && !r { skip = 1; r = 1 }
  skip {
    if ($0 ~ /podman network connect --ip 10\.89\.20\.3 wp-db wordpress/) {
      print "    # 10.45 (upgrade step): created by wasp-wp-run.sh, the one definition of"
      print "    # this container; its errors reach the screen and eend gets its status."
      print "    /usr/local/bin/wasp-wp-run.sh --image \"" img "\""
      print "    _rc=$?"
      skip = 0
    }
    next
  }
  /^[[:space:]]*eend \$\?$/ && r && !e { sub(/\$\?/, "${_rc:-$?}"); e = 1 }
  { print }
' "$SVC" > "$_tmp" || { rm -f "$_tmp"; echo "could not rewrite $SVC; left alone"; exit 1; }
if ! sh -n "$_tmp" 2>/dev/null || ! grep -q 'wasp-wp-run.sh --image' "$_tmp" || grep -q 'podman run -d --name wordpress' "$_tmp"; then
  rm -f "$_tmp"; echo "the rewritten service did not come out right; left alone (previous file kept: ${_bak##*/})"; exit 1
fi
cat "$_tmp" > "$SVC"; rm -f "$_tmp"
echo "wp-container now creates WordPress through wasp-wp-run.sh and reports a failure (previous file: ${_bak##*/})"
exit 0
