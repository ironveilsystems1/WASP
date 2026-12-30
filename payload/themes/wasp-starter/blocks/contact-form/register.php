<?php
/**
 * The contact form block. Loaded by the theme, and by WASP's
 * mu-plugins/13-wasp-starter.php so the block is there with any theme.
 */
if (!defined('ABSPATH')) { exit; }

if (!function_exists('wasp_contact_form_register')) {
    function wasp_contact_form_register() {
        if (WP_Block_Type_Registry::get_instance()->is_registered('wasp/contact-form')) {
            return;
        }
        $url = get_theme_root_uri('wasp-starter') . '/wasp-starter/blocks/contact-form/';
        wp_register_script('wasp-contact-form-editor', $url . 'editor.js',
            array('wp-blocks', 'wp-element', 'wp-block-editor', 'wp-components', 'wp-server-side-render'), '1.0', true);
        wp_register_style('wasp-contact-form', $url . 'style.css', array(), '1.0');
        register_block_type(__DIR__, array(
            'editor_script_handles' => array('wasp-contact-form-editor'),
            'style_handles'         => array('wasp-contact-form'),
        ));
    }
    add_filter('block_categories_all', function ($cats) {
        return in_array('wasp', array_column($cats, 'slug'), true) ? $cats
            : array_merge(array(array('slug' => 'wasp', 'title' => 'WASP', 'icon' => null)), $cats);
    });
}
