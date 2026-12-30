<?php
/**
 * Title: IT provider / MSP
 * Slug: wasp-starter/page-msp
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
<h1 class="wp-block-heading has-huge-font-size">Your computers should be the boring part</h1>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Northlight IT looks after the machines, mail and backups of offices with 5 to 100 people. You call a number, and somebody who knows your office picks up.</p>
<!-- /wp:paragraph -->

<!-- wp:buttons -->
<div class="wp-block-buttons"><!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="#contact">Talk to us</a></div>
<!-- /wp:button -->

<!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="#plans">See the plans</a></div>
<!-- /wp:button --></div>
<!-- /wp:buttons --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"52%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:52%"><!-- wp:image {"sizeSlug":"full","linkDestination":"none"} -->
<figure class="wp-block-image size-full"><img src="<?php echo esc_url(wasp_starter_asset('images/msp.svg')); ?>" alt="A laptop connected to a server cabinet"/></figure>
<!-- /wp:image --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="watch" class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">What we do every day, so you do not have to</h2>
<!-- /wp:heading -->

<!-- wp:group {"layout":{"type":"grid","minimumColumnWidth":"20rem"}} -->
<div class="wp-block-group"><!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Help desk</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>People, not a ticket robot. Screen sharing within minutes, on site when it needs hands.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Updates</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Windows, browsers and the programs in between, tested first, installed at night.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Backups</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Every night, one copy elsewhere, and a real restore four times a year.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Mail and accounts</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>New people working on their first morning. Old accounts closed the day they leave.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Security</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Two-step sign-in, blocked attachments, and someone who looks at the alerts.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Buying</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>We tell you what you need and what you do not. No commission from suppliers.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">How fast we answer</h2>
<!-- /wp:heading -->

<!-- wp:table {"hasFixedLayout":false,"className":"dates"} -->
<figure class="wp-block-table dates"><table><thead><tr><th>What happened</th><th>A person replies in</th><th>Fixed</th></tr></thead><tbody><tr><td>Nobody can work</td><td>15 minutes</td><td>Until it is fixed, day or night</td></tr><tr><td>One person cannot work</td><td>1 hour</td><td>Same working day</td></tr><tr><td>Something is annoying</td><td>4 hours</td><td>Within three working days</td></tr><tr><td>A question or a new laptop</td><td>1 working day</td><td>On a date we agree</td></tr></tbody></table></figure>
<!-- /wp:table -->

<!-- wp:paragraph {"fontSize":"small"} -->
<p class="has-small-font-size">Sample targets. Put in what you can keep, every week of the year.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="plans" class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Plans</h2>
<!-- /wp:heading -->

<!-- wp:columns {"className":"plans","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns plans"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Watch</h3>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"x-large"} -->
<p class="has-x-large-font-size">$35 a person</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>For offices with their own IT person.</p>
<!-- /wp:paragraph -->

<!-- wp:list {"className":"checks"} -->
<ul class="wp-block-list checks"><!-- wp:list-item -->
<li>Updates and monitoring</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Backups checked daily</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Monthly report on one page</li>
<!-- /wp:list-item --></ul>
<!-- /wp:list --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Care</h3>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"x-large"} -->
<p class="has-x-large-font-size">$85 a person</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>What most offices choose.</p>
<!-- /wp:paragraph -->

<!-- wp:list {"className":"checks"} -->
<ul class="wp-block-list checks"><!-- wp:list-item -->
<li>Everything in Watch</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Unlimited help desk</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Mail, accounts and new starters</li>
<!-- /wp:list-item --></ul>
<!-- /wp:list --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Care and guard</h3>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"x-large"} -->
<p class="has-x-large-font-size">$125 a person</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>For health, finance and legal.</p>
<!-- /wp:paragraph -->

<!-- wp:list {"className":"checks"} -->
<ul class="wp-block-list checks"><!-- wp:list-item -->
<li>Everything in Care</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Security alerts watched day and night</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Yearly review with your insurer’s questions</li>
<!-- /wp:list-item --></ul>
<!-- /wp:list --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="start" class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column {"width":"38%"} -->
<div class="wp-block-column" style="flex-basis:38%"><!-- wp:heading -->
<h2 class="wp-block-heading">The first month</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Your old provider gets a polite letter from us. You do not have to make that call.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column {"width":"62%"} -->
<div class="wp-block-column" style="flex-basis:62%"><!-- wp:list {"ordered":true,"className":"steps"} -->
<ol class="wp-block-list steps"><!-- wp:list-item -->
<li><strong>Week 1.</strong> We list every machine, account and password, and who has them.</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li><strong>Week 2.</strong> Backups first, before we touch anything else.</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li><strong>Week 3.</strong> Updates and two-step sign-in, a few people at a time.</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li><strong>Week 4.</strong> You get a page that says what we found, what we fixed, and what can wait.</li>
<!-- /wp:list-item --></ol>
<!-- /wp:list --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="contact" class="wp-block-group alignfull has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Tell us what is annoying</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">How many people, and what keeps going wrong? We reply the same working day.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>Already a client? Call <a href="tel:+14805550174">(480) 555-0174</a>. It is faster.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p><strong>Never send a password through this form.</strong></p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:wasp/contact-form {"showPhone":true,"messageLabel":"What keeps going wrong?","buttonText":"Talk to us"} /--></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->
