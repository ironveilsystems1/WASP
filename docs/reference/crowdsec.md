# CrowdSec, AppSec and threat intelligence

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Threat intelligence (CrowdSec CTI)

Turns *"an IP was banned"* into *"this is a Dutch-hosted HTTP scanner that has been brute-forcing WordPress across five countries since June."*

```sh
wp-hardening.sh cti-key <key>       # once
wp-hardening.sh cti 45.148.10.62
wp-hardening.sh cti --status        # quota used this month
```

```
  Reputation   : malicious
  Network      : Techoff Srv Limited (NL)
  Noise score  : 8 / 10   (10 = hits everyone constantly)
  Behaviours   : HTTP Scan, HTTP Bruteforce
  Top attacks  : crowdsecurity/http-probing, crowdsecurity/http-bf-wordpress_bf
  Targets      : US 34%, DE 18%, FR 11%, GB 9%, NL 5%
```

### Three ways to use it

| | Cost | When |
|---|---|---|
| **On demand** — `wp-hardening.sh cti <ip>` | 1 lookup | An address you're actually investigating |
| **Timeline enrichment** — `wp-forensics.sh timeline --around <file> --enrich` | 1 per distinct public IP in the window | After a malware finding, to see what the addresses around it are known for |
| **Automatic ban enrichment** — opt-in at install | 1 per new login-guard ban | Only sensible with a purchased key |

Timeline enrichment skips private and container addresses — they cost quota and CTI knows nothing about them.

**Automatic enrichment covers login brute-force bans only**, never generic `http-probing` ones. An address that reached your login form and failed repeatedly is targeting *this* site; a probing ban is background noise hitting everyone, and enriching those is how a month's budget disappears in a day.

The installer defaults this to **no** below 100 lookups/month and warns if you enable it anyway.

### The quota is the design constraint

The free Community key allows **40 lookups per month** — not per day. Unused quota doesn't roll over. Older blog posts and documentation say 50/day; that figure is out of date, and building against it would burn a month's budget in an afternoon.

So this is **deliberately not wired into ban notifications.** A WordPress site bans dozens of addresses a day and nearly all are commodity scanners — spending the entire monthly budget confirming that would leave nothing for the address that actually matters. It's an operator command for when one does: the IP in a malware timeline, or a repeat offender that reached the login form.

- Answers cached **7 days** — CTI describes weeks of behaviour, so a same-week repeat buys nothing and costs quota
- A local counter **refuses** at the budget rather than exhausting it silently; discovering the quota is gone at the moment an address matters is the failure worth avoiding
- Paid key? `wp-hardening.sh cti-key <key> 5000`

**A 404 is informative, not a failure.** It means the address hasn't been seen attacking anyone in CrowdSec's network — not innocence, but not a known mass-scanner either.

**Check `false_positives` before acting.** CTI flags crawlers, monitoring services and CDNs. Permanently banning Googlebot is a self-inflicted outage.

CTI describes what an address does **globally**. For what it did to *your* site, `wp-forensics.sh timeline` is the tool.

## Request inspection: CrowdSec AppSec (optional)

By default CrowdSec on WASP reads **logs**. It sees an exploit attempt after Apache has served it, and bans the address so the *next* request is dropped. **AppSec** moves the check in front of the application: every PHP request, body included, is shown to CrowdSec's AppSec component *before WordPress runs*. If a rule matches, the request gets a 403. The difference is banning the scanner after its exploit attempt versus refusing the attempt itself.

It is **off by default** and offered at install (or later with `wasp-appsec.sh on`, menu → All tools → Security → 28), because it costs memory and CPU.

**Light ruleset only.** WASP loads in-band rules only:

- CrowdSec's virtual patches (`crowdsecurity/appsec-virtual-patching`), one targeted rule per known plugin or core CVE;
- the generic rules (`crowdsecurity/appsec-generic-rules`).

The **OWASP Core Rule Set is not loaded**, in band or out of band. The configuration is `payload/crowdsec/appsec/wasp-appsec-light.yaml`.

