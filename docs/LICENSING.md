# Licensing, source code and trademarks

Not legal advice. This records what the image contains and what distributing it requires.

## What is in a Kestrel OS image

| Part | Licence | Notes |
|---|---|---|
| Kestrel scripts, hooks, configuration, tests | MIT (`LICENSE`) | This repository |
| Kestrel artwork (logo, wallpapers, installer images) | CC0 1.0 | Original; installer images rendered by `tools/render-branding.py` |
| Installer slideshow (`show.qml`) | GPL-3.0-or-later | Derived from the Calamares/Debian example |
| Debian packages (about 1,200; 1,184 in 0.1.8) | Each package's own licence (GPL, LGPL, MIT, BSD, MPL, …) | Listed with versions in each release's `.manifest`; texts in `/usr/share/doc/*/copyright` in the image |
| Firmware (Intel Wi-Fi, Bluetooth, audio; Realtek) | Non-free but redistributable | From Debian's `non-free-firmware` area |
| Google Chrome, Zoom | Vendor terms | **Not included.** Downloaded by the user from Google/Flathub on first use (D-23) |
| Fonts (Inter, Liberation, Carlito, Caladea) | SIL OFL 1.1 | |

## Source code for the GPL-licensed packages

Anyone who distributes the ISO must make the corresponding source available for the GPL- and LGPL-licensed
packages in it.

- **Personal or non-commercial use (current situation).** Debian publishes the exact source of every package
  version. Each release's `.manifest` lists name and version, so the sources can be retrieved from
  `deb.debian.org` or, permanently, from `snapshot.debian.org`.
- **Commercial distribution.** Pointing to Debian is not enough. GPLv2 section 3(c), the "pass on the offer"
  option, is limited to non-commercial distribution. The distributor must ship the source alongside the image,
  or give a written offer valid for three years. live-build can produce a matching source archive
  (`lb config --source true`). **This is not set up yet.** It is a release blocker for commercial
  distribution only (RELEASE-STANDARDS.md, item L2).

## Trademarks

- "Debian" is a trademark of Software in the Public Interest, Inc. Kestrel states that it is *based on Debian*.
  It does not use the Debian logo in its own branding, and it renamed the installer, which ships with Debian
  branding.
- "Chromebook", "Acer", "Google Chrome" and "Zoom" are trademarks of their owners. They are used only to
  identify the hardware and the apps the user may choose to install.
- "Kestrel OS" has not been checked for existing trademarks. **Do this before any commercial use**
  (RELEASE-STANDARDS.md, item L3).
