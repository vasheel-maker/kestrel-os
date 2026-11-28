**Test build: for trying from a USB stick only. Do not install yet.**

This image has passed automated checks: 42 structural checks, a build-time verification of drivers and
firmware for the Acer Chromebook R11 (CYAN), and a boot test in a virtual machine (BIOS and UEFI, 4 GB RAM).
It has **not** been tested on the real Chromebook, and the installer has not been tested.

What to test from the live USB (nothing on the Chromebook is changed): sound from the speakers (start at
low volume), microphone, headphones, Wi-Fi, Bluetooth, touchpad, touchscreen, screen rotation in tablet
mode, the on-screen keyboard, brightness and volume keys, and suspend (closing the lid).

Files:
- `kestrel-os-…-amd64.iso`: the image to write to a USB stick
- `CHECKSUMS.txt`, `*.sha256`: to check the download is complete and unchanged (integrity only; not signed)
- `iso-check-report.md`: the structural check results
- `build-info.txt`: exactly what this image was built from
- `*.manifest`: every package in the image
