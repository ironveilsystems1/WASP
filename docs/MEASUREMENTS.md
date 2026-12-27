# Measurements

Two things WASP used to describe in words: how much the malware scan finds, and
how long things take. Both can be run again, and both are meant to be compared
with the last time.

## Malware detection

`sudo bash test/malware-rates.sh` (10.74, 2026-12-26). The signature scan alone:

| What was scanned | Collected | Files | Found | CRITICAL or HIGH |
|---|---|---|---|---|
| **Infections from WordPress sites, never read** | **2023 to 2026** | **76** | **74%** | **66%** |
| Uploaded to a WordPress honeypot, never read | up to 2021 | 65 | 98% | 66% |
| Webshells of every kind, never read | up to 2026 | 184 | 83% | 72% |
| Malware the rules were written from | 2020 to 2022, and older | 1,545 | 92% | 89% |

| Published WordPress code | Files | CRITICAL | HIGH |
|---|---|---|---|
| Used while writing the rules | 18,658 | 0 | 8 |
| Never used | 2,289 | 0 | 3 |

**Read the first row.** Rules are written from older malware and marked on newer
malware nobody here has opened, which is the position they are in on your site: the
next infection is always newer than the rules. On the same files 10.59 found 70%, and
73% of the webshells.

### With the published copies (10.66)

A published file that matches a rule is not reported, because it is known to be what its
author shipped. That makes room for broad rules (the NSA's) on the files nobody vouches for:

| 18,658 clean PHP files | HIGH | SUSPICIOUS |
|---|---|---|
| Every plugin has a published copy | 0 | 0 |
| No plugin has one, as if all were paid | 8 | 114 |

A real site is in between. The broad rules find 4 more of the 76 infections and 17 more of
the 184 webshells, all as SUSPICIOUS.

- **A file planted in a published plugin or in WordPress is found by comparison**, whatever
  is in it, so no percentage applies. The limits: WordPress.org has to answer; most of the
  plugin's own files must still be as published (if not, the whole folder is one HIGH
  finding); and it says nothing about a paid plugin that was already bad on the first day.
  In 10.66 eleven or more planted files in a small plugin were shown as one mild line.
  10.67 lists every one.
- **Rulesets we tried and did not ship:** YARA Forge, YARA-Rules, lw-yara and Pressidium's.
  Together they found one more webshell than this, and called 508 clean files bad.
- **Comparing 20,500 plugin and theme files** took 1.5 s. The WordPress core check went from
  9.0 s to 0.1 s, on the same test machine.

- **The dates are when the sample was found on a site.** The newest are from 2026. The
  older years are what the rules were written from, not what they are judged by.
- **76 is a small number.** One more file found is worth more than a percentage point.
- **CRITICAL is what an import keeps out by itself.** HIGH and SUSPICIOUS are reported
  and left to you.
- About a third of what is missed among the 2022 samples is not harmful by itself: an
  empty file, an image, half of something.
- The samples are other people's, fetched when the test runs and never stored, shipped
  or run. Where each comes from, at which commit: `test/rates/sources.tsv`.

### Every layer, on the same samples

`sudo bash test/malware-layers.sh --corpus DIR` (10.74). The 76 infections nobody here has read, each put in nine
places on a small site, one at a time, and every layer run alone. "Found" means the scan names that file or option.

| Where the 76 samples were put | Signatures | Place and shape | Known-good copies | Database | **All together** | Of all: CRITICAL or HIGH |
|---|---|---|---|---|---|---|
| The uploads folder | 74% | 100% | 0 | 0 | **100%** | 100% |
| Among WordPress's own files | 74% | 0 | 100% | 0 | **100%** | 100% |
| New file in a published plugin | 74% | 3% | 100% | 0 | **100%** | 100% |
| Written into a published plugin's file | 74% | 0 | 100% | 0 | **100%** | 100% |
| New file in a paid plugin, vendor's zip given | 74% | 3% | 100% | 0 | **100%** | 100% |
| New file in a paid plugin, no zip, after the first record | 74% | 3% | 100% | 0 | **100%** | 100% |
| In a theme nobody published, there from the first day | 74% | 3% | 0 | 0 | **74%** | 66% |
| mu-plugins | 74% | 100% | 0 | 0 | **100%** | 66% |
| In an option WordPress loads on every page | 0 | 0 | 0 | 75% | **75%** | 75% |

