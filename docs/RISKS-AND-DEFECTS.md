# Risk register, defect register and known limitations

## Risks

| ID | Risk | Likelihood | Impact | Mitigation | Owner action |
|---|---|---|---|---|---|
| R1 | Internal audio does not work out of the box on Debian 13 (Bay Trail + MAX98090 history: S6, S7) | Medium–High | Critical (mandatory criterion) | Reproduce Lubuntu's working configuration from the report; compare kernel configs; fall back to an Ubuntu-lineage kernel if needed | Run diagnostic; say whether speakers work today |
| R2 | Wi-Fi/BT chipset differs from the Intel 7260 assumption | Medium | High until corrected; cheap to fix | Firmware list driven by `hardware-profile.env`; build fails if expected firmware is missing | Run diagnostic |
| R3 | 2 GB RAM is too little for Firefox plus LibreOffice in real use | High under load | Major (responsiveness) | zram, no background indexers, GNOME Software autostart disabled; measure before promising | Accept realistic targets |
| R4 | Firmware type unknown; legacy SeaBIOS payloads can fail on newer ISOs | Low–Medium | High (no boot) | ISO carries both BIOS and UEFI loaders; no firmware changes without explicit consent | Run diagnostic |
| R5 | MrChromebox lists BANJO as EOL: no future firmware fixes | Certain | Low (accepted) | None needed unless a firmware bug appears | — |
| R6 | First live-build run fails (configuration never executed) | High | Low (iteration cost) | Verify hook and lint; CI log; iterate | Provide a build environment (see README) |
| R7 | Debian's Calamares settings show Debian branding and remove live packages differently than expected | Medium | Minor | Override branding in a later phase; VM install test | — |
| R8 | Bay Trail idle-state freezes. This is a historical issue I know of from memory, not re-verified for kernel 6.12 | Low–Medium | Major if present | Report shows whether Lubuntu uses a C-state workaround; stress test | — |
| R9 | 16 GB eMMC: installed footprint plus updates leaves too little user space | Medium | Moderate | Footprint measured at first build; journal capped; apt cache cleaned | — |
| R10 | One-off distribution creates a maintenance burden (the owner must keep it updated) | Certain | Moderate | Stay on stock Debian packages and kernel so ordinary `apt` updates keep it secure; no custom kernel | Accept |

## Defect register

| ID | Found | Severity | Description | Status | Retest |
|---|---|---|---|---|---|
| DEF-001 | Session 1 | Moderate | Sourcing `hw-diagnose.sh` for unit tests created an output folder (side effect before the test-only exit) | Fixed: identity vars and sanitiser moved above output creation | Tests re-run: 21/21, no stray folder |
| DEF-002 | Session 1 | Moderate | User-session commands used `sudo -u` even when not root, which could stop for a password prompt | Fixed: `ASU` prefix is empty when not root; `sudo -n` when root | Sandbox run OK |
| DEF-003 | Session 1 | Major (security) | Image could have carried a build-time snakeoil TLS key and machine-id shared by every installation | Fixed: removed in `0300` hook, asserted in `0900` hook and `iso-check.sh` | Unexecuted until first build |
| DEF-004 | Session 1 | Moderate | Firmware glob list in the verify hook was subject to pathname expansion | Fixed: `set -f` around list splitting | `sh -n` only |
| DEF-005 | Session 1 | Minor | Two test scripts not executable (caught by `lint.sh`) | Fixed | Lint PASS |
| DEF-006 | Session 1 | Minor | `auto/build` relied on an unconfirmed live-build success message | Fixed: success judged by the ISO's existence | Unexecuted |
| DEF-007 | Owner report | Major (usability) | Launched via "Run in Terminal" without sudo, the window closed on exit so the owner never saw where the report was saved; the report was also incomplete without root | Fixed in v1.1.0: script asks for the password itself (`sudo -v`, then re-runs as root), falls back gracefully, and waits for Enter before closing | Simulated non-root terminal run: prompt shown, fallback works, archive in Home, pause shown |

## Known limitations (current)

- No ISO exists yet. The build has not been executed (see README, "Why no ISO yet").
- The hardware profile is unconfirmed. Audio and keyboard configuration are deliberately not finalised.
- Not yet written: VM installation test, physical test checklist and results form, AppImage integration
  helper, boot splash, Calamares branding, light/dark toggle, French UI review, security assessment, SBOM.
- Network printer discovery is off by design (D-14) and awaits the owner's decision.
- Checksums are integrity-only. Nothing is signed (no signing identity exists).
