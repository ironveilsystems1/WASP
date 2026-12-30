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
    if (preg_match_all('/\(\d{3}\) 555-01\d\d|[a-z.]+@example\.(?:com|org)/', $content, $m)) {
        $found = array_merge($found, array_values(array_unique($m[0])));
    }
    foreach (wasp_starter_designs() as $d) {
        if (strpos($content, $d[1]) !== false) { $found[] = '"' . $d[1] . '"'; }
    }
    return $found;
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
    $front = (int) get_option('page_on_front');
    if ($type === 'page' && $front && wasp_starter_samples((string) get_post_field('post_content', $front, 'raw'))) {
        $args['post__not_in'] = array_merge($args['post__not_in'] ?? array(), array($front));
    }
    return $args;
}, 10, 2);
