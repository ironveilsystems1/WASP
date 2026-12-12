# Vendored tools

Third-party code shipped inside this repository, unchanged, so the installer
never fetches and runs a script from the internet at build time. Each file is
covered by `MANIFEST.sha256`, so a signed release pins it like WASP's own code.

| File | Upstream | Version | Licence | sha256 |
|---|---|---|---|---|
| `alpine-make-vm-image` | [alpinelinux/alpine-make-vm-image](https://github.com/alpinelinux/alpine-make-vm-image), commit `f6af120` (2026-12-08) | 0.13.4 plus one fix (`set -e` failures reported as success) | MIT, `LICENSE.alpine-make-vm-image` | `860b2b9efb73869085ba0a9401555ff0eac29072d102ffd39884ddb90aedc2f4` |

## alpine-make-vm-image

Builds a bootable Alpine disk image straight from Alpine's package
repositories. WASP uses it (through `lib/alpine-image.sh`) instead of
downloading one of Alpine's prebuilt cloud images, because Alpine stopped
publishing BIOS cloud images for x86_64 after 3.24.1 (3.24.4 and 3.25 are
Limine-only), and because a build chooses exactly what is in the image.

What it trusts, and how that is checked:

- **Packages**: every package is verified by apk against Alpine's signing
  keys, the ones in `alpine-keys/` (taken from the script's `ALPINE_KEYS`). A package that is
  altered or not signed by Alpine is refused. This is stronger than the
  SHA-512 of a whole image, which was fetched from the same server as the
  image it checked.
- **apk itself**: on a host without apk (a Proxmox host is Debian), the
  script downloads a static `apk` from Alpine's GitLab and checks it against
  the SHA-256 pinned in the script (`APK_TOOLS_SHA256`) before running it.

**What the commit after 0.13.4 changes.** One line: 0.13.4's exit handler
was `trap 'cleanup; exit 0' EXIT`, so a build that failed part-way exited 0
and looked successful. Commit `dda7771` makes it `trap 'cleanup' EXIT`, so
the failure's own status comes through. WASP depends on that: `lib/02` stops
on a non-zero exit. (`f6af120`, on top, touches only upstream's CI file.)
Read with `git diff ab659ff f6af120 -- alpine-make-vm-image` upstream.

## alpine-keys/

Alpine's package-signing public keys, written out of the script's own
`ALPINE_KEYS` block (`test/test-alpine-image.sh` checks they match it). The
builder is always given `--keys-dir lib/vendor/alpine-keys` (10.44): without
it, it would use the build host's `/etc/apk/keys` when that directory exists,
so the trust anchor would depend on the host rather than on this release.
These are also the only keys the built VM trusts, until first boot's
`apk upgrade` installs `alpine-keys` from Alpine.

Upstream's CI at this commit built x86_64 images in BIOS (with and without a
partition table) and UEFI modes from `latest-stable` (Alpine 3.25) on Ubuntu;
its failed step was the separate aarch64 job's emulator setup, which WASP
does not use.

To update: copy the new script and licence here, record the commit, version
and sha256 above, run `test/test-alpine-image.sh`, and note it in
`CHANGELOG.md`. Read the diff first: it runs as root on the Proxmox host.
