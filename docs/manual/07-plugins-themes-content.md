# 7. Plugins, themes and content

## A site without a designer

A new site begins with **WASP Starter**: ten complete designs, from a CPA firm to a
resume, made only of WordPress's own blocks. In wp-admin: **Appearance, WASP designs**.
It is also what WordPress falls back to if another theme goes missing, so keep it.
[More](../reference/starter-theme.md)

## Why "Add New" is missing

Nobody can install or update a plugin from wp-admin, so nobody who steals a session
can either. You do it on the VM instead, where it is recorded.

```sh
doas wp-plugins.sh check                          # what has an update
doas wp-plugins.sh update-plugins <slug>          # update one
doas wp-plugins.sh install <slug> --activate      # from wordpress.org
```

A plugin or theme you bought comes as a `.zip`. Copy it to the VM, then:

```sh
doas wp-plugins.sh install-file /tmp/<file>.zip --activate
```

It is scanned first. If you must have the wp-admin screens for an afternoon, `doas
wp-hardening.sh disable file-mods` opens them. Put it back with `enable`.

**Before you add a plugin, ask whether WASP already does it.** Each plugin is
somebody else's code with full access to the site.

| Instead of | Use |
|---|---|
| A contact form plugin | The block **WASP contact form**, or any HTML form |
| An image compression plugin | Nothing to do: uploads become WebP |
| Gravity Forms, for a brochure | `doas wp-downloads.sh add <file>` and `form` |
| Yoast, Rank Math, All in One SEO | `doas wasp-seo.sh switch` brings their settings across |
| A maintenance page plugin | `doas wasp-site.sh maintenance on` |
| An image converter | `doas wasp-site.sh webp on` |
| A comment spam filter, where nobody comments | `doas wasp-site.sh comments off` |
| Google Analytics | `doas wasp-site.sh analytics umami <script-url> <website-id>` |
| Wordfence, a login hider, a login limiter | Already there |
| UpdraftPlus | Already there |

## Something a plugin needs is blocked

A licence check fails, a map is blank, a payment will not go through. Nearly always the
plugin wants a server that is not on the site's list. See what it tried:

```sh
doas wasp-egress.sh discovery
```

If you recognise it, and it belongs to a plugin you chose, open it. Without
`--permanent` it closes after an hour.

```sh
doas wasp-egress.sh allow <domain>
doas wasp-egress.sh allow <domain> --permanent
```

If you do **not** recognise it, leave it closed and scan (chapter 11). A plugin asking
for a server you cannot explain is how a break-in looks from here.

A map, video or chat box that shows on the page but stays empty is the *browser* being
stopped, by the site's security header:

```sh
doas wp-hardening.sh embeds
```

## Search engines

`doas wasp-seo.sh check` tells you whether the site can be found, and what to fix.
It runs every morning too: a new site left on "discourage search engines" is the most
expensive tick-box in WordPress.

More: [Plugins and themes](../reference/plugins-and-themes.md), [Site
features](../reference/site-features.md), [Search engines](../reference/seo.md).
