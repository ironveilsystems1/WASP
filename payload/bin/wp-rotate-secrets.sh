#!/bin/sh
# =============================================================================
# wp-rotate-secrets.sh — rotate credentials across every place they live
# =============================================================================
#   wp-rotate-secrets.sh status         what can be rotated, and from here
#   wp-rotate-secrets.sh salts          WordPress salts only (fast, safe)
#   wp-rotate-secrets.sh db             database application password
#   wp-rotate-secrets.sh smtp [pass]    SMTP password (you supply the new one;
#                                       prompted for when omitted)
#   wp-rotate-secrets.sh all            salts + db (NOT smtp — needs the relay's)
#
# WHY THIS EXISTS
#
# The incident playbook says "rotate every credential." Until now it provided
# no way to do it, so the one moment rotation matters most — just after a
# compromise — is the moment an operator is hand-editing config files under
# pressure, across the several places each secret is stored, hoping they
# caught them all. A missed copy means either a broken site or a credential
# the attacker still holds.
#
# THE HARD PART IS THAT A SECRET LIVES IN MORE THAN ONE PLACE
#
# The database password is in /etc/wordpress/env and wp.env, in the MariaDB
# user's grant, and is read by WordPress from its container's environment.
# Rotating it means changing MariaDB and the environment IN THE RIGHT ORDER,
# or the running WordPress loses its database mid-request. This does that in an
# order that keeps the site up, verifies the new credential works before
# committing, and puts the old one back if it does not.
#
# WHAT IT DELIBERATELY WILL NOT ROTATE
#
# The age backup key. Rotating it makes every existing encrypted backup
# permanently unreadable, because they were encrypted to the old public key.
# That is not a rotation, it is throwing away your history, and it needs a
# re-encryption workflow this script does not pretend to provide. `status`
# explains it; nothing here touches it.
# =============================================================================
set -u

if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
[ -r /etc/wp-install/vars.sh ] && . /etc/wp-install/vars.sh

ENVF=/etc/wordpress/env
WPENVF=/etc/wordpress/wp.env
WP_ENV_FILE=$WPENVF
[ -r "$WP_ENV_FILE" ] || WP_ENV_FILE=$ENVF
SECRETS="${WASP_SECRETS_DIR:-/home/wpuser/wp/secrets}"
BACKUP_DIR="${WASP_ROTATE_BACKUP_DIR:-/root/.rotate-backups}"

_ok()   { printf '  \033[32m✔\033[0m  %s\n' "$1"; }
_bad()  { printf '  \033[31m✗\033[0m  %s\n' "$1" >&2; }
_warn() { printf '  \033[33m⚠\033[0m  %s\n' "$1"; }
_note() { printf '     %s\n' "$1"; }
_hdr()  { printf '\n\033[1m%s\033[0m\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n' "$1"; }

# Strong, shell-safe password: no quotes, backslashes or characters that need
# escaping in an env file or a SQL statement. 32 chars from a safe alphabet.
_newpass() {
  tr -dc 'A-Za-z0-9_.-' < /dev/urandom | head -c 32
  echo
}

# wp.env is derived from env, so the two cannot disagree.
_sync_wp_env() {
  ( umask 077; grep '^WORDPRESS_' "$ENVF" > "${WPENVF}.tmp" ) \
    && mv -f "${WPENVF}.tmp" "$WPENVF"
}

# Back to the password from the snapshot, in both places (uses _ts and _user).
_undo_db() {
  cat "${BACKUP_DIR}/env.${_ts}" > "$ENVF"
  _sync_wp_env
  _old=$(sed -n 's/^WORDPRESS_DB_PASSWORD=//p' "$ENVF" | head -1)
  printf "ALTER USER '%s'@'%%' IDENTIFIED BY '%s'; FLUSH PRIVILEGES;\n" "$_user" "$_old" | _mdb 2>/dev/null
  _note "Restored the previous password in both places."
}

_mdb() { # run SQL from stdin as root inside the container
  podman exec -i mariadb sh -c 'exec mariadb -u root -p"$MARIADB_ROOT_PASSWORD"'
}

