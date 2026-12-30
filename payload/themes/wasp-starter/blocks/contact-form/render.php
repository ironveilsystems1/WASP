<?php
/**
 * The contact form as visitors get it. Posts to WASP's contact handler
 * (mu-plugins/05-wasp-contact.php), which decides the recipient itself.
 *
 * No nonce: the handler does not ask for one, and in a cached page it would
 * go stale and refuse real visitors.
 *
 * @var array $attributes
 */
if (!defined('ABSPATH')) { exit; }

$in_editor = defined('REST_REQUEST') && REST_REQUEST;
$ready     = function_exists('wasp_contact_handle');
if (!$ready && !$in_editor && !current_user_can('edit_posts')) { return; }

$text = function ($key, $default) use ($attributes) {
    $v = trim((string) ($attributes[$key] ?? ''));
    return $v === '' ? $default : $v;
};
$path = (string) wp_parse_url((string) get_permalink(), PHP_URL_PATH);
$path = $path !== '' ? $path : '/';

$note = '';
if (!$ready) {
    $note = 'This site has no WASP contact handler, so the form cannot send. Visitors do not see it.';
} elseif (!$in_editor && isset($_GET['sent']) && is_string($_GET['sent'])) {
    $say = array(
        '1'       => $text('thanksText', 'Thank you. Your message was sent.'),
        'slow'    => 'You sent a message a moment ago. Wait five minutes, then send the next one.',
        'invalid' => 'Not sent. Fill in your name, a working email address and a message.',
        'error'   => 'Not sent: the mail server did not answer. Please call us.',
    );
    $note = $say[$_GET['sent']] ?? '';
}
?>
<div <?php echo get_block_wrapper_attributes(array('class' => 'contact-form', 'id' => 'contact-form')); ?>>
<?php if ($note !== '') : ?>
<p class="form-note" role="status"><?php echo esc_html($note); ?></p>
<?php endif; ?>
<form action="<?php echo esc_url(admin_url('admin-post.php')); ?>" method="post">
<input type="hidden" name="action" value="wasp_contact">
<input type="hidden" name="return" value="<?php echo esc_attr($path . '#contact-form'); ?>">
<div class="leave-empty" aria-hidden="true"><label>Leave this empty <input type="text" name="website" tabindex="-1" autocomplete="off"></label></div>
<label>Your name <input type="text" name="name" autocomplete="name" required></label>
<label>Email <input type="email" name="email" autocomplete="email" required></label>
<?php if (!empty($attributes['showPhone'])) : ?>
<label>Phone, if you prefer a call <input type="tel" name="phone" autocomplete="tel"></label>
<?php endif; ?>
<label><?php echo esc_html($text('messageLabel', 'Message')); ?> <textarea name="message" rows="5" required></textarea></label>
<button type="submit" class="wp-element-button"><?php echo esc_html($text('buttonText', 'Send message')); ?></button>
</form>
</div>
