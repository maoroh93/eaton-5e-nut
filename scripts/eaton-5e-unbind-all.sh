#!/bin/sh
mkdir -p /run/nut
# Wait for Eaton 5E (0463:ffff), then unbind usbhid + hid-generic so
# NUT's usbhid-ups (libusb) can claim it. Polls up to 30s (boot case).
for i in $(seq 1 60); do
  for d in /sys/bus/usb/devices/*; do
    [ "$(cat "$d/idVendor" 2>/dev/null)" = "0463" ] && [ "$(cat "$d/idProduct" 2>/dev/null)" = "ffff" ] || continue
    port=$(basename "$d")
    if [ -e "/sys/bus/usb/devices/$port:1.0/driver" ]; then
      echo "$port:1.0" > /sys/bus/usb/drivers/usbhid/unbind 2>/dev/null
    fi
    for h in /sys/bus/hid/devices/0003:0463:FFFF.*; do
      [ -e "$h/driver" ] && echo "$(basename "$h")" > /sys/bus/hid/drivers/hid-generic/unbind 2>/dev/null
    done
    exit 0
  done
  sleep 0.5
done
exit 0
