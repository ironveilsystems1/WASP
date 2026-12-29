# Who it helps

WASP is for a site where a break-in, or an embarrassing link, costs more than the server does.
Some of what it checks matters most to people who never thought of their website as a risk.

## Links that changed hands

You link to a church, a club, a supplier. Years later they stop paying for the name, somebody
buys it, and your page now sends people to a casino or to pornography. Your site was not hacked and
nothing on it changed, so nothing that scans your site can tell you.

<!-- diagram:links -->
<img src="diagrams/links.svg" alt="A link that changed hands. A school&#x27;s page links to the church down the road. The church lets the name lapse, and somebody buys it for the links. The link still says St Mary&#x27;s Church. It opens a casino. Nothing on the school&#x27;s site changed, so a scan of it finds nothing. So WASP asks where each link leads now, every day. You hear which page and why. The link goes, the words stay." width="100%">

<details><summary>The same in words</summary>

1. A school's page links to the church down the road.
2. The church lets the name lapse, and somebody buys it for the links.
3. The link still says St Mary's Church. It opens a casino.
4. Nothing on the school's site changed, so a scan of it finds nothing.
5. So WASP asks where each link leads now, every day.
6. You hear which page and why. The link goes, the words stay.

</details>
<!-- /diagram -->

This is not rare, and it is not only schools:

| Who | What was found |
|---|---|
| Schools | Links to pornography, gambling and other harmful pages on [more than 5,000 school websites](https://www.tes.com/magazine/news/general/malicious-links-discovered-thousands-school-websites), after the addresses changed hands. A company that checks school sites against government requirements found them, and Tes opened some of the links itself (Tes, November 2026) |
| Councils | [16 of 69 community council links](https://www.gambling.com/uk/news/illegal-gambling-ads-found-on-scottish-councilsite) in one Scottish council's directory led to offshore gambling (BBC Scotland, August 2026) |
| Health services | [At least three NHS trusts](https://www.ccn.com/news/crypto/nhs-casino-hack-mystery-deepens-second-trust-links-patients-gambling/) sent stroke and brain injury patients to a former health site that now shows a casino (CCN, September 2026; why it changed is not confirmed) |
| Charities and campaigns | Of 3,692 lapsed domains sold at auction for $3,000 or more, [448 became gambling sites](https://www.manilatimes.net/2026/10/12/tmt-newswire/globenewswire/backlinkingcom-audits-3692-expired-domain-sales-448-became-gambling-sites-and-charity-and-campaign-domains-now-lead-to-casinos/2443853), a medical charity's and a UN-backed health campaign's among them (Backlinking.com, October 2026) |

We found it at home as well. When the check first ran over sites we look after, 55 linked domains
in all, one was no longer registered and could be bought by anybody, and one had been registered again after the link was made.

### What schools are being told, and what they ask for

From the same [Tes report](https://www.tes.com/magazine/news/general/malicious-links-discovered-thousands-school-websites):

- **How it happens:** a learning resource, a charity or a website closes or moves, its old address is
  free, and somebody else fills it.
- **England's children's commissioner** wants schools to check their links regularly.
- **The teachers' union NEU** answers that a school's website is often one busy person's extra job, and
  that nobody can do this by hand. It asks for a simple tool that finds such links and warns the school.
- **A trust that was hit** says it coped because it had specialists, and that many have none.

That is the gap this check fills: it runs every day by itself, and writes only when a link has to go.

**What WASP does about it, every day:** it lists every other site your pages link to and asks where
each leads now.

- **From the site's own VM, over DNS alone.** Does Cloudflare's family filter call the domain adult
  or malicious? Does it still exist? Is it parked with a domain seller?
- **With a [Hive](HIVE.md).** Was the name registered again after you linked to it? Did the owner let
  it run out? Does the page talk like a casino, an adult site or a pill shop? The filter does not
  class gambling, so for that you need the Hive.
- **Then an email** with the page, the words that are linked and the reason. One command takes the
  link out and leaves the words. [How it works](reference/scanning.md)

**Who gets the most from it**

| | Why |
|---|---|
| **Schools and school trusts** | Children click what the school's page offers. A filter in the building does not help at home, and nobody on the staff has time to try every link |
| **Councils, parishes, community directories** | Hundreds of links to small groups that come and go |
| **Clinics, hospitals, care homes** | Old leaflets and self-help pages send patients to addresses nobody watches |
| **Charities, churches, clubs** | On both sides of it: you link to each other, and your own old name is the one that gets bought |
| **Libraries, universities, local papers** | Archives of ten or twenty years, where many of the addresses have lapsed |
| **Agencies that run many sites** | One Hive checks them all, and a domain linked from ten sites once |

**What it does not do.** It reads WordPress sites that WASP runs. It does not look at pictures and
scripts loaded from other sites, or at links inside PDFs. A lapsed domain that still looks ordinary
can get past it. It is a check on your own pages: it does not replace the filter on a school's network, and
it is no certificate for any safeguarding rule.

**Not on WASP?** The Hive's [`linkcheck.py`](https://github.com/ironveilsystems1/hive/blob/main/hive/linkcheck.py)
needs nothing but Python 3 and checks a domain from any computer: `python3 linkcheck.py --domain stmarys.example`

**If a name is yours:** keep paying for it for as long as others link to it, also after the club
has moved or the campaign is over. It costs a few dollars a year.

## The rest of it, by who you are

| You are | What helps you most |
|---|---|
| **A school** | Nobody becomes an administrator unnoticed. Two-factor for staff. Pupils' data stays in one VM, and a hacked plugin can send it only to addresses on the list |
| **A clinic or a law firm** | The same list for what may leave, a daily record of which controls are on, and copies that are really restored |
| **A shop** | Updates are tried beside the live shop. A page loads scripts only from the site itself and the places you allow, which stops many card skimmers, though not one written into the page itself ([embeds](reference/reverse-proxy.md)) |
| **A fire department, a town, a club** | It runs by itself: one email when something needs you, and a report on Monday |
| **An agency or an IT provider** | One page for every client, one set of rules, and one client's trouble stays in one VM |

None of this is a compliance certificate. The Hive shows how a site stands against five common
frameworks, and says which parts it cannot see.
