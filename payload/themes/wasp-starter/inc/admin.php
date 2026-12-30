<?php
/** Appearance, WASP designs: look at a design, use it, and see what WASP already does. */
if (!defined('ABSPATH')) { exit; }

add_action('admin_menu', function () {
    add_theme_page('WASP designs', 'WASP designs', 'edit_theme_options', 'wasp-designs', 'wasp_starter_admin_page');
});

/** What a page made from a design looked like, to know later whether somebody worked on it. */
function wasp_starter_page_mark($id) {
    return md5(get_post_field('post_title', $id, 'raw') . "\n" . get_post_field('post_content', $id, 'raw'));
}

/**
 * Makes new pages from the design and shows the first as the front page. Nothing
 * somebody worked on is touched. Pages of the design before that nobody changed
 * go to the bin, so their invented people are not left standing at an address.
 */
add_action('admin_post_wasp_use_design', function () {
    $d = isset($_POST['design']) && is_string($_POST['design']) ? $_POST['design'] : '';
    check_admin_referer('wasp_use_design');
    if (!current_user_can('edit_theme_options') || !current_user_can('publish_pages') || !current_user_can('manage_options')) {
        wp_die('Only an administrator can change the design of this site.', '', array('response' => 403));
    }
    if (!isset(wasp_starter_designs()[$d])) { wp_die('There is no such design.', '', array('response' => 400)); }
    $before = array_map('intval', (array) get_option('wasp_starter_pages', array()));
    $front  = (int) get_option('page_on_front');
    $untouched = function ($old) { return get_post_status($old) === 'publish' && get_post_meta($old, '_wasp_starter_mark', true) === wasp_starter_page_mark($old); };
    foreach ($before as $old) {
        if ($untouched($old)) { wp_trash_post($old); }
    }
    // First the pages, so that they know each other's addresses; then what is in them.
    $page = array('post_type' => 'page', 'post_status' => 'publish', 'comment_status' => 'closed', 'post_content' => '', 'meta_input' => array('_wp_page_template' => 'page-wide'));
    $made = array();
    foreach (wasp_starter_pages($d) as $key => $title) {
        $made[$key] = wp_insert_post($page + array('post_title' => $title, 'post_name' => $key), true);
        if (is_wp_error($made[$key])) { wp_die(esc_html($made[$key]->get_error_message())); }
    }
    $id = wp_insert_post($page + array('post_title' => 'Home'), true);
    if (is_wp_error($id)) { wp_die(esc_html($id->get_error_message())); }
    update_option('wasp_starter_pages', $made);
    foreach (array('' => $id) + $made as $key => $n) {
        wp_update_post(wp_slash(array('ID' => $n, 'post_content' => wasp_starter_blocks('page-' . $d . ($key === '' ? '' : "-$key")))));
        update_post_meta($n, '_wasp_starter_mark', wasp_starter_page_mark($n));
    }
    update_option('wasp_starter_design', $d);
    update_option('show_on_front', 'page');
    update_option('page_on_front', $id);
    if ($front && $untouched($front)) { wp_trash_post($front); }   // last: the site is never without a front page
    wp_safe_redirect(admin_url('themes.php?page=wasp-designs&used=' . $d));
    exit;
});

/** What is still a sample, where the person who can fix it sees it. */
add_action('admin_notices', function () {
    $s = get_current_screen();
    if (!$s || !in_array($s->id, array('dashboard', 'edit-page', 'appearance_page_wasp-designs'), true) || !current_user_can('edit_pages')) { return; }
    $n = 0; $say = array();
    foreach (wasp_starter_sample_pages() as $id => $left) {
        if (++$n > 6) { $say[] = 'and more'; break; }
        $say[] = sprintf('<a href="%s">%s</a> (%s)', esc_url(get_edit_post_link($id, 'raw')), esc_html(get_the_title($id)), esc_html(implode(', ', array_slice($left, 0, 4))));
    }
    if (!$say) { return; }
    printf('<div class="notice notice-warning"><p><strong>Your site still has sample details</strong> on: %s. Search engines are asked to stay away from %s until they are gone.</p></div>',
        implode('; ', $say), $n === 1 ? 'that page' : 'those pages');
});

/** The list of what WASP already does; the welcome page has the same in short. */
function wasp_starter_built_in() {
    $doc = 'https://github.com/ironveilsystems1/WASP/blob/main/docs/reference/';
    $webp = function_exists('wasp_site_is') && wasp_site_is('webp', 'on');
    return array(
        array('Smaller images', $webp
            ? 'On. Upload photos as they come from your phone or camera. New JPEG and PNG files are saved as WebP in several sizes, so visitors download a fraction of the original. You need no compression plugin.'
            : 'Off on this site. The person who runs the server can turn it on: wasp-site.sh webp on', $doc . 'site-features.md#webp'),
        array('Contact form', 'Drag the block "WASP contact form" into any page. Messages are emailed to you; nothing is stored on the site.', $doc . 'site-features.md#contact-forms'),
        array('Files in return for an email address', 'A brochure or guide, handed over after a form is filled in, without a plugin.', $doc . 'site-features.md#downloads-behind-a-form'),
        array('Google and sharing', 'The box "Search & sharing" under each page sets its title, description and picture. There is a sitemap already.', $doc . 'seo.md'),
        array('Sign-in protection', 'Password guessing is slowed down and blocked.' . (class_exists('Two_Factor_Core') ? ' Two-step sign-in is under Users, Profile.' : ''), $doc . 'login.md'),
        array('No comments, no comment spam', 'Comments are off unless they were asked for.', $doc . 'site-features.md'),
        array('Plugins and themes', 'Adding them from this screen is switched off on purpose: a stolen password must not be enough to install code. The person who runs the server adds them.', $doc . 'plugins-and-themes.md'),
    );
}

