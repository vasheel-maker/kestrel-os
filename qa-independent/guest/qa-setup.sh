#!/bin/bash
# Test-session setup (harness change, disposable VMs): no screen lock or blanking
# during automated tests, and Ctrl+Alt+Shift+F12 saves an exact in-guest screenshot.
xfconf-query -c xfce4-screensaver -p /lock/enabled -n -t bool -s false
xfconf-query -c xfce4-screensaver -p /saver/enabled -n -t bool -s false
xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/dpms-enabled -n -t bool -s false
xset s off -dpms 2>/dev/null
xfconf-query -c xfce4-keyboard-shortcuts -p '/commands/custom/<Primary><Shift><Alt>F12' -n -t string -s 'bash /mnt/qa-shot.sh'
# Mousepad asks to restore the previous session after an app is killed between
# tests; the question would sit in front of the next test's window.
gsettings set org.xfce.mousepad.preferences.file session-restore never 2>/dev/null || true
echo "qa-setup: Mousepad session restore off; screen lock and blanking off; screenshot hotkey Ctrl+Alt+Shift+F12 bound"
