#!/bin/sh
# =============================================================================
# wasp-users.sh — help someone back into the site: passwords, lockouts, two-factor
# =============================================================================
#   wasp-users.sh [list] [--all]          who can sign in, with two-factor and lockout state
#   wasp-users.sh show <who>              one account in full
#   wasp-users.sh password <who> [--email|--link|--temp] [--keep-sessions]
#   wasp-users.sh unlock <who> [--ip <address>]
#   wasp-users.sh mfa-grace <who> [days]  more time to set up two-factor
#   wasp-users.sh mfa-reset <who>         lost their two-factor device: start again
#   wasp-users.sh add <login> <email> [--role administrator|editor|author|...]
#                                         a new account (default administrator), and
#                                         a one-time link for them to set its password
#
#   <who> is a login, an email address or a user ID. Leave it out on a terminal
#   and you are shown the accounts to pick from. A partial name lists matches.
#   --yes skips the "have you confirmed who is asking" question (scripts only).
#
# WHY THIS EXISTS
#
# The commonest support call is "I can't get in". Before 10.33 the answer was a
# page of wp-cli in SUPPORT-RUNBOOK.md: a wrapper function to paste, user meta
# keys to delete by name, a different set for each case, and no way to see
# which case it was. The same person who could not sign in waited while it was
# typed, and a key typed wrong deletes nothing and says nothing.
#
# This tool asks the question the runbook asked a person to answer -- which
# case is it? -- and answers it from the site: is the password the problem, a
# lockout, a grace window that ended, or a lost second factor. Then it does the
# right thing for that case, and says what to tell the person.
#
# WHAT IT WILL NOT DO
#
# It never runs from the network: it needs root on the VM, the same boundary
# the runbook drew. It never writes a password or a reset link to a log, the
# event log or the screen of anyone but the operator who asked for it. And for
# an administrator it asks whether the request was verified first, because
# each of these is the one step between a stolen password and a working admin
# session.
# =============================================================================
set -u
if [ "$(id -u)" -ne 0 ]; then
  if command -v doas >/dev/null 2>&1; then exec doas "$0" "$@"; fi
  echo "Run as root (or via doas)" >&2; exit 1
fi
VARS="${WASP_VARS:-/etc/wp-install/vars.sh}"
# shellcheck disable=SC1090
[ -r "$VARS" ] && . "$VARS"
SECRETS_DIR="${WASP_SECRETS_DIR:-/home/wpuser/wp/secrets}"
LOG_DIR="${WASP_LOG_DIR:-/home/wpuser/wp/logs}"
command -v jq >/dev/null 2>&1 || { echo "✗ jq is needed: doas apk add jq" >&2; exit 1; }

if [ -t 1 ]; then
  B=$(printf '\033[1m'); DIM=$(printf '\033[2m'); R=$(printf '\033[0m')
  GRN=$(printf '\033[32m'); YEL=$(printf '\033[33m'); RED=$(printf '\033[31m')
else
  B=''; DIM=''; R=''; GRN=''; YEL=''; RED=''
fi
_ok()   { printf '  %s✔%s  %s\n' "$GRN" "$R" "$1"; }
_bad()  { printf '  %s✗%s  %s\n' "$RED" "$R" "$1"; }
_warn() { printf '  %s!%s  %s\n' "$YEL" "$R" "$1"; }
_note() { printf '     %s\n' "$1"; }
_ev() { _e="${WASP_EVENT:-/usr/local/bin/wasp-event.sh}"
        [ -x "$_e" ] && WASP_EVENT_SOURCE=wasp-users "$_e" "$@" >/dev/null 2>&1; return 0; }
_audit() { logger -t wasp-users "$1" 2>/dev/null || true; }
_by() { printf '%s' "${DOAS_USER:-${SUDO_USER:-root}}"; }
_tty() { [ -t 0 ] && [ -t 1 ]; }
_usage() { sed -n '4,17p' "$0" | sed 's/^# \{0,1\}//'; }

# ── wp-cli, in its own container ─────────────────────────────────────────────
# As wasp-alerts.sh does it: the private folder mounted, so a reset email goes
# through the site's mail relay. WASP_WP_CMD replaces the whole runner (tests
# use a wp-cli.phar against a real WordPress).
_wp() {
  if [ -n "${WASP_WP_CMD:-}" ]; then
    # shellcheck disable=SC2086
    $WASP_WP_CMD "$@"; return
  fi
  if ! podman ps --filter 'name=^wordpress$' --filter status=running --format '{{.Names}}' 2>/dev/null | grep -qx wordpress; then
    echo "✗ The wordpress container is not running: doas rc-service wp-container start" >&2
    return 1
  fi
  _env=/etc/wordpress/wp.env; [ -r "$_env" ] || _env=/etc/wordpress/env
  _img=$(sed -n 's/^WPCLI_IMAGE=//p' /etc/wp-install/pinned.env 2>/dev/null | tr -d '"' | head -1)
  # Read-only when the code is locked (10.78). Words on purpose.
  # shellcheck disable=SC2046
  podman run --rm --network "container:wordpress" --user 33:33 \
    --env-file "$_env" -e WORDPRESS_DB_HOST=mariadb:3306 \
    -v "${SECRETS_DIR}:/var/www/private:ro" \
    $(/usr/local/bin/wasp-wp-run.sh --cli-mounts -- "$@" 2>/dev/null || echo "-v /home/wpuser/wp/html:/var/www/html") \
    "${_img:-docker.io/library/wordpress:cli}" wp --path=/var/www/html "$@"
}

