#!/bin/sh
# Fallback installer for the Eaton 5E + NUT setup (see README.md).
# Use this only if `rpm-ostree install nut` is unavailable/broken.
# Downloads Fedora nut + nut-client RPMs, extracts them to
# /usr/local/nut/root, installs configs, udev rules, scripts and
# systemd units, enables and starts the services.
#
# Usage:  ./install.sh [password]
#   password: monitor password (defaults to a random one, printed once).
set -eu
cd "$(dirname "$0")"

PW="${1:-$(openssl rand -hex 12)}"
echo "Using monitor password: $PW"
echo "(same value is written to /etc/ups/upsd.users and /etc/ups/upsmon.conf)"

sudo mkdir -p /usr/local/nut/rpms /etc/ups
sudo getent group dialout >/dev/null || sudo groupadd -r dialout
sudo id nut >/dev/null 2>&1 || sudo useradd -r -g dialout -s /sbin/nologin \
    -d /var/lib/nut -c "NUT UPS monitoring" nut

# Download + extract RPMs (Fedora 45, x86_64)
if [ ! -x /usr/local/nut/root/usr/libexec/nut/usbhid-ups ]; then
    sudo dnf -y download --downloaddir=/usr/local/nut/rpms \
        nut-2.8.5-10.fc45.x86_64 nut-client-2.8.5-10.fc45.x86_64
    sudo mkdir -p /usr/local/nut/root
    for r in /usr/local/nut/rpms/nut-*.rpm; do
        (cd /usr/local/nut/root && sudo rpm2cpio "$r" | sudo cpio -idmv --quiet)
    done
    sudo chown -R root:root /usr/local/nut
    sudo restorecon -Rv /usr/local/nut >/dev/null
fi

# Configs (substitute the real password)
sudo sed -E "s/<CHANGE-ME>/$PW/g" configs/upsd.users \
    | sudo install -m 0640 -o root -g dialout /dev/stdin /etc/ups/upsd.users
sudo sed -E "s/<CHANGE-ME>/$PW/g" configs/upsmon.conf \
    | sudo install -m 0640 -o root -g dialout /dev/stdin /etc/ups/upsmon.conf
for f in ups.conf nut.conf upsd.conf upssched.conf; do
    sudo install -m 0644 "configs/$f" "/etc/ups/$f"
done

# udev rules, scripts, systemd units
sudo install -m 0644 udev/*.rules /etc/udev/rules.d/
sudo install -m 0755 scripts/*.sh /usr/local/sbin/
sudo restorecon -v /usr/local/sbin/eaton-5e-*.sh /usr/local/sbin/nut-upssched-shutdown.sh
sudo install -m 0644 systemd/*.service /etc/systemd/system/

sudo udevadm control --reload-rules
sudo systemctl daemon-reload
sudo systemctl enable nut-driver-eaton nut-server-eaton nut-monitor-eaton
sudo systemctl start nut-driver-eaton nut-server-eaton nut-monitor-eaton

sleep 5
sudo systemctl is-active nut-driver-eaton nut-server-eaton nut-monitor-eaton
LD_LIBRARY_PATH=/usr/local/nut/root/usr/lib64 \
    /usr/local/nut/root/usr/bin/upsc ups@127.0.0.1:3558
