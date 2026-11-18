# Snaps for Ubuntu Core (IoT)

## What is Ubuntu Core?

Ubuntu Core is an all-snap operating system designed for IoT and embedded devices. Every component is a snap:

- **kernel snap** - Linux kernel
- **gadget snap** - Device-specific boot assets and configuration
- **base snap** (e.g., core24) - Root filesystem (minimal Ubuntu 24.04)
- **snapd snap** - The snap daemon itself
- **Application snaps** - Your software

There is no apt, no dpkg, no traditional package management. All software is delivered as snaps.

## Key Differences When Targeting Ubuntu Core

### Strict confinement is mandatory

Ubuntu Core does not support `confinement: classic` or `confinement: devmode` in production. All application snaps must use `confinement: strict`. Plan your interface requirements early.

### Daemons are the primary pattern

Most Ubuntu Core applications run as headless daemons on devices without a display. Define your app as a daemon in `snapcraft.yaml`:

```yaml
apps:
  my-service:
    command: bin/my-service
    daemon: simple
    restart-condition: on-failure
```

Common daemon types: `simple`, `forking`, `oneshot`, `notify`.

### No access to host system packages

Since there is no apt on the device, everything your application needs must be bundled in the snap via `stage-packages`, `build-packages`, or built from source in your parts.

### System resources require interfaces

Hardware and system resources are accessed through snap interfaces. Interfaces are security-mediated connections between a plug (consumer) and a slot (provider, usually snapd or the gadget snap).

## Common IoT Interfaces

| Interface | Use Case |
|---|---|
| `serial-port` | UART communication with serial devices |
| `gpio` | Legacy sysfs GPIO pin access |
| `gpio-chardev` | Modern chardev GPIO API (libgpiod) |
| `i2c` | I2C bus communication (sensors, displays) |
| `spi` | SPI bus communication |
| `raw-usb` | Direct USB device access |
| `bluetooth-control` | Bluetooth hardware control |
| `bluez` | Bluetooth service (BlueZ D-Bus API) |
| `network-manager` | Network configuration via NetworkManager |
| `modem-manager` | Cellular modem management |
| `camera` | Camera device access |
| `hardware-observe` | Read hardware information |
| `log-observe` | Read system logs |
| `mount-observe` | Read mount table |
| `system-observe` | Read system state and process info |
| `can-bus` | CAN bus for automotive/industrial |
| `pwm` | PWM hardware control |
| `iio` | Industrial I/O subsystem sensors |
| `network` | Outbound network access |
| `network-bind` | Listen on network ports |

## Auto-connecting vs Manual Interfaces

Some interfaces auto-connect when a snap is installed (e.g., `network`, `network-bind`). Most hardware interfaces do **not** auto-connect and require either:

- Manual connection by an administrator: `snap connect my-snap:serial-port <slot>`
- A Brand Store assertion granting auto-connection (for dedicated device fleets)

Check which interfaces are connected:

```bash
snap connections my-snap
```

## Testing Snaps for Ubuntu Core

You do not need an Ubuntu Core device to build snaps. Build on a regular Ubuntu desktop or in CI, then deploy to the device.

### Build and transfer

```bash
# On your development machine
snapcraft

# Copy to the device
scp my-iot-sensor_1.0_arm64.snap <user>@<device-ip>:~/
```

### Install on the device

```bash
# On the Ubuntu Core device
sudo snap install --dangerous my-iot-sensor_1.0_arm64.snap
```

The `--dangerous` flag is required for locally-installed snaps that are not from the store (they lack store signatures).

### Connect interfaces

```bash
# List available slots on the device
snap interface serial-port

# Connect your plug to the appropriate slot
sudo snap connect my-iot-sensor:serial-port <gadget-snap>:serial-port-0
```

### Verify

```bash
snap connections my-iot-sensor
snap logs my-iot-sensor
sudo journalctl -u snap.my-iot-sensor.sensor-daemon
```

## Pattern: Daemon with Configure Hook

Use a configure hook to let device administrators set parameters without rebuilding the snap:

```bash
# snap/hooks/configure
#!/bin/sh
INTERVAL="$(snapctl get interval)"
if [ -z "$INTERVAL" ]; then
    INTERVAL=60
    snapctl set interval="$INTERVAL"
fi

# Write config file for the daemon
echo "interval=$INTERVAL" > "$SNAP_DATA/config.env"

# Restart the daemon to pick up changes
snapctl restart my-iot-sensor.sensor-daemon
```

Set configuration on the device:

```bash
sudo snap set my-iot-sensor interval=30
```

## Example: Minimal IoT Sensor Daemon

```yaml
name: my-iot-sensor
base: core24
version: '1.0'
summary: IoT sensor data collector
description: |
  Reads sensor data via I2C and publishes to an MQTT broker.
  Configure the read interval with: snap set my-iot-sensor interval=30
confinement: strict
grade: stable

platforms:
  arm64:
  armhf:
  amd64:

apps:
  sensor-daemon:
    command: bin/sensor-reader
    daemon: simple
    restart-condition: on-failure
    restart-delay: 10s
    plugs:
      - network
      - network-bind
      - i2c
      - log-observe

parts:
  sensor-reader:
    plugin: python
    source: .
    python-packages:
      - paho-mqtt
    stage-packages:
      - python3-smbus
```

## Tips

- **Cross-compilation**: Use `platforms:` to target arm64 or armhf from an amd64 build host. Snapcraft uses QEMU emulation or cross-compilation depending on the plugin.
- **Snap size**: IoT devices may have limited storage. Use `prime:` filters to strip documentation, man pages, and debug symbols.
- **Watchdog**: Use `watchdog-timeout:` in your app definition for hardware watchdog integration on supported devices.
- **Logging**: Prefer structured logging to stdout/stderr. Logs are captured by journald and accessible via `snap logs`.
