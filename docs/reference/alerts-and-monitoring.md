# Alerts and monitoring

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Alerts

```sh
wp-notify.sh --status
wp-notify.sh --test
```

`wp-notify.sh` sends alerts **host-side via msmtp**, deliberately not through WordPress. The alerts that matter most — the site is down, the database will not start, a backup failed — are exactly the situations where WordPress cannot send anything. A notification system that depends on the thing it reports on is not one.

Identical alerts are deduplicated over 24 hours so a recurring fault doesn't become noise, with two exceptions that always send: backup failure and self-test failure. Both are silent-until-it-matters problems, and suppressing a repeat is how they stay unnoticed for months.

`wp-notify.sh` sends governance notices to a separate address, warned about at install if it matches the admin address — a record only the decision-maker receives is a diary, not oversight.

## Security alerts

```sh
wasp-alerts.sh status                  # what is emailed, and to whom
wasp-alerts.sh test                    # a real alert, sent through WordPress
wasp-alerts.sh off code_change         # one event off (on to turn it back)
wasp-alerts.sh to you@example.com,ops@example.com
```

Every other alert on this page comes from the host: scans, backups, disk, TLS. They see files and logs. What they cannot see is a change made **through WordPress by someone with a valid session**: a stolen administrator password, a developer's reused credential, or a plugin flaw that grants a role. Those look exactly like normal use and leave no file behind. They are usually the first step of everything that follows. Only the operator can tell normal use from an intrusion, so since 10.16 the operator is told at the moment it happens.

**WordPress emails you when:**

| Event (`alerts.ini` key) | Emailed when |
|---|---|
| `admin_role` | an account becomes an administrator, loses administrator rights, or an administrator is deleted |
| `admin_login` | an administrator's password is accepted from an address that account has not used in 90 days (`login-mode all`: every sign-in) |
| `admin_credentials` | an administrator's password or email changes, or a password reset is requested for one |
| `app_password` | an application password is created. It signs in to the REST API without the login page or two-factor. |
| `mfa_change` | two-factor is turned off, set up or changed for an administrator |
| `code_change` | a plugin or theme is installed, updated, activated, deactivated, deleted or switched, or core is updated |
| `settings_change` | the site address, admin email, open registration or default role changes. `default_role = administrator` is flagged **DANGER**. |
| `content_spam` | a page, any builder's page data, a theme or Customizer setting, a menu item or a sidebar widget is **saved** with a link to a gambling, pharmacy or adult site (10.18; any builder and theme since 10.19). The email names the page, each Elementor widget or builder's data, and the `wp-links.sh clean --links` command that removes them, and says who saved it. Only links are judged, never wording alone. One email per page per day while the spam stays. The weekly scan (`wp-links.sh spam --notify`) uses the same switch. |

**The VM emails you when:**

| Event | Emailed when |
|---|---|
| `site_down` | the health check fails twice in a row (10 minutes), with its output; again when the site recovers, with how long it was down; a reminder every 6 hours in between. Not while `update.sh` holds its lock. |
| `admin_db` | the administrators **in the database** change. This reads the table directly, so it also sees an account inserted with SQL, which passes through no WordPress hook. Hourly. |
| `integrity` | plugin files no longer match wordpress.org, or WASP's own tools differ from the signed release. Weekly. Both checks existed before but only logged. |
| `link_destinations` | a link on the site now leads to an adult or malware domain, a domain that no longer exists, or (with a WASP Hive checking links) a gambling, pharmacy or parked page or a domain registered again since the page linked to it. Daily (`wp-links.sh destinations --notify`, 10.34); the same list at most weekly, a new domain at once. |

Each email says what happened, to which account, who did it and from which address, and what to run if it was not you. No password, reset key or application-password value is ever included.

**Why the settings are not in wp-admin.** They live in `/home/wpuser/wp/secrets/alerts.ini`, which WordPress reads read-only at `/var/www/private/alerts.ini`. An intruder with an administrator session cannot switch alerts off or redirect them, and those are the first two things one would try. For the same reason the recipient never comes from WordPress's `admin_email` option: changing that option is itself one of the events.

**Noise control.**
- Several changes in one request arrive as **one** email; updating ten plugins is one message.
- An identical event is not repeated within its quiet window.
- WordPress alerts have a ceiling of `max_per_hour` (20). When it is reached, one notice says so.
- An administrator's sign-ins are remembered per address, so day-to-day sign-ins from your usual places are silent.
- If one event is noise for a site, for example `code_change` where a developer updates plugins daily, turn just that one off.

**What is not emailed.** Changes made with WASP's own tools on the VM run wp-cli in a container that does not mount the private directory. That is you at the console, so it is not reported back to you. `wasp-wp` (wp-cli by hand, 10.45) does mount it, so what you change with it is emailed like any other change: a hand edit is the kind worth a record.

Alerts are set up at install from the **operator alert email**, and the install summary says who will get them (10.45). With no address given, the mail relay's login is used, unless it is an address on the site's own domain: that is the site's sending mailbox, not the operator, and on the first 10.44 install every alert went to the client's domain that way. With neither, nothing is written and `validate-wordpress.sh` warns. Set it up later with `doas wasp-alerts.sh setup you@example.com`, or change it with `doas wasp-alerts.sh to you@example.com`. The menu has them under Diagnostics → 9–11.

