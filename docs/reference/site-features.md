# Site features: forms, downloads, options

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Contact forms

A contact handler ships as an mu-plugin. It takes a form POST, emails it
through the site's mail path (the relay, or the client's own server: see
[the site's mail through the client's own server](email.md#the-sites-mail-through-the-clients-own-server)),
and stores nothing.

**It is here so you do not install a contact-form plugin.** The usual options
are tens of thousands of lines, an admin UI, a database table of submissions
and a supply-chain dependency, to accomplish "take three fields and email
them". They are also over-represented in WordPress vulnerability disclosures,
because they accept unauthenticated input by definition and sit on millions of
sites. This is ninety lines with no admin screen, and being an mu-plugin it
cannot be deactivated from wp-admin.

### The block (10.86)

In the block editor, drag in **WASP contact form**. It works with every theme, and
needs none of the HTML below. [Its settings](starter-theme.md#the-contact-form-block)

### Using it with any form

Three things, whatever markup you are using — a page-builder HTML module, a
theme template, hand-written HTML:

```html
<form method="post" action="/wp-admin/admin-post.php">
  <input type="hidden" name="action" value="wasp_contact">

  <!-- honeypot: bots fill it, people never see it -->
  <input type="text" name="website" tabindex="-1" autocomplete="off"
         style="position:absolute;left:-9999px" aria-hidden="true">

  <input name="name">
  <input name="email" type="email">
  <textarea name="message"></textarea>
  <button type="submit">Send</button>
</form>
```

**Nothing goes on the button.** A submit button needs no code, no JavaScript
and no handler attribute — `type="submit"` is the whole requirement. The
`<form>` element carries the configuration; the button only triggers it. This
is worth stating because form plugins condition people to expect a shortcode or
an onclick somewhere, and there is nothing to add here.

Three things do the work: the **action URL** points at WordPress's handler
entry point, the **hidden `action` field** selects which handler runs
(`wasp_contact`), and the **honeypot** catches bots.

### When NOT to use this

**If you are using your page builder's own contact module, do not use this.**
Divi's Contact Form module, and the equivalents in Elementor and Beaver
Builder, already handle submission and already send through `wp_mail()` — so
they already use this VM's relay without any of the above. Wiring both up would
give you two handlers for one form.

This handler is for **hand-written HTML forms**: a design pasted into a Code
module, a custom theme template, a static build brought into WordPress. That is
exactly the case where a page builder gives you no submission handling and the
usual answer is to install a plugin.

### What happens after Send

The browser posts to `admin-post.php`, WordPress dispatches on the `action`
value, the handler validates and emails, then redirects back to the site root
with a status parameter:

| Redirect | Meaning |
|---|---|
| `/?sent=1` | Delivered, or a bot hit the honeypot |
| `/?sent=invalid` | A required field was missing or the email was malformed |
| `/?sent=slow` | Rate limited — same address within five minutes (a download form: ten an hour) |
| `/?sent=error` | `wp_mail()` failed; check the relay and the log |

**The visitor sees no confirmation unless you add one.** They land back on the
homepage and the page looks unchanged, which reads as nothing having happened.
The mail sends either way, but a form that gives no feedback gets submitted
three times. Somewhere on the page:

```html
<div id="sent-ok" style="display:none">Thanks — we will reply shortly.</div>
<script>
  if (location.search.indexOf('sent=1') > -1) {
    document.getElementById('sent-ok').style.display = 'block';
  }
</script>
```

Or send it somewhere else: a dedicated thank-you page is better for conversion
tracking and needs no JavaScript. From the form itself (10.37), a path on this
site; another host, `//host` or a full URL is ignored and the home page used:

```html
<input type="hidden" name="return" value="/thank-you/">
```

Or for every form, in PHP:

```php
add_filter('wasp_contact_redirect', function () {
    return home_url('/thank-you/');
});
```

**Extra fields need no code change.** Anything the form posts beyond the known
three appears in the email automatically, so adding `company` or `budget` to
the markup is all that is required.

If your field names differ — a form you did not write, or a translated theme:

```php
add_filter('wasp_contact_fields', function ($f) {
    return array('name' => 'your_name', 'email' => 'your_email',
                 'message' => 'enquiry');
});
```

To send somewhere other than the site's admin address, in `wp-config.php`:

```php
define('WASP_CONTACT_TO', 'sales@example.com');
```

### The rule that makes it safe

**The recipient is decided server-side and never read from the request.**

A handler that emails whatever address the form supplies is an open relay:
anyone can POST to it and have your server send mail to anybody, carrying your
domain's reputation. That is how a contact form becomes a spam cannon and a
domain lands on a blocklist. Here the recipient comes from `admin_email`, a
constant in `wp-config.php`, or a PHP filter — all of which need server access.
Nothing in `$_POST` can redirect mail.

### What it deliberately does not do

**No CSRF nonce**, because a nonce must be generated in PHP at render time and
these forms often live in page-builder HTML modules that do not execute PHP.
The realistic threat to a contact form is spam, not forgery — an attacker gains
nothing by making you email yourself — so a honeypot and a five-minute
per-address rate limit are the proportionate controls.

If your form *is* rendered by PHP, add `wp_nonce_field('wasp_contact')` to it.
The handler verifies a nonce when one is present, so that strengthens the form
with no change here.

**No storage.** Emailed, never written to the database. Nothing to breach,
nothing to export under a subject access request, no admin screen to secure.

**No file uploads.** An unauthenticated upload endpoint is a materially
different risk from an unauthenticated text endpoint.

### Downloads behind a form

The job Gravity Forms and similar plugins are often installed for: a visitor
leaves their name and email and gets a brochure, a guide or a price list in
return. The contact handler does it with one more field in the form.

```sh
doas wp-downloads.sh add /tmp/brochure-2026.pdf   # offer a file, print the form
doas wp-downloads.sh list                         # what is offered
doas wp-downloads.sh form brochure-2026.pdf       # the form again
doas wp-downloads.sh check                        # prove it cannot be had without the form
doas wp-downloads.sh remove brochure-2026.pdf
```

```html
<form method="post" action="/wp-admin/admin-post.php">
  <input type="hidden" name="action" value="wasp_contact">
  <input type="hidden" name="download" value="brochure-2026.pdf">
  <input type="text" name="website" tabindex="-1" autocomplete="off"
         style="position:absolute;left:-9999px" aria-hidden="true">
  <label>Name <input name="name" required></label>
  <label>Email <input name="email" type="email" required></label>
  <button type="submit">Download</button>
</form>
```

**What happens.**

- The lead is emailed to the site's contact address, as an enquiry is,
  subject `Download: brochure-2026.pdf by <name>`. Any other field (company,
  role, a message) comes with it.
- The visitor is sent straight to a link that serves the file. The browser
  saves it and they stay on the page.
- A message is optional on such a form; name and a real email address are
  required.

**Where the files live.** `wp-content/wasp-downloads/`, put there by
`wp-downloads.sh add`.

- Its `.htaccess` refuses every direct request, so a file there has no public
  address. It cannot be found, guessed or passed around; it is had only
  through the form.
- The handler refuses to hand anything out while that `.htaccess` is missing.
- `wp-downloads.sh check` asks Apache for a file directly, as a stranger
  would, and expects 403.

**The link.**

- Signed with the site's own secret over the file name and an expiry, so
  neither can be changed.
- Stops working after an hour (`define('WASP_DOWNLOAD_TTL', 7200);` in
  `wp-config.php` for two).
- An expired link sends the visitor back with `?download=expired`, to fill
  the form again.

**The rules on the file.**

- A plain name of letters, digits, `.`, `_` and `-`.
- A document, archive, media or image type: `pdf zip docx doc xlsx xls pptx
  ppt odt ods odp epub txt csv rtf mp3 m4a mp4 png jpg jpeg gif webp`.
- A regular file in that folder: no paths, no symlinks, never `.php`. The
  signature does not change this.
- `wp-downloads.sh add ... --as <name>` renames a file on the way in.

**Not emailed to the visitor.** Sending the link to the address typed into
the form would let anyone make the site mail anybody: the open relay the rule
above exists to prevent. The link is given on screen instead.

**Limits.**

- Ten downloads an hour per address. This is counted apart from the
  five-minute enquiry limit, so taking two brochures is fine.
- `define('WASP_DOWNLOAD_NOTIFY', false);` stops the lead email. The file is
  still served.
- If the relay is down the visitor still gets the file; the lead is logged
  as `lead=FAILED`.

**Moving from Gravity Forms.**

1. Find the files the old form handed out. They are usually in the Media
   Library, which means they were public all along at
   `wp-content/uploads/...`.
2. Copy each one up and offer it with `wp-downloads.sh add`.
3. Replace the Gravity Forms form on the page with the snippet it prints.
4. Delete the old copy from the Media Library (`add` reminds you), then
   deactivate Gravity Forms.

Gravity Forms keeps every entry in the database; WASP keeps none: your mailbox
is the record. If the old entries matter, export them from Gravity Forms
before it goes.

| Redirect | Meaning |
|---|---|
| link to the file | Delivered |
| `?sent=invalid` | Name or email missing, or the form names a file that is not offered |
| `?download=expired` | The link is over an hour old: fill the form again |
| `?download=invalid` | The link was changed |
| `?download=missing` | The file was removed, or the folder is open to direct requests (see the log) |

### If it stops working

Every send and failure is logged with the `[wasp-contact]` tag (downloads:
`[wasp-download]`, each link issued and each file served), so the absence of
those lines is itself the signal:

```sh
doas grep -E 'wasp-contact|wasp-download' /home/wpuser/wp/logs/php-errors.log | tail
doas wp-mail.sh doctor          # the relay itself
```

One failure mode worth knowing: the rate limit keys on `REMOTE_ADDR`. Behind a
reverse proxy that is only the real client if `mod_remoteip` is working — check
with `wp-hardening.sh proxy-check`. If it is not, every visitor shares one
bucket and a single submission blocks everyone for five minutes.

## Site options: comments, WebP, form submissions, a maintenance page, statistics

Four things a WordPress site usually gets from four plugins (Disable Comments,
an image converter, a maintenance-mode plugin, an analytics plugin): four
admin screens, four update streams, four entries in the vulnerability
databases, for what comes to a few filters. WASP does them with one
mu-plugin, `10-wasp-site.php`, and one tool on the VM, `wasp-site.sh`.

```sh
doas wasp-site.sh status                       # all four, as they are now
doas wasp-site.sh comments off                 # or: comments on
doas wasp-site.sh webp on                      # or: webp off
doas wasp-site.sh maintenance on --message "New menu Friday. Back at noon." --until 2h
doas wasp-site.sh maintenance off
doas wasp-site.sh maintenance preview          # the address that shows it to you
doas wasp-site.sh analytics umami https://stats.example.com/script.js 94db1cb1-74f4-4a40-ad6c-962362670409
doas wasp-site.sh analytics off
```

The menu has them all under **All tools → 9) Site options**, each with a help card.

**Where the settings live.** `/home/wpuser/wp/secrets/site.ini`, mounted
read-only into WordPress and written only by `wasp-site.sh`. Not in the
database and not in wp-admin, for the same reason as the alert settings:
someone with a stolen administrator password cannot reopen comments to spam,
take the site down, or point the statistics tag at a script of their own.
A change takes effect on the next page load.

**What a site starts with.**

| | New install | Import (`wp-import.sh`) | Upgraded from an earlier WASP |
|---|---|---|---|
| Comments | off (the installer asks; Enter keeps them off) | off | as before (on) |
| WebP | on | on | as before (off) |
| Maintenance | off | off | off |
| Umami | if given at install | none | none (the menu offers it after an upgrade) |

An upgrade writes no settings: with no `site.ini` the plugin leaves WordPress
exactly as it was. The upgrade prints the choices, and the main menu shows
**New: 9) Site options** until something is set. An import, or a second one,
never changes a setting already made on that VM.

