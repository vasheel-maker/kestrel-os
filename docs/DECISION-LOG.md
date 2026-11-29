# Research and engineering decision log

Each decision records the evidence, its classification, alternatives and what would reverse it.
Classification key: **Official** (vendor/project docs), **Verified** (independently confirmed),
**Community** (forum/bug-tracker reports), **Assessment** (engineering judgement, untested),
**Unverified** (assumption awaiting the hardware report).

Last updated: 2026-11-28 (session 2: hardware report received; D-01, D-02, D-03, D-09 revised; D-21, D-22 added).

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
| S13 | deviwiki / Intel ark | Intel 7260: iwlwifi driver, needs `iwlwifi-7260-*.ucode` (superseded: the machine has a 7265) |
| S14 | **Owner's hardware report**, 2026-11-28 (`hw-diagnose.sh` 1.1.0, root) and Ubuntu 7.0.14 kernel config | Primary evidence for every hardware fact in `HARDWARE-PROFILE.md` |
| S15 | Replacement-part listings (Newegg, gotlaptopparts) | "Acer Chromebook R11 CB5-132T **N15Q8**" |
| S16 | qa.debian.org madison, trixie + trixie-backports | trixie: linux 6.12.117, firmware-sof-signed 2025.01, alsa-ucm-conf 1.2.14, firmware-iwlwifi 20250410. Backports: linux 7.3.4, alsa-ucm-conf 1.2.16.1, firmware-iwlwifi 20260916 |

Attempted but blocked in session 2: sources.debian.org (file list of firmware-sof 2025.01) and
salsa.debian.org (Debian kernel x86 config). Both refused automated access. Their questions are now
enforced at build time instead (`REQUIRED_FIRMWARE_GLOBS`, `REQUIRED_KERNEL_CONFIG`).

