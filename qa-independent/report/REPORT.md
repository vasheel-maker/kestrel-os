# Kestrel OS — Independent QA audit report

**ISO tested:** `kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso` (release `v0.1.9-pre-9d69356`, published 2026-11-29 13:57 UTC, source commit `9d693565c5f5`).
**Audit dates:** 2026-11-29. **Auditor:** Claude (AI), for the project owner.
**Evidence:** branch `qa-evidence`, folder `runs/<run id>/` (screenshots, logs, raw results). **Framework:** branch `qa-independent`, folder `qa-independent/`.

> **Independence statement.** The auditor also wrote most of Kestrel OS and its earlier tests. To limit that bias, this
> audit tested only the published ISO, used a new framework that shares no code with the project's tests, and
> treated earlier test reports as history, not evidence. Every result below comes from this audit's own runs. A
> reviewer who has not worked on the project should still repeat the key tests before any commercial release.

---

## 1. Executive assessment

| | |
|---|---|
| **Release recommendation** | **Suitable for controlled beta testing — on the target Chromebook only (UEFI)**, after QA-001 is fixed or BIOS installs are blocked. Not suitable for stable release: essential hardware functions are unverified and five P2 defects are open. |
| Test cases identified | **293** |
| Executed | **260** (coverage **88%**) |
| Passed / failed | **235** / **25** (pass rate **90%** of executed tests) |
| Blocked | **3** (8 h and 24 h endurance: 6 h job limit; trademark clearance: legal) |
| Not executed | **19** |
| Not applicable | **4** |
| Hardware validation required | **7** test cases here, plus the 34-item physical checklist |
| Defects | **P0: 1** · P1: 0 · **P2: 5** · P3: 12 · P4: 8 (26 total) |

**What works (verified in virtual machines).** The ISO matches its published checksums; it boots in UEFI and BIOS
mode, at 2, 4 and 8 GB of RAM, at 1024×768, 1280×800, 1366×768 and 1920×1080, with and without a network. The
installer completes in every UEFI scenario tested: normal, offline, 2 GB of RAM, encrypted, over existing
partitions, and after an interrupted install. It correctly refuses an 8 GB disk. The installed system starts
from its own disk with nothing else attached. Settings, files and the user account survived 12 consecutive
starts, including a forced power cut. Start-up to the login screen was a steady 4.1 s, with no failed services
and no growth in errors. A 4-hour mixed-workload run showed no leak, crash or error. All 62 visible launchers were opened; 55 behaved correctly without qualification. File
management, USB sticks, APT (including recovery after a killed install), Flatpak, AppImage, audio controls and
network reconnection all passed. There was no unexpected network traffic. Debian's security tracker listed no
published fix that the image lacks.

**Most significant problems**

| Kind | Problem |
|---|---|
| Functional | **QA-001 (P0, BIOS machines only):** a BIOS install erases the disk and then fails, leaving the computer unbootable. The target Chromebook (UEFI) is not affected. |
| Functional | **QA-020 (P2):** the update guide promises automatic Kestrel updates; the published ISO has none (the channel is not yet published). |
| Usability | **QA-004 (P2):** the Software app's window is taller than the 1366×768 screen. **QA-026 (P3):** the password dialog for installing an app opens without keyboard focus, so a typed password is lost. **QA-009/QA-010/QA-003:** dead "Mail Reader" favourite, text files open in Writer, duplicate menu entries. |
| Internationalisation | **QA-006 (P2):** no fonts for Hindi/Bhojpuri (Devanagari), Tamil, Urdu or Chinese, all relevant in Mauritius. The installer offers languages that then render as boxes. |
| Performance | **QA-007 (P3):** the window manager uses about 90 MB more memory than in stock Debian Xfce; otherwise resource use is appropriate (783 MiB used at idle on 4 GB, 693 MiB on 2 GB). |
| Security / privacy | **QA-002 (P2):** avahi announces the computer on every network, contrary to the project's own decision D-14. **QA-014 (P2):** the ISO is not signed. **QA-013 (P3, inferred):** any non-empty password is accepted. |

