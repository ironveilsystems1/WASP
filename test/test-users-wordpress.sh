#!/usr/bin/env bash
# =============================================================================
# test-users-wordpress.sh — wasp-users.sh against a real WordPress (10.33)
# =============================================================================
#
# Getting someone back into the site touches the parts of WordPress that are
# easiest to get silently wrong: user meta keys that, typed wrong, delete
# nothing; transients keyed by a hash of address and name; the Two Factor
# plugin's own state. So this runs the real tool against a real WordPress, the
# real login guard and MFA enforcement mu-plugins, and (WASP_TEST_TWOFACTOR) the
# real Two Factor plugin, and checks the result in the database, not the output.
#
#   WASP_TEST_WP=<WordPress checkout>  WASP_TEST_WPCLI=<wp-cli.phar>
#   WASP_TEST_TWOFACTOR=<two-factor plugin checkout>   optional, recommended
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo ""
echo "Account help (wasp-users.sh) on real WordPress"
WPSRC="${WASP_TEST_WP:-}"; WPCLI="${WASP_TEST_WPCLI:-}"; TF="${WASP_TEST_TWOFACTOR:-}"
if [ -z "$WPSRC" ] || [ ! -f "$WPSRC/wp-load.php" ] || [ -z "$WPCLI" ] || [ ! -f "$WPCLI" ] \
   || ! command -v mariadbd >/dev/null 2>&1 || ! php -m | grep -qi mysqli || ! command -v jq >/dev/null 2>&1; then
  echo "  SKIPPED: set WASP_TEST_WP=<WordPress checkout> and WASP_TEST_WPCLI=<wp-cli.phar>; needs mariadbd, php-mysqli and jq"
  exit 0
fi
[ "$(id -u)" = 0 ] || { echo "  SKIPPED: wasp-users.sh runs as root"; exit 0; }
# 10.34: Two Factor 0.17.0 needs WordPress 7.0; on 6.8.3 it does not activate
# and every Two Factor case failed with no hint why (the 10.33 CI step).
if [ -n "$TF" ] && [ -f "$TF/two-factor.php" ]; then
  _need=$(sed -n 's/^[ *]*Requires at least:[[:space:]]*\([0-9.]*\).*/\1/p' "$TF/two-factor.php" | head -1)
  _have=$(sed -n "s/^\$wp_version = '\([0-9.]*\)'.*/\1/p" "$WPSRC/wp-includes/version.php" | head -1)
  if [ -n "$_need" ] && [ -n "$_have" ] && [ "$(printf '%s\n%s\n' "$_need" "$_have" | sort -V | head -1)" != "$_need" ]; then
    _f "Two Factor needs WordPress ${_need}; WASP_TEST_WP is ${_have}" "use a WordPress ${_need} or later checkout (CI: 7.1.5)"
    echo ""; printf '  passed %d   failed %d\n' "$PASS" "$FAIL"; exit 1
  fi
