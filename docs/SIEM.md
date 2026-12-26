# WASP and a SIEM

WASP reports to the operator by email and keeps its own logs. A SIEM (Wazuh or
any other) can collect the same things. This document is the contract between
the two: which files a WordPress VM writes, what is in them, which fields will
not change, and what a SIEM integration should and should not rely on.

It was written for a Wazuh deployment with one agent per WordPress VM, running
as a podman container that mounts the VM's log folder read-only. Nothing in
WASP depends on a SIEM being there.

A Wazuh server built for this, with the rules below and an installer for the agent, is
[tiswazuh](https://github.com/ironveilsystems1/tiswazuh). It was run with six live sites on
2026-12-24: each was connected in about 65 seconds, every test event arrived, and the agent used
23 to 30 MB of memory. Its other agent, for NPMplus, reports what the proxy refuses before a
VM sees it.

## The short version

1. **Read `/home/wpuser/wp/logs/wasp-events.log` with `log_format json`.** It
   holds one JSON object per line for every security event WASP has (scans,
   vulnerabilities, logins, updates, backups, configuration changes and every
   alert email). No decoder is needed. Match rules on `wasp.type` and
   `wasp.severity`.
2. **Open the network path to the manager with
   `wp-hardening.sh siem-allow <manager IP>`**, not `egress-allow 1514`. It
   allows tcp/1514-1515 to that one address and nothing else, live and across
   reboots. The firewall in front of the VM needs the same rule.
3. **Check the path end to end with `wasp-event.sh test`.** It writes a
   `siem.test` event with a unique id. Search for the id on the manager.
4. **Treat `update` events as the explanation for file changes.** An update
   rewrites plugin, theme or core files, which file-integrity monitoring
   reports. Every update WASP runs is bracketed by `update` events with
   `phase=start` and `phase=end`, and the end event lists what changed.

## Files on a WordPress VM

| File on the VM | Format | What is in it |
|---|---|---|
| `/home/wpuser/wp/logs/wasp-events.log` | JSON lines, schema v1 (below) | Every WASP security event. Written by the VM's tools and by WordPress. **Start here.** |
| `/home/wpuser/wp/logs/access.log` | Apache `combined` | Every request. The first field is the real client: `mod_remoteip` replaces the reverse proxy's address. |
| `/home/wpuser/wp/logs/error.log` | Apache error log, not syslog | Apache errors. `mod_remoteip`'s AH01569 is a debug message and never appears at the default `LogLevel`. |
| `/home/wpuser/wp/logs/php-errors.log` | PHP `error_log` (`[22-Nov-2026 09:14:03 UTC] …`) | The login guard's `[wpvm-login] event=… ip=… user=… attempts=N` lines (CrowdSec parses these) and `[wasp-csp]` header reports. The same lockouts and reports are in `wasp-events.log` as fields. |
| `/home/wpuser/wp/logs/remoteip-debug.log` | `[time] peer=<proxy> interpreted=<client> "request" status` | Only when the VM sits behind a declared proxy. A broken proxy setup is reported as the `proxy.remoteip_broken` event instead. |
| `/var/log/messages` | BusyBox syslog | `wasp-integrity` (`wasp_integrity result=…` key=value lines), `wp-db-backup`, `wp-notify`, `wasp-hive`, `wasp-remediate`, and the kernel's nftables lines (`nft-egress-drop`, `nft-web-cidr-drop`, `nft-smtp-ratelimit`, `nft-drop-pve-mgmt`). **Not under the logs folder**: an agent needs its own read-only mount for it. |
| `/var/log/wp-install.log` | The build transcript (`  ✔` and `  ✗` lines) | Written once, at build. Not syslog and not worth rules; `system.install` in the event log records the build. |

The files under `/home/wpuser/wp/logs/` are rotated daily by `copytruncate`
(14 days, 50 MB at most). The file stays where it is and is truncated, so an
agent following it carries on from the start of the emptied file.

There is no CrowdSec log file on the VM. CrowdSec runs in a container and logs
to its standard output. Its decisions are kept by the LAPI, which is central
when the VM reports to one (`wp-hardening.sh cs-lapi`), so collect them there.

## wasp-events.log

### Line shape (schema v1)

```json
{"timestamp":"2026-11-22T09:14:03Z","srcip":"203.0.113.9",
 "wasp":{"v":1,"type":"login.lockout","severity":"high",
         "msg":"Sign-in locked out after repeated failures for admin",
         "host":"wp01","site":"shop.example","source":"wp-login-guard","release":"10.31",
         "user":"admin","attempts":"0","duration":"900","lockout_number":"1"}}
```

Each event is one line in the file; it is wrapped here to fit the page.

- `timestamp` is UTC, to the second.
- `srcip` is present only when the event has a client address, and is always
  an address. It sits at the top level because that is the name Wazuh's GeoIP
  enrichment and active response read.
- Everything else is under `wasp`, so a rule matches `wasp.type` and no other
  software writing JSON can collide with it.
- `wasp.v` is the schema version. Within v1, fields are only ever added. A
  field is never renamed, removed or given a different meaning.
- `wasp.severity` is one of `info`, `low`, `medium`, `high` and `critical`.
- `wasp.host` is the VM's name, but only in events from the VM's tools. Events
  from WordPress (`source` is `wordpress`, `wp-login-guard`, `wp-alerts` or
  `wp-csp-report`) leave it empty, because the container does not know the
  VM's name. The agent name identifies the VM in both cases.
- Every extra field is a string, numbers included (`"attempts":"5"`).
- An extra field can never replace one of the fields above. One that tries is
  kept as `x_<name>`.
- Values have no control characters and are cut at 1000 bytes (`msg` at 500)
  without breaking UTF-8. A line is never longer than 3800 bytes.

`WASP_EVENTS=0` in `/etc/wp-install/vars.sh` turns the file off.
`wasp-event.sh status` shows where it is and how many events today, and
`wasp-event.sh show 20` shows the last twenty, readable.

### Event types

| `wasp.type` | Severity | Source | Fields besides the common ones |
|---|---|---|---|
| `alert` | by tag (below) | `wp-notify` | `tag`. One for every alert WASP emails, written before the mail relay is checked and before de-duplication, so it is there when the VM has no relay. `msg` is the email's subject. |
| `malware.finding` | `critical`, `high` | `wp-malware-scan` | `file` (full path), `detail`, `scan`. At most 50 a scan. Not written for a scan of a staged import. |
| `malware.scan` | worst found: `critical`, `high`, `low` (suspicious only), `info` | `wp-malware-scan` | `scan` (`full`, `quick`, `yara`…), `critical`, `high`, `suspicious`, `accepted` |
| `malware.accept` | `medium` | `wp-malware-scan` | `file`, `sha256`, `by`, `reason`, `critical` (`1` if accepted over a CRITICAL finding) |
| `malware.baseline` | `medium` | `wasp-known-good` | `component`, `version`, `by`. Somebody decided what a paid plugin or theme should look like: its vendor's zip, or its files as they are (10.66) |
| `selftest.result` | `info`, `high` when anything failed | `wasp-selftest` | `command`, `passed`, `failed`. Weekly: the newest backup restored, and the update candidate kept away from live data (10.66) |
| `malware.revoke` | `info` | `wp-malware-scan` | `file`, `by` |
| `vuln.finding` | `critical`, `high` | `wp-plugins` | `component`, `version`, `cve`, `cvss`, `exploited` (`yes`/`no`), `kev_date`, `fix` (`none` when no fix exists). Only HIGH and CRITICAL findings, and every finding on CISA's exploited list, which is always `critical`. |
| `vuln.scan` | `critical` (anything exploited), `medium` (anything vulnerable), `low` (incomplete), `info` | `wp-plugins` | `vulnerable`, `exploited`, `result` (`complete`/`incomplete`), `reason` |
| `integrity.check` | `high` (FAIL), `low` (SKIP), `info` (PASS) | `wp-plugins` | `result`, `component`, `reason`, and the counts of the `wasp_integrity` syslog line |
| `update` | `info`; `medium` or `high` when it failed | `wp-plugins`, `wasp-upgrade`, `wp-import`, `update.sh`, `wordpress` | `phase` (`start`/`end`), `component`, and see below |
| `import.mfa_gap` | `high` | `wp-import` | `id`. The imported site has no working two-factor. |
| `backup.local` | `info` ok, `high` failed | `wp-db-backup` | `result` (`ok`/`fail`), `file`, `bytes`, `reason` |
| `backup.offsite` | `info` ok, `high` failed | `wp-db-backup` | `result` (`ok`, `fail`, or `hypervisor` when copies are made off-host by the hypervisor), `file`, `reason` |
| `tls.problem` | `high` expired or untrusted, `medium` expiring, `low` unreachable | `wp-hardening` | `name`, `state`, `days`, `expires`, `issuer` |
| `config.change` | `medium` (a protection off, a way out opened), `low` | `wp-hardening`, `wasp-wp` | `command`, `args`, `result` (`ok`/`fail`), `rc`, `by`. Commands carrying a secret (`cti-key`, `cs-lapi`) are recorded by name only. From `wasp-wp` (10.45): `command` is `wp-cli` and `args` its command and subcommand only, never the arguments. |
| `login.lockout` | `high` | `wp-login-guard` | `srcip`, `user`, `attempts`, `duration`, `lockout_number`; for a slow-drip or per-address lock, `reason`, `failures`, `window`, `ip_failures`, `scope` |
| `proxy.remoteip_broken` | `high` | `wp-login-guard` | `proxy_ip`, `fix`. Every visitor appears to be the reverse proxy, so rate limiting, CrowdSec and GeoIP cannot tell clients apart. Once an hour at most. |
| `wp.admin_role`, `wp.admin_credentials`, `wp.app_password`, `wp.mfa_change`, `wp.settings_change`, `wp.content_spam` | `high` | `wp-alerts` | `srcip`, `event`, `detail`, `by` (the signed-in user, `wp-cli` or `wp-cron`), `agent` (browser). Written whether or not that event is emailed. |
| `wp.admin_login`, `wp.code_change` | `medium` | `wp-alerts` | as above |
| `csp.blocked` | `low` | `wp-csp-report` | `directive`, `blocked` (scheme and host only), `page` (path only). No visitor address. At most 300 an hour. An unknown `script-src` origin is the one worth a look. |
| `links.destination` | `medium` | `wp-links` | `domain`, `reasons` (`; `-separated), `where` (the first page linking to it). A link on the site now leads to adult content, malware, a domain that no longer exists, or (from a WASP Hive) a gambling, pharmacy or parked page or a new owner. Once per domain, when it is first flagged (10.34). |
| `links.flagged` | `info` | `wp-links` | `domain`, `by`. An operator marked a domain for removal by hand. |
| `account.created` | `high` (an administrator), `low` | `wasp-users` | `user`, `role`, `by`. An account made by hand with `wasp-users.sh add` (10.45). Never the password-setting link. |
| `account.password_reset`, `account.unlock`, `account.mfa_grace`, `account.mfa_reset` | `medium` (an administrator), `low` | `wasp-users` | `user`, `method`, `admin`, `by` and, by type, `days`, `until`, `ip`. Someone was helped back in (10.33). Never the password or the link. |
| `update.candidate_account` | `medium` (an account could not be confirmed removed, or the candidate was checked with production's login), `low` (stale accounts swept) | `update.sh` | `result` (`left`, `override`, `swept`), `account` or `count`. The WordPress update candidate's temporary database account (10.41). |
| `seo.indexing` | `medium` (search engines discouraged), `low` (allowed again) | `wasp-seo` | `indexing` (`discouraged`/`public`), `by`. The daily check found WordPress's "discourage search engines" on, or an operator changed it (10.39). |
| `seo.redirects` | `low` | `wasp-seo` | `count`, `by`. The redirects Apache answers were changed. |
| `seo.switch` | `low` | `wasp-seo` | `plugins`, `by`. SEO and redirect plugins deactivated, their redirects moved to Apache. |
| `hive.pin_mismatch` | `high` | `wasp-hive-report` | `url`. The Hive's certificate is not the pinned one: a re-keyed Hive, or someone in between. |
| `hive.report_failed` | `low` | `wasp-hive-report` | `url`, `code` |
| `siem.test` | `info` | `wasp-event` | `test_id` |
| `system.install`, `system.events_enabled` | `info` | `install`, `wasp-upgrade` | The build, and the upgrade that turned this log on. |

Severity of `alert`, by the email's tag:

| Tag | Severity |
|---|---|
| `wp-malware`, `wasp-admins` | `critical` |
| `wasp-integrity`, `wp-content-spam`, `wp-link-destinations`, `wp-db-backup`, `wasp-offsite`, `wasp-site`, `wasp-tls`, `wasp-selftest`, `wasp-seo` | `high` |
| `wp-vulns`, `wasp-disk`, `wp-cti-ban`, `wasp-egress` | `medium` |
| `wasp-vuln-exception` | `low` |
| `wp-report`, `test`, any other | `info` |

The subject can change the severity. A subject containing `ACTIVELY EXPLOITED`
is `critical`, `RECOVERED` is `info`, and `incomplete` is `low`.

The `alert` events and the specific events overlap on purpose. A failed backup
writes `backup.local result=fail` with the reason, and also `alert` with
`tag=wp-db-backup` because it was emailed. Rules should act on the specific
event and can use `alert` as a catch-all for anything else WASP emails.

### Update windows

These are the `update` events with `phase=start`, and the matching
`phase=end`:

| `component` | Written by | Start fields | End fields |
|---|---|---|---|
| `plugin`, `theme`, `core` | `wp-plugins.sh update-plugins`, `update-themes`, `update-core` | `targets`, `window_secs=1800` | `result`, `rc`, `changed` (`elementor:3.20.0>3.21.1 newone:new>1.0`) |
| `wasp` | `wasp-upgrade.sh apply` | `from`, `to`, `signed`, `window_secs=900` | `from`, `to`, `result`. A rollback writes an end event only, with `action=rollback`. |
| `import` | `wp-import.sh apply` | `id`, `critical`, `high`, `force`, `window_secs=3600` | `id`, `result`, `rc`. Written however apply ends, by trap. |
| `image:wp`, `image:db`, `image:os` … | `update.sh wp`, `db`, `os`, `crowdsec`, `squid`, `all`, `upgrade` | `targets`, `window_secs=3600` | `result`, `rc` |
| `wordpress` | WordPress itself, only where file changes are allowed in wp-admin (off on WASP VMs) | `targets`, `window_secs=900` | `kind`, `changed` |

`window_secs` is the longest the update is expected to take, not a measurement.
An end event always follows a start event unless the VM lost power or the
process was killed. A start with no end is worth a look in itself.

## Recommendations for a Wazuh integration

These come from reviewing a Wazuh agent deployment for WASP VMs against what
the VMs actually write. Each says what to change and why.

1. **Mount `/var/log/messages` read-only.** The integrity, Hive, backup and
   nftables lines are in syslog, not under `/home/wpuser/wp/logs`. Rules
   written for them have no input without this mount. Since 10.31 the
   integrity, Hive, backup and configuration results are also in
   `wasp-events.log`, but the kernel's nftables drop lines are only in syslog.
2. **Do not match AH01569 in `error.log`.** It is logged at debug level and
   never appears. `error.log` is also not syslog, so a decoder keyed on
   `program_name` never matches it. Use the `proxy.remoteip_broken` event.
3. **Do not write rules for `/var/log/wp-install.log`.** It is the build
   transcript, written once, in a `  ✔`/`  ✗` format, not syslog. Use
   `system.install` and the `update` events.
4. **There is no CrowdSec log file to read on the VM** (see above). Rules
   expecting one have no input. Collect decisions from the LAPI.
5. **`admin-ajax.php` is public by design.** WordPress themes and plugins call
   it for visitors who are not signed in, so a rule on "requests to wp-admin"
   floods if it includes it. Exclude it, and exclude your administrators'
   network by `srcip` rather than whitelisting a user agent.
6. **Plugin, theme and core updates rewrite files**, so file-integrity alerts
   on `wp-content/plugins`, `wp-content/themes` and core follow every update.
   Correlate them with the `update` events instead of muting the paths:
   - Wazuh's `if_matched_sid` with a `timeframe` lowers a syscheck alert that
     follows an `update phase=start` on the same agent. Correlation is
     per-agent by default.
   - This only lines up when the paths are monitored with
     `realtime="yes"`. With scheduled scans the change is found hours later,
     outside any window, and the `changed` field of the end event is what
     explains it.
   - A change with no update window around it is the alert that matters.
   - Verify any correlation rule with `wazuh-logtest` on the manager before
     relying on it.
7. **Container capabilities.** An agent started with `--cap-drop ALL
   --cap-add DAC_READ_SEARCH` can read the logs. The image's entrypoint may
   also change ownership and drop to its own user, which needs `CHOWN`,
   `SETUID` and `SETGID`. Test a cold start, not just a restart.
8. **Pin a full image version**, such as `4.14.1`, verified to exist
   (`skopeo inspect docker://docker.io/wazuh/wazuh-agent:<tag>`), or better a
   digest. A partial tag that was never published fails at install, and one
   that moves changes the agent under you.
9. **OpenRC ordering.** `need podman` starts podman's API service, which the
   agent does not use. Use `need net` and `after wp-container`, the same
   pattern as WASP's own container services (`need net mariadb-container`).
10. **The network path.** Run `wp-hardening.sh siem-allow <manager IP>` on the
    VM, then add a firewall rule from the VM's network to the manager on
    1514-1515/tcp. Under `RESTRICT_EGRESS=1`, `egress-allow 1514` opens the
    port to every address. `siem-allow` opens it to one.

### Reading the event log

```xml
<localfile>
  <log_format>json</log_format>
  <location>/host/wp/logs/wasp-events.log</location>
</localfile>
```

`/host/wp/logs` is wherever the agent mounts `/home/wpuser/wp/logs`.

### Example rules

This is a starting point that maps severity to level. The rule IDs are an
example range, so check them against your local rules. Verify the rules with
`wazuh-logtest` before use. `type="pcre2"` is used because in Wazuh's default
`osregex`, `\.` means any character rather than a dot.

```xml
<group name="wasp,wasp_events,">
  <rule id="100200" level="0">
    <decoded_as>json</decoded_as>
    <field name="wasp.v" type="pcre2">^1$</field>
    <description>WASP: $(wasp.msg)</description>
  </rule>
  <rule id="100201" level="3">
    <if_sid>100200</if_sid>
    <field name="wasp.severity" type="pcre2">^(info|low)$</field>
    <description>WASP $(wasp.type): $(wasp.msg)</description>
  </rule>
  <rule id="100202" level="7">
    <if_sid>100200</if_sid>
    <field name="wasp.severity" type="pcre2">^medium$</field>
    <description>WASP $(wasp.type): $(wasp.msg)</description>
  </rule>
  <rule id="100203" level="10">
    <if_sid>100200</if_sid>
    <field name="wasp.severity" type="pcre2">^high$</field>
    <description>WASP $(wasp.type): $(wasp.msg)</description>
  </rule>
  <rule id="100204" level="13">
    <if_sid>100200</if_sid>
    <field name="wasp.severity" type="pcre2">^critical$</field>
    <description>WASP $(wasp.type): $(wasp.msg)</description>
  </rule>

  <!-- A lockout, with the address for active response and GeoIP. -->
  <rule id="100210" level="10">
    <if_sid>100203</if_sid>
    <field name="wasp.type" type="pcre2">^login\.lockout$</field>
    <description>WASP: sign-in lockout for $(wasp.user) from $(srcip)</description>
    <group>authentication_failures,</group>
  </rule>

  <!-- The start of an update window, for correlation (point 6). -->
  <rule id="100230" level="3">
    <if_sid>100201</if_sid>
    <field name="wasp.type" type="pcre2">^update$</field>
    <field name="wasp.phase" type="pcre2">^start$</field>
    <description>WASP update started: $(wasp.component)</description>
  </rule>

  <!-- Proof the path works: wasp-event.sh test -->
  <rule id="100299" level="3">
    <if_sid>100201</if_sid>
    <field name="wasp.type" type="pcre2">^siem\.test$</field>
    <description>WASP SIEM test event $(wasp.test_id)</description>
  </rule>
</group>
```

A backup that stops is silent. `backup.local result=ok` is written after every
successful nightly backup, so alert when an agent has had none for 26 hours.
Wazuh rules see the events that arrive and cannot fire on one that never does,
so this check belongs in whatever watches the manager (a scheduled query, or
the WASP Hive, which already reports backup age).

## Commands

| Command | What it does |
|---|---|
| `wasp-event.sh test` | Writes a `siem.test` event and prints its id. |
| `wasp-event.sh status` | Where events go and how many today, high and critical counted. |
| `wasp-event.sh show [n]` | The last *n* events, readable. |
| `wp-hardening.sh siem-allow <ip> [ports]` | tcp/1514-1515 (or the ports given) outbound to that address only, live and persisted (`wasp:siem`). Running it again replaces the rule. |
| `wp-hardening.sh siem-deny` | Removes it. |
| `wp-hardening.sh siem-status` | The manager, whether the rule is live, whether the manager answers on 1514 and 1515, the agent container, and the newest event. |

The Security menu has these as 42, 43 and 44.
