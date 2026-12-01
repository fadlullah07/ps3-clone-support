#!/usr/bin/env bash
# Remove the ps3-clone-support files and restore input.conf if we changed it.
set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
    echo "Run me with sudo:  sudo ./uninstall.sh" >&2
    exit 1
fi

RULE_DST="/etc/udev/rules.d/90-ps3-clone.rules"
INPUT_CONF="/etc/bluetooth/input.conf"
BACKUP="${INPUT_CONF}.ps3clone.bak"
changed=0

echo "==> Removing files"
rm -f "${RULE_DST}" /usr/local/bin/ps3-pair

if [[ -f "${BACKUP}" ]]; then
    echo "==> Restoring ${INPUT_CONF} from install-time backup"
    mv -f "${BACKUP}" "${INPUT_CONF}"
    changed=1
elif [[ -f "${INPUT_CONF}" ]] && grep -qF 'Added by ps3-clone-support' "${INPUT_CONF}"; then
    echo "==> Removing the ClassicBondedOnly block added by this kit"
    sed -i '/Added by ps3-clone-support/{N;d}' "${INPUT_CONF}"
    changed=1
else
    echo "    no backup and no installer marker; leaving ${INPUT_CONF} untouched"
fi

if [[ -e /etc/udev/rules.d/99-ps3-guohua.rules ]]; then
    echo "    note: 99-ps3-guohua.rules was not created by this kit; left in place"
fi

echo "==> Reloading udev rules"
udevadm control --reload-rules
udevadm trigger --subsystem-match=hid || true

if [[ ${changed} -eq 1 ]] && systemctl is-active --quiet bluetooth.service; then
    echo "==> Restarting bluetooth.service"
    systemctl restart bluetooth.service
fi

cat <<'EOF'

Done. Devices stored in BlueZ (/var/lib/bluetooth) are untouched.
To forget one too:  bluetoothctl remove <MAC>
EOF
