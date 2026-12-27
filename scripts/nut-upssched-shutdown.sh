#!/bin/sh
# CMDSCRIPT for upssched: force upsmon shutdown (FSD) when the UPS has
# been on battery for >15s (timer) or reports low battery (immediate).
case "$1" in
  onbatt-shutdown)
    logger -t upssched "UPS on battery >15s (or low battery) - forcing shutdown (FSD)"
    LD_LIBRARY_PATH=/usr/local/nut/root/usr/lib64 /usr/local/nut/root/usr/bin/upsmon -c fsd
    ;;
  *)
    logger -t upssched "Unrecognized timer: $1"
    ;;
esac
