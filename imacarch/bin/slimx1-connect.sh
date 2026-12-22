#!/bin/bash
# Connect the Slim X1 Bluetooth keyboard after boot. Keeps retrying until it
# connects (e.g. once the USB cable is unplugged after login), then exits.
# Once connected, udev starts kmonad-slim-x1.service.
MAC=CE:FB:38:E4:AD:EF
while true; do
    if bluetoothctl info "$MAC" 2>/dev/null | grep -q 'Connected: yes'; then
        echo "Slim X1 connected"
        exit 0
    fi
    bluetoothctl power on >/dev/null 2>&1
    timeout 10 bluetoothctl connect "$MAC" >/dev/null 2>&1
    sleep 5
done
