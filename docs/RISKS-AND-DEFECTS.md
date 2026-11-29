# Risk register, defect register and known limitations

## Risks

| ID | Risk | Likelihood | Impact | Mitigation | Owner action |
|---|---|---|---|---|---|
| R1 | Internal audio fails on Debian's SST route (Debian builds no SOF driver for this chip; Ubuntu's working route is SOF) | Medium | Critical (mandatory criterion) | Live-USB test before any installation; Ubuntu 26.04 base as the proven fallback | Test sound from the live USB |
| R2 | ~~Wi-Fi/BT chipset differs from assumption~~ **Closed**: confirmed Intel 7265 + 8087:0a2a; profile updated | — | — | — | — |
| R3 | RAM pressure under heavy browsing (4 GB confirmed; Falkon alone used ~1.6 GB at report time) | Low–Medium | Moderate | zram, lean services; measure | — |
| R4 | ~~Firmware type unknown~~ **Closed**: MrChromebox UEFI Full ROM 2606.1 | — | — | — | — |
| R5 | ~~BANJO EOL~~ **Not applicable** (wrong board). CYAN firmware was released July 2026 | — | — | — | — |
| R6 | First live-build run fails (configuration never executed) | High | Low (iteration cost) | Verify hook and lint; CI log; iterate | Provide a build environment (see README) |
| R7 | Debian's Calamares settings show Debian branding and remove live packages differently than expected | Medium | Minor | Override branding in a later phase; VM install test | — |
| R8 | Idle-state freezes on Atom-class CPUs. **Reduced**: the Ubuntu install runs all C-states (C1–C7S) with no workaround on the kernel command line | Low | Major if present | Stress test on Debian kernel | — |
| R9 | The *current* Ubuntu install is 99% full (274 MB free of 29 GB): updates may fail now | High | Major for the existing system | Advised clean-up (old kernels, old snap revisions) | Owner's choice |
| R10 | One-off distribution creates a maintenance burden (the owner must keep it updated) | Certain | Moderate | Stay on stock Debian packages and kernel so ordinary `apt` updates keep it secure; no custom kernel | Accept |

| R11 | Debian kernel/firmware contents could not be inspected in advance (sites blocked) | Medium | Low (build fails loudly, then fix) | `REQUIRED_KERNEL_CONFIG`, `REQUIRED_FIRMWARE_GLOBS` enforced by the verify hook | — |
| R12 | Tablet experience on Xfce falls short of the owner's current experience (rotation helper and Onboard are untested on the device; no hinge-angle tablet detection) | Medium | Major (owner requirement) | D-21 components; physical fold/rotate test; GNOME as fallback desktop | Physical test |

## Defect register