# All the WordPress work is this one PHP program, given an operation and its
# input as base64 JSON in the code itself: nothing typed by the operator is
# ever spliced into PHP. It answers with one line, after a marker, so a notice
# printed by a plugin cannot be mistaken for the answer.
_PHP=$(cat <<'PHPEOF'
$op = isset($in['op']) ? $in['op'] : '';
// wp eval runs this inside a function, so settings are functions, not globals.
function wu_grace() { return defined('WPVM_MFA_GRACE_DAYS') ? (int) WPVM_MFA_GRACE_DAYS : 7; }
function wu_enforce() { return defined('WPVM_MFA_ENFORCE') ? (int) WPVM_MFA_ENFORCE : 0; }
$G = wu_grace();
function wu_out($r) { echo "\nWASPJSON:" . wp_json_encode($r) . "\n"; exit(0); }
function wu_when($t) { return $t ? wp_date('D j M Y, H:i', $t) : ''; }
function wu_methods($id) {
    $names = array('Two_Factor_Totp' => 'authenticator app', 'Two_Factor_Backup_Codes' => 'backup codes',
                   'Two_Factor_Email' => 'email code', 'Two_Factor_FIDO_U2F' => 'security key',
                   'TwoFactor_Provider_WebAuthn' => 'security key', 'Two_Factor_Dummy' => 'test');
    if (class_exists('Two_Factor_Core') && method_exists('Two_Factor_Core', 'get_available_providers_for_user')) {
        $p = array_keys((array) Two_Factor_Core::get_available_providers_for_user($id));
    } else {
        $p = (array) get_user_meta($id, '_two_factor_enabled_providers', true);
    }
    $o = array();
    foreach ($p as $c) { if ($c) { $o[] = isset($names[$c]) ? $names[$c] : (string) $c; } }
    return array_values(array_unique($o));
}
function wu_user($u) {
    $G = wu_grace(); $EN = wu_enforce();
    $admin = user_can($u, 'manage_options');
    $methods = wu_methods($u->ID);
    $enrolled = function_exists('wpvm_mfa_user_enrolled') ? (bool) wpvm_mfa_user_enrolled($u->ID) : count($methods) > 0;
    $gs = (int) get_user_meta($u->ID, 'wpvm_mfa_grace_start', true);
    $dl = $gs ? $gs + $G * DAY_IN_SECONDS : 0;
    $codes = get_user_meta($u->ID, '_two_factor_backup_codes', true);
    $ses = class_exists('WP_Session_Tokens') ? count(WP_Session_Tokens::get_instance($u->ID)->get_all()) : 0;
    $now = time();
    return array(
        'id' => (int) $u->ID, 'login' => $u->user_login, 'email' => $u->user_email, 'name' => $u->display_name,
        'roles' => implode(',', (array) $u->roles), 'admin' => $admin,
        'mfa_plugin' => class_exists('Two_Factor_Core'), 'mfa_enforce' => $EN, 'grace_days' => $G,
        'mfa_required' => $admin && $EN === 1 && class_exists('Two_Factor_Core'),
        'mfa_enrolled' => $enrolled, 'mfa_methods' => $methods, 'backup_codes' => is_array($codes) ? count($codes) : 0,
        'grace_start' => $gs, 'grace_deadline' => $dl, 'grace_deadline_text' => wu_when($dl),
        'grace_left_days' => $dl ? (int) floor(max(0, $dl - $now) / DAY_IN_SECONDS) : -1,
        'grace_over' => $dl ? $now > $dl : false, 'sessions' => $ses,
        // Two Factor resets the password itself after too many wrong codes.
        'pw_was_reset' => (bool) get_user_meta($u->ID, '_two_factor_password_was_reset', true),
        'tf_failed' => (int) get_user_meta($u->ID, '_two_factor_failed_login_attempts', true),
    );
}
function wu_find($who) {
    $who = trim((string) $who);
    $u = false;
    if ($who !== '' && ctype_digit($who)) { $u = get_user_by('id', (int) $who); }
    if (!$u && $who !== '') { $u = get_user_by('login', $who); }
    if (!$u && is_email($who)) { $u = get_user_by('email', $who); }
    return $u;
}
function wu_need($in) {
    $u = wu_find(isset($in['who']) ? $in['who'] : '');
    if (!$u) { wu_out(array('status' => 'none')); }
    return $u;
}
// The login guard's keys (02-wpvm-login-guard.php): per address and name, and per address.
function wu_lock_keys($u, $ips) {
    $names = array_unique(array(strtolower($u->user_login), strtolower($u->user_email)));
    $k = array();
    foreach ($ips as $ip) {
        foreach ($names as $n) {
            foreach (array('lock', 'att', 'count', 'drip') as $s) { $k[] = array($ip, $s, 'wpvm_lg_' . $s . '_' . md5($ip . '|' . $n)); }
        }
        foreach (array('lock', 'att') as $s) { $k[] = array($ip, 'ip' . $s, 'wpvm_lgip_' . $s . '_' . md5($ip)); }
    }
    return $k;
}
function wu_sessions_end($id) {
    if (class_exists('WP_Session_Tokens')) { WP_Session_Tokens::get_instance($id)->destroy_all(); }
}

switch ($op) {
case 'list':
    $r = array();
    foreach (get_users(array('number' => 500, 'orderby' => 'login')) as $u) {
        if (!empty($in['all']) || user_can($u, 'manage_options')) { $r[] = wu_user($u); }
    }
    wu_out(array('status' => 'ok', 'site' => wp_parse_url(home_url(), PHP_URL_HOST), 'users' => $r));
case 'find':
    $u = wu_find($in['who']);
    if ($u) { wu_out(array('status' => 'ok', 'user' => wu_user($u))); }
    $m = array();
    $q = trim((string) $in['who']);
    if ($q !== '') {
        foreach (get_users(array('search' => '*' . $q . '*', 'search_columns' => array('user_login', 'user_email', 'display_name'), 'number' => 10)) as $x) {
            $m[] = array('id' => (int) $x->ID, 'login' => $x->user_login, 'email' => $x->user_email, 'name' => $x->display_name);
        }
    }
    wu_out(array('status' => $m ? 'many' : 'none', 'matches' => $m));
case 'locks':
case 'unlock':
    $u = wu_need($in);
    $now = time(); $found = array();
    foreach (wu_lock_keys($u, (array) $in['ips']) as $k) {
        $v = get_transient($k[2]);
        if ($v === false) { continue; }
        if ($k[1] === 'lock' || $k[1] === 'iplock') {
            $left = max(0, (int) $v - $now);
            if ($left > 0) { $found[] = array('ip' => $k[0], 'kind' => $k[1] === 'lock' ? 'account' : 'address', 'left' => $left); }
        }
        if ($op === 'unlock') { delete_transient($k[2]); }
    }
    // Wrong two-factor codes: the plugin makes each next try wait longer.
    $tf = (int) get_user_meta($u->ID, '_two_factor_failed_login_attempts', true);
    if ($tf > 0) { $found[] = array('ip' => '', 'kind' => 'two-factor', 'left' => 0, 'count' => $tf); }
    if ($op === 'unlock') {
        delete_user_meta($u->ID, '_two_factor_failed_login_attempts');
        delete_user_meta($u->ID, '_two_factor_last_login_failure');
    }
    wu_out(array('status' => 'ok', 'locks' => $found));
case 'reset_email':
    $u = wu_need($in);
    $r = retrieve_password($u->user_login);
    wu_out(is_wp_error($r) ? array('status' => 'error', 'error' => $r->get_error_message()) : array('status' => 'ok'));
case 'create':
    // 10.45. No password is chosen here or shown: the account gets a random
    // one nobody knows, and the person sets their own through a reset link.
    $login = sanitize_user((string) $in['login'], true);
    $email = sanitize_email((string) $in['email']);
    $role  = (string) $in['role'];
    if ($login === '' || $login !== (string) $in['login'] || !validate_username($login)) { wu_out(array('status' => 'error', 'error' => 'not a valid login: use letters, digits, - _ . @ only')); }
    if (username_exists($login)) { wu_out(array('status' => 'error', 'error' => "the login {$login} is already taken")); }
    if (!is_email($email)) { wu_out(array('status' => 'error', 'error' => 'not a valid email address')); }
    if (email_exists($email)) { wu_out(array('status' => 'error', 'error' => "an account already uses {$email}")); }
    if (!get_role($role)) { wu_out(array('status' => 'error', 'error' => "no such role: {$role}")); }
    $id = wp_insert_user(array('user_login' => $login, 'user_email' => $email, 'role' => $role,
                               'user_pass' => wp_generate_password(40, true, true), 'display_name' => $login));
    if (is_wp_error($id)) { wu_out(array('status' => 'error', 'error' => $id->get_error_message())); }
    wu_out(array('status' => 'ok', 'id' => (int) $id));
case 'reset_link':
    $u = wu_need($in);
    $key = get_password_reset_key($u);
    if (is_wp_error($key)) { wu_out(array('status' => 'error', 'error' => $key->get_error_message())); }
    $hours = (int) round(apply_filters('password_reset_expiration', DAY_IN_SECONDS) / HOUR_IN_SECONDS);
    wu_out(array('status' => 'ok', 'hours' => $hours,
        'url' => network_site_url('wp-login.php?action=rp&key=' . $key . '&login=' . rawurlencode($u->user_login), 'login')));
case 'temp_password':
    $u = wu_need($in);
    // Read out over a phone: no 0/O, 1/l/I, and groups of five.
    $a = 'abcdefghjkmnpqrstuvwxyz23456789'; $p = '';
    for ($i = 0; $i < 20; $i++) { $p .= $a[random_int(0, strlen($a) - 1)]; if ($i % 5 === 4 && $i < 19) { $p .= '-'; } }
    wp_set_password($p, $u->ID);
    // The state Two Factor leaves after resetting a password itself, and its
    // wrong-code counters: a new password is the end of both.
    foreach (array('_two_factor_password_was_reset', '_two_factor_failed_login_attempts', '_two_factor_last_login_failure') as $k) {
        delete_user_meta($u->ID, $k);
    }
    if (empty($in['keep_sessions'])) { wu_sessions_end($u->ID); }
    wu_out(array('status' => 'ok', 'password' => $p));
case 'mfa_grace':
    $u = wu_need($in);
    $d = max(1, min(30, (int) $in['days']));
    update_user_meta($u->ID, 'wpvm_mfa_grace_start', time() - ($G - $d) * DAY_IN_SECONDS);
    wu_out(array('status' => 'ok', 'user' => wu_user($u)));
case 'mfa_reset':
    $u = wu_need($in);
    foreach (array('_two_factor_enabled_providers', '_two_factor_provider', '_two_factor_totp_key',
                   '_two_factor_backup_codes', '_two_factor_nonce', '_two_factor_last_login_failure',
                   '_two_factor_failed_login_attempts') as $k) {
        delete_user_meta($u->ID, $k);
    }
    update_user_meta($u->ID, 'wpvm_mfa_grace_start', time());
    wu_sessions_end($u->ID);
    wu_out(array('status' => 'ok', 'user' => wu_user($u)));
}
wu_out(array('status' => 'error', 'error' => 'unknown operation'));
PHPEOF
)

