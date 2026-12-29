# Running many sites

*Part of the reference behind the [WASP manual](../manual/README.md).*

## Managing a fleet

**[docs/FLEET.md](../FLEET.md)** splits fleet management into three separate problems: is the VM alive, is WASP healthy inside it, and is WordPress maintained. Existing tools answer the first and third. For the second, WASP now ships its own console, **WASP Hive** (below), and the per-VM signals still work with any monitor you already run.

The short version: **[Pulse](https://github.com/rcourtman/Pulse)** on the Proxmox host gives you a single visual dashboard of every WASP VM — CPU, RAM, disk, up/down, links to each console — deployed as one LXC that auto-discovers guests via the Proxmox API. That answers "is the VM alive" for the whole fleet, free, with nothing installed on the VMs themselves.

What Pulse cannot see is what WASP guarantees *inside* the VM — backups encrypting, CrowdSec banning, egress holding. That signal already exists per VM:

```sh
validate-wordpress.sh --check          # exit 0/1/2, one line — for any monitor
validate-wordpress.sh --check --prom   # Prometheus text, for Grafana at scale
wp-notify.sh --heartbeat               # absence = the VM is gone
```

Feed those to a hosted checker (healthchecks.io, Uptime Kuma) with one check per VM and you have fleet-wide up/down monitoring with no central server to run.

### WASP Hive — one page for the whole fleet

![WASP Hive fleet view](../hive-fleet.png)

When a red/green per VM is not enough, **WASP Hive** shows what is behind it, for every VM on one page:

- health;
- known vulnerabilities, with CVEs;
- malware findings;
- file integrity, for WASP's own tooling and for core and plugins;
- CrowdSec bans, alerts and top scenarios;
- backups;
- attacks, on a map and in a log, kept for a year;
- a library of paid themes and plugins the VMs can fetch;
- links that now lead somewhere bad ([who that helps](../WHO-IT-HELPS.md));
- what egress is open right now;
- which controls are on.

Trends cover 30 days. A compliance view maps that evidence onto **CIS Controls v8, PCI DSS 4.0, the HIPAA Security Rule, SOC 2 and NIST CSF 2.0**. It states, beside each control, what a WASP VM cannot show (the MSP's processes) and what does not apply to one (physical security, stored card data under the supported payment scope), with the reason. It is evidence mapping, not certification, and the page says so. If you run **Wazuh**, the Hive also shows each VM's agent status, file-integrity events and SCA benchmark results, read from the manager.

It is built to hold status and never the keys:

- **No connection to the VMs.** Each VM *pushes* a report every 15 minutes, and new attacks every two, over TLS pinned to the Hive's own key. The Hive never connects to a VM and holds no credential that could.
- **One token, one VM.** A VM's token adds that VM's own reports and attacks, up to a daily limit, and fetches the library packages meant for it. Nothing else.
- **Little can be changed on the page.** It needs a password and an authenticator code. An administrator can manage the library and the users there, with a new code for each change. Enrolling and revoking a VM happen only in `hive-admin`, on the Hive's console.
- **No dependencies.** The server is Python's standard library only.

**The Hive is its own project (since 10.51).** WASP-Hive has its own repository,
releases and Proxmox installer; until 10.50 it was built by this installer
(`WASP_ROLE=hive`, now refused with a pointer). Its installer asks the VM,
network and SSH-key questions, who may open the dashboard, which networks the
WASP VMs are on, the certificate name and the Proxmox backup job, and builds a
1 vCPU / 1 GB / 8 GB Alpine VM that verifies and installs the Hive on first
boot. Then, on the Hive:

```sh
doas hive-admin user-add alice                          # password + authenticator
doas hive-admin enroll wp-acme-www --client "Acme"      # prints a line to run on that VM
```

This repository keeps the VM side: `wasp-hive-report.sh`, `wasp-egress.sh hive`
and the join step below ([docs/HIVE.md](../HIVE.md)).

**Join at install.** When building a WASP VM, the installer asks for that line. It can also be preset as `WASP_HIVE_ENROLL` for a scripted rollout. The VM joins the Hive as the last step of its install, and the line, which holds the token, is then removed from `vars.sh`.

**The path from a VM to its Hive** is set in the egress part of the menu (Security → 25), or with `wasp-egress.sh hive set <address>`:

- **Who sends.** The report goes from the VM itself, not from WordPress, so Squid is not involved.
- **What is opened.** A Hive on 443 needs nothing opened. On another port, with egress restricted, exactly one rule is added, to that address and port.
- **Names.** A name is resolved once and that address is used. A DNS change cannot redirect the report.
- **Checking it.** `wasp-egress.sh hive test` shows the key the Hive presents next to the pin the VM trusts.

Setup, the security model, what each VM reports, the Wazuh connector and the full compliance mapping with every exemption: **[docs/HIVE.md](../HIVE.md)**. On a VM, `wasp-hive-report.sh` does the reporting (`status`, `show`, `enroll`, `leave`; menu → All tools → Security → 23 and 24). It runs from cron only once the VM is enrolled.

**The one caution:** WordPress-agency tools like MainWP centralise plugin updates and client reports, but they work by holding a key that controls every connected site — a single point of compromise for the whole portfolio, in direct tension with WASP's design. If you adopt one, protect its dashboard harder than any single client site. The monitoring layers above avoid this entirely because they observe rather than control, and that is the principle to keep: **monitor with tools that watch, not tools that hold the keys.**

## Running this for clients

**[MSP-RUNBOOK.md](../../MSP-RUNBOOK.md)** — RTO/RPO with the defaults this system actually delivers, severity levels mapped to the alerts that fire, change control, exception review and a decommissioning order that keeps evidence until last.

Templates with defaults, not promises made on your behalf. The compromise RTO is deliberately vague and should stay that way in a contract: restoring takes minutes, but establishing *when* the compromise started — which decides which backup is clean — takes as long as it takes, and a tight RTO is what pressures someone into restoring a backup that still contains the backdoor.
