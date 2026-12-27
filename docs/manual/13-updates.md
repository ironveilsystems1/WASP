# 13. Updates

Five things get updated, in five ways.

| What | How | When |
|---|---|---|
| Alpine: kernel, SSH, Podman | By itself, nightly. You restart when told | As told |
| Plugins and themes | `doas wp-plugins.sh update-plugins <slug>` | Weekly, and at once for a known flaw |
| WordPress, PHP, MariaDB, CrowdSec, Squid | `doas update.sh` | Monthly, and at once for a known flaw |
| WASP itself | `doas wasp-upgrade.sh` | When a release comes out |
| The Alpine release | `doas wasp-os-upgrade.sh` | Twice a year |

**Take a Proxmox snapshot before each of the last three,** and delete it after a few
days.

## The containers

```sh
doas update.sh check      # what is running and what is newer. Changes nothing
doas update.sh wp         # WordPress and PHP
doas update.sh db         # MariaDB
doas update.sh crowdsec
doas update.sh squid
```

`update.sh` scans the new image, and refuses it if the scan cannot finish. For
WordPress it starts the new version beside the old one and tests it before the switch.
That copy sees the site's content but not its password hashes, orders or form entries.
If the new version does not work once it is live, the old one is put back.

<!-- diagram:update -->
<img src="../../docs/diagrams/update.svg" alt="How WordPress is updated. The new image is scanned; a scan that cannot finish stops the update. It starts beside the live site, and visitors notice nothing. It can read the site&#x27;s content, change nothing, and see no passwords. If it does not work, it is removed and the site was never touched. If it does, they change places. Something wrong after all? The old one goes back by itself. Healthy: the old one is removed." width="100%">

<details><summary>The same in words</summary>

1. The new image is scanned; a scan that cannot finish stops the update.
2. It starts beside the live site, and visitors notice nothing.
3. It can read the site's content, change nothing, and see no passwords.
4. If it does not work, it is removed and the site was never touched.
5. If it does, they change places.
6. Something wrong after all? The old one goes back by itself.
7. Healthy: the old one is removed.

</details>
<!-- /diagram -->

**For a site that matters, rehearse first.** This tries the whole update on a copy and stops:

```sh
doas update.sh wp 7.2-php8.5-apache --rehearse    # production is not touched
doas update.sh wp 7.2-php8.5-apache --isolated    # the same, then the real update
```

The copy has the site's content without passwords, orders or addresses, on a network with no way out. The new
WordPress upgrades that copy, and the front page is asked for again. It needs free disk of about three times the
database plus 700 MB, 600 MB of free memory, and some minutes. It is removed afterwards, whatever happens. It does
not click through the site for you: for that, [make a staging copy](14-many-sites.md#a-staging-copy).

If the scan finds a serious flaw that has a fix, you can wait for a better image, or
accept it in writing, with an end date. You are reminded before it runs out.

## Plugins

**A paid plugin: install the vendor's zip through WASP.** `doas wp-plugins.sh install-file <file.zip>` updates it, and
keeps the zip as the list its files are compared with. Updated it in another way? `doas wasp-known-good.sh paid` says
which zip is missing.

One at a time, and look at the site after each. WordPress applies its own small
security releases. Nothing else updates without you: automatic plugin updates have
themselves been how sites were broken into.

## WASP

```sh
doas wasp-upgrade.sh check      # what would change
doas wasp-upgrade.sh apply
doas wasp-upgrade.sh rollback   # if you need to
```

It checks the release against the key your VM was built with. A tool you changed by
hand stops it, and it says which. Your settings and content are not touched. Going back
puts the tools back; protections it added to the firewall and the kernel stay.

## The next Alpine release

Alpine stops fixing Podman in a release soon after the next one comes out, so do this
within a month or two.

```sh
doas wasp-os-upgrade.sh check
doas wasp-os-upgrade.sh apply     # after a snapshot. The site is down for some minutes
```

## Passwords and keys

`doas wp-rotate-secrets.sh salts` signs everybody out, and `db` changes the database
password everywhere it is used. Do both after a break-in or when someone with access
leaves.

More: [Updating](../reference/updating.md).