_q() {  # input JSON -> the program's JSON answer, or a status=error object
  _b64=$(printf '%s' "$1" | base64 | tr -d '\n')
  _raw=$(_wp eval "\$in = json_decode(base64_decode('${_b64}'), true); ${_PHP}" 2>"${_ERRF}")
  _ans=$(printf '%s\n' "$_raw" | sed -n 's/^WASPJSON://p' | tail -1)
  if [ -z "$_ans" ]; then
    jq -cn --arg e "$(tail -3 "$_ERRF" 2>/dev/null | tr '\n' ' ')" '{status:"error", error:("wp-cli did not answer: " + $e)}'
  else
    printf '%s' "$_ans"
  fi
}
_ERRF=$(mktemp); trap 'rm -f "$_ERRF"' EXIT INT TERM

# ── Who ──────────────────────────────────────────────────────────────────────
# Sets U (the account's JSON) or exits having said why. A partial or wrong name
# lists what it might have meant rather than "not found".
_resolve() {  # who
  _who="$1"
  if [ -z "$_who" ]; then
    _tty || { echo "✗ Name the account: a login, an email address or a user ID." >&2; exit 2; }
    _pick
    return
  fi
  _a=$(_q "$(jq -cn --arg w "$_who" '{op:"find", who:$w}')")
  case "$(printf '%s' "$_a" | jq -r .status)" in
    ok) U=$(printf '%s' "$_a" | jq -c .user) ;;
    many)
      echo ""
      echo "  No account is exactly '${_who}'. Did you mean:"
      printf '%s' "$_a" | jq -r '.matches[] | "    \(.login)\t\(.name)\t\(.email)"' | awk -F '\t' '{ printf "%-20s %-24s %s\n", $1, $2, $3 }'
      echo ""
      echo "  Run it again with the login on the left."
      exit 1 ;;
    none) _bad "No account matches '${_who}' (login, email or ID)."; _note "See them all: wasp-users.sh list --all"; exit 1 ;;
    *) _bad "$(printf '%s' "$_a" | jq -r .error)"; exit 1 ;;
  esac
}
_pick() {
  _a=$(_q '{"op":"list","all":true}')
  [ "$(printf '%s' "$_a" | jq -r .status)" = ok ] || { _bad "$(printf '%s' "$_a" | jq -r .error)"; exit 1; }
  _n=$(printf '%s' "$_a" | jq '.users | length')
  [ "$_n" -gt 0 ] || { _bad "This site has no accounts."; exit 1; }
  echo ""
  echo "  Which account?"
  printf '%s' "$_a" | jq -r '.users | to_entries[] | "\(.key + 1)\t\(.value.login)\t\(.value.name)\t\(if .value.admin then "administrator" else .value.roles end)"' \
    | awk -F '\t' '{ printf "    %3s) %-20s %-24s %s\n", $1, $2, $3, $4 }'
  printf '\n  Number or login (Enter to cancel): '
  read -r _c || exit 1
  [ -n "$_c" ] || { echo "  Cancelled."; exit 1; }
  case "$_c" in
    *[!0-9]*) _resolve "$_c" ;;
    *) [ "$_c" -ge 1 ] && [ "$_c" -le "$_n" ] || { _bad "No account ${_c}."; exit 1; }
       U=$(printf '%s' "$_a" | jq -c ".users[$((_c - 1))]") ;;
  esac
}
_u() { printf '%s' "$U" | jq -r "$1"; }

