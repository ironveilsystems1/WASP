<div align="center">
  <img src="docs/diagrams/banner-wasp.svg" alt="IronVeil Systems, WASP: WordPress that stays yours. A moving picture: a visitor comes in, an attacker is stopped at the wall, a hacked plugin cannot phone home, and the database has no way out at all." width="100%">

# WASP

One command on your Proxmox server builds a locked-down virtual machine for one
WordPress site, then watches it, backs it up and updates it.

[Manual](docs/manual/README.md) · [Architecture](ARCHITECTURE.md) · [Advisories](docs/ADVISORIES.md) · [What is proven, and what is not](TODO.md)
</div>

<!-- diagram:components -->
<img src="docs/diagrams/components.svg" alt="Components and trust boundaries. A visitor arrives through your reverse proxy and the firewall. WordPress asks the database, over a network of their own. The database has no way to the internet, whatever the firewall says. WordPress may only leave through Squid, to addresses on its list. CrowdSec reads the logs; this firewall, or the proxy in front, drops who it bans. Each night a backup is made and checked; the off-site copy needs a key the VM does not have." width="100%">

<details><summary>The same in words</summary>

1. A visitor arrives through your reverse proxy and the firewall.
2. WordPress asks the database, over a network of their own.
3. The database has no way to the internet, whatever the firewall says.
4. WordPress may only leave through Squid, to addresses on its list.
5. CrowdSec reads the logs; this firewall, or the proxy in front, drops who it bans.
6. Each night a backup is made and checked; the off-site copy needs a key the VM does not have.

</details>
<!-- /diagram -->

## The idea

