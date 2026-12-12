<?php
/**
 * Plugin Name:  WASP Contact Handler
 * Description:  Receives a contact form POST and emails it through the site's
 *               own relay. No third-party service, no stored submissions. Can
 *               hand the visitor a file in return (downloads behind a form).
 * Version:      1.1
 *
 * =========================================================================
 * WHY THIS EXISTS
 * =========================================================================
 *
 * Every WordPress site needs a contact form, and the usual answer is a plugin
 * — Contact Form 7, WPForms, Gravity Forms. Each is tens of thousands of lines
 * of code, an admin UI, a database table of submissions, and a supply-chain
 * dependency, to accomplish "take three fields and email them".
 *
 * Contact form plugins are also disproportionately represented in WordPress
 * vulnerability disclosures, because they accept unauthenticated input by
 * definition and are installed on millions of sites.
 *
 * This is the same job in ninety lines, using wp_mail() and therefore whatever
 * relay the VM already has configured. It has no admin screen, stores nothing,
 * and cannot be deactivated from wp-admin because it is a mu-plugin.
 *
 * =========================================================================
 * THE ONE RULE THAT MAKES THIS SAFE
 * =========================================================================
 *
 * THE RECIPIENT IS DECIDED SERVER-SIDE AND NEVER READ FROM THE REQUEST.
 *
 * A handler that emails whatever address the form supplies is an open relay:
 * anyone can POST to it and have your server send mail to anybody, with your
 * domain's reputation attached. That is how a contact form becomes a spam
 * cannon and a domain ends up on a blocklist.
 *
 * The recipient here is get_option('admin_email'), overridable only by a
 * constant in wp-config.php or a PHP filter — both of which require access to
 * the server. Nothing in $_POST can change where mail goes.
 *
 * =========================================================================
 * USING IT WITH ANY FORM
 * =========================================================================
 *
 * Your form needs three things:
 *
 *   1. action="/wp-admin/admin-post.php"  and  method="post"
 *   2. <input type="hidden" name="action" value="wasp_contact">
 *   3. A honeypot field named "website", visually hidden
 *
 * Field names default to name / email / message. To use different ones — a
 * form you did not write, or a translated theme — filter them:
 *
 *   add_filter('wasp_contact_fields', function ($f) {
 *       return array('name' => 'your_name',
 *                    'email' => 'your_email',
 *                    'message' => 'enquiry');
 *   });
 *
 * Any additional fields are included in the email automatically, so a form
 * with "company" or "budget" needs no code change at all.
 *
 * To send somewhere other than the admin address, in wp-config.php:
 *
 *   define('WASP_CONTACT_TO', 'sales@example.com');
 *
 * =========================================================================
 * WHAT THIS DELIBERATELY DOES NOT DO
 * =========================================================================
 *
 * NO CSRF NONCE. A nonce must be generated in PHP when the form renders, and
 * these forms frequently live in page-builder HTML modules that do not execute
 * PHP. The realistic threat to a contact form is spam, not forgery — an
 * attacker gains nothing by causing you to email yourself. The honeypot and
 * rate limit are the proportionate controls.
 *
 * If your form IS rendered by PHP, add wp_nonce_field('wasp_contact') to it and
 * this handler will verify it. It checks for a nonce and requires one when
 * present, so adding it strengthens the form without any change here.
 *
 * NO STORAGE. Submissions are emailed, never written to the database. Nothing
 * to breach, nothing to export under a subject access request, no admin screen
 * to secure. Your mailbox is the record.
 *
 * NO FILE UPLOADS. An unauthenticated upload endpoint is a materially
 * different risk from an unauthenticated text endpoint, and is not worth it
 * for a contact form.
 *
 * =========================================================================
 * DOWNLOADS BEHIND A FORM (1.1, WASP 10.37)
 * =========================================================================
 *
 * The job Gravity Forms is often installed for: a visitor leaves their name
 * and email, and gets a brochure in return. Add one field to the form:
 *
 *   <input type="hidden" name="download" value="brochure.pdf">
 *
 * The handler emails you the lead (subject "Download: brochure.pdf"), then
 * sends the visitor to a link that serves the file and stops working after an
 * hour (WASP_DOWNLOAD_TTL, seconds). A message is optional on such a form.
 *
 *   - The files live in wp-content/wasp-downloads/, put there with
 *     `wp-downloads.sh add`. Its .htaccess refuses every direct request, so
 *     the file has no public address to find, guess or pass around. The
 *     handler refuses to hand anything out if that .htaccess is missing.
 *   - The link is signed (HMAC-SHA256 with the site's auth salt) over the file
 *     name and the expiry, so neither can be changed.
 *   - Only a plain file name, of a document, archive, media or image type, that
 *     is a regular file in that folder. No paths, no symlinks, no .php.
 *   - The visitor's address is never mailed: the link is given on screen. A
 *     handler that sends mail to an address taken from the form is the open
 *     relay the rule above exists to prevent.
 *   - Rate limit: 10 downloads an hour per address, apart from the five-minute
 *     enquiry limit, so someone taking two files is not turned away.
 *   - define('WASP_DOWNLOAD_NOTIFY', false) stops the lead email; the file is
 *     still served.
 *
 * Every form can also say where to come back to, on this site only:
 *
 *   <input type="hidden" name="return" value="/thank-you/">
 *
 * A path on this site; anything else (another host, //host, a full URL) is
 * ignored and the home page used.
 */

