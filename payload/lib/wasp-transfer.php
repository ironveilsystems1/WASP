<?php
/**
 * Plugin Name: WASP Site Transfer
 * Description: Lets the WASP server that will host this site copy it over the network: files and database, in steps, after you create a one-time transfer code. Remove the plugin when the move is done.
 * Version: 1.0.0
 * Requires at least: 5.0
 * Requires PHP: 7.2
 * Author: IronVeil Systems
 * Author URI: https://ironveil.systems
 * License: GPL-2.0-or-later
 * Text Domain: wasp-transfer
 *
 * HOW IT WORKS
 *
 * The site's administrator creates a transfer code under Tools > WASP Transfer
 * and gives it to whoever runs the WASP server. The server then asks this site,
 * over HTTPS, to build an export in steps (each request does a few seconds of
 * work, so no host time limit is hit), downloads the pieces, checks each one
 * against its SHA-256, and tells this site to delete them.
 *
 * SECURITY
 *
 * - Nothing is reachable without the code. Only its SHA-256 is stored; it is
 *   compared in constant time, sent in a request header (never in a URL), and
 *   expires after 24 hours or after one completed transfer, whichever is
 *   first. Ten wrong codes lock it; the administrator makes a new one.
 * - The export is written to a directory with a random 128-bit name, refused
 *   to the web by .htaccess and web.config, and deleted when the transfer
 *   finishes, the code is revoked or expires, or the plugin is deactivated.
 * - Downloads are served only by name from the export's own manifest.
 * - Plain HTTP is refused unless the administrator allows it, because the
 *   code and the site's data would travel readable.
 *
 * Written for PHP 7.2 and later and WordPress 5.0 and later: the sites this
 * moves are often old ones.
 */

if (!defined('ABSPATH')) {
	exit;
}

define('WASP_TRANSFER_VERSION', '1.0.0');
define('WASP_TRANSFER_OPT', 'wasp_transfer_code');
define('WASP_TRANSFER_JOB', 'wasp_transfer_job');
define('WASP_TRANSFER_NS', 'wasp-transfer/v1');
define('WASP_TRANSFER_TTL', 24 * HOUR_IN_SECONDS);
define('WASP_TRANSFER_MAX_FAILS', 10);
// The three sizes may be set in wp-config.php first (a host with little disk
// can take smaller parts; the tests use small ones to cross every boundary).
if (!defined('WASP_TRANSFER_PART_BYTES')) {
	define('WASP_TRANSFER_PART_BYTES', 256 * 1024 * 1024);   // one piece of the files archive
}
if (!defined('WASP_TRANSFER_MAX_FILE')) {
	define('WASP_TRANSFER_MAX_FILE', 2 * 1024 * 1024 * 1024); // larger files are listed, not copied
}
if (!defined('WASP_TRANSFER_ROWS')) {
	define('WASP_TRANSFER_ROWS', 500);                         // rows per INSERT
}

/* ── The code ─────────────────────────────────────────────────────────────── */

function wasp_transfer_b64url($bytes) {
	return rtrim(strtr(base64_encode($bytes), '+/', '-_'), '=');
}

function wasp_transfer_new_code() {
	$code = 'wtx1.' . wasp_transfer_b64url(random_bytes(32));
	wasp_transfer_cleanup();
	update_option(WASP_TRANSFER_OPT, array(
		'hash'    => hash('sha256', $code),
		'created' => time(),
		'expires' => time() + WASP_TRANSFER_TTL,
		'fails'   => 0,
	), false);
	return $code;
}

function wasp_transfer_state() {
	$s = get_option(WASP_TRANSFER_OPT);
	if (!is_array($s) || empty($s['hash'])) {
		return null;
	}
	if ((int) $s['expires'] < time()) {
		wasp_transfer_cleanup();
		delete_option(WASP_TRANSFER_OPT);
		return null;
	}
	return $s;
}

function wasp_transfer_allow_http() {
	return (bool) get_option('wasp_transfer_allow_http', false);
}

function wasp_transfer_is_https() {
	if (is_ssl()) {
		return true;
	}
	// A proxy or CDN in front that ended TLS.
	$xfp = isset($_SERVER['HTTP_X_FORWARDED_PROTO']) ? strtolower((string) $_SERVER['HTTP_X_FORWARDED_PROTO']) : '';
	return $xfp === 'https';
}

