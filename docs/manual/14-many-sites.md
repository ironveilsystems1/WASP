# 14. Many sites

The third site is where habits stop being enough.

- **One page for all of them.** [WASP Hive](../HIVE.md) is a small separate VM. Each
  site reports to it every fifteen minutes: version, scans, backups, flaws. New attacks follow
  every two, for the map. It can look
  and cannot touch, so breaking into it gives nobody your sites. Join a VM by pasting
  the line the Hive prints: `doas wasp-hive-report.sh enroll <line>`.
<!-- diagram:hive -->
<img src="../../docs/diagrams/hive.svg" alt="Many sites on one page. Each site sends its own report, over a connection it opens. New attacks follow every two minutes, and are kept for a year. The Hive compares each site with what it should be. Your team sees every site on one page. A site that goes quiet is shown as stale, not as healthy. It holds no key to any site: break in, and you still cannot change one." width="100%">

<details><summary>The same in words</summary>

1. Each site sends its own report, over a connection it opens.
2. New attacks follow every two minutes, and are kept for a year.
3. The Hive compares each site with what it should be.
4. Your team sees every site on one page.
5. A site that goes quiet is shown as stale, not as healthy.
6. It holds no key to any site: break in, and you still cannot change one.

</details>
<!-- /diagram -->

- **One place for what you bought.** Upload a paid theme or a client's own plugin to the Hive
  once, signed with your key, and each site can fetch it: `doas wasp-library.sh install NAME`.
  The site checks your signature itself, so the Hive still cannot put anything on it. The
  Hive's Library page has the signing steps for Windows, Mac and Linux.
- **One CrowdSec for all of them,** on the proxy. An address that attacks one site is
  banned from every site.
- **One place that asks "is it up?"** and is not on the same server.
- **A record for each client:** address, slug, who may ask for changes, where backups
  go, who holds the key, what was accepted and why.
- **The same day each week** for updates. Try each on the least important site first.

| Every | Do |
|---|---|
| Day | Read the alerts. There should be none |
| Week | The [weekly checklist](../WEEKLY-CHECKLIST.md): plugin updates, restarts that are due, Monday's reports |
| Month | `update.sh` on each, one off-site restore drill, who still has an administrator account |
| Half year | The Alpine release, a whole-VM restore, the DNS records |
| Year | Could somebody else run this for a month? |

**What to promise a client.** The [MSP runbook](../../MSP-RUNBOOK.md) has recovery
times, a monthly report, onboarding and leaving, as templates to argue about before you
sign them.

More: [Fleet](../FLEET.md), [Running many sites](../reference/fleet.md).

## A staging copy

A place to try a big change: a clone of the VM under another name. **A clone wakes up as production**, with the same
address, the same mails to customers and the same off-site folder. So its network cable stays unplugged until it has
been told what it is.

On the Proxmox host (500 is the site, 590 the copy):

```sh
qm clone 500 590 --name staging-example --full
qm config 590 | grep ^net0                  # copy that line; leave out the MAC address
qm set 590 --net0 virtio,bridge=vmbr0,tag=20,link_down=1    # your bridge and tag
qm set 590 --onboot 0
qm start 590
```

In the copy's console in Proxmox (SSH cannot reach it yet):

```sh
doas wasp-staging.sh make staging.example.org 10.0.0.99/24 10.0.0.1
doas poweroff
```

It refuses while a cable is plugged in, so it cannot be run on the live site by mistake. It removes the off-site, Hive,
SIEM and mail settings from the copy, gives it its own address, name and keys, and points the site's links to the new
name. From then on WordPress there sends no mail, calls nothing but WordPress.org, and is hidden from Google.

Then plug the cable in and look:

```sh
qm set 590 --net0 virtio,bridge=vmbr0,tag=20
qm start 590
qm guest exec 590 -- /usr/local/bin/wasp-staging.sh check
```

- **Let only your own addresses reach it** in the proxy. It holds real customers' data.
- **Keep it out of the backup job**, or it fills the backup server with a second copy of the site.
- **Payment and booking plugins keep production's keys.** WordPress cannot call them from the copy, but scripts in your
  browser can. Switch them to test mode before you try a purchase.
- **Throw it away afterwards**, and repeat the change on the live site. There is no way back from staging to live:
  orders and messages that came in meanwhile would be lost.
