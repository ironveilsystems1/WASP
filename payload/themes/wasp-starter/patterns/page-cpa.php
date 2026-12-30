<?php
/**
 * Title: CPA firm
 * Slug: wasp-starter/page-cpa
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
<h1 class="wp-block-heading has-huge-font-size">Taxes done in March, not at midnight in April</h1>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Halvorsen Reyes CPAs prepares returns and keeps the books for families and small businesses. You get one accountant, a fixed fee, and a date.</p>
<!-- /wp:paragraph -->

<!-- wp:buttons -->
<div class="wp-block-buttons"><!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="#contact">Book a first call</a></div>
<!-- /wp:button -->

<!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="#dates">See the tax dates</a></div>
<!-- /wp:button --></div>
<!-- /wp:buttons --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"52%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:52%"><!-- wp:image {"sizeSlug":"full","linkDestination":"none"} -->
<figure class="wp-block-image size-full"><img src="<?php echo esc_url(wasp_starter_asset('images/cpa.svg')); ?>" alt="An adding machine with a paper tape"/></figure>
<!-- /wp:image --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="dates" class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column {"width":"34%"} -->
<div class="wp-block-column" style="flex-basis:34%"><!-- wp:heading -->
<h2 class="wp-block-heading">Dates that do not move</h2>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Federal due dates for calendar-year filers. When one falls on a weekend or a holiday, it moves to the next working day. We remind clients three weeks ahead.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column {"width":"66%"} -->
<div class="wp-block-column" style="flex-basis:66%"><!-- wp:table {"hasFixedLayout":false,"className":"dates"} -->
<figure class="wp-block-table dates"><table><thead><tr><th>Due</th><th>What</th></tr></thead><tbody><tr><td>January 31</td><td>W-2 forms to employees, 1099-NEC to contractors</td></tr><tr><td>March 15</td><td>Partnership and S corporation returns</td></tr><tr><td>April 15</td><td>Personal and C corporation returns, first estimated payment</td></tr><tr><td>June 15</td><td>Second estimated payment</td></tr><tr><td>September 15</td><td>Third estimated payment, extended partnership and S corporation returns</td></tr><tr><td>October 15</td><td>Extended personal returns</td></tr></tbody></table></figure>
<!-- /wp:table --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="services" class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">What we do, and what it costs</h2>
<!-- /wp:heading -->

<!-- wp:group {"layout":{"type":"grid","minimumColumnWidth":"20rem"}} -->
<div class="wp-block-group"><!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:group {"layout":{"type":"flex","flexWrap":"nowrap","justifyContent":"space-between"}} -->
<div class="wp-block-group"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Personal return</h3>
<!-- /wp:heading -->

<!-- wp:paragraph {"className":"price","fontSize":"large"} -->
<p class="price has-large-font-size">from $350</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:paragraph -->
<p>Wages, savings, a house, children. Includes the state return.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:group {"layout":{"type":"flex","flexWrap":"nowrap","justifyContent":"space-between"}} -->
<div class="wp-block-group"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Self-employed</h3>
<!-- /wp:heading -->

<!-- wp:paragraph {"className":"price","fontSize":"large"} -->
<p class="price has-large-font-size">from $650</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:paragraph -->
<p>Everything above, plus your business income and estimated payments.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:group {"layout":{"type":"flex","flexWrap":"nowrap","justifyContent":"space-between"}} -->
<div class="wp-block-group"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Business return</h3>
<!-- /wp:heading -->

<!-- wp:paragraph {"className":"price","fontSize":"large"} -->
<p class="price has-large-font-size">from $1,100</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:paragraph -->
<p>Partnership, S or C corporation, with a meeting to go through it.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:group {"layout":{"type":"flex","flexWrap":"nowrap","justifyContent":"space-between"}} -->
<div class="wp-block-group"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Monthly books</h3>
<!-- /wp:heading -->

<!-- wp:paragraph {"className":"price","fontSize":"large"} -->
<p class="price has-large-font-size">from $400 a month</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:paragraph -->
<p>Bank matched, bills entered, a one-page report by the tenth.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:group {"layout":{"type":"flex","flexWrap":"nowrap","justifyContent":"space-between"}} -->
<div class="wp-block-group"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Payroll</h3>
<!-- /wp:heading -->

<!-- wp:paragraph {"className":"price","fontSize":"large"} -->
<p class="price has-large-font-size">from $90 a month</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:paragraph -->
<p>Pay runs, filings and year-end forms for up to 25 people.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:group {"layout":{"type":"flex","flexWrap":"nowrap","justifyContent":"space-between"}} -->
<div class="wp-block-group"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">A letter from the IRS</h3>
<!-- /wp:heading -->

<!-- wp:paragraph {"className":"price","fontSize":"large"} -->
<p class="price has-large-font-size">first look free</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:paragraph -->
<p>Send it before you answer it. We read it and tell you what it means.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="bring" class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column {"width":"40%"} -->
<div class="wp-block-column" style="flex-basis:40%"><!-- wp:heading -->
<h2 class="wp-block-heading">Bring these, and one visit is enough</h2>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Missing something? Come anyway. We can start, and you send the rest through the client portal.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column {"width":"60%"} -->
<div class="wp-block-column" style="flex-basis:60%"><!-- wp:list {"className":"checks"} -->
<ul class="wp-block-list checks"><!-- wp:list-item -->
<li>Last year’s return, if we did not prepare it</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>W-2 and 1099 forms</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Mortgage interest and property tax statements</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Receipts for childcare and tuition</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Business income and costs, in any form you have them</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li>Bank details for the refund</li>
<!-- /wp:list-item --></ul>
<!-- /wp:list --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">The people who sign your return</h2>
<!-- /wp:heading -->

<!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:group {"className":"is-tag","backgroundColor":"field","layout":{"type":"default"}} -->
<div class="wp-block-group is-tag has-field-background-color has-background"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Ingrid Halvorsen, CPA</h3>
<!-- /wp:heading --></div>
<!-- /wp:group -->

<!-- wp:paragraph -->
<p>Businesses, partnerships and anyone who has just hired their first employee.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:group {"className":"is-tag","backgroundColor":"field","layout":{"type":"default"}} -->
<div class="wp-block-group is-tag has-field-background-color has-background"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Mateo Reyes, CPA</h3>
<!-- /wp:heading --></div>
<!-- /wp:group -->

<!-- wp:paragraph -->
<p>Families, rentals and people who work for themselves. Se habla español.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:group {"className":"is-tag","backgroundColor":"field","layout":{"type":"default"}} -->
<div class="wp-block-group is-tag has-field-background-color has-background"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Priya Nand</h3>
<!-- /wp:heading --></div>
<!-- /wp:group -->

<!-- wp:paragraph -->
<p>Monthly books and payroll. The voice you will hear most often.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="contact" class="wp-block-group alignfull has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Start with a short call</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Tell us what you need done and by when. We call back within one working day with a fee.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p><strong>Please do not send Social Security numbers, bank details or tax forms through this form.</strong> We give you a safe way to send them once we have spoken.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p><a href="tel:+16305550118">(630) 555-0118</a><br>22 Ledger Row, Suite 4, Naperville, IL 60540</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:wasp/contact-form {"showPhone":true,"messageLabel":"What do you need, and by when?","buttonText":"Ask for a call"} /--></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->