/** REST permission: the code in X-WASP-Transfer, constant-time, with a lockout. */
function wasp_transfer_auth($request) {
	$s = wasp_transfer_state();
	if ($s === null) {
		return new WP_Error('wasp_transfer_no_code', 'No transfer code is active on this site.', array('status' => 403));
	}
	if ((int) $s['fails'] >= WASP_TRANSFER_MAX_FAILS) {
		return new WP_Error('wasp_transfer_locked', 'Too many wrong codes. Create a new code under Tools > WASP Transfer.', array('status' => 403));
	}
	if (!wasp_transfer_is_https() && !wasp_transfer_allow_http()) {
		return new WP_Error('wasp_transfer_https', 'This site is not answering over HTTPS. Use its https:// address.', array('status' => 403));
	}
	$given = (string) $request->get_header('x_wasp_transfer');
	if ($given === '' || !hash_equals((string) $s['hash'], hash('sha256', $given))) {
		$s['fails'] = (int) $s['fails'] + 1;
		update_option(WASP_TRANSFER_OPT, $s, false);
		return new WP_Error('wasp_transfer_denied', 'Wrong transfer code.', array('status' => 403));
	}
	return true;
}

/* ── The export directory ─────────────────────────────────────────────────── */

function wasp_transfer_job() {
	$j = get_option(WASP_TRANSFER_JOB);
	return is_array($j) ? $j : null;
}

function wasp_transfer_save_job($j) {
	// The list of what was left out is for the operator to read; past a few
	// thousand entries it only makes the option heavy. The count stays right.
	if (count($j['skipped']) > 2000) {
		$j['skipped_more'] = (isset($j['skipped_more']) ? (int) $j['skipped_more'] : 0) + count($j['skipped']) - 2000;
		$j['skipped'] = array_slice($j['skipped'], 0, 2000);
	}
	update_option(WASP_TRANSFER_JOB, $j, false);
}

function wasp_transfer_rrmdir($dir) {
	if (!is_dir($dir) || is_link($dir)) {
		return;
	}
	$items = scandir($dir);
	if ($items === false) {
		return;
	}
	foreach ($items as $i) {
		if ($i === '.' || $i === '..') {
			continue;
		}
		$p = $dir . '/' . $i;
		if (is_dir($p) && !is_link($p)) {
			wasp_transfer_rrmdir($p);
		} else {
			@unlink($p);
		}
	}
	@rmdir($dir);
}

/** Delete the export and forget the job. The code is a separate matter. */
function wasp_transfer_cleanup() {
	$j = wasp_transfer_job();
	if ($j && !empty($j['dir']) && strpos(basename($j['dir']), 'wasp-transfer-') === 0) {
		wasp_transfer_rrmdir($j['dir']);
	}
	delete_option(WASP_TRANSFER_JOB);
}

function wasp_transfer_make_dir() {
	$base = WP_CONTENT_DIR;
	$dir = $base . '/wasp-transfer-' . bin2hex(random_bytes(16));
	if (!wp_mkdir_p($dir)) {
		$up = wp_upload_dir();
		$dir = $up['basedir'] . '/wasp-transfer-' . bin2hex(random_bytes(16));
		if (!wp_mkdir_p($dir)) {
			return null;
		}
	}
	@chmod($dir, 0700);
	file_put_contents($dir . '/index.php', "<?php\n// Silence.\n");
	file_put_contents($dir . '/.htaccess', "Require all denied\n<IfModule !mod_authz_core.c>\nDeny from all\n</IfModule>\n");
	file_put_contents($dir . '/web.config', '<?xml version="1.0"?><configuration><system.webServer><authorization><deny users="*" /></authorization></system.webServer></configuration>' . "\n");
	return $dir;
}

/* ── What is copied ───────────────────────────────────────────────────────── */

/** Each root as [absolute path, name inside the archive]. */
function wasp_transfer_roots() {
	$abs = rtrim(str_replace('\\', '/', ABSPATH), '/');
	$roots = array(array($abs, ''));
	$wc = rtrim(str_replace('\\', '/', WP_CONTENT_DIR), '/');
	if (strpos($wc . '/', $abs . '/') !== 0) {
		$roots[] = array($wc, 'wp-content');   // wp-content kept outside the WordPress directory
	}
	return $roots;
}

