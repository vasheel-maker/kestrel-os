# Kestrel OS

A lightweight, macOS-inspired Linux system built on Debian 13, for one machine: the
**Acer Chromebook R11** (CB5-132T, model N15Q8, board CYAN; Intel Braswell Celeron N3060, 4 GB RAM,
29 GB eMMC, 11.6" touchscreen convertible), confirmed from the owner's hardware report.

## Status

| | |
|---|---|
| Release classification | **Pre-alpha. No ISO has been built.** |
| Hardware profile | **Confirmed** (hardware report, 2026-11-28) |
| Build configuration | Written, linted and package names verified; **never executed** |
| Hardware diagnostic | Complete; unit-tested and run end-to-end in a sandbox |

### Why no ISO yet

The session that created this repository had no network route to Debian mirrors, no live-build,
no loop-device or QEMU tooling, and no KVM. A Debian live ISO cannot be built or boot-tested without
these. Everything that does not depend on them has been done. Building needs any x86_64 Linux machine
with about 25 GB free and internet access, or the included GitHub Actions workflow. The Chromebook itself
is too small (16 GB eMMC) to build on.

## Hardware diagnostic: done

The owner ran `tools/hw-diagnose.sh` on 2026-11-28. Results are in `docs/HARDWARE-PROFILE.md`.
Still open: whether the internal speakers, microphone, top-row keys and suspend work on the current
system, and whether tablet mode matters.

## Building the ISO

```bash
sudo ./build.sh            # uses a debian:trixie container if the host is not Debian 13
sudo ./build.sh --clean    # release build from a clean tree
SNAPSHOT=20261128T000000Z sudo ./build.sh   # pin all packages to a dated snapshot
```

Outputs go to `out/`: the ISO, a package manifest, `CHECKSUMS.txt` (SHA-256/512, size, build ID),
`build-info.txt` (recorded inputs) and `iso-check-report.md`. Then:

```bash
bash tests/qemu-boot.sh out/*.iso     # BIOS + UEFI boot in a 2 GiB VM, screenshots
```

Or push the repository to GitHub and run the `build-iso` workflow, which builds, verifies,
boot-tests and uploads the artefacts.

## Repository layout

```
build.sh                    one-command build
auto/                       live-build entry points (configuration options)
config/hardware-profile.env hardware assumptions + required firmware (drives build checks)
config/package-lists/       every package in the image, grouped and commented
config/hooks/normal/        build-time scripts (locales, Flathub, policy, dock, verification)
config/includes.chroot/     files placed into the system (desktop defaults, branding, zram, journald)
tools/hw-diagnose.sh        read-only hardware report for the Chromebook
tests/                      sanitiser tests, lint, ISO structural checks, VM boot test
docs/                       decision log, hardware profile, traceability matrix, risks/defects
.github/workflows/          CI build + test
```

## Roadmap

1. ~~**Hardware confirmation**~~ done (session 2). Remaining owner answers: speakers, keys, suspend, tablet use.
2. **First build:** iterate until `iso-check.sh` passes; record footprint and package manifest.
3. **VM stage:** live boot, Calamares install to a disposable disk, independent boot, reboot persistence, package-ecosystem tests (APT, Flatpak, AppImage, Snap).
4. **Desktop finish:** Calamares branding, boot splash, light/dark toggle, AppImage integration, screenshots review at 1366×768.
5. **Release candidate:** clean build, full QA reports, SBOM, security review, USB and installation guides, physical test checklist.
6. **Physical validation by the owner,** non-destructive (live USB) first. Stable only if every mandatory criterion passes.

## Decisions waiting on the owner

- **Network printer discovery** (D-14): enable avahi and cups-browsed (convenient; two network-listening services) or keep them off (add printers manually)?
- **Name:** "Kestrel OS" is a provisional working name and has not been checked for trademark conflicts.
