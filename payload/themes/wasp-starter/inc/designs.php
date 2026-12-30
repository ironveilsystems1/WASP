<?php
/**
 * The designs: what they are called, their menu, and which one is in use.
 *
 * A design is two files: styles/<slug>.json (colours and type) and
 * patterns/page-<slug>.php (the page). A design with more pages has a file
 * patterns/page-<slug>-<page>.php for each entry of its menu. The one in use is
 * the option wasp_starter_design; the pages made from it are in
 * wasp_starter_pages. Anything changed in the Site Editor sits on top of it.
 */
if (!defined('ABSPATH')) { exit; }

function wasp_starter_designs() {
    return array(
        'shop'      => array('Local shop', 'Quill Street Keys', 'Prices, opening hours and a phone number people can find.',
                             array('prices' => 'Prices', 'hours' => 'Hours', 'questions' => 'Questions', 'contact' => 'Contact')),
        'accountant' => array('CPA firm', 'Halvorsen Reyes CPAs', 'The next tax date, worked out by itself; prices, and the person who signs. Four pages.',
                             array('services' => 'Services and prices', 'people' => 'People', 'contact' => 'Contact')),
        'lawfirm'   => array('Law firm', 'Okafor Lindqvist Law', 'A contract with the clause that matters marked; prices, lawyers with their own numbers. Four pages.',
                             array('services' => 'What we do', 'lawyers' => 'Lawyers', 'contact' => 'Contact')),
        'school'    => array('School', 'Maple Hollow School', 'This week, absences, bell times and lunch for busy parents.',
                             array('week' => 'This week', 'day' => 'School day', 'families' => 'Families', 'contact' => 'Office')),
        'town'      => array('Local government', 'Town of Alder Bend', 'Tasks first: pay, report, apply, attend a meeting.',
                             array('tasks' => 'Services', 'meetings' => 'Meetings', 'departments' => 'Departments', 'access' => 'Accessibility')),
        'pantry'    => array('Non-profit', 'Second Shelf Pantry', 'Two doors, one for people who need help and one for people who give it, with today\'s hours above. Four pages.',
                             array('food' => 'Get food', 'help' => 'Give or volunteer', 'about' => 'About us')),
        'personal'  => array('Personal site', 'Ines Calloway', 'Who you are, what you are doing now and what you wrote.',
                             array('now' => 'Now', 'writing' => 'Writing', 'about' => 'About', 'contact' => 'Say hello')),
        'resume'    => array('Resume', 'Jonah Whitfield', 'One page that also prints well.',
                             array('work' => 'Work', 'skills' => 'Skills and education', 'contact' => 'Contact')),
        'msp'       => array('IT provider / MSP', 'Northlight IT', 'Response times, plans and what the first month looks like.',
                             array('watch' => 'What we do', 'plans' => 'Plans', 'start' => 'Getting started', 'contact' => 'Contact')),
        'hosting'   => array('Hosting company', 'Rackhouse Hosting', 'Plans side by side, and what happens when something breaks.',
                             array('plans' => 'Plans', 'included' => 'Included', 'trouble' => 'When it breaks', 'contact' => 'Contact')),
    );
}

/** Designs of 10.86 that were replaced. No longer offered; a site that uses one keeps its colours and menu. */
function wasp_starter_retired() {
    return array(
          'cpa'       => array('CPA firm', 'Halvorsen Reyes CPAs', '', array('dates' => 'Tax dates', 'services' => 'Services', 'bring' => 'What to bring', 'contact' => 'Contact')),
          'law'       => array('Law firm', 'Okafor Lindqvist Law', '', array('practice' => 'What we do', 'meeting' => 'First meeting', 'lawyers' => 'Lawyers', 'contact' => 'Contact')),
          'nonprofit' => array('Non-profit', 'Second Shelf Pantry', '', array('food' => 'Get food', 'give' => 'Give', 'volunteer' => 'Volunteer', 'contact' => 'Contact')),
    );
}

/** What the design is called in links and picture names of 10.86: welcome pages made then still use them. */
function wasp_starter_first_name($design) {
    return array('accountant' => 'cpa', 'lawfirm' => 'law', 'pantry' => 'nonprofit')[$design] ?? $design;
}

/** The design asked for in a preview: only for people who can edit pages. */
function wasp_starter_preview() {
    static $d = null;
    if ($d === null) {
        $q = isset($_GET['wasp_design']) && is_string($_GET['wasp_design']) ? $_GET['wasp_design'] : '';
        foreach (array('accountant', 'lawfirm', 'pantry') as $new) { if ($q === wasp_starter_first_name($new)) { $q = $new; } }
        $d = $q !== '' && !is_admin() && isset(wasp_starter_designs()[$q]) && current_user_can('edit_pages') ? $q : '';
    }
    return $d;
}

/** The design in use, or '' before one was chosen. */
function wasp_starter_design() {
    $d = wasp_starter_preview() ?: (string) get_option('wasp_starter_design', '');
    return isset(wasp_starter_designs()[$d]) || isset(wasp_starter_retired()[$d]) ? $d : '';
}

/** The pages of a design besides the front page: array(key => title). None for a design on one page. */
function wasp_starter_pages($design) {
    $out = array();
    foreach (wasp_starter_designs()[$design][3] ?? array() as $key => $label) {
        if (is_readable(__DIR__ . "/../patterns/page-$design-$key.php")) { $out[$key] = $label; }
    }
    return $out;
}