# The two-factor line for an account, in words.
_mfa_words() {  # account JSON
  printf '%s' "$1" | jq -r '
    if .mfa_plugin | not then "two-factor plugin not installed"
    elif .mfa_enrolled then "✔ " + (.mfa_methods | join(", ")) + (if .backup_codes > 0 then " (\(.backup_codes) backup codes left)" else "" end)
    elif (.mfa_required | not) then "not set up" + (if .admin then " (not required: enforcement is off)" else " (not required for this role)" end)
    elif .grace_start == 0 then "✗ not set up: \(.grace_days) days to do it from their next sign-in"
    elif .grace_over then "✗ not set up, and BLOCKED: the time to set it up ended \(.grace_deadline_text)"
    else "✗ not set up: \(.grace_left_days) day(s) left, until \(.grace_deadline_text)" end'
}

# Addresses this account failed to sign in from, newest last, from the login
# guard's own lines (php-errors.log and the rotated copy before it).
_fail_ips() {
  _l=$(_u '.login | ascii_downcase'); _m=$(_u '.email | ascii_downcase')
  for _f in "$LOG_DIR/php-errors.log.1" "$LOG_DIR/php-errors.log"; do
    [ -r "$_f" ] && cat "$_f"
  done 2>/dev/null | sed -n 's/.*\[wpvm-login\] event=[a-z_]* ip=\([0-9A-Fa-f.:]*\) user=\([^ ]*\).*/\1 \2/p' \
    | awk -v a="$_l" -v b="$_m" '{ u = tolower($2); if (u == a || u == b) print $1 }' \
    | awk '!seen[$0]++' | tail -20
}
_locks() {  # op (locks|unlock) [extra ip] -> JSON
  _ips=$({ _fail_ips; [ -n "${2:-}" ] && printf '%s\n' "$2"; } | awk 'NF && !s[$0]++' | jq -R . | jq -sc .)
  _q "$(jq -cn --arg w "$(_u .id)" --argjson ips "$_ips" --arg op "$1" '{op:$op, who:$w, ips:$ips}')"
}
_lock_words() {  # locks JSON
  printf '%s' "$1" | jq -r '.locks[] | if .kind == "two-factor"
      then "\(.count) wrong two-factor code(s) in a row: each next try is made to wait longer"
      else "\(.kind) locked from \(.ip) for \((.left / 60 | ceil)) more minute(s)" end' | awk '!s[$0]++'
}