/** Directories never copied: other backups, caches, and this export itself. */
function wasp_transfer_skip_dir($rel) {
	$skip = array(
		'wp-content/cache', 'wp-content/updraft', 'wp-content/ai1wm-backups',
		'wp-content/backups-dup-lite', 'wp-content/backups-dup-pro', 'wp-content/wpvividbackups',
		'wp-content/backup-db', 'wp-content/uploads/backwpup', 'wp-content/et-cache',
		'wp-content/litespeed', 'wp-content/w3tc-config', 'wp-content/upgrade',
	);
	if (in_array($rel, $skip, true)) {
		return true;
	}
	$b = basename($rel);
	if (strpos($b, 'wasp-transfer-') === 0) {
		return true;
	}
	if ($b === '.git' || $b === 'node_modules' || strpos($b, 'backwpup-') === 0) {
		return true;
	}
	return false;
}

/* ── Database ─────────────────────────────────────────────────────────────── */

function wasp_transfer_tables() {
	global $wpdb;
	$like = $wpdb->esc_like($wpdb->base_prefix) . '%';
	$names = $wpdb->get_col($wpdb->prepare('SHOW TABLES LIKE %s', $like));
	$out = array();
	foreach ((array) $names as $t) {
		$out[] = (string) $t;
	}
	return $out;
}

function wasp_transfer_qi($name) {
	return '`' . str_replace('`', '``', $name) . '`';
}

function wasp_transfer_sql_value($v, $binary) {
	global $wpdb;
	if ($v === null) {
		return 'NULL';
	}
	if ($binary) {
		return $v === '' ? "''" : '0x' . bin2hex($v);
	}
	if ($wpdb->dbh instanceof mysqli) {
		return "'" . mysqli_real_escape_string($wpdb->dbh, $v) . "'";
	}
	return "'" . addslashes($v) . "'";
}

/** Append text to the dump: each step adds one gzip member, which gzip -d reads as one stream. */
function wasp_transfer_dump_write($j, $sql) {
	$gz = gzopen($j['dir'] . '/database.sql.gz', 'ab6');
	if (!$gz) {
		return false;
	}
	gzwrite($gz, $sql);
	gzclose($gz);
	return true;
}

/** Up to $budget seconds of the database. Returns the job. */
function wasp_transfer_db_step($j, $deadline) {
	global $wpdb;
	if ($j['db']['ti'] === 0 && $j['db']['offset'] === 0 && empty($j['db']['started'])) {
		$head = "-- WASP Site Transfer " . WASP_TRANSFER_VERSION . "\n"
			. "-- site: " . home_url() . "\n-- table_prefix: " . $wpdb->base_prefix . "\n"
			. "SET NAMES utf8mb4;\nSET foreign_key_checks = 0;\nSET unique_checks = 0;\nSET sql_mode = 'NO_AUTO_VALUE_ON_ZERO';\n";
		wasp_transfer_dump_write($j, $head);
		$j['db']['started'] = 1;
	}
	while ($j['db']['ti'] < count($j['db']['tables'])) {
		if (microtime(true) > $deadline) {
			return $j;
		}
		$t = $j['db']['tables'][$j['db']['ti']];
		$qt = wasp_transfer_qi($t);
		if ($j['db']['offset'] === 0) {
			$create = $wpdb->get_row('SHOW CREATE TABLE ' . $qt, ARRAY_N);
			if (!$create || empty($create[1])) {
				$j['skipped'][] = 'table ' . $t . ': SHOW CREATE TABLE failed';
				$j['db']['ti']++;
				continue;
			}
			if (stripos($create[1], 'CREATE ALGORITHM') === 0 || stripos($create[1], 'CREATE VIEW') === 0) {
				$j['skipped'][] = 'view ' . $t;
				$j['db']['ti']++;
				continue;
			}
			wasp_transfer_dump_write($j, "\nDROP TABLE IF EXISTS " . $qt . ";\n" . $create[1] . ";\n");
			$j['db']['cols'] = array();
			$j['db']['order'] = '';
			foreach ((array) $wpdb->get_results('SHOW COLUMNS FROM ' . $qt, ARRAY_A) as $c) {
				$j['db']['cols'][] = preg_match('/blob|binary/i', $c['Type']) ? 1 : 0;
				if ($c['Key'] === 'PRI' && $j['db']['order'] === '') {
					$j['db']['order'] = $c['Field'];
				}
			}
			$j['progress']['tables_done'] = $j['db']['ti'];
		}
		$order = $j['db']['order'] !== '' ? ' ORDER BY ' . wasp_transfer_qi($j['db']['order']) : '';
		$rows = $wpdb->get_results(
			'SELECT * FROM ' . $qt . $order . ' LIMIT ' . (int) $j['db']['offset'] . ', ' . WASP_TRANSFER_ROWS,
			ARRAY_N
		);
		if ($wpdb->last_error !== '') {
			$j['error'] = 'Reading ' . $t . ': ' . $wpdb->last_error;
			return $j;
		}
		if (!empty($rows)) {
			$vals = array();
			foreach ($rows as $r) {
				$cells = array();
				foreach ($r as $i => $v) {
					$cells[] = wasp_transfer_sql_value($v, !empty($j['db']['cols'][$i]));
				}
				$vals[] = '(' . implode(',', $cells) . ')';
			}
			if (!wasp_transfer_dump_write($j, 'INSERT INTO ' . $qt . ' VALUES ' . implode(",\n", $vals) . ";\n")) {
				$j['error'] = 'Cannot write the database dump (disk full?)';
				return $j;
			}
			$j['progress']['rows'] += count($rows);
		}
		if (count((array) $rows) < WASP_TRANSFER_ROWS) {
			$j['db']['ti']++;
			$j['db']['offset'] = 0;
		} else {
			$j['db']['offset'] += WASP_TRANSFER_ROWS;
		}
	}
	wasp_transfer_dump_write($j, "\nSET foreign_key_checks = 1;\nSET unique_checks = 1;\n-- end of dump\n");
	$j['progress']['tables_done'] = count($j['db']['tables']);
	$j['phase'] = 'list';
	return $j;
}