| ID | Found | Severity | Description | Status | Retest |
|---|---|---|---|---|---|
| DEF-001 | Session 1 | Moderate | Sourcing `hw-diagnose.sh` for unit tests created an output folder (side effect before the test-only exit) | Fixed: identity vars and sanitiser moved above output creation | Tests re-run: 21/21, no stray folder |
| DEF-002 | Session 1 | Moderate | User-session commands used `sudo -u` even when not root, which could stop for a password prompt | Fixed: `ASU` prefix is empty when not root; `sudo -n` when root | Sandbox run OK |
| DEF-003 | Session 1 | Major (security) | Image could have carried a build-time snakeoil TLS key and machine-id shared by every installation | Fixed: removed in `0300` hook, asserted in `0900` hook and `iso-check.sh` | Unexecuted until first build |
| DEF-004 | Session 1 | Moderate | Firmware glob list in the verify hook was subject to pathname expansion | Fixed: `set -f` around list splitting | `sh -n` only |
| DEF-005 | Session 1 | Minor | Two test scripts not executable (caught by `lint.sh`) | Fixed | Lint PASS |
| DEF-006 | Session 1 | Minor | `auto/build` relied on an unconfirmed live-build success message | Fixed: success judged by the ISO's existence | Unexecuted |
| DEF-024 | Build-time verify (0.1.8 first build) | Major (DEF-023 fix incomplete) | PackageKit was installed but GNOME Software still could not manage system updates: Debian ships the PackageKit plugin in a separate package, gnome-software-plugin-deb. The verify hook's plugin check caught it; its `pkcon` check was itself wrong (pkcon is in packagekit-tools) | gnome-software-plugin-deb added; daemon check corrected | Next build's verify output |
| DEF-023 | Owner question ("does it update itself?") | Major (maintainability for a non-technical owner) | Updates incomplete: GNOME Software lacked PackageKit, so it could not show or install system updates; its background service was disabled, so Flatpak apps only updated when Software was opened; Kestrel's own changes have no update channel. Also, hook 0300's comment wrongly said Debian's unattended-upgrades default is security-only; it also covers stable point releases. | PackageKit added (verified at build); daily Flatpak update timer; trixie-updates and Google's repository added to unattended-upgrades; comment corrected. **Open:** Kestrel's own changes still need a new ISO; a Kestrel apt repository is planned | Next live-USB test; installed-system test |
| DEF-022 | **Owner's live-USB test** | Major (mandatory: internal microphone) | Internal mic unusable by default: PipeWire picked the "Headphones, Headset" profile with nothing plugged in. Cause: the UCM profile expects jack controls `Headphone Jack` / `Headset Mic Jack`, but Debian 6.12's machine driver exposes one `Headset Jack`, so plug state was unknown and the higher-priority headphone/headset devices won. Debian's and Ubuntu's UCM files are identical here (verified by git diff 1.2.14 vs 1.2.15.3). Owner confirmed the mic works after manually selecting "Mic, Speaker" | Fixed: Debian's own device files with a conditional JackControl (falls back to `Headset Jack`), pattern from upstream HDA/DualCodecs; installed via dpkg-divert; verify hook + lint checks. **Known limit:** headphones without a microphone also switch input to the headset mic while plugged in | Next live-USB test |
| DEF-021 | **Owner's live-USB test** | Major | Top-row volume keys did nothing: the CYAN keyboard sends plain F6–F10 (volume-up acted as F10 in a terminal). Lubuntu handles them; Kestrel had no mapping | Fixed: udev hwdb rule for this model only (brightness, mute, volume); build-time query checks it matches CYAN and no other machine | Next live-USB test |
| DEF-020 | **Owner's live-USB test** | Major (owner requirement: tablet use) | After tablet mode, the touchpad stayed off: xinput lists a disabled device as `∼ Elan Touchpad`, and the helper passed that prefixed name back to `xinput enable`, which failed silently. The unit-test stub had not modelled xinput's floating-device listing | Fixed: prefix stripped; stub made stateful; owner's real rotation sequence added as a regression test (12/12 pass; 2 of them failed before the fix) | Next live-USB test |
| DEF-019 | Session 3 self-review | Major (process) | The DEF-017/018 fixes were chained after a command that failed (release edit refused), so they never ran; build 9 (v0.1.3-pre-2645883) contained only a version bump and was reported as fixed before its commit was checked | Fixed: edits applied as separate steps, each asserted, and the commit diff checked before pushing | Commit diff shown |
| DEF-018 | Screenshot review | Minor | On-screen keyboard forced on at the login screen (`a11y-states=+keyboard`), covering a third of the screen in laptop use | Fixed: available from the accessibility menu, off by default | Next build screenshots |
| DEF-017 | Screenshot review | Critical (live USB unusable) | Live session showed a login screen with no user to log in as: `user-setup` (a live-config recommend) was not installed because recommends are off | Fixed: listed explicitly, enforced by the verify hook. Releases v0.1.2-pre-fd7f120 and v0.1.3-pre-2645883 are affected; do not use | Next build screenshots must show the desktop |
| DEF-016 | Screenshot review (session 3) | Major (test validity) | VM boot test passed while both VMs sat at the boot menu: the live system has no menu timeout, and the pass rule (non-blank screen) could not tell a menu from a desktop. Earlier "boot test PASS" claims were overstated | Fixed: test presses Enter; pass requires a changed, full-resolution final screen; screenshots reviewed by a person | Release VM test rerun |
| DEF-015 | CI run 7 review | Major (would break installation) | live-build removes the GRUB EFI packages it installs for image assembly; Calamares needs them on the live system to install a bootloader | Fixed: grub-efi-amd64-bin, grub2-common, efibootmgr listed explicitly | Installer test (pending) |
| DEF-014 | CI run 6 | Moderate (test harness) | VM test could not create its output folder (out/ owned by root) so QEMU never started: the ISO was not tested, not failed | Fixed: chown in workflow and build.sh; temp-dir fallback; sockets in a short temp path | CI run 7 |
| DEF-013 | CI run 6 | Moderate | `is_trixie_host` sourced /etc/os-release in the main shell, overwriting VERSION, so the ISO was named `kestrel-os-13 (trixie)-…` | Fixed: subshell | CI run 7 |
| DEF-012 | CI run 3 | Minor (check quality) | Private-key check matched text that was not a key (pattern `PRIVATE KEY-----` too loose); the narrower `BEGIN … PRIVATE KEY` check finds no key files in the image | Fixed: narrower pattern; offending files now printed with owning package | CI runs 4–5 |
| DEF-011 | CI run 3 | Critical (would have shipped without the needed audio driver) | Debian kernels lack the SOF driver Ubuntu uses; caught by the verify hook before an ISO was produced | Switched to Debian's SST route (D-09a); physical test decides | Pending |
| DEF-010 | CI run 2 | Major (build blocker) | alsa-ucm-conf pinned to backports needs backports libasound2t64; apt could not resolve | Fixed: pin removed, stock trixie package used | CI run 3 |
| DEF-009 | CI run 1 | Moderate | ShellCheck SC2144 in build.sh: `[ -f ./*.packages ]` misbehaves with globs; 5 style warnings | Fixed | CI run 2: static checks PASS |
| DEF-008 | Session 2 | Critical (wrong target) | Session 1 identified N15Q8 as the CB3-531 (Bay Trail). It is the R11 CB5-132T (Braswell). The firmware list, audio driver path, CPU model in VM tests and RAM targets were wrong | Fixed: profile, packages, verify hook, iso-check, VM CPU (Westmere) and RAM (4 GiB) updated from the report | Lint and unit tests re-run; build-time checks still to execute |
| DEF-007 | Owner report | Major (usability) | Launched via "Run in Terminal" without sudo, the window closed on exit so the owner never saw where the report was saved; the report was also incomplete without root | Fixed in v1.1.0: script asks for the password itself (`sudo -v`, then re-runs as root), falls back gracefully, and waits for Enter before closing | Simulated non-root terminal run: prompt shown, fallback works, archive in Home, pause shown |

## Known limitations (current)

- No ISO exists yet. The build has not been executed (see README, "Why no ISO yet").
- The hardware profile is unconfirmed. Audio and keyboard configuration are deliberately not finalised.
- Not yet written: VM installation test, physical test checklist and results form, AppImage integration
  helper, boot splash, Calamares branding, light/dark toggle, French UI review, security assessment, SBOM.
- Tablet: no hinge-angle detection (touchpad stays on in landscape tablet position); no long-press right-click; unlock-dialog keyboard settings unverified.
- Network printer discovery is off by design (D-14) and awaits the owner's decision.
- Checksums are integrity-only. Nothing is signed (no signing identity exists).
