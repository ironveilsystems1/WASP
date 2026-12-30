<?php
/**
 * Title: Non-profit: about us and contact
 * Slug: wasp-starter/page-pantry-about
 * Categories: wasp-pages
 * Block Types: core/post-content
 * Post Types: page
 */
if (!defined('ABSPATH')) { exit; }
?>
<!-- wp:group {"align":"full","className":"page-top street","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull page-top street has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading {"level":1,"fontSize":"huge"} -->
<h1 class="wp-block-heading has-huge-font-size">Started with one shelf in a laundromat</h1>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">In 2012 somebody put a second shelf next to the soap, with a note: take one, leave one. It was empty by the evening and full again the next day.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","className":"photo-band","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull photo-band has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:image {"sizeSlug":"full","linkDestination":"none","className":"photo-place photo-wide"} -->
<figure class="wp-block-image size-full photo-place photo-wide"><img src="<?php echo esc_url(wasp_starter_asset('photos/laundromat.webp')); ?>" alt="A laundromat with a green and white checkered floor"/></figure>
<!-- /wp:image --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column {"width":"36%"} -->
<div class="wp-block-column" style="flex-basis:36%"><!-- wp:heading -->
<h2 class="wp-block-heading">Where the money goes</h2>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Of every hundred dollars last year. These are sample figures: put in your own.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:group {"className":"shares","layout":{"type":"default"}} -->
<div class="wp-block-group shares"><!-- wp:group {"className":"share share-71","layout":{"type":"default"}} -->
<div class="wp-block-group share share-71"><!-- wp:paragraph -->
<p><strong>$71</strong> food</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"share share-18","layout":{"type":"default"}} -->
<div class="wp-block-group share share-18"><!-- wp:paragraph -->
<p><strong>$18</strong> the truck and the building</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"share share-9","layout":{"type":"default"}} -->
<div class="wp-block-group share share-9"><!-- wp:paragraph -->
<p><strong>$9</strong> one salary, part-time</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"share share-2","layout":{"type":"default"}} -->
<div class="wp-block-group share share-2"><!-- wp:paragraph -->
<p><strong>$2</strong> bank and paper</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:paragraph -->
<p>The annual report and our Form 990 are free for anyone who asks: office@example.org.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Who opens the door</h2>
<!-- /wp:heading -->

<!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Dolores Wray</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Runs the pantry. The only one who is paid, for twenty hours a week.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Piotr Zielinski</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Truck and freezer. Has not missed a Saturday since 2016.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">The board</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Seven neighbors, two of whom came here for groceries first. They meet on the first Monday, and you may sit in.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="contact" class="wp-block-group alignfull has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Write or call</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size"><strong><a href="tel:+17735550164">(773) 555-0164</a></strong><br>office@example.org<br>88 Ferry Lane, Chicago, IL 60600</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>The door and the restroom are step-free.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:wasp/contact-form {"messageLabel":"How can we help?","buttonText":"Send"} /--></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->
