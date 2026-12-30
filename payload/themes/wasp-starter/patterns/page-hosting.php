<?php
/**
 * Title: Hosting company
 * Slug: wasp-starter/page-hosting
 * Categories: wasp-pages
 * Block Types: core/post-content
 * Post Types: page
 * Viewport Width: 1360
 */
if (!defined('ABSPATH')) { exit; }
?>
<!-- wp:group {"align":"full","className":"hero","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull hero has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"verticalAlignment":"center","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns are-vertically-aligned-center"><!-- wp:column {"verticalAlignment":"center","width":"48%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:48%"><!-- wp:heading {"level":1,"fontSize":"huge"} -->
<h1 class="wp-block-heading has-huge-font-size">Hosting with the lights on</h1>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Rackhouse Hosting runs its own servers in one building in Ohio. When something breaks, we say so before you ask.</p>
<!-- /wp:paragraph -->

<!-- wp:buttons -->
<div class="wp-block-buttons"><!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="#plans">See the plans</a></div>
<!-- /wp:button -->

<!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="#trouble">When it breaks</a></div>
<!-- /wp:button --></div>
<!-- /wp:buttons --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"52%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:52%"><!-- wp:image {"sizeSlug":"full","linkDestination":"none"} -->
<figure class="wp-block-image size-full"><img src="<?php echo esc_url(wasp_starter_asset('images/hosting.svg')); ?>" alt="Server racks with status lights"/></figure>
<!-- /wp:image --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="plans" class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Three sizes, no first-year trick</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">The price you see is the price you pay in year five.</p>
<!-- /wp:paragraph -->

<!-- wp:table {"hasFixedLayout":false,"className":"compare"} -->
<figure class="wp-block-table compare"><table><thead><tr><th></th><th>Shelf</th><th>Rack</th><th>Row</th></tr></thead><tbody><tr><td>Websites</td><td>1</td><td>10</td><td>40</td></tr><tr><td>Storage, NVMe</td><td>10 GB</td><td>60 GB</td><td>250 GB</td></tr><tr><td>Backups kept</td><td>14 days</td><td>30 days</td><td>90 days</td></tr><tr><td>Own mail addresses</td><td>5</td><td>50</td><td>250</td></tr><tr><td>Restore by us</td><td>Free</td><td>Free</td><td>Free</td></tr><tr><td>Price a month</td><td><strong>$9</strong></td><td><strong>$29</strong></td><td><strong>$89</strong></td></tr></tbody></table></figure>
<!-- /wp:table -->

<!-- wp:buttons -->
<div class="wp-block-buttons"><!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="#contact">Order or ask</a></div>
<!-- /wp:button --></div>
<!-- /wp:buttons --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="included" class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Included, whatever you pay</h2>
<!-- /wp:heading -->

<!-- wp:group {"layout":{"type":"grid","minimumColumnWidth":"20rem"}} -->
<div class="wp-block-group"><!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Certificates</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Free, renewed for you, on every site.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Moving in</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>We move your site and mail, and show you before we switch.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Updates</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>System and PHP updates by us, with a week’s notice if one can break a site.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Staging copy</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Try a change on a copy. One button puts it live.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Your own door out</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Full download of your site and mail at any time. No exit fee.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">People</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Mail answered by the ones who rack the servers.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"ink","textColor":"base","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="trouble" class="wp-block-group alignfull has-base-color has-ink-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column {"width":"38%"} -->
<div class="wp-block-column" style="flex-basis:38%"><!-- wp:heading -->
<h2 class="wp-block-heading">When it breaks</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">It will, some day. This is what we promise for that day.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column {"width":"62%"} -->
<div class="wp-block-column" style="flex-basis:62%"><!-- wp:list {"ordered":true,"className":"steps"} -->
<ol class="wp-block-list steps"><!-- wp:list-item -->
<li><strong>Within 10 minutes</strong> the status page says what is down. It runs in another building.</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li><strong>Every 30 minutes</strong> we write what we know, also when that is nothing new.</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li><strong>Within 3 days</strong> you can read what went wrong and what we changed.</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li><strong>On your next bill</strong> you find a day’s credit for every hour. You do not have to ask.</li>
<!-- /wp:list-item --></ol>
<!-- /wp:list --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Common questions</h2>
<!-- /wp:heading -->

<!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:details -->
<details class="wp-block-details"><summary>Where is my data?</summary><!-- wp:paragraph -->
<p>In our building in Dayton, Ohio, with an encrypted copy in Chicago. Nowhere else.</p>
<!-- /wp:paragraph --></details>
<!-- /wp:details -->

<!-- wp:details -->
<details class="wp-block-details"><summary>Can I install what I want?</summary><!-- wp:paragraph -->
<p>Any PHP application, and Node on Rack and Row. No mail blasts, no mining.</p>
<!-- /wp:paragraph --></details>
<!-- /wp:details -->

<!-- wp:details -->
<details class="wp-block-details"><summary>What do you do about abuse?</summary><!-- wp:paragraph -->
<p>Write to abuse@example.com. A person reads it, on weekends too.</p>
<!-- /wp:paragraph --></details>
<!-- /wp:details -->

<!-- wp:details -->
<details class="wp-block-details"><summary>How do I leave?</summary><!-- wp:paragraph -->
<p>Download everything, close the account, done. We refund the full months left.</p>
<!-- /wp:paragraph --></details>
<!-- /wp:details --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="contact" class="wp-block-group alignfull has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Order, or ask something first</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Tell us what you run now and roughly how many visitors it gets.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>Phone: <a href="tel:+19375550188">(937) 555-0188</a>, 8:00 to 20:00 Eastern.<br>Status page, terms and privacy: link them here.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:wasp/contact-form {"messageLabel":"What do you want to host?","buttonText":"Send"} /--></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->
