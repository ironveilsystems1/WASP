<?php
/**
 * Plugin Name:  WASP — Site Options
 * Description:  Comments off, WebP images, a time limit for stored form submissions, a maintenance page and Umami analytics. Each is switched on the VM with wasp-site.sh (or wasp-menu, Site options), never from wp-admin.
 * Version:      1.2
 *
 * =========================================================================
 * WHY THESE, AND WHY HERE
 * =========================================================================
 *
 * Each is something a site normally gets from a plugin: Disable Comments, an
 * image converter, a maintenance-mode plugin, an analytics plugin. Four
 * plugins, four admin screens, four update streams and four entries in the
 * vulnerability databases, for what comes to a few filters. Comment forms in
 * particular are the main way spam reaches a small business site, and most of
 * those sites never wanted comments at all.
 *
 * =========================================================================
 * WHERE THE SETTINGS LIVE
 * =========================================================================
 *
 * /var/www/private/site.ini, mounted read-only from the VM
 * (/home/wpuser/wp/secrets/site.ini), written only by wasp-site.sh. Not in
 * the database and not in wp-admin, for the same reason as the alert
 * settings: someone holding a stolen administrator session cannot put the
 * site into maintenance, reopen comments to spam, or point the analytics tag
 * at a script of their choosing.
 *
 * A missing file, or a missing key, means WordPress's own behaviour. A VM
 * upgraded to 10.38 therefore changes nothing until the operator says so;
 * a new install and an import start with comments off and WebP on.
 *
 *   comments = off              comments and pingbacks closed, existing
 *                               comments hidden (kept in the database)
 *   webp = on                   new JPEG and PNG uploads saved as WebP (the
 *                               uploaded file is kept as the original)
 *   forms_keep_days = 30        stored form submissions (Flamingo) older than
 *                               this are deleted, once a day; no key: kept
 *   maintenance = on            visitors get the maintenance page (503)
 *   maintenance_message_b64     the page's message, base64 (any punctuation)
 *   maintenance_until           when it should be over, unix time (optional)
 *   umami_script                https URL of Umami's tracker script
 *   umami_website_id            the site's ID in Umami (a UUID)
 *   umami_host_url              where the tracker sends data, if not the
 *                               script's own server (optional)
 *   umami_track_editors = on    count signed-in editors too (default off)
 *   umami_replay = on           ask visitors whether their visit may be recorded
 *
 * People who can edit the site (edit_posts) always see the real site, so
 * they can work during maintenance; they get a reminder in the admin bar.
 */

if (!defined('ABSPATH')) {
    exit;
}
if (!defined('WASP_SITE_CONFIG')) {
    define('WASP_SITE_CONFIG', '/var/www/private/site.ini');
}

/** One setting from site.ini, read once per request. INI_SCANNER_RAW: data, never code. */
function wasp_site_opt($key, $default = '') {
    static $ini = null;
    if ($ini === null) {
        $ini = array();
        if (is_readable(WASP_SITE_CONFIG)) {
            $raw = @parse_ini_file(WASP_SITE_CONFIG, false, INI_SCANNER_RAW);
            if (is_array($raw)) {
                $ini = $raw;
            }
        }
    }
    if (!array_key_exists($key, $ini)) {
        return $default;
    }
    return strtolower(trim((string) $ini[$key])) === '' ? $default : trim((string) $ini[$key]);
}
function wasp_site_is($key, $value) {
    return strtolower(wasp_site_opt($key)) === $value;
}

/* =========================================================================
 * 1. COMMENTS OFF
 * ========================================================================= */
