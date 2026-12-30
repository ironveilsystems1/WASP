# 11. Watching and scanning

WASP is quiet when all is well and emails when it is not. Once a week it writes
regardless. **If Monday's report does not come, that is the alert.**

<!-- diagram:watching -->
<img src="../../docs/diagrams/watching.svg" alt="What is watched, and how often. Is it up? Did somebody become an administrator? Planted files, changed files, malware. Known flaws, from the plugins down to the kernel and Podman. The backup is restored, not assumed. You hear what is new, once, and a report every Monday. If the VM itself dies, someone outside notices." width="100%">

<details><summary>The same in words</summary>

1. Is it up? Did somebody become an administrator?
2. Planted files, changed files, malware.
3. Known flaws, from the plugins down to the kernel and Podman.
4. The backup is restored, not assumed.
5. You hear what is new, once, and a report every Monday.
6. If the VM itself dies, someone outside notices.

</details>
<!-- /diagram -->

## What is checked, and when

| What | How often | By hand |
|---|---|---|
| The site answers | 5 minutes | `doas wasp-alerts.sh status` |
| Administrators added behind WordPress's back | Hourly | `doas wp-forensics.sh admins` |
| Planted files, changed WordPress, plugin and theme files, the database | Daily | `doas wp-malware-scan.sh quick` |
| Malware signatures | Weekly | `doas wp-malware-scan.sh yara` |
| Known flaws in plugins, themes, WordPress and PHP | Daily | `doas wp-plugins.sh vulns` |
| **Alpine, the kernel, Podman and the container images** | Daily | `doas wasp-host-scan.sh` |
| Plugin files against wordpress.org, WASP's own files against the release | Weekly | `doas wp-plugins.sh verify` |
| Spam links in pages; links that now lead somewhere bad | Weekly, daily | `doas wp-links.sh spam` |
| Certificate, disk | Daily, twice daily | `doas wp-hardening.sh tls` |
| A backup restores | Weekly | `doas wasp-selftest.sh restore-test` |

## When a client sends you a grade

