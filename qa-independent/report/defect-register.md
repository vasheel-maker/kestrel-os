# Defect register

ISO under test: `kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356)`. Evidence paths are relative to `runs/` on the `qa-evidence` branch.
Severity: P0 critical, P1 major, P2 moderate, P3 minor, P4 enhancement (audit brief §26). *Suspected* causes are not established; *confirmed* causes are.

| ID | Sev. | Component | Summary |
|---|---|---|---|
| [QA-001](#qa-001) | P0 | Installer (Calamares bootloader step) / ISO package pool | BIOS installation erases the disk, then fails: grub-pc missing from the ISO package pool |
| [QA-002](#qa-002) | P2 | Services / privacy (avahi-daemon) | avahi-daemon runs and announces the computer on the network, contrary to decision D-14 |
| [QA-004](#qa-004) | P2 | GNOME Software window | Software window taller than a 1366x768 screen (title bar off-screen) |
| [QA-006](#qa-006) | P2 | Fonts / internationalisation | No fonts for Devanagari, Tamil, Urdu, Chinese/Japanese; installer languages render as boxes |
| [QA-014](#qa-014) | P2 | Release artefacts | Release ISO not signed (checksums only) |
| [QA-020](#qa-020) | P2 | Kestrel update channel (D-27) vs published ISO and docs | Update guide describes automatic Kestrel updates that the published ISO does not have |
| [QA-005](#qa-005) | P3 | Launch animation (kestrel-launch, D-26) | Launch-animation pill lingers after Software has opened |
| [QA-007](#qa-007) | P3 | Window manager (xfwm4) configuration | xfwm4 uses about 90 MB more memory than in stock Debian Xfce |
| [QA-008](#qa-008) | P3 | Installer partitioning | No guided dual-boot (Install alongside / Replace) with existing partitions |
| [QA-009](#qa-009) | P3 | Desktop menu / defaults | 'Mail Reader' in Favourites is a dead end (no mail program) |
| [QA-010](#qa-010) | P3 | Default applications (/etc/xdg/mimeapps.list) | Text files open in LibreOffice Writer instead of Mousepad |
| [QA-011](#qa-011) | P3 | GNOME Software / AppStream metadata | Software shows a vague error and an empty catalogue when offline |
| [QA-012](#qa-012) | P3 | Installer | Power loss late in installation leaves a half-finished system that boots silently |
| [QA-013](#qa-013) | P3 | Installer password policy | Installer accepts any non-empty password (inferred from configuration) |
| [QA-015](#qa-015) | P3 | README, LIVE-USB-GUIDE, INSTALL-GUIDE, HARDWARE-PROFILE | README, live-USB guide, install guide and hardware profile outdated |
| [QA-016](#qa-016) | P3 | Installer (Calamares/Qt) | Alt+N types an 'n' into the focused field when Next is disabled |
| [QA-017](#qa-017) | P3 | Package selection | No screen reader and no high-contrast theme |
| [QA-026](#qa-026) | P3 | Polkit authentication agent / window focus | Password dialog for installing an app opens without keyboard focus |
| [QA-003](#qa-003) | P4 | Desktop menu | Duplicate and overlapping menu entries |
| [QA-018](#qa-018) | P4 | Installer branding | Installer welcome names 'Calamares', translation incomplete; misleading no-disk message |
| [QA-019](#qa-019) | P4 | Package selection | zip command not installed |
| [QA-021](#qa-021) | P4 | ntfs-3g | ntfs-3g is SUID root (Debian default; optional hardening) |
| [QA-022](#qa-022) | P4 | Rotation lock toggle | Rotation lock toggle gives no visible feedback |
| [QA-023](#qa-023) | P4 | obexd (Bluetooth file transfer) | obexd logs two errors every boot |
| [QA-024](#qa-024) | P4 | VLC | VLC shows its privacy dialog on first launch |
| [QA-025](#qa-025) | P4 | ISO contents | Dangling links left in the image (snakeoil certificate, AppStream catalogue) |

## QA-001

**BIOS installation erases the disk, then fails: grub-pc missing from the ISO package pool**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | BIOS installation erases the disk, then fails: grub-pc missing from the ISO package pool |
| Severity | P0 |
| Scope | Legacy-BIOS computers only. The target Chromebook (UEFI) is not affected. |
| Component | Installer (Calamares bootloader step) / ISO package pool |
| Test environment | QEMU/KVM, SeaBIOS, 4 GB, 29 GB disk, 1366x768 |
| Preconditions | Start the ISO in BIOS (legacy) mode |
| Steps to reproduce | Install Kestrel OS -> Erase disk -> complete the pages -> Install |
| Expected | Installs and starts, or refuses before erasing the disk |
| Actual | Disk erased; at the end 'Installation Failed ... calamares-bootloader-config finished with exit code 2 ... Package grub-pc is not available'; the disk then stops at 'Booting from Hard Disk...' |
| Reproducibility | 1/1 (deterministic: the package is absent) |
| Evidence | 46284340235/inst-bios-4g/screens/017-install-finished.jpg, 018-disk-boot-20s.jpg |
| Suspected cause | — |
| Confirmed cause | grub-pc is not in the ISO package pool (only grub-efi/grub-efi-amd64 were added for DEF-032) |
| User impact | Data loss and an unbootable computer for anyone installing on a BIOS machine; the ISO's own BIOS boot entry invites it |
| Recommended correction | Either add grub-pc (and grub-pc-bin) to 60-installer-pool.list.binary, or block BIOS installs in the installer's requirements check before the partition step |
| Dependencies | None |
| Regression test | independent-iso-qa inst-bios-4g (install + start from disk under SeaBIOS) |
| Complexity | Low |

## QA-002

**avahi-daemon runs and announces the computer on the network, contrary to decision D-14**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | avahi-daemon runs and announces the computer on the network, contrary to decision D-14 |
| Severity | P2 |
| Scope | All live and installed configurations |
| Component | Services / privacy (avahi-daemon) |
| Test environment | All VMs |
| Preconditions | Any boot |
| Steps to reproduce | sudo ss -tulpn |
| Expected | No avahi-daemon (D-14: network printer discovery 'deliberately left off because both listen on the network') |
| Actual | avahi-daemon listens on UDP 5353 (IPv4/IPv6) and sent 38 mDNS announcements in one live session; README still lists the decision as open |
| Reproducibility | Always |
| Evidence | 46284340235/inst-uefi-4g-deep/qa-disk/inst-uefi-4g-deep/installed/security.txt; 46288320928/live-uefi-4g-1366/network-summary.txt |
| Suspected cause | avahi-daemon pulled in as a dependency/recommendation of another package and enabled by its package default; nothing disables or masks it |
| Confirmed cause | — |
| User impact | The computer announces its name on every network it joins (cafes, offices) and runs a network-facing service the design said would be off. The firewall's default-deny on incoming traffic limits exposure |
| Recommended correction | Decide D-14. If off: disable/mask avahi-daemon.service and .socket (or remove the package if nothing needs it); add a verify-hook check |
| Dependencies | Owner decision D-14 |
| Regression test | probe SEC-LISTEN shows no non-loopback listeners |
| Complexity | Low |

## QA-004

**Software window taller than a 1366x768 screen (title bar off-screen)**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Software window taller than a 1366x768 screen (title bar off-screen) |
| Severity | P2 |
| Scope | 1366x768 (target) and smaller |
| Component | GNOME Software window |
| Test environment | Live 2 GB/4 GB and installed, 1366x768 |
| Preconditions | — |
| Steps to reproduce | Open Software from the dock |
| Expected | Window fits the screen |
| Actual | Window geometry 1322x863 at y=-28: taller than the 768 px screen, title bar above the top edge, bottom cut off |
| Reproducibility | Always at 1366x768 (fits at 1920x1080) |
| Evidence | 46282980734/live-uefi-2g-1366/qa-disk/live-uefi-2g-1366/live/apps/shots/org.gnome.Software-warm.jpg; apps.jsonl geometry |
| Suspected cause | Saved/default window height larger than the work area; xfwm4 does not clamp it |
| Confirmed cause | — |
| User impact | The main software/update tool cannot be fully seen or moved by its title bar on the target screen |
| Recommended correction | Ship a default window size (gsettings org.gnome.software window-size / maximize) or an xfwm4 rule to maximise it |
| Dependencies | — |
| Regression test | apptest geometry check fits_screen for org.gnome.Software |
| Complexity | Low |

## QA-006

**No fonts for Devanagari, Tamil, Urdu, Chinese/Japanese; installer languages render as boxes**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | No fonts for Devanagari, Tamil, Urdu, Chinese/Japanese; installer languages render as boxes |
| Severity | P2 |
| Scope | Users reading or writing non-Latin scripts |
| Component | Fonts / internationalisation |
| Test environment | Static analysis of the image; installer |
| Preconditions | — |
| Steps to reproduce | List fonts in the image; choose such a language in the installer |
| Expected | Scripts used in Mauritius (Devanagari for Hindi/Bhojpuri, Tamil, Urdu, Chinese) display |
| Actual | Only Latin/Greek/Cyrillic families (DejaVu, Liberation, Inter, URW) and emoji; the installer offers languages whose script then renders as empty boxes |
| Reproducibility | Always |
| Evidence | 46284340235/static/fonts.txt; 46284340235/inst-small-8g/screens/017-install-finished.jpg |
| Suspected cause | — |
| Confirmed cause | No Noto/Lohit/CJK font packages in the package lists |
| User impact | Web pages, documents and messages in these scripts show boxes; installer unusable in those languages |
| Recommended correction | Add fonts-noto-core (or a curated subset: fonts-lohit-deva, fonts-noto-ui-core, fonts-noto-cjk if space allows; ~10-100 MB) |
| Dependencies | ISO size budget |
| Regression test | fc-list :lang=hi / :lang=zh non-empty |
| Complexity | Low |

## QA-014

**Release ISO not signed (checksums only)**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Release ISO not signed (checksums only) |
| Severity | P2 |
| Scope | Distribution |
| Component | Release artefacts |
| Test environment | Static |
| Preconditions | — |
| Steps to reproduce | Look for .asc/.sig with the release |
| Expected | Signed checksums (authenticity) |
| Actual | SHA-256/SHA-512 only (integrity); no signature |
| Reproducibility | Always |
| Evidence | 46284340235/static/results.tsv (ISO-SIGNED) |
| Suspected cause | — |
| Confirmed cause | Known open item S6 |
| User impact | A tampered ISO on a mirror or in a forwarded link cannot be detected |
| Recommended correction | Sign SHA256SUMS with a release key (the D-27 key infrastructure can be reused) |
| Dependencies | Owner key |
| Regression test | gpgv on SHA256SUMS.asc |
| Complexity | Low |

## QA-020

**Update guide describes automatic Kestrel updates that the published ISO does not have**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Update guide describes automatic Kestrel updates that the published ISO does not have |
| Severity | P2 |
| Scope | Updates |
| Component | Kestrel update channel (D-27) vs published ISO and docs |
| Test environment | Static + review |
| Preconditions | — |
| Steps to reproduce | Check the image for the Kestrel source/key; read docs/UPDATES.md |
| Expected | Docs match what the ISO does |
| Actual | UPDATES.md says Kestrel's own improvements install automatically; the published ISO has no Kestrel source or key (channel not yet published), so they do not |
| Reproducibility | Always |
| Evidence | 46284340235/inst-uefi-4g-deep/qa-disk/inst-uefi-4g-deep/installed/apt.txt (no sources.list.d entries; apt-cache policy kestrel-core empty); docs/UPDATES.md |
| Suspected cause | — |
| Confirmed cause | Channel awaiting the owner's key setup |
| User impact | Users believe they will receive Kestrel fixes automatically |
| Recommended correction | Mark the channel 'not yet active' until the first signed publish, or complete the setup |
| Dependencies | Owner key setup |
| Regression test | doc review + apt-cache policy kestrel-core |
| Complexity | Low |

## QA-005

**Launch-animation pill lingers after Software has opened**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Launch-animation pill lingers after Software has opened |
| Severity | P3 |
| Scope | Apps that open instantly from a running service (Software) |
| Component | Launch animation (kestrel-launch, D-26) |
| Test environment | Live, 1366x768 |
| Preconditions | — |
| Steps to reproduce | Open Software from the dock |
| Expected | Pill does not appear, or disappears when the window opens |
| Actual | 'Opening Software' pill still on screen 3 s after the Software window opened (screenshots cold and warm); clears correctly for Writer, Calc, Thunar |
| Reproducibility | Always for Software |
| Evidence | 46282980734/live-uefi-4g-offline/qa-disk/live-uefi-4g-offline/live/apps/shots/org.gnome.Software-cold.jpg |
| Suspected cause | gnome-software runs as a background service and re-shows its window, so the helper never sees a new window for the launch and waits for its 30 s timeout |
| Confirmed cause | — |
| User impact | Misleading 'still opening' message for up to 30 s |
| Recommended correction | Also finish on window-activated/state changes for the app's WM_CLASS, or exclude DBus-activated service apps from the pill |
| Dependencies | — |
| Regression test | screenshot 3 s after Software opens shows no pill |
| Complexity | Low |

## QA-007

**xfwm4 uses about 90 MB more memory than in stock Debian Xfce**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | xfwm4 uses about 90 MB more memory than in stock Debian Xfce |
| Severity | P3 |
| Scope | Memory use |
| Component | Window manager (xfwm4) configuration |
| Test environment | Live, 4 GB, same VM for Kestrel and Debian 13.8 Xfce |
| Preconditions | — |
| Steps to reproduce | ps -C xfwm4 -o rss at idle |
| Expected | Comparable to stock Xfce |
| Actual | xfwm4 ~135 MB RSS in Kestrel vs ~46 MB in Debian 13 Xfce; Kestrel idle 841 MiB vs Debian 766 MiB |
| Reproducibility | Seen in every Kestrel live run (single comparison run for Debian) |
| Evidence | 46282980734/live-bios-4g-1366/.../perf.txt; 46289387174/cmp-debian13-xfce-live/.../perf.txt |
| Suspected cause | Kestrel's compositor settings or theme assets (shadows, large images) held by xfwm4 |
| Confirmed cause | — |
| User impact | About 90 MB of the 4 GB permanently used; matters more under memory pressure |
| Recommended correction | Profile xfwm4 with compositing/theme variations; keep the look with lighter settings |
| Dependencies | — |
| Regression test | idle RSS of xfwm4 below ~70 MB in the VM |
| Complexity | Medium |

## QA-008

**No guided dual-boot (Install alongside / Replace) with existing partitions**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | No guided dual-boot (Install alongside / Replace) with existing partitions |
| Severity | P3 |
| Scope | Disks with another system |
| Component | Installer partitioning |
| Test environment | 29 GB disk with ext4 + NTFS partitions and 5.8 GB free |
| Preconditions | — |
| Steps to reproduce | Open the Partitions page |
| Expected | Install alongside / Replace a partition offered (or documented as unsupported) |
| Actual | Only 'Erase disk' and 'Manual partitioning' |
| Reproducibility | 1/1 |
| Evidence | 46284340235/inst-existing-explore/screens/007-partitions-existing-disk.jpg |
| Suspected cause | Not established (no setting disables the options; possibly a missing KPMcore/resize capability) |
| Confirmed cause | — |
| User impact | No guided dual boot; not needed for the target Chromebook |
| Recommended correction | Investigate; if intentional, state 'Kestrel replaces the existing system' in the guide |
| Dependencies | — |
| Regression test | inst-existing-explore screenshot |
| Complexity | Unknown |

## QA-009

**'Mail Reader' in Favourites is a dead end (no mail program)**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | 'Mail Reader' in Favourites is a dead end (no mail program) |
| Severity | P3 |
| Scope | Menu Favourites |
| Component | Desktop menu / defaults |
| Test environment | Live and installed |
| Preconditions | — |
| Steps to reproduce | Menu -> Favourites -> Mail Reader |
| Expected | Opens a mail program, or the entry is absent |
| Actual | 'Choose Preferred Application: No application selected' (no mail program installed) |
| Reproducibility | Always |
| Evidence | 46282980734/live-uefi-4g-offline/qa-disk/live-uefi-4g-offline/live/apps/shots/xfce4-mail-reader-cold.jpg |
| Suspected cause | — |
| Confirmed cause | Xfce default favourites include Mail Reader; no mail client in the package lists |
| User impact | Dead end in the most visible menu section |
| Recommended correction | Remove Mail Reader from favourites/menu, or point it at a webmail URL in Chrome |
| Dependencies | — |
| Regression test | menu favourites list |
| Complexity | Low |

## QA-010

**Text files open in LibreOffice Writer instead of Mousepad**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Text files open in LibreOffice Writer instead of Mousepad |
| Severity | P3 |
| Scope | Opening .txt files |
| Component | Default applications (/etc/xdg/mimeapps.list) |
| Test environment | Installed |
| Preconditions | — |
| Steps to reproduce | xdg-mime query default text/plain; open a .txt file |
| Expected | Mousepad (installed, light) |
| Actual | LibreOffice Writer |
| Reproducibility | Always |
| Evidence | 46284340235/inst-uefi-4g-deep/qa-disk/inst-uefi-4g-deep/installed/default-apps.txt |
| Suspected cause | — |
| Confirmed cause | Kestrel's mimeapps.list has no text/plain entry; Writer also claims text/plain |
| User impact | Slow, heavyweight editor for notes/config files |
| Recommended correction | Add text/plain=org.xfce.mousepad.desktop (and related text types) to mimeapps.list |
| Dependencies | — |
| Regression test | probe default-apps.txt |
| Complexity | Low |

## QA-011

**Software shows a vague error and an empty catalogue when offline**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Software shows a vague error and an empty catalogue when offline |
| Severity | P3 |
| Scope | Offline use |
| Component | GNOME Software / AppStream metadata |
| Test environment | Live offline |
| Preconditions | No network |
| Steps to reproduce | Open Software |
| Expected | Clear 'offline' message; installed apps listed |
| Actual | 'Sorry, something went wrong' and an empty Explore page; static analysis shows /var/lib/swcatalog links pointing at deleted apt lists |
| Reproducibility | Always offline |
| Evidence | 46282980734/live-uefi-4g-offline/qa-disk/live-uefi-4g-offline/live/apps/shots/org.gnome.Software-cold.jpg; 46284340235/static/broken-symlinks.txt |
| Suspected cause | AppStream catalogue links dangle because apt lists are cleaned at build time |
| Confirmed cause | — |
| User impact | Confusing error for a first-time user without Wi-Fi |
| Recommended correction | Keep the DEP-11 metadata in the image or remove the dangling links; check Software's offline wording |
| Dependencies | — |
| Regression test | offline screenshot of Software |
| Complexity | Low |

## QA-012

**Power loss late in installation leaves a half-finished system that boots silently**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Power loss late in installation leaves a half-finished system that boots silently |
| Severity | P3 |
| Scope | Power loss late in installation |
| Component | Installer |
| Test environment | UEFI 4 GB |
| Preconditions | — |
| Steps to reproduce | Install; cut power ~75 s in (78%, 'Install packages'); start from disk |
| Expected | Either not bootable or the user is told the installation was incomplete |
| Actual | Starts normally to the login screen; package removal (installer, live-boot), initramfs regeneration and final steps never ran; no warning |
| Reproducibility | 1/1 |
| Evidence | 46290384567/inst-uefi-interrupted-75s/screens/011-interrupted-at-75s.jpg, 012-boot-after-interrupted-install.jpg |
| Suspected cause | — |
| Confirmed cause | Calamares order: bootloader and users are configured before package removal |
| User impact | Rare; a silently half-finished system carrying live tools |
| Recommended correction | First-boot check: if live-boot/calamares are still installed, notify the user and offer to finish (apt purge + update-initramfs) |
| Dependencies | — |
| Regression test | inst-uefi-interrupted-75s |
| Complexity | Medium |

## QA-013

**Installer accepts any non-empty password (inferred from configuration)**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Installer accepts any non-empty password (inferred from configuration) |
| Severity | P3 |
| Scope | Account security |
| Component | Installer password policy |
| Test environment | Configuration review |
| Preconditions | — |
| Steps to reproduce | Inspect users.conf (Debian) + hook 0360 |
| Expected | Weak passwords at least warned about |
| Actual | Inferred, not GUI-verified: any non-empty password is accepted (Debian defaults minlen=0, minclass=0; Kestrel dictcheck=0) |
| Reproducibility | n/a (inferred) |
| Evidence | config/hooks/normal/0360-calamares-kestrel.hook.chroot |
| Suspected cause | Debian defaults kept; dictcheck disabled to fix DEF-025 |
| Confirmed cause | — |
| User impact | A one-character admin password is possible; the guide recommends 12+ characters but nothing enforces or warns |
| Recommended correction | Set libpwquality minlen=8 (warning-level) in users.conf; re-run the invalid-input test |
| Dependencies | — |
| Regression test | inst-invalid-input with a one-character password |
| Complexity | Low |

## QA-015

**README, live-USB guide, install guide and hardware profile outdated**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | README, live-USB guide, install guide and hardware profile outdated |
| Severity | P3 |
| Scope | Documentation |
| Component | README, LIVE-USB-GUIDE, INSTALL-GUIDE, HARDWARE-PROFILE |
| Test environment | Review |
| Preconditions | — |
| Steps to reproduce | Follow the documents as written |
| Expected | Current, accurate |
| Actual | README status 'Alpha v0.1.4 ... installer not tested'; live-USB guide written for 0.1.4 on Lubuntu (KODAK card, Disks), not the USB Creator; install guide section 1 assumes Lubuntu; hardware profile says audio uses SOF and firmware-intel-sound was dropped (image uses SST and ships it); no statement that MrChromebox UEFI firmware is a prerequisite |
| Reproducibility | n/a |
| Evidence | README.md, docs/*.md |
| Suspected cause | — |
| Confirmed cause | Documents not updated after later sessions |
| User impact | A newcomer following the guides meets outdated names and steps |
| Recommended correction | Refresh the four documents; add a firmware prerequisites section with a clear 'do not flash firmware' warning |
| Dependencies | — |
| Regression test | documentation review checklist |
| Complexity | Low |

## QA-016

**Alt+N types an 'n' into the focused field when Next is disabled**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Alt+N types an 'n' into the focused field when Next is disabled |
| Severity | P3 |
| Scope | Installer keyboard use |
| Component | Installer (Calamares/Qt) |
| Test environment | 1366x768 |
| Preconditions | A page with Next disabled and a text field or list focused |
| Steps to reproduce | Press Alt+N |
| Expected | Nothing happens |
| Actual | An unhandled Alt+letter goes to the focused widget: 'n' typed into the name field ('nTest User'); on the welcome page the language list switched to Norwegian, then Alt+C (Cancel's mnemonic in English, not in Norwegian 'Avbryt') switched it to Catalan |
| Reproducibility | Seen in 3 runs |
| Evidence | 46284340235/inst-invalid-input/screens/010-users-mismatched-passwords.jpg; 46288320928/boot-uefi-4g-1024/screens/005-installer-partitions.jpg; 46288320928/boot-uefi-4g-1024/screens/006-power-button-dialog.jpg |
| Suspected cause | Qt passes the unhandled mnemonic to the focused widget |
| Confirmed cause | — |
| User impact | Unexpected text or language change for keyboard users |
| Recommended correction | Report upstream (Calamares); low priority |
| Dependencies | Upstream |
| Regression test | inst-invalid-input |
| Complexity | Unknown |

## QA-017

**No screen reader and no high-contrast theme**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | No screen reader and no high-contrast theme |
| Severity | P3 |
| Scope | Accessibility |
| Component | Package selection |
| Test environment | All |
| Preconditions | — |
| Steps to reproduce | dpkg -s orca; list themes |
| Expected | Screen reader and a high-contrast theme available |
| Actual | No Orca screen reader; no high-contrast GTK theme (on-screen keyboard is present) |
| Reproducibility | Always |
| Evidence | probe a11y.txt (all configurations) |
| Suspected cause | — |
| Confirmed cause | Not in the package lists |
| User impact | Blind and low-vision users cannot use the system |
| Recommended correction | Add orca (and speech-dispatcher/espeak-ng) and a high-contrast theme; or document as out of scope |
| Dependencies | ISO size |
| Regression test | A11Y-SR, A11Y-HC |
| Complexity | Low |

## QA-026

**Password dialog for installing an app opens without keyboard focus**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Password dialog for installing an app opens without keyboard focus |
| Severity | P3 |
| Scope | Any action needing the admin password from the desktop (e.g. installing Chrome from the dock) |
| Component | Polkit authentication agent / window focus |
| Test environment | Installed, UEFI 4 GB, 1366x768 |
| Preconditions | Chrome not installed |
| Steps to reproduce | Click the browser in the dock -> Install -> start typing the password |
| Expected | Password field has focus; typing goes into it |
| Actual | The Authenticate dialog appears but the password field has no focus; the typed password and Enter were lost and the dialog stayed open with an empty field |
| Reproducibility | 1/1 |
| Evidence | 46297041120/inst-browser-gui/screens/022-browser-click-2.jpg, 023-browser-after-install.jpg |
| Suspected cause | xfwm4 focus-stealing prevention: the dialog comes from a background process, not from the window the user clicked |
| Confirmed cause | — |
| User impact | Newcomers type their password into nothing and think the install hung |
| Recommended correction | Allow the polkit agent's window to take focus (xfwm4 rule or agent setting); re-test |
| Dependencies | — |
| Regression test | inst-browser-gui without the extra click: password accepted |
| Complexity | Low |

## QA-003

**Duplicate and overlapping menu entries**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Duplicate and overlapping menu entries |
| Severity | P4 |
| Scope | Menu |
| Component | Desktop menu |
| Test environment | Live and installed |
| Preconditions | — |
| Steps to reproduce | Open the application menu / All Applications |
| Expected | One entry per task |
| Actual | Overlapping entries: 'Terminal Emulator' and 'Xfce Terminal'; 'File Manager' and 'Thunar File Manager'; 'Web Browser' and 'Google Chrome'; 'Disks' and 'GParted'; 'LibreOffice' start centre plus Writer/Calc |
| Reproducibility | Always |
| Evidence | 46282980734/live-uefi-4g-offline/qa-disk/live-uefi-4g-offline/live/apps/inventory.json |
| Suspected cause | Xfce 'preferred application' launchers and upstream launchers kept visible |
| Confirmed cause | — |
| User impact | Clutter; newcomers do not know which to choose |
| Recommended correction | Hide the duplicates (NoDisplay=true copies) and keep one per task |
| Dependencies | — |
| Regression test | inventory count and names |
| Complexity | Low |

## QA-018

**Installer welcome names 'Calamares', translation incomplete; misleading no-disk message**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Installer welcome names 'Calamares', translation incomplete; misleading no-disk message |
| Severity | P4 |
| Scope | Branding |
| Component | Installer branding |
| Test environment | All resolutions |
| Preconditions | — |
| Steps to reproduce | Open the installer |
| Expected | Kestrel wording, translated |
| Actual | Welcome title 'Welcome to the Calamares installer for Kestrel OS' names the upstream tool; translated in some languages (Catalan) but left in English in others (Norwegian); with no disk at all the page says 'not enough drive space' rather than 'no disk found' |
| Reproducibility | Always |
| Evidence | 46288320928/live-uefi-4g-1366/screens/008-installer-partitions.jpg |
| Suspected cause | — |
| Confirmed cause | Branding welcome string |
| User impact | Cosmetic |
| Recommended correction | Use 'Welcome to Kestrel OS' with translations |
| Dependencies | — |
| Regression test | welcome screenshot |
| Complexity | Low |

## QA-019

**zip command not installed**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | zip command not installed |
| Severity | P4 |
| Scope | Archives |
| Component | Package selection |
| Test environment | Installed |
| Preconditions | — |
| Steps to reproduce | zip -r test.zip folder |
| Expected | Works |
| Actual | zip not installed (unzip, 7zip present) |
| Reproducibility | Always |
| Evidence | 46284340235/inst-uefi-4g-deep/qa-disk/inst-uefi-4g-deep/installed/packages.tsv |
| Suspected cause | — |
| Confirmed cause | Package absent |
| User impact | Minor; Xarchiver can use 7-Zip |
| Recommended correction | Add zip (small) or confirm Xarchiver creates .zip via 7z |
| Dependencies | — |
| Regression test | FILE-ZIP |
| Complexity | Low |

## QA-021

**ntfs-3g is SUID root (Debian default; optional hardening)**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | ntfs-3g is SUID root (Debian default; optional hardening) |
| Severity | P4 |
| Scope | Hardening |
| Component | ntfs-3g |
| Test environment | Static |
| Preconditions | — |
| Steps to reproduce | find / -perm -4000 |
| Expected | Minimal SUID set |
| Actual | /usr/bin/ntfs-3g is SUID root (Debian 13 default; upstream discourages it) |
| Reproducibility | Always |
| Evidence | 46284340235/static/suid-sgid.txt |
| Suspected cause | — |
| Confirmed cause | Debian packaging default (mode 4755) |
| User impact | Larger local attack surface; NTFS USB sticks still mount via udisks without it |
| Recommended correction | dpkg-statoverride --update --add root root 0755 /usr/bin/ntfs-3g (test NTFS stick mounting) |
| Dependencies | — |
| Regression test | SUID list |
| Complexity | Low |

## QA-022

**Rotation lock toggle gives no visible feedback**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Rotation lock toggle gives no visible feedback |
| Severity | P4 |
| Scope | Tablet use |
| Component | Rotation lock toggle |
| Test environment | Live VM (no accelerometer) |
| Preconditions | — |
| Steps to reproduce | Menu -> Rotation lock |
| Expected | Visible confirmation of the new state |
| Actual | No window or notification |
| Reproducibility | Always in VM |
| Evidence | 46282980734/live-uefi-2g-1366/qa-disk/live-uefi-2g-1366/live/apps/shots/kestrel-rotation-lock-cold.jpg |
| Suspected cause | — |
| Confirmed cause | — |
| User impact | User cannot tell whether rotation is locked (panel icon state not verified) |
| Recommended correction | notify-send on toggle |
| Dependencies | — |
| Regression test | screenshot after toggle |
| Complexity | Low |

## QA-023

**obexd logs two errors every boot**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | obexd logs two errors every boot |
| Severity | P4 |
| Scope | Logs |
| Component | obexd (Bluetooth file transfer) |
| Test environment | All |
| Preconditions | — |
| Steps to reproduce | journalctl -b -p 3 |
| Expected | No errors |
| Actual | Two errors every boot: evolution-source-registry.service not found |
| Reproducibility | Always |
| Evidence | probe logs.txt |
| Suspected cause | — |
| Confirmed cause | obexd looks for Evolution Data Server, not installed |
| User impact | Log noise only |
| Recommended correction | Ignore, or mask the obex user service if Bluetooth file transfer is not needed |
| Dependencies | — |
| Regression test | LOG-ERR count 0 |
| Complexity | Low |

## QA-024

**VLC shows its privacy dialog on first launch**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | VLC shows its privacy dialog on first launch |
| Severity | P4 |
| Scope | First use |
| Component | VLC |
| Test environment | Live |
| Preconditions | First launch |
| Steps to reproduce | Open VLC |
| Expected | Player opens |
| Actual | VLC 'Privacy and Network Access Policy' dialog first |
| Reproducibility | First launch |
| Evidence | apps.jsonl title of first VLC launch |
| Suspected cause | — |
| Confirmed cause | Upstream first-run dialog |
| User impact | One extra dialog |
| Recommended correction | Pre-seed vlcrc (qt-privacy-ask=0, metadata network access off) |
| Dependencies | — |
| Regression test | first VLC window title |
| Complexity | Low |

## QA-025

**Dangling links left in the image (snakeoil certificate, AppStream catalogue)**

| Field | |
|---|---|
| Affected ISO | kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356) |
| Title | Dangling links left in the image (snakeoil certificate, AppStream catalogue) |
| Severity | P4 |
| Scope | Image hygiene |
| Component | ISO contents |
| Test environment | Static |
| Preconditions | — |
| Steps to reproduce | Dangling symlink scan |
| Expected | No leftovers |
| Actual | /etc/ssl/certs/0c31d5ce.0 -> removed snakeoil certificate; swcatalog links to cleaned apt lists (see QA-011) |
| Reproducibility | Always |
| Evidence | 46284340235/static/broken-symlinks.txt |
| Suspected cause | — |
| Confirmed cause | Build-time cleanup leaves links |
| User impact | None functional |
| Recommended correction | Run update-ca-certificates/remove links after cleanup |
| Dependencies | — |
| Regression test | HYG-SYMLINKS |
| Complexity | Low |
