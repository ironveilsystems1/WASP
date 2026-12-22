#!/usr/bin/env bash
# =============================================================================
# test-seo-wordpress.sh — search engines, on REAL WordPress (WASP 10.39)
# =============================================================================
#
# 11-wasp-seo.php in a real WordPress with pretty permalinks, served by PHP's
# web server through a router (as Apache's rewrite would), with what Yoast,
# Rank Math, All in One SEO and SEOPress leave in the database put there the
# way they store it, and the settings written by the real wasp-seo.sh:
#
#   - titles and descriptions carried over from each plugin, placeholders
#     expanded with the old separator; WASP's own field winning; escaped
#   - Open Graph and X card tags, with the featured image; JSON-LD for the
#     business on the front page and the article on a post, parseable, with
#     nothing that could close the script tag
#   - noindex from each plugin's own field, kept out of the sitemap; date
#     archives noindex; attachment pages and old sitemap addresses redirected
#   - nothing at all while an SEO plugin is active; `switch` brings the
#     redirects over, deactivates it, and WASP takes over the same titles
#   - the editor's box: carried text shown, noindex stored only when changed
#   - the check: indexing discouraged found, exit 2, state for the Hive
#   - redirects imported from Redirection, Rank Math and Yoast, the patterns
#     left out and named
#
# Needs: WASP_TEST_WP, WASP_TEST_WPCLI, mariadbd, php with mysqli and gd, curl.
# =============================================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0; FAIL=0
_p() { PASS=$((PASS+1)); printf '  [PASS] %s\n' "$1"; }
_f() { FAIL=$((FAIL+1)); printf '  [FAIL] %s\n         %s\n' "$1" "${2:-}"; }
echo ""
echo "Search engines on real WordPress"
WPSRC="${WASP_TEST_WP:-}"; WPCLI="${WASP_TEST_WPCLI:-}"
if [ -z "$WPSRC" ] || [ ! -f "$WPSRC/wp-load.php" ] || [ -z "$WPCLI" ] || [ ! -f "$WPCLI" ] \
   || ! command -v mariadbd >/dev/null 2>&1 || ! php -m | grep -qi mysqli || ! php -m | grep -qi '^gd$' \
   || ! command -v curl >/dev/null 2>&1 || [ "$(id -u)" != 0 ]; then
  echo "  SKIPPED: set WASP_TEST_WP=<WordPress checkout> and WASP_TEST_WPCLI=<wp-cli.phar>; needs root, mariadbd, php-mysqli, php-gd, curl"
  exit 0
