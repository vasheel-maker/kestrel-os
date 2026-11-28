# Kestrel OS

A lightweight, macOS-inspired Linux system built on Debian 13, for one machine: the
**Acer Chromebook N15Q8** (most likely the CB3-531 "BANJO", Intel Bay Trail; to be confirmed).

## Status

| | |
|---|---|
| Release classification | **Pre-alpha. No ISO has been built.** |
| Hardware profile | Provisional (awaiting the hardware report) |
| Build configuration | Written, linted and package names verified; **never executed** |
| Hardware diagnostic | Complete; unit-tested and run end-to-end in a sandbox |

### Why no ISO yet

The session that created this repository had no network route to Debian mirrors, no live-build,
no loop-device or QEMU tooling, and no KVM. A Debian live ISO cannot be built or boot-tested without
these. Everything that does not depend on them has been done. Building needs any x86_64 Linux machine
with about 25 GB free and internet access, or the included GitHub Actions workflow. The Chromebook itself
is too small (16 GB eMMC) to build on.

## Step 1 for the owner: run the hardware diagnostic (5 minutes, read-only)

The configuration for audio, Wi-Fi, Bluetooth and keyboard depends on what is actually inside your
machine. This script reads it. It installs nothing, changes nothing and never touches firmware.

1. On the Chromebook, in Lubuntu, download `hw-diagnose.sh` (for example to your Downloads folder).
2. Open a terminal: **Ctrl + Alt + T**.
3. Type `cd ~/Downloads` and press Enter.
4. Type `sudo bash hw-diagnose.sh` and press Enter, then your password. (Typed characters stay hidden.)
5. It finishes in under a minute and prints the location of a file named like
   `kestrel-hw-report-20261128-141500.tar.gz` in your home folder.
6. Optionally open `report.txt` in the same folder to see what it contains. MAC addresses, serial
   numbers, Wi-Fi network names, your user name and hostname are replaced with placeholders.
7. Send the `.tar.gz` file back in the chat. If that is awkward, `report.txt` alone is enough.

Also say, in a sentence each: do the **speakers** work in Lubuntu today? The **microphone**? The
**headphone jack**? Have you ever run a Chromebook audio fix script? Do the **brightness and volume keys**
work? Does **suspend** (closing the lid) resume properly?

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

1. **Hardware confirmation:** owner runs the diagnostic; the profile is finalised and the audio and keyboard configuration written.
2. **First build:** iterate until `iso-check.sh` passes; record footprint and package manifest.
3. **VM stage:** live boot, Calamares install to a disposable disk, independent boot, reboot persistence, package-ecosystem tests (APT, Flatpak, AppImage, Snap).
4. **Desktop finish:** Calamares branding, boot splash, light/dark toggle, AppImage integration, screenshots review at 1366×768.
5. **Release candidate:** clean build, full QA reports, SBOM, security review, USB and installation guides, physical test checklist.
6. **Physical validation by the owner,** non-destructive (live USB) first. Stable only if every mandatory criterion passes.

## Decisions waiting on the owner

- **Network printer discovery** (D-14): enable avahi and cups-browsed (convenient; two network-listening services) or keep them off (add printers manually)?
- **Name:** "Kestrel OS" is a provisional working name and has not been checked for trademark conflicts.
