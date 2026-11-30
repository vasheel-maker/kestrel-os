# Trying Kestrel OS from a USB stick (nothing is installed)

This guide is for the Acer Chromebook R11 and applies to Kestrel OS 0.2.0. Trying the system from a USB
stick changes **nothing** on the Chromebook: your current system and files stay exactly as they are. To go back, shut down and remove the
stick.

## Before you start: firmware

Kestrel starts only on a Chromebook running **MrChromebox UEFI firmware** ("UEFI Full ROM"). The owner's
R11 already has it (MrChromebox-2606.1, see `HARDWARE-PROFILE.md`). A Chromebook with the stock ChromeOS
firmware cannot start Kestrel, and changing firmware is outside this guide.

## What you need

- A USB stick of **4 GB or more**. **Everything on it will be erased**, so copy off anything you need first.
- About 1.5 GB of free space for the download (the USB Creator checks this before it starts).
- An internet connection, unless you already have the .iso file.
- About 30 minutes.

## Part 1: Make the stick with the USB Creator (on Kestrel)

1. Plug in the USB stick.
2. Open the application menu, search **USB Creator**, and open it.
3. Choose **Download the latest Kestrel OS** (or **Use an image file** if you already have an .iso),
   then **OK**. The download is checked against its published checksum automatically.
4. Choose your **USB stick** from the list. Check the size matches your stick (for example "8.0 GB").
   The Chromebook's own drive is never offered.
5. Confirm **Erase and write**, type **ERASE** when asked, and enter your password.
6. Wait for **Your USB stick is ready** (a few minutes).

Copying the .iso file onto the stick the normal way does **not** work; the USB Creator writes it
correctly.

**From another computer** (Windows, macOS or Linux): download the .iso and its .sha256 file from
**github.com/vasheel-maker/kestrel-os/releases** (the newest entry that is not marked "draft"), and write
it with balenaEtcher or Rufus in "DD image" mode.

## Part 4: Start the Chromebook from the USB stick

1. Leave the USB stick plugged in and **shut down** the Chromebook.
2. Switch it on, and as soon as the logo appears, tap **Esc** repeatedly.
3. A boot menu appears. Choose the entry that mentions **USB** and press Enter.
4. In the Kestrel OS menu, choose the first entry (**Live system**) and press Enter.
5. After about a minute the desktop appears. No password is needed. (If the screen locks while you
   test, the password is **live**.)

If the Chromebook starts your installed system instead, repeat step 2 and tap Esc sooner.

## Part 5: What to test (about 20 minutes)

Write down **works** or **doesn't work** for each:

| # | Test | How |
|---|---|---|
| 1 | Wi-Fi | Click the network icon (top right), choose your network, enter the password |
| 2 | **Speakers** | **First turn the volume LOW.** Play any video in the browser (click Google Chrome in the dock, which installs it first; needs internet); then raise the volume gradually |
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