fi
T=$(mktemp -d); PORT=$((22000 + RANDOM % 8000))
cleanup() { [ -n "${DBPID:-}" ] && kill "$DBPID" 2>/dev/null; wait 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
mariadb-install-db --no-defaults --datadir="$T/db" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
mariadbd --no-defaults --datadir="$T/db" --socket="$T/m.sock" --port="$PORT" --bind-address=127.0.0.1 --user=root >"$T/m.log" 2>&1 &
DBPID=$!
for _ in $(seq 1 30); do mariadb --no-defaults -S "$T/m.sock" -u root -e 'SELECT 1' >/dev/null 2>&1 && break; sleep 1; done
mariadb --no-defaults -S "$T/m.sock" -u root -e "CREATE DATABASE wp; CREATE USER 'wp'@'127.0.0.1' IDENTIFIED BY 'wp'; GRANT ALL ON wp.* TO 'wp'@'127.0.0.1';"
cp -a "$WPSRC" "$T/wp"; rm -f "$T/wp/wp-config.php"
W() { php "$WPCLI" --allow-root --path="$T/wp" "$@"; }
W config create --dbname=wp --dbuser=wp --dbpass=wp --dbhost="127.0.0.1:$PORT" --skip-check >/dev/null 2>&1
W core install --url=https://shop.example --title=Shop --admin_user=owner --admin_password="pw$RANDOM$RANDOM" \
  --admin_email=owner@shop.example --skip-email >/dev/null 2>&1 || { _f "WordPress did not install" "$(tail -5 "$T/m.log")"; exit 1; }

# WASP's own mu-plugins, as provisioning installs them: enforcement on, 7 days.
mkdir -p "$T/wp/wp-content/mu-plugins" "$T/logs" "$T/mail"
cp "$REPO/payload/mu-plugins/02-wpvm-login-guard.php" "$T/wp/wp-content/mu-plugins/"
sed -e 's/WPVM_MFA_ENFORCE_PLACEHOLDER/1/' -e 's/WPVM_MFA_GRACE_PLACEHOLDER/7/' \
  "$REPO/payload/mu-plugins/03-wpvm-mfa-enforce.php" > "$T/wp/wp-content/mu-plugins/03-wpvm-mfa-enforce.php"
# Mail stood in: every wp_mail() is written to a file instead of sent.
cat > "$T/wp/wp-content/mu-plugins/zz-test-mail.php" <<PHP
<?php
add_filter('pre_wp_mail', function (\$r, \$a) {
    if (file_exists('$T/mail/fail')) { return false; }
    file_put_contents('$T/mail/sent', \$a['to'] . "\n" . \$a['subject'] . "\n" . \$a['message'] . "\n----\n", FILE_APPEND);
    return true;
}, 10, 2);
PHP
TFON=0
if [ -n "$TF" ] && [ -f "$TF/two-factor.php" ]; then
  cp -a "$TF" "$T/wp/wp-content/plugins/two-factor"
  W plugin activate two-factor >/dev/null 2>&1 && TFON=1
  [ "$TFON" = 1 ] && echo "  (Two Factor $(sed -n 's/^ \* Version: *//p' "$TF/two-factor.php" | head -1) active)" \
                  || _f "WASP_TEST_TWOFACTOR given but the plugin did not activate" ""
else
  echo "  (no WASP_TEST_TWOFACTOR: two-factor checks that need the plugin are skipped)"
fi

W user create bob bob@shop.example --role=administrator --display_name="Bob Builder" --user_pass="old-$RANDOM" >/dev/null
W user create carol carol@shop.example --role=administrator --display_name="Carol" --user_pass="old-$RANDOM" >/dev/null
W user create dave dave@shop.example --role=editor --display_name="Dave Editor" --user_pass="old-$RANDOM" >/dev/null
ID() { W user get "$1" --field=ID; }
# owner enrolled (authenticator + backup codes); carol's setup time ended 10 days ago.
if [ "$TFON" = 1 ]; then
  W eval '$u = get_user_by("login", "owner");
    update_user_meta($u->ID, "_two_factor_totp_key", "JBSWY3DPEHPK3PXP");
    update_user_meta($u->ID, "_two_factor_enabled_providers", array("Two_Factor_Totp", "Two_Factor_Backup_Codes"));
    update_user_meta($u->ID, "_two_factor_provider", "Two_Factor_Totp");
    Two_Factor_Backup_Codes::get_instance()->generate_codes($u);' >/dev/null 2>&1
fi
W user meta update carol wpvm_mfa_grace_start "$(( $(date +%s) - 10 * 86400 ))" >/dev/null

sed -e "s#^VARS=.*#VARS=$T/none#" "$REPO/payload/bin/wasp-users.sh" > "$T/wasp-users.sh"
U() { env WASP_WP_CMD="php $WPCLI --allow-root --path=$T/wp" WASP_LOG_DIR="$T/logs" \
      WASP_EVENT="$REPO/payload/bin/wasp-event.sh" WASP_EVENT_LOG="$T/logs/wasp-events.log" \
      WASP_EVENT_OWNER="$(id -u):$(id -g)" WASP_VARS="$T/none" PATH="$T/bin:${WASP_TEST_TOOLS:+$WASP_TEST_TOOLS:}$PATH" \
      ${WASP_TEST_SH:-sh} "$T/wasp-users.sh" "$@" 2>&1 < /dev/null; }
mkdir -p "$T/bin"; printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/syslog"\n' "$T" > "$T/bin/logger"; chmod +x "$T/bin/logger"
meta() { W user meta get "$1" "$2" 2>/dev/null; }

echo ""
echo "── who"
o=$(U list)
printf '%s' "$o" | grep -q 'Administrators on shop.example' && printf '%s' "$o" | grep -q '^  bob ' && ! printf '%s' "$o" | grep -q '^  dave ' \
  && _p "list: the administrators, not the editor" || _f "list" "$o"
if [ "$TFON" = 1 ]; then
  printf '%s' "$o" | grep -A1 '^  owner ' | grep -q '✔ authenticator app, backup codes (10 backup codes left)' \
    && _p "...with what each one has set up" || _f "owner mfa" "$o"
  printf '%s' "$o" | grep -A1 '^  carol ' | grep -q 'BLOCKED: the time to set it up ended' \
    && _p "...and who is blocked because the setup time ended" || _f "carol blocked" "$o"
  printf '%s' "$o" | grep -A1 '^  bob ' | grep -q '7 days to do it from their next sign-in' \
    && _p "...and who has not signed in under enforcement yet" || _f "bob" "$o"
fi
o=$(U list --all); printf '%s' "$o" | grep -q '^  dave .*editor' && _p "list --all: everyone" || _f "all" "$o"
o=$(U show bo); rc=$?
{ [ "$rc" = 1 ] && printf '%s' "$o" | grep -q "No account is exactly 'bo'. Did you mean" && printf '%s' "$o" | grep -q 'bob .*Bob Builder'; } \
  && _p "a partial name lists what it might mean" || _f "partial" "rc=$rc $o"
o=$(U show "x'); system('id'); //"); rc=$?
{ [ "$rc" = 1 ] && printf '%s' "$o" | grep -q 'No account matches' && ! printf '%s' "$o" | grep -q 'uid='; } \
  && _p "a name that is PHP is a name, never code" || _f "injection" "$o"
o=$(U show dave@shop.example); printf '%s' "$o" | grep -q 'dave  <dave@shop.example>' && _p "an email address finds the account" || _f "by email" "$o"
o=$(U show "$(ID dave)"); printf '%s' "$o" | grep -q 'dave  <dave@shop.example>' && _p "so does a user ID" || _f "by id" "$o"

echo ""
echo "── passwords"
o=$(U password bob --temp); rc=$?
{ [ "$rc" = 2 ] && printf '%s' "$o" | grep -q 'add --yes once you have confirmed'; } \
  && _p "an administrator's password is not changed without a terminal or --yes" || _f "no tty" "rc=$rc $o"
W eval '$u = get_user_by("login", "bob"); WP_Session_Tokens::get_instance($u->ID)->create(time() + 3600);' >/dev/null
o=$(U password bob --temp --yes); rc=$?
pw=$(printf '%s' "$o" | sed -n 's/^    \([a-z2-9]\{5\}-[a-z2-9]\{5\}-[a-z2-9]\{5\}-[a-z2-9]\{5\}\)$/\1/p' | sed 's/\x1b\[[0-9;]*m//g' | head -1)
[ -z "$pw" ] && pw=$(printf '%s' "$o" | sed 's/\x1b\[[0-9;]*m//g' | sed -n 's/^    \([a-z2-9-]\{23\}\)$/\1/p' | head -1)
{ [ "$rc" = 0 ] && [ -n "$pw" ] && [ "$(W eval "\$u = get_user_by('login','bob'); echo wp_check_password('$pw', \$u->user_pass, \$u->ID) ? 1 : 0;")" = 1 ]; } \
  && _p "--temp sets a readable password (no 0, O, 1, l) that really signs in" || _f "temp" "rc=$rc pw=$pw $o"
[ "$(W eval '$u = get_user_by("login", "bob"); echo count(WP_Session_Tokens::get_instance($u->ID)->get_all());')" = 0 ] \
  && _p "...and signs out the sessions they had" || _f "sessions" ""
{ ! grep -rq "$pw" "$T/logs" "$T/syslog" 2>/dev/null && grep -q '"type":"account.password_reset"' "$T/logs/wasp-events.log" \
  && grep -q '"method":"temp"' "$T/logs/wasp-events.log"; } \
  && _p "the reset is in the event log and syslog; the password is in neither" || _f "logs" "$(cat "$T/syslog" "$T/logs/wasp-events.log" 2>/dev/null)"
o=$(U password dave --link --yes); rc=$?
url=$(printf '%s' "$o" | sed 's/\x1b\[[0-9;]*m//g' | sed -n 's/^    \(https:[^ ]*\)$/\1/p')
key=$(printf '%s' "$url" | sed -n 's/.*key=\([^&]*\).*/\1/p')
{ [ "$rc" = 0 ] && printf '%s' "$url" | grep -q 'action=rp&key=.*&login=dave' \
  && [ "$(W eval "echo is_wp_error(check_password_reset_key('$key', 'dave')) ? 0 : 1;")" = 1 ]; } \
  && _p "--link gives a reset link WordPress accepts" || _f "link" "rc=$rc $o"
o=$(U password dave --email --yes); rc=$?
{ [ "$rc" = 0 ] && grep -q '^dave@shop.example$' "$T/mail/sent" && grep -q 'action=rp' "$T/mail/sent"; } \
  && _p "--email sends WordPress's own reset email with its link" || _f "email" "rc=$rc $o $(cat "$T/mail/sent" 2>/dev/null)"
: > "$T/mail/fail"
o=$(U password dave --email --yes); rc=$?
{ [ "$rc" = 1 ] && printf '%s' "$o" | grep -q 'not sent' && printf '%s' "$o" | grep -q 'password dave --link'; } \
  && _p "an email that cannot go says so, and offers the link instead" || _f "email fail" "rc=$rc $o"
rm -f "$T/mail/fail"

echo ""
echo "── lockouts"
ip=203.0.113.9
printf '[28-Nov-2026 10:00:00 UTC] [wpvm-login] event=failed ip=%s user=Dave attempts=4\n[28-Nov-2026 10:00:05 UTC] [wpvm-login] event=lockout ip=%s user=Dave attempts=0 duration=900 lockout_number=1\n' "$ip" "$ip" > "$T/logs/php-errors.log"
W eval "set_transient('wpvm_lg_lock_' . md5('$ip|dave'), time() + 900, 900); set_transient('wpvm_lg_count_' . md5('$ip|dave'), 1, 86400);" >/dev/null
o=$(U show dave); printf '%s' "$o" | grep -q "account locked from $ip for 15 more minute" && _p "show: locked out, from where, for how long" || _f "show lock" "$o"
o=$(U unlock dave --yes); rc=$?
{ [ "$rc" = 0 ] && printf '%s' "$o" | grep -q 'Cleared' \
  && [ "$(W eval "var_export(get_transient('wpvm_lg_lock_' . md5('$ip|dave')));")" = false ] \
  && [ "$(W eval "var_export(get_transient('wpvm_lg_count_' . md5('$ip|dave')));")" = false ]; } \
  && _p "unlock clears the login guard's own lock, found from its log line" || _f "unlock" "rc=$rc $o"
o=$(U unlock dave --yes); printf '%s' "$o" | grep -q 'is not locked out' && printf '%s' "$o" | grep -q 'mfa-grace dave' \
  && _p "nothing locked: it says so, and what else the message could mean" || _f "not locked" "$o"
W eval "set_transient('wpvm_lg_lock_' . md5('198.51.100.4|dave'), time() + 600, 600);" >/dev/null
o=$(U unlock dave --ip 198.51.100.4 --yes)
[ "$(W eval "var_export(get_transient('wpvm_lg_lock_' . md5('198.51.100.4|dave')));")" = false ] \
  && _p "--ip clears a lock from an address not in the log yet" || _f "--ip" "$o"
W eval "set_transient('wpvm_lg_lock_' . md5('$ip|dave'), time() + 900, 900);" >/dev/null
o=$(U password dave --temp --yes)
printf '%s' "$o" | grep -q 'also locked out' && printf '%s' "$o" | grep -q 'Lockout cleared' \
  && [ "$(W eval "var_export(get_transient('wpvm_lg_lock_' . md5('$ip|dave')));")" = false ] \
  && _p "a password reset notices the lockout too, and clears it" || _f "reset+lock" "$o"

echo ""
echo "── two-factor"
now=$(date +%s)
o=$(U mfa-grace carol 3 --yes); rc=$?
gs=$(meta carol wpvm_mfa_grace_start)
{ [ "$rc" = 0 ] && [ $(( gs - (now - 4 * 86400) )) -ge -5 ] && [ $(( gs - (now - 4 * 86400) )) -le 5 ] \
  && printf '%s' "$o" | grep -q 'carol has until .* to set up two-factor'; } \
  && _p "mfa-grace carol 3: three days from now, and says until when" || _f "grace 3" "rc=$rc gs=$gs now=$now $o"
o=$(U mfa-grace carol 90 --yes); rc=$?
[ "$rc" = 2 ] && _p "more than 30 days is refused" || _f "grace 90" "rc=$rc $o"
if [ "$TFON" = 1 ]; then
  o=$(U list); printf '%s' "$o" | grep -A1 '^  carol ' | grep -q '2 day(s) left\|3 day(s) left' && _p "...and the list shows the new deadline" || _f "list after grace" "$o"
  o=$(U mfa-grace owner --yes); rc=$?
  { [ "$rc" = 0 ] && printf '%s' "$o" | grep -q 'already has two-factor set up' && [ -z "$(meta owner wpvm_mfa_grace_start)" ]; } \
    && _p "someone already set up is left alone" || _f "grace enrolled" "$o"
  W eval '$u = get_user_by("login", "owner"); WP_Session_Tokens::get_instance($u->ID)->create(time() + 3600); update_user_meta($u->ID, "_two_factor_failed_login_attempts", 6);' >/dev/null
  o=$(U mfa-reset owner --yes); rc=$?
  { [ "$rc" = 0 ] && [ -z "$(meta owner _two_factor_enabled_providers)" ] && [ -z "$(meta owner _two_factor_totp_key)" ] \
    && [ -z "$(meta owner _two_factor_backup_codes)" ] && [ -z "$(meta owner _two_factor_failed_login_attempts)" ] \
    && [ -n "$(meta owner wpvm_mfa_grace_start)" ] \
    && [ "$(W eval '$u = get_user_by("login", "owner"); echo count(WP_Session_Tokens::get_instance($u->ID)->get_all());')" = 0 ]; } \
    && _p "mfa-reset: authenticator, its secret, backup codes and counters gone, a fresh window, signed out" || _f "mfa-reset" "rc=$rc $o"
  [ "$(W eval 'echo wpvm_mfa_user_enrolled(get_user_by("login","owner")->ID) ? 1 : 0;')" = 0 ] \
    && _p "...and the enforcement plugin agrees they now have no second factor" || _f "enforcement view" ""
  grep -q '"type":"account.mfa_reset".*"severity":"high"' "$T/logs/wasp-events.log" && _p "a two-factor removal is a high event" || _f "mfa event" ""
  W eval '$u = get_user_by("login", "bob"); update_user_meta($u->ID, "_two_factor_password_was_reset", 1);' >/dev/null
  o=$(U show bob); printf '%s' "$o" | grep -q 'reset by the Two Factor plugin after too many wrong codes' \
    && _p "show: the plugin reset their password itself, and what to do" || _f "pw was reset" "$o"
  U password bob --temp --yes >/dev/null
  [ -z "$(meta bob _two_factor_password_was_reset)" ] && _p "a new password clears that state" || _f "pw reset clear" ""
fi

echo ""
echo "── on a terminal"
cat > "$T/drive.py" <<'PY'
import os, pty, select, sys, time
cmd = sys.argv[2:]; keys = sys.argv[1].split("|")
pid, fd = pty.fork()
if pid == 0:
    os.execvp(cmd[0], cmd)
out = b""
def drain(t):
    global out
    end = time.time() + t
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.05)
        if r:
            try:
                c = os.read(fd, 65536)
            except OSError:
                return
            if not c:
                return
            out += c