### Comments off

Most business sites never use comments, and the comment form is how most spam
reaches WordPress. Off:

- closes comments and pingbacks on every page and post, whatever each one's
  own Discussion setting says;
- hides the comments that exist and shows the count as 0. They stay in the
  database: `comments on` brings them back;
- removes the comment form, the comment feed (404), the pingback methods from
  XML-RPC and the `X-Pingback` header;
- removes the Comments menu, the admin-bar bubble and the Discussion box in
  the editor, and the Recent Comments widget;
- refuses anything posted to `wp-comments-post.php` (403), and the REST API
  refuses too, because both ask whether comments are open.

An import that had comments says how many approved ones are now hidden.

### WebP

From the next upload, JPEG and PNG images are saved as WebP, along with every
resized copy WordPress makes: the images pages actually show, usually a
quarter to a third smaller at the same quality. The file as uploaded is kept
beside them; WordPress records it as the image's original (the Media Library
links to it as "Original image"), so nothing is lost.

- Done on the VM by the image library already in the WordPress image (GD or
  Imagick). No outside service, nothing through the egress proxy.
- If the site's PHP cannot write WebP, uploads stay JPEG/PNG and nothing
  breaks. `webp on` asks WordPress and says which.
- Images already in the Media Library are not converted.

### A time limit for stored form submissions