if (!defined('ABSPATH')) { exit; }

add_action('admin_post_nopriv_wasp_contact', 'wasp_contact_handle');
add_action('admin_post_wasp_contact',        'wasp_contact_handle');
add_action('admin_post_nopriv_wasp_download', 'wasp_download_serve');
add_action('admin_post_wasp_download',        'wasp_download_serve');

/** Where to send the visitor back to: a path on this site from the form's
 *  "return" field, else the filtered default (the home page). */
function wasp_contact_back() {
    $default = apply_filters('wasp_contact_redirect', home_url('/'));
    $ret = isset($_POST['return']) && is_string($_POST['return']) ? trim(wp_unslash($_POST['return'])) : '';
    // A path only: "/thank-you/". Not "//host" (another site), not a scheme.
    if ($ret !== '' && $ret[0] === '/' && (strlen($ret) === 1 || $ret[1] !== '/')
        && strpos($ret, chr(92)) === false && !preg_match('/[\x00-\x1f]/', $ret)) {
        return wp_validate_redirect(home_url($ret), $default);
    }
    return $default;
}

function wasp_contact_go($url, array $args) {
    wp_safe_redirect(add_query_arg($args, $url), 303);
    exit;
}

// ── Downloads ───────────────────────────────────────────────────────────────
function wasp_download_dir() {
    return apply_filters('wasp_download_dir', WP_CONTENT_DIR . '/wasp-downloads');
}

function wasp_download_types() {
    return array('pdf', 'zip', 'docx', 'doc', 'xlsx', 'xls', 'pptx', 'ppt', 'odt', 'ods', 'odp',
                 'epub', 'txt', 'csv', 'rtf', 'mp3', 'm4a', 'mp4', 'png', 'jpg', 'jpeg', 'gif', 'webp');
}

/** The full path of a file this site hands out, or '' (and why, in $why). */
function wasp_download_file($name, &$why = null) {
    $name = (string) $name;
    if (!preg_match('/^[A-Za-z0-9][A-Za-z0-9._-]{0,149}$/', $name) || strpos($name, '..') !== false) {
        $why = 'not a plain file name'; return '';
    }
    if (!in_array(strtolower(pathinfo($name, PATHINFO_EXTENSION)), wasp_download_types(), true)) {
        $why = 'not a type handed out'; return '';
    }
    $dir = wasp_download_dir();
    // The folder must still refuse direct requests: a file anyone can fetch
    // from its own address is not behind a form, whatever the form says.
    $ht = @file_get_contents($dir . '/.htaccess');
    if ($ht === false || stripos($ht, 'Require all denied') === false) {
        $why = 'the folder is open to direct requests (.htaccess missing): wp-downloads.sh check'; return '';
    }
    $p = $dir . '/' . $name;
    if (is_link($p) || !is_file($p)) { $why = 'no such file'; return ''; }
    $real = realpath($p); $rdir = realpath($dir);
    if ($real === false || $rdir === false || strpos($real, $rdir . DIRECTORY_SEPARATOR) !== 0) {
        $why = 'outside the folder'; return '';
    }
    return $real;
}

function wasp_download_sig($name, $exp) {
    return hash_hmac('sha256', $name . '|' . (int) $exp, wp_salt('auth') . '|wasp_download');
}

