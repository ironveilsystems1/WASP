<?php
/**
 * Title: Welcome page
 * Slug: wasp-starter/page-welcome
 * Categories: wasp-pages
 * Inserter: no
 */
if (!defined('ABSPATH')) { exit; }
?>
<!-- wp:group {"align":"full","className":"hero wasp-welcome","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull hero wasp-welcome has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"verticalAlignment":"center","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns are-vertically-aligned-center"><!-- wp:column {"verticalAlignment":"center","width":"46%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:46%"><!-- wp:heading {"level":1,"fontSize":"huge"} -->
<h1 class="wp-block-heading has-huge-font-size">Your site is up. Now make it yours.</h1>
<!-- /wp:heading -->

<!-- wp:buttons -->
<div class="wp-block-buttons"><!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="/wp-admin/themes.php?page=wasp-designs">Choose a design</a></div>
<!-- /wp:button -->

<!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="#built-in">What is built in</a></div>
<!-- /wp:button --></div>
<!-- /wp:buttons --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"54%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:54%"><!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">This is WASP Starter, the theme every new WASP site begins with. It is here because a good website should not depend on having a designer, a yearly licence or a page builder full of add-ons. Pick a design, replace our words with yours, and you have a complete site made only of WordPress’s own blocks. That means less to learn, less to pay for, and less for anyone to break into.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>It is also the safety net. If another theme ever goes missing, WordPress falls back to this one and the site stays up. So keep it, even when you use something else.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="designs" class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Ten designs, ready to fill in</h2>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Sign in, then click one to see it with your own site’s address. Nothing changes until you choose “Use this design”.</p>
<!-- /wp:paragraph -->

<!-- wp:group {"className":"designs","layout":{"type":"grid","minimumColumnWidth":"13rem"}} -->
<div class="wp-block-group designs"><!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:image {"sizeSlug":"full","linkDestination":"custom"} -->
<figure class="wp-block-image size-full"><a href="/?wasp_design=accountant"><img src="<?php echo esc_url(wasp_starter_asset('designs/cpa.webp')); ?>" alt="The design CPA firm"/></a></figure>
<!-- /wp:image -->

<!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">CPA firm</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Tax dates, what to bring, services and fees.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:image {"sizeSlug":"full","linkDestination":"custom"} -->
<figure class="wp-block-image size-full"><a href="/?wasp_design=lawfirm"><img src="<?php echo esc_url(wasp_starter_asset('designs/law.webp')); ?>" alt="The design Law firm"/></a></figure>
<!-- /wp:image -->

<!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Law firm</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Areas of practice, how a first meeting goes, and the notices a firm needs.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:image {"sizeSlug":"full","linkDestination":"custom"} -->
<figure class="wp-block-image size-full"><a href="/?wasp_design=school"><img src="<?php echo esc_url(wasp_starter_asset('designs/school.webp')); ?>" alt="The design School"/></a></figure>
<!-- /wp:image -->

<!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">School</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>This week, absences, bell times and lunch for busy parents.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:image {"sizeSlug":"full","linkDestination":"custom"} -->
<figure class="wp-block-image size-full"><a href="/?wasp_design=town"><img src="<?php echo esc_url(wasp_starter_asset('designs/town.webp')); ?>" alt="The design Local government"/></a></figure>
<!-- /wp:image -->

<!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Local government</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Tasks first: pay, report, apply, attend a meeting.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:image {"sizeSlug":"full","linkDestination":"custom"} -->
<figure class="wp-block-image size-full"><a href="/?wasp_design=pantry"><img src="<?php echo esc_url(wasp_starter_asset('designs/nonprofit.webp')); ?>" alt="The design Non-profit"/></a></figure>
<!-- /wp:image -->

<!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Non-profit</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>One door for people who need help, one for people who give it.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:image {"sizeSlug":"full","linkDestination":"custom"} -->
<figure class="wp-block-image size-full"><a href="/?wasp_design=personal"><img src="<?php echo esc_url(wasp_starter_asset('designs/personal.webp')); ?>" alt="The design Personal site"/></a></figure>
<!-- /wp:image -->

<!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Personal site</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Who you are, what you are doing now and what you wrote.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:image {"sizeSlug":"full","linkDestination":"custom"} -->
<figure class="wp-block-image size-full"><a href="/?wasp_design=resume"><img src="<?php echo esc_url(wasp_starter_asset('designs/resume.webp')); ?>" alt="The design Resume"/></a></figure>
<!-- /wp:image -->

<!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Resume</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>One page that also prints well.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:image {"sizeSlug":"full","linkDestination":"custom"} -->
<figure class="wp-block-image size-full"><a href="/?wasp_design=msp"><img src="<?php echo esc_url(wasp_starter_asset('designs/msp.webp')); ?>" alt="The design IT provider / MSP"/></a></figure>
<!-- /wp:image -->

<!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">IT provider / MSP</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Response times, plans and what the first month looks like.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:image {"sizeSlug":"full","linkDestination":"custom"} -->
<figure class="wp-block-image size-full"><a href="/?wasp_design=hosting"><img src="<?php echo esc_url(wasp_starter_asset('designs/hosting.webp')); ?>" alt="The design Hosting company"/></a></figure>
<!-- /wp:image -->

<!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Hosting company</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Plans side by side, and what happens when something breaks.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:image {"sizeSlug":"full","linkDestination":"custom"} -->
<figure class="wp-block-image size-full"><a href="/?wasp_design=shop"><img src="<?php echo esc_url(wasp_starter_asset('designs/shop.webp')); ?>" alt="The design Local shop"/></a></figure>
<!-- /wp:image -->

<!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Local shop</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Prices, opening hours and a phone number people can find.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="built-in" class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Built in, so you do not need a plugin for it</h2>
<!-- /wp:heading -->

<!-- wp:group {"layout":{"type":"grid","minimumColumnWidth":"20rem"}} -->
<div class="wp-block-group"><!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Smaller images</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Upload photos straight from your phone or camera. WASP saves them as WebP in several sizes, so visitors download a fraction of the original. The original is kept. <a href="https://github.com/ironveilsystems1/WASP/blob/main/docs/reference/site-features.md#webp">How it works</a></p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">A contact form</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Drag the block “WASP contact form” into any page. Messages reach you by email, and nothing is stored on the site. <a href="https://github.com/ironveilsystems1/WASP/blob/main/docs/reference/site-features.md#contact-forms">More about forms</a></p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Google and sharing</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Every page has a box for its title, description and picture. The sitemap is made for you. <a href="https://github.com/ironveilsystems1/WASP/blob/main/docs/reference/seo.md">Search engines</a></p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Safer sign-in</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Password guessing is slowed down and blocked, and WASP can require a second step for administrators. <a href="https://github.com/ironveilsystems1/WASP/blob/main/docs/reference/login.md">Signing in</a></p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Quiet by default</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Comments are off, so there is no comment spam. There is a maintenance page for when you need it. <a href="https://github.com/ironveilsystems1/WASP/blob/main/docs/reference/site-features.md">Site features</a></p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Plugins go in by the side door</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>You cannot add plugins or themes from this screen. That is on purpose: a stolen password must not be enough to install code. <a href="https://github.com/ironveilsystems1/WASP/blob/main/docs/reference/plugins-and-themes.md">How to add one</a></p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"ink","textColor":"base","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="support" class="wp-block-group alignfull has-base-color has-ink-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Want to know more?</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Each small WASP plugin does one job, and there is a page that says which and why. <a href="https://github.com/ironveilsystems1/WASP/blob/main/docs/reference/starter-theme.md#what-each-wasp-plugin-does">What each WASP plugin does</a></p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:paragraph -->
<p>WASP is free and open. It is made by <a href="https://ironveil.systems">IronVeil Systems</a>, for people who need a safe website and do not have a big budget. If it helped, a coffee keeps it going.</p>
<!-- /wp:paragraph -->

<!-- wp:buttons -->
<div class="wp-block-buttons"><!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="https://ironveil.systems">IronVeil Systems</a></div>
<!-- /wp:button -->

<!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="https://ko-fi.com/ironveilsystems">Support WASP on Ko-fi</a></div>
<!-- /wp:button --></div>
<!-- /wp:buttons --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->
