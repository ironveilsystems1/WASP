<?php
/**
 * WASP Starter. Updates come with WASP (wasp-upgrade.sh), never from
 * wordpress.org: the Update URI in style.css keeps a stranger's theme that
 * takes the same name there from being offered as an update.
 */
if (!defined('ABSPATH')) { exit; }

require_once __DIR__ . '/blocks/contact-form/register.php';
require_once __DIR__ . '/blocks/dates.php';
require_once __DIR__ . '/inc/designs.php';
require_once __DIR__ . '/inc/samples.php';
if (is_admin()) {
    require_once __DIR__ . '/inc/admin.php';
}

add_action('init', function () {
    register_block_pattern_category('wasp-pages', array('label' => 'WASP designs'));
    register_block_pattern_category('wasp-sections', array('label' => 'WASP sections'));
    wasp_contact_form_register();
    wasp_dates_register();
}, 20);
add_action('after_setup_theme', function () {
    add_editor_style(array('assets/theme.css', 'blocks/contact-form/style.css', 'blocks/dates.css'));
});
add_action('wp_enqueue_scripts', function () {
    wp_enqueue_style('wasp-starter', get_theme_file_uri('assets/theme.css'), array(), wp_get_theme('wasp-starter')->get('Version'));
});
