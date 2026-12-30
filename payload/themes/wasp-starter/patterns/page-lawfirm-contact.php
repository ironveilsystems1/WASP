<?php
/**
 * Title: Law firm: contact
 * Slug: wasp-starter/page-lawfirm-contact
 * Categories: wasp-pages
 * Block Types: core/post-content
 * Post Types: page
 */
if (!defined('ABSPATH')) { exit; }
?>
<!-- wp:group {"align":"full","className":"pad","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull pad has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading {"level":1,"fontSize":"huge"} -->
<h1 class="wp-block-heading has-huge-font-size">Tell us what happened</h1>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">A few sentences are enough. We answer within two working days, also when we cannot help.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p><strong><a href="tel:+13125550130">(312) 555-0130</a></strong><br>office@example.com<br>27 Marlow Street, third floor<br>Chicago, IL 60600</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>Is there a deadline this week? Call, do not write.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:wasp/contact-form {"showPhone":true,"messageLabel":"What is it about? Please leave out confidential details.","buttonText":"Send"} /-->

<!-- wp:paragraph {"fontSize":"small"} -->
<p class="has-small-font-size">Sending this does not make you a client yet. Please do not attach or describe confidential papers until we have confirmed that we can act for you.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:image {"sizeSlug":"full","linkDestination":"none","className":"photo-place photo-wide"} -->
<figure class="wp-block-image size-full photo-place photo-wide"><img src="<?php echo esc_url(wasp_starter_asset('photos/law-room.webp')); ?>" alt="A table with four chairs next to a wall of books"/></figure>
<!-- /wp:image -->

<!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Office hours</h2>
<!-- /wp:heading -->

<!-- wp:table {"hasFixedLayout":false,"className":"hours"} -->
<figure class="wp-block-table hours"><table><tbody><tr><td>Monday to Thursday</td><td>9:00 to 5:30</td></tr><tr><td>Friday</td><td>9:00 to 1:00</td></tr><tr><td>Evenings</td><td>by appointment</td></tr></tbody></table></figure>
<!-- /wp:table --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Getting here</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">The door is between the pharmacy and the bakery. There is an elevator. Bus 72 stops across the street, and parking behind the building is free after five.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","className":"notice","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull notice has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:paragraph {"fontSize":"small"} -->
<p class="has-small-font-size">Attorney advertising. This site is general information, not legal advice, and reading it does not make you a client. Past results do not promise a similar outcome. Check the wording your own state bar requires before you publish.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->
