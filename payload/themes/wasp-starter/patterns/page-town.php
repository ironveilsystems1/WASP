<?php
/**
 * Title: Local government
 * Slug: wasp-starter/page-town
 * Categories: wasp-pages
 * Block Types: core/post-content
 * Post Types: page
 * Viewport Width: 1360
 */
if (!defined('ABSPATH')) { exit; }
?>
<!-- wp:group {"align":"full","className":"hero","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull hero has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"verticalAlignment":"center","style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns are-vertically-aligned-center"><!-- wp:column {"verticalAlignment":"center","width":"50%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:50%"><!-- wp:heading {"level":1,"fontSize":"huge"} -->
<h1 class="wp-block-heading has-huge-font-size">What do you need to do today?</h1>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Welcome to the Town of Alder Bend. Most things can be started here and finished by phone.</p>
<!-- /wp:paragraph -->

<!-- wp:buttons -->
<div class="wp-block-buttons"><!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="#tasks">See all services</a></div>
<!-- /wp:button -->

<!-- wp:button -->
<div class="wp-block-button"><a class="wp-block-button__link wp-element-button" href="tel:+15185550110">Call the town hall</a></div>
<!-- /wp:button --></div>
<!-- /wp:buttons --></div>
<!-- /wp:column -->

<!-- wp:column {"verticalAlignment":"center","width":"50%"} -->
<div class="wp-block-column is-vertically-aligned-center" style="flex-basis:50%"><!-- wp:image {"sizeSlug":"full","linkDestination":"none"} -->
<figure class="wp-block-image size-full"><img src="<?php echo esc_url(wasp_starter_asset('images/town.svg')); ?>" alt="A small town with a clock tower and a water tower"/></figure>
<!-- /wp:image --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","className":"notice","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull notice has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column {"width":"16%"} -->
<div class="wp-block-column" style="flex-basis:16%"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Notice</h3>
<!-- /wp:heading --></div>
<!-- /wp:column -->

<!-- wp:column {"width":"84%"} -->
<div class="wp-block-column" style="flex-basis:84%"><!-- wp:paragraph -->
<p>Leaf collection starts Monday on streets north of the river. Put leaves at the curb, not in bags.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="tasks" class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Services</h2>
<!-- /wp:heading -->

<!-- wp:group {"layout":{"type":"grid","minimumColumnWidth":"20rem"}} -->
<div class="wp-block-group"><!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Pay a bill</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Water, property tax or a parking ticket. By mail, by phone or at the counter.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Report a problem</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Potholes, street lights, a fallen tree. For danger to life, call 911.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Apply for a permit</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Building, fences, events and street parties. Most take ten working days.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Trash and recycling</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Your collection day, what goes in which bin, and large items.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Records and certificates</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Birth, marriage and death certificates, and public records requests.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group -->

<!-- wp:group {"className":"price-row","layout":{"type":"default"}} -->
<div class="wp-block-group price-row"><!-- wp:heading {"level":3} -->
<h3 class="wp-block-heading">Vote</h3>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Where to vote, how to register, and dates, from the county clerk.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:group --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"quiet","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="meetings" class="wp-block-group alignfull has-quiet-background-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column {"width":"36%"} -->
<div class="wp-block-column" style="flex-basis:36%"><!-- wp:heading -->
<h2 class="wp-block-heading">Public meetings</h2>
<!-- /wp:heading -->

<!-- wp:paragraph -->
<p>Everyone may attend and speak. Agendas are posted three days before. Ask for a sign language interpreter five days ahead.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column {"width":"64%"} -->
<div class="wp-block-column" style="flex-basis:64%"><!-- wp:table {"hasFixedLayout":false,"className":"dates"} -->
<figure class="wp-block-table dates"><table><thead><tr><th>Meeting</th><th>When</th><th>Starts</th></tr></thead><tbody><tr><td>Town council</td><td>First and third Tuesday</td><td>7:00 pm</td></tr><tr><td>Planning board</td><td>Second Wednesday</td><td>6:30 pm</td></tr><tr><td>School committee</td><td>Last Thursday</td><td>7:00 pm</td></tr><tr><td>Budget hearing</td><td>Every October</td><td>6:00 pm</td></tr></tbody></table></figure>
<!-- /wp:table --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="departments" class="wp-block-group alignfull" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:heading -->
<h2 class="wp-block-heading">Departments</h2>
<!-- /wp:heading -->

<!-- wp:table {"hasFixedLayout":false,"className":"dates"} -->
<figure class="wp-block-table dates"><table><thead><tr><th>Department</th><th>Phone</th><th>Open</th></tr></thead><tbody><tr><td>Town clerk</td><td><a href="tel:+15185550111">(518) 555-0111</a></td><td>Monday to Friday, 8:30 to 4:30</td></tr><tr><td>Public works</td><td><a href="tel:+15185550112">(518) 555-0112</a></td><td>Monday to Friday, 7:00 to 3:30</td></tr><tr><td>Building and permits</td><td><a href="tel:+15185550113">(518) 555-0113</a></td><td>Tuesday and Thursday, 9:00 to 3:00</td></tr><tr><td>Police, not urgent</td><td><a href="tel:+15185550114">(518) 555-0114</a></td><td>Day and night</td></tr><tr><td>Library</td><td><a href="tel:+15185550115">(518) 555-0115</a></td><td>Tuesday to Saturday, 10:00 to 6:00</td></tr></tbody></table></figure>
<!-- /wp:table --></div>
<!-- /wp:group -->

<!-- wp:group {"align":"full","style":{"spacing":{"padding":{"top":"var:preset|spacing|80","bottom":"var:preset|spacing|80"}}},"backgroundColor":"field","textColor":"on-field","layout":{"type":"constrained","contentSize":"1200px"}} -->
<div id="access" class="wp-block-group alignfull has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:var(--wp--preset--spacing--80);padding-bottom:var(--wp--preset--spacing--80)"><!-- wp:columns {"style":{"spacing":{"blockGap":{"top":"var:preset|spacing|60","left":"var:preset|spacing|60"}}}} -->
<div class="wp-block-columns"><!-- wp:column -->
<div class="wp-block-column"><!-- wp:heading -->
<h2 class="wp-block-heading">Everyone can use this site</h2>
<!-- /wp:heading -->

<!-- wp:paragraph {"fontSize":"large"} -->
<p class="has-large-font-size">Something you cannot read, hear or use? Tell us what and on which page, and we give you the information another way within two working days.</p>
<!-- /wp:paragraph -->

<!-- wp:paragraph -->
<p>Town hall: <a href="tel:+15185550110">(518) 555-0110</a>. For relay service, dial 711.<br>clerk@example.org<br>1 Bridge Street, Alder Bend, NY 12000</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column -->

<!-- wp:column -->
<div class="wp-block-column"><!-- wp:wasp/contact-form {"messageLabel":"What went wrong, or what do you need?","buttonText":"Send to the clerk"} /-->

<!-- wp:paragraph {"fontSize":"small"} -->
<p class="has-small-font-size">Messages to the town may be public records.</p>
<!-- /wp:paragraph --></div>
<!-- /wp:column --></div>
<!-- /wp:columns --></div>
<!-- /wp:group -->
