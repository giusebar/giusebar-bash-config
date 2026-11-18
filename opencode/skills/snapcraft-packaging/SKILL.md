---
name: snapcraft-packaging
description: >
  Creates, ports, and publishes snap packages using Snapcraft for desktop, server,
  and IoT applications. Generates snapcraft.yaml files, selects appropriate plugins
  for any language or framework, configures confinement and interfaces, sets up
  daemons and hooks, handles layouts for path remapping, and guides through the
  Snap Store publishing workflow. Supports Python, Go, Rust, C/C++, Java, Node.js,
  .NET, Flutter, and ROS applications.
  WHEN: create a snap, build a snap, package a snap, write snapcraft.yaml,
  generate snapcraft.yaml, port to snap, snap packaging, snap confinement,
  snap interfaces, snap daemon, snap service, publish snap, snap store,
  IoT snap, Ubuntu Core app, snapcraft plugin, snap plugs, snap slots,
  snap layouts, debug snap, fix snap build error.
license: "Apache-2.0"
metadata:
  author: "Canonical"
  version: "1.0.0"
  summary: "Create, port, and publish snap packages for desktop, server, and IoT devices"
  tags:
    - snapcraft
    - packaging
    - ubuntu
    - iot
---

# Snapcraft Packaging

Create snap packages from scratch or port existing projects into snaps for publication on the Snap Store, including applications targeting Ubuntu Core IoT devices.

## Workflow

Follow these steps to create a snap. Skip steps that don't apply.

### 1. Analyze the project

Examine the codebase to determine:
- **Language and build system** (Python/Go/Rust/C/C++/Java/Node/.NET/Flutter/ROS/pre-built binary)
- **Build dependencies** (compilers, dev libraries, build tools)
- **Runtime dependencies** (shared libraries, interpreters, data files)
- **Entry points** (CLI commands, GUI apps, daemons/services)
- **File path expectations** (config files, data directories, sockets)
- **System resource needs** (network, serial ports, GPIO, Bluetooth, cameras)

If the user provides a repository URL or local path, read the project's build configuration files (Makefile, CMakeLists.txt, setup.py, pyproject.toml, go.mod, Cargo.toml, package.json, etc.) to inform decisions.

### 2. Select base, plugin, and platform

Read `references/plugin-selection-guide.md` for the full decision tree.

Quick selection:
- **Base:** Use `core24` for new snaps (Ubuntu 24.04 LTS). Use `core22` only if specific compatibility is needed.
- **Plugin:** Match to the project's build system (see reference).
- **Platforms:** For core24+, use the `platforms:` key. If the platform name is a valid Debian architecture, `build-on`/`build-for` can be omitted.

```yaml
base: core24
platforms:
  amd64:
  arm64:
```

### 3. Generate snapcraft.yaml

Read `references/snapcraft-yaml-reference.md` for the complete key reference.

Generate a `snap/snapcraft.yaml` file. Every snap needs at minimum:

```yaml
name: my-app
base: core24
version: '1.0'
summary: Short description (max 78 chars)
description: |
  Longer description of what this snap does.
confinement: strict
grade: stable

platforms:
  amd64:

apps:
  my-app:
    command: bin/my-app

parts:
  my-app:
    plugin: <selected-plugin>
    source: .
```

Key decisions at this stage:
- Set `confinement: devmode` during initial development, then switch to `strict` before publishing. If you already know the required interfaces, go straight to `strict`.
- Use `adopt-info` if the version should come from the source (see `references/common-patterns.md`).

### 4. Configure apps and daemons

If the snap includes background services, read `references/daemons-and-hooks.md`.

- CLI apps: just `command:` is sufficient
- GUI apps: add `desktop:` file, use extensions (GNOME, KDE) for desktop integration
- Daemons: set `daemon: simple|forking|oneshot|notify` plus restart conditions. Use `install-mode: disable` if the daemon needs configuration before first start.
- Hooks: place scripts in `snap/hooks/` for install, configure, refresh lifecycle events

### 5. Set confinement and interfaces

Read `references/confinement-and-interfaces.md` for the full interfaces table.

1. Start with `confinement: devmode` to get the snap working
2. Identify which system resources the app needs
3. Add the appropriate `plugs:` to each app
4. Switch to `confinement: strict`
5. Test and debug with `snappy-debug` (see `references/troubleshooting.md`)

Common plug patterns:
- Network access: `plugs: [network, network-bind]`
- Home directory: `plugs: [home]`
- Desktop app: `plugs: [desktop, desktop-legacy, wayland, x11, opengl]`
- IoT hardware: `plugs: [serial-port, gpio, i2c, spi]`

### 6. Handle paths, environment, and file layout

Read `references/common-patterns.md` for layouts, organize, override scripts, and environment variables.

If the application expects files at fixed system paths (e.g., `/etc/my-app/config.yaml`), use layouts:

```yaml
layout:
  /etc/my-app:
    bind: $SNAP_DATA/etc/my-app
```

Set environment variables for library paths:

```yaml
environment:
  LD_LIBRARY_PATH: $SNAP/usr/lib/$CRAFT_ARCH_TRIPLET_BUILD_FOR:$LD_LIBRARY_PATH
```

### 7. Build and test

```bash
# Initialize project (if starting fresh)
snapcraft init

# Build the snap
snapcraft

# Install locally for testing
sudo snap install my-app_1.0_amd64.snap --dangerous --devmode

# For rapid iteration without full rebuilds
snapcraft prime
sudo snap try prime/
```

If the build fails, read `references/troubleshooting.md` for common issues.

Use `snapcraft --debug` to drop into the build environment on failure.

### 8. Publish to the Snap Store

Read `references/publishing-workflow.md` for the full process.

```bash
snapcraft login
snapcraft register my-app
snapcraft upload my-app_1.0_amd64.snap --release=edge
snapcraft release my-app <revision> stable
```

## Porting an existing project

When porting an existing application, read `references/porting-checklist.md` for a systematic 13-step checklist covering build system identification, dependency mapping, path handling, and confinement iteration.

## IoT and Ubuntu Core

When creating snaps for IoT devices running Ubuntu Core, read `references/iot-ubuntu-core.md`. Key differences:
- Strict confinement is mandatory (no classic on Ubuntu Core)
- Daemons are the primary application pattern
- Hardware interfaces (serial, GPIO, I2C, SPI) require explicit plug declarations
- Many hardware interfaces don't auto-connect; they need manual connection or Brand Store assertions

## References

| Reference | When to read |
|-----------|-------------|
| `references/snapcraft-yaml-reference.md` | Writing or editing any snapcraft.yaml key |
| `references/plugin-selection-guide.md` | Choosing the right plugin for a language/framework |
| `references/confinement-and-interfaces.md` | Selecting interfaces, debugging DENIED errors |
| `references/porting-checklist.md` | Porting an existing project to a snap |
| `references/daemons-and-hooks.md` | Adding services, hooks, or configure scripts |
| `references/iot-ubuntu-core.md` | Targeting Ubuntu Core / IoT devices |
| `references/publishing-workflow.md` | Publishing to the Snap Store |
| `references/common-patterns.md` | Layouts, overrides, env vars, content sharing, filesets |
| `references/troubleshooting.md` | Build failures, missing libraries, confinement issues |

## Online documentation

For the latest information beyond what is in the reference files:
- Snapcraft docs: https://documentation.ubuntu.com/snapcraft/stable/
- Snap (snapd) docs: https://snapcraft.io/docs/
- Snap Store: https://snapcraft.io/store
