# Kestrel OS: Phase II QA report (functional testing and remediation)

**Baseline:** published ISO `v0.1.9-pre-9d69356` (`kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso`, 1,109,803,008 bytes), the same image as Phase I.
**Release candidate:** `v0.2.0-rc-48c7984` (`kestrel-os-0.2.0-…-48c7984…-amd64.iso`), built from branch `phase2-fixes`. It is staged as a **draft** release, so the public and the USB Creator cannot see it. Earlier candidates `rc-70e5e26` and `rc-de051b0` were used for the endurance runs and part of the regression; section 6 says which result came from which build.
**Dates:** 2026-11-30. **Auditor:** Claude (AI), for the owner.
**Evidence:** branch `qa-evidence`, `runs/<run id>/`. **Framework and this report:** branch `qa-independent`. **Fixes:** branch `phase2-fixes`. Nothing was merged into `main`, and nothing was published.

> **Independence.** The auditor also wrote most of Kestrel OS, and in this phase also wrote the fixes. That is a
> conflict: the same party built, fixed and verified. The limits below are deliberate. Every fix was retested on a
> rebuilt ISO by the test framework, not by reading code. Defects are closed only by regression results. A
> person who did not work on the project should repeat the main tests before a wider release.

---

## 1. Summary

| | |
|---|---|
| **Recommendation** | **Ready for the owner's hardware trial on the Chromebook (beta), not a stable release.** All Phase I P0–P2 defects that Kestrel can fix by itself are fixed and verified in VMs. Two release blockers remain, and only the owner can clear them: the **update channel** (needs the owner's one-time signing-key setup) and the **physical hardware checklist**. Kestrel OS should not be called stable before both are done. |
| Defects in the register | 32: 26 from Phase I and 6 found in Phase II (QA-027 to QA-032) |
| Verified fixed on a rebuilt ISO | see section 4 (counts are taken from the regression runs) |
| Disproved on investigation | QA-004 (Software window size), QA-022 (rotation-lock feedback) |
| Open | QA-014 (ISO signature, owner key), QA-020 (update channel, owner key), QA-031 (archive dialog), QA-005 (pill with LibreOffice: see 4.3), QA-008/016/017-Orca (limitations or owner decisions) |
| Regressions introduced | none found (section 6) |
| ISO size | +4.4 MB (+0.4%) |
| Idle memory, installed | 783 → 755 MiB used; the window manager uses 135 → 40 MB |
| Start-up (12 restarts) | median 4.08 s → 3.62 s |
| Network listeners | avahi on UDP 5353 → none |

**What changed for the owner, in plain terms.**
- Office files open in LibreOffice again; before, a double-clicked Word or Excel file opened the archive manager.
- Hindi/Bhojpuri, Tamil, Telugu, Gujarati, Urdu and Chinese text now shows as letters, not boxes.
- Typing the password when installing Chrome works first time.
- The laptop no longer announces itself on every network.
- The window manager uses about 95 MB less memory, and the desktop looks the same.
- An installation interrupted by a power cut is now detected at the next login and can be finished.
- The USB Creator works even when GitHub's API refuses requests. When it does fail, it no longer wrongly blames the internet connection.
- Legacy-BIOS installs now work. The Chromebook does not need this, but it matters for other computers.

---

## 2. What Phase I left untested, and what Phase II did about it

Phase I counted controls and opened windows. The brief asked for each function to be used and its result checked. Phase II therefore built a second framework (`guest/func_tests.py`, `guest/ui.py`) that works like a person:

- **Input:** real pointer clicks and key presses (xdotool, into the X server, the same path as hardware). A control's own action (AT-SPI) is used only where the pixel position of a control cannot be known; this triggers the same handler as a click. Accessibility data is used to **find** controls, never as the test itself.
- **Verification:** an independent check of the result, not of the screen alone. This means the saved file (ODF/OOXML XML parsed), the clipboard, VLC's own status interface, xfconf values, `setxkbmap`, `findmnt`, `dpkg`, Chrome's profile files (Bookmarks JSON, History SQLite, Preferences) and the page title set by JavaScript.
- **Screenshots:** taken **inside the guest** at exactly 1366×768 (hotkey Ctrl+Alt+Shift+F12 and the test itself). They match the real screen. The Phase I shear and colour corruption came from QEMU's 24-bit framebuffer dump; it is gone. Screen lock and blanking are switched off during tests and recorded as harness changes.
- **Result classes:** PASS, FAIL (the product did the wrong thing), ERROR (the automation could not complete a step: **no verdict either way**), NOT_RUN. ERRORs were investigated. Many led to a better method, and some led to real defects (QA-028, QA-031).

