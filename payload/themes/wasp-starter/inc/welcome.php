<?php
/** The first page of a new site. Called once, by 13-wasp-starter.php, when WordPress is installed. */
if (!defined('ABSPATH')) { exit; }

require_once __DIR__ . '/designs.php';

function wasp_starter_first_page() {
    if (get_stylesheet() !== 'wasp-starter' || get_option('page_on_front')) { return 0; }
    $id = wp_insert_post(wp_slash(array(
        'post_type' => 'page', 'post_status' => 'publish', 'post_title' => 'Welcome',
        'post_content' => wasp_starter_blocks('page-welcome'), 'comment_status' => 'closed',
    )));
    if (!$id || is_wp_error($id)) { return 0; }
    update_option('show_on_front', 'page');
    update_option('page_on_front', $id);
    // WordPress's own placeholders, only as WordPress wrote them.
    foreach (array('hello-world' => 'post', 'sample-page' => 'page') as $slug => $type) {
        $p = get_page_by_path($slug, OBJECT, $type);
        if ($p && $p->post_date === $p->post_modified) { wp_delete_post($p->ID, true); }
    }
    return $id;
}
