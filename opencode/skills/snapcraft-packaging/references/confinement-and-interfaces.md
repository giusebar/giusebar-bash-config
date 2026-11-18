# Confinement and Interfaces

## Confinement Levels

| Level | Description | Use Case |
|-------|-------------|----------|
| `strict` | Full sandbox. Access only through declared interfaces. | Production snaps. Required for most Snap Store releases. |
| `devmode` | Sandbox in non-enforcing mode. Violations logged but allowed. | Development and debugging. Cannot be released to stable/candidate. |
| `classic` | No sandbox. Full system access like a traditional package. | IDEs, compilers, system tools. Requires Snap Store approval. |

For `base: core24` and later, `confinement` has no default and must be explicitly set.

```yaml
confinement: strict   # always set explicitly
```

## How Confinement Works

Strict confinement uses multiple Linux security mechanisms:

- **AppArmor profiles**: mandatory access control restricting file access, network, capabilities, and IPC
- **Seccomp filters**: whitelist of allowed system calls
- **Mount namespaces**: the snap sees its own filesystem view with `$SNAP` mounted read-only
- **Cgroups**: resource isolation for daemons

The snap's filesystem view:
- `$SNAP` — read-only, the installed snap contents
- `$SNAP_DATA` (`/var/snap/<name>/current`) — writable, daemon data (root-owned)
- `$SNAP_COMMON` (`/var/snap/<name>/common`) — writable, persists across revisions
- `$SNAP_USER_DATA` (`~/snap/<name>/current`) — writable, per-user data
- `$SNAP_USER_COMMON` (`~/snap/<name>/common`) — writable, per-user, persists across revisions

## Interfaces

Interfaces grant specific permissions. Each interface has a **plug** (consumer) and a **slot** (provider). The system snap provides most slots.

### Common Interfaces

| Interface | Purpose | Auto-connect |
|-----------|---------|-------------|
| `network` | Outbound network access | yes |
| `network-bind` | Listen on ports | yes |
| `network-observe` | Read network config and stats | no |
| `home` | Access non-hidden files in `$HOME` | yes |
| `desktop` | Desktop session integration | yes |
| `desktop-legacy` | Legacy X11/GTK2 desktop integration | yes |
| `x11` | X11 display server access | yes |
| `wayland` | Wayland display server access | yes |
| `opengl` | GPU and OpenGL/Vulkan access | yes |
| `audio-playback` | Play audio | yes |
| `audio-record` | Record audio | no |
| `camera` | Access cameras | no |
| `browser-support` | Chromium/Electron sandbox support | yes (non-sandbox) |
| `cups` | Printing via CUPS | yes |
| `removable-media` | Access `/media`, `/mnt`, `/run/media` | no |
| `raw-usb` | Direct USB device access | no |
| `serial-port` | Serial/UART device access | no |
| `gpio` | GPIO pin access | no |
| `i2c` | I2C bus access | no |
| `spi` | SPI bus access | no |
| `bluetooth-control` | Bluetooth management | no |
| `bluez` | Bluetooth service access | no |
| `network-manager` | NetworkManager control | no |
| `system-observe` | Read system process and state info | no |
| `log-observe` | Read system logs | no |
| `hardware-observe` | Read hardware info | no |
| `mount-observe` | Read mount table | no |
| `process-control` | Send signals to other processes | no |
| `daemon-notify` | `sd_notify` for service readiness and watchdog | no |
| `personal-files` | Access specific dotfiles/directories | no (requires store review) |
| `system-files` | Access specific system paths | no (requires store review) |
| `dbus` | Provide or consume D-Bus services | varies |
| `content` | Share files between snaps | no |

## Declaring Plugs and Slots

### Per-app plugs

```yaml
apps:
  my-app:
    command: bin/my-app
    plugs:
      - home
      - network
      - removable-media
```

### Global plugs (apply to all apps)

```yaml
plugs:
  my-files:
    interface: personal-files
    read:
      - $HOME/.config/my-app
    write:
      - $HOME/.local/share/my-app

apps:
  my-app:
    command: bin/my-app
    plugs: [my-files, network]
```

### Top-level slots (D-Bus example)

```yaml
slots:
  my-app-dbus:
    interface: dbus
    bus: session
    name: com.example.MyApp

apps:
  my-app:
    command: bin/my-app
    slots: [my-app-dbus]
    plugs: [desktop, network]
```

## Content Interface

The content interface lets one snap share files with another. One snap provides a **slot** (the content), another declares a **plug** to consume it.

### Provider snap (slot side)

```yaml
slots:
  shared-data:
    interface: content
    content: my-shared-data
    source:
      read:
        - $SNAP/shared-data
```

### Consumer snap (plug side)

```yaml
plugs:
  shared-data:
    interface: content
    content: my-shared-data
    target: $SNAP/shared-from-provider
    default-provider: provider-snap-name
```

Connect manually if not auto-connected:

```bash
sudo snap connect consumer-snap:shared-data provider-snap:shared-data
```

This is commonly used for sharing themes, libraries, or runtime data between snaps.

## Debugging Confinement Issues

### 1. Start with devmode

Build and install with devmode to get a working baseline:

```bash
# In snapcraft.yaml: confinement: devmode
snapcraft
sudo snap install my-app_*.snap --dangerous --devmode
```

### 2. Install snappy-debug

```bash
sudo snap install snappy-debug
```

### 3. Monitor for denials

In one terminal:

```bash
sudo snappy-debug
```

In another, run your snap and exercise its features. `snappy-debug` will show denied operations and suggest which interfaces to add.

### 4. Manual journal monitoring

```bash
sudo journalctl --since=now -f | grep DENIED
```

Example output:

```
apparmor="DENIED" operation="open" name="/etc/foo.conf" ...
apparmor="DENIED" operation="connect" family="inet" ...
```

### 5. Map denials to interfaces

| Denied operation | Likely interface |
|-----------------|-----------------|
| File access in `$HOME` | `home` |
| Network connect/bind | `network` / `network-bind` |
| `/dev/ttyUSB*` | `serial-port` |
| `/dev/video*` | `camera` |
| `/media/*` | `removable-media` |
| `/sys/class/gpio` | `gpio` |
| Audio device access | `audio-playback` / `audio-record` |

### 6. Switch to strict

Once all interfaces are identified, change `confinement: strict`, rebuild, and test:

```bash
snapcraft
sudo snap install my-app_*.snap --dangerous
# Connect any non-auto-connecting interfaces:
sudo snap connect my-app:removable-media
sudo snap connect my-app:camera
```

### 7. Verify connections

```bash
snap connections my-app
```
