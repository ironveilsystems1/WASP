# Egress control with Squid: the details

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Egress control (Squid)

This is the **destination** boundary for WordPress's web traffic — the fine-grained layer. There is also a coarser VM-wide [outbound firewall](network-planning.md#outbound-firewall-optional-host-service-layer) that restricts *ports* for the host's own services; the two are complementary layers, not alternatives. This section is the one that matters most, because 443 is open at the port level either way, and 443 is where exfiltration goes — so filtering by destination is what actually contains a compromised WordPress.

```sh
wasp-egress status                      # mode, allowlist, what is open temporarily, recent denials
wasp-egress test                        # PROVE the boundary holds
wasp-egress discovery                   # what got blocked, for classification
wasp-egress allow <domain>              # open for 60 minutes, then closed automatically
wasp-egress allow <domain> --for 15     # …for 15
wasp-egress allow <domain> --permanent  # theme and builder vendors only
                                        # (and the Wordfence plugin's noc1.wordfence.com,
                                        #  where the site runs Wordfence: discovery names it)
wasp-egress reconcile [--check]         # add what WordPress and the commercial plugins
                                        # installed here need, if missing (every upgrade runs it)
wasp-egress fileshare open dropbox      # a file-sharing service, 60 minutes at most
wasp-egress temporary                   # everything open temporarily, and for how long
wasp-egress close <domain> | --all      # close temporary entries now
wasp-egress maintenance enable --duration 45 --reason "..." --host api.example.com
```

