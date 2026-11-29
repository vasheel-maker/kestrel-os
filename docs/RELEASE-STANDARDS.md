# Kestrel OS — release standards matrix

What a commercial-grade operating-system release needs, the evidence for each item, and its honest status.
**Met** = done and evidenced. **Partly** = in place with a stated gap. **Open (owner)** = only the owner can do it.
**Open (project)** = engineering work not yet done. A release is "approved for install" when every item marked
*Gate* is Met; items without *Gate* are required before any **commercial distribution**, not for the owner's own
machine.

## Q — Quality and testing

| # | Requirement | Evidence | Status |
|---|---|---|---|
| Q1 *Gate* | Requirements traced to tests | `RTM.md` (35 criteria, evidence per row) | Met |
| Q2 *Gate* | Static analysis on every build | ShellCheck + lint in CI; build stops on any warning | Met |
| Q3 *Gate* | Automated unit tests in CI | 6 suites: sanitiser 21, rotation 12, app installer 16, USB writer 29 (mutation-checked), USB Creator 15, inspection logic 21 | Met |
| Q4 *Gate* | Build-time verification of the image | `0900-verify` hook (drivers, firmware, keyboard, audio, installer config and dependencies, updates, identity) | Met |
| Q5 *Gate* | Image structure checks | `iso-check.sh`, 49 checks incl. offline package pool | Met |
| Q6 *Gate* | Boot test | VM, BIOS + UEFI, 4 GB, N3060-class CPU, screenshots reviewed | Met |
| Q7 *Gate* | **End-to-end installer test, plain and encrypted** | `install-test` workflow: install, restart, log in, blank-NVRAM restart, read-only disk inspection | Met: v0.1.9-pre-588e8ba passed plain (18/18) and encrypted (20/20); four installer blockers found and fixed on the way (DEF-025, 028, 032, 034) |
| Q8 *Gate* | Defect tracking with severity and verification | `RISKS-AND-DEFECTS.md` (DEF-001 to DEF-034) | Met |
| Q9 | Independent code review | Self-review only | Open (project): a second reviewer before commercial release |
| Q10 | Upgrade path tested (release N to N+1) | Update VM test: installed 0.1.9 → kestrel-core t1 → t2 through the channel (tests/update-steps.txt) | In progress, see M2 |

## H — Hardware certification (target: Acer R11 CB5-132T, CYAN)

| # | Requirement | Evidence | Status |
|---|---|---|---|
| H1 *Gate* | Live-USB hardware checks B1–B14 | `RELEASE-CHECKLIST.md` §B; 0.1.4 partly done | Open (owner): retest on the approved build |
| H2 *Gate* | Post-install checks D1–D6 | `RELEASE-CHECKLIST.md` §D | Open (owner) |
| H3 | Other hardware | Not supported; the image targets one model | By design (documented) |

## S — Security

| # | Requirement | Evidence | Status |
|---|---|---|---|
| S1 *Gate* | Security review of everything Kestrel adds | `SECURITY-REVIEW.md` | Met |
| S2 *Gate* | No default passwords, keys or identities baked in | verify hook + installed-disk inspection | Met (re-confirmed by each installer test) |
| S3 *Gate* | Firewall on, minimal network services | ufw enabled; no SSH/mail/sharing | Met |
| S4 *Gate* | Automatic security updates | unattended-upgrades, Flatpak timer, Chrome repo | Met |
| S5 *Gate* | Encrypted install protects its key (CVE-2019-13179) | inspection checks initramfs and key file are root-only | Met (encrypted run on 588e8ba: both 0600) |
| S6 | Signed release artefacts | SHA-256 only (integrity, not authenticity) | Open (owner + project): needs a signing key the owner controls |
| S7 | Vulnerability-reporting route | `SECURITY.md` | Partly: owner must enable private vulnerability reporting on GitHub |
| S8 | Software bill of materials | `.manifest` per release (name + version) | Partly: not in a standard format (SPDX/CycloneDX) |

## R — Reproducibility and supply chain

| # | Requirement | Evidence | Status |
|---|---|---|---|
| R1 *Gate* | Every image traceable to its source | `build-info.txt`, `/etc/kestrel/release` (version, build ID, commit) | Met |
| R2 *Gate* | Integrity of downloads | `CHECKSUMS.txt`, `.sha256`; USB Creator verifies before writing | Met |
| R3 | Pinned package snapshot for release builds | `SNAPSHOT=` supported by `build.sh`, not used yet | Open (project): use for the final release build |
| R4 | Built in a controlled environment | GitHub Actions, Debian 13 container, logs kept | Met |

## L — Legal

| # | Requirement | Evidence | Status |
|---|---|---|---|
| L1 *Gate* | Licences and third-party notices | `LICENSE`, `LICENSING.md` | Met |
| L2 | GPL source made available with the image | Debian sources referenced via the manifest | Open (project): enough for personal use; commercial distribution needs a source archive (`lb config --source true`) |
| L3 | Trademark clearance for "Kestrel OS" | none | Open (owner) |
| L4 | No redistribution of proprietary apps | Chrome/Zoom installed by the user from the vendors | Met |

## U — Documentation and usability

| # | Requirement | Evidence | Status |
|---|---|---|---|
| U1 *Gate* | Installation guide for a non-technical user | `INSTALL-GUIDE.md` (matches the tested installer screens) | Met |
| U2 *Gate* | Recovery and rollback procedure | Recovery stick + backup steps (`INSTALL-GUIDE.md` §1, `RELEASE-CHECKLIST.md` §C) | Met (owner must make the stick) |
| U3 *Gate* | Release notes and known issues | `CHANGELOG.md`, `PRERELEASE-NOTES.md`, `RISKS-AND-DEFECTS.md` | Met |
| U4 | Accessibility | On-screen keyboard at login and in the session; no formal review | Partly |
| U5 | Localisation | English (UK/US) and French | Met for the owner's needs |

## M — Maintenance and support

| # | Requirement | Evidence | Status |
|---|---|---|---|
| M1 *Gate* | Supported base with a known end of life | Debian 13: full security support until 9 Aug 2028, LTS until 30 Jun 2030 | Met |
| M2 | Update channel for Kestrel's own changes | Signed `kestrel-core` apt channel built (D-27, docs/UPDATES.md); 39 unit tests; VM end-to-end test written | In progress: needs the owner's one-time key setup, a passing update VM test and the first publish |
| M3 | Support and end-of-life policy for Kestrel itself | none | Open (owner) |

## Current verdict

**v0.1.9-pre-588e8ba is the release candidate.** Every engineering *Gate* item is Met. Approval for installing
on the Chromebook now depends only on H1 (owner's live-USB checks on this build). H2 follows the install.
Before any commercial distribution, the non-gate Open items (Q9, Q10, S6–S8, R3, L2, L3, M2, M3) must also be closed.