if (wasp_site_is('comments', 'off')) {
    // Closed everywhere. wp-comments-post.php then refuses with "comments are
    // closed" (403), and so does the REST API, which checks the same thing.
    add_filter('comments_open', '__return_false', 20);
    add_filter('pings_open', '__return_false', 20);
    // Existing comments disappear from pages but stay in the database, so
    // turning comments back on brings them back.
    add_filter('comments_array', '__return_empty_array', 20);
    add_filter('get_comments_number', '__return_zero', 20);
    add_filter('feed_links_show_comments_feed', '__return_false');

    // No Discussion panel in the editor, no comment column in the lists.
    add_action('init', function () {
        foreach (get_post_types() as $type) {
            if (post_type_supports($type, 'comments')) {
                remove_post_type_support($type, 'comments');
            }
            if (post_type_supports($type, 'trackbacks')) {
                remove_post_type_support($type, 'trackbacks');
            }
        }
    }, 100);

    // Comment feeds: nothing to publish.
    add_action('template_redirect', function () {
        if (is_comment_feed()) {
            status_header(404);
            nocache_headers();
            exit;
        }
    }, 0);

    // Pingbacks: the XML-RPC methods and the header that advertises them.
    add_filter('xmlrpc_methods', function ($methods) {
        unset($methods['pingback.ping'], $methods['pingback.extensions.getPingbacks']);
        return $methods;
    });
    add_filter('wp_headers', function ($headers) {
        unset($headers['X-Pingback']);
        return $headers;
    });

    // wp-admin: no Comments menu, no admin-bar bubble, no Recent Comments widget.
    add_action('admin_menu', function () {
        remove_menu_page('edit-comments.php');
    }, 999);
    add_action('admin_init', function () {
        global $pagenow;
        if ($pagenow === 'edit-comments.php' || $pagenow === 'comment.php') {
            wp_safe_redirect(admin_url());
            exit;
        }
    });
    add_action('admin_bar_menu', function ($bar) {
        $bar->remove_node('comments');
    }, 999);
    add_action('widgets_init', function () {
        unregister_widget('WP_Widget_Recent_Comments');
    }, 20);
}

/* =========================================================================
 * 2. WEBP
 * =========================================================================
 * A JPEG or PNG upload is saved as WebP, along with every resized copy
 * WordPress makes of it: the images pages actually show, typically a quarter
 * to a third smaller at the same quality. The file as uploaded is kept beside
 * them (WordPress records it as the attachment's original image), so nothing
 * is lost. Converted on the VM by the image library already in the WordPress
 * image (GD or Imagick); no outside service. Images already in the Media
 * Library are left alone.
 */
function wasp_site_webp_ok() {
    static $ok = null, $busy = false;
    if ($ok !== null) {
        return $ok;
    }
    if ($busy) {           // never re-enter through the editor's own checks
        return false;
    }
    $busy = true;
    $ok = function_exists('wp_image_editor_supports')
        && wp_image_editor_supports(array('mime_type' => 'image/webp'));
    $busy = false;
    return $ok;
}
if (wasp_site_is('webp', 'on')) {
    add_filter('image_editor_output_format', function ($formats) {
        if (!wasp_site_webp_ok()) {
            return $formats;   // no WebP in this PHP: keep JPEG and PNG
        }
        $formats['image/jpeg'] = 'image/webp';
        $formats['image/png']  = 'image/webp';
        return $formats;
    });
}

/* =========================================================================
 * STORED FORM SUBMISSIONS: A TIME LIMIT
 * =========================================================================
 * Flamingo stores what Contact Form 7 receives and keeps it for ever: names,
 * addresses, whatever a form asks. With forms_keep_days set, messages (spam and
 * trash too) and address book entries older than that are deleted once a day,
 * for good. Asked of the table by type, so it still works when Flamingo has
 * been switched off and its data left behind.
 */
function wasp_site_forms_days() {
    $d = wasp_site_opt('forms_keep_days');
    return preg_match('/^[1-9][0-9]{0,3}$/', $d) ? (int) $d : 0;
}
add_action('init', function () {
    $next = wp_next_scheduled('wasp_site_forms_expire');
    if (wasp_site_forms_days() > 0) {
        if (!$next) {
            wp_schedule_event(time(), 'daily', 'wasp_site_forms_expire');
        }
    } elseif ($next) {
        wp_clear_scheduled_hook('wasp_site_forms_expire');
    }
});
add_action('wasp_site_forms_expire', function () {
    global $wpdb;
    $days = wasp_site_forms_days();
    if ($days < 1) {
        return;
    }
    $cut = gmdate('Y-m-d H:i:s', time() - $days * DAY_IN_SECONDS);
    // A contact's entry is dated by its first message; _last_contacted (site
    // time) says when it last wrote.
    $cut_local = get_date_from_gmt($cut);
    $ids = $wpdb->get_col($wpdb->prepare(
        "SELECT p.ID FROM {$wpdb->posts} p
         LEFT JOIN {$wpdb->postmeta} m ON m.post_id = p.ID AND m.meta_key = '_last_contacted'
         WHERE (p.post_type = 'flamingo_inbound' AND p.post_date_gmt < %s)
            OR (p.post_type = 'flamingo_contact' AND p.post_date_gmt < %s
                AND (m.meta_value IS NULL OR m.meta_value < %s))
         ORDER BY p.ID LIMIT 2000",
        $cut, $cut, $cut_local
    ));
    foreach (array_unique($ids) as $id) {
        wp_delete_post((int) $id, true);
    }
});