function wasp_download_url($name) {
    $ttl = defined('WASP_DOWNLOAD_TTL') ? max(60, (int) WASP_DOWNLOAD_TTL) : HOUR_IN_SECONDS;
    $exp = time() + $ttl;
    return add_query_arg(array('action' => 'wasp_download', 'f' => $name, 'x' => $exp,
                               't' => wasp_download_sig($name, $exp)), admin_url('admin-post.php'));
}

function wasp_download_serve() {
    $back = apply_filters('wasp_contact_redirect', home_url('/'));
    $ip   = isset($_SERVER['REMOTE_ADDR']) ? $_SERVER['REMOTE_ADDR'] : 'unknown';
    $name = isset($_GET['f']) && is_string($_GET['f']) ? wp_unslash($_GET['f']) : '';
    $exp  = isset($_GET['x']) ? (int) $_GET['x'] : 0;
    $sig  = isset($_GET['t']) && is_string($_GET['t']) ? $_GET['t'] : '';
    if ($name === '' || $sig === '' || !hash_equals(wasp_download_sig($name, $exp), $sig)) {
        wasp_contact_go($back, array('download' => 'invalid'));
    }
    if ($exp < time()) {
        wasp_contact_go($back, array('download' => 'expired'));
    }
    $path = wasp_download_file($name, $why);
    if ($path === '') {
        error_log(sprintf('[wasp-download] REFUSED file=%s ip=%s: %s', $name, $ip, $why));
        wasp_contact_go($back, array('download' => 'missing'));
    }
    while (ob_get_level()) { ob_end_clean(); }
    $type = wp_check_filetype($name);
    nocache_headers();
    header('Content-Type: ' . (!empty($type['type']) ? $type['type'] : 'application/octet-stream'));
    header('Content-Disposition: attachment; filename="' . $name . '"');
    header('Content-Length: ' . filesize($path));
    header('X-Content-Type-Options: nosniff');
    header('Cache-Control: private, no-store, max-age=0');
    header('X-Robots-Tag: noindex, nofollow');
    error_log(sprintf('[wasp-download] served file=%s ip=%s', $name, $ip));
    readfile($path);
    exit;
}

