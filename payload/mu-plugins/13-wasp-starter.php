<?php
/**
 * Plugin Name:  WASP — Starter theme
 * Description:  Makes WASP Starter the theme a new site begins with and the one WordPress falls back to when the active theme is missing, keeps WordPress from adding its own yearly theme, and offers the WASP contact form as a block with every theme.
 * Version:      1.0
 *
 * Does nothing when the theme is not on the site.
 *
 * WHY WORDPRESS'S OWN THEMES ARE NOT KEPT AS THE SAFETY NET
 * WordPress ships several and adds one a year. Every theme on disk is code that
 * has to be kept up to date, used or not. One small theme that WASP updates and
 * compares with its own copy does the same job. Themes a site already has are
 * not touched here: `wp-plugins.sh shipped-themes` lists the unused ones.
 */

if (!defined('ABSPATH')) { exit; }

(function () {
    $theme = WP_CONTENT_DIR . '/themes/wasp-starter';
    if (!is_readable($theme . '/style.css') || !is_readable($theme . '/templates/index.html')) { return; }

    // Before WordPress sets its own: mu-plugins load first.
    if (!defined('WP_DEFAULT_THEME')) { define('WP_DEFAULT_THEME', 'wasp-starter'); }
    if (!defined('CORE_UPGRADE_SKIP_NEW_BUNDLED')) { define('CORE_UPGRADE_SKIP_NEW_BUNDLED', true); }

    add_action('init', function () use ($theme) {
        if (is_readable($theme . '/blocks/contact-form/register.php')) {
            require_once $theme . '/blocks/contact-form/register.php';
            wasp_contact_form_register();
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