/* =========================================================================
 * 3. MAINTENANCE PAGE
 * =========================================================================
 * 503 with Retry-After, which tells search engines "temporary, come back"
 * rather than "this page is gone". wp-admin, the login page, admin-post,
 * admin-ajax, cron and the REST API never reach template_redirect, so the
 * people working on the site are never locked out of it.
 */
function wasp_site_maintenance_on() {
    return wasp_site_is('maintenance', 'on');
}
function wasp_site_can_bypass() {
    return is_user_logged_in() && current_user_can('edit_posts');
}

add_action('template_redirect', function () {
    $preview = isset($_GET['wasp-maintenance']) && $_GET['wasp-maintenance'] === 'preview'
        && wasp_site_can_bypass();
    if (!$preview) {
        if (!wasp_site_maintenance_on() || wasp_site_can_bypass()) {
            return;
        }
    }
    wasp_site_maintenance_render($preview);
}, -100);

add_action('admin_bar_menu', function ($bar) {
    if (!wasp_site_maintenance_on() || !wasp_site_can_bypass()) {
        return;
    }
    $bar->add_node(array(
        'id'    => 'wasp-maintenance',
        'title' => 'Maintenance page is ON',
        'href'  => add_query_arg('wasp-maintenance', 'preview', home_url('/')),
        'meta'  => array('title' => 'Visitors see the maintenance page. Turn it off on the VM: wasp-site.sh maintenance off'),
    ));
}, 100);

