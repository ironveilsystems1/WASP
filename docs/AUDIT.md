# For an outside security review

What WASP claims, how to break each claim, what proof a running VM keeps, and what we
already know is missing. Report what you find to **hello@ironveil.systems**
([SECURITY.md](../SECURITY.md)).

**Review a published release.** Take the tag from GitHub: its `MANIFEST.sha256.minisig` is
the signature. An archive handed over before signing has none, and refuses to install.

## Where to look first

| Part | Files | Why it is worth your time |
|---|---|---|
| On the Proxmox host | `install.sh`, `lib/`, `payload/host/wasp-topology.sh` | Runs as root on the machine every VM depends on |
| Import of a site | `payload/bin/wp-import.sh`, `payload/lib/` | Runs as root on files an attacker may have written |
| Upgrade and signature check | `payload/bin/wasp-upgrade.sh`, `install.sh` | Whoever passes this runs as root on every VM |
| Outbound filter | `payload/bin/wasp-egress.sh`, the firewall part of `lib/03-dynamic-configs.sh` | What stops a broken-into site from calling home |
| Update candidate | `payload/bin/update.sh` | Untested code next to live data |
| Sign-in and two-factor | `payload/mu-plugins/`, `payload/bin/wasp-users.sh` | The way in for people |
| Malware scan | `payload/bin/wp-malware-scan.sh`, `payload/bin/wasp-known-good.sh` | Reads hostile file names and contents as root |

Not in this repository, so not in scope: WordPress, the plugins a client picks, Proxmox,
the reverse proxy, and the mail relay. How WASP is set up to use them is in scope.

## The claims, and how to test them

The eight claims are in [AGENTS.md](../AGENTS.md#what-should-always-hold). Try them on a VM
you built for this, never on a client's site.

| Claim | Test in the repository | On a VM |
|---|---|---|
| Nothing runs unverified | `test/test-verify-integrity.sh`, `test/test-upgrade.sh` | Change one byte of a release and install it |
| No lax profile | `test/test-one-profile.sh` | `doas validate-wordpress.sh` |
| WordPress goes out only through Squid | `test/test-egress-temporary.sh` | `doas wasp-egress.sh test` |
| An import keeps out what is CRITICAL | `test/test-import-critical-paths.sh`, `test/test-known-good.sh` | Import a site with a file added to a published plugin |
| A candidate cannot touch live data | `test/test-candidate-view.sh` | `doas wasp-selftest.sh candidate-isolation` |
| An isolated candidate cannot reach production or the internet, and upgrades a copy | `test/test-candidate-isolated.sh` | `doas update.sh wp <the version you run> --rehearse` |
| A clone does not act as production | `test/test-staging.sh` | `doas wasp-staging.sh check` on the clone |
| One proxy address is trusted | `test/test-remoteip-fix.sh` | `doas wp-hardening.sh proxy-check` |
| Secrets stay out of arguments and logs | `test/test-one-profile.sh` | Watch `ps` from another account during an install |

All of them: `bash test/run-all-checks.sh`, as root on a throwaway machine.

## What a VM can show you

| Question | Where the answer is |
|---|---|
| Did last month's backup restore? | `doas wasp-selftest.sh history`: every run since 10.66, with date and result |
| Are WASP's own files the signed ones? | `doas wasp-verify-integrity.sh`; also every Monday |
| Are the site's files the published ones? | `doas wasp-known-good.sh status`, then `doas wp-malware-scan.sh known` |
| Which known flaws are open? | `doas wp-plugins.sh vulns`, `doas wasp-host-scan.sh` |
| Who accepted a risk, when, until when? | `doas wp-hardening.sh exceptions`, `doas wp-malware-scan.sh accepted` |
| Who signed in, and what changed? | `doas wasp-event.sh show 100`. The file is on the VM, so root there can edit it. Sent to a [SIEM](SIEM.md), it cannot be edited afterwards |
| Everything at once | `doas wasp-testreport.sh`: read it before you send it |

## What we know is missing

- **Nobody outside has audited WASP yet.** One person signs and posts each release.
- **No software bill of materials as a file.** Images are pinned by digest and listed in
  `/etc/wp-install/pinned.env` on the VM. Alpine's packages are not pinned: they update nightly.
- **Containers run as root** on the VM (rootful Podman), with capabilities dropped. Rootless was tried and taken out.
  Worth your time: what a broken-into WordPress process can reach through its capabilities, mounts, devices and
  namespaces. `podman inspect wordpress` on a test VM shows them all.
- **The default update candidate has production's way out** and runs on the site's current WordPress files, so it does not
  test a schema upgrade. `update.sh wp --isolated` closes both: a masked copy, no way out, the upgrade run for real.
  It is new (10.74) and asked for, not the default. A secret under an innocent name passes both masks.
- **`embeds scan` is a check, not a browser.** It reads the scripts, frames and style sheets written in up to 15 pages, not what a script adds later.
- **The signature covers the code, not the Git history**: [what is signed](SIGNING.md#what-the-signature-covers-and-what-it-does-not).
- **Paid plugins have no published checksum.** WASP compares them with the files it first
  saw, or with the vendor's zip if somebody gives it one.
- **Signatures miss malware**: [about one in four](MEASUREMENTS.md) recent WordPress infections. Where a file lies and what its author published
  [catch the rest in most places](MEASUREMENTS.md#every-layer-on-the-same-samples), not all.
- The rest: [TODO](../TODO.md) and [known limits](reference/limits-and-questions.md).

## Getting a machine to test on

Any Proxmox host: chapter 3 of the [manual](manual/03-install.md). Use a domain you own,
no client's keys, and delete it afterwards. Everything in the repository may be tested;
no permission is needed for your own VM.