/* ── File list ────────────────────────────────────────────────────────────── */

/** Walk the roots, a directory at a time, into files.lst (one "abs\tname\tsize" per line). */
function wasp_transfer_list_step($j, $deadline) {
	$lst = fopen($j['dir'] . '/files.lst', 'ab');
	if (!$lst) {
		$j['error'] = 'Cannot write the file list';
		return $j;
	}
	while (!empty($j['list']['stack'])) {
		if (microtime(true) > $deadline) {
			break;
		}
		$top = array_pop($j['list']['stack']);
		$abs = $top[0];
		$rel = $top[1];
		$items = @scandir($abs);
		if ($items === false) {
			$j['skipped'][] = 'unreadable directory ' . ($rel === '' ? '/' : $rel);
			continue;
		}
		foreach ($items as $i) {
			if ($i === '.' || $i === '..') {
				continue;
			}
			$p = $abs . '/' . $i;
			$r = $rel === '' ? $i : $rel . '/' . $i;
			if (strpos($r, "\t") !== false || strpos($r, "\n") !== false) {
				$j['skipped'][] = 'name with a tab or newline: ' . str_replace(array("\t", "\n"), ' ', $r);
				continue;
			}
			if (is_link($p)) {
				$j['skipped'][] = 'link ' . $r;
				continue;
			}
			if (is_dir($p)) {
				if (!wasp_transfer_skip_dir($r)) {
					$j['list']['stack'][] = array($p, $r);
				}
				continue;
			}
			if (!is_file($p)) {
				continue;
			}
			$sz = @filesize($p);
			if ($sz === false || !is_readable($p)) {
				$j['skipped'][] = 'unreadable ' . $r;
				continue;
			}
			if ($sz > WASP_TRANSFER_MAX_FILE) {
				$j['skipped'][] = 'larger than 2 GB: ' . $r;
				continue;
			}
			fwrite($lst, $p . "\t" . $r . "\t" . $sz . "\n");
			$j['progress']['files_listed']++;
			$j['progress']['bytes_listed'] += $sz;
		}
	}
	fclose($lst);
	if (empty($j['list']['stack'])) {
		$j['phase'] = 'files';
	}
	return $j;
}

/* ── Files archive: one tar stream, cut into parts ────────────────────────── */

/** Write bytes to the stream, starting a new part file at the part size. */
function wasp_transfer_out(&$j, $bytes) {
	$len = strlen($bytes);
	$off = 0;
	while ($off < $len) {
		$room = WASP_TRANSFER_PART_BYTES - $j['tar']['part_bytes'];
		if ($room <= 0) {
			$j['tar']['part']++;
			$j['tar']['part_bytes'] = 0;
			$room = WASP_TRANSFER_PART_BYTES;
		}
		$chunk = substr($bytes, $off, $room);
		$name = sprintf('files.tar.%04d', $j['tar']['part']);
		if (file_put_contents($j['dir'] . '/' . $name, $chunk, FILE_APPEND) === false) {
			return false;
		}
		$j['tar']['part_bytes'] += strlen($chunk);
		$off += strlen($chunk);
	}
	return true;
}

