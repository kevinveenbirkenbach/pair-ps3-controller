#!/usr/bin/env bash
set -euo pipefail

echo "==> PS3 (DualShock 3) Bluetooth pairing for Linux (BlueZ + hid_sony)"

require_cmd() { command -v "$1" >/dev/null 2>&1 || { echo "Missing command: $1"; exit 1; }; }
require_cmd bluetoothctl
require_cmd modprobe
require_cmd grep
require_cmd awk
require_cmd sed
require_cmd systemctl

# 1) Start Bluetooth
if ! systemctl is-active --quiet bluetooth.service; then
  echo "==> Enabling & starting bluetooth.service"
  sudo systemctl enable --now bluetooth.service
fi

# 2) Load kernel module for Sony controllers
if ! lsmod | grep -q '^hid_sony'; then
  echo "==> Loading kernel module: hid_sony"
  sudo modprobe hid_sony || { echo "Could not load hid_sony"; exit 1; }
fi

# 3) Optional USB priming hint (helps PS3 controllers learn the host)
echo "==> TIP: Plug the PS3 controller via USB for 5–10s, then unplug."
echo "        Now press the PS button once so it starts broadcasting."
sleep 2

# 4) Turn BT on, set agent, scan briefly
echo "==> Scanning for controller (12s)…"
bluetoothctl --timeout 12 scan on >/dev/null 2>&1 || true

# 5) Try to find the controller’s MAC by common names
DEVICE_MAC="$(
  bluetoothctl devices |
    grep -Ei 'PLAYSTATION\(R\)3 Controller|PLAYSTATION 3 Controller|Sony PLAYSTATION|Sixaxis|Wireless Controller' |
    awk '{print $2}' | head -n1
)"

if [[ -z "${DEVICE_MAC}" ]]; then
  echo "!! No PS3 controller found during scan."
  echo "   - Press the PS button (LEDs blink), run again."
  echo "   - If still failing: connect via USB for 10s, unplug, press PS, run again."
  exit 2
fi

echo "==> Found controller: ${DEVICE_MAC}"

# 6) Make sure controller is visible/pairable
echo "==> Preparing bluetoothctl agent & power on"
bluetoothctl <<EOF >/dev/null
power on
agent on
default-agent
EOF

# 7) Pair, trust, connect
echo "==> Pairing…"
if ! bluetoothctl pair "${DEVICE_MAC}"; then
  echo "!! Pairing failed. Retrying after a short rescan…"
  bluetoothctl --timeout 8 scan on >/dev/null 2>&1 || true
  bluetoothctl pair "${DEVICE_MAC}" || { echo "!! Pair failed again."; exit 3; }
fi

echo "==> Trusting…"
bluetoothctl trust "${DEVICE_MAC}" >/dev/null || true

echo "==> Connecting…"
if ! bluetoothctl connect "${DEVICE_MAC}"; then
  echo "!! Connect failed. Trying once more…"
  sleep 2
  bluetoothctl connect "${DEVICE_MAC}" || { echo "!! Connect failed again."; exit 4; }
fi

echo "✅ Connected! One LED on the controller should stay lit."
echo "   Open Steam → Settings → Controller → enable “PlayStation Configuration Support”."
echo "   To test in terminal:  sudo pacman -S joystick && jstest /dev/input/js0"
