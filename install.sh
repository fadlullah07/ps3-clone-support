#!/usr/bin/env bash
# Install generic support for PS3/PS4-style clones in BlueZ's sixaxis plugin.
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
    echo "Run me with sudo:  sudo ./install.sh" >&2
    exit 1
fi

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
RULE_DST="/etc/udev/rules.d/90-ps3-clone.rules"
INPUT_CONF="/etc/bluetooth/input.conf"
BACKUP="${INPUT_CONF}.ps3clone.bak"
PAIR_DST="/usr/local/bin/ps3-pair"

echo "==> Installing udev rule (match on PS3/PS4 HID IDs, not device names)"
install -Dm644 "${HERE}/90-ps3-clone.rules" "${RULE_DST}"

if [[ -e /etc/udev/rules.d/99-ps3-guohua.rules ]]; then
    echo "    note: 99-ps3-guohua.rules still present (redundant but harmless)"
fi

echo "==> Installing ps3-pair"
install -Dm755 "${HERE}/ps3-pair" "${PAIR_DST}"

changed=0
if [[ -f "${INPUT_CONF}" ]]; then
    echo "==> Allowing unbonded HID connections (ClassicBondedOnly=false)"
    if ! grep -qE '^[[:space:]]*ClassicBondedOnly[[:space:]]*=' "${INPUT_CONF}"; then
        [[ -e "${BACKUP}" ]] || cp -a "${INPUT_CONF}" "${BACKUP}"
        printf '\n# Added by ps3-clone-support: cheap clones connect without bonding\nClassicBondedOnly=false\n' >> "${INPUT_CONF}"
        changed=1
    elif grep -qiE '^[[:space:]]*ClassicBondedOnly[[:space:]]*=[[:space:]]*false' "${INPUT_CONF}"; then
        echo "    already configured"
    else
        [[ -e "${BACKUP}" ]] || cp -a "${INPUT_CONF}" "${BACKUP}"
        sed -i -E 's/^[[:space:]]*ClassicBondedOnly[[:space:]]*=.*/ClassicBondedOnly=false/' "${INPUT_CONF}"
        changed=1
    fi
else
    echo "WARNING: ${INPUT_CONF} not found; is bluez installed?" >&2
fi

echo "==> Reloading udev rules"
udevadm control --reload-rules
udevadm trigger --subsystem-match=hid || true

if [[ ${changed} -eq 1 ]] && systemctl is-active --quiet bluetooth.service; then
    echo "==> Restarting bluetooth.service to apply input.conf"
    systemctl restart bluetooth.service
fi

if ! python3 -c 'import dbus, gi' >/dev/null 2>&1; then
    echo
    echo "WARNING: ps3-pair needs python-dbus and python-gobject:"
    echo "  sudo pacman -S --needed python-dbus python-gobject"
fi

cat <<'EOF'

Done.

Pair a controller (once per controller, or after "bluetoothctl remove"):

  ps3-pair          # as your normal user, then plug in the USB cable

When it says "Cable pairing complete", unplug USB and press the PS button.
Status:  ps3-pair --status
EOF