/** Which of its pages a preview shows; '' is the front page. */
function wasp_starter_preview_page() {
    $q = isset($_GET['wasp_page']) && is_string($_GET['wasp_page']) ? $_GET['wasp_page'] : '';
    return isset(wasp_starter_pages(wasp_starter_preview())[$q]) ? $q : '';
}

/** The page made for $key, or 0 when there is none any more. */
function wasp_starter_page_id($key) {
    $id = (int) (((array) get_option('wasp_starter_pages', array()))[$key] ?? 0);
    return $id && get_post_status($id) === 'publish' ? $id : 0;
}

/** Its address, as a path so it survives a new domain. In a preview: the preview of that page. */
function wasp_starter_page_url($key, $anchor = '') {
    $to = $anchor === '' ? '' : '#' . $anchor;
    if (wasp_starter_preview()) { return add_query_arg(array('wasp_design' => wasp_starter_preview(), 'wasp_page' => $key), wp_make_link_relative(home_url('/'))) . $to; }
    $id = wasp_starter_page_id($key);
    return ($id ? wp_make_link_relative(get_permalink($id)) : wp_make_link_relative(home_url('/' . $key . '/'))) . $to;
}

/** The menu of the design in use: one array of navigation-link attributes for each entry. */
function wasp_starter_menu() {
    $d = wasp_starter_design();
    if ($d === '') { $items = array('designs' => 'Designs', 'built-in' => 'Built in', 'support' => 'About WASP'); }
    else { $items = (wasp_starter_designs()[$d] ?? wasp_starter_retired()[$d])[3]; }
    $menu = array();
    foreach ($items as $key => $label) {
        if (!isset(wasp_starter_pages($d)[$key])) {
            $menu[] = array('label' => $label, 'url' => (wasp_starter_preview() ? '' : '/') . '#' . $key, 'kind' => 'custom');
        } elseif (wasp_starter_preview()) {
            $menu[] = array('label' => $label, 'url' => wasp_starter_page_url($key), 'kind' => 'custom') + (wasp_starter_preview_page() === $key ? array('className' => 'current-menu-item') : array());
        } elseif ($id = wasp_starter_page_id($key)) {   // a page somebody deleted leaves the menu
            $menu[] = array('label' => get_the_title($id), 'url' => wasp_starter_page_url($key), 'kind' => 'post-type', 'type' => 'page', 'id' => $id);
        }
    }
    return $menu;
}

/** Lets a design have details of its own in assets/theme.css. */
add_filter('body_class', function ($c) {
    if (wasp_starter_design()) { $c[] = 'design-' . wasp_starter_design(); }
    return $c;
});

/** Colours and type of the design in use become the theme's own. */
add_filter('wp_theme_json_data_theme', function ($json) {
    if (get_stylesheet() !== 'wasp-starter') { return $json; }   // a child theme brings its own
    $file = __DIR__ . '/../styles/' . (wasp_starter_design() ?: 'shop') . '.json';
    $data = is_readable($file) ? json_decode((string) file_get_contents($file), true) : null;
    return is_array($data) ? $json->update_with($data) : $json;
});

/** A theme file's address as a path, so a page keeps working on a new domain. */
function wasp_starter_asset($path) {
    return wp_make_link_relative(get_theme_root_uri('wasp-starter') . '/wasp-starter/assets/' . $path);
}

/** One pattern file's blocks, also where the theme is not loaded (first install). */
function wasp_starter_blocks($name) {
    $file = __DIR__ . '/../patterns/' . basename($name) . '.php';
    if (!is_readable($file)) { return ''; }
    ob_start();
    include $file;
    return trim((string) ob_get_clean());
}

// ── Preview: the front page with another design's page in it, nothing saved ──
add_filter('option_blogname', function ($name) {
    return wasp_starter_preview() ? wasp_starter_designs()[wasp_starter_preview()][1] : $name;
});
add_filter('render_block_data', function ($block) {
    if (($block['blockName'] ?? '') !== 'core/post-content' || !wasp_starter_preview()) { return $block; }
    $inner = array_values(array_filter(parse_blocks(wasp_starter_blocks('page-' . wasp_starter_preview() . (wasp_starter_preview_page() ? '-' . wasp_starter_preview_page() : ''))), function ($b) {
        return !empty($b['blockName']);
    }));
    return array(
        'blockName'    => 'core/group',
        'attrs'        => array('tagName' => 'main', 'align' => 'full', 'layout' => array('type' => 'constrained')),
        'innerBlocks'  => $inner,
        'innerHTML'    => '<main class="wp-block-group alignfull entry-content"></main>',
        'innerContent' => array_merge(array('<main class="wp-block-group alignfull entry-content">'), array_fill(0, count($inner), null), array('</main>')),
    );
});
add_action('wp_body_open', function () {
    if (!wasp_starter_preview()) { return; }
    $d = wasp_starter_preview();
    printf('<div class="wasp-preview"><p><strong>Preview: %s.</strong> The name, people and prices are invented. Nothing on your site has changed.</p><p><a href="%s">All designs</a></p></div>',
        esc_html(wasp_starter_designs()[$d][0]), esc_url(admin_url('themes.php?page=wasp-designs#design-' . $d)));
});