# wp-cli runs in its OWN container: the official wordpress:*-apache image does
# NOT ship wp-cli, so `podman exec wordpress wp ...` fails with "wp: not found".
# This shares the running container's network and env-file so wp-config resolves
# exactly as it does for the site itself.
_wpcli_image() {
  _wi=$(sed -n 's/^WPCLI_IMAGE=//p' /etc/wp-install/pinned.env 2>/dev/null | tr -d '"' | head -1)
  [ -n "$_wi" ] || _wi="docker.io/library/wordpress:cli"
  printf '%s' "$_wi"
}
_wp() {
  # Read-only when the code is locked (10.78). Words on purpose.
  # shellcheck disable=SC2046
  podman run --rm \
    --network "container:wordpress" \
    --user 33:33 \
    --env-file "$WP_ENV_FILE" \
    -e WORDPRESS_DB_HOST=mariadb:3306 \
    $(/usr/local/bin/wasp-wp-run.sh --cli-mounts -- "$@" 2>/dev/null || echo "-v /home/wpuser/wp/html:/var/www/html") \
    "$(_wpcli_image)" wp --path=/var/www/html "$@" 2>/dev/null
}

_snapshot() {
  mkdir -p "$BACKUP_DIR"; chmod 700 "$BACKUP_DIR"
  _ts=$(date -u +%Y%m%d-%H%M%S)
  [ -f "$ENVF" ] && cp "$ENVF" "${BACKUP_DIR}/env.${_ts}"
  [ -f "${SECRETS}/smtp.ini" ] && cp "${SECRETS}/smtp.ini" "${BACKUP_DIR}/smtp.ini.${_ts}"
  echo "$_ts"
}

case "${1:-status}" in

status)
  _hdr "Credential rotation"
  echo "  Rotatable from here:"
  _ok "WordPress salts     — wp-rotate-secrets.sh salts   (instant, logs everyone out)"
  _ok "Database password   — wp-rotate-secrets.sh db      (kept in sync across env + MariaDB)"
  _ok "SMTP password       — wp-rotate-secrets.sh smtp        (prompts; change it at the relay first)"
  echo ""
  echo "  Rotate at the PROVIDER, then update here:"
  _note "CTI / Wordfence keys — regenerate in their console, then re-run the"
  _note "  set-key command. They are external; this VM only holds a copy."
  echo ""
  _warn "NOT rotatable without re-encrypting your backups:"
  _note "The age backup key. Every off-VM backup was encrypted to the current"
  _note "public key; a new key cannot read them. Rotating it discards your"
  _note "backup history. If you must, generate a new key, KEEP THE OLD ONE to"
  _note "read old backups, and switch new backups to the new recipient by hand."
  echo ""
  echo "  After a compromise, the right order is:"
  _note "1. wp-rotate-secrets.sh all      (salts + database)"
  _note "2. wp-rotate-secrets.sh smtp  (prompts; change it at the relay first)"
  _note "3. Reset every WordPress admin password:  wp-forensics.sh admins"
  _note "4. Regenerate provider API keys in their consoles"
  ;;

salts)
  _hdr "Rotating WordPress salts"
  # The cheap, always-safe one. Invalidates every session, which after a
  # compromise is exactly what you want -- a stolen auth cookie stops working.
  if _wp config shuffle-salts >/dev/null 2>&1; then
    _ok "Salts regenerated"
    _note "Every logged-in session is now invalid, including any an attacker held."
    _note "Legitimate users simply log in again."
  else
    _bad "Could not shuffle salts — is wp-config.php writable by the container?"
    exit 1
  fi
  ;;