**Recommended order of remediation:** QA-001 → QA-002 → QA-020 → QA-004 → QA-006 → QA-014 → QA-015 (docs) →
P3 usability items (QA-026, QA-009, QA-010, QA-005, QA-011, QA-003) → QA-013, QA-017 → QA-007 → P4 items. Then run the
physical checklist on the Chromebook.

---

## 2. ISO identification and integrity

| Item | Value |
|---|---|
| File | `kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso`, 1,109,803,008 bytes |
| Location | GitHub release `v0.1.9-pre-9d69356` (pre-release) |
| SHA-256 | matches the published `.sha256` and `CHECKSUMS.txt` (verified in every job) |
| SHA-512 | published in `CHECKSUMS.txt` and matches |
| Signature | **none** (QA-014) |
| Source commit | `9d693565c5f5`, the newest commit on `main` when tested: **the published ISO matches the latest source** |
| Owner's laptop | runs the older release candidate `v0.1.9-pre-588e8ba` (not this ISO) |
| Base | Debian 13 "trixie"; ISO label "Debian GNU/Linux 13 Trixie - Snapshot amd64 LIVE Binary 20261129-13:37" |
| Boot layout | El Torito BIOS + UEFI entries, hybrid partition table (USB-bootable), `EFI/boot/bootx64.efi` present |
| Boot menu | Live system; Live system (fail-safe mode); UEFI Firmware Settings; Verify integrity of the boot medium |
| SquashFS | 952 MiB, extracts completely (every block decompresses), 2,924 MiB unpacked |
| Packages | 1,190 (all fully installed); the published `.manifest` matches the image exactly |
| Hygiene | no files in /tmp, empty machine-id, no SSH host keys, no saved Wi-Fi, no private keys, no account with a password, no world-writable files; 2 harmless dangling links (QA-025) |
| ISO unchanged | checksum identical after all analysis |

Evidence: `runs/46284340235/static/` (results.tsv, iso-identity.txt, boot-config.txt, packages.tsv, suid-sgid.txt, broken-symlinks.txt).

---

## 3. Test environment

| Configuration | Firmware | RAM | CPU | Disk | Display | Network |
|---|---|---|---|---|---|---|
| Target | OVMF UEFI | 4 GB | 2 vCPU, QEMU "Westmere" model (x86-64-v2, no AVX, like the N3060) | 29 GB virtio | 1366×768 | user-mode NAT |
| Low resource | UEFI | 2 GB | same | 29 GB | 1366×768 | NAT |
| Reference | UEFI | 8 GB | same | — | 1920×1080 | NAT |
| BIOS | SeaBIOS | 4 GB | same | 29 GB | 1366×768 / 1280×800 | NAT |
| Compatibility | UEFI | 4 GB | same | — | 1024×768 | NAT |
| Offline | UEFI | 4 GB | same | 29 GB | 1366×768 | none |

Host: GitHub-hosted Ubuntu 24.04 runners with KVM; QEMU 8.2, OVMF 4M. Automation: QMP keyboard/mouse/screenshots
(`lib/vm.py`). Inside the guest: a probe script (`guest/probe.sh`) and a GTK/Wnck/AT-SPI application tester
(`guest/apptest.py`). Evidence goes back on a separate FAT disk. Disks and media are generated per job
(`host/prep.sh`); all test media are synthetic.

**Differences from the physical Chromebook (all results are virtual unless stated):** KVM on a fast server CPU
(the CPU model limits the instruction set, not the speed); virtio disk on SSD with host caching instead of eMMC;
virtio GPU instead of Intel HD 400 (no i915, no hardware video decoding); virtual Intel HDA audio instead of the
MAX98090; virtio Ethernet instead of the Intel 7265 Wi-Fi; no Bluetooth, webcam, touchscreen, accelerometers,
battery, lid or ChromeOS EC; no suspend. Timings are therefore optimistic and are **not** Chromebook measurements.

