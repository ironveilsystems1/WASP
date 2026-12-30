# 16. Commands, files and schedule

`doas wasp-menu` reaches nearly all of these. Most commands print their options when run
with `help` or with nothing.

## I want to...

| ...do this | Command |
|---|---|
| See if everything is all right | `doas validate-wordpress.sh` |
| See what is urgent | `doas wasp-triage.sh` |
| Check Alpine, the kernel, Podman and the images | `doas wasp-host-scan.sh` |
| Look for malware now | `doas wp-malware-scan.sh full` |
| Compare every plugin file with the published copy | `doas wp-malware-scan.sh known` |
| See what each plugin is compared with | `doas wasp-known-good.sh status` |
| Compare paid plugins with their vendor's zip | `doas wasp-known-good.sh paid` |
| See what is in quarantine, why, and undo it | `doas wp-malware-scan.sh quarantined` |
| Try a WordPress update on a copy first | `doas update.sh wp <version> --rehearse` |
| Turn a clone into a staging copy | `doas wasp-staging.sh make <name> <address/bits> <gateway>` |
| See what outside checkers say about the site | `doas wasp-outside.sh check` |
| See known flaws in plugins | `doas wp-plugins.sh vulns` |
| See where the list of flaws comes from | `doas wp-plugins.sh vuln-sources` |
| Add a Wordfence token, or the optional second | `doas wp-plugins.sh set-key wordfence <token>`, `doas wp-plugins.sh set-key wordfence2 <token>` |
| Update a plugin | `doas wp-plugins.sh update-plugins <slug>` |
| Remove WordPress's own themes nobody uses | `doas wp-plugins.sh shipped-themes --remove` |
| Install a plugin or theme I bought | `doas wp-plugins.sh install-file <file.zip> --activate` |
| Install one the Hive keeps for all sites | `doas wasp-library.sh list`, then `install NAME` |
| See what images are out of date | `doas update.sh check` |
| Update WordPress and PHP | `doas update.sh wp` |
| Upgrade WASP | `doas wasp-upgrade.sh check` |
| Let someone in who is locked out | `doas wasp-users.sh` |
| Stop a hacked plugin from changing the site's code | `doas wasp-code-lock.sh check`, then `on` |
| See the attacks on a map | `doas wasp-attack-map.sh` |
| Open a server the site needs | `doas wasp-egress.sh allow <domain>` |
| See what the site tried to reach | `doas wasp-egress.sh discovery` |
| Find out why mail fails | `doas wp-mail.sh doctor` |
| Print the settings for Nginx Proxy Manager or NPMplus | `doas wp-hardening.sh nginx-snippet` |
| See whose address reaches the site | `doas wp-hardening.sh proxy-check` |
| Change the key backups are locked with | `doas wasp-offsite-backup.sh set-key <age1...>` |
| Back up the database now | `doas wp-db-backup.sh` |
| Prove a backup restores | `doas wasp-selftest.sh restore-test` |
| Show that past backups restored | `doas wasp-selftest.sh history` |
| Publish where to report a security flaw | `doas wp-hardening.sh security-txt <email>` |
| Bring a site in | `doas wp-import.sh restore` |
| Find broken or spam links | `doas wp-links.sh broken`, `doas wp-links.sh spam` |
| Put up a maintenance page | `doas wasp-site.sh maintenance on` |
| Delete stored form submissions after 30 days | `doas wasp-site.sh forms keep 30` |
| Run a WP-CLI command | `doas wasp-wp <command>` |
| Make a file to send for help | `doas wasp-capture.sh report` |

## What runs by itself

Times are UTC.

| When | What |
|---|---|
| Every 2 minutes | New attacks and blocks go to the Hive, if the site has joined one |
| Every 5 minutes | WordPress's own scheduled tasks; is the site up |
| Every 15 minutes | Temporary openings that have run out are closed |
| Hourly | New administrators |
| 02:00 | Database backup, then the off-site copy |
| 03:00 | Alpine's security updates |
| 03:30 | Planted and changed files; signatures on Sunday |
| 05:20 | Alpine, the kernel, Podman and the running images |
| 06:30 | Known flaws in plugins, themes, WordPress and PHP |
| 09:00 | The certificate |
| Sunday 05:30 | A backup is restored to a scratch database |
| Monday 04:30 | WASP's own files against the signed release |
| Monday 07:15 | The weekly report |

## Where things are

| What | Where |
|---|---|
| The site | `/home/wpuser/wp/html/` |
| Apache's and PHP's settings | `/home/wpuser/wp/apache-conf/`, `/home/wpuser/wp/php-conf/` |
| Database copies | `/root/wp-db-backups/` |
| Passwords made at install | `/root/.wp-credentials` |
| WASP's settings | `/etc/wp-install/` |
| Wordfence tokens, and which lists to use | `/etc/wp-install/vuln-sources.conf` |
| Firewall rules | `/etc/nftables.nft` |
| Sites waiting to be imported | `/var/lib/wasp-import/incoming/` |
| Files taken out of the site | `/var/lib/wp-quarantine/` |
| The install log | `/var/log/wp-install.log` |

The full lists: [Commands and files](../reference/commands-and-files.md).
