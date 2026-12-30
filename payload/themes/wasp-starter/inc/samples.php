<?php
/**
 * A page that still says "Quill Street Keys, (312) 555-0142" must not end up
 * in Google. While sample details are in it, search engines are told to stay
 * out and editors are told what is left. Every design uses phone numbers from
 * the range reserved for fiction (555-01xx) and example.com addresses, so what
 * is left can be recognised.
 */
if (!defined('ABSPATH')) { exit; }

function wasp_starter_samples($content) {
    $found = array();
    if (strpos($content, 'wasp-welcome') !== false) { $found[] = 'the WASP welcome page'; }
    if (preg_match_all('/\(\d{3}\) 555-01\d\d|[a-z.]+@example\.(?:com|org)|[a-z]+\.example\.(?:com|org)/', $content, $m)) {
        $found = array_merge($found, array_values(array_unique($m[0])));
    }
    foreach (array_merge(array_values(wasp_starter_designs()), array_values(wasp_starter_retired())) as $d) {
        if (strpos($content, $d[1]) !== false) { $found[] = '"' . $d[1] . '"'; }
    }
    return array_values(array_unique($found));
}

/** The pages of this site that still have samples: array(id => what). */
function wasp_starter_sample_pages() {
    static $out = null;
    if ($out === null) {
        $out = array();
        foreach (array_unique(array_merge(array((int) get_option('page_on_front')), array_map('intval', array_values((array) get_option('wasp_starter_pages', array()))))) as $id) {
            if (!$id || get_post_status($id) !== 'publish') { continue; }
            $left = wasp_starter_samples((string) get_post_field('post_content', $id, 'raw'));
            if ($left) { $out[$id] = $left; }
        }
    }
    return $out;
}

add_filter('wp_robots', function ($robots) {
    $p = is_singular() ? get_queried_object() : null;
    if (wasp_starter_preview() || ($p instanceof WP_Post && wasp_starter_samples($p->post_content))) {
        unset($robots['max-image-preview']);
        $robots['noindex'] = true;
    }
    return $robots;
});
add_filter('wp_sitemaps_posts_query_args', function ($args, $type) {
    if ($type === 'page' && wasp_starter_sample_pages()) {
        $args['post__not_in'] = array_merge($args['post__not_in'] ?? array(), array_keys(wasp_starter_sample_pages()));
    }
    return $args;
}, 10, 2);
