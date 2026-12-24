# Search engines without an SEO plugin

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Search engines without an SEO plugin

Most of an SEO plugin is a writing aid: readability scores, keyword
traffic lights, upsells. The part a site needs to be found is small, and
WordPress already does some of it: the sitemap (`/wp-sitemap.xml`), the
canonical link, the `<title>`, the sitemap line in `robots.txt`. WASP adds
the rest with one mu-plugin, `11-wasp-seo.php`, and one tool, `wasp-seo.sh`:

| What | Where it is set |
|---|---|
| A title and description per page | Each page's **Search & sharing** box in the editor (content: editors set it) |
| How a shared link looks (Open Graph, X cards) | Automatic: the page's title, description and featured image; `share-image` for pages without one |
| The business for Google (JSON-LD on the front page) | `wasp-seo.sh business set`: name, type, phone, address, hours, logo, profiles |
| Article details on posts (JSON-LD) | Automatic |
| Keep a page out of search results | The box's checkbox; also leaves the sitemap |
| Thin pages | Attachment pages lead to the file; date archives are `noindex` |
| Redirects | `wasp-seo.sh redirect add`, answered by Apache before WordPress starts |
| Is the site findable | `wasp-seo.sh check`, every morning; a hidden site is emailed |

Menu: All tools → **10) Search engines**.

### Moving a site that had Yoast, Rank Math, All in One SEO or SEOPress

When a site drops its SEO plugin, every custom title and description it had
usually goes with it, and its search listings change a few weeks later.
WASP reads what those plugins left in the database instead:

- titles and descriptions from each one's own fields (All in One SEO's
  table, and its older post fields, too);
- their placeholders expanded: `%%title%% %%sep%% %%sitename%%` (Yoast and
  SEOPress), `%title% %sep%` (Rank Math), `#post_title #separator_sa
  #site_title` (All in One SEO), with the separator the old plugin used;
- "noindex" per page, the front page's title and description, and category
  titles and descriptions;
- the redirects in Redirection, Rank Math and Yoast Premium.

Nothing is copied or rewritten, so nothing is lost if you change your mind.
A title written in WASP's box wins over the carried one; the box shows the
carried text as its placeholder, so an editor can see where it comes from.

**While one of those plugins is active, WASP does nothing at all**, so a
page never carries two sets of tags. To hand over:

```sh
doas wasp-seo.sh check     # names the plugin, counts what is carried over
doas wasp-seo.sh switch    # its redirects to Apache, then it (and Redirection) deactivated
```

`switch` deactivates and never deletes: the plugin's data and settings stay,
and reactivating it puts things back. Redirects that are patterns (regular
expressions, "contains") cannot be carried over exactly; it lists them for
you to set by hand.

Old sitemap addresses that were submitted to Search Console
(`sitemap_index.xml`, `post-sitemap.xml` and the like) answer with a 301 to
`/wp-sitemap.xml`, so nothing needs resubmitting.

### The check

```sh
doas wasp-seo.sh check
```

- **Search engines discouraged.** WordPress's "Discourage search engines from
  indexing this site" (Settings > Reading) left on: the usual result of moving
  a site from a staging copy, and it quietly takes a site out of Google. Exit
  code 2, emailed by the daily run, a `seo.indexing` event for the SIEM, and a
  warning on the WASP Hive. `wasp-seo.sh indexing on` fixes it.
- An SEO plugin still in charge, and the way over.
- The sitemap answering, and the old sitemap addresses leading to it.
- Pages without a description (Google then writes its own from the page),
  titles shared by more than one page, pages kept out on purpose.
- No front page description; no business details.
- Redirects still in an old plugin's tables; WASP's redirects not live in
  Apache.

An import (`wp-import.sh`) runs it at the end.

### Business details

```sh
doas wasp-seo.sh business set     # at a terminal: asks each field, Enter keeps, - clears
doas wasp-seo.sh business set --name "Corner Bakery" --type Bakery --phone "+1 555 010 0100" \
  --street "12 Main St" --city Springfield --region IL --postcode 62701 --country US \
  --hours "Mo-Fr 07:00-18:00" --hours "Sa 08:00-14:00" \
  --profile https://www.facebook.com/cornerbakery.example
```

Written as schema.org JSON-LD on the front page, the way Google reads a local
business. `--type` is a schema.org type: `Organization` (the default),
`LocalBusiness`, or a kind of one (`Restaurant`, `Dentist`, `LegalService`,
`AccountingService`, `Church`, `Store`...). Every field is checked before
anything is saved; free text is stored base64, so any punctuation is safe; the
JSON is encoded so no field can close the script tag. Check the result with
Google's Rich Results Test.

### Redirects

```sh
doas wasp-seo.sh redirect add /services/catering-menu /catering/
doas wasp-seo.sh redirect add /old-page https://other-site.example/page --code 302
doas wasp-seo.sh redirect gone /discontinued-product     # 410: gone for good
doas wasp-seo.sh redirect list
doas wasp-seo.sh redirect remove /services/catering-menu
```

- Answered by **Apache, before WordPress starts**: a block of
  `wp-security.conf` this tool owns (`RedirectMatch`), written in place,
  checked with `apache2ctl -t` and put back if Apache refuses it, then a
  graceful reload. The list itself is `/etc/wp-install/seo-redirects`.
- An old path matches in any capitalisation, with or without a trailing slash;
  a query string is carried on to the new address. A longer path
  (`/old-page/more`) is not caught.
- A path on this site can be given as its full address; it is reduced to the
  path. WordPress's own addresses (`/wp-admin`, `/wp-login.php`, `/wp-json`,
  `/wp-content`...), the login slug, query strings and anything but plain
  path characters are refused, and so is a target that could break out of
  Apache's quotes.
- A redirect that would loop (a to b, b to a) is refused; a chain (a to b,
  b to c) is warned about.

### What is left out, on purpose

- **Readability and keyword scoring.** A writer's aid, not something the
  site needs to run.
- **IndexNow.** Google does not use it, spam cleanups keep finding its log
  full, and the sitemap covers the rest.
- **Search Console verification tags.** Verify with a DNS TXT record: no
  plugin, no tag, and it covers every address of the domain.