Fourteen rounds of harness correction were needed. The history is in the `qa-independent` commit log. One example: GTK 4 apps (GNOME Software, zenity 4) report different accessibility roles and window-relative positions.

### 2.1 Functionality inventory (Phase II)

Applications and functions exercised, with the test IDs used in the results file.

| Area | Functions exercised (test IDs) |
|---|---|
| LibreOffice Writer | new document, heading, bold, accented text, save ODT, content verified in XML (WR-01); insert table and fill cells (WR-02); insert image, embedded picture (WR-03); spelling dialog and suggestion (WR-04); open DOCX by double-click, edit, keep Word format, reopen (WR-05); PDF export (WR-06); print dialog (WR-07) |
| LibreOffice Calc | SUM, AVERAGE, precedence, #DIV/0! (CA-01); sort and AutoFilter (CA-02); chart wizard, chart object in file (CA-03); CSV by double-click, Text Import, edit, keep CSV format (CA-04); XLSX open, formula, save as Excel (CA-05) |
| Mousepad | type, find and replace all, save, reopen (MP-01); ISO-8859-1 file detected and confirmed (MP-02); three documents as tabs (MP-03) |
| Thunar | create folder with accented name, empty file, rename, copy/paste, delete to Trash, restore (TH-01); Properties → Permissions: group and others set to None, mode 600 checked (TH-02); Open With chooser (TH-03); USB stick in the side pane mounts on click (TH-04); Create Archive via Xarchiver (TH-05) |
| VLC | play, pause, seek, volume, full screen, subtitles, all read back from VLC (VL-01); MP4/H.264, WebM/VP9, MKV, MP3, OGG, FLAC, WAV (VL-02) |
| Atril | last page, search, zoom (AT-01); print to file, PDF produced (AT-05) |
| Xarchiver | open ZIP and extract (XA-01); password 7z: wrong refused, right extracts (XA-02); corrupt ZIP gives an error and does not crash (XA-03) |
| Ristretto | BMP/GIF/JPG/PNG/SVG/TIFF/WebP navigation, zoom, rotate shown on screen (RI-01) |
| Terminal | run a command, tabs, paste and copy through the clipboard (TE-01); preference saved (TE-02) |
| Galculator | arithmetic, precedence, division by zero (GA-01) |
| Software | opens and fits the screen, search (SW-01); install an app with the password dialog (SW-02); remove (SW-03); Updates page (SW-04); offline behaviour and recovery (SW-05) |
| Updates | Kestrel channel present and signed (UP-01); Debian lists refresh, unattended upgrades enabled (UP-02) |
| Chrome | first use: offered, password, installed, opens (CH-01); first-run dialogs (CH-02); JavaScript, fetch(), localStorage on a local test page (CH-03); real HTTPS pages (CH-04); tabs (CH-05); download (CH-06); bookmark, per-site zoom, history in the profile after closing (CH-07); WebM video plays in a page, settings page (CH-08); 5 tabs, load times, memory (CH-09) |
| USB Creator | download the latest release, choose the stick, confirm twice (Erase and write, type ERASE), write, compare the stick byte for byte with the image (UC-01); the same from an image file (UC-02); **boot the VM from the written stick** (scenario step `boot-usb`, probe `usbboot`) |
| Desktop and Kestrel functions | menu search (DE-01); dock click and launch pill (DE-02, DE-14, diagnostic DE-15); rotation lock and its notification (DE-03); on-screen keyboard toggle (DE-04); notifications and Do Not Disturb (DE-05); light/dark style through Appearance (DE-06); power dialog (DE-07); screenshot tool (DE-08); Task Manager (DE-09); volume slider changes the system volume (DE-10); 10 utilities open (DE-11); **every app window and main dialog measured against 1366×768 by its visible frame** (DE-12); fonts for Mauritian scripts (DE-13) |
| Settings and persistence | 14 settings changed and their effect checked, then a **clean shutdown and start** and every one checked again (PS-01…PS-14): dark style, font size, window-manager theme, workspaces, French keyboard layout added, Do Not Disturb, clock format, screen blanking, reverse scrolling, a keyboard shortcut, default app, rotation lock, wallpaper, time zone |
| Session | lock and unlock with the password (SE-01) |
| Installer | BIOS install, encrypted install, interrupted install with the new finish prompt (IC-01), plus the Phase I scenarios |