# For an administrator: say what is about to happen and ask for the login back.
_confirm() {  # what
  [ "${YES:-0}" = 1 ] && return 0
  _tty || { echo "✗ Not on a terminal: add --yes once you have confirmed who is asking." >&2; exit 2; }
  if [ "$(_u .admin)" = true ]; then
    echo ""
    printf '  %sBefore you %s:%s has this request been confirmed as really coming\n' "$B" "$1" "$R"
    printf '  from %s (%s)? For an administrator this is the one step between\n' "$(_u .name)" "$(_u .email)"
    echo "  a stolen password and a working admin session. Call them back on a"
    echo "  number you already had, or ask in person."
    printf '\n  Type their login (%s) to go ahead: ' "$(_u .login)"
    read -r _c || exit 1
    [ "$_c" = "$(_u .login)" ] || { echo "  Not confirmed. Nothing changed."; exit 1; }
  else
    printf '\n  %s for %s (%s)? [y/N] ' "$1" "$(_u .login)" "$(_u .email)"
    read -r _c || exit 1
    case "$_c" in y|Y|yes|YES) ;; *) echo "  Nothing changed."; exit 1 ;; esac
  fi
}

_card() {  # account JSON
  printf '\n  %s%s%s  %s<%s>%s  user %s, %s\n' "$B" "$(printf '%s' "$1" | jq -r .login)" "$R" "$DIM" \
    "$(printf '%s' "$1" | jq -r .email)" "$R" "$(printf '%s' "$1" | jq -r .id)" \
    "$(printf '%s' "$1" | jq -r 'if .admin then "administrator" else .roles end')"
  printf '     Name        %s\n' "$(printf '%s' "$1" | jq -r .name)"
  printf '     Two-factor  %s\n' "$(_mfa_words "$1")"
  printf '     Signed in   %s\n' "$(printf '%s' "$1" | jq -r 'if .sessions > 0 then "\(.sessions) session(s) open" else "no open sessions" end')"
  if [ "$(printf '%s' "$1" | jq -r .pw_was_reset)" = true ]; then
    printf '     %sPassword%s    reset by the Two Factor plugin after too many wrong codes:\n' "$YEL" "$R"
    printf '                 they need a new one (wasp-users.sh password %s)\n' "$(printf '%s' "$1" | jq -r .login)"
  fi
}

# After a password is sorted: anything else that would still keep them out.
_also() {
  _lk=$(_locks locks)
  if [ -n "$(_lock_words "$_lk")" ]; then
    echo ""
    _warn "They are also locked out from too many failed attempts:"
    _lock_words "$_lk" | sed 's/^/       /'
    if [ "${YES:-0}" = 1 ] || { _tty && printf '     Clear that now? [Y/n] ' && read -r _c && case "$_c" in n|N|no) false ;; *) true ;; esac; }; then
      _locks unlock >/dev/null && _ok "Lockout cleared."
      _ev account.unlock low "Sign-in lockout cleared for $(_u .login)" user="$(_u .login)" by="$(_by)"
    fi
  fi
  if [ "$(_u .mfa_required)" = true ] && [ "$(_u .mfa_enrolled)" = false ] && [ "$(_u .grace_over)" = true ]; then
    echo ""
    _warn "Their two-factor setup time ended $(_u .grace_deadline_text), so the site will still"
    _note "refuse them after the password. Give them $(_u .grace_days) more days: wasp-users.sh mfa-grace $(_u .login)"
    if _tty && [ "${YES:-0}" != 1 ]; then
      printf '     Do that now? [Y/n] '
      read -r _c
      case "$_c" in n|N|no) ;; *) _do_grace "$(_u .grace_days)" ;; esac
    fi
  fi
}