function wasp_starter_admin_page() {
    $used = isset($_GET['used'], wasp_starter_designs()[(string) $_GET['used']]) ? (string) $_GET['used'] : '';
    $now  = (string) get_option('wasp_starter_design', '');
    ?>
<div class="wrap wasp-designs">
<style>
.wasp-designs .intro{max-width:46rem;font-size:15px;line-height:1.6}
.wasp-designs .grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(17rem,1fr));gap:1.5rem;margin:1.5rem 0 2.5rem;padding:0}
.wasp-designs .grid li{margin:0;background:#fff;border:1px solid #c3c4c7;display:flex;flex-direction:column}
.wasp-designs .grid img{display:block;width:100%;height:auto;border-bottom:1px solid #c3c4c7}
.wasp-designs .grid div{padding:1rem;display:flex;flex-direction:column;flex:1}
.wasp-designs h3{margin:0 0 .25rem}.wasp-designs .grid p{margin:0 0 1rem;flex:1}
.wasp-designs form{display:flex;gap:.5rem;align-items:center;margin:0}
.wasp-designs dl{max-width:60rem;display:grid;grid-template-columns:14rem 1fr;gap:.75rem 1.5rem;font-size:14px}
.wasp-designs dt{font-weight:600}.wasp-designs dd{margin:0}
@media(max-width:600px){.wasp-designs dl{grid-template-columns:1fr;gap:.25rem}.wasp-designs dd{margin-bottom:1rem}}
</style>
<h1>WASP designs</h1>
<?php if ($used) : ?><div class="notice notice-success"><p><strong><?php echo esc_html(wasp_starter_designs()[$used][0]); ?> is now your front page.</strong> Pages you had before are still under Pages; samples nobody changed are in the bin.<?php if ($n = count(wasp_starter_pages($used))) { printf(' %d more pages were made and are in the menu; rename or delete them under Pages and the menu follows.', $n); } ?> Next: put in your own words. <a href="<?php echo esc_url(get_edit_post_link((int) get_option('page_on_front'), 'raw')); ?>">Edit the page</a>, or <a href="<?php echo esc_url(home_url('/')); ?>">look at it</a>.</p></div><?php endif; ?>
<p class="intro">Pick the design that is closest to what you do. Everything in it can be changed, moved or removed in the normal WordPress editor. Click a sample picture and choose Replace to put in your own: your door, your desk, your people at work. Colours and fonts are under <a href="<?php echo esc_url(admin_url('site-editor.php?p=/styles')); ?>">Appearance, Editor, Styles</a>.</p>
<ul class="grid">
<?php foreach (wasp_starter_designs() as $slug => $d) : ?>
<li id="design-<?php echo esc_attr($slug); ?>"><a href="<?php echo esc_url(home_url('/?wasp_design=' . $slug)); ?>"><img src="<?php echo esc_url(wasp_starter_asset('designs/' . wasp_starter_first_name($slug) . '.webp')); ?>" width="640" height="400" loading="lazy" alt="<?php echo esc_attr('The design ' . $d[0]); ?>"></a>
<div><h3><?php echo esc_html($d[0]); ?></h3><p><?php echo esc_html($d[2]); ?></p>
<form method="post" action="<?php echo esc_url(admin_url('admin-post.php')); ?>"><input type="hidden" name="action" value="wasp_use_design"><input type="hidden" name="design" value="<?php echo esc_attr($slug); ?>"><?php wp_nonce_field('wasp_use_design', '_wpnonce', false); ?>
<button class="button button-primary"><?php echo $now === $slug ? 'Start again with this' : 'Use this design'; ?></button> <a class="button" href="<?php echo esc_url(home_url('/?wasp_design=' . $slug)); ?>">Preview</a></form></div></li>
<?php endforeach; ?>
</ul>
<h2>Already built in, so you need no plugin for it</h2>
<dl><?php foreach (wasp_starter_built_in() as $b) : ?><dt><?php echo esc_html($b[0]); ?></dt><dd><?php echo esc_html($b[1]); ?> <a href="<?php echo esc_url($b[2]); ?>">More</a></dd><?php endforeach; ?></dl>
<p class="intro">WASP is free and made by <a href="https://ironveil.systems">IronVeil Systems</a>. If it saved you a bill, you can <a href="https://ko-fi.com/ironveilsystems">buy us a coffee on Ko-fi</a>.</p>
</div>
<?php
}
