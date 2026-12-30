<?php
/**
 * Plugin Name:  WASP — Starter theme
 * Description:  Makes WASP Starter the theme a new site begins with and the one WordPress falls back to when the active theme is missing, keeps WordPress from adding its own yearly theme, and offers WASP's blocks (contact form, next dates, open today) with every theme.
 * Version:      1.2
 *
 * WHEN THE ACTIVE THEME IS GONE (1.1)
 * WordPress falls back to its default theme only when somebody opens Appearance.
 * Until then every page is empty, with status 200, so no monitor complains. Here
 * the page is made with WASP Starter meanwhile. Nothing is written: the setting
 * still names the lost theme, and once its folder is back the site is as it was.
 * With no usable theme at all, visitors get a 503 with a sentence, not an empty 200.
 *
 * WHY WORDPRESS'S OWN THEMES ARE NOT KEPT AS THE SAFETY NET
 * WordPress ships several and adds one a year. Every theme on disk is code that
 * has to be kept up to date, used or not. One small theme that WASP updates and
 * compares with its own copy does the same job. Themes a site already has are
 * not touched here: `wp-plugins.sh shipped-themes` lists the unused ones.
 */

if (!defined('ABSPATH')) { exit; }

(function () {
    $themes = WP_CONTENT_DIR . '/themes';
    $theme  = $themes . '/wasp-starter';
    $here   = is_readable($theme . '/style.css') && is_readable($theme . '/templates/index.html');

    // Without one of these files WordPress has nothing to make a page with.
    $usable = function ($template, $stylesheet) use ($themes) {
        if (!is_dir($themes . '/' . $stylesheet)) { return false; }
        foreach (array('index.php', 'templates/index.html', 'block-templates/index.html') as $f) {
            if (is_readable($themes . '/' . $template . '/' . $f)) { return true; }
        }
        return false;
    };
    $template   = (string) get_option('template');
    $stylesheet = (string) get_option('stylesheet');
    // A theme kept outside wp-content/themes is not judged here. Nor is anything
    // while WordPress is being installed: there is no theme chosen yet.
    $ours = in_array(get_option('stylesheet_root'), array(false, '', '/themes'), true) && in_array(get_option('template_root'), array(false, '', '/themes'), true);
    if ($ours && $stylesheet !== '' && !$usable($template, $stylesheet) && !(defined('WP_INSTALLING') && WP_INSTALLING)) {
        if ($here) {
            $use = function () { return 'wasp-starter'; };
            add_filter('option_template', $use);
            add_filter('option_stylesheet', $use);
        }
        add_action('admin_notices', function () use ($stylesheet, $here) {
            if (!current_user_can('switch_themes')) { return; }
            printf('<div class="notice notice-error"><p>%s</p></div>', esc_html(sprintf($here
                ? 'The theme "%s" is missing or damaged. Visitors see your pages in WASP Starter meanwhile. Put the theme back and the site is as it was, or choose another under Appearance.'
                : 'The theme "%s" is missing or damaged, and there is no other: visitors get an error page. Install a theme under Appearance.', $stylesheet)));
        });
        add_action('template_redirect', function () use ($stylesheet, $here) {
            // Once an hour is enough to be found.
            if (!get_transient('wasp_theme_missing')) {
                set_transient('wasp_theme_missing', 1, HOUR_IN_SECONDS);
                error_log(sprintf('[wasp-theme] the active theme %s is missing or damaged: %s', preg_replace('/[^A-Za-z0-9._-]/', '?', $stylesheet),
                    $here ? 'pages are made with wasp-starter' : 'there is no other, visitors get a 503'));
            }
            if ($here) { return; }
            header('Retry-After: 600');
            wp_die('This website is being repaired. Please try again in a few minutes.', 'Back soon', array('response' => 503));
        }, 0);
    }
    if (!$here) { return; }

    // Before WordPress sets its own: mu-plugins load first.
    if (!defined('WP_DEFAULT_THEME')) { define('WP_DEFAULT_THEME', 'wasp-starter'); }
    if (!defined('CORE_UPGRADE_SKIP_NEW_BUNDLED')) { define('CORE_UPGRADE_SKIP_NEW_BUNDLED', true); }

    add_action('init', function () use ($theme) {
        if (is_readable($theme . '/blocks/contact-form/register.php')) {
            require_once $theme . '/blocks/contact-form/register.php';
            wasp_contact_form_register();
        }
        if (is_readable($theme . '/blocks/dates.php')) {
            require_once $theme . '/blocks/dates.php';
            wasp_dates_register();
        }
    });

    // The end of a first install, from the browser or from wp-cli.
    add_action('wp_install', function () use ($theme) {
        if (is_readable($theme . '/inc/welcome.php')) {
            require_once $theme . '/inc/welcome.php';
            wasp_starter_first_page();
        }
    });
})();