- **There is no single percentage for "the scan",** and we will not print one: it would depend on how often attackers use each place, which this does not measure.
- **The weak row is code that was already there on the first day**, in a theme or plugin nobody published: only signatures look at it. That is an import of a site with bespoke or paid parts. A vendor's zip moves a paid plugin from that row to the 100% above it.
- **100% in a known-good row says nothing about the samples.** The comparison never reads what is in the file, only that it is not the author's. It needs WordPress.org to answer, or the vendor's zip.
- **mu-plugins are named, not judged**: any file there that is not WASP's is a line to read (SUSPICIOUS), so it is 100% found and 66% CRITICAL or HIGH.
- **The last row was 0 until 10.74.** The check asked for options marked "yes"; since WordPress 6.6 they are marked "on" or "auto". Measuring it is how the fault was found. On six production sites the corrected check reports nothing.
- **Not measured:** posts, planted accounts, and code hidden in an option as something other than PHP.

### Keeping the exam new

- **Nobody reads a held-out set.** Read one to write a rule and it moves to "written from" for good.
- `test/malware-rates.sh --fresh` asks the sources what they collected since the recorded commit and scores only that. CI runs it each time. On 2026-12-26 there was nothing newer, so the 76 are still the newest.
- **When there is:** put the new commit in `test/rates/sources.tsv` and the new numbers in `expected.env`, in a commit of its own, before any rule changes. The old set stays as a gate against going backwards.
- **CI fails** if fewer samples are found in any held-out set, if a layer finds fewer in any of the nine places, or if one more clean file is called CRITICAL or HIGH.
- The honeypot set is old (2021 at the latest) and close to what the rules were written from, so its 98% is a check against going backwards, not a promise.

