<?php
/**
 * Plugin Name:  WASP — Search Engines
 * Description:  Titles, descriptions, social sharing tags, business details for Google, noindex and sitemap hygiene, carried over from Yoast, Rank Math, All in One SEO or SEOPress so they can be removed. Business details and redirects are set on the VM with wasp-seo.sh.
 * Version:      1.0
 *
 * =========================================================================
 * WHAT IT DOES, AND WHAT IT LEAVES TO WORDPRESS
 * =========================================================================
 *
 * WordPress already publishes a sitemap (/wp-sitemap.xml), points robots.txt
 * at it, prints the canonical link and the <title>. An SEO plugin adds a few
 * things on top, and those are what this does:
 *
 *   - a title and description per page ("Search & sharing" box in the editor)
 *   - Open Graph and X card tags: how a link looks when it is shared
 *   - the business, as JSON-LD: name, logo, phone, address, hours, profiles
 *   - noindex per page, for date archives, and out of the sitemap
 *   - attachment pages sent to the file itself
 *   - old sitemap addresses (sitemap_index.xml, post-sitemap.xml) sent to
 *     WordPress's own, so what was submitted to Search Console keeps working
 *
 * Readability and keyword scoring are left out: an aid for writers, not
 * something the site needs to run.
 *
 * =========================================================================
 * CARRIED OVER
 * =========================================================================
 *
 * A site that drops its SEO plugin normally loses every custom title and
 * description it had, and its search listings change a few weeks later.
 * This reads what Yoast, Rank Math, All in One SEO (both its table and its
 * old post fields) and SEOPress left in the database, expands their
 * placeholders (%%title%% %%sep%% %%sitename%%, %title%, #post_title ...),
 * and uses it until someone writes a WASP title for that page. Nothing is
 * copied or changed: deleting the old plugin's data is never needed.
 *
 * While one of those plugins is still active, this does nothing at all, so
 * a page never carries two sets of tags. `wasp-seo.sh switch` brings the
 * redirects over and deactivates it.
 *
 * Site-wide settings (business details, the share picture, the separator)
 * live in /var/www/private/seo.ini, read-only here and written only by
 * wasp-seo.sh. Per-page titles are content: editors set them in wp-admin.
 */

if (!defined('ABSPATH')) {
    exit;
}
if (!defined('WASP_SEO_CONFIG')) {
    define('WASP_SEO_CONFIG', '/var/www/private/seo.ini');
}

/* =========================================================================
 * Settings and helpers
 * ========================================================================= */
function wasp_seo_opt($key, $default = '') {
    static $ini = null;
    if ($ini === null) {
        $ini = array();
        if (is_readable(WASP_SEO_CONFIG)) {
            $raw = @parse_ini_file(WASP_SEO_CONFIG, false, INI_SCANNER_RAW);
            if (is_array($raw)) {
                $ini = $raw;
            }
        }
    }
    $v = isset($ini[$key]) ? trim((string) $ini[$key]) : '';
    return $v === '' ? $default : $v;
}
/** A free-text setting: stored base64 so any punctuation is safe in the file. */
function wasp_seo_text($key) {
    $v = wasp_seo_opt($key . '_b64');
    if ($v === '') {
        return '';
    }
    $d = base64_decode($v, true);
    return is_string($d) ? trim($d) : '';
}
function wasp_seo_plain($s) {
    $s = html_entity_decode(wp_strip_all_tags((string) $s), ENT_QUOTES, 'UTF-8');
    return trim(preg_replace('/\s+/u', ' ', $s));
}
function wasp_seo_site_name() {
    return wasp_seo_plain(get_bloginfo('name'));
}
function wasp_seo_url_ok($u) {
    return is_string($u) && preg_match('#^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[^\s"<>\\\\]*)?$#', $u);
}

/** The SEO plugin still in charge, if any. Only meaningful after plugins load. */
function wasp_seo_other() {
    if (defined('WPSEO_VERSION')) {
        return 'Yoast SEO';
    }
    if (defined('RANK_MATH_VERSION') || class_exists('RankMath', false)) {
        return 'Rank Math';
    }
    if (defined('AIOSEO_VERSION') || defined('AIOSEOP_VERSION')) {
        return 'All in One SEO';
    }
    if (defined('SEOPRESS_VERSION')) {
        return 'SEOPress';
    }
    if (defined('THE_SEO_FRAMEWORK_VERSION')) {
        return 'The SEO Framework';
    }
    if (defined('SLIM_SEO_VER')) {
        return 'Slim SEO';
    }
    return '';
}

