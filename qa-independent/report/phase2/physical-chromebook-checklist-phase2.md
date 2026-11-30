# Physical validation checklist (Phase II) — Acer Chromebook R11 (CB5-132T, board CYAN)

**Build to test:** Kestrel OS 0.2.0 release candidate (draft release `v0.2.0-rc-…`, staged for review). Phase II added HW-35 to HW-41: they check changes made in Phase II that a virtual machine cannot confirm.

**Non-destructive.** Every test below runs from the **live USB** or on an already installed Kestrel,
and changes nothing on the firmware. Never open the firmware's write-protect screw, never run firmware
update or flashing tools, and never use "Erase disk" in the installer during these tests.

Everything here **cannot** be proven in a virtual machine. Until each line has a result from the real
laptop, the matching audit test stays **HARDWARE VALIDATION REQUIRED**.

How to record: for each line write **PASS**, **FAIL** (with a phone photo of the screen) or **N/A**, plus
the date and the Kestrel build (Terminal: `cat /etc/kestrel/release`).

A few lines ask for a Terminal command. Open Terminal with **Ctrl+Alt+T**. Copy the output or photograph it.

| ID | Area | Steps | Expected result |
|---|---|---|---|
| HW-01 | Boot from USB | Power on, tap **Esc** at the logo, choose the USB entry, then "Live system" | Kestrel desktop within about 2 minutes; no error text left on screen |
| HW-02 | Boot splash | Watch the screen between the firmware logo and the desktop/login | Kestrel splash (no flicker storms, no text scroll longer than a moment) |
| HW-03 | Display | Look at text and icons | Sharp, 1366×768, nothing cut off at the edges. `xrandr | grep '*'` shows 1366x768 |
| HW-04 | Graphics acceleration | `glxinfo -B | grep -E 'renderer|direct'` (if missing: skip) | "direct rendering: Yes", renderer mentions Intel HD Graphics 400 / Mesa, not llvmpipe |
| HW-05 | eMMC detected | `lsblk -o NAME,SIZE,MODEL` | `mmcblk0` about 29 GB listed |
| HW-06 | SD card | Insert an SD card with a file on it | It appears in the file manager; the file opens; "Eject" works |
| HW-07 | Wi-Fi | Network icon (top right) → your network → password | Connects; a web page loads; reconnects after toggling Wi-Fi off/on |
| HW-08 | Wi-Fi after sleep | After HW-21, check the network icon and load a page | Reconnected within about 15 s |
| HW-09 | Bluetooth adapter | Bluetooth icon (top right) | Adapter shown and can be switched on |
| HW-10 | Bluetooth pairing | Pair a phone or headphones | Pairs; for headphones, sound plays through them |
| HW-11 | Speakers | **Volume low first.** Play `/usr/share/sounds` or any video | Sound from both speakers, no crackling; volume keys change it |
| HW-12 | Headphone jack | Plug in wired headphones while playing | Sound moves to headphones; unplug → back to speakers |
| HW-13 | Internal microphone | Menu → Volume Control → Input Devices | Level bar moves when you speak |
| HW-14 | Headset microphone | Plug in a headset with a mic | Input switches to the headset mic; bar moves |
| HW-15 | Webcam | Install/open Chrome → webcamtests.com (or `cheese` if present) | Live picture appears |
| HW-16 | Touchpad | Move, tap to click, two-finger scroll, two-finger tap (right-click) | All work |
| HW-17 | Touchscreen | Tap icons, scroll a page with a finger | Taps land where you touch |
| HW-18 | Keyboard | Type in Mousepad: letters, `@ " # \| ~` | Characters match the keys (US layout) |
| HW-19 | Top-row keys | Back, refresh, full screen, overview, brightness −/+, mute, volume −/+ | Brightness and volume keys work; others do something sensible or nothing harmful |
| HW-20 | Search key | Press the search key (where Caps Lock usually is) | Opens the app menu/search (or documented behaviour) |
| HW-21 | Lid close / suspend | Close lid 10 s, open | Desktop returns (lock screen with password on an installed system); no crash |
| HW-22 | Suspend from menu | Menu → Log Out → Suspend; press a key or the power button | Resumes to the session |
| HW-23 | Power button | Press the power button briefly | The Log out / Restart / Shut Down dialog appears (as in the VM) |
| HW-24 | Battery | Battery icon; unplug and replug the charger | Percentage shown; charging indicator changes within about 10 s |
| HW-25 | Battery drain | Note % after 1 h of light use with screen on | Recorded (no pass/fail; for the performance report) |
| HW-26 | Tablet mode | Fold to tablet, rotate to each of 4 orientations | Picture rotates; touch still hits where you tap; keyboard and touchpad ignore input while folded |
| HW-27 | Back to laptop | Unfold | Normal orientation; touchpad works again |
| HW-28 | Rotation lock | Top-bar rotation-lock toggle, then rotate | Rotation stops while locked |
| HW-29 | On-screen keyboard | Top-bar keyboard icon in tablet mode | Keyboard appears, types into a text box, hides again |
| HW-30 | Thermal | 10 min of video playback; touch the underside | Warm, not hot; `sensors` (if installed) under 85 °C |
| HW-31 | Start-up time (installed) | `systemd-analyze` after a normal start | Recorded; project target ≤ 30 s |
| HW-32 | Shutdown | Menu → Log Out → Shut Down | Powers off fully within 30 s |
| HW-33 | USB Creator | Kestrel USB Creator → write to a spare stick | The new stick boots (HW-01) |
| HW-34 | External display (optional) | If an HDMI/USB-C adapter is available | Image appears; can be arranged in Display settings |
| HW-35 | Window smoothness (QA-007 change) | Drag a window quickly in circles; play a video full screen for 1 min | No tearing lines and no stutter. Phase II switched the window manager to XPresent to save memory; if tearing appears, report it (it can be switched back) |
| HW-36 | Window-manager memory | `ps -C xfwm4 -o rss=` (divide by 1024 for MiB) | Recorded. The VM measured 37 MiB with the change, 105 MiB without; the Chromebook's Intel GPU may differ |
| HW-37 | Password dialog focus (QA-026) | Installed system: click Google Chrome in the dock (if not yet installed), Install, then type the password **without clicking** and press Enter | Installation starts; the password went into the dialog |
| HW-38 | Audio driver | `cat /proc/asound/cards` and `dmesg | grep -iE 'sst|max98090'` | A card for the MAX98090 codec is listed (Kestrel uses the Atom SST driver, Ubuntu used SOF); HW-11 to HW-14 decide whether sound works |
| HW-39 | Scripts on screen (QA-006) | Open Mousepad and paste: नमस्ते · வணக்கம் · నమస్కారం · નમસ્તે · ہیلو · 你好 | Every script shows letters, no empty boxes |
| HW-40 | Office files (QA-028) | Double-click a .docx and a .xlsx in the file manager | They open in LibreOffice Writer and Calc |
| HW-41 | Start-up and memory after install | `systemd-analyze`; `free -m` 2 minutes after login with nothing open | Recorded (VM: about 14.7 s and about 765 MiB used) |

## What to send back

The filled table, photos of any FAIL, and the output of:

```
cat /etc/kestrel/release; uname -r; systemd-analyze; journalctl -b -p 3 --no-pager | tail -40
```

These logs contain no passwords or Wi-Fi keys.