Contact Form 7 only sends mail. With its companion plugin Flamingo, every submission is also stored on
the site, which saves you when a mail is lost. Flamingo keeps them for ever.

```sh
doas wasp-site.sh forms keep 30         # delete what is older than 30 days, once a day
doas wasp-site.sh forms keep forever    # no limit
```

It deletes messages (spam and trash included) and Flamingo's address book entries, for good. Somebody who
wrote again within the limit keeps the address book entry. Database backups keep what they held until they
expire. With no limit set, WASP deletes nothing.

### The maintenance page

A self-contained page: the site's name, your message, when it will be back,
two turning gears and a drifting colour field. It loads nothing from
anywhere (no fonts, scripts or images), so it works under WASP's security
header and with nothing else on the site working, and it holds still for a
visitor whose system asks for reduced motion.

- It answers **503 with `Retry-After`**, which tells search engines the outage
  is temporary, `noindex`, and not cached.
- **Anyone signed in who can edit the site sees the real site**, with "Maintenance
  page is ON" in the admin bar, so the work goes on. The login page, wp-admin,
  forms (`admin-post`), `admin-ajax`, cron and the REST API keep working.
- `--message` is plain text, up to 300 characters, shown exactly as typed.
- `--until` takes `90m`, `2h`, `1d` or a time on the VM's clock (`"2026-12-12
  12:00"`). It sets the "Expected back" line and `Retry-After`. The page
  **does not switch itself off** when that time passes; `maintenance off`
  does, and checks the site answers normally again.