_do_grace() {  # days
  _a=$(_q "$(jq -cn --arg w "$(_u .id)" --arg d "$1" '{op:"mfa_grace", who:$w, days:($d|tonumber)}')")
  [ "$(printf '%s' "$_a" | jq -r .status)" = ok ] || { _bad "$(printf '%s' "$_a" | jq -r '.error // "account not found"')"; exit 1; }
  U=$(printf '%s' "$_a" | jq -c .user)
  _ok "$(_u .login) has until $(_u .grace_deadline_text) to set up two-factor."
  _note "Tell them: sign in, open Profile, Two-Factor Options, tick Authenticator"
  _note "app and scan the code with their phone, then print the backup codes."
  _ev account.mfa_grace medium "Two-factor setup time given to $(_u .login): $1 day(s)" user="$(_u .login)" \
    days="$1" until="$(_u .grace_deadline_text)" by="$(_by)"
  _audit "mfa-grace $(_u .login) ${1}d by $(_by)"
}

# ── Commands ─────────────────────────────────────────────────────────────────
YES=0; ALL=0; METHOD=""; KEEP=0; IP=""; WHO=""; DAYS=""; ROLE=administrator
CMD="${1:-list}"; [ $# -gt 0 ] && shift
case "$CMD" in -h|--help|help) _usage; exit 0 ;; --all) ALL=1; CMD=list ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    --yes|-y) YES=1 ;;
    --all) ALL=1 ;;
    --email) METHOD=email ;;
    --link) METHOD=link ;;
    --temp|--temporary) METHOD=temp ;;
    --keep-sessions) KEEP=1 ;;
    --ip) IP="${2:-}"; shift ;;
    --role) ROLE="${2:-}"; shift ;;
    --role=*) ROLE="${1#--role=}" ;;
    -*) echo "Unknown option: $1" >&2; _usage >&2; exit 2 ;;
    *) if [ -z "$WHO" ]; then WHO="$1"; else DAYS="$1"; fi ;;
  esac
  shift
done

case "$CMD" in
  list|who)
    _a=$(_q "$(jq -cn --argjson all "$([ "$ALL" = 1 ] && echo true || echo false)" '{op:"list", all:$all}')")
    [ "$(printf '%s' "$_a" | jq -r .status)" = ok ] || { _bad "$(printf '%s' "$_a" | jq -r .error)"; exit 1; }
    echo ""
    printf '  %s%s on %s%s\n' "$B" "$([ "$ALL" = 1 ] && echo "Accounts" || echo "Administrators")" "$(printf '%s' "$_a" | jq -r .site)" "$R"
    echo "  ────────────────────────────────────────────────────────────"
    _n=$(printf '%s' "$_a" | jq '.users | length')
    [ "$_n" -gt 0 ] || echo "  None."
    _i=0
    while [ "$_i" -lt "$_n" ]; do
      _x=$(printf '%s' "$_a" | jq -c ".users[$_i]")
      printf '  %-20s %-26s %s\n' "$(printf '%s' "$_x" | jq -r .login)" "$(printf '%s' "$_x" | jq -r '.name[0:26]')" \
        "$(printf '%s' "$_x" | jq -r 'if .admin then "administrator" else .roles end')"
      printf '  %s%-20s%s %s\n' "$DIM" "" "$R" "$(_mfa_words "$_x")"
      _i=$((_i + 1))
    done
    [ "$ALL" = 1 ] || { echo ""; echo "  Everyone, not just administrators: wasp-users.sh list --all"; }
    echo "  Help one of them:  wasp-users.sh password|unlock|mfa-grace|mfa-reset <login>" ;;

  add|create)
    # 10.45: the first 10.44 install needed wp-cli pasted from the runbook to
    # give the operator an account. WHO is the login here, DAYS the email.
    [ -n "$WHO" ] && [ -n "$DAYS" ] || { echo "✗ Usage: wasp-users.sh add <login> <email> [--role administrator]" >&2; exit 2; }
    if [ "$YES" != 1 ]; then
      _tty || { echo "✗ Not on a terminal: add --yes once you have confirmed who the account is for." >&2; exit 2; }
      echo ""
      printf '  Create %s%s%s (%s) as %s%s%s on this site?
