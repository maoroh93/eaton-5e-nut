#!/bin/sh
# Eaton 5E (0463:ffff): keep usbhid/hid-generic off this device so NUT's
# usbhid-ups (libusb) can claim it. hid-generic's report-init wedges the
# device (descriptor fetch fails, then USB reset loop). Poll briefly for
# the interface to bind, then unbind it before the probe wedges anything.
# $1 = DEVPATH of the usb_device (last component is the port, e.g. 5-4)
name="$(basename "$1"):1.0"  # e.g. 5-4:1.0
for i in $(seq 1 50); do
  if [ -e "/sys/bus/usb/devices/$name/driver" ]; then
    echo "$name" > /sys/bus/usb/drivers/usbhid/unbind 2>/dev/null && exit 0
  fi
  sleep 0.2
done
exit 0
