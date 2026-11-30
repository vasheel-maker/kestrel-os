# Installing Kestrel OS on the Chromebook — step by step

**This erases everything on the Chromebook**, including the system now installed and your files. Do
sections 1 and 2 first. If anything looks different from this guide, stop and ask before continuing.

Kestrel needs the Chromebook to run **MrChromebox UEFI firmware** (the owner's R11 already does). It
installs in UEFI mode; from 0.2.0 it also installs on legacy-BIOS computers, which matters only for
virtual machines.

You need: the Kestrel USB stick, a **second** USB stick (for the recovery copy), the charger,
and about an hour.

## 1. Before you start (on the system now installed)

1. **Copy your files**: Documents, Pictures, Downloads and anything else you want to keep, to
   the second USB stick, an external drive, or Google Drive. Not to the Kestrel stick.
2. **Export your browser bookmarks** (or check they are synced to your Google account).
3. **Note your Wi-Fi password.**
4. **Make a recovery stick** so you can always get back to a working computer: on Kestrel, open
   **USB Creator** and write a Kestrel stick to the second USB stick, then start the Chromebook
   from it once to check it works.

## 2. Test Kestrel from the USB first

Start from the Kestrel stick and work through section B of `RELEASE-CHECKLIST.md`: Wi-Fi, sound
(start at low volume), microphone, keys, touchpad, touchscreen and rotation, webcam, Bluetooth,
sleep, battery. Install only if they all pass.

## 3. Install

1. **Plug in the charger.**
2. Start from the Kestrel USB stick and choose the first menu entry. Wait for the desktop.
3. **Connect to Wi-Fi** (network icon, top right). Optional: the install works offline.
4. Click **Install Kestrel OS**, the first icon in the dock at the bottom of the screen (the orange Kestrel logo).
5. **Welcome**: language *British English (United Kingdom)* is fine. Click **Next**.
6. **Location**: it starts on **Indian / Mauritius**. Below the map, "numbers and dates" is set
   to *kreol morisien*; if you prefer English dates, click the second **Change…** and choose
   *English (United Kingdom)*. Click **Next**.
7. **Keyboard**: check that **English (US)** is selected — it matches the Chromebook's
   keyboard. Type in the test box at the bottom (try `@` and `"`) to be sure. Click **Next**.
8. **Partitions** — the important one:
   - At the top, **Select storage device** must show the Chromebook's own disk, about
     **29 GiB**, usually named `mmcblk0`. If it shows your USB stick (about the stick's size,
     named `sda`), change it.
   - Click **Erase disk**.
   - Leave the swap setting on **No swap** (Kestrel already uses compressed memory instead).
   - Optional: tick **Encrypt system** if you want your files protected if the laptop is lost,
     and type a passphrase twice. You will type it every time the computer starts (before the
     login screen, and the screen may stay plain for up to a minute while it unlocks). Don't
     lose it: without it your files cannot be recovered.
   - Click **Next**.
9. **Users**: type your name; the login name and computer name fill in by themselves. Choose a
   password — a phrase of at least 12 characters is best — and type it twice. Leave
   "Log in automatically" unticked. Click **Next**.
10. **Summary**: check it says it will **erase** the ~29 GiB disk. Then click **Install**.
11. Wait. The screen shows progress; leave the charger in and don't close the lid.
12. When it says **All done**, keep **Restart now** ticked, click **Done**, and **pull out the
    USB stick** when the screen goes dark.

## 4. First start

1. The Chromebook's start-up screen appears. If you chose encryption, a plain text line says
   *Enter passphrase for hd0,gpt2 (…)*: type your passphrase — **nothing appears as you type**, that
   is normal — and press Enter. It can take up to a minute to unlock.
   Then Kestrel's login screen appears, with your name already selected.
2. Type your password and press Enter (no need to type your name).
3. Connect to Wi-Fi, then work through section D of `RELEASE-CHECKLIST.md`.
4. Optional: open **Terminal** and type `systemd-analyze` to record the start-up time.

## If something goes wrong

- **The installer shows an error**: photograph it. Nothing is lost if the error comes before you
  clicked Install. Restart from the USB stick and send the photo.
- **After installing, the Chromebook doesn't start Kestrel**: start from the Kestrel USB stick
  again and send a photo of what you see. The firmware itself is never touched, so the machine
  can always start from a USB stick.
- **You want the previous system back**: start from the recovery stick and install it.