## Security events for a SIEM

`wasp-event.sh` writes one JSON object per line to
`/home/wpuser/wp/logs/wasp-events.log`. Every security event WASP has is
there, with stable field names: scan results, findings on CISA's exploited
list, sign-in lockouts, administrators and settings changed inside WordPress,
updates, backups, certificate problems, configuration changes, and every alert
email. Prose in an email or syslog changes between releases, and a SIEM rule
that matches a sentence breaks when the sentence is reworded. These fields do
not change within schema v1.

- **A SIEM reads it with no decoder.** For Wazuh, a `localfile` with
  `log_format json`; rules match `wasp.type` and `wasp.severity`. The folder is
  the one an agent already mounts for the Apache logs, and it is rotated with
  them.
- **The client address is top-level `srcip`** on events that have one, such as
  a lockout or an administrator added, so GeoIP enrichment and active response
  work unchanged.
- **Updates explain file changes.** `wp-plugins.sh update-plugins`,
  `wasp-upgrade.sh apply`, `wp-import.sh apply` and `update.sh` write `update`
  events at the start and at the end, however the end comes. The end event
  lists what changed (`elementor:3.20.0>3.21.1`), so a file-integrity alert that
  follows can be matched to the update instead of muted. A change with no
  update around it is the one to look at.
- **An alert reaches the SIEM without the mail relay.** `wp-notify.sh` writes
  its event before it checks the relay and before it de-duplicates.
- **It never fails its caller.** A missing folder or a full disk drops the
  event and the backup or scan carries on. `WASP_EVENTS=0` in `vars.sh` turns it
  off.

`wasp-event.sh test` writes a `siem.test` event with a unique id, the quickest
proof that the file, the agent and its connection all work. `wasp-event.sh
status` and `wasp-event.sh show` read it on the VM.

The agent reaches its manager on tcp/1514-1515, which the Squid proxy does not
carry. `wp-hardening.sh siem-allow <manager IP>` allows those ports to that one
address and nothing else, as a named firewall rule that is live at once and
kept across reboots. `egress-allow 1514` would open the port to every address.
`siem-status` checks the rule, the manager and the agent; `siem-deny` removes it.
Menu: Security, 42 to 44.

Every event type and field, the other logs on a VM, and what a Wazuh
integration should and should not rely on are in **[docs/SIEM.md](../SIEM.md)**.

## Monitoring from outside

```sh
validate-wordpress.sh --check
# OK - containers up, db answering, disk 27%, backup fresh   (exit 0)
```

One line, standard exit codes — 0 healthy, 1 degraded, 2 critical — so Nagios, Zabbix, Checkmk or a plain cron poller can watch the VM without parsing anything. It checks the four things worth paging on: containers up, database answering, disk under 90%, newest backup under 26 hours. The full report is for humans; this is for a machine that only needs a number.