What the rules were written from, besides samples: published analyses of
[NDSW](https://blog.sucuri.net/2022/06/analysis-massive-ndsw-ndsx-malware-campaign.html),
[xjquery and SocGholish](https://blog.sucuri.net/2023/05/xjquery-wave-of-wordpress-socgholish-injections.html),
[hidden administrators](https://blog.sucuri.net/2025/09/hidden-wordpress-backdoors-creating-admin-accounts.html),
[must-use plugin backdoors](https://www.wordfence.com/blog/2026/09/inside-a-malicious-stealthy-wordpress-must-use-plugin/) and
[WP-VCD](https://patchstack.com/articles/wp-vcd-malware-analysis). 29 of the webshell
rules are Arnim Rupp's, from [signature-base](https://github.com/Neo23x0/signature-base).

## Speed

`test/benchmark.sh --corpus DIR` (10.58, 2026-12-22):

| Site | Holds | Unpack (s) | Scan (s) | Copy in (s) | Database (s) | Import, all (s) | Signature scan alone (s, memory) | Front page (ms) | A post (ms) | Search (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| small | 6672 files, 245 MB, database 1 MB | 8.1 | 6.4 | 1.4 | 0.2 | 16 | 1.3 (17 MB) | 128 | 95 | 111 |
| medium | 24390 files, 920 MB, database 14 MB | 31.6 | 19.8 | 7.2 | 0.9 | 60 | 9.5 (26 MB) | 151 | 100 | 119 |
| large | 85168 files, 3296 MB, database 135 MB | 119.3 | 116.2 | 11.6 | 6.8 | 254 | 43.4 (26 MB) | 162 | 177 | 353 |

2 CPU(s) (Intel(R) Xeon(R) Processor @ 2.80GHz), 8023 MB RAM, PHP 8.3.6, MariaDB 10.11.14. Page times: median of 20, after 5 to warm up, no page cache.

- **Unpack, scan and copy** are the shipped import. **Database** is the restore alone.
- **A site like the one pulled on 2026-12-21** (31,410 files, 1.1 GB) sits just above
  "medium": a little over a minute, not counting the download.
- **Page times** are without a page cache and with PHP's own web server in place of
  Apache. They show how a page grows with the site, not what a visitor will see.
- Taken on a shared test machine, not a WASP VM. Compare two releases on one
  machine, or two machines on one release.

**PHP's compiled-code cache.** The WordPress image's settings hold about 7,100 PHP files of
ordinary plugins; from 10.66 it is about 10,000. Sites here have 4,300 to 9,300. A file that
does not fit is compiled again on every request. A site whose files already fitted will not
get faster from this.

**Workers (10.67).** WordPress 7.2 with nine plugins under the container's 768 MB, on the test
machine, 240 uncached front pages:

| Workers allowed | Visitors at once | Pages a second | Lost pages | Workers killed for memory |
|---|---|---|---|---|
| 150 (Apache's default, until 10.66) | 60 | 13.3 | 39 | 39 |
| 16 (10.67) | 60 | 15.1 | 0 | 0 |
| 16 | 150 | 14.8 | 0 | 0 |

On six live sites a worker holds 6 to 18 MB of its own between requests, and one site's
container had touched its limit. None had lost a worker. All six VMs used 580 to 690 MB of
their 4 GB at the time.

## How much memory a VM needs

One test VM on Proxmox, 2026-12-25 (10.67, 2 vCPU on a Xeon E5-2680 v4), made heavier than any
live site here: WooCommerce, Elementor, Jetpack, Yoast, The Events Calendar and GiveWP, 17,984
PHP files, the Wazuh agent running. The lowest free memory during each job, sampled every second:

| Job | 4 GB: free, time | 2 GB: free, time |
|---|---|---|
| Nothing | 3,056 MB | 1,239 MB |
| Full malware scan | 2,461 MB, 70 s | 695 MB, 96 s |
| Scan of Alpine and the images | 2,445 MB, 43 s | 816 MB, 13 s |
| Known flaws in plugins | 2,203 MB, 85 s | 413 MB, 84 s |
| Newest backup restored | 2,443 MB, 23 s | 618 MB, 24 s |
| The site imported: unpacked and scanned | 2,188 MB, 193 s | 351 MB, 241 s |
| WordPress moved to another image | not measured | 821 MB, 87 s |
| Both scans with 20 visitors at once | 2,371 MB, 71 s | 589 MB, 93 s |

- **2 GB was enough for everything**, on a site heavier than most. The least left was 351 MB.
  The request filter (AppSec) was on, using about 60 MB. It has a known memory leak and is
  restarted at 448 MB; on a bad day that would take what was left, so a VM with it is safer at 3 GB.
- 3 GB was not measured. It has 1 GB more to spare than the 2 GB column.
- Two big jobs at once, an import during a malware scan for example, were not tried.

**Workers on that VM.** 240 uncached front pages with 60 visitors at once:

| Workers, container limit | Pages a second | Lost | Most memory in the container |
|---|---|---|---|
| 16, 768 MB (10.67), just after a start | 3.0 | 1 | 768 MB, one worker killed |
| 10, 768 MB (from 10.68) | 8.1 | 0 | 436 MB |
| 16, 1024 MB | 7.9 | 0 | 579 MB |

Two processors are busy with fewer than ten pages at once, so more workers only cost memory.

## On live sites

Six production sites on WASP 10.64, 2026-12-24. Each VM has 2 vCPU and 4 GB, on one
Proxmox host. The full malware scans, and the vulnerability scans after them, ran on
all six VMs at once.

| Site | Files | PHP files | Size (MB) | Plugins | Upgrade (s) | Quick malware scan (s) | Full malware scan (s) | Vulnerability scan (s) | Page before AppSec (ms) | Page after (ms) |
|---|---|---|---|---|---|---|---|---|---|---|
| A | 8,947 | 4,300 | 4,600 | 5 | 22 | 15 | 47 | 36 | 157 | 165 |
| B | 12,512 | 6,658 | 293 | 9 | 21 | 19 | 26 | 37 | 388 | 355 |
| C | 14,545 | 7,927 | 449 | 12 | 14 | 25 | 37 | 38 | 372 | 233 |
| D | 16,185 | 5,262 | 431 | 4 | 12 | 24 | 28 | 35 | 206 | 187 |
| E | 16,189 | 9,334 | 343 | 9 | 21 | 24 | 31 | 42 | 298 | 315 |
| F | 16,455 | 9,121 | 600 | 15 | 22 | 29 | 41 | 50 | 688 | 531 |

- **Page times** are the median of 25 uncached front pages asked for on the VM itself. The
  sites were live, so they vary from run to run by more than AppSec costs: four of the six
  were faster after it was on. Read them as "no slowdown to be seen", not as a gain.
- **AppSec:** the CrowdSec container used 53 to 68 MB just after it was switched on (its limit is 512 MB).
- **Wazuh agent:** 23 to 30 MB just after connecting. With both, each VM still had about 2.9 to 3.1 GB
  of its 4 GB available, so no VM needed more memory.
- **What the full scan reported and the quick one did not** was, on five sites, code inside
  well-known plugins and themes that fetches files or creates users. Every flagged plugin file
  that WordPress.org publishes checksums for matched them; the rest were read. All harmless. On site A it was 16 old
  backup archives in the uploads folder, made before the site was cleaned, with the old
  infection still inside. They were not downloadable. The quick scan does not search
  file contents for signatures. With them in quarantine that site went from 33 CRITICAL to none.
- **Restoring each site's newest backup** into a throwaway database (`wasp-selftest.sh
  restore-test`, which every site runs weekly) passed on all six: 19 to 80 tables, and as many
  posts as the live site.

## Six sites brought up to date in one night

2026-12-26: six production sites, each VM with 3 GB. 31 plugin and theme updates, WordPress 7.2 on PHP 8.5.14,
and Alpine 3.24 to 3.25 (kernel 7.3, Podman 6.2) on the five that were not on it yet. After each step every
published page (at most 80 a site) was fetched again and compared with the start: status, visible words,
error messages.

| Site | Pages | Differ at the end | Front page before (ms) | After (ms) | Pages a second before | After |
|---|---|---|---|---|---|---|
| 1 | 13 | 0 | 181 | 234 | 15.4 | 14.3 |
| 2 | 23 | 0 | 651 | 374 | 6.7 | 11.8 |
| 3 | 17 | 0 | 377 | 311 | 10.0 | 10.5 |
| 4 | 6 | 0 | 160 | 146 | 20.0 | 22.2 |
| 5 | 80 | 0 | 386 | 386 | 11.1 | 11.1 |
| 6 | 23 | 0 | 381 | 381 | 11.8 | 11.8 |

- **Front page:** median of 25, asked for on the VM. **Pages a second:** 200 front pages, 10 at a time, timed in
  whole seconds. Live sites; differences under about 30 % are noise. Site 2 is clearly faster, and no site clearly slower.
- **Alpine 3.24 to 3.25** took 147 to 161 seconds a VM, reboot included. Every after-reboot check passed.
- **Files against their published copies** (`wp-malware-scan.sh known`), before the updates: 46,463 of 50,750 PHP and
  JavaScript files identical, 4,260 in paid or bespoke plugins and themes, no planted or changed file.
- **Restores:** each site's new backup restored into a throwaway database, 17 checks passed on every site.
- `validate-wordpress.sh` afterwards: 0 failed on all six.

## Many visitors at once

A WASP VM as built (2 vCPU, 4 GB, on a Xeon E5-2680 v4; WordPress in its own container, PHP
8.5.14, MariaDB 11.4.14, three plugins), 2026-12-24. `ab`, 300 uncached front pages at each step,
asked for inside the VM: no reverse proxy, no TLS, no page cache.

| At once | Pages a second | Median (ms) | 95th percentile (ms) | With AppSec: pages a second | Median (ms) | 95th percentile (ms) |
|---|---|---|---|---|---|---|
| 1 | 7.6 | 134 | 146 | 7.6 | 138 | 148 |
| 5 | 30.6 | 154 | 270 | 30.3 | 158 | 241 |
| 10 | 31.7 | 306 | 414 | 31.8 | 309 | 378 |
| 20 | 30.1 | 634 | 914 | 29.5 | 662 | 856 |

- None of the 2,400 requests failed, and 2.9 GB of memory was still available afterwards.
- **About 30 pages a second is what this VM does without a page cache.** Past five at once,
  more visitors do not get more pages, they wait longer.
- **AppSec added about 4 ms a page** at up to five at once, and changed the pages a second by
  2% or less.