/** The title separator: WASP's setting, else the old plugin's, else WordPress's. */
function wasp_seo_sep_setting() {
    static $s = null;
    if ($s !== null) {
        return $s;
    }
    $names = array('dash' => '-', 'ndash' => '–', 'mdash' => '—', 'pipe' => '|', 'middot' => '·',
        'bull' => '•', 'tilde' => '~', 'laquo' => '«', 'raquo' => '»', 'colon' => ':', 'star' => '*');
    $n = wasp_seo_opt('separator');
    if (isset($names[$n])) {
        return $s = $names[$n];
    }
    $y = get_option('wpseo_titles');
    if (is_array($y) && !empty($y['separator'])) {
        $map = array('sc-dash' => '-', 'sc-ndash' => '–', 'sc-mdash' => '—', 'sc-colon' => ':', 'sc-middot' => '·',
            'sc-bull' => '•', 'sc-star' => '*', 'sc-smstar' => '⋆', 'sc-pipe' => '|', 'sc-tilde' => '~',
            'sc-laquo' => '«', 'sc-raquo' => '»', 'sc-lt' => '<', 'sc-gt' => '>');
        if (isset($map[$y['separator']])) {
            return $s = $map[$y['separator']];
        }
    }
    $r = get_option('rank-math-options-titles');
    if (is_array($r) && isset($r['title_separator'])) {
        $v = wasp_seo_plain($r['title_separator']);
        if ($v !== '' && strlen($v) <= 6) {
            return $s = $v;
        }
    }
    return $s = '';
}
function wasp_seo_sep() {
    $s = wasp_seo_sep_setting();
    return $s !== '' ? $s : wasp_seo_plain(apply_filters('document_title_separator', '-'));
}

/** The old plugins' placeholders, expanded; any it does not know are dropped. */
function wasp_seo_expand($text, $post = null, $term = null) {
    $text = (string) $text;
    if (strpos($text, '%') === false && strpos($text, '#') === false) {
        return wasp_seo_plain($text);
    }
    $sep  = wasp_seo_sep();
    $site = wasp_seo_site_name();
    $tag  = wasp_seo_plain(get_bloginfo('description'));
    $title = $exc = $cat = '';
    if ($post instanceof WP_Post) {
        $title = wasp_seo_plain($post->post_title);
        $exc = $post->post_excerpt !== ''
            ? wasp_seo_plain($post->post_excerpt)
            : wp_trim_words(wasp_seo_plain(strip_shortcodes($post->post_content)), 25, '…');
        $cats = get_the_category($post->ID);
        if ($cats) {
            $cat = wasp_seo_plain($cats[0]->name);
        }
    }
    $tname = $term instanceof WP_Term ? wasp_seo_plain($term->name) : '';
    if ($title === '') {
        $title = $tname;
    }
    $map = array(
        'title' => $title, 'post_title' => $title, 'sitename' => $site, 'sitetitle' => $site, 'site_title' => $site,
        'sitedesc' => $tag, 'tagline' => $tag, 'sep' => $sep, 'separator_sa' => $sep,
        'excerpt' => $exc, 'excerpt_only' => $exc, 'post_excerpt' => $exc,
        'currentyear' => wp_date('Y'), 'current_year' => wp_date('Y'),
        'category' => $cat, 'primary_category' => $cat, 'categories' => $cat,
        'term_title' => $tname, 'term' => $tname, 'taxonomy_title' => $tname,
    );
    $out = preg_replace_callback('/%%([a-z_]+)%%|%([a-z_]+)%|#((?:[a-z]+_[a-z_]+)|tagline|categories)\b/i',
        function ($m) use ($map) {
            $k = strtolower($m[1] !== '' ? $m[1] : ($m[2] !== '' ? $m[2] : $m[3]));
            return isset($map[$k]) ? $map[$k] : '';
        }, $text);
    $out = wasp_seo_plain($out);
    if ($sep !== '') {
        $q = preg_quote($sep, '/');
        $out = preg_replace('/(\s*' . $q . '\s*){2,}/u', ' ' . $sep . ' ', $out);
        $out = trim(preg_replace('/^(\s*' . $q . '\s*)+|(\s*' . $q . '\s*)+$/u', '', $out));
    }
    return $out;
}

/* =========================================================================
 * What each page says: WASP's own field, else the old plugin's
 * ========================================================================= */
function wasp_seo_aioseo_row($id) {
    global $wpdb;
    static $has = null, $cache = array();
    if ($has === null) {
        $t = $wpdb->prefix . 'aioseo_posts';
        $has = ($wpdb->get_var($wpdb->prepare('SHOW TABLES LIKE %s', $t)) === $t);
    }
    if (!$has) {
        return null;
    }
    if (!array_key_exists($id, $cache)) {
        $cache[$id] = $wpdb->get_row($wpdb->prepare(
            "SELECT title, description, robots_noindex FROM {$wpdb->prefix}aioseo_posts WHERE post_id = %d", $id), ARRAY_A);
    }
    return $cache[$id];
}