Pair it with the [heartbeat](#knowing-it-is-still-there) — this tells an external monitor the VM is *unhealthy*; the heartbeat's absence tells it the VM is *gone*. Different failures, both worth catching.

## Knowing it is still there

Every other check in this project runs **on** the VM — so a VM that is powered
off, unreachable, or on a dead hypervisor reports nothing at all. Silence and
health look identical.

```sh
wp-notify.sh --heartbeat-url https://hc-ping.com/<uuid>
wp-notify.sh --heartbeat        # test it now
```

Pings an external dead-man's-switch every 10 minutes — [healthchecks.io](https://healthchecks.io) is free, Uptime Kuma works, anything that alerts on **absence** does. The absence of a ping is the signal, which is precisely what an on-box check cannot produce.

It verifies WordPress actually serves and MariaDB answers **before** pinging. A heartbeat that only proved cron was running would report healthy through a completely broken site — worse than none, because it converts a real outage into a false assurance. After a miss it looks again 20 seconds later, and only a second miss is reported as down: a busy moment or one plugin update is not an outage.

Set the check's period to 15 minutes with a 30-minute grace, so two consecutive misses alert rather than one slow run.

### Certificate expiry

```sh
doas wp-hardening.sh tls              # the site's domain and www
doas wp-hardening.sh tls shop.example.com    # one name only
```

TLS terminates at the proxy, so the VM cannot see its own certificate — this checks the public endpoint, which also confirms the domain resolves and the proxy answers.

It checks what a browser checks, for **both names**, the bare domain and `www` (or the bare domain when the site's address is `www`):

- **days left**: warned when renewal is late, which depends on how long the certificate was issued for. A 90-day certificate is renewed at 30 days and warned about at **14**. A 7-day one is renewed at half its life and warned about at **about 2 days**. Any earlier fires on every healthy certificate and gets ignored within a week;
- **the chain**: a proxy serving the certificate without its intermediate is refused by many browsers however far off its expiry is;
- **the name**: a certificate that does not cover `www`, or a `www` host on the proxy with its own lapsed certificate, fails for everyone who types www. Until 10.28 only the bare name was checked; a missing `www` on a client's certificate was found by the link checker, not by this;
- **reachability**: the daily check (09:00) used to exit with no alert when it could not connect, on the one path whose job is alerting. It now tries again 30 s later, then mails.

A `www` with no DNS record is skipped, and says so; the site's own name with none is a problem. One mail covers every name, at most once in 72 hours.

The address comes from DNS, not `/etc/hosts`. The loopback entry the installer can write so WP-Cron keeps working (`LOOPBACK_HOSTS`) pointed this check at the VM itself, which has no certificate, so it failed every day in silence. Where the VM's VLAN cannot reach the public address, point the check at the proxy's inside address: `TLS_CHECK_ADDR=10.x.x.x` in `vars.sh` (SNI still names the site). `TLS_CHECK_NAMES` overrides the list of names. Menu: Health, 6.

### After a reboot

`wp-container` waits before starting WordPress until **WordPress could connect**: its own database user, its own database, and a query that InnoDB answers. The check is `mariadb-health-check.sh --wait`, for up to 120 s (`WASP_DB_WAIT`), then WordPress starts anyway so a real fault shows as one. The wait it replaced asked whether root's `ping` answered, which happens before InnoDB is ready and before WordPress's user can log in. That gap is when a rebooted site said "Error establishing a database connection". A VM built before 10.28 gets the wait from its upgrade step. Menu: Health, 7 runs the same wait by hand.

## When something reports a finding

**[INCIDENT-PLAYBOOK.md](../../INCIDENT-PLAYBOOK.md)** — what each alert actually means, what to do first, and what *not* to do. Several of the tempting wrong moves destroy the evidence needed to stop a repeat.

Covers CRITICAL malware findings, vulnerability findings, backup failures, integrity failures and being locked out — plus a RACI so it's settled in advance who decides to take a site offline. At 02:00 is the wrong time to discover nobody can authorise it.

---

## Checking the whole VM at once

```sh
wasp-testreport.sh                    # ~14 sections, one pass
wasp-testreport.sh --all you@example.com
```

`validate-wordpress.sh` answers "is anything broken" in about fifty checks, each with the command to fix it. `wasp-testreport.sh` is the wider pass: baseline, configuration as installed, firewall counters, client-IP handling, GeoIP, CrowdSec, login guard, mail, vulnerability scanning, malware scanning, integrity, backups, self-test and scheduling — captured to one file you can read or send on.

Secrets are reduced to lengths rather than values. Skim it before sending anyway; if something slipped through a redaction, that's a bug worth reporting.

Add `--with-mail` to actually deliver a test message and `--with-restore` to run the full restore proof, which starts a throwaway database and takes a few minutes.

## Testing it from the outside

Everything in this repository checks that a control is **configured**. Nothing in it can check that the control has an **effect**, and that distinction is where every defect found on a live WASP install has lived.

The reason is structural, not an oversight. The VM is on the LAN and is almost certainly on its own admin allow list, so admin endpoints answer when it asks — the same endpoints an outside client is refused. An on-box check cannot tell those two situations apart, so a green report is not a tested perimeter.

The external harness that did this moved out of this repository in 10.5 and is now a separate project. It was never installed on the VM by design: a compromised box should not come with a scanner already on it.

```sh
wasp-testreport.sh --perimeter https://your-site.example
```

still produces a perimeter section, which now tells you what to run and why it has to run from elsewhere.

**Where you run it from is the whole point.** From an allow-listed address wp-admin answers, which is correct and proves nothing. From anywhere else it must be refused. The difference between those two runs *is* the access control, demonstrated rather than asserted — and running only the first is how a site ships with an admin surface open to the internet and a full set of passing checks.

## Capturing a session for review

When something needs a second pair of eyes — a failed install, a control misbehaving, "did this do what I think" — the most useful thing to hand over is exactly what you ran and exactly what the machine saw. `wasp-capture.sh` records that and bundles it into one file you can attach in a browser.

```sh
wasp-capture.sh start debugging-403     # opens a recorded shell; do your work
exit                                     # leave the recorded shell
wasp-capture.sh stop                     # gathers diagnostics, bundles, redacts

wasp-capture.sh report                   # no session — just the VM's current state
wasp-capture.sh oneshot -- wasp-egress test   # record a single command
```

The bundle contains an environment snapshot, the full `wasp-testreport.sh` diagnostic, your session transcript, and recent firewall/egress/CrowdSec log lines — each **redacted by value** for every secret the installer knows about (passwords, API keys, the age recipient, any private key you pasted), replaced with `«REDACTED:NAME»` markers.

It wraps `script` (already on the VM — no new dependency), not asciinema, and **uploads nowhere**: the bundle is a local file you decide where to send. That matters because a raw transcript on a WASP VM contains client IPs and hostnames, which under GDPR is personal data the moment it leaves the machine — public recording services are the wrong place for it. Redaction is automatic, but skim the bundle before sending: you are the last check.

```sh
scp -O admin@your-vm:/var/tmp/wasp-capture-\*.tar.gz .
```
