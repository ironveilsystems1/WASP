# WASP Starter: the theme a new site begins with

*Part of the reference behind the [WASP manual](../manual/README.md).*

A new WASP site (10.86 and later) opens on a welcome page and offers ten complete
designs. Pick one, replace the words, and the site is ready.

![Nine of the ten designs: CPA firm, law firm, school, local government, non-profit, personal site, resume, IT provider, hosting company, and a local shop](../assets/starter-designs.webp)


**When a theme disappears** (10.87). If the folder of the active theme is gone or cannot make a page, visitors get your pages in WASP Starter until it is back. The dashboard says which theme is lost. Nothing in the settings changes.

## Why it is there

A good website should not depend on having a designer, a yearly licence or a page
builder full of add-ons. Many people who need a site have neither the skill nor the
money for that. WASP Starter gives them a decent one, made only of WordPress's own
blocks: less to learn, less to pay for, and less for anyone to break into.

It is also the safety net. If the active theme goes missing, WordPress uses this one
and the site stays up. So keep it, also on a site that uses Divi or Elementor.

## Choosing a design

Sign in and open **Appearance, WASP designs**.

1. **Preview** shows the design on your own site. Only people who can edit pages see it, and nothing changes.
2. **Use this design** makes a new page and shows it as the front page. Your earlier pages stay under Pages.
3. **Edit the page.** Click any text and type. Drag blocks to move them.

| Design | Made for |
|---|---|
| CPA firm | Tax dates, what to bring, services and fees |
| Law firm | Areas of practice, how a first meeting goes, the notices a firm needs |
| School | This week, absences, bell times, lunch |
| Local government | Tasks first; meetings, departments, accessibility |
| Non-profit | One door for people who need help, one for people who give it |
| Personal site | Who you are, what you do now, what you wrote |
| Resume | One page that also prints well |
| IT provider / MSP | Response times, plans, the first month |
| Hosting company | Plans side by side, what happens when something breaks |
| Local shop | Prices, hours, a phone number |

Colours and fonts: **Appearance, Editor, Styles**. The menu: **Appearance, Editor,
Patterns, Header**. In the block list, "WASP sections" holds single parts to add to
any page: a price list, plans, steps, opening hours, people, questions, a contact form.

**The people, prices and promises are invented.** While a page still has them, WASP
asks search engines to stay away and the dashboard names what is left. The legal and
tax wording is an example too: have your own checked before you publish it.

## Already built in

| Instead of a plugin for | WASP does |
|---|---|
| Image compression | New JPEG and PNG uploads are saved as WebP, with every size WordPress makes, usually a quarter to a third smaller at the same quality. The original is kept. [WebP](site-features.md#webp) |
| Contact forms | Drag in the block **WASP contact form**. It works with every theme, emails you, and stores nothing. [Forms](site-features.md#contact-forms) |
| Files behind a form | A brochure in return for a name and an address. [Downloads](site-features.md#downloads-behind-a-form) |
| Search engines and sharing | A box under each page for its title, description and picture. [Search engines](seo.md) |
| Limiting sign-in attempts, two-step sign-in | [Signing in](login.md) |
| Turning comments off, a maintenance page, visitor statistics | [Site options](site-features.md#site-options-comments-webp-form-submissions-a-maintenance-page-statistics) |

### The contact form block

In the side panel you choose the question above the message, the text on the button,
the thank-you line, and whether to ask for a phone number. **The receiving address is not
there on purpose**: it is the site's administration email, or `WASP_CONTACT_TO`
([why](site-features.md#the-rule-that-makes-it-safe)). One form per page.

## What each WASP plugin does

They are in `wp-content/mu-plugins`, load by themselves and cannot be switched off from
wp-admin. Each does one job.

| File | What it does |
|---|---|
| `00-wpvm-login-slug.php` | Moves the sign-in page to an address of your choice. Only where you chose one |
| `01-wpvm-smtp.php` | Sends the site's mail through your mail relay |
| `02-wpvm-login-guard.php` | Slows down and stops password guessing |
| `03-wpvm-mfa-enforce.php` | Requires a second step from administrators, where that was chosen |
| `05-wasp-contact.php` | Receives contact forms and hands out files behind a form |
| `06-wasp-username-privacy.php` | Keeps sign-in names from being listed |
| `07-wasp-alerts.php` | Emails you when an administrator is added, a password changes, and the like |
| `08-wasp-csp-report.php` | Records what the browser refused to load, so you can allow what you need |
| `09-wasp-events.php` | Writes security events for a [SIEM](../SIEM.md) |
| `10-wasp-site.php` | Comments off, WebP, maintenance page, statistics |
| `11-wasp-seo.php` | Titles, descriptions, sharing pictures, sitemap |
| `12-wasp-staging.php` | Silences a [staging copy](updating.md). Does nothing on a live site |
| `13-wasp-starter.php` | This theme as the default and the fallback, and the contact form block |

## The themes WordPress ships

WordPress brings several themes and adds one a year. Each is code that must be kept up
to date, used or not. A new VM removes them once WASP Starter is in place, and WordPress
updates no longer add new ones.

On a site you already have, nothing is removed by itself. `wasp-upgrade.sh` adds WASP
Starter as the fallback and leaves your active theme alone. Then:

```sh
doas wp-plugins.sh shipped-themes             # shows which nobody uses
doas wp-plugins.sh shipped-themes --remove    # deletes those, after you type yes
```

It keeps the active theme and any theme another one is built on, and refuses while WASP
Starter is not there. Themes you installed yourself are never listed.

## For developers

- It is a block theme: `theme.json`, templates and patterns, no build step. A design is two files, `styles/<name>.json` and `patterns/page-<name>.php`.
- Visitors get no JavaScript from it, and nothing is loaded from another site. The three fonts are in the theme (Archivo, Source Serif 4, Public Sans; Latin letters only).
- **Do not edit it on the VM**: an upgrade keeps your changed file and then misses our fixes, and the malware scan reports it, because it compares the theme with the signed release. Make a child theme with `Template: wasp-starter`; it brings its own colours.
- It is updated by `wasp-upgrade.sh` only. Its `Update URI` keeps a stranger's theme of the same name on wordpress.org from being offered as an update.

WASP is made by [IronVeil Systems](https://ironveil.systems). If it saved you a bill, a
[coffee on Ko-fi](https://ko-fi.com/ironveilsystems) keeps it going.