/** [text, source] the old plugin left for 'title' or 'desc'; ['', ''] if none. */
function wasp_seo_carried($post, $what) {
    $keys = $what === 'title'
        ? array('Yoast' => '_yoast_wpseo_title', 'Rank Math' => 'rank_math_title',
                'SEOPress' => '_seopress_titles_title', 'All in One SEO' => '_aioseop_title')
        : array('Yoast' => '_yoast_wpseo_metadesc', 'Rank Math' => 'rank_math_description',
                'SEOPress' => '_seopress_titles_desc', 'All in One SEO' => '_aioseop_description');
    foreach ($keys as $src => $k) {
        $v = get_post_meta($post->ID, $k, true);
        if (is_string($v) && trim($v) !== '') {
            $x = wasp_seo_expand($v, $post);
            if ($x !== '') {
                return array($x, $src);
            }
        }
    }
    $row = wasp_seo_aioseo_row($post->ID);
    if ($row) {
        $v = $what === 'title' ? $row['title'] : $row['description'];
        if (is_string($v) && trim($v) !== '') {
            $x = wasp_seo_expand($v, $post);
            if ($x !== '') {
                return array($x, 'All in One SEO');
            }
        }
    }
    return array('', '');
}

/** [noindex?, source] from the old plugins only. */
function wasp_seo_noindex_carried($post) {
    $id = $post->ID;
    if (get_post_meta($id, '_yoast_wpseo_meta-robots-noindex', true) === '1') {
        return array(true, 'Yoast');
    }
    $r = get_post_meta($id, 'rank_math_robots', true);
    if (is_array($r) && in_array('noindex', $r, true)) {
        return array(true, 'Rank Math');
    }
    if (get_post_meta($id, '_seopress_robots_index', true) === 'yes') {
        return array(true, 'SEOPress');
    }
    if (get_post_meta($id, '_aioseop_noindex', true) === 'on') {
        return array(true, 'All in One SEO');
    }
    $row = wasp_seo_aioseo_row($id);
    if ($row && (int) $row['robots_noindex'] === 1) {
        return array(true, 'All in One SEO');
    }
    return array(false, '');
}
function wasp_seo_noindex($post) {
    $w = get_post_meta($post->ID, '_wasp_seo_noindex', true);
    if ($w === '1' || $w === '0') {
        return $w === '1';
    }
    $c = wasp_seo_noindex_carried($post);
    return $c[0];
}

function wasp_seo_front_static($post) {
    return $post instanceof WP_Post && get_option('show_on_front') === 'page'
        && (int) get_option('page_on_front') === (int) $post->ID;
}

/** The page's own search title, or '' for WordPress's default. */
function wasp_seo_post_title($post) {
    $w = get_post_meta($post->ID, '_wasp_seo_title', true);
    if (is_string($w) && trim($w) !== '') {
        return wasp_seo_plain($w);
    }
    if (wasp_seo_front_static($post) && wasp_seo_text('home_title') !== '') {
        return wasp_seo_text('home_title');
    }
    $c = wasp_seo_carried($post, 'title');
    return $c[0];
}
function wasp_seo_post_desc($post) {
    $w = get_post_meta($post->ID, '_wasp_seo_desc', true);
    if (is_string($w) && trim($w) !== '') {
        return wasp_seo_plain($w);
    }
    if (wasp_seo_front_static($post) && wasp_seo_text('home_description') !== '') {
        return wasp_seo_text('home_description');
    }
    $c = wasp_seo_carried($post, 'desc');
    if ($c[0] !== '') {
        return $c[0];
    }
    return $post->post_excerpt !== '' ? wasp_seo_plain($post->post_excerpt) : '';
}

/** A blog-posts front page: WASP's setting, else Yoast's or Rank Math's. */
function wasp_seo_home($what) {
    $mine = wasp_seo_text($what === 'title' ? 'home_title' : 'home_description');
    if ($mine !== '') {
        return $mine;
    }
    $y = get_option('wpseo_titles');
    $yk = $what === 'title' ? 'title-home-wpseo' : 'metadesc-home-wpseo';
    if (is_array($y) && !empty($y[$yk])) {
        $x = wasp_seo_expand($y[$yk]);
        if ($x !== '') {
            return $x;
        }
    }
    $r = get_option('rank-math-options-titles');
    $rk = $what === 'title' ? 'homepage_title' : 'homepage_description';
    if (is_array($r) && !empty($r[$rk])) {
        $x = wasp_seo_expand($r[$rk]);
        if ($x !== '') {
            return $x;
        }
    }
    return $what === 'desc' ? wasp_seo_plain(get_bloginfo('description')) : '';
}