' "$B" "$WHO" "$R" "$DAYS" "$B" "$ROLE" "$R"
      [ "$ROLE" = administrator ] && echo "  An administrator can change everything, including who else is one."
      printf '  Type the login again to go ahead: '
      read -r _c || exit 1
      [ "$_c" = "$WHO" ] || { echo "  Not confirmed. Nothing changed."; exit 1; }
    fi
    _a=$(_q "$(jq -cn --arg l "$WHO" --arg e "$DAYS" --arg r "$ROLE" '{op:"create", login:$l, email:$e, role:$r}')")
    [ "$(printf '%s' "$_a" | jq -r .status)" = ok ] || { _bad "$(printf '%s' "$_a" | jq -r .error)"; exit 1; }
    _ok "Account ${WHO} created (user ID $(printf '%s' "$_a" | jq -r .id)), role ${ROLE}. No password was set that anyone knows."
    _ev account.created "$([ "$ROLE" = administrator ] && echo high || echo low)" "Account ${WHO} created by hand as ${ROLE}" \
      user="$WHO" role="$ROLE" by="$(_by)"
    _audit "add ${WHO} ${ROLE} by $(_by)"
    _a=$(_q "$(jq -cn --arg w "$WHO" '{op:"reset_link", who:$w}')")
    if [ "$(printf '%s' "$_a" | jq -r .status)" = ok ]; then
      echo ""
      printf '  Link for %s to set their password, valid %s hours, usable once:

' "$WHO" "$(printf '%s' "$_a" | jq -r .hours)"
      printf '    %s%s%s

