<?php
/**
 * Title: Header with the menu of the design in use
 * Slug: wasp-starter/header
 * Categories: header
 * Block Types: core/template-part/header
 */
if (!defined('ABSPATH')) { exit; }
$menu = wasp_starter_design() ? wasp_starter_designs()[wasp_starter_design()][3]
    : array('designs' => 'Designs', 'built-in' => 'Built in', 'support' => 'About WASP');
?>
<!-- wp:group {"align":"full","className":"site-head","backgroundColor":"field","textColor":"on-field","style":{"spacing":{"padding":{"top":"1rem","bottom":"1rem"}}},"layout":{"type":"constrained","contentSize":"1200px"}} -->
<div class="wp-block-group alignfull site-head has-on-field-color has-field-background-color has-text-color has-background" style="padding-top:1rem;padding-bottom:1rem"><!-- wp:group {"layout":{"type":"flex","flexWrap":"wrap","justifyContent":"space-between"}} -->
<div class="wp-block-group"><!-- wp:site-title {"level":0,"style":{"typography":{"fontWeight":"800","fontSize":"1.625rem","lineHeight":"1.1"},"elements":{"link":{"color":{"text":"var:preset|color|on-field"}}}}} /-->

<!-- wp:navigation {"overlayMenu":"never","style":{"typography":{"fontWeight":"600"},"spacing":{"blockGap":"1.5rem"}}} -->
<?php foreach ($menu as $id => $label) : ?>
<!-- wp:navigation-link <?php echo wp_json_encode(array('label' => $label, 'url' => (wasp_starter_preview() ? '' : '/') . '#' . $id, 'kind' => 'custom')); ?> /-->
<?php endforeach; ?>
<!-- /wp:navigation --></div>
<!-- /wp:group --></div>
<!-- /wp:group -->