**Harness limitations found and handled:** QEMU screenshots at 1366 px width are sheared because the VM uses a
packed 24-bit framebuffer; a re-aligned copy is saved beside each raw image (geometry correct, colours
approximate). In-guest screenshots are exact. In-guest screenshots are black once the screen locks (idle lock
during long runs). Window-based checks are unaffected. The harness changes made inside each VM (a passwordless
sudo rule added after the security baseline was captured; `lynis` and `gir1.2-atspi-2.0` installed for the audit)
are listed per run in `harness-changes.txt`.

---

## 4. Test plan

| Area (brief §) | Method | Configurations |
|---|---|---|
| ISO integrity and boot layout (§6) | static analysis of the published ISO | static |
| Live environment (§7) | boot, desktop, menu, app sweep, network, locale, accessibility probes | 5 live configs + 2 compatibility boots |
| Installation (§8) | GUI-driven Calamares installs, negative inputs, disk-size and interruption tests | 11 install jobs |
| Applications (§9) | every visible launcher and settings dialog opened via GIO as the menu does; window, responsiveness (still open after 8 s), fit to screen, polite close, cold and warm start; default apps for 20 file types | live ×5, installed |
| GUI (§10) | screenshots of menus, dialogs and installer pages; AT-SPI inventory of 15 main apps | live, installed |
| Visual polish (§11) | review of screenshots at 1366×768 and other resolutions | all |
| Files and storage (§12) | 17 scripted user operations + USB stick as the user + low-disk and read-only cases | installed |
| Package ecosystems (§13) | APT (install/remove/local .deb/deps/failure/killed-dpkg recovery/unattended dry run), Flatpak (Flathub app end to end), AppImage (FUSE), Snap (presence) | installed |
| Network (§14) | DNS/HTTPS, 5 disconnect/reconnect cycles, offline behaviour, traffic capture | live, installed, offline |
| Multimedia/printing (§15) | generated audio/video/images/PDF/ODT/DOCX; VLC decoding; volume, mute, play, record; CUPS | installed |
| Chromebook specifics (§16) | static checks of firmware/kernel options; physical checklist | static, checklist |
| Power and recovery (§17) | 10 clean start/stop cycles, forced power cut, interrupted installs, killed dpkg | installed |
| Performance (§18) | boot, idle RAM/CPU/processes/services, idle disk writes, app launch, 7-app workload, 2 GB, Chrome tabs, Debian comparison | live, installed |
| Stability (§19) | repeated launches (sweeps), theme switching ×10, reboot cycles, ~4 h mixed-workload endurance | installed |
| Security and privacy (§20) | baseline before any change: sudo, polkit, SUID/SGID, world-writable, listeners, firewall, AppArmor, password in logs; Lynis; SBOM; grype + Debian security tracker; traffic capture | static, installed |
| Accessibility and i18n (§21) | packages, locales, fonts, keyboard use of the installer | all |
| Scenarios (§22) | first-time user, office, student, software installation, troubleshooting (composed from the above) | installed |
| Documentation (§23) | follow the guides against the screens | review |
| Licensing (§24) | copyright files, non-free firmware, fonts, artwork | static, review |

---

## 5. Requirements traceability (release criteria, brief §29)

