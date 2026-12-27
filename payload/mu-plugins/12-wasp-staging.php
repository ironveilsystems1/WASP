<?php
/**
 * Plugin Name:  WASP — Staging copy
 * Description:  Does nothing on a live site. On a copy made with wasp-staging.sh it stops mail, calls to other services and search engines.
 * Version:      1.0
 *
 * Reads /var/www/private/staging (mounted read-only, written by wasp-staging.sh
 * on the VM), so nobody with an administrator session can switch it, either way.
 */
defined('ABSPATH') || exit;
if (!is_file('/var/www/private/staging')) return;

// No mail, whatever sends it. "true": a plugin that checks believes it was sent.
add_filter('pre_wp_mail', function ($null, $a) {
    error_log('WASP staging: mail not sent: ' . substr(preg_replace('/[^\x20-\x7e]/', '?', (string) ($a['subject'] ?? '')), 0, 120));
    return true;
}, PHP_INT_MAX, 2);

// No calls to payment, booking, newsletter or licence services with production's
// keys. WordPress.org stays, for updates; so does the site itself.
add_filter('pre_http_request', function ($pre, $args, $url) {
    $h = strtolower((string) wp_parse_url($url, PHP_URL_HOST));
    if ($h === strtolower((string) wp_parse_url(home_url(), PHP_URL_HOST)) || $h === 'wordpress.org' || str_ends_with($h, '.wordpress.org') || $h === 'localhost' || $h === '127.0.0.1') return $pre;
    return new WP_Error('wasp_staging', 'This is a staging copy: it does not call ' . $h);
}, PHP_INT_MAX, 3);

// Not in Google, whatever the setting says.
add_filter('pre_option_blog_public', function () { return '0'; }, PHP_INT_MAX);
add_action('send_headers', function () { header('X-Robots-Tag: noindex, nofollow', true); }, PHP_INT_MAX);

// Nobody should take it for the live site.
add_action('admin_bar_menu', function ($bar) { $bar->add_node(['id' => 'wasp-staging', 'title' => 'STAGING COPY']); }, 1);
add_action('admin_notices', function () { echo '<div class="notice notice-warning"><p><strong>This is a staging copy.</strong> Changes here are not on the live site. It sends no mail.</p></div>'; });