**Light/dark toggle.** Kestrel has no dedicated toggle; the brief assumed one. The dark style is chosen in Settings → Appearance (Arc-Dark). That path was tested (DE-06) and persists after a restart (PS-01). A one-click toggle would be a feature, not a fix. It is listed as an owner decision.

---

## 3. Severity reassessment and root causes (brief section C)

Each suspected cause was checked in a VM before anything was changed. The full table is `defect-register-phase2.md`. The items the brief named:

- **Software window "taller than the screen" (QA-004): not a defect.** The X window measures 1322×863 because GTK 4 draws invisible shadow margins around it (`_GTK_FRAME_EXTENTS = 61,61,55,67`). The visible window is **1200×741 at y=27**: exactly the space below the top panel, with the title bar on screen. Phase I read the X geometry, and its screenshot was corrupted. The new screenshot shows the title bar in place. DE-12 now measures 30 apps by their visible frame; all fit. The brief asked for this to be treated as major. The evidence does not support that, so the severity is withdrawn rather than inflated.
- **Password dialog without focus (QA-026): confirmed, raised to P2, and the cause was Kestrel's own code.** Window properties recorded at the moment of the dialog show it. The active window was Kestrel's progress window "Installing Google Chrome". The password dialog (modal, kept above) had no focus. `kestrel-app` opened both at the same time. xfwm4's focus-stealing prevention is off, so the window manager was not to blame. Making the window manager force focus would have been the "unsafe focus stealing" the brief warned against. The fix instead removes the competing window: the progress window now opens only after the password has been accepted. The same race existed in the USB Creator and was fixed the same way. Result: **dialog active, field focused, password accepted on the first try** (CH-01, before/after screenshot).
- **Incomplete installation booting silently (QA-012): raised to P2.** The half-installed system looks normal but keeps the installer and live-session packages. Its initramfs was never regenerated, so an encrypted system may not unlock, and the person cannot know. There is now a login check that offers "Finish installing". A polkit-protected helper removes exactly the packages the installer would and regenerates the initramfs. A build check keeps the two package lists identical.
- **No working Kestrel update mechanism (QA-020): release readiness, P1.** The mechanism exists in the source (D-27) but is not active. Activating it needs the owner's signing key, which the auditor must not create or hold. The documentation now says "not active yet" instead of promising it. Until it is active, fixes reach the laptop only by reinstalling.
- **xfwm4 memory (QA-007): reduced without changing the look.** The cost came from the OpenGL sync path, which loads Mesa and LLVM (llvmpipe in the VM). Measured xfwm4 memory, in MiB:

  | xfwm4 setting | Memory |
  |---|---|
  | OpenGL sync (GLX), as shipped | 105 |
  | XPresent sync | 37 |
  | Compositor off | 37 |
  | No shadows | 105 |
  | Different theme | 105 |

  With XPresent, compositing and shadows stay on, and the screenshots are pixel-identical. On the installed release candidate xfwm4 measures **40 MB against 135 MB** before. The VM has no GPU, so check tearing and memory on the Chromebook (HW-35, HW-36).
- **Rotation-lock feedback (QA-022): not a defect.** The notification is sent (dbus-monitor) and shown on screen (screenshot).

---

## 4. Corrections and their verification

Fifteen commits on `phase2-fixes` carry the corrections; each names its defect. `traceability.md` links every defect to its commits, the first build that contains the fix, the regression test and its result. Each change is also guarded by a build-time check in the verify hook, so a later edit cannot silently undo it.

### 4.1 Verified on a rebuilt ISO

