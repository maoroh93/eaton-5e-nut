# Eaton 5E UPS with NUT on Bazzite (Fedora 45)

> **AI disclosure:** This repository was written entirely by an AI coding
> agent running **locally** on the author's own machine (a locally served
> LLM, via the `pi` coding-agent harness) — no cloud AI service was used.
> The author directed the work, tested the results on real hardware, and
> reviewed the final configuration.

Working setup for an **Eaton 5E 1500i** UPS (USB `0463:ffff`, HID) monitored
by **Network UPS Tools 2.8.5**, including:

- Fixing the kernel `hid-generic` connect/disconnect reset loop
- Handing the raw USB interface to NUT's `usbhid-ups` driver
- Shutting the PC down **15 seconds after mains loss** (cancelled if mains return)

Tested on Bazzite 45.20261217 (Kinoite/KDE), kernel `7.3.9-ogc1.1.fc45.x86_64`.

> **Secrets:** all passwords in the configs in this repo are replaced with
> `<CHANGE-ME>`. Pick your own monitor password and use the same value in
> `configs/upsd.users` (both users) and the `MONITOR` line in
> `configs/upsmon.conf`.

## The problem

Out of the box the UPS reset itself every ~15–20 s:

```
hid-generic 0003:0463:FFFF.xxxx: usb_submit_urb(ctrl) failed: -1
hid-generic 0003:0463:FFFF.xxxx: timeout initializing reports
usb 5-4: USB disconnect … New USB device found, idVendor=0463, idProduct=ffff
```

Root causes:

1. The kernel has **no `hid-ups` driver** (`CONFIG_HID_UPS` unset), so the
   UPS binds to `hid-generic`, whose report-initialisation URB the UPS
   firmware rejects. The kernel then resets the device, KDE shows
   connect/disconnect notifications, and the loop repeats.
2. Unbinding `hid-generic` **within ~1 s of bind** (before the init URB
   fires) stops the loop; unbinding later does not.
3. `usbhid-ups` also fails (segfault in `nut_libusb_open`) if `usbhid` is
   still bound — the kernel driver wedges the report-descriptor fetch.
   The interface must be handed to libusb driverless.

## How it works now

```
udev (add) ──► unbind usbhid + hid-generic ──► raw USB interface
                                                      │
usbhid-ups ──► libusb ──► upsd (:3558) ──► upsmon ──► upssched (15s timer)
                                                      └─► shutdown -h +0
```

- `udev/99-eaton-5e-usbhid.rules` + `scripts/eaton-5e-unbind-usbhid.sh`:
  unbind `usbhid` as soon as the device enumerates.
- `udev/99-eaton-5e.rules` + `scripts/eaton-5e-unbind.sh`:
  belt-and-braces `hid-generic` unbind on hid `add`.
- `udev/99-eaton-5e-acl.rules`: `dialout`-group access to the device.
- `scripts/eaton-5e-unbind-all.sh`: same unbind, used as `ExecStartPre`
  by the driver service at boot.
- `configs/` — `ups.conf`, `nut.conf`, `upsd.conf`, `upsd.users`,
  `upsmon.conf`, `upssched.conf` (shutdown 15 s after `ONBATT`,
  cancelled on `ONLINE`, immediate on `LOWBATT`).
- `systemd/` — `nut-driver-eaton`, `nut-server-eaton`,
  `nut-monitor-eaton` services.

Two `upsmon` gotchas found the hard way:

- `NOTIFYCMD` is only invoked when the event's `NOTIFYFLAG` includes
  `EXEC` (e.g. `NOTIFYFLAG ONBATT SYSLOG+EXEC`). Without it, `upssched`
  is never called.
- `upsmon` drops privileges to the `nut` user before running
  `NOTIFYCMD`, so `/run/nut` must be group-writable by `dialout`
  (`install -d -m 2775 -o root -g dialout /run/nut` in `ExecStartPre`).

## Installation

### Preferred: normal package install

If `rpm-ostree` layering works on your system:

```sh
sudo rpm-ostree install -y nut nut-client
sudo reboot
```

Then copy `configs/*` to `/etc/ups/` (set the password first),
`udev/*` to `/etc/udev/rules.d/`, `scripts/*` to `/usr/local/sbin/`,
`systemd/*` to `/etc/systemd/system/`, run
`sudo udevadm control --reload-rules && sudo systemctl daemon-reload`,
enable the three services, and start them. (The stock NUT units in
`/usr/lib/systemd/system` can also be used instead of `systemd/` here —
the ones in this repo point at the fallback install path below.)

### Fallback: extracted RPMs (used on this machine)

`rpm-ostree install` failed here: btrfs reported checksum failures on an
ostree content object (`77917f…`, 1 uncorrectable error on scrub), so
layering was impossible. Instead, the Fedora `nut`/`nut-client` RPMs
were extracted to `/usr/local/nut/root` (SELinux-labelled with
`restorecon`) and run via the custom units in `systemd/`. See
`install.sh`, which does the whole fallback install.

## Verify

```sh
LD_LIBRARY_PATH=/usr/local/nut/root/usr/lib64 \
  /usr/local/nut/root/usr/bin/upsc ups@127.0.0.1:3558
```

Expected (values vary):

```
device.model:  5E 1500i
ups.status:    OL
battery.charge: 100
input.voltage: 225.0
output.voltage: 228.0
```

Note: plain `upsc ups` may fail because `localhost` resolves to `::1`
first; use the explicit `ups@127.0.0.1:3558` form (or `ups@[::1]:3558`).

## Shutdown behaviour

- Mains lost → `upsmon` detects `OB` (within ~2 s) → `upssched` starts a
  15 s timer → `upsmon -c fsd` → `shutdown -h +0`.
- Mains returns within 15 s → timer cancelled, no shutdown.
- `LOWBATT` → immediate shutdown.

Test by unplugging the UPS's mains input and watching
`journalctl -u nut-monitor-eaton -f`.

## Layout

```
configs/   /etc/ups/* (passwords redacted)
udev/      /etc/udev/rules.d/99-eaton-5e*.rules
systemd/   /etc/systemd/system/nut-*-eaton.service
scripts/   /usr/local/sbin/eaton-5e-*.sh, nut-upssched-shutdown.sh
install.sh fallback installer (extracted RPMs + configs + units)
```