function wasp_transfer_tar_header($name, $size, $mtime, $type = '0') {
	$h = str_pad(substr($name, 0, 100), 100, "\0")
		. str_pad('0000644', 7, '0', STR_PAD_LEFT) . "\0"
		. "0000000\0" . "0000000\0"
		. str_pad(decoct($size), 11, '0', STR_PAD_LEFT) . "\0"
		. str_pad(decoct($mtime), 11, '0', STR_PAD_LEFT) . "\0"
		. '        ' . $type . str_repeat("\0", 100)
		. "ustar\0" . '00' . str_repeat("\0", 32) . str_repeat("\0", 32)
		. str_repeat("\0", 8) . str_repeat("\0", 8) . str_repeat("\0", 155) . str_repeat("\0", 12);
	$sum = 0;
	for ($i = 0; $i < 512; $i++) {
		$sum += ord($h[$i]);
	}
	return substr_replace($h, str_pad(decoct($sum), 6, '0', STR_PAD_LEFT) . "\0 ", 148, 8);
}

function wasp_transfer_pad($size) {
	$r = $size % 512;
	return $r === 0 ? '' : str_repeat("\0", 512 - $r);
}

/** One member: a pax header first when the name does not fit in 100 bytes. */
function wasp_transfer_tar_member(&$j, $abs, $name, $size) {
	$mtime = (int) @filemtime($abs);
	if (strlen($name) > 99) {
		$rec = ' path=' . $name . "\n";
		$n = strlen($rec);
		$len = $n + strlen((string) $n);
		if (strlen((string) $len) !== strlen((string) $n)) {
			$len++;
		}
		$pax = $len . $rec;
		if (!wasp_transfer_out($j, wasp_transfer_tar_header('././@PaxHeader', strlen($pax), $mtime, 'x') . $pax . wasp_transfer_pad(strlen($pax)))) {
			return false;
		}
	}
	$fh = @fopen($abs, 'rb');
	if (!$fh) {
		$j['skipped'][] = 'could not open ' . $name;
		return true;
	}
	if (!wasp_transfer_out($j, wasp_transfer_tar_header($name, $size, $mtime))) {
		fclose($fh);
		return false;
	}
	$done = 0;
	while ($done < $size && !feof($fh)) {
		$buf = fread($fh, min(1048576, $size - $done));
		if ($buf === false || $buf === '') {
			break;
		}
		if (!wasp_transfer_out($j, $buf)) {
			fclose($fh);
			return false;
		}
		$done += strlen($buf);
	}
	fclose($fh);
	if ($done < $size) {
		// The file shrank while it was copied: keep the archive well-formed.
		wasp_transfer_out($j, str_repeat("\0", $size - $done));
		$j['skipped'][] = 'changed while copied (padded): ' . $name;
	}
	return wasp_transfer_out($j, wasp_transfer_pad($size));
}

function wasp_transfer_files_step($j, $deadline) {
	$lst = fopen($j['dir'] . '/files.lst', 'rb');
	if (!$lst) {
		$j['error'] = 'Cannot read the file list';
		return $j;
	}
	fseek($lst, $j['tar']['pos']);
	while (microtime(true) < $deadline) {
		$line = fgets($lst);
		if ($line === false) {
			if (!wasp_transfer_out($j, str_repeat("\0", 1024))) {
				$j['error'] = 'Cannot write the files archive (disk full?)';
				break;
			}
			$j['phase'] = 'hash';
			break;
		}
		$f = explode("\t", rtrim($line, "\n"));
		if (count($f) === 3) {
			$size = (int) $f[2];
			$now = @filesize($f[0]);
			if ($now !== false && $now < $size) {
				$size = (int) $now;
			}
			if (!wasp_transfer_tar_member($j, $f[0], $f[1], $size)) {
				$j['error'] = 'Cannot write the files archive (disk full?)';
				break;
			}
			$j['progress']['files_done']++;
			$j['progress']['bytes_done'] += $size;
		}
		$j['tar']['pos'] = ftell($lst);
	}
	fclose($lst);
	return $j;
}

/* ── Hashes and the manifest ──────────────────────────────────────────────── */

