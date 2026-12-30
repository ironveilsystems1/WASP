<?php
/**
 * Title: CPA firm: home
 * Slug: wasp-starter/page-accountant
 * Categories: wasp-pages
 * Block Types: core/post-content
 * Post Types: page
 */
if (!defined('ABSPATH')) { exit; }
?>
<!-- wp:group {"align":"full","className":"ledger","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull ledger has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"verticalAlignment":"center","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns are-vertically-aligned-center"><!-- wp:column {"width":"56%"} -->
<div class="wp-block-column" style="flex-basis:56%"><!-- wp:heading {"level":1,"fontSize":"huge"} -->
<h1 class="wp-block-heading has-huge-font-size">Your return, done before it is due</h1>
<!-- /wp:heading --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"44%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:44%"><!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Halvorsen Reyes prepares returns and keeps the books for families and small companies. One accountant, and a price before we start.</p>
<!-- /wp:paragraph -->

<!-- wp:buttons -->
<div class="wp-block-buttons"><!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="<?php echo esc_url(wasp_starter_page_url('contact')); ?>">Book a free 20-minute call</a></div>
<!-- /wp:button -->

<!-- wp:button {"className":"is-second"} -->
<div class="wp-block-button is-second"><a class="wp-block-button__link wp-element-button" href="<?php echo esc_url(wasp_starter_page_url('services')); ?>">See prices</a></div>
<!-- /wp:button --></div>
<!-- /wp:buttons --></div>
<!-- /wp:column --></div>
<!-- /wp:columns -->

<!-- wp:wasp/next-date {"count":4,"className":"printout"} /--></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","className":"strip","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"ink","textColor":"base","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull strip has-base-color has-ink-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:paragraph -->
<p><strong>Call</strong><br><a href="tel:+13125550118">(312) 555-0118</a></p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:paragraph -->
<p><strong>Open</strong><br>Monday to Friday, 8:30 to 5:30</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:paragraph -->
<p><strong>Already a client?</strong><br><a href="https://portal.example.com/">Send documents safely</a></p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Which one are you?</h2>
<!-- /wp:heading -->

<!-- wp:group {"className":"matters","layout":{"type":"default"}} -->
<div class="wp-block-group matters"><!-- wp:group {"className":"matter","layout":{"type":"default"}} -->
<div class="wp-block-group matter"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading"><a href="<?php echo esc_url(wasp_starter_page_url('services', 'personal')); ?>">I get a W-2</a></h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Wages, a house, children, some savings. One visit, or none: you can send everything.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph {"className":"price"} -->
<p class="price">$350</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"matter","layout":{"type":"default"}} -->
<div class="wp-block-group matter"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading"><a href="<?php echo esc_url(wasp_starter_page_url('services', 'self')); ?>">I work for myself</a></h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Your return with the business in it, and the four payments a year worked out for you.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph {"className":"price"} -->
<p class="price">$650</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"matter","layout":{"type":"default"}} -->
<div class="wp-block-group matter"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading"><a href="<?php echo esc_url(wasp_starter_page_url('services', 'company')); ?>">I have a company</a></h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Partnership, S corporation or C corporation, with the forms for each owner.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph {"className":"price"} -->
<p class="price">from $1,100</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"matter","layout":{"type":"default"}} -->
<div class="wp-block-group matter"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading"><a href="<?php echo esc_url(wasp_starter_page_url('services', 'books')); ?>">I want somebody to keep the books</a></h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Every month closed by the tenth. You see what came in, what went out and what to set aside.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph {"className":"price"} -->
<p class="price">$400 a month</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"verticalAlignment":"center","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns are-vertically-aligned-center"><!-- wp:column {"width":"38%"} -->
<div class="wp-block-column" style="flex-basis:38%"><!-- wp:image {"sizeSlug":"full","linkDestination":"none","className":"photo-place"} -->
<figure class="wp-block-image size-full photo-place"><img src="<?php echo esc_url(wasp_starter_asset('images/accountant-ih.svg')); ?>" alt="The initials I H"/></figure>
<!-- /wp:image --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"62%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:62%"><!-- wp:heading -->
<h2 class="wp-block-heading">Ingrid signs it, and Ingrid picks up</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">You get one accountant and keep them. Ingrid Halvorsen looks after companies, Mateo Reyes after families and people who work for themselves. If a letter comes from the IRS, they open it with you.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p><a href="<?php echo esc_url(wasp_starter_page_url('people')); ?>">The people here</a></p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"verticalAlignment":"center","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns are-vertically-aligned-center"><!-- wp:column {"width":"52%"} -->
<div class="wp-block-column" style="flex-basis:52%"><!-- wp:image {"sizeSlug":"full","linkDestination":"none","className":"photo-place"} -->
<figure class="wp-block-image size-full photo-place"><img src="<?php echo esc_url(wasp_starter_asset('photos/tax-form.webp')); ?>" alt="Two hands hold an empty tax form above a desk with a calculator and coffee"/></figure>
<!-- /wp:image --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"48%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:48%"><!-- wp:heading -->
<h2 class="wp-block-heading">Have these near for the first call</h2>
<!-- /wp:heading -->

<!-- wp:list {"className":"checks"} -->
<ul class="wp-block-list checks"><!-- wp:list-item -->
<li>Last year’s return</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Anything the IRS or the state sent you</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>What changed: a job, a house, a child, a company</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>The date you are worried about</li>
<!-- /wp:list-item --></ul>
<!-- /wp:list -->

<!-- wp:paragraph -->
<p>Missing one? Call anyway.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"ink","textColor":"base","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull has-base-color has-ink-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Twenty minutes, free, with an accountant</h2>
<!-- /wp:heading --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Not with a salesperson. At the end you know what it costs and when it is done.</p>
<!-- /wp:paragraph -->

<!-- wp:buttons -->
<div class="wp-block-buttons"><!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="<?php echo esc_url(wasp_starter_page_url('contact')); ?>">Pick a time</a></div>
<!-- /wp:button --></div>
<!-- /wp:buttons --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->
