<?php
/**
 * Title: Non-profit: give or volunteer
 * Slug: wasp-starter/page-pantry-help
 * Categories: wasp-pages
 * Block Types: core/post-content
 * Post Types: page
 */
if (!defined('ABSPATH')) { exit; }
?>
<!-- wp:group {"align":"full","className":"page-top street","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull page-top street has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading {"level":1,"fontSize":"huge"} -->
<h1 class="wp-block-heading has-huge-font-size">Two hours or $25. Both fill a bag</h1>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Choose what you have more of this month.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="give" class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Give</h2>
<!-- /wp:heading -->

<!-- wp:group {"className":"year-end from-<?php echo wp_date('Y'); ?>-11-20 until-<?php echo wp_date('Y'); ?>-12-31","layout":{"type":"default"}} -->
<div class="wp-block-group year-end from-<?php echo wp_date('Y'); ?>-11-20 until-<?php echo wp_date('Y'); ?>-12-31"><!-- wp:paragraph -->
<p><strong>Before the year ends:</strong> gifts made by December 31 count for this year’s taxes. A check counts from the day you mail it.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:paragraph {"className":"sum","fontSize":"x-large"} -->
<p class="sum has-x-large-font-size">$25</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>One family’s groceries for a week.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:paragraph {"className":"sum","fontSize":"x-large"} -->
<p class="sum has-x-large-font-size">$60</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>Milk for every family on a Saturday.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:paragraph {"className":"sum","fontSize":"x-large"} -->
<p class="sum has-x-large-font-size">$110</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>Diesel for the truck, one month.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns -->

<!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Every month</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>The same amount each month lets us order ahead, and that is cheaper than buying at the last minute. Stop whenever you like, with one email.</p>
<!-- /wp:paragraph -->

<!-- wp:buttons -->
<div class="wp-block-buttons"><!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="https://donate.example.org/">Give online</a></div>
<!-- /wp:button --></div>
<!-- /wp:buttons --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">By check</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Second Shelf Pantry<br>88 Ferry Lane<br>Chicago, IL 60600</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>You get a receipt for your taxes within a week.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="volunteer" class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Lend a hand</h2>
<!-- /wp:heading -->

<!-- wp:group {"layout":{"type":"grid","minimumColumnWidth":"16rem"}} -->
<div class="wp-block-group"><!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Saturday shelves</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>7:00 to 9:00. Lifting, mostly. Coffee is ready.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Drivers</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Two hours, once a month, with your own car.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Thursday door</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>You say hello and find carts. Spanish or Polish helps.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Groups</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Up to eight from work or school. Ask three weeks ahead.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"verticalAlignment":"center","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns are-vertically-aligned-center"><!-- wp:column {"width":"46%"} -->
<div class="wp-block-column" style="flex-basis:46%"><!-- wp:image {"sizeSlug":"full","linkDestination":"none","className":"photo-place"} -->
<figure class="wp-block-image size-full photo-place"><img src="<?php echo esc_url(wasp_starter_asset('photos/two-hands.webp')); ?>" alt="One pair of hands passes a bowl of tomatoes to another"/></figure>
<!-- /wp:image --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"54%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:54%"><!-- wp:heading -->
<h2 class="wp-block-heading">Food we can use</h2>
<!-- /wp:heading -->

<!-- wp:list {"className":"checks"} -->
<ul class="wp-block-list checks"><!-- wp:list-item -->
<li>Closed cans, jars and boxes, before their date</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Diapers and formula</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Shopping bags, always</li>
<!-- /wp:list-item --></ul>
<!-- /wp:list -->

<!-- wp:paragraph -->
<p>Bring it when we are open. No home-cooked food, please: we are not allowed to hand it out.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Which would you like?</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Write a line and Dolores answers within two days.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:wasp/contact-form {"showPhone":true,"messageLabel":"What would you like to do, and when?","buttonText":"Offer to help"} /--></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->
