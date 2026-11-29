# Kestrel OS — security review (0.1.8, 2026-11-29)

Scope: what Kestrel adds or changes on top of Debian 13. Debian's own packages are trusted as
shipped and kept current by automatic updates. Method: reading every Kestrel script, hook and
configuration file; build-time checks inside the image (0900-verify); read-only inspection of a
VM-installed disk (tests/inspect-installed.sh). No penetration testing was done.

## Findings

| Area | Finding | Assessment |
|---|---|---|
| Network services | No SSH server, mail server, file sharing or web server installed. CUPS listens on localhost only and starts on demand. avahi-daemon (pulled in by printing support) answers local-network discovery. | Acceptable. Same exposure as a default Ubuntu desktop. ufw is enabled with incoming traffic denied. |
| Firewall | ufw enabled at build (`ENABLED=yes`), default incoming policy DROP. Checked on the installed disk. | OK |
| Accounts | Installer sets no root password (its setRootPassword option is off); the user gets sudo. Automatic login is off unless the user ticks it. No live-session sudo rule reaches the installed system (the rule is created at live boot, in memory; the installer copies the clean image). Checked on the installed disk. | OK |
| Password strength | The installer requires only a non-empty password (Debian's choice). Kestrel turned off the dictionary check because it blocked every password when no dictionary was present (DEF-025). | Weak passwords are possible. The install guide recommends a passphrase of at least 12 characters. |
| Privileged helpers | `kestrel-install-app` accepts only `chrome` or `zoom`; no URLs or package names from the caller; fixed PATH; must run as root. `kestrel-usb-write` re-checks every safety rule itself, ignores test mode when root, never evaluates device-supplied names. Both run through pkexec with their own polkit actions (`auth_admin_keep` for app installs, `auth_admin` every time for disk writes). | OK. 16 + 29 unit tests; the disk-safety tests were mutation-checked. |
| Downloads | Chrome: Google's .deb over HTTPS from dl.google.com, package name checked, then Google's signed apt repository for updates. Zoom: Flathub (signed). Kestrel ISO in USB Creator: SHA-256 from the same GitHub release, over HTTPS. | Trust rests on HTTPS and the vendors. The ISO checksum comes from the same place as the ISO, so it detects damage, not a compromised GitHub account. |
| Updates | Debian security and stable updates, trixie-updates, Chrome and Flatpak apps install automatically, daily. | OK. Kestrel's own changes still need a new ISO (no Kestrel repository yet). |
| Baked-in secrets | No TLS snakeoil key, SSH host keys or machine-id in the image; private-key pattern scan at build. Checked on the installed disk. | OK |
| Firmware | Kestrel never writes firmware or write-protect settings. | OK (brief requirement) |
| Disk encryption | Offered by the installer (checkbox), off by default. | Owner's decision. Recommended if work documents are kept on the laptop. |
| Live session | Live user has passwordless sudo (Debian live default). The installer starts without a password. | Expected for a live USB: anyone holding the stick has full control of the live session, not of an installed system. |

## Open items
- Kestrel update channel (D-27): signed apt repository with a source-scoped keyring; publishing is manual and done after
  testing. The owner's GitHub account and the signing secret become root-level trust anchors; two-factor sign-in on
  GitHub is the main protection (docs/UPDATES.md). In progress until the first publish.
- GRUB's EFI binary on the EFI partition is not refreshed by package updates (no `grub-efi-amd64`
  package installed; the installer runs grub-install once). Low risk on this machine (no Secure Boot).
  To review together with the update channel.
- avahi-daemon could be removed if printer discovery isn't wanted.