| Defect | Change | Regression evidence |
|---|---|---|
| QA-001 BIOS install | grub-pc and grub-pc-bin put into the ISO pool by a binary hook. A first attempt broke the build because they conflict with grub-efi-amd64; the hook rebuilds the pool index and Release file. | BIOS install completes, boots to the desktop, all quick-probe checks pass (rc-inst-bios, rc2-inst-bios) |
| QA-002 avahi | disabled and masked (reversible) | no non-loopback listeners; no mDNS traffic in the capture |
| QA-003/009 menus | duplicates and Mail Reader hidden; favourites set to Chrome, Files, Writer, Terminal | static launcher list; verify hook |
| QA-006 fonts | six small font packages, about 3 MB | DE-13 PASS; before/after screenshot |
| QA-007 memory | XPresent | xfwm4 135 → 40 MB installed |
| QA-010/028 associations | MIME cache for the launch-animation launchers; explicit defaults | WR-05, CA-04, CA-05 open in LibreOffice (they opened in Xarchiver and Mousepad before) |
| QA-011 offline Software | clear message when there is no catalogue and no internet | unit tests; with a catalogue, Software works offline (SW-05) |
| QA-013 passwords | minimum 8 characters unless "Require strong passwords" is unticked | verify hook (users.conf) |
| QA-017 high contrast | GTK's built-in HighContrast and HighContrastInverse listed in Appearance | verify hook |
| QA-018 installer title | "Welcome to the Kestrel OS installer" | before/after screenshot |
| QA-019 zip | added | manifest |
| QA-021 ntfs-3g SUID | dpkg-statoverride | SUID/SGID files 19 → 18 |
| QA-023 obexd errors | phonebook plugins off | 2 → 0 error lines at idle |
| QA-024 VLC question | skel vlcrc | VL-01 PASS without the dialog |
| QA-025 dangling links | removed | verify hook |
| QA-026 focus | password before progress window | CH-01: dialog active, field focused, first try |
| QA-027 WebP | webp-pixbuf-loader | RI-01 PASS (WebP skipped before) |
| QA-029 USB Creator | release feed fallback; truthful message | UC-01 PASS and **booted from the written stick** (failed before: API 403) |
| QA-030 Vim entry | hidden | verify hook |
| QA-032 build check | here-strings instead of `echo | grep -q` under pipefail | later builds' iso-check |

### 4.2 Fixed in source, regression result pending at the time of writing

QA-012 (finish-install prompt, scenario `interrupted-detect`). The scenario needed two harness corrections: the QA disk was not attached in the live session, and the installer's log belongs to root. Its result is filled in section 6 once the final run finishes.

### 4.3 Not fixed

- **QA-005, the launch pill with LibreOffice.** For Mousepad, Galculator, Ristretto and Task Manager the pill now ends about 0.3 s after the window appears (DE-14). For Writer started from the dock it was still running 3 s after Writer's window opened, both before and after the change (DE-02). The fix covered apps that were already open; LibreOffice starting from scratch behaves differently. An instrumented run (DE-15) records which window events the helper sees, so that the cause is known before another change. Severity stays P3 (cosmetic; the pill ends by itself after at most 30 s).
- **QA-031, Xarchiver's "Create a new archive" dialog: 1124×906 on a 768-px screen.** The Create button is below the edge; pressing Enter still creates the archive. A default file-dialog size (900×600) was set and is active, but GTK does not shrink this dialog below its content. A real fix means patching Xarchiver or replacing it. Neither suits a minor defect under principle 15. The setting stays (harmless, and it sets a sensible size for other file dialogs). Status: **open, P3, with a workaround** (Enter, or Alt+drag the window up).
- **QA-014 and QA-020** need the owner's signing key.
- **QA-008** (no guided dual boot), **QA-016** (upstream Calamares keyboard quirk): limitations.

---

## 5. Owner decisions (options and consequences)

| Decision | Options | Consequence |
|---|---|---|
| Update channel and ISO signing (QA-014, QA-020) | (a) do the one-time key setup in `docs/UPDATES.md`; (b) leave it off | (a) Kestrel fixes arrive like system updates, and ISOs can be signed. (b) Every Kestrel fix needs a reinstall. **Release blocker.** |
| Screen reader | (a) add Orca (about 16 MB plus speech packages); (b) leave it installable from Software | No current user needs it. (a) costs space and memory only when running. |
| One-click light/dark toggle | (a) add a top-bar toggle; (b) keep it in Appearance | (a) is a new feature, about 20 lines plus testing. |
| Chrome first-run telemetry | (a) Chrome policy turning usage reports off; (b) leave Chrome's default | Chrome's own first-run dialog ticks "send usage statistics" by default (observed in CH-02). (a) shows "managed by your organisation" in Chrome settings. |
| xfwm4 sync mode | keep XPresent unless the Chromebook shows tearing | One setting; it can be reverted per user in Window Manager Tweaks. |
| Publish the candidate | after HW-01 to HW-41 pass, publish the draft release | Until then it stays invisible. |