function wasp_seo_term($term, $what) {
    $v = get_term_meta($term->term_id, $what === 'title' ? 'rank_math_title' : 'rank_math_description', true);
    if (is_string($v) && trim($v) !== '') {
        $x = wasp_seo_expand($v, null, $term);
        if ($x !== '') {
            return $x;
        }
    }
    $y = get_option('wpseo_taxonomy_meta');
    $yk = $what === 'title' ? 'wpseo_title' : 'wpseo_desc';
    if (is_array($y) && !empty($y[$term->taxonomy][$term->term_id][$yk])) {
        $x = wasp_seo_expand($y[$term->taxonomy][$term->term_id][$yk], null, $term);
        if ($x !== '') {
            return $x;
        }
    }
    return $what === 'desc' ? wasp_seo_plain(term_description($term)) : '';
}
function wasp_seo_term_noindex($term) {
    $y = get_option('wpseo_taxonomy_meta');
    if (is_array($y) && isset($y[$term->taxonomy][$term->term_id]['wpseo_noindex'])
        && $y[$term->taxonomy][$term->term_id]['wpseo_noindex'] === 'noindex') {
        return true;
    }
    $r = get_term_meta($term->term_id, 'rank_math_robots', true);
    return is_array($r) && in_array('noindex', $r, true);
}

/** Title, description and address of the page being served. */
function wasp_seo_current() {
    static $cur = null;
    if ($cur !== null) {
        return $cur;
    }
    $cur = array('title' => '', 'desc' => '', 'url' => '', 'post' => null, 'type' => 'website');
    if (is_front_page() && is_home()) {
        $cur['title'] = wasp_seo_home('title');
        $cur['desc'] = wasp_seo_home('desc');
        $cur['url'] = home_url('/');
    } elseif (is_singular() || (is_home() && !is_front_page())) {
        $post = get_queried_object();
        if ($post instanceof WP_Post) {
            $cur['post'] = $post;
            $cur['title'] = wasp_seo_post_title($post);
            $cur['desc'] = wasp_seo_post_desc($post);
            $cur['url'] = wasp_seo_front_static($post) ? home_url('/') : (string) wp_get_canonical_url($post);
            if ($cur['url'] === '') {
                $cur['url'] = (string) get_permalink($post);
            }
            if (!wasp_seo_front_static($post) && $post->post_type === 'post') {
                $cur['type'] = 'article';
            }
        }
    } elseif (is_category() || is_tag() || is_tax()) {
        $term = get_queried_object();
        if ($term instanceof WP_Term) {
            $cur['title'] = wasp_seo_term($term, 'title');
            $cur['desc'] = wasp_seo_term($term, 'desc');
            $link = get_term_link($term);
            $cur['url'] = is_wp_error($link) ? '' : $link;
        }
    }
    return $cur;
}

/* =========================================================================
 * Output: only when no other SEO plugin is in charge
 * ========================================================================= */
add_action('plugins_loaded', function () {
    if (wasp_seo_other() !== '') {
        return;
    }

    // <title>: WordPress prints what this returns as it is, so it is escaped here.
    add_filter('pre_get_document_title', function ($t) {
        if (is_feed() || is_404() || is_search()) {
            return $t;
        }
        $c = wasp_seo_current();
        return $c['title'] !== '' ? esc_html($c['title']) : $t;
    }, 20);
    if (wasp_seo_sep_setting() !== '') {
        add_filter('document_title_separator', 'wasp_seo_sep_setting', 20);
    }

    add_action('wp_head', 'wasp_seo_head', 1);

    // noindex: the page's own choice, date archives, and terms an old plugin hid.
    add_filter('wp_robots', function ($r) {
        $hide = false;
        if (is_singular()) {
            $p = get_queried_object();
            $hide = $p instanceof WP_Post && wasp_seo_noindex($p);
        } elseif (is_date()) {
            $hide = true;
        } elseif (is_category() || is_tag() || is_tax()) {
            $t = get_queried_object();
            $hide = $t instanceof WP_Term && wasp_seo_term_noindex($t);
        }
        if ($hide) {
            $r['noindex'] = true;
            unset($r['index']);
        }
        return $r;
    });

    // ... and kept out of the sitemap.
    add_filter('wp_sitemaps_posts_query_args', function ($args, $post_type) {
        $ids = wasp_seo_noindexed_ids($post_type);
        if ($ids) {
            $args['post__not_in'] = array_merge(isset($args['post__not_in']) ? (array) $args['post__not_in'] : array(), $ids);
        }
        return $args;
    }, 10, 2);

    // Attachment pages are a thin page per image: send them to the file.
    // Old sitemap addresses: to WordPress's own sitemap.
    add_action('template_redirect', function () {
        if (is_attachment() && wasp_seo_opt('attachment_pages') !== 'keep') {
            $u = wp_get_attachment_url(get_queried_object_id());
            if ($u) {
                wp_safe_redirect($u, 301, 'WASP');
                exit;
            }
        }
        if (is_404()) {
            $path = (string) wp_parse_url(isset($_SERVER['REQUEST_URI']) ? wp_unslash($_SERVER['REQUEST_URI']) : '', PHP_URL_PATH);
            $base = (string) wp_parse_url(home_url('/'), PHP_URL_PATH);
            $rel = '/' . ltrim(substr($path, strlen(rtrim($base, '/'))), '/');
            if (preg_match('#^/(sitemap_index\.xml|sitemaps?\.xml|sitemap\.xml\.gz|[a-z0-9_-]+-sitemap[0-9]*\.xml)$#i', $rel)) {
                wp_safe_redirect(home_url('/wp-sitemap.xml'), 301, 'WASP');
                exit;
            }
        }
    }, 1);

    add_action('add_meta_boxes', function ($post_type) {
        if ($post_type === 'attachment' || !is_post_type_viewable($post_type)) {
            return;
        }
        add_meta_box('wasp-seo', 'Search & sharing', 'wasp_seo_box', $post_type, 'normal', 'low');
    });
    add_action('save_post', 'wasp_seo_save', 10, 2);
}, 1);