- `maintenance preview` gives `https://<site>/?wasp-maintenance=preview`,
  which shows the page to someone signed in as an editor, whether or not it
  is on. Nobody else can call it up.

### Visitor statistics with Umami

[Umami](https://umami.is) counts visits, pages, referrers and devices without
cookies or personal data, from your own Umami server or Umami Cloud, so it
needs no cookie banner. It replaces Google Analytics, Jetpack Stats,
MonsterInsights and Site Kit: plugins, cookies and someone else's server.

- Give the tracker script URL and the website ID (in Umami: Settings >
  Websites > Edit > Tracking code). `--host-url` if Umami collects at a
  different address than the script's.
- **Why the security header and not egress.** The visitor's browser fetches
  the tracker from Umami and reports to it directly; the VM never talks to
  Umami. So `wasp-site.sh` adds the Umami server to WASP's security header
  (`script-src` and `connect-src`, through `wp-hardening.sh embeds`), restarts
  WordPress once, and records what it added. `analytics off`, or moving to
  another Umami server, takes exactly that back out.
- Umami Cloud's tracker has reported to `api-gateway.umami.dev` rather than
  `cloud.umami.is`, so that is allowed with it. If the dashboard stays empty,
  `doas wp-hardening.sh embeds report` names whatever the browser blocked.
- People signed in to edit the site are not counted (`--track-editors` counts
  them). The maintenance page carries no tracker.
- Only an https URL of plain characters and a UUID are accepted, by the tool
  and again by the plugin, so a setting edited by hand cannot put anything
  else into the page.

Set at install (the installer asks), from the menu (Site options 9), after an
upgrade (the menu offers it when a site has none), or with the command above.

### Session replay (10.90)

With an Umami of your own, 3.1 or later, you can watch how somebody moved through a site, and see on a heatmap where people click. WASP Hive 2.18
sets up such an Umami; it is switched on there for the site too (`stats-admin replay example.org on`).

```
doas wasp-site.sh analytics replay on
doas wasp-site.sh analytics replay off
```

- Every visitor is asked, in a small box with *No, thank you* and *Yes, that is fine*. **Until somebody says yes the recorder is not loaded.** The answer is
  kept in his own browser for six months.
- A browser that sends Global Privacy Control or Do Not Track is not asked and not recorded. Nor are people who are signed in.
- What is typed is never recorded. Add `data-private` to anything on a page that should not be seen.
- Put it on the privacy page: what is recorded, why, and for how long. A link to `#wasp-replay` there opens the question again, so a yes can be taken back.
- Leave it off for pages about health, money, a legal matter or children, and ask the client before you switch it on.