function wasp_contact_handle() {

    $back = wasp_contact_back();
    // A download form names the file it offers. Checked before anything else
    // is done, so a form pointing at a file that is not there fails visibly.
    $dl = isset($_POST['download']) && is_string($_POST['download']) ? wp_unslash($_POST['download']) : '';

    // ── Honeypot ────────────────────────────────────────────────────────────
    // Bots fill every field they find; a person never sees this one. Redirect
    // as though it succeeded rather than erroring — telling a bot it was
    // caught only teaches whoever wrote it to skip the field next time.
    if (!empty($_POST['website'])) {
        wasp_contact_go($back, array('sent' => '1'));
    }

    // ── Nonce, if the form supplied one ─────────────────────────────────────
    // Optional by design: a form in a page-builder HTML module cannot generate
    // one. But if it IS present it must be valid, so a PHP-rendered form gets
    // full CSRF protection without any change here.
    if (isset($_POST['_wpnonce'])
        && !wp_verify_nonce($_POST['_wpnonce'], 'wasp_contact')) {
        wasp_contact_go($back, array('sent' => 'invalid'));
    }

    if ($dl !== '' && wasp_download_file($dl, $why) === '') {
        error_log(sprintf('[wasp-download] form asked for file=%s, refused: %s', $dl, $why));
        wasp_contact_go($back, array('sent' => 'invalid'));
    }

    // ── Rate limit ──────────────────────────────────────────────────────────
    // Courtesy to your own inbox more than security: without it, one script
    // fills it in an afternoon. Five minutes stops a loop and does not lock out
    // someone correcting a typo.
    //
    // Keyed on REMOTE_ADDR, which behind a reverse proxy is only the real
    // client if mod_remoteip is working. On a WASP VM it is — see
    // `wp-hardening.sh proxy-check` — but on a misconfigured proxy every
    // visitor shares one bucket and one submission blocks everyone for five
    // minutes. That is the failure this note exists to make findable.
    //
    // Downloads count apart: ten an hour per address, so a visitor taking two
    // brochures is not told to slow down.
    $ip  = isset($_SERVER['REMOTE_ADDR']) ? $_SERVER['REMOTE_ADDR'] : 'unknown';
    if ($dl !== '') {
        $key = 'waspd_' . md5($ip);
        $n   = (int) get_transient($key);
        if ($n >= 10) {
            wasp_contact_go($back, array('sent' => 'slow'));
        }
        set_transient($key, $n + 1, HOUR_IN_SECONDS);
    } else {
        $key = 'waspc_' . md5($ip);
        if (get_transient($key)) {
            wasp_contact_go($back, array('sent' => 'slow'));
        }
        set_transient($key, 1, 5 * MINUTE_IN_SECONDS);
    }

    // ── Fields ──────────────────────────────────────────────────────────────
    $map = apply_filters('wasp_contact_fields', array(
        'name'    => 'name',
        'email'   => 'email',
        'message' => 'message',
    ));

    $name    = isset($_POST[$map['name']])    ? sanitize_text_field(wp_unslash($_POST[$map['name']]))       : '';
    $email   = isset($_POST[$map['email']])   ? sanitize_email(wp_unslash($_POST[$map['email']]))           : '';
    $message = isset($_POST[$map['message']]) ? sanitize_textarea_field(wp_unslash($_POST[$map['message']])) : '';

    // A message is optional on a download form: name and email are the lead.
    if ($name === '' || !is_email($email) || ($message === '' && $dl === '')) {
        wasp_contact_go($back, array('sent' => 'invalid'));
    }

    // ── Recipient: SERVER-SIDE ONLY. Never from the request. ────────────────
    $to = defined('WASP_CONTACT_TO') ? WASP_CONTACT_TO : get_option('admin_email');
    $to = apply_filters('wasp_contact_to', $to);
    if (!is_email($to)) {
        error_log('[wasp-contact] no valid recipient configured — not sending');
        if ($dl === '') {
            wasp_contact_go($back, array('sent' => 'error'));
        }
        $to = '';   // a download still goes to the visitor; the lead is logged below
    }

    $host    = wp_parse_url(home_url(), PHP_URL_HOST);
    $subject = $dl !== '' ? sprintf('[%s] Download: %s by %s', $host, $dl, $name)
                          : sprintf('[%s] Enquiry from %s', $host, $name);

    $body  = "Name:    {$name}\n";
    $body .= "Email:   {$email}\n";
    $body .= "Address: {$ip}\n";
    $body .= "Time:    " . gmdate('Y-m-d H:i:s') . " UTC\n";
    if ($dl !== '') { $body .= "File:    {$dl}\n"; }

    // Any field the form sent that is not one of the three known ones. This is
    // what lets the handler work with a form it has never seen — add "company"
    // or "budget" to the markup and it appears here with no code change.
    $known = array_merge(array_values($map), array('action', 'website', '_wpnonce', '_wp_http_referer', 'download', 'return'));
    $extra = '';
    foreach ($_POST as $k => $v) {
        if (in_array($k, $known, true) || !is_string($v) || $v === '') { continue; }
        $extra .= sprintf("%-8s %s\n", sanitize_key($k) . ':', sanitize_textarea_field(wp_unslash($v)));
    }
    if ($extra !== '') { $body .= $extra; }

    if ($message !== '') { $body .= "\n{$message}\n"; }

    // Reply-To, NOT From. Setting From to the visitor's address makes the
    // message fail SPF at the receiving end and land in spam — the relay is
    // authorised to send as your domain, not as theirs. Reply still goes to
    // the visitor when you hit reply.
    $headers = array('Reply-To: ' . $name . ' <' . $email . '>');

    $notify = $dl === '' || !defined('WASP_DOWNLOAD_NOTIFY') || WASP_DOWNLOAD_NOTIFY;
    $ok = ($notify && $to !== '') ? wp_mail($to, $subject, $body, $headers) : false;

    // Log both outcomes. A contact form that quietly stops delivering is the
    // kind of failure nobody notices for a month, and the ABSENCE of these
    // lines is itself the signal. CrowdSec reads this log on a WASP VM.
    if ($dl !== '') {
        error_log(sprintf('[wasp-download] issued file=%s lead=%s to=%s from=%s ip=%s', $dl,
            $ok ? 'sent' : ($notify ? 'FAILED' : 'off'), $to, $email, $ip));
        // The visitor gets the file whether or not the lead email went: a
        // relay outage is ours to fix, not theirs to be refused for.
        wp_safe_redirect(wasp_download_url($dl), 303);
        exit;
    }
    error_log(sprintf('[wasp-contact] %s to=%s from=%s ip=%s',
        $ok ? 'sent' : 'FAILED', $to, $email, $ip));

    wasp_contact_go($back, array('sent' => $ok ? '1' : 'error'));
}