function wasp_seo_noindexed_ids($post_type) {
    global $wpdb;
    $ids = $wpdb->get_col($wpdb->prepare(
        "SELECT DISTINCT p.ID FROM {$wpdb->posts} p JOIN {$wpdb->postmeta} m ON m.post_id = p.ID
          WHERE p.post_type = %s AND p.post_status = 'publish' AND (
                (m.meta_key = '_wasp_seo_noindex' AND m.meta_value = '1')
             OR (m.meta_key = '_yoast_wpseo_meta-robots-noindex' AND m.meta_value = '1')
             OR (m.meta_key = 'rank_math_robots' AND m.meta_value LIKE %s)
             OR (m.meta_key = '_seopress_robots_index' AND m.meta_value = 'yes')
             OR (m.meta_key = '_aioseop_noindex' AND m.meta_value = 'on'))",
        $post_type, '%"noindex"%'));
    $t = $wpdb->prefix . 'aioseo_posts';
    if ($wpdb->get_var($wpdb->prepare('SHOW TABLES LIKE %s', $t)) === $t) {
        $ids = array_merge($ids, $wpdb->get_col($wpdb->prepare(
            "SELECT a.post_id FROM {$t} a JOIN {$wpdb->posts} p ON p.ID = a.post_id
              WHERE a.robots_noindex = 1 AND p.post_type = %s AND p.post_status = 'publish'", $post_type)));
    }
    if (!$ids) {
        return array();
    }
    $keep = $wpdb->get_col("SELECT post_id FROM {$wpdb->postmeta} WHERE meta_key = '_wasp_seo_noindex' AND meta_value = '0'");
    return array_values(array_map('intval', array_diff(array_unique($ids), $keep)));
}

/* =========================================================================
 * <head>: description, sharing tags, business details
 * ========================================================================= */
function wasp_seo_image($post) {
    if ($post instanceof WP_Post && has_post_thumbnail($post)) {
        $tid = get_post_thumbnail_id($post);
        $img = wp_get_attachment_image_src($tid, 'large');
        if ($img) {
            return array('url' => $img[0], 'w' => (int) $img[1], 'h' => (int) $img[2],
                'alt' => wasp_seo_plain(get_post_meta($tid, '_wp_attachment_image_alt', true)), 'large' => true);
        }
    }
    if ($post instanceof WP_Post) {
        foreach (array('_yoast_wpseo_opengraph-image', 'rank_math_facebook_image') as $k) {
            $u = get_post_meta($post->ID, $k, true);
            if (wasp_seo_url_ok($u)) {
                return array('url' => $u, 'large' => true);
            }
        }
    }
    $s = wasp_seo_opt('share_image');
    if ($s !== '' && $s[0] === '/') {
        $s = home_url($s);
    }
    if (wasp_seo_url_ok($s) || ($s !== '' && strpos($s, home_url('/')) === 0)) {
        return array('url' => $s, 'large' => true);
    }
    $icon = get_site_icon_url(512);
    return $icon ? array('url' => $icon, 'large' => false) : null;
}

function wasp_seo_org() {
    $type = wasp_seo_opt('business_type');
    if (!preg_match('/^[A-Z][A-Za-z]{2,49}$/', $type)) {
        $type = 'Organization';
    }
    $name = wasp_seo_text('business_name');
    $org = array('@type' => $type, '@id' => home_url('/#organization'),
        'name' => $name !== '' ? $name : wasp_seo_site_name(), 'url' => home_url('/'));
    $logo = wasp_seo_opt('business_logo');
    if (!wasp_seo_url_ok($logo)) {
        $logo = '';
        $cl = (int) get_theme_mod('custom_logo');
        if ($cl) {
            $logo = (string) wp_get_attachment_image_url($cl, 'full');
        }
    }
    if ($logo !== '') {
        $org['logo'] = $logo;
        $org['image'] = $logo;
    }
    $phone = wasp_seo_opt('business_phone');
    if (preg_match('/^[+0-9 ().-]{5,30}$/', $phone)) {
        $org['telephone'] = $phone;
    }
    $email = wasp_seo_opt('business_email');
    if (is_email($email)) {
        $org['email'] = $email;
    }
    $addr = array_filter(array(
        'streetAddress' => wasp_seo_text('business_street'), 'addressLocality' => wasp_seo_text('business_city'),
        'addressRegion' => wasp_seo_text('business_region'), 'postalCode' => wasp_seo_text('business_postcode'),
        'addressCountry' => preg_match('/^[A-Z]{2}$/', wasp_seo_opt('business_country')) ? wasp_seo_opt('business_country') : '',
    ), 'strlen');
    if ($addr) {
        $org['address'] = array('@type' => 'PostalAddress') + $addr;
    }
    $hours = array_values(array_filter(array_map('trim', explode("\n", wasp_seo_text('business_hours'))), 'strlen'));
    if ($hours) {
        $org['openingHours'] = $hours;
    }
    $same = array_values(array_filter(array_map('trim', explode("\n", wasp_seo_text('business_same_as'))), 'wasp_seo_url_ok'));
    if ($same) {
        $org['sameAs'] = $same;
    }
    return $org;
}

function wasp_seo_head() {
    if (is_feed() || is_404()) {
        return;
    }
    $c = wasp_seo_current();
    $post = $c['post'];
    $site = wasp_seo_site_name();
    $title = $c['title'] !== '' ? $c['title'] : wasp_seo_plain(wp_get_document_title());
    $m = array();
    if ($c['desc'] !== '') {
        $m[] = array('name', 'description', $c['desc']);
    }
    $m[] = array('property', 'og:locale', str_replace('-', '_', get_bloginfo('language')));
    $m[] = array('property', 'og:type', $c['type']);
    $m[] = array('property', 'og:title', $title);
    if ($c['desc'] !== '') {
        $m[] = array('property', 'og:description', $c['desc']);
    }
    if ($c['url'] !== '') {
        $m[] = array('property', 'og:url', $c['url']);
    }
    $m[] = array('property', 'og:site_name', $site);
    $img = wasp_seo_image($post);
    if ($img) {
        $m[] = array('property', 'og:image', $img['url']);
        if (!empty($img['w'])) {
            $m[] = array('property', 'og:image:width', (string) $img['w']);
            $m[] = array('property', 'og:image:height', (string) $img['h']);
        }
        if (!empty($img['alt'])) {
            $m[] = array('property', 'og:image:alt', $img['alt']);
        }
    }
    if ($c['type'] === 'article' && $post) {
        $m[] = array('property', 'article:published_time', get_post_time('c', true, $post));
        $m[] = array('property', 'article:modified_time', get_post_modified_time('c', true, $post));
    }
    $m[] = array('name', 'twitter:card', ($img && $img['large']) ? 'summary_large_image' : 'summary');
    echo "<!-- WASP search & sharing -->\n";
    foreach ($m as $x) {
        printf("<meta %s=\"%s\" content=\"%s\">\n", $x[0], esc_attr($x[1]), esc_attr($x[2]));
    }

    // Business details: on the front page; on a post, the article and who published it.
    $graph = array();
    if (is_front_page()) {
        $org = wasp_seo_org();
        $graph[] = array('@type' => 'WebSite', '@id' => home_url('/#website'), 'url' => home_url('/'),
            'name' => $site, 'publisher' => array('@id' => $org['@id']));
        $graph[] = $org;
    } elseif ($c['type'] === 'article' && $post) {
        $org = wasp_seo_org();
        $art = array('@type' => 'BlogPosting', '@id' => $c['url'] . '#article', 'headline' => $title,
            'datePublished' => get_post_time('c', true, $post), 'dateModified' => get_post_modified_time('c', true, $post),
            'mainEntityOfPage' => $c['url'], 'publisher' => array('@id' => $org['@id']));
        if ($c['desc'] !== '') {
            $art['description'] = $c['desc'];
        }
        if ($img) {
            $art['image'] = $img['url'];
        }
        $graph[] = $art;
        $graph[] = $org;
    }
    if ($graph) {
        // JSON_HEX_TAG: no "</script>" can come out of any field.
        echo '<script type="application/ld+json">',
            wp_json_encode(array('@context' => 'https://schema.org', '@graph' => $graph),
                JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_HEX_TAG | JSON_HEX_AMP),
            "</script>\n";
    }
}

/* =========================================================================
 * The editor's box
 * ========================================================================= */
function wasp_seo_box($post) {
    wp_nonce_field('wasp_seo_save', 'wasp_seo_nonce');
    $t = (string) get_post_meta($post->ID, '_wasp_seo_title', true);
    $d = (string) get_post_meta($post->ID, '_wasp_seo_desc', true);
    list($ct, $cts) = wasp_seo_carried($post, 'title');
    list($cd, $cds) = wasp_seo_carried($post, 'desc');
    $ni = wasp_seo_noindex($post);
    list($cn, $cns) = wasp_seo_noindex_carried($post);
    $default = wasp_seo_plain($post->post_title) . ' ' . wasp_seo_sep() . ' ' . wasp_seo_site_name();
    $tnote = $ct !== '' ? sprintf('Empty: "%s", carried over from %s.', $ct, $cts) : 'Empty: the page title and the site name.';
    $dnote = $cd !== '' ? sprintf('Empty: "%s", carried over from %s.', $cd, $cds) : 'Empty: the excerpt, or Google writes one from the page.';
    echo '<p><label for="wasp-seo-title"><strong>Title in search results</strong></label><br>';
    printf('<input type="text" id="wasp-seo-title" name="wasp_seo_title" value="%s" placeholder="%s" maxlength="200" style="width:100%%"><br>',
        esc_attr($t), esc_attr($ct !== '' ? $ct : $default));
    echo '<span class="description">The blue link in Google; about 60 characters show. ', esc_html($tnote), '</span></p>';
    echo '<p><label for="wasp-seo-desc"><strong>Description in search results and shared links</strong></label><br>';
    printf('<textarea id="wasp-seo-desc" name="wasp_seo_desc" rows="3" maxlength="500" placeholder="%s" style="width:100%%">%s</textarea><br>',
        esc_attr($cd), esc_textarea($d));
    echo '<span class="description">About 155 characters show. ', esc_html($dnote), '</span></p>';
    printf('<p><label><input type="checkbox" name="wasp_seo_noindex" value="1"%s> Keep this page out of search results</label>%s</p>',
        $ni ? ' checked' : '', $cn ? ' <span class="description">(' . esc_html($cns) . ' had it hidden)</span>' : '');
    echo '<p class="description">The picture shown when the page is shared is its featured image.</p>';
}

function wasp_seo_save($id, $post) {
    if (!isset($_POST['wasp_seo_nonce'])
        || !wp_verify_nonce(sanitize_text_field(wp_unslash($_POST['wasp_seo_nonce'])), 'wasp_seo_save')) {
        return;
    }
    if ((defined('DOING_AUTOSAVE') && DOING_AUTOSAVE) || wp_is_post_revision($id) || !current_user_can('edit_post', $id)) {
        return;
    }
    $t = isset($_POST['wasp_seo_title']) ? sanitize_text_field(wp_unslash($_POST['wasp_seo_title'])) : '';
    $t = trim(mb_substr($t, 0, 200));
    $t === '' ? delete_post_meta($id, '_wasp_seo_title') : update_post_meta($id, '_wasp_seo_title', $t);
    $d = isset($_POST['wasp_seo_desc']) ? sanitize_textarea_field(wp_unslash($_POST['wasp_seo_desc'])) : '';
    $d = trim(mb_substr(preg_replace('/\s+/u', ' ', $d), 0, 500));
    $d === '' ? delete_post_meta($id, '_wasp_seo_desc') : update_post_meta($id, '_wasp_seo_desc', $d);
    // Stored only where it differs from what the old plugin said.
    $want = !empty($_POST['wasp_seo_noindex']);
    list($cn) = wasp_seo_noindex_carried($post);
    $want === $cn ? delete_post_meta($id, '_wasp_seo_noindex') : update_post_meta($id, '_wasp_seo_noindex', $want ? '1' : '0');
}

/* =========================================================================
 * For wasp-seo.sh (through wp-cli): the check, and the old redirects
 * ========================================================================= */
function wasp_seo_audit_print() {
    echo "WASP-SEO-AUDIT\n";
    echo 'indexing ', get_option('blog_public') ? 'public' : 'discouraged', "\n";
    $other = wasp_seo_other();
    echo 'plugin ', $other !== '' ? $other : 'none', "\n";
    $srv = function_exists('wp_sitemaps_get_server') ? wp_sitemaps_get_server() : null;
    echo 'sitemaps ', ($srv && $srv->sitemaps_enabled()) ? 'on' : 'off', "\n";
    $types = array_values(array_diff(get_post_types(array('public' => true)), array('attachment')));
    $ids = get_posts(array('post_type' => $types, 'post_status' => 'publish', 'numberposts' => 2000,
        'fields' => 'ids', 'orderby' => 'ID', 'order' => 'ASC', 'suppress_filters' => true, 'has_password' => false));
    update_meta_cache('post', $ids);
    $missing = $hidden = $titles = $carried = array();
    foreach ($ids as $id) {
        $p = get_post($id);
        if (!$p) {
            continue;
        }
        foreach (array('title', 'desc') as $w) {
            $c = wasp_seo_carried($p, $w);
            if ($c[1] !== '' && trim((string) get_post_meta($id, $w === 'title' ? '_wasp_seo_title' : '_wasp_seo_desc', true)) === '') {
                $carried[$c[1]][$id] = 1;
            }
        }
        if (wasp_seo_noindex($p)) {
            $hidden[] = $id;
            continue;
        }
        if (wasp_seo_post_desc($p) === '') {
            $missing[] = $id;
        }
        $t = wasp_seo_post_title($p);
        if ($t === '') {
            $t = wasp_seo_plain($p->post_title) . ' ' . wasp_seo_sep() . ' ' . wasp_seo_site_name();
        }
        $titles[function_exists('mb_strtolower') ? mb_strtolower($t) : strtolower($t)][] = $id;
    }
    $dups = array_filter($titles, function ($g) { return count($g) > 1; });
    echo 'pages ', count($ids), "\n", 'missing_desc ', count($missing), "\n", 'noindex ', count($hidden), "\n",
        'dup_titles ', count($dups), "\n";
    foreach ($carried as $src => $set) {
        echo 'carried ', count($set), ' ', $src, "\n";
    }
    foreach (array_slice($missing, 0, 15) as $id) {
        echo 'missing ', $id, ' ', get_permalink($id), "\n";
    }
    foreach (array_slice($dups, 0, 10, true) as $t => $g) {
        echo 'dup ', implode(',', $g), ' ', $t, "\n";
    }
    foreach (array_slice($hidden, 0, 15) as $id) {
        echo 'hidden ', $id, ' ', get_permalink($id), "\n";
    }
    $front = (int) get_option('page_on_front');
    $hd = (get_option('show_on_front') === 'page' && $front) ? wasp_seo_post_desc(get_post($front)) : wasp_seo_home('desc');
    echo 'home_desc ', $hd !== '' ? 'yes' : 'no', "\n";
    echo 'business ', (wasp_seo_text('business_name') !== '' || wasp_seo_text('business_street') !== '') ? 'set' : 'unset', "\n";
    $old = wasp_seo_old_redirects();
    $n = 0;
    foreach ($old as $r) {
        if ($r[0] === 'redirect') {
            $n++;
        }
    }
    echo 'old_redirects ', $n, ' ', count($old) - $n, "\n";
}

/** Redirects the old plugins hold: ['redirect', code, from, to, source] or ['skipped', source, from, why]. */
function wasp_seo_old_redirects() {
    global $wpdb;
    $out = array();
    $has = function ($t) use ($wpdb) {
        return $wpdb->get_var($wpdb->prepare('SHOW TABLES LIKE %s', $t)) === $t;
    };
    $t = $wpdb->prefix . 'redirection_items';
    if ($has($t)) {
        foreach ((array) $wpdb->get_results("SELECT url, action_data, action_code, action_type, match_type, regex, status FROM {$t}", ARRAY_A) as $r) {
            if ($r['status'] !== 'enabled') {
                continue;
            }
            if ((int) $r['regex'] === 1 || $r['match_type'] !== 'url' || !in_array($r['action_type'], array('url', 'error'), true)) {
                $out[] = array('skipped', 'Redirection', $r['url'], 'a pattern or condition, not one address');
                continue;
            }
            $out[] = array('redirect', (int) $r['action_code'], $r['url'], $r['action_type'] === 'url' ? (string) $r['action_data'] : '', 'Redirection');
        }
    }
    $t = $wpdb->prefix . 'rank_math_redirections';
    if ($has($t)) {
        foreach ((array) $wpdb->get_results("SELECT sources, url_to, header_code, status FROM {$t}", ARRAY_A) as $r) {
            if ($r['status'] !== 'active') {
                continue;
            }
            $src = maybe_unserialize($r['sources']);
            foreach ((array) $src as $s) {
                if (!is_array($s) || !isset($s['pattern'])) {
                    continue;
                }
                if (isset($s['comparison']) && $s['comparison'] !== 'exact') {
                    $out[] = array('skipped', 'Rank Math', $s['pattern'], 'matches by ' . $s['comparison'] . ', not one address');
                    continue;
                }
                $out[] = array('redirect', (int) $r['header_code'], '/' . ltrim($s['pattern'], '/'), (string) $r['url_to'], 'Rank Math');
            }
        }
    }
    foreach (array('wpseo-premium-redirects-base') as $opt) {
        $y = get_option($opt);
        if (!is_array($y)) {
            continue;
        }
        foreach ($y as $r) {
            if (!is_array($r) || !isset($r['origin'])) {
                continue;
            }
            if (isset($r['format']) && $r['format'] !== 'plain') {
                $out[] = array('skipped', 'Yoast', $r['origin'], 'a pattern, not one address');
                continue;
            }
            $out[] = array('redirect', isset($r['type']) ? (int) $r['type'] : 301, '/' . ltrim($r['origin'], '/'),
                isset($r['url']) ? (string) $r['url'] : '', 'Yoast');
        }
    }
    return $out;
}
function wasp_seo_old_redirects_print() {
    echo "WASP-SEO-REDIRECTS\n";
    foreach (wasp_seo_old_redirects() as $r) {
        // Tabs and line breaks never reach the tool inside a field; an empty
        // field is "-", so the tool's tab-separated read keeps its place.
        $r = array_map(function ($v) {
            $v = preg_replace('/[\x00-\x1f]/', '', (string) $v);
            return $v === '' ? '-' : $v;
        }, $r);
        echo implode("\t", $r), "\n";
    }
}
