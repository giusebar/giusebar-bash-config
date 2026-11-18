# snapcraft.yaml Reference (Snapcraft 9.x)

Complete reference for all `snapcraft.yaml` keys. The snap metadata file lives at `snap/snapcraft.yaml` in your project root.

## Top-level Keys

| Key | Type | Required | Description |
|-----|------|----------|-------------|
| `name` | string | yes | Snap name (lowercase, hyphens allowed, max 40 chars). Must be registered in the Snap Store. |
| `version` | string | yes* | Version string (max 32 chars). Not used for ordering; purely informational. *Can omit if using `adopt-info`. |
| `summary` | string | yes* | One-line summary (max 78 chars). *Can omit if using `adopt-info`. |
| `description` | string | yes* | Multi-line description. *Can omit if using `adopt-info`. |
| `base` | string | yes* | Runtime base snap (`core24`, `core22`, `core20`). *Not required for `type: base` snaps. |
| `build-base` | string | no | Base for the build environment if different from `base`. Use `devel` to build against an unreleased base. |
| `confinement` | string | yes (core24+) | `strict`, `devmode`, or `classic`. No default on core24+. |
| `grade` | string | no | `stable` (default) or `devel`. `devel` prevents release to stable/candidate channels. |
| `type` | string | no | `app` (default), `base`, `gadget`, `kernel`, or `snapd`. |
| `title` | string | no | Display title for the Snap Store (max 40 chars). |
| `license` | string | no | SPDX license expression (e.g., `GPL-3.0`, `MIT`, `Apache-2.0 OR MIT`). |
| `compression` | string | no | `xz` (default, smaller) or `lzo` (faster install). |
| `adopt-info` | string | no | Part name from which to adopt `version`, `summary`, or `description` via `craftctl set`. |
| `icon` | string | no | Path to an icon file (PNG or SVG, 256x256 min recommended). |
| `contact` | string or list | no | Contact URL(s) for the snap. |
| `issues` | string or list | no | Bug tracker URL(s). |
| `website` | string | no | Project website URL. |
| `source-code` | string | no | Source code URL. |
| `donation` | string or list | no | Donation URL(s). |
| `assumes` | list | no | Features the snap requires from the host (e.g., `snapd2.55`, `command-chain`). |
| `epoch` | int or object | no | Controls data migration across incompatible versions. Default `0`. |
| `environment` | map | no | Environment variables set for all apps in the snap. |
| `layout` | map | no | Filesystem mappings to make system paths available inside the snap. |
| `package-repositories` | list | no | Additional APT repositories for build and stage packages. |
| `system-usernames` | map | no | System users the snap needs (e.g., `snap_daemon: shared`). |
| `passthrough` | map | no | Pass arbitrary keys directly into `snap.yaml`. |
| `lint` | map | no | Configure linter behavior. Keys: `ignore` (list of linter rules to suppress). |
| `slots` | map | no | Top-level slot declarations (e.g., for D-Bus, content sharing). |

### Examples

```yaml
name: my-app
version: '2.1.0'
summary: A useful application
description: |
  A longer description of the application.
  Can be multiple lines.
base: core24
confinement: strict
grade: stable
license: MIT
compression: lzo

contact: https://github.com/myorg/my-app/issues
website: https://my-app.example.com
source-code: https://github.com/myorg/my-app
```

#### adopt-info

```yaml
adopt-info: my-part

parts:
  my-part:
    plugin: nil
    override-pull: |
      craftctl default
      craftctl set version=$(git describe --tags)
      craftctl set summary="My app built from source"
```

#### environment

```yaml
environment:
  LD_LIBRARY_PATH: $SNAP/usr/lib/$CRAFT_ARCH_TRIPLET_BUILD_FOR:$LD_LIBRARY_PATH
  PATH: $SNAP/usr/bin:$PATH
```

#### layout

```yaml
layout:
  /etc/my-app:
    bind: $SNAP_DATA/etc/my-app
  /usr/share/my-app:
    symlink: $SNAP/usr/share/my-app
  /usr/lib/libfoo.so:
    symlink: $SNAP/usr/lib/libfoo.so
```

#### package-repositories

```yaml
package-repositories:
  - type: apt
    ppa: myteam/ppa
  - type: apt
    url: https://packages.example.com/apt
    suites: [noble]
    components: [main]
    key-id: ABCDEF1234567890ABCDEF1234567890ABCDEF12
```

---

## Platform Keys (core24+)