drain(4)
for k in keys:
    os.write(fd, (k + "\n").encode()); drain(4)
try:
    os.kill(pid, 9)
except Exception:
    pass
sys.stdout.write(out.decode("utf-8", "replace"))
PY
before=$(W user get carol --field=user_pass)
_n=$(W user list --orderby=login --field=user_login | grep -n '^carol$' | cut -d: -f1)
o=$(env WASP_WP_CMD="php $WPCLI --allow-root --path=$T/wp" WASP_LOG_DIR="$T/logs" WASP_VARS="$T/none" PATH="$T/bin:$PATH" \
    python3 -I "$T/drive.py" "$_n|3|carol-typo" ${WASP_TEST_SH:-sh} "$T/wasp-users.sh" password)
{ printf '%s' "$o" | grep -q 'Which account?' && printf '%s' "$o" | grep -q 'How should they get back in' \
  && printf '%s' "$o" | grep -q 'Type their login (carol)' && printf '%s' "$o" | grep -q 'Not confirmed. Nothing changed' \
  && [ "$(W user get carol --field=user_pass)" = "$before" ]; } \
  && _p "no name: pick from a list, then the method; a wrong login typed back changes nothing" || _f "tty refuse" "$o"
o=$(env WASP_WP_CMD="php $WPCLI --allow-root --path=$T/wp" WASP_LOG_DIR="$T/logs" WASP_VARS="$T/none" PATH="$T/bin:$PATH" \
    python3 -I "$T/drive.py" "$_n|3|carol|n" ${WASP_TEST_SH:-sh} "$T/wasp-users.sh" password)
{ printf '%s' "$o" | grep -q 'Temporary password for carol' && [ "$(W user get carol --field=user_pass)" != "$before" ]; } \
  && _p "...the right login, and it is done" || _f "tty confirm" "$o"

