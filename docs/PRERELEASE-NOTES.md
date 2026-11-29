**Pre-release build of Kestrel OS for the Acer Chromebook R11 (CB5-132T, board CYAN).**
**Install only a build marked approved in docs/RELEASE-CHECKLIST.md.** Every build can be tried from a USB stick
without changing the Chromebook.

Every build on this page has passed: lint and ShellCheck; unit tests (sanitiser, tablet rotation, app installer,
USB Creator safety and screens, disk-inspection logic); build-time verification inside the image (drivers,
firmware, keyboard map, audio profile, installer configuration, update settings, no baked-in keys); 49 ISO
structure checks; and a boot to the desktop in a virtual machine (BIOS and UEFI, 4 GB RAM, N3060-class CPU).

The end-to-end installer test (install to a blank 29 GB disk, restart, log in; plain and encrypted) runs after
publishing. Its screenshots and disk inspection are attached here as `install-*` and `install-enc-*` files
when it has run. A build without them, or with a FAIL in `install-inspection.txt`, is not approved.

Not covered by any automated test: the Chromebook's own firmware, eMMC, sound chip, sensors, Wi-Fi and
Bluetooth. Those are the owner's live-USB checks (RELEASE-CHECKLIST.md, section B).

Files:
- `kestrel-os-…-amd64.iso`: the image to write to a USB stick
- `CHECKSUMS.txt`, `*.sha256`: SHA-256 of the image (detects damaged downloads; not a signature)
- `iso-check-report.md`: ISO structure results
- `build-info.txt`: exactly what this image was built from
- `*.manifest`: every package and version in the image
- `vm-*.png`: virtual-machine boot screenshots

Source code for the Debian packages in the image: see docs/LICENSING.md.
