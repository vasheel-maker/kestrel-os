# Kestrel OS — release checklist and go/no-go for replacing Lubuntu

Installing Kestrel erases the Chromebook's internal storage. This checklist is the gate:
every **Required** line must be ticked before installing. Results are recorded per release
in the table at the end; nothing is ticked on assumption.

## A. Automated (run by GitHub Actions on every build)

| # | Check | Tool | Required |
|---|---|---|---|
| A1 | Shell syntax and ShellCheck (warnings) for all scripts and hooks | `tests/lint.sh` | Yes |
| A2 | XML, package lists, line endings, no credentials in the repository | `tests/lint.sh` | Yes |
| A3 | Hardware diagnostic sanitiser (21 cases) | `tests/test_sanitise.sh` | Yes |
| A4 | Tablet rotation logic (12 cases) | `tests/test_autorotate.sh` | Yes |
| A5 | Chrome/Zoom one-click installer (16 cases) | `tests/test_kestrel_app.sh` | Yes |
| A6 | USB Creator safety: refuses the internal disk, the live stick, partitions, non-USB disks, write-protected or empty media, oversize images; verifies the copy (29 cases, mutation-checked) | `tests/test_usb_writer.sh` | Yes |
| A7 | USB Creator screens: offers only safe sticks, two confirmations, escapes device names (15 cases) | `tests/test_usb_creator.sh` | Yes |
| A8 | Build-time verification inside the image: firmware, kernel options, keyboard map, audio profile, installer branding and EFI fallback, update settings, no keys or identities baked in | `0900-verify` hook | Yes |
| A9 | ISO structure: bootloaders, live system contents, initramfs (44+ checks) | `tests/iso-check.sh` | Yes |
| A10 | Boots to the desktop in a VM, BIOS and UEFI, 4 GB RAM, N3060-class CPU | `tests/qemu-boot.sh` | Yes |
| A11 | **Installer end-to-end in a VM**: erase a 29 GB disk, create a user, install, restart from the disk, log in; then start again with the firmware's boot list wiped | `tests/qemu-install.sh` + `install-test` workflow | Yes |
| A12 | Installed disk inspected read-only: partitions in fstab, GRUB + fallback loader, live/installer packages removed, no live sudo rule, Kestrel fixes present, firewall on, no SSH/TLS keys | `tests/inspect-installed.sh` | Yes |

A VM cannot prove anything about the Chromebook's own firmware, storage controller, sound chip,
sensors or Wi-Fi. That is section B.

## B. On the Chromebook, from the live USB (owner)

Use the ISO from the release that passed section A. Start at **low volume**.

| # | Test | Pass when | Required |
|---|---|---|---|
| B1 | Start from USB | Desktop appears | Yes |
| B2 | Wi-Fi | Connects; a web page loads (after installing Chrome from the dock) | Yes |
| B3 | Speakers | Sound plays, volume keys change it | Yes |
| B4 | Microphone | Volume Control → Input Devices: bar moves when speaking, **without changing settings** | Yes |
| B5 | Keyboard | Typing; volume, mute and brightness keys | Yes |
| B6 | Touchpad | Works; still works after tablet mode and back | Yes |
| B7 | Touchscreen and rotation | Taps land correctly in all orientations | Yes |
| B8 | On-screen keyboard | Top-bar button shows/hides it | Yes |
| B9 | Webcam | Picture appears (e.g. in Chrome) | Yes |
| B10 | Bluetooth | A phone or headphones pair | Yes |
| B11 | Sleep | Close lid 10 s, open: desktop returns, Wi-Fi reconnects | Yes |
| B12 | Battery | Battery icon shows charge; charging indicator changes when charger plugged/unplugged | Yes |
| B13 | Headphone jack | Sound moves to headphones when plugged in | If headphones available |
| B14 | USB Creator | Makes a working USB stick from a second stick | Recommended |

## C. Before pressing Install (owner)

| # | Step | Required |
|---|---|---|
| C1 | Personal files copied off the Chromebook (Documents, Pictures, Downloads, browser bookmarks) to a second USB stick, external drive or cloud — **not** the Kestrel stick | Yes |
| C2 | Wi-Fi password known | Yes |
| C3 | **Recovery stick**: a second USB stick with Lubuntu (or the current Kestrel), checked to start, so the machine can be reinstalled if anything goes wrong | Yes |
| C4 | Charger plugged in for the whole install | Yes |
| C5 | Decide on disk encryption (password at every start; protects files if the laptop is lost) | Decide |

## D. After installing (owner)

| # | Test | Pass when |
|---|---|---|
| D1 | Starts from internal storage without the USB stick | Login screen appears |
| D2 | Login with the password chosen in the installer | Desktop appears |
| D3 | Wi-Fi, sound, microphone, keys, touchpad, rotation | As in B |
| D4 | Software → Updates | Opens and checks without errors |
| D4a | Kestrel channel (D-27) | `kestrel-core` installed and current (`apt policy kestrel-core` shows the kestrel-updates source); update VM test passed before each publish |
| D5 | Startup time | `systemd-analyze` result recorded (target ≤ 30 s, D-22) |
| D6 | Sleep and battery over a day of normal use | No crashes; note battery hours |

## Results

| Release | A (automated) | B (live USB) | C | D | Decision |
|---|---|---|---|---|---|
| 0.1.4 | partial (A11–A12 did not exist) | B1–B3, B7, B9 pass; B4–B6 failed → fixed in 0.1.7 | — | — | Not for install |
| 0.1.8 (both builds) | A11 failed: installer rejected every password; copy step failed | — | — | — | **Do not use** |
| 0.1.9-pre-dbef8e2, -e9fc14f | A11 failed: bootloader step, then package step | — | — | — | **Do not use** |
| **0.1.9-pre-588e8ba** | **All pass** (A11 plain 18/18, encrypted 20/20) | Owner to do | Owner to do | — | **Release candidate**: install after section B passes |