echo ""
echo "── add (10.45)"
o=$(U add roth roth@msp.example)
printf '%s' "$o" | grep -q 'add --yes once you have confirmed' && ! W user get roth >/dev/null 2>&1 \
  && _p "add, not on a terminal and without --yes: refused, nothing created" || _f "add tty" "$o"
o=$(U add roth roth@msp.example --yes)
printf '%s' "$o" | grep -q 'Account roth created' && [ "$(W user get roth --field=roles)" = administrator ] \
  && printf '%s' "$o" | grep -q 'wp-login.php?action=rp&key=' && printf '%s' "$o" | grep -q 'No password was set that anyone knows' \
  && _p "add roth: an administrator by default, and a one-time link to set the password" || _f "add" "$o"
grep -q '"type":"account.created"' "$T/logs/wasp-events.log" && grep '"account.created"' "$T/logs/wasp-events.log" | grep -q '"severity":"high"' \
  && ! grep '"account.created"' "$T/logs/wasp-events.log" | grep -q 'key=' \
  && _p "...recorded as a high event, without the link" || _f "add event" "$(grep account.created "$T/logs/wasp-events.log")"
o=$(U add roth other@msp.example --yes)
printf '%s' "$o" | grep -q 'already taken' && _p "the same login again: refused" || _f "dup login" "$o"
o=$(U add sam roth@msp.example --yes)
printf '%s' "$o" | grep -q 'already uses' && _p "an email another account has: refused" || _f "dup email" "$o"
o=$(U add 'bad login!' x@msp.example --yes)
printf '%s' "$o" | grep -q 'not a valid login' && _p "a login WordPress would rewrite: refused, not changed silently" || _f "bad login" "$o"
o=$(U add ed ed@msp.example --role editor --yes)
[ "$(W user get ed --field=roles 2>/dev/null)" = editor ] && _p "--role editor" || _f "role" "$o"
o=$(U add zed zed@msp.example --role emperor --yes)
printf '%s' "$o" | grep -q 'no such role' && _p "a role that does not exist: refused" || _f "bad role" "$o"

echo ""
printf '  passed %d   failed %d\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
