# Trying Kestrel OS from a USB stick (nothing is installed)

This guide is for the Acer Chromebook R11. Trying the system from a USB stick changes **nothing** on the
Chromebook: your current system and files stay exactly as they are. To go back, shut down and remove the
stick.

## What you need

- A USB stick of **4 GB or more**. **Everything on it will be erased**, so copy off anything you need first.
- About 2.5 GB of free space for the download. Your Chromebook's internal drive is almost full, so save the
  download to your **SD card** (the one named KODAK).
- About an hour.

## Part 1: Free some space on the Chromebook (recommended, 5 minutes)

Open a terminal (**Ctrl + Alt + T**), type this, press Enter, and type your password:

```
sudo apt autoremove --purge
```

It asks "Do you want to continue?". Type **Y** and press Enter. This removes old copies of the system core
that are no longer used. Your files are not touched.

## Part 2: Download the system

1. In the web browser, go to **github.com/vasheel-maker/kestrel-os/releases**.
2. Find the entry named **Kestrel OS 0.1.4 test build 4c8c956** (or newer). Ignore the older entries
   0.1.2 and 0.1.3: they cannot log in.
3. Click the file **kestrel-os-0.1.4-202611281403-4c8c9563e3f4-amd64.iso** (1.1 GB).
4. When the browser asks where to save it, choose the **KODAK** SD card.
5. Also download the file ending in **.sha256** to the same place.

**Check the download is complete** (optional but recommended). In the terminal, type `cd ` (with a space
after it), drag the KODAK folder from the file manager into the terminal window, and press Enter. Then type:

```
sha256sum -c *.sha256
```

It should say **OK**. If it says FAILED, download the .iso file again.

## Part 3: Write it to the USB stick

You need a small program called **Disks**. Install it once with:

```
sudo apt install gnome-disk-utility
```

1. Plug in the USB stick.
2. Open the application menu and start **Disks**.
3. In the list on the left, click your **USB stick**. Check the size matches your stick (for example
   "8.0 GB"). **Do not choose the 31 GB "eMMC" drive or the 250 GB SD card.**
4. Click the **⋮** menu (top right), then **Restore Disk Image…**.
5. Choose the **.iso** file from the KODAK card, then click **Start Restoring…** and confirm.
6. Wait until it finishes (a few minutes), then close Disks.

Copying the .iso file onto the stick the normal way does **not** work. It must be "restored" (written) as
above.

## Part 4: Start the Chromebook from the USB stick

1. Leave the USB stick plugged in and **shut down** the Chromebook.
2. Switch it on, and as soon as the logo appears, tap **Esc** repeatedly.
3. A boot menu appears. Choose the entry that mentions **USB** and press Enter.
4. In the Kestrel OS menu, choose the first entry (**Live system**) and press Enter.
5. After about a minute the desktop appears. No password is needed. (If the screen locks while you
   test, the password is **live**.)

If the Chromebook starts your normal system instead, repeat step 2 and tap Esc sooner.

## Part 5: What to test (about 20 minutes)

Write down **works** or **doesn't work** for each:

| # | Test | How |
|---|---|---|
| 1 | Wi-Fi | Click the network icon (top right), choose your network, enter the password |
| 2 | **Speakers** | **First turn the volume LOW.** Play any video in the browser (from 0.1.8: click Google Chrome in the dock, which installs it first); then raise the volume gradually |
| 3 | Headphones | Plug in headphones: sound should move to them |
| 4 | Microphone | Open the menu, search **Volume Control**, open the **Input Devices** tab: the bar should move when you speak |
| 5 | Volume keys | Top-row volume keys change the volume |
| 6 | Brightness keys | Top-row brightness keys change the brightness |
| 7 | Touchpad | Move, tap to click, two-finger scroll |
| 8 | Touchscreen | Tap and scroll with a finger |
| 9 | **Tablet mode** | Fold it into a tablet and turn it: the picture should rotate, and touch should still hit where you tap |
| 10 | On-screen keyboard | Tap the keyboard icon in the top bar |
| 11 | Bluetooth | Click the Bluetooth icon and pair a device, such as headphones or a phone |
| 12 | Webcam | In the browser, open **webcamtests.com** and allow the camera |
| 13 | Sleep | Close the lid, wait 10 seconds, open it: the desktop should return |
| 14 | Battery | The battery icon shows a percentage |

## Part 6: Finish

Shut down from the menu, remove the USB stick, and start the Chromebook normally. Your usual system starts
as before.

Send the list of results back in the chat. If something didn't work, a phone photo of the screen helps.

## Next: installing

Only after every test above passes: follow `INSTALL-GUIDE.md` (backup, recovery stick, then the
installer screens one by one) and tick the gate in `RELEASE-CHECKLIST.md`.
