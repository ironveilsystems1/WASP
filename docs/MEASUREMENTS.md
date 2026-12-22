# Measurements

Two things WASP used to describe in words: how much the malware scan finds, and
how long things take. Both can be run again, and both are meant to be compared
with the last time.

## Malware detection

`sudo bash test/malware-rates.sh` (10.59, 2026-12-22). The signature scan alone:

| What was scanned | Collected | Files | Found | CRITICAL or HIGH |
|---|---|---|---|---|
| **Infections from WordPress sites, never read** | **2023 to 2026** | **76** | **70%** | **66%** |
| Webshells of every kind, never read | up to 2026 | 184 | 73% | 72% |
| Malware the rules were written from | 2020 to 2022, and older | 1,545 | 90% | 89% |

| Published WordPress code | Files | CRITICAL | HIGH |
|---|---|---|---|
| Used while writing the rules | 18,658 | 0 | 8 |
| Never used | 2,289 | 0 | 3 |

**Read the first row.** Rules are written from older malware and marked on newer
malware nobody here has opened, which is the position they are in on your site: the
next infection is always newer than the rules. On the same files 10.58 found 66%, and
69% of the webshells.

- **The dates are when the sample was found on a site.** The newest are from 2026. The
  older years are what the rules were written from, not what they are judged by.
- **76 is a small number.** One more file found is worth more than a percentage point.
- **CRITICAL is what an import keeps out by itself.** HIGH and SUSPICIOUS are reported
  and left to you.
- About a third of what is missed among the 2022 samples is not harmful by itself: an
  empty file, an image, half of something.
- **Not measured**: every other layer. A PHP file in uploads, a changed WordPress file,
  an extra administrator or a planted database row is found without any of these rules.
- A set that has been read moves to the "written from" row for good, and a new one
  takes its place.
- The samples are other people's, fetched when the test runs and never stored, shipped
  or run. Where each comes from, at which commit: `test/rates/sources.tsv`.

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