function wasp_transfer_hash_step($j, $deadline) {
	if (!isset($j['artifacts'])) {
		$j['artifacts'] = array();
		$names = array('database.sql.gz');
		for ($p = 1; $p <= $j['tar']['part']; $p++) {
			$names[] = sprintf('files.tar.%04d', $p);
		}
		$j['hash_todo'] = $names;
	}
	while (!empty($j['hash_todo']) && microtime(true) < $deadline) {
		$n = array_shift($j['hash_todo']);
		$p = $j['dir'] . '/' . $n;
		if (!is_file($p)) {
			continue;
		}
		$j['artifacts'][] = array('name' => $n, 'size' => filesize($p), 'sha256' => hash_file('sha256', $p));
	}
	if (empty($j['hash_todo'])) {
		$j['phase'] = 'done';
	}
	return $j;
}

function wasp_transfer_manifest($j) {
	global $wpdb;
	return array(
		'format'       => 'wasp-transfer/1',
		'plugin'       => WASP_TRANSFER_VERSION,
		'site'         => home_url(),
		'siteurl'      => site_url(),
		'table_prefix' => $wpdb->base_prefix,
		'wordpress'    => get_bloginfo('version'),
		'php'          => PHP_VERSION,
		'created'      => gmdate('c', (int) $j['created']),
		'artifacts'    => isset($j['artifacts']) ? $j['artifacts'] : array(),
		'files'        => $j['progress']['files_done'],
		'rows'         => $j['progress']['rows'],
		'tables'       => count($j['db']['tables']),
		'skipped'      => array_slice($j['skipped'], 0, 500),
		'skipped_total' => count($j['skipped']) + (isset($j['skipped_more']) ? (int) $j['skipped_more'] : 0),
	);
}

/* ── REST ─────────────────────────────────────────────────────────────────── */

function wasp_transfer_rest_status($request) {
	global $wpdb;
	$bytes = (int) $wpdb->get_var($wpdb->prepare(
		'SELECT SUM(data_length + index_length) FROM information_schema.TABLES WHERE table_schema = %s AND table_name LIKE %s',
		DB_NAME, $wpdb->esc_like($wpdb->base_prefix) . '%'
	));
	$j = wasp_transfer_job();
	return array(
		'plugin'       => WASP_TRANSFER_VERSION,
		'site'         => home_url(),
		'siteurl'      => site_url(),
		'wordpress'    => get_bloginfo('version'),
		'php'          => PHP_VERSION,
		'multisite'    => is_multisite(),
		'table_prefix' => $wpdb->base_prefix,
		'tables'       => count(wasp_transfer_tables()),
		'db_bytes'     => $bytes,
		'job'          => $j ? array('phase' => $j['phase'], 'progress' => $j['progress'], 'error' => isset($j['error']) ? $j['error'] : '') : null,
	);
}

function wasp_transfer_rest_start($request) {
	$j = wasp_transfer_job();
	if ($j && empty($request['restart'])) {
		return array('resumed' => true, 'phase' => $j['phase'], 'progress' => $j['progress']);
	}
	wasp_transfer_cleanup();
	$dir = wasp_transfer_make_dir();
	if ($dir === null) {
		return new WP_Error('wasp_transfer_dir', 'Cannot create an export directory in wp-content or uploads (not writable).', array('status' => 500));
	}
	$stack = array();
	foreach (array_reverse(wasp_transfer_roots()) as $r) {
		$stack[] = $r;
	}
	$j = array(
		'dir'      => $dir,
		'created'  => time(),
		'phase'    => 'db',
		'db'       => array('tables' => wasp_transfer_tables(), 'ti' => 0, 'offset' => 0, 'cols' => array(), 'order' => ''),
		'list'     => array('stack' => $stack),
		'tar'      => array('part' => 1, 'part_bytes' => 0, 'pos' => 0),
		'progress' => array('tables_done' => 0, 'rows' => 0, 'files_listed' => 0, 'bytes_listed' => 0, 'files_done' => 0, 'bytes_done' => 0),
		'skipped'  => array(),
	);
	wasp_transfer_save_job($j);
	return array('resumed' => false, 'phase' => $j['phase'], 'tables' => count($j['db']['tables']));
}

