# Requirements traceability matrix: release acceptance criteria (brief §40)

Status key: **PASS** = backed by test evidence · **FAIL** · **BLOCKED** · **NOT TESTED** ·
**N/A**. "Implemented" means configuration exists in the repository. It is not evidence that the
feature works.

Snapshot: 2026-11-28, session 3. First usable test build: **v0.1.4-pre-4c8c956** (sha256 b3991cdf…a14254). Rows 1–5 now have CI evidence. Everything that needs the real Chromebook or the installer is still NOT TESTED.

| # | Criterion | Implementation | Test | Status | Evidence / blocker |
|---|---|---|---|---|---|
| 1 | ISO generated | `build.sh`, `auto/config` | CI build | **PASS** | GitHub Actions run 46152426885; 1,161,789,440 bytes |
| 2 | ISO structurally valid | — | `tests/iso-check.sh` | **PASS** | 44 passed, 0 failed, 2 warnings (kernel-module name match; lsinitramfs) |
| 3 | Integrity verification | `build.sh` checksums | `sha256sum -c` | **PASS** | Checked in CI after build; the published copy of build 0.1.2 was re-downloaded and verified OK by the release VM test |
| 4 | ISO bootable | isolinux + GRUB EFI | `tests/qemu-boot.sh` | **PASS (VM)** | BIOS and UEFI, 4 GiB, Westmere CPU; boot menu and desktop screenshots in `docs/screenshots/` |
| 5 | Live desktop works | Xfce config in `includes.chroot` | VM screenshots + manual | **PASS (VM, visual)** | Autologin to the Kestrel desktop: top bar, dock, tablet buttons, wallpaper. Interaction not yet tested |
| 6 | Graphical installer works | Calamares | VM install test (to write) | NOT TESTED | |
| 7 | Installs successfully | Calamares | VM install test (to write) | NOT TESTED | |
| 8 | Installed system boots alone | — | VM, ISO detached, 3 reboots | NOT TESTED | |
| 9 | Boots on target Chromebook | BIOS + UEFI boot paths | Physical | **PASS (owner, live USB)** | Booted 0.1.4 from USB to the desktop |
| 10 | Internal storage | stock kernel (sdhci-acpi) | Physical | NOT TESTED | |
| 11 | Wi-Fi | firmware-iwlwifi (7265D), NM | Physical | **PASS (owner, live USB)** | Connected and streamed video |
| 12 | Bluetooth | BlueZ, Blueman; ibt-hw-37.8 firmware | Physical | NOT TESTED | Chipset confirmed: Intel 8087:0a2a; works on current Ubuntu |
| 13 | Internal speakers, safely | Debian SST route + chtmax98090 UCM (D-09a) | Physical, low volume first | **PASS (owner, live USB)** | YouTube video played with sound. Debian's SST route works on this machine |
| 14 | Internal microphone | as 13 | Physical | NOT TESTED | |
| 15 | Headphone jack | as 13 | Physical | NOT TESTED | |
| 16 | Keyboard | stock atkbd; top-row mapping pending owner's answer | Physical | NOT TESTED | |
| 17 | Touchpad | libinput defaults (`40-kestrel-touchpad.conf`) | VM partial + physical | NOT TESTED | |
| 18 | Graphics | i915 + Mesa | VM partial + physical | NOT TESTED | |
| 19 | Brightness controls | xfce4-power-manager | Physical | NOT TESTED | |
| 20 | Power management | xfce4-power-manager, logind | Physical | NOT TESTED | |
| 21 | Native packages (APT) | Debian repos, GNOME Software | VM | NOT TESTED | |
| 22 | Flatpak + Flathub | hook `0200-flathub` | VM: install an app | NOT TESTED | |
| 23 | AppImage | libfuse2t64, fuse3 | VM: run an AppImage | NOT TESTED | Integration helper not implemented |
| 24 | Snap on demand | documented | VM | NOT TESTED | |
| 25 | System updates | unattended-upgrades | VM | NOT TESTED | |
| 26 | Default apps work | `40-apps.list.chroot` | VM | NOT TESTED | |
| 27 | macOS-inspired desktop | panel/xfwm4/xsettings XML | Screenshots | NOT TESTED | Branding renders verified as images only |
| 28 | No unresolved critical security issue | D-16 | Security review (to do) | NOT TESTED | |
| 29 | No unresolved major defect | — | Defect register | NOT TESTED | |
| 30 | ISO matches published checksum | `build.sh` | `sha256sum -c` | NOT TESTED | |
| 31 | **Tablet use kept** (owner requirement): auto-rotation, touch aligned when rotated, touchpad off when rotated, on-screen keyboard (desktop, login, unlock), rotation lock | `kestrel-autorotate`, `kestrel-rotation-lock`, `kestrel-keyboard-toggle`, iio-sensor-proxy, Onboard, greeter and screensaver config | `tests/test_autorotate.sh` (logic); physical fold/rotate test | **FAIL in 0.1.4 → fixed in 0.1.5, retest pending** | Logic unit-tested 9/9 with stubs; sensors and touch only testable on the device |

## Supporting component tests already run (with evidence)

| Component | Test | Result | Evidence |
|---|---|---|---|
| `tools/hw-diagnose.sh` sanitiser | `tests/test_sanitise.sh`: 21 cases (MACs, serials, UUIDs, SSIDs, hostname, user name, machine-id; no corruption of versions or PCI IDs) | PASS (21/21) | Session 1 run log |
| `tools/hw-diagnose.sh` end-to-end | Ran as root in a sandbox VM with many tools missing | PASS: exit 0, 874-line report, archive created, no MAC addresses in output | Sandbox is not the Chromebook; this shows robustness, not hardware coverage |
| Repository static checks | `tests/lint.sh` | PASS (ShellCheck not available in session; runs in CI) | Session 1 |
| Package names | All entries checked against trixie with madison (session 1); package removed/added in session 2: firmware-intel-sound removed, thermald added (in trixie) | PASS | S11 |
| Rotation helper logic | `tests/test_autorotate.sh`: rotation sequence, duplicate suppression, touch matrices, touchpad off/on incl. xinput's floating-device naming, owner's real sequence, keyboard untouched, rotation lock | PASS (12/12) | Session 3 (after DEF-020) |
| **Owner live-USB test, 0.1.4** (2026-11-28) | On the Chromebook: boot from USB, Wi-Fi, YouTube playback with sound, LibreOffice, touchscreen, rotation | Sound, Wi-Fi, LibreOffice, touchscreen: **work**. Rotation: works, but touchpad did not come back after tablet mode (DEF-020, fixed in 0.1.5) | Owner's report and terminal photo |
| Hardware discovery (§5) | Owner ran `hw-diagnose.sh` 1.1.0 as root on the target | PASS | `report.txt` 2026-11-28; profile in `HARDWARE-PROFILE.md` |
| Branding assets | Rendered with rsvg-convert, inspected visually | PASS | Session 1 |