' "$B" "$(printf '%s' "$_a" | jq -r .url)" "$R"
      _note "Send it to them directly, not in a group chat: anyone holding it sets the password."
      _note "The login page and this link answer only from the admin network (ADMIN_CIDR)."
      [ "$ROLE" = administrator ] && _note "They are asked to set up two-factor when they first sign in."
    else
      _bad "The account exists, but no link was made: $(printf '%s' "$_a" | jq -r .error)"
      _note "Make one:  wasp-users.sh password ${WHO} --link"
    fi ;;

  show)
    _resolve "$WHO"; _card "$U"
    _lw=$(_lock_words "$(_locks locks "$IP")")
    if [ -n "$_lw" ]; then printf '%s\n' "$_lw" | sed 's/^/     Locked      /'
    else echo "     Locked      no"; fi
    echo "" ;;

  password|reset|reset-password)
    _resolve "$WHO"; _card "$U"
    if [ -z "$METHOD" ]; then
      _tty || { echo "✗ Choose how: --email, --link or --temp" >&2; exit 2; }
      echo ""
      echo "  How should they get back in?"
      printf '    1) Email a reset link to %s\n' "$(_u .email)"
      echo "         they choose a new password; needs the site's mail to be working"
      echo "    2) Show me a reset link to pass on"
      echo "         for when the email is not arriving; they still choose the password"
      echo "    3) Set a temporary password and show it to me once"
      echo "         for a phone call; signs them out everywhere"
      printf '\n  1, 2 or 3 (Enter to cancel): '
      read -r _c || exit 1
      case "$_c" in 1) METHOD=email ;; 2) METHOD=link ;; 3) METHOD=temp ;; *) echo "  Cancelled."; exit 1 ;; esac
    fi
    case "$METHOD" in
      email) _confirm "email a password reset link" ;;
      link)  _confirm "make a password reset link" ;;
      temp)  _confirm "set a temporary password" ;;
    esac
    case "$METHOD" in
      email)
        _a=$(_q "$(jq -cn --arg w "$(_u .id)" '{op:"reset_email", who:$w}')")
        if [ "$(printf '%s' "$_a" | jq -r .status)" = ok ]; then
          _ok "WordPress has sent its password reset email to $(_u .email)."
          _note "Their old password still works until they choose a new one."
          _note "Nothing arrived in ten minutes (check spam)? Mail: wp-mail.sh doctor;"
          _note "or skip email: wasp-users.sh password $(_u .login) --link"
        else
          _bad "The reset email was not sent: $(printf '%s' "$_a" | jq -r .error)"
          _note "Usually the site's mail. Check it: wp-mail.sh doctor"
          _note "Or give them a link yourself:  wasp-users.sh password $(_u .login) --link"
          exit 1
        fi ;;
      link)
        _a=$(_q "$(jq -cn --arg w "$(_u .id)" '{op:"reset_link", who:$w}')")
        [ "$(printf '%s' "$_a" | jq -r .status)" = ok ] || { _bad "$(printf '%s' "$_a" | jq -r .error)"; exit 1; }
        echo ""
        printf '  Reset link for %s, valid %s hours, usable once:\n\n' "$(_u .login)" "$(printf '%s' "$_a" | jq -r .hours)"
        printf '    %s%s%s\n\n' "$B" "$(printf '%s' "$_a" | jq -r .url)" "$R"
        _note "Send it to them directly (a text, or a message they are expecting)."
        _note "Anyone holding it can set the password, so not in a group chat."
        _note "Their old password still works until they use it." ;;
      temp)
        _a=$(_q "$(jq -cn --arg w "$(_u .id)" --argjson k "$([ "$KEEP" = 1 ] && echo true || echo false)" '{op:"temp_password", who:$w, keep_sessions:$k}')")
        [ "$(printf '%s' "$_a" | jq -r .status)" = ok ] || { _bad "$(printf '%s' "$_a" | jq -r .error)"; exit 1; }
        echo ""
        printf '  Temporary password for %s:\n\n' "$(_u .login)"
        printf '    %s%s%s\n\n' "$B" "$(printf '%s' "$_a" | jq -r .password)" "$R"
        _note "Lower case, no 0, O, 1 or l, so it can be read out. The dashes are part"
        _note "of it. Ask them to change it after signing in: Profile, New Password."
        [ "$KEEP" = 1 ] || _note "Every session they had open is signed out." ;;
    esac
    _ev account.password_reset "$([ "$(_u .admin)" = true ] && echo medium || echo low)" \
      "Password reset for $(_u .login) by ${METHOD}" user="$(_u .login)" method="$METHOD" admin="$(_u .admin)" by="$(_by)"
    _audit "password ${METHOD} $(_u .login) by $(_by)"
    _also ;;

  unlock)
    _resolve "$WHO"
    _lk=$(_locks locks "$IP")
    _lw=$(_lock_words "$_lk")
    if [ -z "$_lw" ]; then
      _ok "$(_u .login) is not locked out by the site's sign-in limit."
      if [ -z "$IP" ]; then
        _note "Still refused? Ask them for the exact message:"
        _note "  'Too many failed attempts' from a new address: wasp-users.sh unlock $(_u .login) --ip <their address>"
        _note "  'Two-factor authentication is required': wasp-users.sh mfa-grace $(_u .login)"
        _note "  a 403 page, or the site not loading at all: a CrowdSec ban (SUPPORT-RUNBOOK.md, Un-banning)"
      fi
    else
      printf '%s\n' "$_lw" | sed 's/^/  Found: /'
      _confirm "clear the lockout"
      _locks unlock "$IP" >/dev/null
      _ok "Cleared. $(_u .login) can try again now."
      _note "If it happens again straight away, someone is still guessing: check"
      _note "wp-forensics.sh timeline before clearing it a second time."
      _ev account.unlock low "Sign-in lockout cleared for $(_u .login)" user="$(_u .login)" by="$(_by)"
      _audit "unlock $(_u .login) by $(_by)"
    fi
    # The address, if one is in play, may also be banned by CrowdSec.
    for _ip in $( { _fail_ips; [ -n "$IP" ] && echo "$IP"; } | awk 'NF && !s[$0]++' | tail -5); do
      if podman exec crowdsec cscli decisions list --ip "$_ip" -o raw 2>/dev/null | grep -q "$_ip"; then
        _warn "CrowdSec is also banning ${_ip}. The site lockout is cleared; that ban is separate."
        _note "Lift it if this really is them:  doas podman exec crowdsec cscli decisions delete --ip ${_ip}"
      fi
    done ;;

  mfa-grace|grace)
    _resolve "$WHO"; _card "$U"
    [ -n "$DAYS" ] || DAYS=$(_u .grace_days)
    case "$DAYS" in ''|*[!0-9]*) echo "Days must be a number from 1 to 30" >&2; exit 2 ;; esac
    { [ "$DAYS" -ge 1 ] && [ "$DAYS" -le 30 ]; } || { echo "Days must be from 1 to 30" >&2; exit 2; }
    if [ "$(_u .mfa_enrolled)" = true ] && [ "$(_u .mfa_plugin)" = true ]; then
      _ok "$(_u .login) already has two-factor set up. Nothing to do."
      _note "Lost the device? wasp-users.sh mfa-reset $(_u .login)"
      exit 0
    fi
    [ "$(_u .mfa_required)" = true ] || _note "Two-factor is not required for this account at the moment; the time is set anyway."
    _confirm "give $(_u .login) ${DAYS} day(s) to set up two-factor"
    _do_grace "$DAYS" ;;

  mfa-reset|lost-device)
    _resolve "$WHO"; _card "$U"
    if [ "$(_u .mfa_enrolled)" = false ] && [ "$(_u .backup_codes)" = 0 ]; then
      _note "No second factor is set up on this account, so there is nothing to remove."
      [ "$(_u .grace_over)" = true ] && _note "They are blocked because the setup time ended: wasp-users.sh mfa-grace $(_u .login)"
      exit 0
    fi
    echo ""
    echo "  This removes their authenticator, backup codes and security keys, and"
    echo "  signs them out everywhere. They then sign in with the password alone"
    printf '  and set up a new authenticator within %s days.\n' "$(_u .grace_days)"
    _confirm "remove $(_u .login)'s two-factor"
    _a=$(_q "$(jq -cn --arg w "$(_u .id)" '{op:"mfa_reset", who:$w}')")
    [ "$(printf '%s' "$_a" | jq -r .status)" = ok ] || { _bad "$(printf '%s' "$_a" | jq -r '.error // "account not found"')"; exit 1; }
    U=$(printf '%s' "$_a" | jq -c .user)
    _ok "Two-factor removed for $(_u .login). The old authenticator and backup codes no longer work."
    _note "Tell them: sign in with your password, open Profile, Two-Factor Options,"
    _note "set up the authenticator app again and PRINT the backup codes this time."
    _note "They have until $(_u .grace_deadline_text)."
    _ev account.mfa_reset high "Two-factor removed for $(_u .login) (lost device)" user="$(_u .login)" \
      admin="$(_u .admin)" by="$(_by)"
    _audit "mfa-reset $(_u .login) by $(_by)"
    _locks unlock >/dev/null 2>&1 || true ;;

  *) _usage >&2; exit 2 ;;
esac
exit 0
