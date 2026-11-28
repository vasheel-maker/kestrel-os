# Research and engineering decision log

Each decision records the evidence, its classification, alternatives and what would reverse it.
Classification key: **Official** (vendor/project docs), **Verified** (independently confirmed),
**Community** (forum/bug-tracker reports), **Assessment** (engineering judgement, untested),
**Unverified** (assumption awaiting the hardware report).

Last updated: 2026-11-28 (session 1).

## Sources consulted (session 1)

| # | Source | Used for |
|---|---|---|
| S1 | chromium.org, *Developer Information for ChromeOS Devices* | CB3-531 = board **Banjo**, base board Rambi, Bay Trail, x86_64 |
| S2 | docs.mrchromebox.tech, *Supported Devices* | BANJO listed, marked **EOL**, write-protect by screw |
| S3 | docs.mrchromebox.tech, *FAQ* / *Known issues* | MrChromebox covers firmware only; OS support is chrultrabook's remit |
| S4 | GalliumOS wiki, *Firmware* | Bay Trail factory firmware has no legacy boot support |
| S5 | chrultrabook forum, *Baytrail audio script* (thread 5797) | Bay Trail audio script failures reported; RW_LEGACY pointless on EOL devices |
| S6 | Launchpad bug #1833116 | Bay Trail Chromebook (chtmax98090) audio shows "Dummy Output" out of the box; worked after manual UCM copy |
| S7 | Arch bug FS#71623 | chtmax98090 audio worked on 5.10 LTS, broke on 5.13 (regression history) |
| S8 | kernel.org bugzilla #151521, LKML Aug 2016 thread (Bossart/Brown) | Machine driver history for BYT/CHT + MAX98090 |
| S9 | SOF project docs, *Overview of Intel hardware platforms* | On BYT/CHT/BSW the BIOS selects DSP vs HDA; HDMI audio is a separate card |
| S10 | debian.org release info + 13.3–13.7 point-release notes | Debian 13 supported to 2028-08-09, LTS to 2030-06-30; 13.7 kernel ABI 6.12.107+deb13 |
| S11 | qa.debian.org *madison* | Every package in `config/package-lists/` confirmed present in trixie (incl. live-build 1:20250505+deb13u1, Xfce 4.20, GNOME Software 48.3) |
| S12 | notebookcheck.net, CB3-531 spec page | Celeron N2830, 1366×768 15.6" panel |
| S13 | deviwiki / Intel ark | Intel 7260: iwlwifi driver, needs `iwlwifi-7260-*.ucode` |

