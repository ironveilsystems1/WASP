#!/bin/sh
# step: search engines (titles carried over from SEO plugins, business details, redirects): say how; change nothing
#
# Run by wasp-upgrade.sh, once, when a VM passes 10.39. The upgrade installs
# 11-wasp-seo.php, wasp-seo.sh and a daily check like any other release
# files. While Yoast, Rank Math, All in One SEO or SEOPress is active the
# plugin does nothing, so a site that has one looks exactly as it did; one
# without starts getting descriptions, sharing tags and business details
# from the titles and text it already has. Nothing here changes the site.
R="${WASP_ROOT:-}"
echo "New: search engines. A site with an SEO plugin is unchanged until you hand it over."
echo "  doas wasp-seo.sh check            is it findable; what is missing (daily from now on)"
echo "  doas wasp-seo.sh switch           redirects to Apache, the SEO plugin deactivated; its titles kept"
echo "  doas wasp-seo.sh business set     name, phone, address, hours for Google"
echo "  doas wasp-seo.sh redirect add /old-page /new-page"
echo "  or: wasp-menu -> Change the website -> Google and search"
[ -f "${R}/home/wpuser/wp/secrets/seo.ini" ] && echo "  (settings already on this VM are kept)"
exit 0