For `base: core24` and later, use the `platforms` key instead of `architectures`.

```yaml
platforms:
  amd64:
  arm64:
  armhf:
```

If the platform label is a valid architecture name, `build-on` and `build-for` are inferred automatically. For cross-compilation or custom labels:

```yaml
platforms:
  my-cross-build:
    build-on: [amd64]
    build-for: [arm64]
  native-amd64:
    build-on: [amd64]
    build-for: [amd64]
```

Valid architecture values: `amd64`, `arm64`, `armhf`, `riscv64`, `ppc64el`, `s390x`.

---

## Architecture Keys (core22 and older)

For `base: core22` and earlier, use `architectures`:

```yaml
architectures:
  - build-on: [amd64]
    build-for: [amd64]
  - build-on: [amd64]
    build-for: [arm64]
```

Shorthand for native builds:

```yaml
architectures:
  - amd64
  - arm64
```

---

## App Keys

Defined under `apps:`. Each key is the app name (becomes the command name).

| Key | Type | Description |
|-----|------|-------------|
| `command` | string | **Required.** The command to run, relative to `$SNAP`. |
| `daemon` | string | Makes the app a service: `simple`, `forking`, `oneshot`, or `notify`. |
| `plugs` | list | Interfaces this app needs (e.g., `[network, home]`). |
| `slots` | list | Interfaces this app provides. |
| `environment` | map | Environment variables for this app only. |
| `command-chain` | list | List of commands to run before the main command. |
| `desktop` | string | Path to a `.desktop` file (relative to project root). |
| `autostart` | string | Desktop file name for XDG autostart. |
| `completer` | string | Path to a bash completion script. |
| `bus-name` | string | D-Bus well-known name this app owns. |
| `common-id` | string | AppStream ID for this app. |
| `stop-command` | string | Command to run when stopping a daemon. |
| `post-stop-command` | string | Command to run after the daemon stops. |
| `reload-command` | string | Command to run on `snap restart --reload`. |
| `restart-condition` | string | When to restart: `on-failure`, `on-success`, `on-abnormal`, `on-abort`, `on-watchdog`, `always`, `never`. |
| `install-mode` | string | `enable` (default) or `disable`. Whether the daemon starts on install. |
| `refresh-mode` | string | `endure` (keep running during refresh) or `restart` (default). |
| `start-timeout` | string | Max time to wait for startup (e.g., `30s`). |
| `stop-timeout` | string | Max time to wait for stop (e.g., `30s`). Default `30s`. |
| `watchdog-timeout` | string | Watchdog interval (requires `daemon-notify` plug). |
| `restart-delay` | string | Delay before restarting (e.g., `5s`). |
| `timer` | string | Timer schedule for `oneshot` daemons (cron-like syntax). |
| `before` | list | This daemon starts before listed services (same snap). |
| `after` | list | This daemon starts after listed services (same snap). |
| `passthrough` | map | Pass arbitrary keys into the app's `snap.yaml` entry. |

### Example

```yaml
apps:
  my-app:
    command: bin/my-app
    plugs: [home, network, desktop, opengl]
    environment:
      QT_QPA_PLATFORM: xcb
    desktop: usr/share/applications/my-app.desktop
    completer: completions/my-app.bash

  my-service:
    command: bin/my-service
    daemon: simple
    restart-condition: on-failure
    install-mode: disable
    plugs: [network, network-bind]
```

---

## Part Keys

Defined under `parts:`. Each key is the part name.

| Key | Type | Description |
|-----|------|-------------|
| `plugin` | string | Build plugin to use (see plugin-selection-guide.md). |
| `source` | string | Source location: local path, URL, git repo, tarball. |
| `source-type` | string | `git`, `tar`, `zip`, `deb`, `rpm`, `7z`, `local`, `snap`. Auto-detected if omitted. |
| `source-branch` | string | Git branch to checkout. |
| `source-tag` | string | Git tag to checkout. |
| `source-commit` | string | Git commit hash to checkout. |
| `source-depth` | int | Git shallow clone depth. |
| `source-subdir` | string | Subdirectory within the source to use as the part's working directory. |
| `source-checksum` | string | Expected checksum for downloaded archives (`<algorithm>/<hash>`). |
| `build-packages` | list | Ubuntu packages needed at build time. |
| `build-snaps` | list | Snaps needed at build time. |
| `stage-packages` | list | Ubuntu packages to include in the snap at runtime. |
| `stage-snaps` | list | Snaps to include (unpacked) in the snap. |
| `build-environment` | list of maps | Environment variables for the build. |
| `organize` | map | Rename/relocate files in the part's install directory. |
| `stage` | list | Glob patterns for files to include in the stage step. Default: all. |
| `prime` | list | Glob patterns for files to include in the prime step (final snap). Default: all. |
| `filesets` | map | Named groups of file patterns to reuse in `stage`/`prime`. |
| `after` | list | Parts that must be built before this one. |
| `override-pull` | string | Script replacing the pull step. Use `craftctl default` to run the default. |
| `override-build` | string | Script replacing the build step. Use `craftctl default` to run the default. |
| `override-stage` | string | Script replacing the stage step. |
| `override-prime` | string | Script replacing the prime step. |
| `parse-info` | list | Metadata files to parse (AppStream, setup.py) for `adopt-info`. |
| `build-attributes` | list | Flags: `enable-patchelf`, `no-patchelf`, `no-install`, `debug`, `keep-execstack`, `core22-step-dependencies`. |

