<?php
/**
 * Plugin Name: WASP Security Events
 * Description: Writes security events from inside WordPress (login lockouts, administrator and settings changes, blocked embeds) as JSON lines to the same log as the VM's own tools, for a SIEM to read. No settings, no wp-admin screen.
 * Version: 1.0
 *
 * WHY THIS EXISTS
 *
 * The VM's tools write one JSON object per line to wasp-events.log
 * (payload/bin/wasp-event.sh; docs/SIEM.md lists every type and field). Some
 * of the most useful events happen inside WordPress, where those tools cannot
 * see: a lockout after repeated failed sign-ins, an administrator added
 * through a stolen session, the site address changed. This is the WordPress
 * half: the same file, the same shape, so a SIEM rule written for one reads
 * the other.
 *
 * The file is the Apache log folder as the container sees it
 * (/var/log/apache2, which is /home/wpuser/wp/logs on the VM), created 33:33
 * by wasp-event.sh. Nothing is written when the folder is missing, and a
 * write that fails is dropped: an event log must never break a page.
 *
 * Loaded after 02-wpvm-login-guard.php and 07-wasp-alerts.php, which call
 * wasp_event() only from hooks that run once every mu-plugin has loaded, and
 * check function_exists() first all the same.
 *
 * NOTHING SECRET: no password, reset key, session token or application
 * password, and no visitor address for the anonymous browser reports
 * (08-wasp-csp-report.php keeps none).
 */

if (!defined('ABSPATH')) {
    exit;
}
if (!defined('WASP_EVENT_LOG')) {
    define('WASP_EVENT_LOG', '/var/log/apache2/wasp-events.log');
}

/** The VM's name, which the container does not share: vars.sh is not mounted, so the site's address stands in. */
function wasp_event_site() {
    $h = function_exists('home_url') ? wp_parse_url(home_url(), PHP_URL_HOST) : '';
    return is_string($h) ? $h : '';
}

/** Same rules as wasp-event.sh: one line, no control characters, a byte cap that leaves valid UTF-8. */
function wasp_event_clean($s, $max = 1000) {
    $s = preg_replace('/[\x00-\x1F\x7F]+/', ' ', (string) $s);
    if (strlen($s) > $max) {
        $s = substr($s, 0, $max);
        // Drop a multibyte character the cut split.
        $s = preg_replace('/[\xC0-\xFF][\x80-\xBF]*$/', '', $s);
    }
    if (function_exists('mb_check_encoding') && !mb_check_encoding($s, 'UTF-8')) {
        $s = mb_convert_encoding($s, 'UTF-8', 'UTF-8');
    }
    return $s;
}

/**
 * Append one event. $type like "login.lockout"; $severity info|low|medium|high|critical;
 * $fields a flat array of extra values (lowercase keys); $srcip the client, if there is one.
 */
function wasp_event($type, $severity, $msg, array $fields = array(), $srcip = '') {
    $file = WASP_EVENT_LOG;
    if (!@is_dir(dirname($file))) {
        return false;
    }
    $type = preg_match('/^[a-z0-9._-]{1,64}$/', (string) $type) ? $type : 'unknown';
    $severity = in_array($severity, array('info', 'low', 'medium', 'high', 'critical'), true) ? $severity : 'info';
    $wasp = array(
        'v'        => 1,
        'type'     => $type,
        'severity' => $severity,
        'msg'      => wasp_event_clean($msg, 500),
        'host'     => '',
        'site'     => wasp_event_site(),
        'source'   => 'wordpress',
        'release'  => '',
    );
    $n = 0;
    foreach ($fields as $k => $v) {
        if (!is_string($k) || !preg_match('/^[a-z][a-z0-9_]{0,31}$/', $k) || ++$n > 24) {
            continue;
        }
        if ($k === 'source') {
            $wasp['source'] = preg_match('/^[a-z0-9._-]{1,32}$/', (string) $v) ? $v : 'wordpress';
            continue;
        }
        if (isset($wasp[$k])) {
            $k = 'x_' . $k;
        }
        $wasp[$k] = wasp_event_clean(is_scalar($v) ? (string) $v : json_encode($v));
    }
    $line = array('timestamp' => gmdate('Y-m-d\TH:i:s\Z'));
    if ($srcip !== '' && filter_var($srcip, FILTER_VALIDATE_IP)) {
        $line['srcip'] = $srcip;
    }
    $line['wasp'] = $wasp;
    $json = json_encode($line, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE);
    if (!is_string($json) || strlen($json) > 3800) {
        return false;
    }
    return @file_put_contents($file, $json . "\n", FILE_APPEND | LOCK_EX) !== false;
}

// ── Updates WordPress makes itself ───────────────────────────────────────────
// On this VM wp-admin cannot install or update code (DISALLOW_FILE_MODS), so
// these normally never fire: updates go through wp-plugins.sh, which writes
// its own update events. Where an operator has allowed file changes, the same
// window is recorded from here, once per request.
add_filter('upgrader_pre_install', function ($return, $extra = array()) {
    if (empty($GLOBALS['wasp_event_update_open'])) {
        $GLOBALS['wasp_event_update_open'] = 1;
        $what = is_array($extra) ? (string) ($extra['plugin'] ?? $extra['theme'] ?? ($extra['type'] ?? '')) : '';
        wasp_event('update', 'info', 'Update started inside WordPress', array(
            'phase' => 'start', 'component' => 'wordpress', 'targets' => $what, 'window_secs' => '900',
        ));
    }
    return $return;
}, 10, 2);
add_action('upgrader_process_complete', function ($upgrader, $extra = array()) {
    $kind = is_array($extra) ? (string) ($extra['type'] ?? '') : '';
    $items = array();
    if (is_array($extra)) {
        foreach (array('plugins', 'themes') as $k) {
            if (!empty($extra[$k]) && is_array($extra[$k])) {
                $items = array_merge($items, $extra[$k]);
            }
        }
    }
    wasp_event('update', 'info', 'Update finished inside WordPress', array(
        'phase' => 'end', 'component' => 'wordpress', 'kind' => $kind,
        'changed' => implode(' ', array_slice($items, 0, 40)), 'result' => 'ok',
    ));
    $GLOBALS['wasp_event_update_open'] = 0;
}, 10, 2);
