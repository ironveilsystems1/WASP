# What an outside checker says about a site

*Part of the reference behind the [WASP manual](../manual/README.md).*

Clients and insurers type a site's name into [web-check.xyz](https://web-check.xyz/) or an
attack-surface scanner, and send you the picture. WASP (10.86) looks at the same public
things first, every day, and says whose job each one is. The tool is `wasp-outside.sh`; it changes nothing.

```sh
doas wasp-outside.sh check     # ask now
doas wasp-outside.sh show      # the last answer
```

In the menu: **1 Check my site, 5 What do outsiders see?** The [Hive](../HIVE.md) (2.12) shows it for
all your sites. The VM opens the site's own public address, and asks Cloudflare's resolver for
the domain's public records. It sends nothing to those checkers.

## Whose job is it

| Point | A new WASP site | Whose job |
|---|---|---|
| http leads to https, HSTS, a valid certificate | with [the proxy settings we print](reverse-proxy.md) | Proxy |
| CSP, `nosniff`, framing, referrer, permissions, opener and resource policy | yes | WASP. The proxy must pass them on |
| No version numbers, no cookie for a visitor, nothing over plain http | yes, until a plugin or theme changes it | The plugin |
| `robots.txt`, sitemap, description, sharing picture | the first two by themselves | You, per page: the box "Search & sharing" |
| [`security.txt`](reverse-proxy.md#securitytxt) | asked at install | You choose the address, WASP renews the date |
| CAA, DNSSEC, SPF, DMARC | no: they are not on the VM | The domain's DNS. The check prints each record to add |

## What a checker may still complain about

- **"No firewall detected."** Checkers know the big names by their response headers. WASP has one ([CrowdSec](crowdsec.md)) and does not announce it.
- **"The policy allows inline scripts."** True: WordPress and nearly every theme need them. ZAP adds that pictures and forms may use any https address: also true, and [on purpose](reverse-proxy.md). [Why, and what it still stops](reverse-proxy.md).
- **"Missing Cross-Origin-Embedder-Policy."** Left out on purpose: it would break maps, videos and pictures from other sites.
- **"The certificate expires within a week."** Let's Encrypt also issues certificates for seven days. That is healthy while they renew: WASP warns when a third of the time is left.
- **A 403, or half of it failed.** The checker was turned away: by your country rule if its server is abroad, or by CrowdSec for asking too much at once. It then graded the refusal page. That is the site working. To see the real grades, let countries in for ten minutes, or use the check above.

## ZAP

[ZAP](https://www.zaproxy.org/) is the free scanner that auditors point at a site. Every push of WASP
runs its **passive** scan against a new site: it reads what the site sends and attacks nothing. A
finding of Medium or more that [`test/zap-accepted.txt`](../../test/zap-accepted.txt) does not explain stops the release.

To look at one of your own, on your workstation with Docker:

```sh
docker run --rm -t ghcr.io/zaproxy/zaproxy:stable zap-baseline.py -t https://www.example.com
```

| | Passive (`zap-baseline.py`) | Active (`zap-full-scan.py`) |
|---|---|---|
| Does | reads pages | attacks: thousands of requests, forms filled in and sent |
| Where | your own sites | **a test VM only**, never a client's site |
| Measured on a small new site, 2 cores | 18 seconds, half a gigabyte of memory | 2 minutes, the same memory |

CrowdSec may block the address it comes from: that is the site working. Scan only what is yours, or what you have
written permission for.

A good grade says the front door is tidy. It says nothing about an old plugin:
[scanning](scanning.md) does.