> **Measured on 10.64:** 53 to 68 MB for the CrowdSec container on six live sites just after
> switching AppSec on, about 4 ms more a page, and no fewer pages a second at 20 visitors at once
> ([Measurements](../MEASUREMENTS.md#many-visitors-at-once)).
>
> **Memory: read this before switching it on.** CrowdSec 1.8.x has an **open report of AppSec memory growing without bound under load**: [crowdsecurity/crowdsec#4797](https://github.com/crowdsecurity/crowdsec/issues/4797). The cause is the coraza transformation cache. The reporter saw ~2.5 GB with the CRS out of band; the fix is milestoned for 1.8.3. The light ruleset runs far fewer transformations, but the same code is in the path. So:
>
> - **The cap.** The CrowdSec container stays capped at **512 MB**, as it always has been.
> - **The watchdog.** It runs every 5 minutes and restarts CrowdSec at **448 MB**, before the kernel kills it. Each restart is logged with the reason and counted on the WASP Hive.
> - **During a restart (~15 s):** requests pass **uninspected** (fail-open, the default) and log detection pauses.
> - **Recommended:** **2 GB RAM and 2 vCPU** for a VM running AppSec. The installer says so if the VM is smaller.
>
> **CPU:** one extra local HTTP round trip per PHP request, typically 1–5 ms, never more than the 200 ms timeout. Under a flood that is CPU the site does not get.

**What is inspected, and what is not:**

- **PHP requests only.** Static files never reach PHP. On a WordPress site, every endpoint an attacker can exploit is PHP.
- **Bodies up to 128 KiB** (`--max-body`, at most 1 MiB). A larger request is still checked by URI, arguments and headers, but its body is not forwarded. This is logged.
- **Multipart uploads.** The form fields are forwarded; the uploaded files are not. PHP never runs from uploads on WASP, and that is the control that covers an uploaded file.
- **Rule results.** A match on a rule that asks for a captcha or challenge gets a plain 403: there is no captcha page on this path.

**How it is wired:**

1. **The forwarder.** `payload/php-conf/wasp-appsec.php` is mounted into the WordPress container and loaded with `auto_prepend_file`, before any WordPress or plugin code. It follows CrowdSec's AppSec protocol: the original method, URI, host, user agent and HTTP version in `X-Crowdsec-Appsec-*` headers, the client address as mod_remoteip resolved it, the original headers and the body. A client cannot choose the address AppSec judges, because any `X-Crowdsec-Appsec-*` header it sends is dropped. The forwarder never uses the container's egress proxy settings.
2. **The listener.** It runs inside the CrowdSec container on port 7422. The only client allowed to reach it is the WordPress container (10.89.10.3 → 10.89.10.1), by one firewall rule (`wasp:appsec`, managed by `wasp-fw-rule.sh`). Every request must also carry a bouncer API key.
3. **The API key.** On a VM with a local LAPI, `wasp-appsec.sh on` makes the key itself. On a VM that reports to a **central LAPI** (upstream mode, the usual setup behind a reverse proxy), AppSec checks the key against that LAPI, so the key is made there:

   ```sh
   cscli bouncers add <vm>-appsec                    # on the LAPI host
   doas wasp-appsec.sh on --key-file /root/appsec.key   # on the VM
   ```

   At install, the same key can be pasted when AppSec is chosen. The key sits in the secrets directory WordPress can read, because PHP has to send it. A bouncer key reads the decision list and changes nothing, so a compromised site that takes it learns which addresses are banned and nothing more.
4. **It checks itself, and rolls itself back.** If the listener does not come up, or refuses the key, everything is undone: the listener config, the firewall rule and the forwarder. CrowdSec is then restarted as it was. Once it is on, `wasp-appsec.sh test` proves three things:
   - the engine allows a clean request;
   - the engine blocks CrowdSec's own test URI;
   - the same test request **through the site** gets a 403, which is the end-to-end check.

**If AppSec cannot be reached** (CrowdSec restarting or stopped), requests pass uninspected by default and the failure is logged once a minute. `--fail-closed` refuses them with a 503 instead. Choose fail-closed only if the site would rather be down than uninspected.

**One conflict to know about.** A plugin firewall that sets its own `auto_prepend_file` (Wordfence's "extended protection", for example, through `.htaccess` or `.user.ini`) replaces this forwarder for the site's requests. `wasp-appsec.sh status` detects it. Keep one of the two.

```sh
doas wasp-appsec.sh status          # on/off, listener, memory vs threshold, restarts
doas wasp-appsec.sh on              # local LAPI;  add --key-file F on an upstream VM
doas wasp-appsec.sh test            # engine allows clean, blocks test; site blocks test
doas wasp-appsec.sh off
```

**The firewall rule it adds is managed by `wasp-fw-rule.sh`.** The same
tool holds the one rule `wasp-egress.sh hive set` may add for a WASP Hive on
a port other than 443. Each rule is named (`wasp:appsec`, `wasp:hive`),
applied to the running ruleset, and persisted in
`/etc/wp-install/wasp-rules.nft`, which `/etc/nftables.nft` includes. It is
checked with `nft -c` before it is kept, so a rule that does not load is
never left for the next boot. `wasp-fw-rule.sh list` shows both, live and on
disk. Output rules are inserted above the restricted egress list's final
drop, so `wasp-fw-rule.sh` refuses Proxmox management and mail ports outright.

> **Before 10.13 AppSec was claimed and not running.** Every WASP VM installed the `crowdsecurity/appsec-wordpress` collection. Nothing had ever configured an AppSec listener, or anything to send requests to one, so those rules inspected nothing. The install banner nevertheless listed "appsec-wp" among the active layers. The banner and this page now say what runs. The compliance view (WASP Hive) scores application-layer filtering as **partial** without AppSec and **pass** with it.

## A map of the attacks

```
doas wasp-attack-map.sh                      # the last 24 hours
doas wasp-attack-map.sh --live               # drawn again every 30 seconds
doas wasp-attack-map.sh --since 7d --site example.com
```

![The attack map, with invented attacks](../assets/screens/map.svg)

A world map in the terminal, with the countries, what was tried, which site, and the
latest few. It asks the CrowdSec this VM reports to. **The free account on CrowdSec's
website hides alerts over its monthly quota; your own engine does not.** It keeps a week,
at most 5,000 alerts, unless you changed that. On a VM that reports to a central LAPI you
see every site that does.

- Community blocklists are not drawn: those addresses never attacked you, they were
  refused before they could.
- A point is where an address is registered. The attacker is usually somewhere else.
- Another machine's CrowdSec, such as a mail server's:
  `ssh mail cscli alerts list --since 24h --limit 0 -o json | wasp-attack-map.sh --file -`
- No dots on your console? `--ascii`.