| Criterion | Tests | Result |
|---|---|---|
| ISO integrity verified | ISO-SHA256, ISO-SHA512, SQ-EXTRACT, PKG-MANIFEST, ISO-UNCHANGED | **Met** (but unsigned, QA-014) |
| Boot functionality verified | BOOT-LIVE-UEFI/BIOS, BOOT-RES-*, BOOT-2GB, BOOT-OFFLINE | **Met (VM)**; physical HW-01 pending |
| Installation completed successfully | INST-* (UEFI: normal, offline, 2 GB, encrypted, existing, reinstall) | **Met for UEFI**; **not met for BIOS** (QA-001) |
| Installed system boots independently | INS-ROOTDISK, INS-NOMEDIA, INST-RESTART | **Met** |
| No unresolved critical defects | defect register | **Not met**: QA-001 (BIOS only) |
| No unresolved major defects affecting essential functions | defect register | **Met** (no P1) |
| Every visible application tested or classified | APP-* (62 launchers, 27 settings dialogs) | **Met** |
| Every settings panel tested or classified | APP-* settings dialogs opened; only wallpaper and theme changes verified | **Partly**: panels open; effects of most settings not verified (NOT RUN) |
| No unexplained application crashes | apps.jsonl, coredumps | **Met** (no crash recorded) |
| No unexplained failed essential services | LOG-FAILED in every config, 12 reboots | **Met** |
| Package management functioning | APT-*, FP-*, AI-* | **Met** |
| Settings and files persist after reboot | REBOOT-CYCLES | **Met** |
| Desktop usable at 1366×768 | INST-FIT-1366, GUI-*, APP fit checks | **Met, except** Software window (QA-004) |
| Resource use appropriate | PERF-* | **Met** (QA-007 noted) |
| No confirmed unresolved critical vulnerabilities | SEC-CVE-FIXABLE, Lynis | **Met at analysis time** |
| Recovery documentation available | DOC-INSTALL "If something goes wrong" | **Partly** (brief; QA-015) |
| Physical hardware requirements identified | physical checklist (34 items) | **Met** (identified, not yet executed) |

Machine-readable results: `results.json`, `results.csv`, `junit.xml`; coverage by component: `coverage.md`.

---

## 6. Application inventory and results

62 launchers are visible in the menu (27 of them settings dialogs). Each was opened as the menu opens it, cold and
warm (key apps three times each), in five live configurations and on the installed system.

| Result | Launchers |
|---|---|
| Window opened, stayed, fitted the screen, closed politely (all runs) | 55 (includes the on-screen-keyboard toggle, which opens Onboard) |
| Opened correctly; automatic check was a harness artefact (VLC single window) | 1 (VLC) |
| Opened but defective | 2: Software (taller than the screen, QA-004), Mail Reader (dead end, QA-009) |
| Hardware-dependent, no window in a VM | 2: Bluetooth Adapters, Rotation lock |
| Not launched by design | 2: Install Kestrel OS (tested separately), Log Out |

Full list with per-run results: `runs/46282980734/live-uefi-4g-offline/qa-disk/live-uefi-4g-offline/live/apps/inventory.json`
and `apps.jsonl` in each configuration. Default applications: video/audio → VLC; PDF → Atril; images → Ristretto;
ODT/DOCX → Writer; ZIP → Xarchiver; web links/HTML → Chrome launcher; **plain text → Writer (QA-010)**.

GUI functionality inventory (AT-SPI, 15 main apps): every app exposed its menus and controls to assistive technology, e.g. Writer 1,534 controls (896 focusable), Calc 1,389, Mousepad 252, VLC 96, Atril 83, Ristretto 76, Galculator 62, Terminal 42, Xarchiver 32, Thunar 20. Software's tree could not be matched (harness limitation). Full list: `runs/46301832273/inst-browser-gui-2/qa-disk/inst-browser-gui-2/gui/apps/atspi-apps.json`. Menus and controls were inventoried; individual menu items were not activated (NOT RUN).

---

## 7. Installation report

