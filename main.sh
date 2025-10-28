#!/usr/bin/env bash
set -euo pipefail

echo "==> PS3 (DualShock 3) Bluetooth pairing for Linux (BlueZ + hid_sony)"
need() { command -v "$1" >/dev/null || { echo "Missing: $1"; exit 1; }; }
need bluetoothctl; need lsusb; need systemctl; need modprobe; need grep; need awk

sudo systemctl enable --now bluetooth.service >/dev/null 2>&1 || true
sudo modprobe hid_sony || true

SONY_ID="054c:0268"

echo "==> Schritt 1: Bitte PS3-Controller JETZT per USB anstecken (wir warten, bis er erkannt wird)…"
for i in {1..30}; do
  if lsusb | grep -qi "$SONY_ID"; then
    echo "   -> Sony PS3-Controller via USB erkannt."
    break
  fi
  sleep 1
  if [[ $i -eq 30 ]]; then
    echo "!! Kein PS3-Controller per USB gefunden. Bitte einstecken und Skript neu starten."
    exit 1
  fi
done

echo "==> Kurz warten (Kernel setzt dabei die Host-BT-Adresse in den Controller)…"
sleep 5

echo "==> Schritt 2: USB jetzt abziehen und EINMAL die PS-Taste drücken."
read -p "   Weiter mit [Enter], sobald erledigt… " _

echo "==> Bluetooth vorbereiten…"
bluetoothctl <<EOF >/dev/null
power on
agent on
default-agent
EOF

echo "==> Scanne 12s nach dem Controller…"
bluetoothctl --timeout 12 scan on >/dev/null 2>&1 || true

DEVICE_MAC="$(bluetoothctl devices | grep -Ei 'PLAYSTATION\(R\)3|PLAYSTATION 3|Sixaxis|Sony' | awk '{print $2}' | head -n1)"
if [[ -z "${DEVICE_MAC}" ]]; then
  echo "!! Kein PS3-Controller im Scan gefunden. PS-Taste kurz drücken und erneut ausführen."
  exit 2
fi
echo "   -> Gefunden: ${DEVICE_MAC}"

echo "==> Koppeln…"
bluetoothctl pair "${DEVICE_MAC}" || { echo '!! Pairing fehlgeschlagen.'; exit 3; }

echo "==> Vertrauen setzen…"
bluetoothctl trust "${DEVICE_MAC}" >/dev/null || true

echo "==> Verbinden…"
if ! bluetoothctl connect "${DEVICE_MAC}"; then
  echo "   -> Erneuter Verbindungsversuch…"
  sleep 2
  bluetoothctl connect "${DEVICE_MAC}" || { echo '!! Connect fehlgeschlagen.'; exit 4; }
fi

echo "✅ Verbunden! Eine LED am Controller sollte dauerhaft leuchten."
echo "   Steam: Settings → Controller → PlayStation Configuration Support aktivieren."
echo "   Optionaler Test:  sudo pacman -S joystick && jstest /dev/input/js0"
