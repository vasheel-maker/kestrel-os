#!/usr/bin/env bash
# Unit tests for the sanitise() function in tools/hw-diagnose.sh.
# Usage: bash tests/test_sanitise.sh      (exit 0 = all passed)
set -u
here="$(cd "$(dirname "$0")" && pwd)"

# Variables below are read by sanitise() in the sourced script.
# shellcheck disable=SC2034
HW_SOURCE_ONLY=1
# shellcheck source=../tools/hw-diagnose.sh
. "$here/../tools/hw-diagnose.sh"
HOST_NAME="examplehost-cb15"
# shellcheck disable=SC2034
REAL_USER="jdoe42"

pass=0; fail=0
check() { # name input must_not_contain must_contain
    local out; out="$(printf '%s\n' "$2" | sanitise)"
    if [[ -n "$3" && "$out" == *"$3"* ]]; then
        echo "FAIL: $1 -> leaked '$3' in: $out"; fail=$((fail+1)); return
    fi
    if [[ -n "$4" && "$out" != *"$4"* ]]; then
        echo "FAIL: $1 -> expected '$4' in: $out"; fail=$((fail+1)); return
    fi
    pass=$((pass+1))
}

check "MAC colon"      "link/ether a4:5e:60:c2:11:9f brd ff:ff:ff:ff:ff:ff" "a4:5e:60" "XX:XX:XX:XX:XX:XX"
check "MAC dash"       "BD Address: A4-5E-60-C2-11-9F" "A4-5E-60" "XX:XX"
check "UUID bare"      "PARTITION 0b7e2f2a-1c3d-4e5f-9a8b-7c6d5e4f3a2b /" "0b7e2f2a" "<UUID>"
check "UUID key"       "UUID=0b7e2f2a-1c3d-4e5f-9a8b-7c6d5e4f3a2b /" "0b7e2f2a" "REDACTED"
check "DMI serial"     "	Serial Number: NXMZ7EK0015102AB7600" "NXMZ7EK" "<REDACTED>"
check "Asset tag"      "	Asset Tag: ACME-1234" "ACME-1234" "<REDACTED>"
check "USB serial"     "usb 1-1: SerialNumber: 0123456789AB" "0123456789AB" "<REDACTED>"
check "Battery serial" "POWER_SUPPLY_SERIAL_NUMBER=21345" "21345" "<REDACTED>"
check "upower serial"  "    serial:               1234ABC" "1234ABC" "<REDACTED>"
check "SSID quoted"    "wlp1s0: Trying to associate with SSID 'MyHomeNet 5G'" "MyHomeNet" "<SSID>"
check "SSID equals"    "ssid=OfficeWiFi freq=2437" "OfficeWiFi" "<SSID>"
check "ESSID"          "ESSID:\"CafeNet\"" "CafeNet" "<SSID>"
check "root= cmdline"  "BOOT_IMAGE=/vmlinuz root=UUID=abcd quiet splash" "root=UUID" "root=<REDACTED>"
check "hostname"       "Linux examplehost-cb15 6.8.0-49-generic" "examplehost-cb15" "<HOSTNAME>"
check "user home"      "/home/jdoe42/.asoundrc" "jdoe42" "/home/<USER>"
check "machine id"     "Machine ID: 3f6a9c0d2b1e4f5a8c7d6e5f4a3b2c1d" "3f6a9c0d" "<ID>"
check "keep versions"  "linux-image-6.8.0-49-generic 6.8.0-49.49" "" "6.8.0-49.49"
check "keep pci ids"   "00:1b.0 Audio device [0403]: Intel Corporation [8086:0f04]" "" "[8086:0f04]"
check "keep serial8250" "serial8250: ttyS0 at I/O 0x3f8" "" "serial8250: ttyS0"
check "keep codec"     "max98090 i2c-193C9890:00: MAX98091 REVID=0x51" "" "MAX98091 REVID=0x51"

# Generic hostnames must not be replaced (would corrupt package names).
# shellcheck disable=SC2034
HOST_NAME="lubuntu"
check "generic host kept" "ii lubuntu-desktop 24.04" "<HOSTNAME>" "lubuntu-desktop"

echo "sanitise tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
