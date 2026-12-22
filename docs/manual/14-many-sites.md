# 14. Many sites

The third site is where habits stop being enough.

- **One page for all of them.** [WASP Hive](../HIVE.md) is a small separate VM. Each
  site reports to it every fifteen minutes: version, scans, backups, flaws. It can look
  and cannot touch, so breaking into it gives nobody your sites. Join a VM by pasting
  the line the Hive prints: `doas wasp-hive-report.sh enroll <line>`.
<!-- diagram:hive -->
<img src="../../docs/diagrams/hive.svg" alt="Many sites on one page. Each site sends its own report, over a connection it opens. The Hive keeps them, and compares each with what it should be. Your team sees every site on one page. A site that goes quiet is shown as stale, not as healthy. It holds no key to any site: break in, and you have only a list." width="100%">

<details><summary>The same in words</summary>

1. Each site sends its own report, over a connection it opens.
2. The Hive keeps them, and compares each with what it should be.
3. Your team sees every site on one page.
4. A site that goes quiet is shown as stale, not as healthy.
5. It holds no key to any site: break in, and you have only a list.

</details>
<!-- /diagram -->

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
