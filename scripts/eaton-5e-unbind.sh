#!/bin/sh
# Eaton 5E (0463:ffff): hid-generic's report-init URB fails (-1) ~10s after
# bind and the kernel resets the device, causing a connect/disconnect loop.
# Kernel has no hid-ups driver (CONFIG_HID_UPS unset). Unbinding hid-generic
# immediately (before the init URB fires) leaves the raw USB interface for
# NUT's usbhid-ups (libusb) and stops the reset loop.
name="$1"
for i in 1 2 3 4 5 6; do
  if [ -e "/sys/bus/hid/devices/$name/driver" ]; then
    echo "$name" > /sys/bus/hid/drivers/hid-generic/unbind 2>/dev/null && exit 0
  fi
  sleep 0.2
done
exit 0
