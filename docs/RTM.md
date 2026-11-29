# Requirements traceability matrix: release acceptance criteria (brief §40)

Status key: **PASS** = backed by test evidence · **FAIL** · **BLOCKED** · **NOT TESTED** ·
**N/A**. "Implemented" means configuration exists in the repository. It is not evidence that the
feature works.

Snapshot: 2026-11-29. Candidate build: **v0.1.9-pre-588e8ba** (sha256 379d7c16…01a0d520). Installer, installed-system boot and encryption now have VM evidence. Rows needing the real Chromebook remain the owner's checks.

| # | Criterion | Implementation | Test | Status | Evidence / blocker |
|---|---|---|---|---|---|
| 1 | ISO generated | `build.sh`, `auto/config` | CI build | **PASS** | GitHub Actions run 46152426885; 1,161,789,440 bytes |
| 2 | ISO structurally valid | — | `tests/iso-check.sh` | **PASS** | 0.1.9-pre-588e8ba: 50 passed, 0 failed, 2 warnings |
| 3 | Integrity verification | `build.sh` checksums | `sha256sum -c` | **PASS** | Published 0.1.9 ISO re-downloaded and verified by the installer test before use |
| 4 | ISO bootable | isolinux + GRUB EFI | `tests/qemu-boot.sh` | **PASS (VM)** | BIOS and UEFI, 4 GiB, Westmere CPU; boot menu and desktop screenshots in `docs/screenshots/` |
| 5 | Live desktop works | Xfce config in `includes.chroot` | VM screenshots + manual | **PASS (VM, visual)** | Autologin to the Kestrel desktop: top bar, dock, tablet buttons, wallpaper. Interaction not yet tested |
| 6 | Graphical installer works | Calamares + Kestrel config (D-25) | `tests/qemu-install.sh` | **PASS (VM)** | install-test runs 46236093511 (plain) and 46236098829 (encrypted) on v0.1.9-pre-588e8ba; every page photographed. Four blockers found and fixed on the way (DEF-025, 028, 032, 034) |
| 7 | Installs successfully | Calamares | `tests/qemu-install.sh` + `inspect-installed.sh` | **PASS (VM)** | install-test runs 46236093511 (plain) and 46236098829 (encrypted) on v0.1.9-pre-588e8ba; disk inspection 18/18 (plain), 20/20 (encrypted) |
| 8 | Installed system boots alone | GRUB + EFI fallback loader | VM, ISO detached | **PASS (VM)** | Boots to login and desktop with its firmware entry, and again with the firmware boot list wiped (fallback loader); 0 failed systemd units; 14.1 s to desktop in the VM |
| 9 | Boots on target Chromebook | BIOS + UEFI boot paths | Physical | **PASS (owner, live USB)** | Booted 0.1.4 from USB to the desktop |
| 10 | Internal storage | stock kernel (sdhci-acpi) | Physical | NOT TESTED | |
| 11 | Wi-Fi | firmware-iwlwifi (7265D), NM | Physical | **PASS (owner, live USB)** | Connected and streamed video |
| 12 | Bluetooth | BlueZ, Blueman; ibt-hw-37.8 firmware | Physical | NOT TESTED | Chipset confirmed: Intel 8087:0a2a; works on current Ubuntu |
| 13 | Internal speakers, safely | Debian SST route + chtmax98090 UCM (D-09a) | Physical, low volume first | **PASS (owner, live USB)** | YouTube video played with sound. Debian's SST route works on this machine |
| 14 | Internal microphone | as 13; jack-detection fallback (DEF-022) | Physical | **PARTLY** | 0.1.4: works after choosing the "Mic, Speaker" profile by hand. Automatic choice built in 0.1.7+, owner retest pending |
| 15 | Headphone jack | as 13 | Physical | NOT TESTED | |
| 16 | Keyboard | stock atkbd; top-row hwdb map (DEF-021) | Physical | **PARTLY** | Typing works (owner, 0.1.4). Volume/brightness/mute map built, owner retest pending |
| 17 | Touchpad | libinput defaults (`40-kestrel-touchpad.conf`) | Physical | **PARTLY** | Works (owner, 0.1.4); recovery after tablet mode fixed (DEF-020), retest pending |
| 18 | Graphics | i915 + Mesa | VM + physical | **PASS (owner, live USB)** | Desktop and video playback on the Chromebook (0.1.4) |
| 19 | Brightness controls | xfce4-power-manager | Physical | NOT TESTED | |
| 20 | Power management | xfce4-power-manager, logind | Physical | NOT TESTED | |
| 21 | Native packages (APT) | Debian repos, GNOME Software | VM | NOT TESTED | |
| 22 | Flatpak + Flathub | hook `0200-flathub` | Build verify; VM | **PARTLY** | Flathub remote verified in the image; installing an app not yet exercised |
| 23 | AppImage | libfuse2t64, fuse3 | VM: run an AppImage | NOT TESTED | Integration helper not implemented |
| 24 | Snap on demand | documented | VM | NOT TESTED | |
| 25 | System updates | unattended-upgrades, PackageKit + plugin, Flatpak timer (DEF-023, 024) | Build verify | **PARTLY** | Configuration verified in the image and on the installed disk (timer enabled); an actual update not yet exercised |
| 26 | Default apps work | `40-apps.list.chroot` | VM | NOT TESTED | |
| 27 | macOS-inspired desktop | panel/xfwm4/xsettings XML | Screenshots | NOT TESTED | Branding renders verified as images only |
| 28 | No unresolved critical security issue | D-16 | `SECURITY-REVIEW.md` | **PASS (review)** | No critical findings; open items listed there |
| 29 | No unresolved major defect | — | Defect register | **PARTLY** | DEF-020/021/022 fixed, awaiting owner retest; DEF-031 (intermittent ISO check) under observation |
| 30 | ISO matches published checksum | `build.sh` | `sha256sum -c` | **PASS** | Verified by the installer test on the published 0.1.9 ISO |
| 31 | **Tablet use kept** (owner requirement): auto-rotation, touch aligned when rotated, touchpad off when rotated, on-screen keyboard (desktop, login, unlock), rotation lock | `kestrel-autorotate`, `kestrel-rotation-lock`, `kestrel-keyboard-toggle`, iio-sensor-proxy, Onboard, greeter and screensaver config | `tests/test_autorotate.sh` (logic); physical fold/rotate test | **FAIL in 0.1.4 → fixed in 0.1.5, retest pending** | Logic unit-tested 9/9 with stubs; sensors and touch only testable on the device |
| 32 | USB Creator makes bootable sticks safely (owner requirement) | `kestrel-usb-creator`, `kestrel-usb-write` (D-24) | `tests/test_usb_writer.sh` (29, mutation-checked), `tests/test_usb_creator.sh` (15); physical | **PASS (unit) / NOT TESTED (physical)** | Writing a real stick: owner check B14 |
| 33 | Chrome and Zoom available (owner requirement) | `kestrel-app`, `kestrel-install-app` (D-23) | `tests/test_kestrel_app.sh` (16); physical | **PASS (unit) / NOT TESTED (physical)** | Real download and install need Wi-Fi on the Chromebook |
| 34 | VLC is the default video player (owner requirement) | `vlc`, `/etc/xdg/mimeapps.list` | Build verify | **PASS (build)** | Default verified in the image; playback not yet exercised |
| 35 | Encrypted installation works and protects its key | Calamares LUKS, cryptsetup-initramfs (DEF-028) | `tests/install-steps-encrypted.txt` + inspection | **PASS (VM)** | Passphrase prompt at start-up, unlock, desktop; initramfs and key file root-only (CVE-2019-13179) |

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
| Update channel: package and signed repository (D-27) | `tests/test_update_repo.sh`: package contents, signature verifies with the public key only, edited index / other key / swapped package rejected | PASS (15/15) | S15, local |
| Update channel: owner setup tool (D-27) | `tests/test_setup_updates.sh`: handed-over key imports and signs as the workflow does, verifies against the installed keyring, nothing private left behind, refuses root | PASS (24/24) | S15, local |
| Update channel: end-to-end (D-27) | `tests/update-steps.txt` on v0.1.9-pre-588e8ba: setup tool, one-time install, upgrade via unattended-upgrade and Software, attacker-signed channel refused, launch animation after restart | Pending (VM run) | install-test |
