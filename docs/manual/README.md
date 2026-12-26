# The WASP manual

*WordPress Alpine Security Platform, by IronVeil Systems. Release 10.70.*

How to install WASP, move a site onto it, and look after it. Written to be read in
order the first time, and looked things up in after that. A branded PDF of the same
text is attached to each release.

| | Chapter | Read it when |
|---|---|---|
| 1 | [What WASP is](01-what-wasp-is.md) | You are deciding, or explaining it to someone |
| 2 | [Plan](02-plan.md) | Before you build |
| 3 | [Install](03-install.md) | You are at the Proxmox host |
| 4 | [The first hour](04-first-hour.md) | The VM is up |
| 5 | [Move a site in](05-move-a-site-in.md) | You have a site somewhere else |
| 6 | [People and signing in](06-people-and-signing-in.md) | Someone needs in, or cannot get in |
| 7 | [Plugins, themes and content](07-plugins-themes-content.md) | The site needs to change |
| 8 | [Email](08-email.md) | Mail is not arriving, or should come from the client |
| 9 | [The reverse proxy](09-the-reverse-proxy.md) | You use Nginx Proxy Manager or NPMplus |
| 10 | [What protects the site](10-protection.md) | Something is blocked, or you want to know why |
| 11 | [Watching and scanning](11-watching-and-scanning.md) | You had an alert, or want to know it is healthy |
| 12 | [Backups and recovery](12-backups-and-recovery.md) | Before you need them |
| 13 | [Updates](13-updates.md) | Monthly, and when a scan says so |
| 14 | [Many sites](14-many-sites.md) | You have more than two or three |
| 15 | [When something is wrong](15-when-something-is-wrong.md) | Now |
| 16 | [Commands, files and schedule](16-commands-files-schedule.md) | You know what you want and forgot its name |
| 17 | [Training](17-training.md) | You have never used a server, or are teaching someone |

**How to read the commands.** Sign in to the VM over SSH as your admin user and type
them as shown. `doas` runs one as root and asks for your password. Words in `<angle
brackets>` are yours to fill in. Anything that changes something important shows you
what it will do and asks first.

**If you prefer menus,** type `doas wasp-menu`. The first screen says how the site is and
asks what you want to do, in plain words. *All tools* (`a`) has everything in this manual.
**New to servers?** Start with [chapter 17](17-training.md): ten lessons, with exercises.

Deeper detail, with the reasons, is in the [reference pages](../reference/). Chapters
link to them. Everything here is checked against the code: the build fails if a
command in this manual does not exist.
