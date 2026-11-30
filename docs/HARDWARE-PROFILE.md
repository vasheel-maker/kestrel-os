# Hardware profile: Acer Chromebook R11 (CB5-132T, model N15Q8, board CYAN)

**Status: CONFIRMED** from the owner's hardware report (2026-11-28, script v1.1.0, run as root on
Ubuntu 26.04.1 LTS with the Lubuntu desktop, kernel 7.0.0-44). Session 1 assumed a CB3-531 "BANJO"
(Bay Trail). That was wrong: N15Q8 is the R11, as replacement-part listings confirm.

"Driver / firmware" is what the **working Ubuntu install** binds and loads, read from its kernel log
and sysfs. That is the configuration Kestrel reproduces.

| Component | Confirmed hardware | Driver / firmware in use on Ubuntu | Status on Ubuntu |
|---|---|---|---|
| Model / board | GOOGLE Cyan 1.0 (Acer R11 CB5-132T) | — | — |
| Firmware | coreboot **MrChromebox-2606.1** (14 Jul 2026), **UEFI Full ROM**, 64-bit UEFI boot, 8 MB ROM | GRUB via shim | Works |
| CPU | Celeron **N3060**, Airmont (Braswell), 2C/2T, 0.48–2.48 GHz; SSE4.2, AES-NI, no AVX (x86-64-v2) | `intel_cpufreq` (passive) + schedutil; `intel_idle` (C1–C7S) | Works |
| RAM | **4 GB** DDR3-1600 (2 × 2 GB Hynix HMT425S6CFR6A-PB, reported by DMI as SODIMM) | — | — |
| Storage | **29 GB eMMC** SK Hynix HBG4a2; wear indicators good (pre-EOL 0x01, life 0–10%) | `sdhci-pci`, `mmc_block`; mq-deadline; fstrim weekly | Works; **99% full** |
| SD reader | Braswell SD controller 8086:2296 (a 233 GB exFAT card is inserted) | `sdhci-pci` | Works |
| Graphics | Intel HD Graphics 400 (Braswell, Gen8) 8086:22b1 | `i915`; Xorg modesetting; Mesa **crocus**, OpenGL 4.6 | Works |
| Display | 11.6" **1366×768** eDP (AU Optronics 0x405c), backlight `intel_backlight` (0–921) | i915 | Works |
| Touchscreen | Elan, I²C (ELAN0001) | `elants_i2c` | Detected |
| Touchpad | Elan, I²C (ELAN0000), 103 × 57 mm | `elan_i2c` | Detected |
| Keyboard | AT (i8042); Chromebook top row | `atkbd`; no custom mapping installed | Works (owner) |
| Tablet hardware | 360° hinge; 2 accelerometers via ChromeOS EC; Intel Virtual Buttons | `cros-ec-sensors`, `intel-vbtn` | Detected |
| Wi-Fi | **Intel Dual Band Wireless-AC 7265** 8086:095a (sub 5010), WPA3/SAE capable | `iwlwifi`/`iwlmvm`; `iwlwifi-7265D-29.ucode` | Works (connected) |
| Bluetooth | Intel 8087:0a2a, BT 4.2 | `btusb`/`btintel`; `intel/ibt-hw-37.8.10-fw-1.10.3.11.e.bseq` | Works (controller up) |
| Audio DSP | Braswell LPE 808622A8 | **SOF** (`sof-audio-acpi-intel-byt`), firmware `intel/sof/sof-cht.ri` v2.2.0, topology `intel/sof-tplg/sof-cht-max98090.tplg` | Card created |
| Audio codec | **Maxim MAX98090** (REVID 0x43), I²C 193C9890; speaker amplifier is inside the codec | `snd_soc_max98090`; machine driver `cht-bsw-max98090_ti` | — |
| Headset detect | TI TS3A227E (104C227E) | `snd_soc_ts3a227e` | Jack input present |
| UCM profile | `chtmax98090` → verb HiFi: Speaker, Headphones, Internal Mic, Headset Mic | alsa-ucm-conf 1.2.15.3; PipeWire 1.6.2 + WirePlumber 0.5.13 | Works: speakers, mic, headphones (owner) |
| HDMI audio | Braswell HDMI codec on HDA 8086:2284 | `snd_hda_intel` | Present |
| Webcam | Chicony HD WebCam 04f2:b490 | `uvcvideo` | Detected |
| USB | xHCI 8086:22b5 (USB 2.0 + 3.0 root hubs) | `xhci_pci` | Works |
| EC / battery | ChromeOS EC (LPC); SANYO AC15A3J 3-cell, **69% health**, 305 cycles | `cros_ec_lpcs`, `acpi-battery`, `cros-charge-control` | Works |
| Thermal | coretemp, ChromeOS EC sensors (TMP432); fanless | `thermald` running | Works |
| Suspend | S3 available (`mem_sleep` = deep) | — | Works (owner) |

## Differences from session 1's assumptions that change the build

1. **Audio: Ubuntu uses SOF; Kestrel uses the Atom SST driver.** (Corrected in 0.2.0; this line
   previously said the SST firmware was dropped.) Debian 13's kernels (6.12 and backports 7.3) build the
   Atom SST driver for this DSP and not the SOF Bay Trail/Cherry Trail driver, so the image ships
   `firmware-intel-sound` (`intel/fw_sst_22a8.bin`) and checks for it at build time
   (`config/hardware-profile.env`, D-09). Whether speakers, microphone and jack work with SST on this
   machine is confirmed only by the physical checklist.
2. **Wi-Fi is the 7265, not the 7260.** The required firmware changed to `iwlwifi-7265D-*` and `ibt-hw-37.8*`.
3. **4 GB RAM, 29 GB storage.** Memory pressure is much less severe than planned; storage is roomier.
4. **UEFI Full ROM, current firmware.** No legacy-BIOS path is needed for this machine. It is kept only for VM tests.
5. **It is a convertible with a touchscreen.** That brings new questions (rotation, on-screen keyboard); see D-21.

## Owner's answers (2026-11-28)

On the current Ubuntu install, speakers, microphone, headphone jack, top-row keys and suspend/resume all
**work**. The machine is **sometimes used as a tablet, and that ability must be kept**. Tablet use is
therefore a mandatory requirement (D-21, RTM row 31).

Not yet known: what Ubuntu does today when folded (does the screen rotate? does the keyboard stop
responding?). The physical test will establish this; Kestrel aims to match or exceed it.
