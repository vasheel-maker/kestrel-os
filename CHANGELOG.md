# Changelog

## Unreleased
- Boot splash and new wallpapers (D-28): a Mauritius kestrel in flight on the start-up screen, with three pulsing dots, and desktop pictures of the kestrel over the lagoon at Le Morne at dusk (default) and in the morning. Built to stay light: base Plymouth only, small JPEG wallpapers.
- Kestrel update channel (D-27): Kestrel's own improvements now arrive as a signed update ("kestrel-core") in Software → Updates and install automatically every day, like Debian's updates. One-time owner setup: docs/UPDATES.md.
- Launch animation: a small "Opening <app>" pill with a spinner above the dock while an app starts, plus the busy pointer (D-26). Installed systems: `sudo bash tools/add-launch-animation.sh`.
- Installed system starts straight to the login screen (no boot-menu wait; hold Esc to show it).
- Touchpad: right-click is a two-finger tap or two-finger press (ChromeOS style), documented.

## 0.1.9-pre (2026-11-29) — release candidate: v0.1.9-pre-588e8ba
- **Installer fixed** (found by the new end-to-end installer test; no earlier build can install):
  every password was rejected (DEF-025); the copy step failed for lack of unsquashfs (DEF-028);
  encrypted installs could not have started (DEF-028); the bootloader step failed offline (DEF-032);
  the package step failed and skipped the rest (DEF-034). Earlier 0.1.9 builds (dbef8e2, e9fc14f) are affected.
- Login screen lists the user.
- Installer: Kestrel branding, Mauritius time zone, US keyboard kept, no 8 GB swap partition, own
  icon first in the live dock; screen stays on during the live session (D-25).
- USB Creator downloads the newest release reliably (DEF-030). Release file stamped (DEF-027).
- QA: installer end-to-end VM tests (plain and encrypted), installed-disk inspection with its own
  tests, release checklist, security review, install guide.

## 0.1.8-pre (2026-11-29) — superseded, do not install
- VLC is the video and audio player (replaces Celluloid).
- Google Chrome replaces Firefox, and Zoom is in the dock: both install with one click on first use, from
  Google and Flathub respectively (their licences don't allow including them on the ISO). D-23.
- USB Creator: makes a bootable USB stick from the latest Kestrel release (download checked) or any Linux .iso,
  offers only USB sticks, asks twice, and checks the copy afterwards. D-24.
- Updates: GNOME Software can now show and install system updates (PackageKit); Flatpak apps update daily;
  Debian's trixie-updates and Chrome updates install automatically. DEF-023.

## 0.1.7-pre (2026-11-28)
- Internal microphone chosen by default (jack-detection fallback in the audio profile). DEF-022.
- Includes 0.1.5/0.1.6: touchpad back after tablet mode (DEF-020); volume, brightness and mute keys (DEF-021).

## 0.1.2-pre (2026-11-28), session 3. Not built.
- Tablet use made mandatory (owner requirement): automatic rotation with touch alignment and touchpad
  disabling (kestrel-autorotate + iio-sensor-proxy), Onboard on-screen keyboard (top bar, login, unlock),
  rotation lock button. Rotation logic unit-tested (tests/test_autorotate.sh).

## 0.1.1-pre (2026-11-28), session 2. Not built.
- Hardware report received: target corrected to Acer R11 CB5-132T (CYAN, Braswell N3060, 4 GB, 29 GB eMMC, touchscreen convertible).
- Audio path switched from SST to SOF (sof-cht.ri + sof-cht-max98090.tplg), matching the working Ubuntu install.
- Wi-Fi/BT firmware requirements set to Intel 7265D / ibt-hw-37.8. Kernel options required by the hardware now enforced at build time.
- alsa-ucm-conf from trixie-backports; optional backports kernel (KESTREL_KERNEL=backports).
- VM test: 4 GiB RAM, Westmere CPU model (AES-NI, no AVX), like the N3060.
- hw-diagnose 1.1.0: asks for the password itself and keeps the window open.

## 0.1.0-pre (2026-11-28), session 1. Not built.
- Read-only hardware diagnostic with sanitiser and tests.
- Debian 13 live-build reference configuration (Xfce 4.20, PipeWire, NetworkManager, BlueZ, Calamares, Flatpak/Flathub).
- macOS-inspired desktop defaults: top bar, bottom dock, left window controls, Arc light theme, original branding.
- Build-time verification hook, ISO structural check, VM boot test, lint, CI workflow.
- Decision log, hardware profile (provisional), traceability matrix, risk and defect registers.
