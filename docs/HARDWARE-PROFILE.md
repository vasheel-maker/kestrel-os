# Hardware profile: Acer Chromebook N15Q8

**Status: PROVISIONAL.** Nothing in the "Expected" column is confirmed for *this* machine. The
"Confirmed" column is filled in from the report produced by `tools/hw-diagnose.sh`. When every
mandatory row is confirmed, set `PROFILE_STATUS=confirmed` in `config/hardware-profile.env`.

| Component | Expected (source) | Driver / firmware expected | Confirmed |
|---|---|---|---|
| Model / board | Acer Chromebook 15 CB3-531, board BANJO (S1; N15Q8 link unverified) | n/a | ☐ |
| Firmware | MrChromebox RW_LEGACY or UEFI Full ROM (inferred, S2/S4); board EOL | n/a | ☐ |
| CPU | Celeron N2830 (S12) or N2840; Silvermont, 2C/2T, x86_64, SSE4.2, no AVX | `intel_idle`, `intel_pstate`; `intel-microcode` | ☐ |
| RAM | 2 GB (typical for this model; unconfirmed) | n/a | ☐ |
| Storage | 16 GB eMMC (typical; unconfirmed) | `sdhci-acpi`, `mmc_block` | ☐ |
| Graphics | Intel HD (Bay Trail, Gen7) | `i915`; Mesa `crocus`; VA-API `i965` | ☐ |
| Display | 15.6" 1366×768 (S12) | eDP via i915 | ☐ |
| Wi-Fi | Intel Wireless 7260 (assumption) | `iwlwifi`; `iwlwifi-7260-*.ucode` | ☐ |
| Bluetooth | Intel 7260 combo (assumption) | `btusb`/`btintel`; `intel/ibt-*` | ☐ |
| Audio | SST DSP + Maxim MAX98090 codec + TI TS3A227E headset switch (typical for Bay Trail Chromebooks; S6, S8) | SST Atom platform or SOF BYT; machine driver `cht-bsw-max98090` / `byt-max98090`; `intel/fw_sst_0f28.bin`; UCM `chtmax98090` | ☐ |
| Speaker amplifier | Integrated in codec (assumption; no smart-amp evidence found) | none extra | ☐ |
| Keyboard | i8042 AT keyboard, Chromebook top row | `atkbd`; mapping TBD (hwdb or keyd) | ☐ |
| Touchpad | I²C (Elan or Cypress, typical) | `elan_i2c` or `cyapa`; libinput | ☐ |
| Webcam | USB UVC | `uvcvideo` | ☐ |
| SD reader | SDHCI (ACPI) | `sdhci-acpi` | ☐ |
| EC / battery | ChromeOS EC (LPC) | `cros_ec_lpcs`, ACPI battery | ☐ |
| HDMI out | Present on CB3-531 | i915; HDMI audio via `hdmi_lpe_audio` | ☐ |

## What the report must answer before the configuration is finalised

1. Exact DMI identity, and whether the BIOS version string shows MrChromebox, plus boot mode (UEFI or legacy).
2. The real Wi-Fi and Bluetooth PCI/USB IDs. This decides the firmware package list.
3. For audio: the sound card name, which kernel modules are bound, which UCM profile Lubuntu uses, whether
   a Chromebook audio script was ever installed, the kernel config symbols, and whether the speakers
   currently work.
4. Whether Lubuntu uses any kernel command-line workaround (for example a C-state limit).
5. Touchpad driver, and how Lubuntu currently maps the top-row keys.
6. RAM, storage size and eMMC wear indicators (`pre_eol_info`, `life_time`).