### Example

```yaml
parts:
  my-app:
    plugin: cmake
    source: https://github.com/myorg/my-app.git
    source-tag: v2.1.0
    source-depth: 1
    cmake-parameters:
      - -DCMAKE_INSTALL_PREFIX=/usr
      - -DCMAKE_BUILD_TYPE=Release
    build-packages:
      - libssl-dev
      - pkg-config
    stage-packages:
      - libssl3t64
    organize:
      usr/local/bin/my-app: usr/bin/my-app
    prime:
      - usr/bin/my-app
      - usr/lib/**/*.so*
    override-build: |
      craftctl default
      # Post-build step
      mkdir -p $CRAFT_PART_INSTALL/usr/share/my-app
      cp -r data/* $CRAFT_PART_INSTALL/usr/share/my-app/
```

### build-environment

```yaml
parts:
  my-part:
    plugin: make
    source: .
    build-environment:
      - CC: gcc-13
      - CFLAGS: "-O2 -Wall"
```

### organize

```yaml
organize:
  # Move files into expected locations
  README.md: usr/share/doc/my-app/README.md
  "*.so": usr/lib/
```

---

## Snap Variables

Available in `override-*` scripts and as environment at runtime:

| Variable | Build-time | Runtime | Description |
|----------|-----------|---------|-------------|
| `CRAFT_PART_SRC` | yes | no | Source directory for the part |
| `CRAFT_PART_BUILD` | yes | no | Build directory for the part |
| `CRAFT_PART_INSTALL` | yes | no | Install directory for the part |
| `CRAFT_STAGE` | yes | no | Stage directory (shared across parts) |
| `CRAFT_PRIME` | yes | no | Prime directory |
| `CRAFT_PROJECT_DIR` | yes | no | Project root directory |
| `CRAFT_ARCH_TRIPLET_BUILD_FOR` | yes | no | Target arch triplet (e.g., `x86_64-linux-gnu`) |
| `SNAP` | no | yes | Installed snap directory (read-only) |
| `SNAP_DATA` | no | yes | Writable data directory (`/var/snap/<name>/current`) |
| `SNAP_COMMON` | no | yes | Data directory shared across revisions (`/var/snap/<name>/common`) |
| `SNAP_USER_DATA` | no | yes | Per-user writable data (`$HOME/snap/<name>/current`) |
| `SNAP_USER_COMMON` | no | yes | Per-user data shared across revisions |
| `SNAP_NAME` | no | yes | The snap name |
| `SNAP_REVISION` | no | yes | The snap revision |
| `SNAP_ARCH` | no | yes | Architecture of the snap |
| `SNAP_REAL_HOME` | no | yes | The user's real home directory |

---

## Hook Keys

Hooks are executable scripts placed in `snap/hooks/` in the project source. They are installed to `$SNAP/meta/hooks/` in the built snap.

Hooks do not have dedicated YAML keys; they are discovered automatically by filename. See `daemons-and-hooks.md` for details.

---

## Extensions

Extensions pre-configure apps with common desktop or framework integration. Declared per-app:

```yaml
apps:
  my-app:
    extensions: [gnome]
    command: bin/my-app
```

Available extensions vary by base. For core24: `gnome`, `kde-neon-6`, `flutter-beta`, `flutter-dev`, `flutter-master`, `ros2-jazzy`, `gpu-2404`.

List available extensions with:

```bash
snapcraft list-extensions
```

Inspect what an extension adds:

```bash
snapcraft expand-extensions
```