function wasp_site_maintenance_render($preview) {
    $name = wp_strip_all_tags((string) get_bloginfo('name'));
    if ($name === '') {
        $name = (string) wp_parse_url(home_url(), PHP_URL_HOST);
    }
    $msg = '';
    $b64 = wasp_site_opt('maintenance_message_b64');
    if ($b64 !== '') {
        $dec = base64_decode($b64, true);
        if (is_string($dec)) {
            $msg = trim($dec);   // plain text, escaped below exactly as typed
        }
    }
    if ($msg === '') {
        $msg = "We're making some improvements behind the scenes. Everything will be back shortly — thank you for your patience.";
    }
    $until = (int) wasp_site_opt('maintenance_until', '0');
    $now   = time();
    $retry = 3600;
    $back  = '';
    if ($until > $now) {
        $retry = max(60, $until - $now);
        $back  = wp_date(get_option('date_format') . ' \a\t ' . get_option('time_format'), $until);
    }

    if (!headers_sent()) {
        if ($preview) {
            status_header(200);
        } else {
            status_header(503);
            header('Retry-After: ' . $retry);
        }
        nocache_headers();
        header('Content-Type: text/html; charset=utf-8');
        header('X-Robots-Tag: noindex, nofollow');
    }

    $e_name = esc_html($name);
    $e_msg  = esc_html($msg);
    $e_back = $back !== ''
        ? 'Expected back <b>' . esc_html($back) . '</b>'
        : 'Back shortly<span class="dots" aria-hidden="true"><i></i><i></i><i></i></span>';
    $e_badge = $preview
        ? '<div class="preview">Preview: visitors see this only while maintenance is on</div>'
        : '';
    $year = esc_html(wp_date('Y'));

    // Self-contained: no fonts, scripts or images from anywhere, so it works
    // under WASP's security header and with nothing else on the site working.
    echo <<<HTML
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex,nofollow">
<title>{$e_name} · back soon</title>
<style>
:root{--bg:#070b19;--card:rgba(15,21,44,.66);--ink:#eef1fb;--dim:#9aa4c7;--a:#7c5cff;--b:#22d3ee;--c:#f472b6}
*{box-sizing:border-box}
html,body{height:100%;margin:0}
body{font:16px/1.6 system-ui,-apple-system,"Segoe UI",Roboto,Ubuntu,"Helvetica Neue",sans-serif;color:var(--ink);background:var(--bg);display:grid;place-items:center;overflow:hidden;-webkit-font-smoothing:antialiased}
.sky{position:fixed;inset:-25%;filter:blur(70px);opacity:.6;z-index:0}
.sky i{position:absolute;width:46vmax;height:46vmax;border-radius:50%;mix-blend-mode:screen;animation:drift 24s ease-in-out infinite alternate}
.sky i:nth-child(1){background:radial-gradient(circle,var(--a),transparent 66%);left:4%;top:8%}
.sky i:nth-child(2){background:radial-gradient(circle,var(--b),transparent 66%);right:-2%;top:28%;animation-duration:30s;animation-delay:-7s}
.sky i:nth-child(3){background:radial-gradient(circle,var(--c),transparent 66%);left:28%;bottom:-8%;animation-duration:36s;animation-delay:-14s}
@keyframes drift{0%{transform:translate(0,0) scale(1)}50%{transform:translate(9vmax,-7vmax) scale(1.18)}100%{transform:translate(-7vmax,6vmax) scale(.88)}}
.grid{position:fixed;inset:0;z-index:0;background-image:linear-gradient(rgba(255,255,255,.045) 1px,transparent 1px),linear-gradient(90deg,rgba(255,255,255,.045) 1px,transparent 1px);background-size:46px 46px;-webkit-mask-image:radial-gradient(ellipse at center,#000 25%,transparent 72%);mask-image:radial-gradient(ellipse at center,#000 25%,transparent 72%);animation:pan 40s linear infinite}
@keyframes pan{to{background-position:46px 46px,46px 46px}}
main{position:relative;z-index:1;width:min(92vw,560px);padding:46px 38px 34px;text-align:center;border-radius:26px;background:var(--card);border:1px solid rgba(255,255,255,.10);box-shadow:0 30px 90px rgba(0,0,0,.5),inset 0 1px 0 rgba(255,255,255,.06);-webkit-backdrop-filter:blur(16px);backdrop-filter:blur(16px);animation:rise .9s cubic-bezier(.2,.8,.2,1) both}
@keyframes rise{from{opacity:0;transform:translateY(18px) scale(.98)}to{opacity:1;transform:none}}
.gears{display:block;width:128px;height:102px;margin:0 auto 20px;overflow:visible}
.gears g{transform-box:view-box}
.g1{transform-origin:46px 58px;animation:spin 7s linear infinite}
.g2{transform-origin:83px 27px;animation:spin 4.667s linear infinite reverse}
@keyframes spin{to{transform:rotate(360deg)}}
.site{margin:0 0 8px;font-size:.78rem;font-weight:600;letter-spacing:.2em;text-transform:uppercase;color:var(--dim)}
h1{margin:0 0 12px;font-size:clamp(1.65rem,4.6vw,2.3rem);line-height:1.18;letter-spacing:-.015em;background:linear-gradient(90deg,var(--ink) 0%,var(--b) 30%,var(--a) 55%,var(--ink) 80%);background-size:250% 100%;-webkit-background-clip:text;background-clip:text;color:transparent;animation:sheen 9s linear infinite}
@keyframes sheen{to{background-position:-250% 0}}
.msg{margin:0 auto 26px;max-width:42ch;color:var(--dim)}
.bar{position:relative;height:6px;max-width:320px;margin:0 auto 18px;border-radius:99px;background:rgba(255,255,255,.08);overflow:hidden}
.bar span{position:absolute;inset:0 auto 0 0;width:38%;border-radius:inherit;background:linear-gradient(90deg,var(--b),var(--a),var(--c));box-shadow:0 0 16px var(--a);animation:slide 2.6s ease-in-out infinite}
@keyframes slide{0%{transform:translateX(-110%)}100%{transform:translateX(280%)}}
.back{margin:0;font-size:.95rem}
.back b{color:var(--b);font-weight:600}
.dots i{display:inline-block;width:5px;height:5px;margin-left:4px;border-radius:50%;background:var(--b);vertical-align:middle;animation:blink 1.4s infinite both}
.dots i:nth-child(2){animation-delay:.2s}.dots i:nth-child(3){animation-delay:.4s}
@keyframes blink{0%,80%,100%{opacity:.2;transform:scale(.8)}40%{opacity:1;transform:scale(1)}}
footer{margin-top:28px;padding-top:16px;border-top:1px solid rgba(255,255,255,.07);font:12px/1.4 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;color:rgba(154,164,199,.7);letter-spacing:.04em}
.preview{position:fixed;top:14px;left:50%;transform:translateX(-50%);z-index:2;padding:6px 16px;border-radius:99px;background:#f59e0b;color:#111;font-size:.8rem;font-weight:600;white-space:nowrap}
@media (max-width:420px){main{padding:36px 22px 28px}}
@media (prefers-reduced-motion:reduce){*,*::before,*::after{animation:none!important}.bar span{transform:translateX(80%)}}
</style>
</head>
<body>
{$e_badge}
<div class="sky" aria-hidden="true"><i></i><i></i><i></i></div>
<div class="grid" aria-hidden="true"></div>
<main>
<svg class="gears" viewBox="0 0 128 102" aria-hidden="true">
<defs><linearGradient id="wg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#22d3ee"/><stop offset="1" stop-color="#7c5cff"/></linearGradient>
<linearGradient id="wg2" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f472b6"/><stop offset="1" stop-color="#7c5cff"/></linearGradient></defs>
<g class="g1"><circle cx="46" cy="58" r="30" fill="none" stroke="url(#wg)" stroke-width="9" stroke-dasharray="7.854 7.854"/><circle cx="46" cy="58" r="24" fill="none" stroke="url(#wg)" stroke-width="5"/><circle cx="46" cy="58" r="13" fill="none" stroke="url(#wg)" stroke-width="3" stroke-dasharray="3 3.8"/><circle cx="46" cy="58" r="5" fill="url(#wg)"/></g>
<g class="g2"><circle cx="83" cy="27" r="18" fill="none" stroke="url(#wg2)" stroke-width="8" stroke-dasharray="7.069 7.069"/><circle cx="83" cy="27" r="13" fill="none" stroke="url(#wg2)" stroke-width="4"/><circle cx="83" cy="27" r="4" fill="url(#wg2)"/></g>
</svg>
<p class="site">{$e_name}</p>
<h1>We'll be right back</h1>
<p class="msg">{$e_msg}</p>
<div class="bar" aria-hidden="true"><span></span></div>
<p class="back">{$e_back}</p>
<footer>scheduled maintenance · &copy; {$year} {$e_name}</footer>
</main>
</body>
</html>
HTML;
    exit;
}

/* =========================================================================
 * 4. UMAMI ANALYTICS
 * =========================================================================
 * Umami counts visits without cookies and without collecting personal data,
 * from a server you run (or Umami Cloud). The visitor's browser loads the
 * tracker and sends to Umami directly, so the VM's outbound proxy is not
 * involved: wasp-site.sh opens the security header for the Umami server
 * instead (script-src and connect-src), and removes it again when switched
 * off. Signed-in editors are not counted unless umami_track_editors = on.
 */
function wasp_site_umami() {
    $src  = wasp_site_opt('umami_script');
    $id   = wasp_site_opt('umami_website_id');
    $host = wasp_site_opt('umami_host_url');
    if ($src === '' || $id === '') {
        return false;
    }
    if (!preg_match('#^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/[A-Za-z0-9._~/-]*$#', $src)
        || !preg_match('/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i', $id)) {
        return false;
    }
    if ($host !== '' && !preg_match('#^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[A-Za-z0-9._~/-]*)?$#', $host)) {
        $host = '';
    }
    return array('src' => $src, 'id' => strtolower($id), 'host' => $host);
}
add_action('wp_head', function () {
    $u = wasp_site_umami();
    if (!$u) {
        return;
    }
    if (wasp_site_can_bypass() && !wasp_site_is('umami_track_editors', 'on')) {
        return;
    }
    printf(
        "<script defer src=\"%s\" data-website-id=\"%s\"%s></script>\n",
        esc_url($u['src']),
        esc_attr($u['id']),
        $u['host'] !== '' ? ' data-host-url="' . esc_url($u['host']) . '"' : ''
    );
}, 1);

/* =========================================================================
 * 5. SESSION REPLAY, FOR VISITORS WHO AGREE (10.90)
 * =========================================================================
 * Umami can record how somebody moves through the site and play it back.
 * Counting is about numbers; this follows one person. So it asks first, and
 * until the answer is yes not even the recorder is loaded. No is as easy as
 * yes. A browser that sends "do not track me" (Global Privacy Control, Do Not
 * Track) is not asked and not recorded. What is typed is never recorded.
 *
 * The answer is kept in the visitor's own browser, for six months. A link to
 * #wasp-replay, on the privacy page say, asks again, so a yes can be taken back.
 * Not on pages for signed-in people, a password-protected page or a preview.
 */
add_action('wp_footer', function () {
    $u = wasp_site_umami();
    if (!$u || !wasp_site_is('umami_replay', 'on') || is_user_logged_in() || is_preview() || post_password_required()) {
        return;
    }
    $rec = preg_replace('#/[^/]*$#', '/recorder.js', $u['src']);
    $cfg = wp_json_encode(array('src' => $rec, 'id' => $u['id'], 'host' => $u['host']), JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT);
    $more = '';
    $page = (int) get_option('wp_page_for_privacy_policy');
    if ($page && get_post_status($page) === 'publish') {
        $more = ' <a href="' . esc_url(get_permalink($page)) . '">' . esc_html__('Privacy') . '</a>';
    }
    ?>
<div id="wasp-replay-ask" role="region" aria-label="Recording this visit" hidden>
<p>May we record how you move through this site? It shows us what is hard to find. What you type is not recorded, and the recording is deleted after 30 days.<?php echo $more; // escaped above ?></p>
<div><button type="button" data-say="no">No, thank you</button><button type="button" data-say="yes">Yes, that is fine</button></div>
</div>
<style>#wasp-replay-ask:not([hidden]){position:fixed;z-index:99990;left:16px;bottom:16px;max-width:min(400px,calc(100vw - 32px));box-sizing:border-box;padding:18px 20px;background:#fff;color:#1c1c1c;border:1px solid #c9c9c9;border-radius:8px;box-shadow:0 6px 24px rgba(0,0,0,.18);font:15px/1.5 system-ui,sans-serif}#wasp-replay-ask p,#wasp-replay-ask a{color:#1c1c1c!important}#wasp-replay-ask p{margin:0 0 14px;font:inherit!important}#wasp-replay-ask a{text-decoration:underline}#wasp-replay-ask div{display:flex;flex-wrap:wrap;gap:10px}#wasp-replay-ask button{flex:1 1 140px;min-height:44px;padding:8px 14px;border:1px solid #1c1c1c;border-radius:6px;background:#fff!important;color:#1c1c1c!important;font:inherit;cursor:pointer}#wasp-replay-ask button:hover{background:#f0f0f0!important}#wasp-replay-ask button:focus-visible{outline:3px solid #2f6fde;outline-offset:2px}@media print{#wasp-replay-ask{display:none!important}}</style>
<script>
(function (c) {
  var box = document.getElementById("wasp-replay-ask"), key = "wasp-replay", n = navigator, half = 15552000000;
  function kept() { try { var v = JSON.parse(localStorage.getItem(key)); return v && Date.now() - v.at < half ? v.say : ""; } catch (e) { return ""; } }
  function keep(s) { try { localStorage.setItem(key, JSON.stringify({ say: s, at: Date.now() })); } catch (e) { /* asked again next time */ } }
  function record() {
    var s = document.createElement("script");
    s.src = c.src; s.async = false; s.setAttribute("data-website-id", c.id);
    if (c.host) s.setAttribute("data-host-url", c.host);
    document.head.appendChild(s);
  }
  var said = kept(), never = n.globalPrivacyControl === true || n.doNotTrack === "1" || window.doNotTrack === "1", running = false;
  if (!never && said === "yes") { running = true; record(); }
  if (!never && !said) box.hidden = false;
  box.addEventListener("click", function (e) {
    var s = e.target.getAttribute && e.target.getAttribute("data-say");
    if (!s) return;
    keep(s); box.hidden = true;
    if (s === "yes" && !never && !running) { running = true; record(); }
    if (s === "no" && running) location.reload();
  });
  document.addEventListener("click", function (e) {
    var a = e.target.closest && e.target.closest('a[href$="#wasp-replay"]');
    if (a) { e.preventDefault(); box.hidden = false; box.querySelector("button").focus(); }
  });
})(<?php echo $cfg; // JSON with <, >, &, ' and " written as unicode escapes ?>);
</script>
    <?php
}, 50);