function wasp_transfer_rest_step($request) {
	$j = wasp_transfer_job();
	if (!$j) {
		return new WP_Error('wasp_transfer_nojob', 'No export started.', array('status' => 409));
	}
	if (!empty($j['error'])) {
		return new WP_Error('wasp_transfer_failed', $j['error'], array('status' => 500));
	}
	$lock = 'wasp_transfer_lock';
	if (get_transient($lock)) {
		return new WP_Error('wasp_transfer_busy', 'A step is already running.', array('status' => 409));
	}
	set_transient($lock, 1, 120);
	if (function_exists('set_time_limit')) {
		@set_time_limit(120);
	}
	$budget = (int) $request['budget'];
	if ($budget < 2 || $budget > 25) {
		$budget = 15;
	}
	$deadline = microtime(true) + $budget;
	while (microtime(true) < $deadline && empty($j['error']) && $j['phase'] !== 'done') {
		switch ($j['phase']) {
			case 'db':    $j = wasp_transfer_db_step($j, $deadline); break;
			case 'list':  $j = wasp_transfer_list_step($j, $deadline); break;
			case 'files': $j = wasp_transfer_files_step($j, $deadline); break;
			case 'hash':  $j = wasp_transfer_hash_step($j, $deadline); break;
			default:      $j['error'] = 'Unknown phase ' . $j['phase'];
		}
		wasp_transfer_save_job($j);
	}
	if ($j['phase'] === 'done') {
		file_put_contents($j['dir'] . '/manifest.json', wp_json_encode(wasp_transfer_manifest($j)));
	}
	delete_transient($lock);
	if (!empty($j['error'])) {
		return new WP_Error('wasp_transfer_failed', $j['error'], array('status' => 500));
	}
	return array('phase' => $j['phase'], 'done' => $j['phase'] === 'done', 'progress' => $j['progress']);
}

function wasp_transfer_rest_manifest($request) {
	$j = wasp_transfer_job();
	if (!$j || $j['phase'] !== 'done') {
		return new WP_Error('wasp_transfer_notready', 'The export is not finished.', array('status' => 409));
	}
	return wasp_transfer_manifest($j);
}

/** Stream one artifact, by its name in the manifest, with Range for resuming. */
function wasp_transfer_rest_download($request) {
	$j = wasp_transfer_job();
	if (!$j || $j['phase'] !== 'done') {
		return new WP_Error('wasp_transfer_notready', 'The export is not finished.', array('status' => 409));
	}
	$want = (string) $request['name'];
	$found = null;
	foreach ($j['artifacts'] as $a) {
		if ($a['name'] === $want) {
			$found = $a;
		}
	}
	if ($found === null) {
		return new WP_Error('wasp_transfer_noname', 'No such part.', array('status' => 404));
	}
	$path = $j['dir'] . '/' . $found['name'];
	$size = (int) $found['size'];
	$start = 0;
	$range = isset($_SERVER['HTTP_RANGE']) ? (string) $_SERVER['HTTP_RANGE'] : '';
	if (preg_match('/^bytes=(\d+)-$/', $range, $m)) {
		$start = min((int) $m[1], $size);
	}
	while (ob_get_level() > 0) {
		ob_end_clean();
	}
	nocache_headers();
	header('Content-Type: application/octet-stream');
	header('X-Content-Type-Options: nosniff');
	header('Accept-Ranges: bytes');
	if ($start > 0) {
		status_header(206);
		header('Content-Range: bytes ' . $start . '-' . ($size - 1) . '/' . $size);
	} else {
		status_header(200);
	}
	header('Content-Length: ' . ($size - $start));
	$fh = fopen($path, 'rb');
	if ($fh) {
		if ($start > 0) {
			fseek($fh, $start);
		}
		while (!feof($fh)) {
			echo fread($fh, 1048576);
			flush();
		}
		fclose($fh);
	}
	exit;
}

function wasp_transfer_rest_finish($request) {
	wasp_transfer_cleanup();
	delete_option(WASP_TRANSFER_OPT);   // one transfer per code
	return array('finished' => true);
}

add_action('rest_api_init', function () {
	$auth = 'wasp_transfer_auth';
	register_rest_route(WASP_TRANSFER_NS, '/status', array('methods' => 'GET', 'callback' => 'wasp_transfer_rest_status', 'permission_callback' => $auth));
	register_rest_route(WASP_TRANSFER_NS, '/export/start', array('methods' => 'POST', 'callback' => 'wasp_transfer_rest_start', 'permission_callback' => $auth));
	register_rest_route(WASP_TRANSFER_NS, '/export/step', array('methods' => 'POST', 'callback' => 'wasp_transfer_rest_step', 'permission_callback' => $auth));
	register_rest_route(WASP_TRANSFER_NS, '/export/manifest', array('methods' => 'GET', 'callback' => 'wasp_transfer_rest_manifest', 'permission_callback' => $auth));
	register_rest_route(WASP_TRANSFER_NS, '/export/download', array('methods' => 'GET', 'callback' => 'wasp_transfer_rest_download', 'permission_callback' => $auth));
	register_rest_route(WASP_TRANSFER_NS, '/export/finish', array('methods' => 'POST', 'callback' => 'wasp_transfer_rest_finish', 'permission_callback' => $auth));
});

