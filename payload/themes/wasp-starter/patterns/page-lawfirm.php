<?php
/**
 * Title: Law firm: home
 * Slug: wasp-starter/page-lawfirm
 * Categories: wasp-pages
 * Block Types: core/post-content
 * Post Types: page
 */
if (!defined('ABSPATH')) { exit; }
?>
<!-- wp:group {"align":"full","className":"pad","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull pad has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading {"level":1,"fontSize":"huge"} -->
<h1 class="wp-block-heading has-huge-font-size">We read the clause you skipped</h1>
<!-- /wp:heading -->

<!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column {"width":"58%"} -->
<div class="wp-block-column" style="flex-basis:58%"><!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Let us read it before you sign it. In three working days you know what it says, what it could cost you, and what to ask for instead.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"42%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:42%"><!-- wp:buttons -->
<div class="wp-block-buttons"><!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="<?php echo esc_url(wasp_starter_page_url('contact')); ?>">Have a contract read</a></div>
<!-- /wp:button -->

<!-- wp:button {"className":"is-second"} -->
<div class="wp-block-button is-second"><a class="wp-block-button__link wp-element-button" href="<?php echo esc_url(wasp_starter_page_url('services')); ?>">What it costs</a></div>
<!-- /wp:button --></div>
<!-- /wp:buttons --></div>
<!-- /wp:column --></div>
<!-- /wp:columns -->

<!-- wp:columns {"className":"desk","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns desk"><!-- wp:column {"width":"62%"} -->
<div class="wp-block-column" style="flex-basis:62%"><!-- wp:group {"className":"contract","layout":{"type":"default"}} -->
<div class="wp-block-group contract"><!-- wp:paragraph -->
<p><strong>7. Term.</strong> This Agreement begins on the Effective Date and continues for thirty-six (36) months (the “Initial Term”).</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p><strong>8. Renewal.</strong> <mark>This Agreement shall renew for successive terms of thirty-six (36) months unless either party gives written notice of non-renewal not less than one hundred eighty (180) days before the end of the then-current term.</mark></p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p><strong>9. Fees.</strong> Provider may adjust the Fees once in each twelve (12) month period upon written notice to Customer.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:column -->

<!-- wp:column {"width":"38%"} -->
<div class="wp-block-column" style="flex-basis:38%"><!-- wp:group {"className":"margin-note","layout":{"type":"default"}} -->
<div class="wp-block-group margin-note"><!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Forget to write to them half a year ahead, and you pay for three more years.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>We would ask for one year, and thirty days’ notice.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">What people bring us</h2>
<!-- /wp:heading -->

<!-- wp:group {"className":"matters","layout":{"type":"default"}} -->
<div class="wp-block-group matters"><!-- wp:group {"className":"matter","layout":{"type":"default"}} -->
<div class="wp-block-group matter"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading"><a href="<?php echo esc_url(wasp_starter_page_url('services', 'contracts')); ?>">A contract or a lease</a></h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Read, marked up and explained on two pages. We can talk to the other side, or tell you what to say.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph {"className":"price"} -->
<p class="price">from $450</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"matter","layout":{"type":"default"}} -->
<div class="wp-block-group matter"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading"><a href="<?php echo esc_url(wasp_starter_page_url('services', 'property')); ?>">A house to buy or sell</a></h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>From the offer to the keys. We check the title and sit next to you at the closing.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph {"className":"price"} -->
<p class="price">$850</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"matter","layout":{"type":"default"}} -->
<div class="wp-block-group matter"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading"><a href="<?php echo esc_url(wasp_starter_page_url('services', 'estates')); ?>">A will, or an estate to settle</a></h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>A will while it is simple. Help for the family when it is not.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph {"className":"price"} -->
<p class="price">from $450</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"matter","layout":{"type":"default"}} -->
<div class="wp-block-group matter"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading"><a href="<?php echo esc_url(wasp_starter_page_url('services', 'work')); ?>">Trouble at work</a></h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>A severance offer, unpaid wages, a non-compete. Do not sign yet.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph {"className":"price"} -->
<p class="price">$150 to talk</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"verticalAlignment":"center","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns are-vertically-aligned-center"><!-- wp:column {"width":"42%"} -->
<div class="wp-block-column" style="flex-basis:42%"><!-- wp:image {"sizeSlug":"full","linkDestination":"none","className":"photo-place"} -->
<figure class="wp-block-image size-full photo-place"><img src="<?php echo esc_url(wasp_starter_asset('images/lawfirm-ao.svg')); ?>" alt="The initials A O"/></figure>
<!-- /wp:image --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"58%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:58%"><!-- wp:heading -->
<h2 class="wp-block-heading">You talk to the lawyer who does the work</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Two lawyers, Adaeze Okafor and Henrik Lindqvist, and Rosa Delgado, who runs the office and picks up the phone. Nobody hands your file to somebody you have not met.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>Each has a direct number: <a href="tel:+13125550131">(312) 555-0131</a> for contracts and property, <a href="tel:+13125550132">(312) 555-0132</a> for estates and work.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p><a href="<?php echo esc_url(wasp_starter_page_url('lawyers')); ?>">Meet them</a></p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"verticalAlignment":"center","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns are-vertically-aligned-center"><!-- wp:column {"width":"36%"} -->
<div class="wp-block-column" style="flex-basis:36%"><!-- wp:image {"sizeSlug":"full","linkDestination":"none","className":"photo-place"} -->
<figure class="wp-block-image size-full photo-place"><img src="<?php echo esc_url(wasp_starter_asset('photos/law-files.webp')); ?>" alt="A thick stack of files with orange and yellow notes between the pages"/></figure>
<!-- /wp:image --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"64%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:64%"><!-- wp:heading -->
<h2 class="wp-block-heading">The first meeting</h2>
<!-- /wp:heading -->

<!-- wp:list {"ordered":true,"className":"steps"} -->
<ol class="wp-block-list steps"><!-- wp:list-item -->
<li><strong>You send the paper.</strong> By mail or at the office. We check that we do not already act for the other side.</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li><strong>We read it, then we meet.</strong> Forty-five minutes, here or by video. $150, taken off the bill if we go on.</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li><strong>You get a page in writing.</strong> What we can do, what it costs, and whether you need us at all.</li>
<!-- /wp:list-item --></ol>
<!-- /wp:list --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"ink","textColor":"base","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull has-base-color has-ink-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">What we do not do</h2>
<!-- /wp:heading --></div>
<!-- /wp:column -->

<!-- wp:column {"width":"60%"} -->
<div class="wp-block-column" style="flex-basis:60%"><!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Criminal cases, immigration, personal injury and divorce. There are people who do nothing else and do it better. Call us and we give you two names, for free.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","className":"notice","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull notice has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:paragraph {"fontSize":"small"} -->
<p class="has-small-font-size">Attorney advertising. This site is general information, not legal advice, and reading it does not make you a client. Past results do not promise a similar outcome. Check the wording your own state bar requires before you publish.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->