**Nothing reaches the outside permanently unless you said `--permanent`.** The permanent list should hold WordPress.org, what WASP itself needs (Wordfence, CrowdSec, MaxMind, Alpine), and the theme or builder vendors the site updates from — nothing else. Every other entry is temporary: an `allow` without `--permanent`, a file-sharing service, a maintenance window, the host of an import download. Each closes by itself after **60 minutes at most**, and that does not depend on anyone running a command: cron runs `wasp-egress expire` every minute. (Before 10.11 a window's expiry was only checked when `wasp-egress` was next run, so a window nobody looked at again stayed open in Squid.) The CrowdSec LAPI is not on this list at all: the agent reaches it from the host, through the [outbound firewall](network-planning.md#outbound-firewall-optional-host-service-layer).

### File-sharing services

| Service | Hosts opened together |
|---|---|
| `dropbox` | `.dropbox.com`, `.dropboxusercontent.com` |
| `gdrive` | `.drive.google.com`, `.usercontent.google.com` |
| `onedrive` | `onedrive.live.com`, `1drv.ms`, `.1drv.com`, `api.onedrive.com`, `.microsoftpersonalcontent.com`, `.sharepoint.com` |
| `wetransfer` | `.wetransfer.com`, `.wetransfer.net`, `we.tl` |
| `box` | `.box.com`, `.box.net`, `.boxcloud.com`, `.boxcdn.net` |
| `syncedtool` | `activeit.syncedtool.com` |

A service opens as the whole set because a share link redirects: Dropbox hands the file over from `*.dropboxusercontent.com`, Drive from `drive.usercontent.google.com`. Opening only the host in the link fails at the redirect. MEGA is not offered: its files are decrypted in the browser, so no command-line download can fetch one.

```sh
doas wasp-egress.sh fileshare list
doas wasp-egress.sh fileshare open dropbox gdrive --for 30
doas wasp-egress.sh fileshare close
```

**`wp-import.sh fetch url` needs none of this.** Given a link on any of these services it opens that service for its own download, under its own tag, and closes it when the download ends or fails — without touching anything an operator opened for the same host. A file host that is not on the list can be named once with `wasp-egress import-source add <host>`; it is then opened the same way, one download at a time.

The installer used to ask whether to allow `activeit.syncedtool.com`. It no longer asks: SyncedTool is one of the services above, opened when it is needed and closed after.

### Two controls, and both are load-bearing

**Squid decides where traffic may go** — by destination name, read from the plaintext `CONNECT host:443` line. No TLS interception, no certificate authority on the VM, nothing decrypted.

**nftables decides WordPress cannot go round it.** This is the half that matters. WordPress's `WP_PROXY_HOST` is honoured only by code that chooses to honour it — a plugin calling `fsockopen()`, or `curl` without `CURLOPT_PROXY`, ignores it entirely. Without the firewall rule, the proxy filters only well-behaved traffic, which is not the traffic anyone is worried about.

| Scenario | Outcome |
|---|---|
| Core update to an allowlisted host | allowed |
| Plugin calls an unlisted API | denied by Squid, logged |
| Plugin uses `fsockopen()` direct | **denied by nftables** |
| SSRF to `169.254.169.254` | denied — hard deny, matched by IP |
| SSRF to a bare IP address | denied — IP literals are refused |
| `CONNECT` to an allowlisted host on port 22 | denied — tunnels aren't HTTPS |
| Squid stopped | **all web egress denied** — fails closed |
| WordPress proxy config removed | **still denied** — the firewall enforces it |

That last row is the test that distinguishes a boundary from a convention, which is why `wasp-egress test` checks it explicitly.

### The cost is real

Plugins calling unlisted services **will break** — payment gateways, mapping, fonts, licence checks. They break visibly and the log names what was blocked, but they break.

```sh
wasp-egress discovery     # what this site actually tried to reach
```

Denied destinations are **never promoted automatically**. Classify each as REQUIRED, MAINTENANCE, UNNECESSARY or SUSPICIOUS — a destination you cannot account for is a finding, not an allowlist entry. An allowlist grown by accepting whatever asked is not an allowlist.

### Egress the VM needs

A VM upgraded from an older release, or a site that gained a commercial plugin after it was built, can lack an entry it needs, and nothing says so: the plugin installs, then silently never updates or checks its licence. On one field site Ultimate Addons for Elementor was denied `support.brainstormforce.com` 134 times in a week.

`wasp-egress reconcile` adds what is missing, and only that. `wasp-upgrade.sh apply` runs it every time, and `check` lists what it would add. It adds:

- WordPress's own update servers, `.wordpress.org` and `.w.org`;
- for each commercial plugin or theme **installed** here (its directory exists), the server its licence and updates come from:

| Installed | Allowed |
|---|---|
| Elementor Pro (`elementor-pro`) | `.elementor.com` |
| Ultimate Addons for Elementor (`ultimate-elementor`), Astra Pro (`astra-addon`) | `support.brainstormforce.com` |
| Wordfence (`wordfence`) | `noc1.wordfence.com` |
| WPVulnerability (`wpvulnerability`) | `www.wpvulnerability.net` |
| Divi, Extra, Divi Builder | `.elegantthemes.com` |
| WPBakery (`js_composer`) | `.wpbakery.com` |
| Beaver Builder (`bb-plugin`, `bb-theme`) | `.beaverbuilder.com` |
| Kadence Pro (`kadence-pro`, `kadence-blocks-pro`) | `.kadencewp.com` |
| GeneratePress Premium (`gp-premium`) | `.generatepress.com` |

It never removes anything. It never puts back an entry you took out with `wasp-egress deny`; `allow --permanent` restores one. It does not list a parent such as `.wordpress.org` beside narrower entries such as `api.wordpress.org`, which Squid refuses as a whole file; it says so instead. Each addition goes into the file with the date and the plugin that needs it, and `discovery` names a denied host an installed plugin needs, with the command. Free plugins and themes update from wordpress.org and need nothing more; WASP's own tools (vulnerability feeds, CrowdSec, GeoIP, packages) run on the host, not through this proxy.

### Maintenance windows, not an open mode

There is no permanent "allow everything". A window takes a reason of at least ten characters, is capped at **60 minutes** (it was 120), records who opened it, emails the fact, and **closes itself** — every minute from cron, and on every command. A window opened on 10.10 is carried over on upgrade and capped the same way.

### Keeping it current

Squid is a pinned, digest-verified image on the same footing as WordPress, MariaDB and CrowdSec — not an `apk add` at container start, which could not be version-checked. It updates through the same path:

```sh
update.sh squid           # digest check, Ubuntu's fixes, CVE scan, rollback on failure
update.sh all             # includes Squid when egress is enabled
```

Ubuntu backports Squid's fixes into its **package**; the **image** is rebuilt rarely. In December 2026 `latest` was 13 months old, with six HIGH flaws that had a fix. So WASP (10.82) adds Ubuntu's security updates in a layer over the pinned image, built on the VM by `wasp-squid-image.sh`. `update.sh squid` offers that whenever the running image has a flaw with a fix, even if the pinned digest has not moved. The new image is used only after a completed scan, and only if WordPress still gets out through it; otherwise the old one comes back. The daily host scan names Squid when a new fix is out.

`wasp-squid-image.sh` does that work, and you rarely need it by hand. To see what a Squid image lacks without changing anything:

```sh
doas wasp-squid-image.sh flaws "$(doas podman inspect squid --format '{{.ImageName}}')"
```

No output means no HIGH or CRITICAL flaw with a fix. Exit code 3 means it could not be scanned, which is not the same thing.

### What it does not do

Filters **where** traffic goes, not what it carries. An approved destination that is itself compromised remains reachable, and data can still leave through an allowed host. That's the boundary of this control, and TLS interception — which would change it — is deliberately not implemented.
