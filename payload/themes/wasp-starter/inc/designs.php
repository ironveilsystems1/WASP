<?php
/**
 * The designs: what they are called, their menu, and which one is in use.
 *
 * A design is two files: styles/<slug>.json (colours and type) and
 * patterns/page-<slug>.php (the page). The one in use is the option
 * wasp_starter_design. Anything changed in the Site Editor sits on top of it.
 */
if (!defined('ABSPATH')) { exit; }

function wasp_starter_designs() {
    return array(
        'shop'      => array('Local shop', 'Quill Street Keys', 'Prices, opening hours and a phone number people can find.',
                             array('prices' => 'Prices', 'hours' => 'Hours', 'questions' => 'Questions', 'contact' => 'Contact')),
        'cpa'       => array('CPA firm', 'Halvorsen Reyes CPAs', 'Tax dates, what to bring, services and fees.',
                             array('dates' => 'Tax dates', 'services' => 'Services', 'bring' => 'What to bring', 'contact' => 'Contact')),
        'law'       => array('Law firm', 'Okafor Lindqvist Law', 'Areas of practice, how a first meeting goes, and the notices a firm needs.',
                             array('practice' => 'What we do', 'meeting' => 'First meeting', 'lawyers' => 'Lawyers', 'contact' => 'Contact')),
        'school'    => array('School', 'Maple Hollow School', 'This week, absences, bell times and lunch for busy parents.',
                             array('week' => 'This week', 'day' => 'School day', 'families' => 'Families', 'contact' => 'Office')),
        'town'      => array('Local government', 'Town of Alder Bend', 'Tasks first: pay, report, apply, attend a meeting.',
                             array('tasks' => 'Services', 'meetings' => 'Meetings', 'departments' => 'Departments', 'access' => 'Accessibility')),
        'nonprofit' => array('Non-profit', 'Second Shelf Pantry', 'One door for people who need help, one for people who give it.',
                             array('food' => 'Get food', 'give' => 'Give', 'volunteer' => 'Volunteer', 'contact' => 'Contact')),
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

/** The design asked for in a preview: only for people who can edit pages. */
function wasp_starter_preview() {
    static $d = null;
    if ($d === null) {
        $q = isset($_GET['wasp_design']) && is_string($_GET['wasp_design']) ? $_GET['wasp_design'] : '';
        $d = $q !== '' && !is_admin() && isset(wasp_starter_designs()[$q]) && current_user_can('edit_pages') ? $q : '';
    }
    return $d;
}

/** The design in use, or '' before one was chosen. */
function wasp_starter_design() {
    $d = wasp_starter_preview() ?: (string) get_option('wasp_starter_design', '');
    return isset(wasp_starter_designs()[$d]) ? $d : '';
}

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
    $inner = array_values(array_filter(parse_blocks(wasp_starter_blocks('page-' . wasp_starter_preview())), function ($b) {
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