Sites like web-check.xyz grade the outside of a website. `doas wasp-outside.sh check` looks at
the same things and says what to do, and whose job it is: WASP, the proxy, or the domain's DNS.
[What they complain about without reason](../reference/outside-check.md#what-a-checker-may-still-complain-about)

## The VM itself: Alpine, the kernel and Podman

The site is only as safe as what it runs on. Each night Alpine's security updates are
installed. Each morning WASP looks at the result and tells you what is left for you:

```sh
doas wasp-host-scan.sh
```

- **A newer kernel is installed but not running.** The fix takes effect at a restart.
  Choose a quiet time: `doas reboot`. The site is away for about a minute.
- **Still running the version from before an update.** The same cure.
- **A flaw with a fix, in Alpine.** Usually gone the next morning. `doas
  wasp-host-scan.sh patch` does it now.
- **A flaw in a running image.** See whether a newer image has the fix (chapter 13).
- **Flaws in libraries built into programs**, such as Podman's. Named so that you know.
  Only a newer package cures them, and the nightly update brings it once it exists.
- **The running kernel is open to a named CVE.** WASP knows which kernel release fixed
  each of the network flaws that matter to it, because Alpine's own list often leaves
  the kernel out. Restart. If it still says so, move to the next Alpine release.
- **NOT CHECKED** means a check could not finish. That is not a clean result.

Moving to the next Alpine release, twice a year, is chapter 13. Your Proxmox server is
yours to keep updated: nothing in the VM can see it.

What WASP does about the flaws in the news, one by one: [Advisories](../ADVISORIES.md).

## When the malware scan finds something

```sh
doas wp-malware-scan.sh status
```

It says what each finding means in ordinary words.

| Level | What to do |
|---|---|
| CRITICAL | Treat the site as broken into. Go to chapter 15 |
| HIGH | Look at the file. Whose is it, and when did it appear? |
| SUSPECT | Worth a look when you have time. Real plugins do some of these things |

If you have looked, and it is a plugin doing something odd but honest, say so once and
it stays quiet until the file changes:

```sh
doas wp-malware-scan.sh accept <file> "why it is fine"
```

### Is this the file its author published?

The scan compares every program file with the copy its author published. A file that was
added or changed is found **whatever is in it**, so this catches what no signature knows.

| What | Compared with |
|---|---|
| WordPress | The signed image this VM runs |
| Plugins and themes from WordPress.org | WordPress.org's own list, or its zip |
| Paid and custom ones | The vendor's zip, if you give it one. If not, the files as WASP first saw them |

`doas wasp-known-good.sh status` shows which applies to each. For a paid plugin, download
the zip of the version you run and do this once per version:

```sh
doas wasp-known-good.sh vendor plugins/<folder> <file.zip>
```

A zip you install with `doas wp-plugins.sh install-file` is kept by itself. To see where each paid plugin stands:

```sh
doas wasp-known-good.sh paid          # "3 file(s) that are not in its vendor's zip", and which
doas wasp-known-good.sh fingerprint   # one code per plugin: the same version is the same on every site
```

**After an update, nothing inside the files proves they are genuine.** Name, version and author are text that anybody
can copy. The proof is outside: WordPress.org's list for that version, or the zip from your account with the vendor.
A file that changed while the version did not is always reported.

Without the zip, WASP can tell you that a file changed later, not that it was bad on the first day.

| It says | It means |
|---|---|
| Not part of the published copy | A file the author never shipped. Some plugins write files for themselves; ask which. Otherwise it was planted |
| Changed from the published copy | Somebody edited it. You? `accept` it. Not you? Reinstall the plugin |
| Changed without a new version | The same, for a paid plugin. Reviewed it? `doas wasp-known-good.sh record plugins/<folder>` |
| Not the plugin or theme its folder is named after | Most of its files are not the published ones. A paid plugin with the same name? Give WASP the vendor's zip. Otherwise it was replaced |
| WASP's own plugin was changed | A file with one of WASP's names that is not WASP's. Treat it as a break-in |
| Not part of WordPress | Treat it as a break-in |
| Files of older WordPress versions | Harmless leftovers of an update. `doas wasp-known-good.sh leftovers --remove` moves them away |

WASP's own files in the site are recognised by their content, compared with the signed
release, so they are never reported and nothing can hide behind their names.

**How much do the signatures catch?** We measure it. On malware found on real WordPress
sites between 2023 and 2026, none of which the rules were written from, about 3 in 4.
Among 20,947 files from published plugins they called none CRITICAL.
[Method and figures](../MEASUREMENTS.md). A clean scan is good news, not proof.

## When a plugin has a known flaw

`doas wp-plugins.sh vulns` lists it, whether it is being used by attackers now, and
whether the update on offer fixes it. If there is a fix, update today. If there is not,
ask whether you can live without the plugin.

### Where the list of flaws comes from

`doas wp-plugins.sh vuln-sources` shows what this VM uses.

- **Wordfence** needs a free token. Its list is downloaded whole and compared here, so
  Wordfence never learns which plugins you run. **Without a token this check covers much
  less.** To add one: `doas wp-plugins.sh set-key wordfence <token>`
- **WPVulnerability** needs no token, and adds WordPress, PHP and MariaDB. It is asked
  about each plugin by name, so it does see what you run. To stop that:
  `doas wp-plugins.sh vuln-source wpvulnerability off`

Wordfence has two lists. **`scanner`** is small and has the newest flaws first: it is
the default, and right for most sites. **`production`** adds descriptions, scores and
the version that fixes each flaw, but gets new ones later, so do not use it alone.
**`both`** gives you early warning and the detail. The installer asks. To change it
later, set `WORDFENCE_FEED=both` in `/etc/wp-install/vuln-sources.conf`.

### A second Wordfence token (optional)

It is for `both` and does nothing otherwise. Wordfence limits how often you may ask.
With one token WASP asks for the first list, waits a minute and asks for the second,
and that second request is the one that tends to be refused ("429"). A second token
fetches the detailed list by itself, without the wait.

```sh
doas wp-plugins.sh set-key wordfence2 <token>    # add it
doas wp-plugins.sh vuln-sources                  # is it in use?
doas wp-plugins.sh set-key wordfence2 none       # go back to one
```

- It must be a different token from the first.
- Wordfence does not say whether its limit is for each token or each account. **A second
  token from the same account may not help.** Use only tokens its terms allow you.
- If the second is rejected, WASP says so and uses the first for both lists.
- Being refused now and then is not a fault. Each list is kept for twelve hours, and the
  scan runs with whichever arrived.

More: [Scanning](../reference/scanning.md), [Alerts and
monitoring](../reference/alerts-and-monitoring.md). To send events to Wazuh or another
SIEM: [SIEM](../SIEM.md).