About 91% of WordPress vulnerabilities are in plugins ([Patchstack, 2026](https://patchstack.com/whitepaper/state-of-wordpress-security-in-2026/)).
You do not control plugins. You can control what happens next.

<!-- diagram:compare -->
<img src="docs/diagrams/compare.svg" alt="The same attack, twice. Ordinary: passwords can be guessed all day. WASP: guessing is cut off, and admins need a second factor. Ordinary: a bad plugin can rewrite the site. WASP: it can do harm here, and cannot install more from wp-admin. Ordinary: it sends your data wherever it likes. WASP: it reaches only the addresses on the list. Ordinary: then it tries the other sites on the server. WASP: it has this site&#x27;s data. The others are out of reach. Ordinary: an update meets your visitors first. WASP: an update has to work beside the site first. Ordinary: nobody knows if the backup works until it is needed. WASP: the backup is restored every week, to be sure." width="100%">

<details><summary>The same in words</summary>

1. Ordinary: passwords can be guessed all day. WASP: guessing is cut off, and admins need a second factor.
2. Ordinary: a bad plugin can rewrite the site. WASP: it can do harm here, and cannot install more from wp-admin.
3. Ordinary: it sends your data wherever it likes. WASP: it reaches only the addresses on the list.
4. Ordinary: then it tries the other sites on the server. WASP: it has this site's data. The others are out of reach.
5. Ordinary: an update meets your visitors first. WASP: an update has to work beside the site first.
6. Ordinary: nobody knows if the backup works until it is needed. WASP: the backup is restored every week, to be sure.

</details>
<!-- /diagram -->

*"Ordinary" means one server with a web server, PHP and a database on default settings. A
good host closes some of these gaps: ask yours which.*

- **A hacked plugin cannot phone home.** The site reaches only the servers on its list.
  The firewall enforces it, so code that ignores the proxy is stopped too.
- **A stolen login is not enough.** Two-factor, a login page robots cannot find, and no
  way to install a plugin from wp-admin.
- **One site's problem stays one site's.** Each has a virtual machine of its own, on the
  same Proxmox server if you like, and its database has no route to anywhere.
- **An update proves itself first.** It runs beside the live site, on a view of the data
  that leaves out passwords, orders and messages. If it fails after the switch, the old one comes back.
- **A backup is restored, not assumed.** Every week, by itself. Off-site copies are
  encrypted with a key the server does not have.
- **A site you move in is treated as hostile** until it has been scanned. Known malware
  is kept out.
- **The machine is looked after too:** Alpine, its kernel, Podman and every image are
  patched and checked for known flaws each day.

When a check cannot finish, WASP stops or says so. It never reports a guess as a pass.

## Links that changed hands

A school links to the church down the road. The church lets its name lapse, a casino buys it, and
the school's page now sends children there. Nothing on the site changed, so no scan of it notices.
Links like that were found on [more than 5,000 school websites](https://www.tes.com/magazine/news/general/malicious-links-discovered-thousands-school-websites).

<!-- diagram:links -->
<img src="docs/diagrams/links.svg" alt="A link that changed hands. A school&#x27;s page links to the church down the road. The church lets the name lapse, and somebody buys it for the links. The link still says St Mary&#x27;s Church. It opens a casino. Nothing on the school&#x27;s site changed, so a scan of it finds nothing. So WASP asks where each link leads now, every day. You hear which page and why. The link goes, the words stay." width="100%">

<details><summary>The same in words</summary>

1. A school's page links to the church down the road.
2. The church lets the name lapse, and somebody buys it for the links.
3. The link still says St Mary's Church. It opens a casino.
4. Nothing on the school's site changed, so a scan of it finds nothing.
5. So WASP asks where each link leads now, every day.
6. You hear which page and why. The link goes, the words stay.

</details>
<!-- /diagram -->

WASP asks every day where each link on your site leads now, over DNS, and with a Hive also at the
registry and on the page itself. It matters as much to councils, clinics, charities, libraries
and anybody with an old website: [Who it helps](docs/WHO-IT-HELPS.md).

## In numbers

| | |
|---|---|
| Time to a working site | About 15 minutes, most of it waiting |
| Real WordPress malware found by signatures alone, on 2023 to 2026 samples the rules had never seen | 74% (56 of 76) |
| Files of published plugins wrongly called CRITICAL | 0 of 20,947 |
| Moving in a 920 MB site, unpacked, scanned and imported | About a minute |
| Checking a live site of 16,000 files for malware, every file | 28 to 41 seconds |
| Pages a second on a 2 CPU, 4 GB VM without a page cache | About 30, with the request filter on or off |
| Upgrading WASP on a running site | 12 to 22 seconds, on six live sites |
| Restoring an encrypted off-site backup | 33 seconds, measured on a small site |

How each was measured, and why not to read too much into it: [Measurements](docs/MEASUREMENTS.md).

## Is it for you?

| | WASP | A hosting panel (GridPane, SpinupWP) | A one-line Proxmox script |
|---|---|---|---|
| Best at | Sites where a break-in would be expensive | Many sites, quickly, with a web interface | Trying something out |
| Runs on hardware you control | Yes: your own Proxmox server. Nothing depends on ours | The server can be yours. The panel that runs it is theirs | Yes, your own Proxmox server |
| How many sites | One in each VM, and as many VMs as your server has memory for: 50 ordinary sites need about 100 GB | Many together on one server | One in each container |
| If one site is hacked | The others are separate VMs, each with its own system, database and firewall | They share a server, kept apart by user accounts | Up to you |
| What a hacked site can contact | Only its list | Up to you | Anything |
| Looks after itself later | Updates, scans, restore tests, alerts | Yes, and somebody to call | Mostly up to you |
| Web interface | No: a menu over SSH, and a page that shows many sites | Yes | No |
| Page cache | No: put one in front | Yes | No |
| Runs on | Proxmox only | Most cloud servers | Proxmox |
| Costs | Free. 2 to 4 GB of memory a site | [SpinupWP](https://spinupwp.com/pricing/) from $12 a month; [GridPane](https://gridpane.com/pricing) has a free plan | Free |

*Compared from their public pages in December 2026. Tell us if something is wrong.*

**Choose something else** if you want a control panel, dozens of small sites on a
server with little memory, or a platform that says yes to everything.

**Know before you start.** WASP is built and run by the IronVeil Systems team, who
keep their clients' sites on it. There is no support contract, and it has not had
an independent security audit. [TODO.md](TODO.md)
lists what is proven on real machines, what is only tested, and what is missing.

## Start

You need Proxmox VE 9, an SSH key, a domain, and somewhere for HTTPS to end.

```sh
apt install -y minisign      # the tool that checks the release is really ours
curl -fsSL -O https://raw.githubusercontent.com/ironveilsystems1/WASP/refs/heads/main/install.sh
chmod +x install.sh
./install.sh
```

Proxmox does not come with `minisign`, and without it nothing is installed: WASP checks
the release's signature before running any of it. Then it asks its questions, and creates
nothing until you say yes. Read [Plan](docs/manual/02-plan.md) first: it takes
twenty minutes and saves an evening.

## Read on

| You want to | Go to |
|---|---|
| Install it, and look after it | [The manual](docs/manual/README.md), also as a PDF with each release |
| See whether it is for a school, a council, a clinic, a charity | [Who it helps](docs/WHO-IT-HELPS.md) |
| Know why something works as it does | [Reference](docs/reference/), [Architecture](ARCHITECTURE.md), [Design notes](docs/design-notes.md) |
| Protect the Proxmox host under it | [The host's own firewall](docs/PROXMOX-FIREWALL.md) |
| Know about a flaw in the news | [Advisories](docs/ADVISORIES.md) |
| Run it for clients | [MSP runbook](MSP-RUNBOOK.md), [Support runbook](SUPPORT-RUNBOOK.md), [Incident playbook](INCIDENT-PLAYBOOK.md) |
| Watch many sites on one page | [WASP Hive](docs/HIVE.md) |
| Audit the code, yourself or with an AI agent | [AGENTS.md](AGENTS.md) |
| Review WASP's security from outside | [For an outside review](docs/AUDIT.md) |
| See what may come later | [Experimental roadmap](docs/EXPERIMENTAL.md) |
| Report a security flaw | hello@ironveil.systems, privately: [SECURITY.md](SECURITY.md) |

## Why I built this

I kept standing up WordPress for people and watching the same failures, in the same order:

1. **A plugin was four versions behind** and something walked in through it. The host was patched, the
   container was scanned, and nobody was looking at the actual door. About
   [91% of WordPress vulnerabilities](https://patchstack.com/whitepaper/state-of-wordpress-security-in-2026/) are in plugins.
2. **The "backup" was an empty file.** It had run every night for a year. Nobody had ever restored one,
   and the job had been failing silently since the second week.
3. **An update broke the site**, at a bad hour, with no way back except a snapshot somebody hoped existed.

Then I read about a fourth, where nobody breaks in at all. An old link on a page changes hands, and the
page goes on vouching for it:

| | |
|---|---|
| School websites found with links to pornography, violence or gambling | [More than 5,000](https://www.tes.com/magazine/news/general/malicious-links-discovered-thousands-school-websites) |
| Community council links on one Scottish council's site that led to offshore gambling | [16 of 69](https://www.gambling.com/uk/news/illegal-gambling-ads-found-on-scottish-councilsite) |
| Lapsed domains sold at auction for $3,000 or more that became gambling sites | [448 of 3,692](https://www.manilatimes.net/2026/10/12/tmt-newswire/globenewswire/backlinkingcom-audits-3692-expired-domain-sales-448-became-gambling-sites-and-charity-and-campaign-domains-now-lead-to-casinos/2443853) |
| Linked domains on our own clients' sites, the first time WASP looked | 55 checked: one free for anybody to buy, one registered again after the link was made |

A child clicks what the school's page offers. The school did nothing wrong, and nothing it owned would
have told it. The people who run these sites are usually one busy person with another job: in a school,
a clinic, a fire department, a church, a small shop. They cannot do this by hand, and they
should not have to.

Every one-click installer I tried solved *"get WordPress running."* None of them solved *"still be
running, still be yours, in six months."* So this one is opinionated about the boring things, because the
boring things are what actually fail. The database should not be reachable from anywhere. An update should
have to prove itself on a throwaway copy before it touches the live site. A backup nobody has restored is
not a backup. And somebody should look, every day, at where the links lead.

It is also honest about where it stops. Every control here states its own limits, because a control you
trust too much is worse than one whose edges you know. It is free, because the places that need it most
are the ones without a budget for it.

— **IronVeil Systems DevOps**

---

WASP is currently `10.92`. What changed: [CHANGELOG.md](CHANGELOG.md).
[MIT licence](LICENSE), © 2026 IronVeil Systems. It stands on other people's work, above
all Alpine Linux, Podman, CrowdSec, Squid, Trivy and Jeff Starr's
[8G Firewall](https://perishablepress.com/8g-firewall/): all credited in [NOTICE.md](NOTICE.md).
[Contributing](CONTRIBUTING.md). If you find something this gets wrong, that is the most
useful thing you can send.
