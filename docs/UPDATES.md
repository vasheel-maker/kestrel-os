# Kestrel updates

> **Status (0.2.0): the Kestrel channel is not active yet.** Debian, Chrome and Flatpak updates work as
> described below. Kestrel's own updates (row 2) start only after the owner completes the one-time
> setup further down and a build signed with that key is installed. Until then, Kestrel fixes arrive
> only by installing a newer ISO. **Software** shows no "kestrel-core" package in the meantime; that
> is expected, not a fault.

Once set up, Kestrel keeps itself up to date without any typing:

| What | How it updates | Where you see it |
|---|---|---|
| Debian system (security fixes, kernel, LibreOffice…) | Automatically, daily | **Software** app → **Updates** |
| Kestrel's own improvements (fixes, launch animation, tools) | Automatically, daily, from the signed Kestrel channel | **Software** → **Updates**, inside **System Updates** (package "kestrel-core") |
| Chrome | Automatically, from Google's channel | **Software** → **Updates** |
| Zoom and other Flatpak apps | Automatically, daily | **Software** → **Updates** |

To update straight away instead of waiting for the daily run, open **Software**, click **Updates**,
then **Restart & Update…** if anything is listed. Automatic updates skip their run while the laptop is
on battery and catch up once it is plugged in.

---

## One-time setup (owner only, about 10 minutes)

This creates Kestrel's signing key. GitHub uses it to sign each Kestrel update, and your laptop only
accepts updates carrying that signature. You do it once. Laptops installed from later ISOs are set up
automatically.

**Before you start:** be signed in to GitHub in Chrome on the laptop, as the owner of
`vasheel-maker/kestrel-os`. Turn on two-factor sign-in for GitHub if it isn't on already
(GitHub → your photo → Settings → Password and authentication). Anyone who controls that GitHub
account controls what your laptop installs.

1. Open **Terminal** (dock, or Ctrl+Alt+T).
2. Paste this line (right-click → Paste) and press Enter:

   ```
   curl -fsSLo ksu https://raw.githubusercontent.com/vasheel-maker/kestrel-os/main/tools/kestrel-setup-updates && bash ksu
   ```

3. After a few seconds, Chrome opens a GitHub page called **New secret**, and a small Kestrel window
   appears on top. In the GitHub page:
   - in **Name**, type `KESTREL_SIGNING_KEY`
   - click in the big **Secret** box and press **Ctrl+V** (the key is already copied for you)
   - click **Add secret**
4. In the small Kestrel window, click **Done — I added the secret**.
5. Back in Terminal, type your password when asked and press Enter. Nothing appears as you type;
   that is normal.
6. Terminal ends with `Done. Fingerprint: ...`. Send that fingerprint line to the chat, so the
   published key can be checked against it.

That's all. Within an hour of the first Kestrel update being published, your laptop installs it in
the background. From then on, Kestrel updates arrive like any other update.

If something goes wrong (window closed early, wrong page), just run step 2 again. It makes a fresh key
and the new secret replaces the old one (GitHub asks you to update the existing secret instead: same
steps).

---

## How it works (for reviewers)

- **Package.** `kestrel-core` (built by `packaging/build-kestrel-core.sh`) contains Kestrel's system
  files from `config/includes.chroot`, except installer-only, live-only and per-user starter files. Its
  setup script (`packaging/kestrel-core.postinst`) re-applies what the image build does once:
  keyboard map, audio fallback, launch-animation launchers and dock pins, default-browser shim,
  timers, quiet boot. It is safe to run repeatedly. Version: `<VERSION>+<commit count>`.
- **Channel.** A flat apt repository stored as assets of the GitHub release `kestrel-updates`:
  `Packages`, `Release`, `InRelease`/`Release.gpg` (signed), and the newest two packages. Machines
  read it through `/etc/apt/sources.list.d/kestrel.sources` with `Signed-By` limited to the Kestrel key
  (`/usr/share/keyrings/kestrel-archive-keyring.gpg`), so that key can't vouch for Debian's
  repositories and Debian's keys can't vouch for Kestrel's.
- **Publishing is deliberate.** `.github/workflows/publish-updates.yml` runs only when started by
  hand (Actions → publish-updates → Run workflow), after the update VM test has passed. An ordinary
  push to the repository never reaches installed machines.
- **Automatic install.** unattended-upgrades allows origin `Kestrel OS`, label `Kestrel`
  (`/etc/apt/apt.conf.d/52kestrel-unattended-upgrades`). The Software app shows the same updates through
  PackageKit.
- **First install.** Automatic updates only upgrade packages that are already installed. A one-time
  systemd timer (`kestrel-core-bootstrap`) therefore installs `kestrel-core`, retrying every 30 minutes
  until the channel has a package, and then switches itself off.
- **Key handling.** The key is generated on the owner's laptop in a temporary folder, handed to
  GitHub's encrypted secret store through the clipboard, then deleted. gpg's agent is stopped and the
  files are shredded. It never passes through chat, email or the repository. Only the public key is
  kept (`~/kestrel-archive-keyring.asc`, and later `packaging/kestrel-archive-keyring.asc` so new ISOs
  are subscribed from first boot).

## Testing

| Test | What it proves |
|---|---|
| `tests/test_update_repo.sh` (15) | Package contents; repository signature verifies with the public key alone; edited index, other key and swapped package are all rejected |
| `tests/test_setup_updates.sh` (24) | Setup tool, run with stand-ins for the desktop: the key it hands over imports and signs exactly as the workflow does and verifies against the keyring it installs; no private key left behind; refuses to run as root |
| `tests/update-steps.txt` (VM, via install-test) | Installs the published 0.1.9 build, runs the setup tool, receives kestrel-core through the one-time job, receives a newer version through unattended-upgrade and Software → Updates, refuses a channel signed by another key, and the launch animation works after restart |

## Limits

- GitHub hosts the channel. If GitHub is unreachable, updates wait. Nothing breaks.
- Whoever controls the owner's GitHub account, or the signing secret, can ship code that runs as root
  on Kestrel machines. This is true of every update channel. Two-factor sign-in on GitHub is the main
  protection.
- If the secret is lost, run the setup again. Laptops then need the new public key, either from a new
  ISO or by running the setup tool on each laptop.
- Kestrel updates do not change installer-only files, live-session files or existing users' personal
  settings (other than dock pins for the launch animation).
