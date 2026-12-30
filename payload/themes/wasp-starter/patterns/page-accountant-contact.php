<?php
/**
 * Title: CPA firm: contact
 * Slug: wasp-starter/page-accountant-contact
 * Categories: wasp-pages
 * Block Types: core/post-content
 * Post Types: page
 */
if (!defined('ABSPATH')) { exit; }
?>
<!-- wp:group {"align":"full","className":"ledger","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull ledger has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading {"level":1,"fontSize":"huge"} -->
<h1 class="wp-block-heading has-huge-font-size">Book the free call</h1>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Twenty minutes. Say when it suits you and what it is about. We confirm the same working day.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p><strong><a href="tel:+13125550118">(312) 555-0118</a></strong><br>office@example.com<br>1140 Fennel Avenue, Suite 4<br>Chicago, IL 60600</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:wasp/contact-form {"showPhone":true,"messageLabel":"What do you need, and when can we call?","buttonText":"Ask for a call"} /-->

<!-- wp:paragraph {"fontSize":"small"} -->
<p class="has-small-font-size"><strong>Please do not send Social Security numbers, bank details or tax papers with this form.</strong> Clients use the portal for those.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:image {"sizeSlug":"full","linkDestination":"none","className":"photo-place photo-wide"} -->
<figure class="wp-block-image size-full photo-place photo-wide"><img src="<?php echo esc_url(wasp_starter_asset('photos/bright-office.webp')); ?>" alt="Two desks under a long row of windows, books on the left"/></figure>
<!-- /wp:image -->

<!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Opening hours</h2>
<!-- /wp:heading -->

<!-- wp:table {"hasFixedLayout":false,"className":"hours"} -->
<figure class="wp-block-table hours"><table><tbody><tr><td>Monday to Friday</td><td>8:30 to 5:30</td></tr><tr><td>Saturdays in February and March</td><td>9:00 to 1:00</td></tr><tr><td>April 16</td><td>closed, and asleep</td></tr></tbody></table></figure>
<!-- /wp:table --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Dropping off papers</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">There is a locked mail slot to the left of the door, emptied every morning. Put your phone number on the envelope.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->