| Scenario | Result | Notes |
|---|---|---|
| UEFI, 4 GB, blank 29 GB disk | PASS | under 6 minutes in the VM; login screen lists the user |
| UEFI, no network | PASS | |
| UEFI, 2 GB RAM | PASS | |
| UEFI, encrypted | PASS | passphrase prompt at start-up |
| Existing ext4 + NTFS partitions, Erase disk | PASS | summary shows old and new layout |
| Existing partitions: dual-boot options | **FAIL (P3)** | only Erase / Manual offered (QA-008) |
| 8 GB disk | PASS (refused) | "At least 15 GiB is required" |
| BIOS (SeaBIOS) | **FAIL (P0, BIOS only)** | erases disk, then grub-pc missing (QA-001) |
| Power cut at 10 % | PASS | disk not bootable, as expected; reinstall works |
| Power cut at 78 % | **FAIL (P3)** | half-finished system boots silently (QA-012) |
| Reinstall over a half-installed disk | PASS | |
| Invalid input | PASS / NOT RUN | empty and mismatched passwords blocked; one-character password and invalid login name not submitted |
| Branding and layout at 1366×768 | PASS with P4/P3 notes | fits; "Calamares installer" title (QA-018); Alt+letter quirk (QA-016); missing fonts for some languages (QA-006) |
| Install guide vs screens | PASS | defaults and labels match INSTALL-GUIDE.md |

---

## 8. Desktop usability and visual polish (1366×768)

- **Consistent and polished:** the panel, dock, Kestrel wallpaper, login screen, lock screen, installer branding
  and the Chrome install prompt are coherent and readable. Writer, Calc, Thunar, Terminal and Settings fit the screen. The
  application menu, power dialog and installer fit at 1024×768 too.
- **Defects:** password dialog opens without focus (QA-026); Software window off-screen (QA-004); "Opening Software" pill lingers (QA-005); dead Mail Reader
  favourite (QA-009); duplicate menu entries (QA-003); text files open in Writer (QA-010); no feedback from the
  rotation-lock toggle (QA-022); VLC first-run dialog (QA-024); installer title wording (QA-018).
- **Locale:** dates on an installed system follow Kreol Morisien ("dim 29 nov", "dimans, novam 29") because the
  installer's default for dates is *kreol morisien*. The install guide explains how to choose English; this is
  intentional but may surprise English users.
- Not assessed: GTK/Qt theme consistency inside every dialog, transparency effects, and the light/dark *toggle*
  (the theme switch itself was exercised ten times and is stable).

---

## 9. Performance (virtual machine; not Chromebook measurements)

| Measure | Result |
|---|---|
| ISO / squashfs / unpacked | 1.03 GiB / 952 MiB / 2.9 GiB |
| Installed system | 3.0 GB used on the 29 GB disk; 24 GB free |
| Start-up to login screen | median **4.08 s** over 12 boots (3.95–4.21 s); first boot after install 14.3 s; live session 10.9–14.1 s |
| Shutdown | 1.0 s from the login screen; 1.5–4.5 s from a live desktop |
| Idle memory used | installed 4 GB: **783 MiB**; installed 2 GB: **693 MiB**; live 4 GB: 841–855 MiB |
| Idle CPU | ~100 % idle; 152 processes; 18 running services |
| Idle disk writes | 88 KiB in 120 s (installed) |
| Seven apps open (Writer, Calc, Thunar, Terminal, Mousepad, Atril, VLC) | +320–360 MiB; on 2 GB, 905 MiB still available, no swap, no OOM |
| First Flathub app | 1.7 GB of disk incl. the GNOME runtime (matters on 29 GB) |
| Chrome | installs from the dock in about 4 min (download included); 5 tabs ≈ 569 MiB summed RSS, indicative only: Chrome's first-run terms dialog was open, so page loading was not proven |
| vs Debian 13.8 Xfce live (same VM) | start-up 12.9 s vs 15.0 s; idle 841 vs 766 MiB (QA-007); 1,190 vs 2,409 packages; 18 vs 21 services; 952 MiB vs 2.9 GiB image |

