# ps3-clone-support

Make cheap "PS3" controllers work over **Bluetooth** on Linux by using
BlueZ's built-in `sixaxis` cable-pairing plugin.

Tested on Arch Linux (bluez 5.87) and Debian 13 (bluez 5.82) with a
`054c:0268` clone sold as "GUO HUA PS3 GamePad" /
"PLAYSTATION(R)3Controller-ghic".

## Why this is needed

BlueZ's `sixaxis` plugin performs *cable pairing*: it writes your adapter's
Bluetooth address into the controller over USB and injects the PS3 HID SDP
record and PnP ID. Without that, cheap clones cannot connect over Bluetooth
at all.

BlueZ 5.87+ also exposes the result as the `CablePairing` property. Debian
12 (bluez 5.66) and Debian 13 (bluez 5.82) predate that property: there a
successful setup is visible as the device staying in BlueZ (and being
`Trusted`), not as `CablePairing: yes`. Not trusting and persisting the
device matters: a later USB plug while no agent is running makes `sixaxis`
tear the device down again.

The plugin only acts on devices matching its whitelist
(`profiles/input/sixaxis.h`):

| Name                        | VID:PID     |
|-----------------------------|-------------|
| Sony PLAYSTATION(R)3 Controller | 054c:0268 |
| SHANWAN PS3 GamePad         | 054c:0268   |
| Navigation Controller       | 054c:042f   |
| Wireless Controller (DS4)   | 054c:05c4 / 054c:09cc |

Most clones report the right USB ID (`054c:0268`) but their own name, so
they are ignored. This kit renames the HID name via udev, matching on
`HID_ID` so it works for **any** PS3-protocol clone rather than one model.

Two more pieces are required:

1. `ClassicBondedOnly=false` in `/etc/bluetooth/input.conf` — clones often
   connect without ever bonding (`Paired: no`, `Bonded: no`), and BlueZ
   rejects unbonded HID connections by default.
2. A Bluetooth **agent** during cable pairing — BlueZ aborts with
   `Authentication attempt without agent` otherwise. This kit ships
   `ps3-pair`, which runs one only while you are pairing.

## Dependencies

Everything comes from the normal distribution repositories.

Arch Linux:

```bash
sudo pacman -S --needed bluez python-dbus python-gobject
```

Debian 12/13 and Ubuntu:

```bash
sudo apt install bluez python3-dbus python3-gi
```

Optional: `evtest` for testing, `bluez-tools` (`bt-agent`) if you prefer it
over `ps3-pair`.

Both Debian 12 (bluez 5.66) and Debian 13 (bluez 5.82) build the `sixaxis`
plugin into `bluetoothd` with the `SHANWAN PS3 GamePad` whitelist entry, and
both ship `/etc/bluetooth/input.conf` and `bluetoothctl`.

Distro notes:

- Debian ships the line commented as `#ClassicBondedOnly=true`; `install.sh`
  appends an uncommented `ClassicBondedOnly=false`, which wins.
- Debian's daemon lives at `/usr/libexec/bluetooth/bluetoothd`; this kit does
  not reference the binary path, only the service and D-Bus.
- `ps3-pair` needs the *system* Python. If `python3` on your `PATH` is a
  pyenv/conda interpreter, run it explicitly:
  `/usr/bin/python3 /usr/local/bin/ps3-pair`.
- On bluez older than 5.87 there is no `CablePairing` property.
  `ps3-pair` detects that and instead waits for the device to persist after
  the sixaxis authorization, then sets `Trusted=true`. You can check the
  result with `ps3-pair --status`; it prints
  `CablePairing=n/a (BlueZ < 5.87) Trusted=yes`.

## Install

```bash
sudo ./install.sh
```

Installs:

- `/etc/udev/rules.d/90-ps3-clone.rules`
- `/usr/local/bin/ps3-pair`
- sets `ClassicBondedOnly=false` in `/etc/bluetooth/input.conf`
  (backs it up to `input.conf.ps3clone.bak`, restores it on uninstall)

## Pair a controller

Run as your normal desktop user, then plug the controller in with a USB
**data** cable:

```bash
ps3-pair
```

You should see `Cable pairing complete`. Then unplug USB and press the PS
button. Check state with:

```bash
ps3-pair --status
```

Useful flags:

- `--force` — remove matching controllers from BlueZ first, then re-pair
  (use this if a previous setup failed and BlueZ now refuses the device as
  `unknown device`)
- `--timeout N` — change the wait (default 180 s)

## Verify

```bash
bluetoothctl info <MAC> | grep -E 'Name|Trusted|Paired|Bonded|CablePairing|Modalias'
```

Expected on bluez 5.87+: `CablePairing: yes`. On older bluez there is no
such property; expect `Trusted: yes` and the device staying in
`bluetoothctl devices`. In both cases `Modalias` should be
`usb:v054Cp0268d0000` (native PS3 identity, not `v054Cp05C4`). The kernel
should bind `hid-sony`:

```bash
journalctl -k | grep -i sony
# sony 0005:054C:0268....: input,hidrawX: BLUETOOTH HID ... Joystick
```

## Limits

- The udev rule can only supply a name. The controller must report a
  VID:PID the plugin knows (`054c:0268` for PS3 pads, `054c:05c4`/`09cc`
  for DS4 clones) and must speak the real PS3/DS4 cable-pairing protocol.
  A pad with different IDs cannot be fixed this way.
- Some clones emulate a DualShock 4 over Bluetooth instead of a PS3 pad.
  In that case expect touchpad/motion-sensor nodes and harmless kernel
  messages about failed feature reports; cable pairing via the DS4 entry
  is the only path for those.
- For DS4 clones, cable pairing needs feature reports `0x12`/`0x13`.
  Incomplete clones may time out during setup.

## Uninstall

```bash
sudo ./uninstall.sh
```

Does not delete devices already stored under `/var/lib/bluetooth`.