db)
  _hdr "Rotating the database password"
  [ -f "$ENVF" ] || { _bad "No ${ENVF} — cannot locate the credential"; exit 1; }
  _user=$(sed -n 's/^WORDPRESS_DB_USER=//p' "$ENVF" | head -1)
  _name=$(sed -n 's/^WORDPRESS_DB_NAME=//p' "$ENVF" | head -1)
  [ -n "$_user" ] || { _bad "Could not read WORDPRESS_DB_USER from ${ENVF}"; exit 1; }

  _new=$(_newpass)
  _ts=$(_snapshot)
  _note "Rotating password for DB user '${_user}'. Snapshot: ${_ts}"

  # ORDER MATTERS. Change MariaDB first, then the environment, then restart
  # WordPress so it picks up the new value. Between the grant and the restart,
  # the running WordPress still holds a live connection with the OLD password
  # (MySQL does not drop existing connections on password change), so the site
  # keeps serving until the clean restart.
  # The statement goes over stdin. As an argument the new password would sit in
  # the host's process list, which is exactly the secret this is replacing.
  if printf "ALTER USER '%s'@'%%' IDENTIFIED BY '%s'; FLUSH PRIVILEGES;\n" "$_user" "$_new" | _mdb 2>/dev/null; then
    _ok "MariaDB password changed"
  else
    _bad "Could not change the MariaDB password. Nothing else was touched."
    exit 1
  fi

  # Update the environment file atomically.
  _tmp=$(mktemp)
  sed "s#^WORDPRESS_DB_PASSWORD=.*#WORDPRESS_DB_PASSWORD=${_new}#; s#^MARIADB_PASSWORD=.*#MARIADB_PASSWORD=${_new}#" \
    "$ENVF" > "$_tmp" && cat "$_tmp" > "$ENVF" && rm -f "$_tmp"
  _sync_wp_env
  _ok "Environment files updated"

  # Verify BEFORE declaring success: can a fresh connection authenticate with
  # the new password? If not, roll everything back.
  _check=$(printf '%s\n' "$_new" | podman exec -i mariadb sh -c \
    'IFS= read -r p; MYSQL_PWD="$p"; export MYSQL_PWD
     mariadb -u "$1" -e "SELECT 1;" "$2" 2>/dev/null && echo OK' _ "$_user" "$_name" 2>/dev/null)
  if [ "$_check" != "OK" ] && ! printf '%s' "$_check" | grep -q OK; then
    _bad "The new password does not authenticate. Rolling back."
    _undo_db
    exit 1
  fi
  _ok "New password authenticates"

  # Recreated, not restarted. wp-config.php reads the password from the
  # container's environment, and `podman restart` keeps the environment the
  # container was created with, so a restarted site kept the OLD password and
  # could not reach its database. The old check missed that: wp-cli reads the
  # env file, so it had the new password and passed while the site was down.
  _note "Recreating WordPress so it picks up the new credential…"
  rc-service wp-container stop >/dev/null 2>&1 || true
  # --depend: a WP-CLI job (the site's own scheduled tasks, every five minutes)
  # shares WordPress's network, and Podman will not remove a container another
  # one depends on. The error went to /dev/null, the OLD container was started
  # again with the OLD password, and the site was down until something else
  # recreated it (10.61, found on a test VM).
  _rmsg=$(podman rm -f --depend wordpress 2>&1 >/dev/null)
  if podman container exists wordpress 2>/dev/null; then
    _bad "The running WordPress could not be replaced. Putting the old password back."
    [ -n "$_rmsg" ] && _note "Podman said: $_rmsg"
    _undo_db
    rc-service wp-container start >/dev/null 2>&1 || true
    exit 1
  fi
  rc-service wp-container start >/dev/null 2>&1 || true
  _wpup=0
  for _try in 1 2 3 4 5 6 7 8 9 10 11 12; do
    if /usr/local/bin/wp-health-check.sh wordpress 80 >/dev/null 2>&1; then
      _wpup=1; break
    fi
    sleep 5
  done
  if [ "$_wpup" = 1 ]; then
    _ok "WordPress reconnected with the new password"
  else
    _bad "WordPress did not come back within a minute."
    _note "Check: podman logs --tail 30 wordpress"
    _note "Then:  /usr/local/bin/wp-health-check.sh wordpress 80"
    exit 1
  fi
  echo ""
  _ok "Database password rotated. Old snapshot kept at ${BACKUP_DIR}/env.${_ts}"
  logger -t wasp-rotate "database password rotated"
  ;;

smtp)
  _hdr "Rotating the SMTP password"
  # SMTP is different: the password is owned by the mail relay, not by this VM.
  # We cannot generate it -- the operator changes it at the provider and gives
  # us the new value to store. Generating one here would just break mail.
  #
  # BUG FIX (10.16): this used to sed `^password=` and `^AuthPass=` -- msmtp's
  # and an old PHPMailer config's names. WASP's smtp.ini has neither: it holds
  # `pass_b64 = <base64>`. The sed matched nothing, the file was rewritten
  # unchanged, and the command printed ✔. The site kept authenticating with
  # the OLD password, failed every login, and the relay's brute-force guard
  # banned the whole premises -- every site behind that address lost mail.
  # The sed replacement was also unsafe on its own terms: `&` and `#` in a
  # password are special there.
  #
  # Now: the value is base64-encoded (so no character in it is special to
  # anything), the one pass_b64 line is replaced, the result is decoded back
  # and compared before it is kept, and the old file is restored if not.
  #
  # The password may be given as an argument (compatible with earlier
  # releases) but is better typed at the prompt: an argument is visible in
  # `ps` while this runs and lands in the shell history.
  _new="${2:-}"
  _f="${SECRETS}/smtp.ini"
  if [ ! -f "$_f" ]; then
    if [ -f "${SECRETS}/smtp.php" ]; then
      _bad "This VM still has the legacy smtp.php. Migrate it, which also sets the password:"
      _note "  wp-mail.sh setup"
    else
      _bad "No ${_f} — mail was never configured. Set it up with:"
      _note "  wp-mail.sh setup"
    fi
    exit 1
  fi
  grep -qE '^[[:space:]]*pass_b64[[:space:]]*=' "$_f" || {
    _bad "${_f} has no pass_b64 line — it was not written by wp-mail.sh setup."
    _note "Re-create it (it asks for every value):  wp-mail.sh setup"
    exit 1; }
  if [ -z "$_new" ]; then
    if [ -t 0 ]; then
      _note "Change it at your mail relay FIRST, then enter the new value here."
      printf '  New SMTP password for %s: ' \
        "$(sed -n 's/^[[:space:]]*user[[:space:]]*=[[:space:]]*//p' "$_f" | head -1)"
      stty -echo 2>/dev/null; IFS= read -r _new; stty echo 2>/dev/null; echo
      printf '  Again: '
      stty -echo 2>/dev/null; IFS= read -r _new2; stty echo 2>/dev/null; echo
      [ "$_new" = "$_new2" ] || { _bad "The two entries differ. Nothing changed."; exit 1; }
    fi
    if [ -z "$_new" ]; then
      _bad "Supply the new password: run this at a terminal and type it when asked."
      _note "Change it at your mail relay FIRST, then store the new value here."
      _note "Unlike the database password, this one is owned by the relay, not"
      _note "by this VM — so it cannot be generated locally."
      exit 1
    fi
  fi
  _ts=$(_snapshot)
  _b64=$(printf '%s' "$_new" | base64 | tr -d '\n')
  _tmp=$(mktemp) || exit 1
  # base64 is [A-Za-z0-9+/=]: nothing in it is special to awk -v.
  awk -v b="$_b64" '
    /^[[:space:]]*pass_b64[[:space:]]*=/ { if (!done) { print "pass_b64 = " b; done = 1 }; next }
    { print }' "$_f" > "$_tmp"
  _back=$(sed -n 's/^[[:space:]]*pass_b64[[:space:]]*=[[:space:]]*//p' "$_tmp" | head -1 | base64 -d 2>/dev/null)
  if [ "$_back" != "$_new" ]; then
    rm -f "$_tmp"
    _bad "The stored value did not decode back to what you entered. Nothing changed."
    exit 1
  fi
  # In place: smtp.ini is read through a bind mount.
  cat "$_tmp" > "$_f"; rm -f "$_tmp"
  chmod 440 "$_f"
  chown root:33 "$_f" 2>/dev/null || chown root:www-data "$_f" 2>/dev/null || true
  podman exec wordpress sh -c 'command -v php >/dev/null && php -r "opcache_reset();" 2>/dev/null' >/dev/null 2>&1 || true
  _ok "SMTP password stored and read back (snapshot ${_ts})"
  _note "Verify delivery end to end — the relay is the only judge of a password:"
  _note "  wp-mail.sh test you@example.com"
  _note "A wrong password is a failed login at the relay. Repeated, most relays"
  _note "ban the sending address — and every site behind it."
  logger -t wasp-rotate "SMTP password rotated"
  ;;

all)
  "$0" salts
  "$0" db
  echo ""
  _warn "SMTP was NOT rotated — it needs the new value from your relay."
  _note "  wp-rotate-secrets.sh smtp     (prompts for it)"
  _warn "WordPress admin passwords were NOT rotated — do those in wp-admin, or:"
  _note "  wp-forensics.sh admins   # then reset each"
  ;;

*) sed -n '4,10p' "$0" ;;
esac