fi
T=$(mktemp -d); PORT=$((22000 + RANDOM % 8000)); WEB=$((PORT + 1))
cleanup() { for p in ${DBPID:-} ${WSPID:-}; do kill "$p" 2>/dev/null; done; wait 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
mariadb-install-db --no-defaults --datadir="$T/db" --user=root --auth-root-authentication-method=normal >/dev/null 2>&1
mariadbd --no-defaults --datadir="$T/db" --socket="$T/m.sock" --port="$PORT" --bind-address=127.0.0.1 --user=root >"$T/m.log" 2>&1 &
DBPID=$!
for _ in $(seq 1 30); do mariadb --no-defaults -S "$T/m.sock" -u root -e 'SELECT 1' >/dev/null 2>&1 && break; sleep 1; done
mariadb --no-defaults -S "$T/m.sock" -u root -e "CREATE DATABASE wp; CREATE USER 'wp'@'127.0.0.1' IDENTIFIED BY 'wp'; GRANT ALL ON wp.* TO 'wp'@'127.0.0.1';"
SQL() { mariadb --no-defaults -S "$T/m.sock" -u root wp -e "$1"; }
cp -a "$WPSRC" "$T/wp"; rm -f "$T/wp/wp-config.php"
WPCMD="php $WPCLI --allow-root --path=$T/wp"
W() { $WPCMD "$@"; }
SITE="http://127.0.0.1:$WEB"
W config create --dbname=wp --dbuser=wp --dbpass=wp --dbhost="127.0.0.1:$PORT" --skip-check >/dev/null 2>&1
W core install --url="$SITE" --title="Corner Bakery" --admin_user=owner --admin_password="pw$RANDOM$RANDOM" \
  --admin_email=office@bakery.example --skip-email >/dev/null 2>&1 || { _f "WordPress did not install" "$(tail -5 "$T/m.log")"; exit 1; }
W rewrite structure '/%postname%/' >/dev/null 2>&1
MU="$T/wp/wp-content/mu-plugins"; mkdir -p "$MU" "$T/secrets"
cp "$REPO/payload/mu-plugins/11-wasp-seo.php" "$MU/"
printf "<?php\ndefine('WASP_SEO_CONFIG', '%s');\n" "$T/secrets/seo.ini" > "$MU/000-test-config.php"
# PHP's web server and a router stand in for Apache and WordPress's .htaccess.
cat > "$T/wp/router.php" <<'PHP'
<?php
$p = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
if ($p !== '/' && is_file(__DIR__ . $p)) { return false; }
$_SERVER['SCRIPT_NAME'] = '/index.php'; $_SERVER['PHP_SELF'] = '/index.php';
require __DIR__ . '/index.php';
PHP
SEO() { WASP_SECRETS_DIR="$T/secrets" WASP_WP_HTML="$T/wp" WASP_WP_CMD="$WPCMD" WP_DOMAIN="127.0.0.1:$WEB" \
        WASP_LOCAL_URL="$SITE" WASP_SEO_STATE="$T/state" WASP_SEO_REDIRECTS="$T/redirects" WASP_APACHE_CONF="$T/apache.conf" \
        WASP_APACHE_TEST=true WASP_APACHE_RELOAD=true WASP_EVENT=/nonexistent WASP_NOTIFY=/nonexistent \
        sh "$REPO/payload/bin/wasp-seo.sh" "$@" >"$T/tool.out" 2>&1; _src=$?; sed 's/\x1b\[[0-9;]*m//g' "$T/tool.out"; return $_src; }
: > "$T/apache.conf"

# ── What the old plugins left: stored the way each one stores it ──
W option update wpseo_titles '{"separator":"sc-pipe"}' --format=json >/dev/null
mk() { W post create --post_type="$1" --post_title="$2" --post_content="${3:-Text.}" --post_status=publish --porcelain 2>/dev/null; }
HOME_ID=$(mk page "Home"); W option update show_on_front page >/dev/null; W option update page_on_front "$HOME_ID" >/dev/null
ABOUT=$(mk page "About"); W post meta update "$ABOUT" _yoast_wpseo_title 'About %%sitename%% %%sep%% Since 1998 %%page%%' >/dev/null
W post meta update "$ABOUT" _yoast_wpseo_metadesc 'Family bakery %%sep%% fresh bread every morning' >/dev/null
SOUR=$(mk post "Sourdough"); W post meta update "$SOUR" rank_math_title '%title% %sep% Recipes' >/dev/null
W post meta update "$SOUR" rank_math_description 'How we bake it, step by step.' >/dev/null
php -r '$i=imagecreatetruecolor(1400,800); imagefill($i,0,0,imagecolorallocate($i,200,120,40)); imagejpeg($i,$argv[1],85);' "$T/loaf.jpg"
IMG=$(W media import "$T/loaf.jpg" --post_id="$SOUR" --featured_image --porcelain 2>/dev/null)
PROMO=$(mk page "Old promo"); W post meta update "$PROMO" _yoast_wpseo_meta-robots-noindex 1 >/dev/null
CATER=$(mk page "Catering"); W post meta update "$CATER" rank_math_robots '["noindex","nofollow"]' --format=json >/dev/null
CAKES=$(mk post "Cakes")
SQL "CREATE TABLE wp_aioseo_posts (id bigint AUTO_INCREMENT PRIMARY KEY, post_id bigint, title text, description text, robots_noindex tinyint(1) DEFAULT 0);
     INSERT INTO wp_aioseo_posts (post_id, title, description) VALUES ($CAKES, '#post_title #separator_sa #site_title', 'Cakes for every occasion');"
GIFT=$(mk post "Gift boxes"); W post meta update "$GIFT" _seopress_titles_desc '%%post_title%% made daily' >/dev/null
MINE=$(mk page "Wholesale"); W post meta update "$MINE" _yoast_wpseo_title 'Yoast said this' >/dev/null
W post meta update "$MINE" _wasp_seo_title 'Wholesale orders from Corner Bakery' >/dev/null
W post meta update "$MINE" _wasp_seo_desc 'Bread for cafés & restaurants' >/dev/null
EVIL=$(mk page "Evil"); W post meta update "$EVIL" _yoast_wpseo_title 'Hi</title><script>alert(1)</script>' >/dev/null
W post meta update "$EVIL" _yoast_wpseo_metadesc '"><script>alert(2)</script>' >/dev/null
PLAIN=$(mk page "Opening times")
EXC=$(W post create --post_type=page --post_title="Allergens" --post_excerpt="Every allergen, listed per loaf." --post_status=publish --porcelain 2>/dev/null)

php -S "127.0.0.1:$WEB" -t "$T/wp" "$T/wp/router.php" > "$T/web.log" 2>&1 &
WSPID=$!
for _ in $(seq 1 30); do curl -s -o /dev/null "$SITE/" && break; sleep 0.3; done
_get() { curl -s -D "$T/gh" -o "$T/body" "$@"; awk 'NR==1{print $2}' "$T/gh"; }
_hdr() { sed -n "s/^$1: //Ip" "$T/gh" | tr -d '\r' | head -1; }
_meta() { php -r '$h=file_get_contents($argv[1]); if (preg_match("/<meta (?:name|property)=\"".preg_quote($argv[2],"/")."\" content=\"([^\"]*)\"/", $h, $m)) echo html_entity_decode($m[1], ENT_QUOTES, "UTF-8");' "$T/body" "$1"; }
_title() { php -r '$h=file_get_contents($argv[1]); if (preg_match("#<title>(.*?)</title>#s", $h, $m)) echo html_entity_decode($m[1], ENT_QUOTES, "UTF-8");' "$T/body"; }
_ld() { php -r '$h=file_get_contents($argv[1]); if (!preg_match("#<script type=\"application/ld\+json\">(.*?)</script>#s", $h, $m)) { echo "NONE"; exit; } $j=json_decode($m[1], true); echo $j === null ? "BAD" : json_encode($j);' "$T/body"; }
url() { W post url "$1" 2>/dev/null; }

# ── carried over ──
_get "$(url "$ABOUT")" >/dev/null
{ [ "$(_title)" = "About Corner Bakery | Since 1998" ] && [ "$(_meta description)" = "Family bakery | fresh bread every morning" ]; } \
  && _p "Yoast: title and description, %%sitename%% %%sep%% expanded with its own separator, unknown %%page%% dropped" || _f "yoast" "$(_title) / $(_meta description)"
_get "$(url "$SOUR")" >/dev/null
{ [ "$(_title)" = "Sourdough | Recipes" ] && [ "$(_meta description)" = "How we bake it, step by step." ]; } \
  && _p "Rank Math: %title% %sep% expanded" || _f "rank math" "$(_title) / $(_meta description)"
{ [ "$(_meta og:type)" = article ] && _meta og:image | grep -q 'loaf' && [ "$(_meta twitter:card)" = summary_large_image ] \
  && [ -n "$(_meta og:image:width)" ] && [ "$(_meta og:url)" = "$(url "$SOUR")" ] && [ "$(_meta og:site_name)" = "Corner Bakery" ] \
  && [ -n "$(_meta article:published_time)" ]; } \
  && _p "a post: og:type article, the featured image with its size, large card, canonical og:url" || _f "og post" "$(grep -o '<meta [^>]*og:[^>]*>' "$T/body" | head -8)"
j=$(_ld)
{ printf '%s' "$j" | php -r '$j=json_decode(stream_get_contents(STDIN),true); $t=array_column($j["@graph"],"@type"); exit((in_array("BlogPosting",$t) && $j["@graph"][0]["headline"]==="Sourdough | Recipes" && strpos($j["@graph"][0]["image"],"loaf")!==false) ? 0 : 1);'; } \
  && _p "a post: JSON-LD BlogPosting with headline and image, published by the organisation" || _f "ld post" "$j"
_get "$(url "$CAKES")" >/dev/null
{ [ "$(_title)" = "Cakes | Corner Bakery" ] && [ "$(_meta description)" = "Cakes for every occasion" ]; } \
  && _p "All in One SEO: its own table, #post_title #separator_sa #site_title" || _f "aioseo" "$(_title) / $(_meta description)"
_get "$(url "$GIFT")" >/dev/null
[ "$(_meta description)" = "Gift boxes made daily" ] && _p "SEOPress: %%post_title%% in a description" || _f "seopress" "$(_meta description)"
_get "$(url "$MINE")" >/dev/null
{ [ "$(_title)" = "Wholesale orders from Corner Bakery" ] && [ "$(_meta description)" = "Bread for cafés & restaurants" ]; } \
  && _p "WASP's own field wins over Yoast's" || _f "wasp wins" "$(_title)"
_get "$(url "$EVIL")" >/dev/null
{ ! grep -q 'alert(' "$T/body" && [ "$(_title)" = 'Hi' ] && grep -qF '<meta name="description" content="&quot;&gt;">' "$T/body"; } \
  && _p "markup in an old title or description: tags and scripts removed, the rest escaped" || _f "escaping" "$(grep -o '<title>.*</title>' "$T/body") $(grep -o '<meta name="description"[^>]*>' "$T/body")"
_get "$(url "$PLAIN")" >/dev/null
{ [ -z "$(_meta description)" ] && [ "$(_title)" = "Opening times | Corner Bakery" ]; } \
  && _p "no text anywhere: no description (Google writes one), WordPress's title with the old separator" || _f "plain" "$(_title) / $(_meta description)"
_get "$(url "$EXC")" >/dev/null
[ "$(_meta description)" = "Every allergen, listed per loaf." ] && _p "the excerpt, when there is nothing else" || _f "excerpt" "$(_meta description)"

# ── noindex and the sitemap ──
_get "$(url "$PROMO")" >/dev/null; r1=$(grep -o '<meta name=.robots.[^>]*>' "$T/body")
_get "$(url "$CATER")" >/dev/null; r2=$(grep -o '<meta name=.robots.[^>]*>' "$T/body")
_get "$(url "$ABOUT")" >/dev/null; r3=$(grep -o '<meta name=.robots.[^>]*>' "$T/body")
{ printf '%s' "$r1" | grep -q noindex && printf '%s' "$r2" | grep -q noindex && ! printf '%s' "$r3" | grep -q noindex; } \
  && _p "noindex from Yoast's and Rank Math's own fields; others indexable" || _f "noindex" "$r1 | $r2 | $r3"
c=$(_get "$SITE/wp-sitemap-posts-page-1.xml")
{ [ "$c" = 200 ] && grep -q 'about' "$T/body" && ! grep -q 'old-promo' "$T/body" && ! grep -q 'catering' "$T/body"; } \
  && _p "the sitemap leaves out the hidden pages" || _f "sitemap" "$c $(grep -o '<loc>[^<]*' "$T/body" | tr '\n' ' ')"
_get "$SITE/$(date +%Y)/" >/dev/null
grep -o '<meta name=.robots.[^>]*>' "$T/body" | grep -q noindex && _p "date archives: noindex" || _f "date archive" "$(grep -o '<meta name=.robots.[^>]*>' "$T/body")"
c=$(_get "$SITE/?attachment_id=$IMG"); l=$(_hdr Location)
{ [ "$c" = 301 ] && printf '%s' "$l" | grep -q 'wp-content/uploads/.*loaf'; } && _p "an attachment page leads to the file (301)" || _f "attachment" "$c $l"
c1=$(_get "$SITE/sitemap_index.xml"); l1=$(_hdr Location); c2=$(_get "$SITE/post-sitemap.xml"); l2=$(_hdr Location)
{ [ "$c1" = 301 ] && [ "$l1" = "$SITE/wp-sitemap.xml" ] && [ "$c2" = 301 ] && [ "$l2" = "$SITE/wp-sitemap.xml" ]; } \
  && _p "old sitemap addresses (sitemap_index.xml, post-sitemap.xml) lead to WordPress's" || _f "old sitemaps" "$c1 $l1 $c2 $l2"

# ── the front page and the business ──
o=$(SEO business set --name 'Corner "Bakery" </script>' --type Bakery --phone "+1 555 010 0100" --street "12 Main St" \
     --city Springfield --region IL --postcode 62701 --country us --hours "Mo-Fr 07:00-18:00" --hours "Sa 08:00-14:00" \
     --profile https://www.facebook.com/cornerbakery.example --logo https://cdn.bakery.example/logo.png)
SEO home --description "Fresh bread in Springfield since 1998." >/dev/null
_get "$SITE/" >/dev/null; j=$(_ld)
{ [ "$(_meta description)" = "Fresh bread in Springfield since 1998." ] && ! grep -q 'Bakery" </script>' "$T/body" \
  && printf '%s' "$j" | php -r '$j=json_decode(stream_get_contents(STDIN),true); $o=null; foreach($j["@graph"] as $n) if($n["@type"]==="Bakery") $o=$n;
      exit(($o && $o["name"]==="Corner \"Bakery\" </script>" && $o["telephone"]==="+1 555 010 0100" && $o["address"]["addressCountry"]==="US"
        && $o["address"]["postalCode"]==="62701" && $o["openingHours"]===["Mo-Fr 07:00-18:00","Sa 08:00-14:00"]
        && $o["sameAs"]===["https://www.facebook.com/cornerbakery.example"] && $o["logo"]==="https://cdn.bakery.example/logo.png") ? 0 : 1);'; } \
  && _p "front page: the home description; JSON-LD business with every field, a name that tries to close the tag kept inside it" || _f "front page" "$o $j"
[ "$(_meta og:url)" = "$SITE/" ] && [ "$(_meta og:type)" = website ] && _p "front page: og:url is the site, og:type website" || _f "front og" "$(_meta og:url)"

# ── the editor's box ──
box=$(W eval "wp_set_current_user(1); wasp_seo_box(get_post($ABOUT));" 2>/dev/null)
{ printf '%s' "$box" | grep -q 'placeholder="About Corner Bakery | Since 1998"' && printf '%s' "$box" | grep -q 'carried over from Yoast'; } \
  && _p "the editor's box shows what Yoast had, as the placeholder" || _f "box" "$(printf '%s' "$box" | head -c 400)"
W eval "wp_set_current_user(1); \$_POST = array('wasp_seo_nonce' => wp_create_nonce('wasp_seo_save'), 'wasp_seo_title' => \"  Our story <b>x</b> \", 'wasp_seo_desc' => \"Line one\nline two\", 'wasp_seo_noindex' => '1');
        wasp_seo_save($PROMO, get_post($PROMO)); wasp_seo_save($ABOUT, get_post($ABOUT));" >/dev/null 2>&1
a=$(W post meta get "$PROMO" _wasp_seo_noindex 2>/dev/null); b=$(W post meta get "$ABOUT" _wasp_seo_noindex 2>/dev/null)
t=$(W post meta get "$ABOUT" _wasp_seo_title 2>/dev/null); d=$(W post meta get "$ABOUT" _wasp_seo_desc 2>/dev/null)
{ [ -z "$a" ] && [ "$b" = 1 ] && [ "$t" = "Our story x" ] && [ "$d" = "Line one line two" ]; } \
  && _p "saving: tags stripped, one line; noindex stored only where it differs from what Yoast said" || _f "save" "a=$a b=$b t=$t d=$d"
W eval "wp_set_current_user(1); \$_POST = array('wasp_seo_nonce' => 'forged', 'wasp_seo_title' => 'Hacked');
        wasp_seo_save($ABOUT, get_post($ABOUT));" >/dev/null 2>&1
[ "$(W post meta get "$ABOUT" _wasp_seo_title 2>/dev/null)" = "Our story x" ] && _p "saving: a wrong nonce changes nothing" || _f "nonce" ""

# ── while an SEO plugin is active: nothing; switch hands over ──
mkdir -p "$T/wp/wp-content/plugins/wordpress-seo" "$T/wp/wp-content/plugins/redirection"
printf "<?php\n/*\nPlugin Name: Yoast SEO\n*/\ndefine('WPSEO_VERSION', '99.0');\n" > "$T/wp/wp-content/plugins/wordpress-seo/wp-seo.php"
printf "<?php\n/*\nPlugin Name: Redirection\n*/\n" > "$T/wp/wp-content/plugins/redirection/redirection.php"
W plugin activate wordpress-seo redirection >/dev/null 2>&1
_get "$(url "$SOUR")" >/dev/null
{ ! grep -q 'WASP search &amp; sharing\|WASP search & sharing' "$T/body" && _title | grep -q '^Sourdough .*Corner Bakery$' && [ "$(_ld)" = NONE ]; } \
  && _p "Yoast active: WASP prints nothing, the title is WordPress's own" || _f "other active" "$(_title)"
SQL "CREATE TABLE wp_redirection_items (id int AUTO_INCREMENT PRIMARY KEY, url mediumtext, regex int DEFAULT 0, status varchar(10), action_type varchar(20), action_code int, action_data mediumtext, match_type varchar(20));
     INSERT INTO wp_redirection_items (url, regex, status, action_type, action_code, action_data, match_type) VALUES
       ('/old-menu/', 0, 'enabled', 'url', 301, '/menu/', 'url'),
       ('/blog/(.*)', 1, 'enabled', 'url', 301, '/news/\$1', 'url'),
       ('/disabled/', 0, 'disabled', 'url', 301, '/x/', 'url'),
       ('/closed-shop', 0, 'enabled', 'error', 410, '', 'url'),
       ('/wp-admin/x', 0, 'enabled', 'url', 301, '/y/', 'url');
     CREATE TABLE wp_rank_math_redirections (id int AUTO_INCREMENT PRIMARY KEY, sources longtext, url_to text, header_code int, status varchar(25));"
SQL "INSERT INTO wp_rank_math_redirections (sources, url_to, header_code, status) VALUES
       ('a:1:{i:0;a:3:{s:7:\"pattern\";s:9:\"old-cakes\";s:10:\"comparison\";s:5:\"exact\";s:6:\"ignore\";s:0:\"\";}}', 'https://127.0.0.1:$WEB/cakes/', 301, 'active'),
       ('a:1:{i:0;a:3:{s:7:\"pattern\";s:4:\"shop\";s:10:\"comparison\";s:8:\"contains\";s:6:\"ignore\";s:0:\"\";}}', '/store/', 301, 'active');"
W option update wpseo-premium-redirects-base '[{"origin":"contact-us","url":"/contact/","type":301,"format":"plain"},{"origin":"^/old/(.*)","url":"/new/$1","type":301,"format":"regex"}]' --format=json >/dev/null
o=$(SEO check); rc=$?
{ [ "$rc" = 1 ] && printf '%s' "$o" | grep -q 'Yoast SEO is active' && printf '%s' "$o" | grep -q 'doas wasp-seo.sh switch'; } \
  && _p "check: names the active plugin and the way over" || _f "check other" "rc=$rc $o"
o=$(SEO switch --yes); rc=$?
st=$(W plugin list --status=active --field=name 2>/dev/null | tr '\n' ' ')
{ [ "$rc" = 0 ] && ! printf '%s' "$st" | grep -q 'wordpress-seo\|redirection' && printf '%s' "$o" | grep -q 'Brought over 4 redirect(s)'; } \
  && _p "switch: 4 redirects brought over, Yoast and Redirection deactivated (not deleted)" || _f "switch" "rc=$rc active=$st $o"
{ grep -qx "301${TAB:=$(printf '\t')}/old-menu${TAB}/menu/" "$T/redirects" && grep -qx "410${TAB}/closed-shop${TAB}" "$T/redirects" \
  && grep -qx "301${TAB}/old-cakes${TAB}https://127.0.0.1:$WEB/cakes/" "$T/redirects" && grep -qx "301${TAB}/contact-us${TAB}/contact/" "$T/redirects" \
  && ! grep -q '/blog\|disabled\|wp-admin\|/store/' "$T/redirects"; } \
  && _p "imported: plain addresses from each plugin, the 410; patterns, a disabled one and wp-admin left out" || _f "import list" "$(cat "$T/redirects")"
{ printf '%s' "$o" | grep -q 'Redirection: /blog/(.\*)' && printf '%s' "$o" | grep -q 'Rank Math: shop (matches by contains' \
  && printf '%s' "$o" | grep -q "Yoast: ^/old/(.\*)" && grep -q 'RedirectMatch 301 "(?i)^/old-menu/?\$" "https://127.0.0.1:'"$WEB"'/menu/"' "$T/apache.conf"; } \
  && _p "what could not come over is named; Apache's block written" || _f "skipped named" "$o $(cat "$T/apache.conf")"
_get "$(url "$SOUR")" >/dev/null
[ "$(_title)" = "Sourdough | Recipes" ] && _p "after the switch WASP serves Rank Math's title, from the same database" || _f "after switch" "$(_title)"

# ── the check ──
W option update blog_public 0 >/dev/null
o=$(SEO check); rc=$?
{ [ "$rc" = 2 ] && printf '%s' "$o" | grep -q 'DISCOURAGE search engines' && grep -qx 'indexing=discouraged' "$T/state/last-check" \
  && printf '%s' "$o" | grep -q 'Carried over from Yoast'; } \
  && _p "check: search engines discouraged found, exit 2, recorded for the Hive" || _f "check discouraged" "rc=$rc $o"
o=$(SEO indexing on); o2=$(SEO check); rc=$?
{ [ "$(W option get blog_public)" = 1 ] && printf '%s' "$o2" | grep -q 'Search engines may index the site' \
  && printf '%s' "$o2" | grep -q 'Sitemap: /wp-sitemap.xml answers' && printf '%s' "$o2" | grep -q 'lead to it' \
  && printf '%s' "$o2" | grep -q 'have no description' && printf '%s' "$o2" | grep -q 'Business details set' \
  && grep -qx 'missing_desc=[1-9]*' "$T/state/last-check" && grep -qx 'indexing=public' "$T/state/last-check"; } \
  && _p "indexing on, and the check: sitemap, old addresses, pages without a description, business" || _f "check public" "rc=$rc $o2"

grep -qiE 'PHP (Fatal|Warning|Deprecated|Notice)' "$T/web.log" && _f "PHP warnings in the server log" "$(grep -iE 'PHP (Fatal|Warning|Deprecated|Notice)' "$T/web.log" | head -3)" \
  || _p "no PHP warnings, notices or deprecations ($(php -r 'echo PHP_VERSION;'), WordPress $(W core version 2>/dev/null))"
echo ""
echo "  search engines on WordPress: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" = 0 ]
