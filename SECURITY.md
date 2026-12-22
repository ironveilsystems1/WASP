# Reporting a security flaw

Email **hello@ironveil.systems**, with "WASP security" in the subject. Please do not open
a public issue: it tells attackers before anyone can upgrade.

## What helps

- The release: `grep '^WASP_RELEASE' install.sh`, or the banner of `doas wasp-menu`
- What someone could do with it, and what they need first
- The steps, or the file and line
- Whether it is already public, or being used

Send no client data, passwords or keys. If you need to send something sensitive, say so
in the first email and we will agree on a way.

## What happens next

The IronVeil Systems team reads it, tries to reproduce it, and tells you what we found.
If it affects installed VMs, a fix and a signed release come before anything else in
progress. `CHANGELOG.md` then says what was wrong and who found
it, unless you would rather not be named. There is no bounty, and no promised response
time.

## What counts

Anything that breaks a promise in ["What should always
hold"](AGENTS.md#what-should-always-hold), or gives someone access they should not have.
Limits we already know about are in [TODO.md](TODO.md) and [Known
limitations](docs/reference/limits-and-questions.md).

- **Fixes go into the newest release only.** To upgrade a VM: `doas wasp-upgrade.sh check`.
- **A flaw in Alpine, Podman, WordPress, a plugin or another project** goes to that
  project. Tell us too if WASP makes it worse, or could stop it. What we already know:
  [Advisories](docs/ADVISORIES.md).
- **Test on your own VM.** Never on a site you do not run.
