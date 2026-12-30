<?php
/**
 * Title: Non-profit: get food
 * Slug: wasp-starter/page-pantry-food
 * Categories: wasp-pages
 * Block Types: core/post-content
 * Post Types: page
 */
if (!defined('ABSPATH')) { exit; }
?>
<!-- wp:group {"align":"full","className":"street page-top","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull street page-top has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading {"level":1,"fontSize":"huge"} -->
<h1 class="wp-block-heading has-huge-font-size">Come as you are, take what you need</h1>
<!-- /wp:heading -->

<!-- wp:wasp/open-today {"hours":"Tuesday | 10:00 to 1:00\nThursday | 4:00 to 7:30\nSaturday | 9:00 to 12:00","fontSize":"large"} /-->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">88 Ferry Lane, side door with the green light. You do not need papers, and we do not ask about immigration, work or why.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">When we are open</h2>
<!-- /wp:heading -->

<!-- wp:table {"hasFixedLayout":false,"className":"hours"} -->
<figure class="wp-block-table hours"><table><tbody><tr><td>Tuesday</td><td>10:00 to 1:00</td></tr><tr><td>Thursday</td><td>4:00 to 7:30</td></tr><tr><td>Saturday</td><td>9:00 to 12:00</td></tr></tbody></table></figure>
<!-- /wp:table --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">The first time</h2>
<!-- /wp:heading -->

<!-- wp:list {"ordered":true,"className":"steps"} -->
<ol class="wp-block-list steps"><!-- wp:list-item -->
<li><strong>Come in at the side door.</strong> Say hello. We ask for a first name and how many people you cook for.</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li><strong>Take a cart and choose.</strong> Someone walks along if you like.</li>
<!-- /wp:list-item -->

<!-- wp:list-item -->
<li><strong>Come back next week.</strong> Once a week, for as long as you need.</li>
<!-- /wp:list-item --></ol>
<!-- /wp:list --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"verticalAlignment":"center","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns are-vertically-aligned-center"><!-- wp:column {"width":"46%"} -->
<div class="wp-block-column" style="flex-basis:46%"><!-- wp:image {"sizeSlug":"full","linkDestination":"none","className":"photo-place"} -->
<figure class="wp-block-image size-full photo-place"><img src="<?php echo esc_url(wasp_starter_asset('photos/vegetables.webp')); ?>" alt="Carrots, cucumbers, peppers and beans in bowls and baskets"/></figure>
<!-- /wp:image --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"54%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:54%"><!-- wp:heading -->
<h2 class="wp-block-heading">On the shelves</h2>
<!-- /wp:heading -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Always</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Rice, pasta, beans, flour, oil, milk, eggs, bread.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Most weeks</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Chicken, apples, onions, greens, frozen vegetables.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Ask us</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Diapers, formula, halal and kosher food, food without gluten, cat and dog food.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Good to know</h2>
<!-- /wp:heading -->

<!-- wp:group {"layout":{"type":"default"}} -->
<div class="wp-block-group"><!-- wp:details -->
<details class="wp-block-details"><summary>I cannot come during these hours.</summary><!-- wp:paragraph -->
<p>Call us. A friend can pick up for you, or a driver brings a bag on Saturday.</p>
<!-- /wp:paragraph --></details>
<!-- /wp:details -->

<!-- wp:details -->
<details class="wp-block-details"><summary>Is somebody going to see me?</summary><!-- wp:paragraph -->
<p>The side door is on the lane, not on the street. There is no line outside.</p>
<!-- /wp:paragraph --></details>
<!-- /wp:details -->

<!-- wp:details -->
<details class="wp-block-details"><summary>Do you speak my language?</summary><!-- wp:paragraph -->
<p>English, Spanish and Polish at most openings. For others we call an interpreter.</p>
<!-- /wp:paragraph --></details>
<!-- /wp:details -->

<!-- wp:details -->
<details class="wp-block-details"><summary>I need food today and you are closed.</summary><!-- wp:paragraph -->
<p>Dial 211, day or night. They know who is open near you.</p>
<!-- /wp:paragraph --></details>
<!-- /wp:details --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"ink","textColor":"base","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull has-base-color has-ink-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Call first if you like</h2>
<!-- /wp:heading --></div>
<!-- /wp:column -->

<!-- wp:column {"width":"60%"} -->
<div class="wp-block-column" style="flex-basis:60%"><!-- wp:paragraph {"fontSize":"x-large"} -->
<p class="has-x-large-font-size"><strong><a href="tel:+17735550164">(773) 555-0164</a></strong></p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>Leave a message when we are closed. Dolores calls back the next morning.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->