/* ── Admin page ───────────────────────────────────────────────────────────── */

add_action('admin_menu', function () {
	add_management_page('WASP Transfer', 'WASP Transfer', 'manage_options', 'wasp-transfer', 'wasp_transfer_page');
});

function wasp_transfer_page() {
	if (!current_user_can('manage_options')) {
		return;
	}
	$code = '';
	$msg = '';
	if (isset($_POST['wasp_transfer_action']) && check_admin_referer('wasp_transfer')) {
		$act = sanitize_key(wp_unslash($_POST['wasp_transfer_action']));
		if ($act === 'create') {
			$code = wasp_transfer_new_code();
		} elseif ($act === 'revoke') {
			wasp_transfer_cleanup();
			delete_option(WASP_TRANSFER_OPT);
			$msg = 'The code is revoked and any export on this site is deleted.';
		} elseif ($act === 'http') {
			update_option('wasp_transfer_allow_http', empty($_POST['allow_http']) ? 0 : 1, false);
			$msg = 'Saved.';
		}
	}
	$s = wasp_transfer_state();
	$j = wasp_transfer_job();
	echo '<div class="wrap"><h1>WASP Site Transfer</h1>';
	if ($msg !== '') {
		echo '<div class="notice notice-success"><p>' . esc_html($msg) . '</p></div>';
	}
	echo '<p>This lets the WASP server that will host this site copy its files and database over the network. '
		. 'Nothing can be read without the transfer code. Remove this plugin when the move is done.</p>';
	if ($code !== '') {
		echo '<div class="notice notice-warning"><p><strong>Transfer code (shown once, valid for 24 hours, for one transfer):</strong></p>'
			. '<p><code style="font-size:14px;user-select:all">' . esc_html($code) . '</code></p>'
			. '<p>Give it to whoever runs the WASP server, privately. On the server they run the command below and paste the code when asked:</p>'
			. '<p><code style="user-select:all">doas wp-import.sh pull ' . esc_html(home_url()) . '</code></p></div>';
	}
	if ($s !== null) {
		echo '<p>A code is active until ' . esc_html(get_date_from_gmt(gmdate('Y-m-d H:i:s', (int) $s['expires']), 'Y-m-d H:i')) . '.';
		if ((int) $s['fails'] > 0) {
			echo ' Wrong codes tried: ' . (int) $s['fails'] . ' of ' . WASP_TRANSFER_MAX_FAILS . '.';
		}
		echo '</p>';
	}
	if ($j) {
		echo '<p>Export: ' . esc_html($j['phase']) . ', ' . (int) $j['progress']['files_done'] . ' files, '
			. (int) $j['progress']['rows'] . ' database rows so far.</p>';
	}
	if (!wasp_transfer_is_https()) {
		echo '<div class="notice notice-error"><p>This page was not loaded over HTTPS. The transfer refuses plain HTTP unless you allow it below, because the code and the site\'s data would travel readable.</p></div>';
	}
	echo '<form method="post">';
	wp_nonce_field('wasp_transfer');
	echo '<p><button class="button button-primary" name="wasp_transfer_action" value="create">'
		. ($s ? 'Replace the code' : 'Create a transfer code') . '</button> ';
	if ($s || $j) {
		echo '<button class="button" name="wasp_transfer_action" value="revoke">Revoke and delete the export</button>';
	}
	echo '</p></form>';
	echo '<form method="post">';
	wp_nonce_field('wasp_transfer');
	echo '<p><label><input type="checkbox" name="allow_http" value="1"' . (wasp_transfer_allow_http() ? ' checked' : '')
		. '> Allow the transfer over plain HTTP (only on a private network)</label> '
		. '<button class="button" name="wasp_transfer_action" value="http">Save</button></p></form></div>';
}

register_deactivation_hook(__FILE__, function () {
	wasp_transfer_cleanup();
	delete_option(WASP_TRANSFER_OPT);
});
