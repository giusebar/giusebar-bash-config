# Porting Checklist

Step-by-step guide for packaging an existing project as a snap.

## Checklist

### 1. Identify the build system

Look for these files in the project root:

| File | Build System | Plugin |
|------|-------------|--------|
| `Makefile` / `GNUmakefile` | Make | `make` |
| `CMakeLists.txt` | CMake | `cmake` |
| `configure.ac` / `configure` | Autotools | `autotools` |
| `meson.build` | Meson | `meson` |
| `setup.py` / `setup.cfg` / `pyproject.toml` (setuptools) | pip/setuptools | `python` |
| `pyproject.toml` (Poetry) | Poetry | `poetry` |
| `pyproject.toml` (uv) | uv | `uv` |
| `go.mod` | Go modules | `go` |
| `Cargo.toml` | Cargo | `rust` |
| `package.json` | npm | `npm` |
| `pom.xml` | Maven | `maven` |
| `build.gradle` / `build.gradle.kts` | Gradle | `gradle` |
| `*.csproj` / `*.sln` | .NET | `dotnet` |
| Pre-built binary | n/a | `dump` |

### 2. Select the plugin

See `plugin-selection-guide.md` for detailed configuration per plugin.

### 3. Map build dependencies

Find what the project needs to compile. These go in `build-packages`:

```bash
# Check the project's install docs, CI config, or Dockerfile
# Common patterns:
build-packages:
  - gcc
  - g++
  - make
  - pkg-config
  - libssl-dev      # for -dev versions of libraries
```

### 4. Map runtime dependencies

Find shared libraries the built binary links against. These go in `stage-packages`:

```bash
# After building locally:
ldd ./build/my-app | grep "=> /"
# Map each .so to an Ubuntu package:
dpkg -S libssl.so.3
# Result: libssl3t64 -> add to stage-packages
```

### 5. Identify fixed file paths

Does the app read from hardcoded paths like `/etc/my-app/config.yaml` or `/usr/share/my-app/`?

Solutions:
- **Layouts** (preferred): map system paths into the snap

```yaml
layout:
  /etc/my-app:
    bind: $SNAP_DATA/etc/my-app
  /usr/share/my-app:
    symlink: $SNAP/usr/share/my-app
```

- **organize**: move files within the snap to match expected paths
- **Patches/env vars**: modify the app to read `$SNAP` or `$SNAP_DATA` paths

### 6. Identify runtime resources

- **Config files**: ship defaults in `$SNAP`, write runtime config to `$SNAP_DATA`
- **Data directories**: use `$SNAP_DATA` (daemon) or `$SNAP_USER_DATA` (user app)
- **Unix sockets**: place in `$SNAP_DATA` or `$SNAP_COMMON`
- **D-Bus services**: declare a `dbus` slot with the bus name
- **Temp files**: `$SNAP_DATA/tmp` or use `TMPDIR` environment variable

### 7. Choose initial confinement

Start with `devmode` to get the snap working without sandbox restrictions:

```yaml
confinement: devmode
```

### 8. Select interfaces

Based on what the app needs:

| App needs... | Interface |
|--------------|-----------|
| Outbound network | `network` |
| Listen on ports | `network-bind` |
| Read user files | `home` |
| Desktop GUI | `desktop`, `x11`, `wayland`, `opengl` |
| Play audio | `audio-playback` |
| USB devices | `raw-usb` or `serial-port` |
| GPIO/I2C/SPI | `gpio`, `i2c`, `spi` |
| Camera | `camera` |
| System logs | `log-observe` |

### 9. Handle environment variables

Common variables that need setting inside the snap:

```yaml
environment:
  # Shared libraries
  LD_LIBRARY_PATH: $SNAP/usr/lib/$CRAFT_ARCH_TRIPLET_BUILD_FOR:$SNAP/usr/lib:$LD_LIBRARY_PATH
  # Binaries
  PATH: $SNAP/usr/bin:$SNAP/bin:$PATH
  # Python
  PYTHONPATH: $SNAP/usr/lib/python3/dist-packages:$PYTHONPATH
  # Locales
  LOCPATH: $SNAP/usr/lib/locale
  # GI typelibs (for GTK/GLib apps)
  GI_TYPELIB_PATH: $SNAP/usr/lib/$CRAFT_ARCH_TRIPLET_BUILD_FOR/girepository-1.0
```

### 10. Build and test iteratively

```bash
snapcraft                                      # build the snap
sudo snap install my-app_*.snap --dangerous --devmode  # install locally
my-app                                         # run and test
snap run --shell my-app                        # debug: get a shell inside the snap
```

### 11. Tighten confinement

Switch to `confinement: strict`, rebuild, and fix denial errors:

```bash
sudo snappy-debug                              # monitor for denials
sudo snap install my-app_*.snap --dangerous    # install in strict mode
# Add missing interfaces to snapcraft.yaml and rebuild
```

### 12. Set metadata

```yaml
title: My Application
summary: One-line summary (max 79 chars)
description: |
  Detailed description of the application.
license: MIT
contact: https://github.com/myorg/my-app/issues
website: https://my-app.example.com
source-code: https://github.com/myorg/my-app
icon: snap/gui/icon.png
```

Place the icon at `snap/gui/icon.png` (PNG, 256x256 minimum) and a desktop file at `snap/gui/my-app.desktop` if it's a GUI app.

### 13. Publish

```bash
snapcraft login
snapcraft register my-app
snapcraft upload my-app_*.snap --release=edge
```

---

## Common Gotchas

### Missing shared libraries

**Symptom**: app crashes with `error while loading shared libraries: libfoo.so.1`

See `troubleshooting.md` for diagnosis and fixes (finding packages, `stage-packages`, `LD_LIBRARY_PATH`).

### Hardcoded paths

**Symptom**: app fails to find config or data files at `/etc/...` or `/usr/share/...`

See `troubleshooting.md` for solutions (layouts, environment variables, source patches, organize).

### D-Bus services

**Symptom**: app cannot register on the session or system bus

**Fix**: declare a `dbus` slot:

```yaml
slots:
  my-dbus:
    interface: dbus
    bus: session
    name: com.example.MyApp
apps:
  my-app:
    slots: [my-dbus]
```

### Apps expecting writable directories

**Symptom**: `Read-only file system` errors when the app tries to write

**Fix**: the app must write to `$SNAP_DATA`, `$SNAP_COMMON`, `$SNAP_USER_DATA`, or `$SNAP_USER_COMMON`. Use layouts to bind writable paths:

```yaml
layout:
  /var/lib/my-app:
    bind: $SNAP_DATA/var/lib/my-app
```

### Python snaps missing modules

**Symptom**: `ModuleNotFoundError`

See `troubleshooting.md` for fixes (`PYTHONPATH`, `python-packages`, `stage-packages`).

### Locale issues

**Symptom**: warnings about locale, or characters display incorrectly

**Fix**: stage locale data:

```yaml
stage-packages:
  - locales
  - locales-all
```

### GUI apps with no display

**Symptom**: cannot connect to X11/Wayland display

**Fix**: add `desktop`, `x11`, and/or `wayland` plugs. Consider using the `gnome` or `kde-neon-6` extension which handles desktop integration automatically.
