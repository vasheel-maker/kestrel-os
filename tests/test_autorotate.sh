#!/usr/bin/env bash
# Unit test for kestrel-autorotate using stub xrandr/xinput and a recorded
# monitor-sensor transcript. Usage: bash tests/test_autorotate.sh
set -u
here="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$here/../config/includes.chroot/usr/local/bin/kestrel-autorotate"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/cfg" "$T/run"
CALLS="$T/calls.log"

cat > "$T/bin/xrandr" <<STUB
#!/usr/bin/env bash
if [ "\$1" = "--query" ]; then
  echo "Screen 0: minimum 320 x 200, current 1366 x 768"
  echo "eDP-1 connected primary 1366x768+0+0 (normal left inverted right x axis y axis) 256mm x 144mm"
  echo "HDMI-1 disconnected (normal left inverted right x axis y axis)"
else echo "xrandr \$*" >> "$CALLS"; fi
STUB
# Stateful stub: like real xinput, a disabled ("floating") device is listed
# with a "∼ " prefix by --name-only. Found on the real Chromebook (DEF-020).
cat > "$T/bin/xinput" <<STUB
#!/usr/bin/env bash
state="$T/disabled"
if [ "\$1" = "list" ]; then
  echo "Virtual core pointer"; echo "Elan Touchscreen"
  if [ -e "\$state" ]; then echo "∼ Elan Touchpad"; else echo "Elan Touchpad"; fi
  echo "AT Translated Set 2 keyboard"
else
  echo "xinput \$*" >> "$CALLS"
  case "\$1:\$2" in
    "disable:Elan Touchpad") : > "\$state" ;;
    "enable:Elan Touchpad")  rm -f "\$state" ;;
    enable:*|disable:*) echo "unable to find device \$2" >&2; exit 1 ;;
  esac
fi
STUB
printf '#!/bin/sh\nexit 0\n' > "$T/bin/logger"
chmod +x "$T/bin/"*

cat > "$T/sensor.txt" <<'TXT'
    Waiting for iio-sensor-proxy to appear
+++ iio-sensor-proxy appeared
=== Has accelerometer (orientation: normal)
=== No ambient light sensor
    Accelerometer orientation changed: left-up
    Accelerometer orientation changed: left-up
    Accelerometer orientation changed: normal
    Accelerometer orientation changed: bottom-up
    Accelerometer orientation changed: right-up
TXT

run() {
    : > "$CALLS"
    PATH="$T/bin:$PATH" XDG_CONFIG_HOME="$T/cfg" XDG_RUNTIME_DIR="$T/run" \
    KESTREL_SENSOR_CMD="cat $T/sensor.txt" KESTREL_ONESHOT=1 bash "$SCRIPT"
}

pass=0; fail=0
expect() { if grep -qxF -- "$2" "$CALLS"; then pass=$((pass+1)); else echo "FAIL: $1 (missing: $2)"; fail=$((fail+1)); fi; }

run
got="$(grep '^xrandr' "$CALLS" | awk '{print $NF}' | tr '\n' ' ')"
if [ "$got" = "normal left normal inverted right " ]; then pass=$((pass+1)); else echo "FAIL: rotation sequence: '$got'"; fail=$((fail+1)); fi
expect "touch matrix left"     "xinput set-prop Elan Touchscreen Coordinate Transformation Matrix 0 -1 1 1 0 0 0 0 1"
expect "touch matrix inverted" "xinput set-prop Elan Touchscreen Coordinate Transformation Matrix -1 0 1 0 -1 1 0 0 1"
expect "touch matrix right"    "xinput set-prop Elan Touchscreen Coordinate Transformation Matrix 0 1 0 -1 0 1 0 0 1"
expect "touchpad off rotated"  "xinput disable Elan Touchpad"
expect "touchpad on upright"   "xinput enable Elan Touchpad"
if grep -q "AT Translated" "$CALLS"; then echo "FAIL: keyboard touched"; fail=$((fail+1)); else pass=$((pass+1)); fi
if grep -q "∼" "$CALLS"; then echo "FAIL: used a '∼'-prefixed (floating) device name"; fail=$((fail+1)); else pass=$((pass+1)); fi
if [ ! -e "$T/disabled" ] || [ "$(grep '^xrandr' "$CALLS" | tail -n1 | awk '{print $NF}')" != normal ]; then pass=$((pass+1)); else echo "FAIL: touchpad left disabled after returning upright"; fail=$((fail+1)); fi
if [ "$(tail -n1 "$CALLS" | cut -c1-12)" = "xinput disab" ]; then pass=$((pass+1)); else echo "FAIL: final state should leave touchpad off when rotated right: $(tail -n1 "$CALLS")"; fail=$((fail+1)); fi

# Scenario 2: the owner's real sequence (from the Chromebook log): normal, left,
# normal, left, normal. The touchpad must end up enabled.
rm -f "$T/disabled"
printf '=== Has accelerometer (orientation: normal)\n    Accelerometer orientation changed: left-up\n    Accelerometer orientation changed: normal\n    Accelerometer orientation changed: left-up\n    Accelerometer orientation changed: normal\n' > "$T/sensor.txt"
run
if [ ! -e "$T/disabled" ]; then pass=$((pass+1)); else echo "FAIL: real-device sequence left the touchpad disabled"; fail=$((fail+1)); fi

mkdir -p "$T/cfg/kestrel"; : > "$T/cfg/kestrel/rotation-lock"
run
if [ ! -s "$CALLS" ]; then pass=$((pass+1)); else echo "FAIL: rotation lock ignored"; fail=$((fail+1)); fi

echo "autorotate tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