Not yet consulted in depth (planned once the hardware report arrives): chrultrabook per-device Linux notes for
BANJO (the page's table did not render for automated reading), WeirdTreeThing `chromebook-linux-audio`
source for BYT, Debian kernel config for `SND_SST_ATOM_HIFI2_PLATFORM` / `SND_SOC_SOF_BAYTRAIL`.

## Decisions

**D-01 (revised, session 2) Foundation: Debian 13, stock kernel by default; backports kernel as a one-flag
alternative.** The report shows everything working on Ubuntu 26.04 with kernel 7.0. Debian 13 ships 6.12 LTS
(security-team supported) and offers 7.3 in backports (newer and closer to the proven 7.0, but security
support is best-effort). The decisive question is whether audio works on 6.12 with the same SOF firmware and
topology. The configuration could not be read in advance, so the build fails unless every driver the Ubuntu
install uses is present (`REQUIRED_KERNEL_CONFIG`). If 6.12 fails the live-USB audio test,
`KESTREL_KERNEL=backports` switches kernels without other changes. ALSA UCM profiles come from Debian 13's
stock alsa-ucm-conf 1.2.14. *Session 3 correction:* session 2 pinned the backports version (1.2.16.1),
calling it "data-only and low-risk". The first CI build showed that was wrong: it requires the backports ALSA
library (libasound2t64 ≥ 1.2.15), so it is not data-only. The pin was removed. The `chtmax98090` profile has
been in alsa-ucm-conf for years, well before 1.2.14; audio behaviour is to be confirmed by the live-USB test.
**Ubuntu 26.04 LTS as the base** was reconsidered and remains the strongest compatibility fallback: it is the
exact working stack, with Calamares already used by Lubuntu. It is not chosen as the default because (a)
Firefox on Ubuntu is snap-only, which needs a third-party APT repository to avoid; (b) Ubuntu's own image
tooling (livecd-rootfs) is not designed for third-party reproducible builds; (c) the brief prefers Debian
Stable unless an alternative is *demonstrably* better, and that is not yet demonstrated for Debian 13 either
way. **Reverse if:** neither Debian kernel gives working internal audio in live testing.

*Superseded session 1 text:* **D-01 Foundation: Debian 13 "trixie", amd64.** *Official (S10).* Five-year life cycle, signed repositories,
current point release 13.7. **Alternative:** Ubuntu 24.04 base, which is closest to the working Lubuntu
install. **Reverse if:** the hardware report shows audio or Wi-Fi working on Lubuntu only because of an
Ubuntu-specific kernel option or patch that Debian lacks. Fallback in that case is Debian's backports kernel
or an Ubuntu LTS base.

**D-02 (corrected, session 2) Target identity: Acer Chromebook R11 CB5-132T, board CYAN, Braswell
Celeron N3060.** *Verified (S14, S15).* Session 1's identification below was **wrong** and is kept only as
a record. Every Bay Trail-specific choice it led to has been replaced.

*Superseded:* **D-02 Target identity: N15Q8 is probably the CB3-531 (BANJO, Bay Trail).** *Unverified.* The CB3-531 → Banjo
mapping is official (S1). The link between N15Q8 and CB3-531 is my inference from Acer's regulatory model
numbering; I found no source confirming it. The diagnostic script settles it from DMI data.

**D-03 (confirmed, session 2):** MrChromebox **UEFI Full ROM 2606.1** (July 2026), booting in UEFI mode.
No firmware change is needed or planned. The ISO's legacy-BIOS loader is kept only so VM tests can run in
both modes.

*Session 1 text:* **D-03 Firmware: no changes; boot both BIOS and UEFI.** *Official (S2) + Community (S4).* Lubuntu already boots,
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

**D-09 (revised, session 2) Audio: reproduce the Ubuntu stack exactly.** SOF driver on the Braswell DSP;
firmware `sof-cht.ri` (SOF v2.2.0, an older platform frozen at that release); topology
`sof-cht-max98090.tplg`; machine driver `cht-bsw-max98090_ti`; codec MAX98090 with its built-in speaker
amplifier; TS3A227E headset switch; UCM `chtmax98090`; PipeWire + WirePlumber. Ubuntu needs **no custom
audio configuration, scripts or module options**: the report found none. The SST driver and its firmware
are not used and were removed. **Safety:** the speaker amplifier is internal to the MAX98090 codec, so there
is no separate smart amplifier that needs protection firmware. UCM sets levels; physical tests still start at
low volume. **Open:** speaker output is not yet confirmed on the Ubuntu install itself.

*Session 1 text:* **D-09 Audio: PipeWire + WirePlumber + ALSA UCM; reproduce Lubuntu's working setup.** *Community (S6–S9).*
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

**D-09a (session 3, from CI evidence) Audio route on Debian: SST, not SOF.** The CI verify hook printed
Debian's kernel configuration: in both 6.12.118 (stock) and 7.3.4 (backports), `SND_SST_ATOM_HIFI2_PLATFORM_ACPI=m`
and `SND_SOC_INTEL_CHT_BSW_MAX98090_TI_MACH=m` are built, but `SND_SOC_SOF_ACPI` is not set and
`SND_SOC_SOF_BAYTRAIL` is absent. The SOF route the Ubuntu install uses is therefore **not available in any
Debian kernel**, and a backports kernel does not change that. **Options:** (A) Debian's SST route: same
machine driver, codec and UCM profile, plus SST firmware `fw_sst_22a8.bin`. It is unproven on this unit.
(B) Ubuntu 26.04 base: the proven SOF route. (C) A custom Debian kernel with SOF enabled: rejected under
D-05 (a kernel maintenance burden on the owner). **Chosen:** A, because it costs one package change and
yields a non-destructive live USB that settles the question on the real machine. **Reverse if:** internal
speakers or microphone fail in the live session. Then switch to B.

**D-21 (revised, session 3) Tablet use is mandatory: owner requirement.** Xfce has no tablet support of its
own, so Kestrel adds four small pieces, all from Debian main except two short project scripts:
1. **Automatic rotation:** `iio-sensor-proxy` 3.7 reads the ChromeOS EC accelerometers. `kestrel-autorotate`
   (about 100 lines of shell, unit-tested with a recorded sensor transcript) rotates the built-in display with
   xrandr and re-aligns the touchscreen.
2. **Touchpad off when rotated:** the touchpad is disabled in tent/portrait/upside-down positions and
   re-enabled when upright. The keyboard is left alone. On ChromeOS convertibles the embedded controller
   usually disables the keyboard when folded; that is to be confirmed physically.
3. **On-screen keyboard:** Onboard 1.4.1, toggled from a top-bar button. It is also available at the login
   screen (accessibility menu) and configured on the unlock dialog, so the machine can be unlocked while folded.
4. **Rotation lock:** a top-bar button, as on phones and tablets.

**Known limits:** in landscape tablet position the screen is "upright", so the touchpad stays on. A true
tablet-mode signal would need the hinge angle from both accelerometers; that is a later improvement if
needed. Long-press for right-click is not provided by Xfce/GTK on X11. The unlock-dialog keyboard property
names are not verified yet. **Alternative considered:** GNOME, which has native rotation and an on-screen
keyboard, but costs several hundred MB more RAM at idle and breaks the brief's lightweight Xfce direction.
It remains the fallback if the Xfce approach proves inadequate in physical testing.

**D-22 (new) Revised resource targets.** *From S14.* With 4 GB RAM and 29 GB eMMC, the brief's 2 GB/16 GB
targets become stretch goals rather than limits. Targets kept: idle RAM ≤ 450 MB, installed size ≤ 6 GB, boot
≤ 30 s. **Baseline to beat (measured on the current Ubuntu/Lubuntu install):** 33.1 s to graphical target
(27.2 s in userspace, including cloud-init, snapd and ModemManager, none of which a laptop needs).

**D-23 (new) Owner's application choices.** *From S15.* The owner asked for VLC as the video player, Google
Chrome instead of Firefox, and Zoom. *Facts.* VLC is in Debian main, so it ships on the ISO and replaces Celluloid;
it is the default for common video and audio types (/etc/xdg/mimeapps.list). Chrome and Zoom are proprietary;
their terms grant use, not redistribution, so distributions do not put them on install media without an agreement
(assessment, medium confidence; not legal advice). *Decision.* Neither is on the ISO. Dock and menu entries run
kestrel-app, which on first use asks (showing the vendor's terms), checks connectivity, and calls the root helper
kestrel-install-app via pkexec (sudo -n in the live session). The helper accepts only `chrome` or `zoom` and takes no
URLs. Chrome: Google's documented .deb from dl.google.com over HTTPS; the package adds Google's signed apt
repository, so updates arrive through unattended-upgrades (origin added). Zoom: Flathub `us.zoom.Zoom`, chosen over
Zoom's .deb because the .deb has no update channel; the Flathub wrapper is community-maintained and unverified, and
has had reported login and file-upload issues; fallback is Zoom's .deb or the web client in Chrome. Until Chrome is
installed, kestrel-browser is the x-www-browser so links still lead somewhere useful. *Consequences.* No browser works
offline before Chrome is installed (a browser is of little use offline). Zoom is below its own recommended spec on
the N3060 (Zoom lists a dual-core 2 GHz minimum); expect high CPU use, keep video off when possible. Firefox can be
reinstalled from Software at any time.

**D-24 (new) Kestrel USB Creator.** *From S15.* The owner asked for an app on Kestrel to make bootable USB sticks
"just as for this one". *Options.* GNOME Disks (already shipped) can restore an image to a stick, but it lists every
disk, including the internal eMMC, and gives no guidance; Impression/Popsicle are Flathub-only (online, large
runtime); balenaEtcher is a large Electron AppImage. *Decision.* A small Kestrel tool: zenity front end
(kestrel-usb-creator) and a root helper (kestrel-usb-write) that enforces every rule itself: target must be a
whole /dev/sdX disk attached by USB or marked removable, writable, non-empty, not holding /, /boot, /boot/efi, the
live medium or swap (checked through partitions, LUKS and LVM), and at least as large as the image. The front end
offers only such sticks, downloads the latest Kestrel release and verifies its published SHA-256 (or verifies a
local .iso against a .sha256/SHA256SUMS/CHECKSUMS.txt beside it, else warns), shows the device name, size and
model, and requires "Erase and write" plus typing ERASE. After writing, the stick is read back and compared
byte-for-byte. Device-supplied names are never evaluated and are escaped for display. 29 safety tests (with a
mutation check) and 15 flow tests. *Limits.* Linux hybrid images only; Windows installers need another tool (the
app says so). GNOME Disks remains for other cases.

**D-25 (new) Installer branding and defaults.** *From S15 QA.* The installer test showed Debian names and logo on
every page, New York as the default time zone (no network for location lookup) and a UK keyboard guessed from the
British English locale, while the Chromebook keyboard is US. *Decision.* A Kestrel Calamares branding component
(original artwork rendered by tools/render-branding.py), time zone Indian/Mauritius with location lookup off,
keyboard guessing off so the live session's US layout carries over, launcher renamed "Install Kestrel OS" and pinned
first in the live session's dock (desktop icons are off). The EFI directory and firmware entry stay "debian"
(efiBootloaderId) so Debian's GRUB tooling keeps working; the EFI fallback loader stays enabled so the system still
starts if the firmware loses its boot entry (tested in the VM with blank NVRAM). Calamares' installer logic is
unchanged.

**D-26 (new) Launch animation.** *From S15.* The owner found no feedback after clicking a dock app ("did it
work, should I click again?"). Xfce's docklike dock sends no startup notification, so the busy pointer never
appears (known upstream issue). The owner asked for a light, tasteful animation that does not burden the system.
*Options.* (A) a small animated pill; (B) replace the dock with Plank (bounce), whose upstream is unmaintained and
would need tablet/touch retesting. *Decision: A* (owner's choice). Dock apps launch through `kestrel-launch`, which
starts the app first (`gio launch`) and then a short-lived GTK helper: if no window has appeared after 0.6 s, a
rounded "Opening <app>" pill with a spinner fades in above the dock and fades out when the app's first window
opens (Wnck event, no polling), or after 30 s. It also sends the standard startup-notification so xfwm4 shows its
busy pointer. Nothing runs between launches. Desktop-file copies in /usr/local/share/applications keep the same
names, so dock grouping and menu entries are unchanged. Installed systems get it from
`tools/add-launch-animation.sh`, generated from the same files as the ISO (CI checks they match).
*Cost.* One extra package (gir1.2-wnck-3.0); a Python/GTK process for the seconds an app takes to open.


**D-27 (new) Kestrel update channel.** *From S15.* The owner asked for a graphical way to receive updates,
including Kestrel's own changes, without Terminal commands. Debian, Chrome and Flatpak updates were already
automatic and shown in the Software app. Kestrel's own fixes needed a reinstall (M2). *Options.* (1) A signed
Kestrel apt channel, so Kestrel changes arrive as normal package updates; (2) a Kestrel "updater" app that
downloads and runs scripts from the repository. *Decision: 1* (owner's choice). Option 2 would run unsigned
remote scripts as root, which the brief forbids. Kestrel's files ship as the `kestrel-core` package in a flat
apt repository stored in the `kestrel-updates` GitHub release. The repository is signed with a key the owner
generates on the laptop and stores only as a GitHub Actions secret. apt checks it with a `Signed-By` keyring
limited to that source. unattended-upgrades installs it daily (origin "Kestrel OS", label "Kestrel"), and the
Software app lists it.
*Findings while building.* Automatic updates only upgrade installed packages, and machines installed from the
ISO have Kestrel's files but not the package. A one-time timer therefore installs `kestrel-core` and then
switches itself off. Publishing is manual (workflow_dispatch) and done after the update VM test, so a push to
the repository never reaches installed machines untested.
*Cost.* The owner's GitHub account becomes a root-level trust anchor for Kestrel machines (two-factor sign-in
recommended in docs/UPDATES.md). There is a one-time owner setup of about 10 minutes.

**D-28 (new) Boot splash and Mauritius-kestrel wallpapers.** *From S16.* The owner asked for a startup image and
a desktop image based on the Mauritius kestrel, "nice to see" but without making the system heavier or slower.
Until now the boot showed a black screen (no Plymouth installed, although `splash` was on the live kernel line).
*Options for the splash.* (1) Plymouth `two-step` theme: needs `plymouth-themes`, which pulls `plymouth-label`
(Pango, Cairo and fonts into the initramfs); (2) Plymouth `script` theme: the plugin is in the base `plymouth`
package; (3) no splash. *Decision: 2.* Five small PNGs (about 12 KB), no text rendering, and an animation that
only fades three 10-pixel dots. The password field for encrypted disks is drawn with images (lock, field,
one dot per character); Esc shows Plymouth's text view with the prompt wording. The theme is selected by hook
0150, not by shipping `/etc/plymouth/plymouthd.conf`, because that file belongs to the plymouth package and
kestrel-core would conflict with it. `splash` is appended (not substituted) to the installed system's kernel
line, so the installer's resume and encryption options stay.
*Wallpapers.* Iterated with the owner in three rounds. (1) Moka range with a kestrel soaring, seen from below:
the owner found the bird looked like a kite. (2) Kestrel perched side-on: recognisable but "not nice". (3) Final,
from the owner's reference image: a Mauritius kestrel (*Falco punctatus*) in flight, side-on, wings built from
sweeping orange-to-cream feather blades; Le Morne Brabant (steep basalt face, tilted summit) lit by a sunset glow
and reflected in the lagoon; teal and orange ribbons across the foreground. The reference set the style only;
all geometry is original and drawn in code. Dusk (default) and morning versions. The wings were then reduced by about a
quarter at the owner's request, which also brings them closer to the species' short wings.
The startup screen uses the same flying bird on the wallpaper's night blue.
The desktop loads 1366x768 JPEGs
(about 100 KB each, decoded in milliseconds) instead of SVG, which librsvg would otherwise render at every login;
a one-level dither prevents banding on the panel. The SVGs stay under the old file names so existing desktops
that point at them show the new artwork after a kestrel-core update. Sources and exporters: `artwork/`.
*Cost.* About 0.8 MB installed for plymouth; a small, unmeasured addition to boot time and to the initramfs.
To be measured on the Chromebook against the previous build (boot to login screen, `systemd-analyze`).
