<?php
/**
 * test-siem-events.php — the WordPress half of wasp-events.log (10.31)
 *
 * 09-wasp-events.php writes the same JSON lines as wasp-event.sh on the VM,
 * from inside WordPress, where the input is a visitor's or an intruder's. This
 * checks the shape matches the host tool's (schema v1), that hostile values
 * cannot break a line or overwrite a field, that a failure to write never
 * reaches the page, and that 07-wasp-alerts.php copies every security change
 * to it whether or not that change is emailed.
 *
 * Run: php test/test-siem-events.php
 */
define('ABSPATH', sys_get_temp_dir());
$repo = getenv('WASP_TEST_REPO') ?: dirname(__DIR__);
$log = tempnam(sys_get_temp_dir(), 'wasp-ev');
define('WASP_EVENT_LOG', $log);
define('WASP_ALERTS_CONFIG', '/nonexistent/alerts.ini');
function add_action() {} function add_filter() {}
function home_url() { return 'https://shop.example'; }
function wp_parse_url($u, $c = -1) { return parse_url($u, $c); }
function wp_get_current_user() { return null; }
class WP_User { public $ID = 0; function exists() { return false; } }
$_SERVER['REMOTE_ADDR'] = '198.51.100.7';
$_SERVER['HTTP_USER_AGENT'] = "curl/8\r\nX-Injected: 1";
require $repo . '/payload/mu-plugins/09-wasp-events.php';
require $repo . '/payload/mu-plugins/07-wasp-alerts.php';

$pass = 0; $fail = 0;
function t($ok, $what, $got = null) {
    global $pass, $fail;
    if ($ok) { $pass++; echo "  [PASS] $what\n"; }
    else { $fail++; echo "  [FAIL] $what\n         " . json_encode($got) . "\n"; }
}
function lines($f) {
    return array_values(array_filter(explode("\n", file_get_contents($f)), 'strlen'));
}
echo "\nSecurity events from WordPress\n";

wasp_event('login.lockout', 'high', "two\nlines \"quoted\" \\ back", array(
    'user' => 'alice', 'type' => 'evil', 'Bad Key' => 'x', 'source' => 'wp-login-guard',
    'long' => str_repeat('é', 900)), '203.0.113.9');
$l = lines($log);
$e = json_decode($l[0] ?? '', true);
t(count($l) === 1 && is_array($e), 'one valid JSON object per line', $l);
t(($e['srcip'] ?? '') === '203.0.113.9' && $e['wasp']['v'] === 1 && $e['wasp']['type'] === 'login.lockout'
  && $e['wasp']['severity'] === 'high' && $e['wasp']['source'] === 'wp-login-guard', 'the same shape as wasp-event.sh: srcip top-level, the rest under wasp', $e);
t($e['wasp']['type'] === 'login.lockout' && ($e['wasp']['x_type'] ?? '') === 'evil' && !isset($e['wasp']['Bad Key']),
  'an extra field cannot overwrite type; bad keys dropped', $e['wasp']);
t($e['wasp']['msg'] === 'two lines "quoted" \\ back', 'a newline becomes a space; quotes and backslashes survive', $e['wasp']['msg']);
t(strlen($e['wasp']['long']) <= 1000 && mb_check_encoding($e['wasp']['long'], 'UTF-8'), 'a long multibyte value is cut to valid UTF-8', strlen($e['wasp']['long']));
t($e['wasp']['site'] === 'shop.example', 'site is the site address', $e['wasp']['site']);

file_put_contents($log, '');
wasp_event('Bad Type!', 'urgent', 'x', array(), '192.0.2.4; drop');
$e = json_decode(lines($log)[0] ?? '', true);
t($e['wasp']['type'] === 'unknown' && $e['wasp']['severity'] === 'info' && !isset($e['srcip']),
  'an invalid type, severity or address is replaced or left out, never written as given', $e);

// A log folder that does not exist: run in a separate PHP, since the path is a
// constant. Nothing written, nothing created, nothing thrown.
$nodir = sys_get_temp_dir() . '/wasp-nodir-' . getmypid() . '/x/e.log';
$out = trim((string) shell_exec(escapeshellarg(PHP_BINARY) . ' -r ' . escapeshellarg(
    'define("ABSPATH","/tmp/"); function add_action(){} function add_filter(){}'
    . ' define("WASP_EVENT_LOG", ' . var_export($nodir, true) . ');'
    . ' require ' . var_export($repo . '/payload/mu-plugins/09-wasp-events.php', true) . ';'
    . ' var_export(wasp_event("x.y", "high", "m"));') . ' 2>&1'));
$ok = $out === 'false' && !file_exists(dirname(dirname($nodir)));
t($ok, 'no log folder: returns false, creates nothing, throws nothing', $out);

echo "\n── 07-wasp-alerts.php copies each change\n";
file_put_contents($log, '');
wasp_alerts_add('admin_role', 'Administrator added: bob <bob@shop.example> (user 7)', array('Role: administrator'), 'role:7');
wasp_alerts_add('admin_role', 'Administrator added: bob <bob@shop.example> (user 7)', array('Role: administrator'), 'role:7');
wasp_alerts_add('code_change', 'Plugin activated: hello', array('hello/hello.php'));
$ev = array_map(function ($x) { return json_decode($x, true); }, lines($log));
t(count($ev) === 2, 'with no alerts.ini (email off), every change is still an event, once per key', lines($log));
t(($ev[0]['wasp']['type'] ?? '') === 'wp.admin_role' && $ev[0]['wasp']['severity'] === 'high' && $ev[0]['srcip'] === '198.51.100.7'
  && $ev[0]['wasp']['source'] === 'wp-alerts' && $ev[0]['wasp']['detail'] === 'Role: administrator',
  'wp.admin_role: high, the address, the detail', $ev[0] ?? null);
t(($ev[1]['wasp']['type'] ?? '') === 'wp.code_change' && $ev[1]['wasp']['severity'] === 'medium', 'wp.code_change: medium', $ev[1] ?? null);
t(strpos($ev[0]['wasp']['agent'] ?? '', "\n") === false && strpos($ev[0]['wasp']['agent'] ?? '', "\r") === false,
  'the browser string cannot add a line', $ev[0]['wasp']['agent'] ?? null);

@unlink($log);
echo "\n";
if ($fail > 0) { echo "SIEM events (PHP): $fail FAILED\n"; exit(1); }
echo "SIEM events (PHP): all $pass checks passed\n";