Not yet consulted in depth (planned once the hardware report arrives): chrultrabook per-device Linux notes for
BANJO (the page's table did not render for automated reading), WeirdTreeThing `chromebook-linux-audio`
source for BYT, Debian kernel config for `SND_SST_ATOM_HIFI2_PLATFORM` / `SND_SOC_SOF_BAYTRAIL`.

## Decisions

**D-01 Foundation: Debian 13 "trixie", amd64.** *Official (S10).* Five-year life cycle, signed repositories,
current point release 13.7. **Alternative:** Ubuntu 24.04 base, which is closest to the working Lubuntu
install. **Reverse if:** the hardware report shows audio or Wi-Fi working on Lubuntu only because of an
Ubuntu-specific kernel option or patch that Debian lacks. Fallback in that case is Debian's backports kernel
or an Ubuntu LTS base.

**D-02 Target identity: N15Q8 is probably the CB3-531 (BANJO, Bay Trail).** *Unverified.* The CB3-531 → Banjo
mapping is official (S1). The link between N15Q8 and CB3-531 is my inference from Acer's regulatory model
numbering; I found no source confirming it. The diagnostic script settles it from DMI data.

**D-03 Firmware: no changes; boot both BIOS and UEFI.** *Official (S2) + Community (S4).* Lubuntu already boots,
and S4 says Bay Trail factory firmware cannot boot other OSes. So MrChromebox firmware (RW_LEGACY or UEFI
Full ROM) is very likely already installed. That is an inference; the report will confirm it. BANJO is EOL at
MrChromebox, so no further firmware fixes should be expected. The ISO includes isolinux (BIOS) and GRUB EFI
so it boots under either firmware type without flashing anything.

**D-04 Build framework: Debian live-build 1:20250505+deb13u1.** *Official (S11).* This is the tool Debian
uses for its own live images, and builds are scripted. **Alternatives:** mmdebstrap plus custom ISO assembly
(more control, more code to maintain); Cubic (GUI remastering, not reproducible).

**D-05 Kernel: Debian's maintained `linux-image-amd64`; no custom kernel.** *Assessment.* Unused modules cost
disk space, not RAM. A custom kernel would make this project responsible for kernel security updates.
**Reverse if:** a benchmark shows a measurable boot or RAM gain that outweighs that burden. None is expected.

**D-06 Installer: Calamares with `calamares-settings-debian` 13.0.13.** *Official (S11).* Debian's live images
use the same combination. The Debian Installer has no live-desktop integration.

**D-07 `--apt-recommends false` with explicit package lists.** *Assessment.* Implements "start minimal, add only
what is needed". **Risk:** a missing "recommended" package breaks a feature quietly. **Mitigation:**
`0900-verify.hook.chroot`, `tests/iso-check.sh`, then VM and physical tests. The first real build is itself
a test of this decision.

**D-08 Desktop: Xfce 4.20, assembled from components (no metapackage).** *Assessment.* The brief prefers Xfce.
Its panel can provide both the top bar and the dock without a separate dock process. LXQt remains the
alternative. No RAM comparison has been measured here, and I am not citing third-party figures as if they
applied to this machine.

**D-09 Audio: PipeWire + WirePlumber + ALSA UCM; reproduce Lubuntu's working setup.** *Community (S6–S9).*
This is the highest-risk requirement. Bay Trail Chromebook audio (MAX98090 codec on the SST DSP) has a record
of failing out of the box (S6) and of kernel regressions (S7). **Plan:** compare the Lubuntu report (modules,
UCM files, any custom scripts, kernel config) with Debian 13 and add only the missing pieces, with each
documented. **Safety:** I found no evidence of a separate smart amplifier on Bay Trail Chromebooks that would
need speaker-protection firmware, as some later models do. This is to be confirmed from the report. Physical
tests start at low volume either way.

**D-10 Networking: NetworkManager + nm-applet; Bluetooth: BlueZ + Blueman.** *Official.* These are Debian
defaults with graphical control, WPA2/WPA3 (hardware permitting), keyring-backed credentials and airplane
mode. `wireless-regdb` is included so regulatory channels are correct.

**D-11 Look and feel.** *Assessment.* Arc GTK and xfwm4 themes (light and dark variants), elementary-xfce
icons and the Inter font: all from Debian main under free licences. Window buttons on the left (`CHM|`),
titles centred. The dock is `xfce4-docklike-plugin` inside a bottom panel set to hide intelligently.
Compositing is on with no transparency or blur. Branding (name, logo, wallpapers) is original, CC0, with no
Apple assets.

**D-12 Default applications.** *Assessment.* Firefox ESR; LibreOffice Writer and Calc, chosen for DOCX/XLSX
fidelity, tracked changes and comments; metric-compatible fonts (Liberation 2, Carlito, Caladea) so
Word/Excel layouts keep their line breaks; Atril, Mousepad, Ristretto, Xarchiver, Galculator, Celluloid,
GNOME Disks, Déjà Dup. AbiWord and Gnumeric were rejected because their DOCX comment and tracked-change
support is weaker. That is an assessment; sample-document tests are planned.

**D-13 Software centre: GNOME Software 48 with the Flatpak plugin.** *Assessment.* It is maintained, puts
Debian (via PackageKit) and Flathub in one window, labels each app's source, and opens local .deb files.
Its background autostart is disabled to save RAM; security updates come from unattended-upgrades.
**Reverse if:** its memory use while open makes the 2 GB machine swap heavily. Fallback: Synaptic plus a
Flatpak front-end.

**D-14 Printing: CUPS (socket-activated), ipp-usb, system-config-printer.** *Assessment.* USB and driverless
printing work. Automatic *network* printer discovery (avahi-daemon, cups-browsed) is deliberately left off
because both listen on the network. **Open decision for the owner** (see README).

**D-15 Memory: zram swap, zstd, half of RAM.** *Assessment, provisional.* This is a common default on
low-RAM distributions, but it will be benchmarked against no swap and a swap file before it stays. No other
VM tuning is applied without measurement.

**D-16 Security baseline.** *Official components.* ufw enabled (deny incoming); unattended-upgrades for
security updates; AppArmor (Debian default); no SSH server; no third-party APT repositories; no GalliumOS
components. Per-machine identities (machine-id, snakeoil TLS key, SSH host keys) are stripped from the image
and checked by the verify hook. Flathub is added from its official `.flatpakrepo` over HTTPS.

**D-17 Snap: on demand only.** `sudo apt install snapd`. The verify hook confirms the kernel support it needs
(SquashFS, AppArmor, user namespaces).

**D-18 AppImage: FUSE 2 and 3 runtimes included.** Launcher-integration helper **not yet implemented**.

**D-19 Reproducibility: inputs recorded, optional snapshot pinning.** `SOURCE_DATE_EPOCH` comes from the git
commit. `SNAPSHOT=` pins every package to snapshot.debian.org. The container image digest and tool versions
go into `out/build-info.txt`. No bit-for-bit reproducibility is claimed.

**D-20 Name: "Kestrel OS" (provisional).** Not checked for trademark conflicts. Do that before any public
distribution.