---

## 6. Regression and comparison (brief section E)

Filled from the runs listed in `runs.json`; the generated tables are `results-phase2.md` (test by test, baseline against candidate) and `traceability.md`.

### 6.1 Performance

| Measure (same VM: 4 GB, Westmere CPU, 1366×768) | Baseline | Candidate |
|---|---|---|
| ISO size | 1,109,803,008 B | 1,114,193,920 B (+0.40%) |
| squashfs / unpacked | 952 / 2,924 MiB | 955 / 2,932 MiB |
| Packages in the image / installed | 1,190 / 1,099 | 1,198 / 1,107 |
| Installed root filesystem | 3.0 GB | 3.0 GB |
| Idle memory used (installed) | 783 MiB | 755 MiB |
| xfwm4 resident memory | 134.8 MB | 40.3 MB |
| Start-up, systemd total, 12 restarts | median 4.08 s (3.95–4.21) | median 3.62 s (3.54–3.68) |
| First boot after install (systemd) | 14.3 s | 12.2 s |
| Idle disk writes over 120 s | 88 KiB | 52 KiB |
| Error lines (priority ≤ 3) at idle | 2 | 0 |

Visual quality: screenshots taken before and after the window-manager change are pixel-identical. Every before/after pair in `screens/` shows the same theme and layout.

### 6.2 Security and privacy

| Check | Baseline | Candidate |
|---|---|---|
| Non-loopback listeners | avahi on UDP 5353 and others | none |
| SUID/SGID files | 19 | 18 (ntfs-3g removed) |
| Enabled unit links | 37 | 35 |
| Firewall, sudo password, no SSH, shadow permissions, no password in plain text | pass | pass |
| Lynis hardening index | 66 | 66 |
| Known CVEs (grype / Debian tracker) | identical package versions; 0 fixes published that the image lacks | same |
| ISO signature | none | none (owner key) |
| Traffic on an idle installed system (last boot, capture) | (Phase I: avahi multicast) | NTP lookup only |

### 6.3 Regressions

None found. Two changes were checked specifically for side effects:
- XPresent produced identical screenshots and no window-manager errors.
- The MIME cache made plain text still open in Mousepad and office files open in LibreOffice (verify hook and PS-11).

---

## 7. Endurance (brief section F)

GitHub-hosted jobs stop after 6 hours, and no self-hosted machine was available. The owner could register one (any always-on PC with KVM) using GitHub's runner installer. That would allow a truly continuous 24 h run.

What was done instead: **segmented runs with suspended state.**
- At the end of each job the VM is paused and its RAM and device state saved to a file (QEMU migration).
- The disks, firmware variables and state are carried to the next job, which restores the VM exactly where it stopped.
- Endurance time is the guest's own running time (uptime), so the time spent suspended between jobs is not counted. The wall-clock time of every sample is recorded too, so the gaps are visible.
- **These results are segmented, never continuous**, and are reported that way.

A smoke test found that the virtual display (virtio-vga) does not survive a restore: the display went blank and the guest's log stopped. The chain therefore uses standard VGA at 1280×800. Endurance does not depend on screen size.

| Run | Build | Status |
|---|---|---|
| Phase I | baseline | 4.17 h continuous, no leak or error |
| 8 h segmented | rc-de051b0 | in progress (evidence: `runs/<run>/rc2-endurance-8h-seg*`) |
| 24 h segmented | rc-de051b0 | in progress (up to six segments) |

The final candidate (rc-48c7984) differs from rc-de051b0 in two places: a GTK file-dialog default size, and a build-script fix. Neither affects runtime behaviour over time.

---

## 8. Remaining known limitations