Application launch to first window (median, seconds; "cold" after dropping the guest's cache, but the host still
caches the disk, so installed figures are optimistic; LibreOffice's first window is its splash screen):

| App | installed 4 GB cold / warm | live 2 GB cold / warm |
|---|---|---|
| LibreOffice Writer | 0.68 / 0.39 | 4.02 / 0.51 |
| LibreOffice Calc | 0.68 / 0.40 | 3.92 / 0.52 |
| Thunar | 0.23 / 0.21 | 0.55 / 0.21 |
| Terminal | 0.22 / 0.21 | 0.70 / 0.22 |
| Atril | 0.36 / 0.21 | 1.45 / 0.23 |
| Settings Manager | 0.36 / 0.21 | 0.99 / 0.22 |
| USB Creator | 0.36 / 0.35 | 1.13 / 0.36 |
| Software | 0.22 / 0.22 | 0.85 / 0.22 |

Not measured: login-to-desktop time, resume time, battery life (hardware), comparison with an installed minimal
Debian.

---

## 10. Stability and endurance

| Test | Result |
|---|---|
| 12 consecutive starts (10 clean + forced power cut + recovery) | PASS: no start-up drift, 0 failed units, constant 2 logged errors (QA-023), 0 kernel errors, ext4 recovered after the cut, files and settings intact |
| Theme switched 10 times | PASS |
| Application sweeps (≈150 launches per configuration) | PASS: no crash, no core dump |
| Network down/up 5 times | PASS: DNS back every time |
| Endurance, 4.17 h mixed workload (229 cycles: open ODT/PDF/JPG/TXT/DOCX, start Thunar/Calc/Terminal, play audio, copy 200 MB, refresh package lists, drop and restore the network) | **PASS**: all 1,832 opens/launches produced a window; memory used 806 → 902 MiB (peak 936, trend +5.9 MiB/h, consistent with caches, no leak evident); no swap; 0 failed units, 0 new errors, 0 core dumps; journal +2 MiB; Xorg +0.3 MiB/h, xfwm4 flat |
| 8 h and 24 h endurance | BLOCKED (6 h limit of hosted runners); alternative: chain two jobs carrying the disk image, or a self-hosted runner |

---

## 11. Security and privacy

| Check | Result |
|---|---|
| Debian security updates | trixie-security configured; unattended-upgrades active (dry run OK) |
| Known vulnerabilities | Debian security tracker (debsecan): no package has a published fix that the image lacks. grype reports many CVEs; its "fix available" matches are upstream kernel and Go standard library (ipp-usb) version matches, not Debian packages, so they are not counted as confirmed |
| Default credentials | none; root locked; the live user has passwordless sudo (live session only) |
| sudo / polkit | first user is an administrator, password required; only package-default polkit rules |
| SUID/SGID | 19 standard Debian binaries; ntfs-3g SUID is Debian's default (QA-021) |
| World-writable files | none |
| Network listeners | CUPS on localhost only; **avahi on UDP 5353 (QA-002)** |
| Firewall | ufw active, deny incoming |
| AppArmor | enabled; 112 profiles, 11 enforcing (installed) |
| SSH server | not installed |
| Password in logs | test password not found anywhere in /etc, /var, /root, /home after install |
| Installer password policy | any non-empty password accepted (inferred, QA-013) |
| Lynis | 0 warnings, 40 suggestions, hardening index 66 |
| Telemetry | none unexpected; only NTP at idle; Flathub/Debian/GNOME ratings only when Software is opened |
| Release authenticity | ISO unsigned (QA-014) |
| SBOM | SPDX and CycloneDX generated (syft 1.57.2): `runs/46284340235/static/sbom/` |

---

## 12. Documentation and licensing

Install guide: the installer pages, defaults and labels match. The README, live-USB guide, install-guide section 1
and hardware profile are out of date (QA-015). The update guide describes an update channel that the ISO doesn't
have (QA-020). There is no explicit firmware-prerequisite section. Checksum instructions are correct.

Licensing: every package ships its copyright file. Non-free firmware (4 packages: firmware-intel-sound,
firmware-iwlwifi, firmware-realtek, intel-microcode) is redistributable under its licences. Fonts come from Debian
packages. Kestrel's artwork has SVG sources in `artwork/`. Not settled technically: the "Kestrel" name (needs
trademark advice; the README says it is unchecked), and the written source-code offer for GPL components
(`docs/LICENSING.md` points to Debian's archive; a commercial distributor should keep its own source archive).
These need legal advice, not engineering.

---

## 13. Prioritised action plan

**Essential before the next release**
1. QA-001: add grub-pc to the ISO pool or block BIOS installs before partitioning.
2. QA-002: implement D-14 (disable avahi) or record the decision to keep it.
3. QA-020: mark the update channel "not yet active" in UPDATES.md until the first signed publish.
4. QA-004: give Software a default size that fits 1366×768.

**Before beta testing**
5. QA-006: add fonts for Devanagari, Tamil, Urdu and Chinese (fonts-noto-core or a subset).
6. QA-015: refresh README, live-USB guide, install guide section 1 and hardware profile; add firmware prerequisites.
7. QA-026, QA-009, QA-010, QA-003, QA-005, QA-011: focus for password dialogs; menu and default-application clean-up; launch-pill fix; offline Software message.
8. Run the physical checklist (34 items) on the Chromebook from the live USB.

**Before stable release**
9. QA-014: sign the release checksums. QA-013: minimum password length. QA-017: screen reader and high-contrast theme (or state out of scope).
10. QA-012: first-boot check for a half-finished installation. QA-007: reduce xfwm4 memory.
11. Independent re-test by a reviewer not involved in development; 8 h+ endurance on a self-hosted runner.

**Optional**
12. QA-018, QA-019, QA-021, QA-022, QA-023, QA-024, QA-025.

---

## 14. Regression testing plan

Run the `independent-iso-qa` workflow (branch `qa-independent`) against every new release tag by editing
`run.json`:
- **Every release:** static analysis; live UEFI 4 GB 1366×768; installer UEFI normal (deep); BIOS install
  (QA-001); invalid input.
- **When the installer or partitioning changes:** offline, 2 GB, encrypted, existing partitions, interrupted
  (10 % and 78 %), 8 GB disk.
- **Monthly:** endurance, Debian comparison.

Each defect lists its own regression test in the register. Pass criteria: no new FAIL in `results.csv` against
the previous run, and the release criteria in §5.

---

## 15. Deliverables index

| # | Deliverable | Location |
|---|---|---|
| 1 | Executive assessment | this report §1 |
| 2 | ISO identification and integrity | §2; `runs/46284340235/static/` |
| 3 | Test environment | §3 |
| 4 | Test plan | §4 |
| 5 | Requirements traceability | §5; `results.csv` |
| 6–8 | Application and GUI inventories, app-by-app results | §6; `inventory.json`, `apps.jsonl`, `atspi-apps.json` per run |
| 9 | Installation report | §7 |
| 10 | Usability and visual polish | §8 |
| 11 | Performance | §9 |
| 12 | Stability and endurance | §10 |
| 13 | Security and privacy | §11 |
| 14 | SBOM | `runs/46284340235/static/sbom/` (SPDX, CycloneDX, grype, debsecan) |
| 15 | Defect register | `defect-register.md`, `defect-register.csv`, `defects.json` |
| 16 | Remediation plan | §13 |
| 17–18 | Screenshots and raw logs | `qa-evidence` branch, `runs/<id>/<config>/screens/` and `qa-disk/` |
| 19 | Automated test scripts | `qa-independent/lib`, `guest`, `host`, `steps` |
| 20 | Independent QA workflow | `.github/workflows/independent-iso-qa.yml` (qa-independent branch) |
| 21 | Physical Chromebook checklist | `physical-chromebook-checklist.md` |
| 22 | Release readiness | §1, §5 |
| 23 | Regression plan | §14 |

Runs used: 46282980734 (live matrix), 46284340235 (static, installs, deep), 46288320928 (1366 explore,
compatibility boots), 46289387174 (endurance, Debian comparison), 46290384567 (interrupted 78 %, existing
partitions), 46297041120 (first browser attempt, interrupted 10 %), 46301832273 (browser scenario, GUI inventory). Run 46272992346 and the static job of
46282980734 used an earlier checker with known false positives and are excluded from the results.