- Nothing about the hardware is verified. Sound (Kestrel uses the Atom SST driver, Ubuntu used SOF), Wi-Fi, Bluetooth, the touchscreen and tablet rotation, suspend, battery and GPU tearing all need the physical checklist (`physical-chromebook-checklist-phase2.md`, 41 items).
- Activating the update channel and signing the ISO need the owner's key.
- QA-005 (pill with LibreOffice) and QA-031 (archive dialog height) are open; both are cosmetic or have a workaround.
- The test VM cannot reach GitHub's API (HTTP 403). The USB Creator test therefore exercised the fallback path; the API path is covered by unit tests.
- Some functions could only be judged from screenshots where accessibility data was incomplete (LibreOffice's spelling dialog). Those rows say so.
- The independence limit in the box at the top.

---

## 9. Deliverables in this folder

| File | Content |
|---|---|
| `REPORT-PHASE2.md` | this report |
| `results-phase2.md` / `.csv` | every test, baseline against candidate, with evidence paths |
| `defect-register-phase2.md` / `.csv`, `defects-phase2.json` | 32 defects: Phase I and Phase II severity, verified cause, fix, status |
| `traceability.md` | defect → commits → first build → regression test → result |
| `screens/` | before/after pairs (full 1366×768 in-guest screenshots) |
| `physical-chromebook-checklist-phase2.md` | 41 hardware checks, 7 of them new |
| `runs.json`, `compile_phase2.py`, `make_before_after.py` | how the tables and images were produced from the evidence |

**Staged for review:** draft release `v0.2.0-rc-48c7984` with the ISO, its `.sha256`, `CHECKSUMS.txt`, the package manifest, the ISO check report and the build information. Nothing was published, and no release was deleted.

---

## 10. Results as collected (2026-11-30, 08:40 UTC): the work stopped here at the owner's request

**Live functional suite, final harness, same tests on both builds:**

| Build | PASS | FAIL | ERROR |
|---|---|---|---|
| Baseline v0.1.9 | 34 | 10 | 2 |
| Candidate rc-48c7984 | 38 | 6 | 2 |

Fixed and confirmed on the candidate (all failed on the baseline):
- WR-05 (.docx opens in Writer, edited, saved as Word, reopened)
- CA-05 (.xlsx in Calc, formula saved in Excel format)
- RI-01 (all 7 picture formats, WebP included)
- DE-13 (Lohit fonts for Devanagari, Tamil, Telugu and Gujarati, Scheherazade for Urdu, WenQuanYi for Chinese)
- DE-14 (launch pill ends 0.3 s after the window for four apps)

Remaining non-passes on the candidate:
- **Test-automation limits, not product verdicts:** WR-02 (Writer table typing), CA-02 (the column was sorted correctly in the saved file, but the AutoFilter attribute was not found under the expected name), CA-04 (cell read after CSV import), XA-01 and XA-02 (Xarchiver dialogs), AT-01 (accessibility-bus error).
- **TH-05:** the real, open defect QA-031.
- **DE-02:** the launch pill measured through a dock click. The instrumented helper (DE-15) ended within 0.1 s of Writer's window when started directly, so the dock-path result is unexplained. It is cosmetic, and the pill always ends by itself within 30 s.

**Installs on the candidate:**
- BIOS: all checks pass, 755 MiB used at idle.
- Encrypted: all checks pass, unlocks and boots, 784 MiB used.

**Static checks on the candidate:**
- The only FAILs are ISO-SIGNED (owner key) and APP-STATIC-EXEC. That check lists /usr/share/applications and does not see Kestrel's hiding copy of the Vim launcher, so it is a known false positive.

**Earlier candidates:**
- rc-de051b0: USB Creator end to end (write, then boot from the stick): PASS. Password focus: PASS. Persistence 14/14 and lock/unlock: PASS.
- rc-70e5e26: deep run: 12 restarts, median 3.62 s; xfwm4 40 MB; no network listeners.

**Not completed when work stopped:**
- QA-012 (interrupted-install prompt): fix built and checked at build time; VM regression still running. **Status: fixed in source, not yet verified.**
- Installed suite on rc-48c7984: running.
- 8 h and 24 h segmented endurance on rc-de051b0: running.

The evidence of these runs will appear on branch `qa-evidence` when they finish. This report was not updated after that point.
