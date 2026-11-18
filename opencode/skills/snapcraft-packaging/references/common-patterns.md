# Common Patterns

## Layouts

Layouts remap filesystem paths so confined applications can find files at the system locations they expect.

```yaml
layout:
  /etc/my-app:
    bind: $SNAP_DATA/etc/my-app
  /usr/share/my-app:
    symlink: $SNAP/usr/share/my-app
  /var/lib/my-app:
    bind: $SNAP_DATA/var/lib/my-app
```

### Layout types

| Type | Syntax | Use Case |
|---|---|---|
| `symlink` | `symlink: $SNAP/path` | Preferred. Cheapest option. Read-only. |
| `bind` | `bind: $SNAP_DATA/path` | Directory mount. Use when writes are needed. |
| `bind-file` | `bind-file: $SNAP_DATA/file` | Single file mount. |
| `tmpfs` | `type: tmpfs` | Temporary in-memory filesystem. |

### Restrictions

Layouts **cannot** modify: `/snap`, `/dev`, `/proc`, `/sys`, `/tmp`, or `$SNAP` itself.

## File Handling: organize, stage, prime, filesets

### organize

Rename or move files within a part before they enter the staging area:

```yaml
parts:
  my-part:
    organize:
      README.md: share/doc/README.md
      '*.conf': etc/my-app/
```

Files are renamed/moved from the key path to the value path. Use quotes around glob patterns.

### stage

Control which files from a part enter the `stage/` directory (shared across all parts):

```yaml
parts:
  my-part:
    stage:
      - bin/my-app
      - lib/**
      - -lib/debug/**    # exclude debug symbols
```

Prefix a pattern with `-` to exclude it. If no `stage:` key is specified, all files are staged.

### prime

Control which files from `stage/` enter the final snap:

```yaml
parts:
  my-part:
    prime:
      - bin/my-app
      - lib/**
      - -usr/share/doc/**
      - -usr/share/man/**
```

Use `prime:` to strip documentation, man pages, headers, and other files unnecessary at runtime.

### filesets

Named groups of file patterns for reuse within stage and prime:

```yaml
parts:
  my-part:
    filesets:
      runtime:
        - bin/*
        - lib/*
      exclude-docs:
        - -usr/share/doc/*
        - -usr/share/man/*
    prime:
      - $runtime
      - $exclude-docs
```

Reference a fileset with `$name` in stage or prime lists.

## Override Scripts

Run custom commands during any build lifecycle step:

```yaml
parts:
  my-part:
    override-pull: |
      craftctl default
      # Apply patches after pulling source
      patch -p1 < "$CRAFT_PROJECT_DIR/patches/fix.patch"

    override-build: |
      craftctl default
      # Post-build steps
      chmod +x "$CRAFT_PART_INSTALL/bin/my-app"

    override-stage: |
      craftctl default

    override-prime: |
      craftctl default
      # Remove unnecessary files from final snap
      rm -rf "$CRAFT_PRIME/usr/share/doc"
```

**IMPORTANT**: If you define an override without calling `craftctl default`, the default behavior for that step is skipped entirely. Always include `craftctl default` unless you intentionally want to replace the step completely.

### Build variables (core24+)

| Variable | Description |
|---|---|
| `$CRAFT_PROJECT_DIR` | Project root (where snapcraft.yaml lives) |
| `$CRAFT_PART_SRC` | Part source directory |
| `$CRAFT_PART_BUILD` | Part build directory |
| `$CRAFT_PART_INSTALL` | Part install directory |
| `$CRAFT_STAGE` | Staging area (shared across parts) |
| `$CRAFT_PRIME` | Priming area (becomes the snap) |
| `$CRAFT_ARCH_TRIPLET_BUILD_FOR` | Architecture triplet (e.g., x86_64-linux-gnu) |

### Legacy variables (core22 and older)

`$SNAPCRAFT_PROJECT_DIR`, `$SNAPCRAFT_PART_SRC`, `$SNAPCRAFT_PART_BUILD`, `$SNAPCRAFT_PART_INSTALL`, `$SNAPCRAFT_STAGE`, `$SNAPCRAFT_PRIME`.

Similarly, `snapcraftctl default` is the legacy equivalent of `craftctl default`.

## adopt-info for Dynamic Versioning

Pull version, summary, description, or grade from the source at build time instead of hardcoding them:

```yaml
adopt-info: my-part

parts:
  my-part:
    plugin: nil
    source: .
    override-pull: |
      craftctl default
      craftctl set version=$(git describe --tags --always)
      craftctl set grade=stable
```

Fields that can be set dynamically with `craftctl set`:
- `version`
- `summary`
- `description`
- `grade`

When using `adopt-info`, omit the corresponding field from the top level of `snapcraft.yaml` (e.g., remove the `version:` key).

## Environment Variables

### Global environment (all apps in the snap)

```yaml
environment:
  LD_LIBRARY_PATH: $SNAP/usr/lib/$CRAFT_ARCH_TRIPLET_BUILD_FOR:$LD_LIBRARY_PATH
  PATH: $SNAP/usr/bin:$PATH
```

### Per-app environment

```yaml
apps:
  my-app:
    environment:
      MY_CONFIG: $SNAP_DATA/config.yaml
```

### Runtime variables available inside snaps

See `snapcraft-yaml-reference.md` for the complete variable reference covering both build-time and runtime variables.

**Data persistence rule**: `$SNAP_DATA` and `$SNAP_USER_DATA` are copied to a new directory on each revision upgrade. `$SNAP_COMMON` and `$SNAP_USER_COMMON` are shared across all revisions and are never copied.

## Content Interface (Sharing Between Snaps)

See `confinement-and-interfaces.md` for provider/consumer configuration and connection commands.

Common use case: sharing runtime libraries (e.g., GNOME platform snap provides GTK libraries to multiple apps).

## Command Chains

Run setup scripts before the main application command:

```yaml
apps:
  my-app:
    command-chain:
      - bin/setup-env
    command: bin/my-app
```

The scripts in `command-chain` run in order before `command`. Each must be an executable file within the snap. This is commonly used for setting up environment variables, D-Bus sessions, or desktop integration.

## Part Ordering with after

Control build order when one part depends on another:

```yaml
parts:
  library:
    plugin: cmake
    source: lib/

  application:
    plugin: make
    source: app/
    after: [library]
```

The `after` keyword ensures `library` is built and staged before `application` starts building. The application part can then find the library's headers and shared objects in `$CRAFT_STAGE`.

## Passing Build Parameters

### build-environment

Set environment variables for the build process only (not at runtime):

```yaml
parts:
  my-part:
    build-environment:
      - CFLAGS: "-O2 -DNDEBUG"
      - MY_BUILD_VAR: "value"
```

### Plugin-specific options

Each plugin has its own configuration. Examples:

```yaml
parts:
  cmake-app:
    plugin: cmake
    source: .
    cmake-parameters:
      - -DCMAKE_BUILD_TYPE=Release
      - -DBUILD_TESTS=OFF

  python-app:
    plugin: python
    source: .
    python-packages:
      - requests
      - flask

  go-app:
    plugin: go
    source: .
    build-snaps:
      - go/1.22/stable
```

## Hooks

See `daemons-and-hooks.md` for the full hook reference, including lifecycle hooks, interface hooks, `snapctl` commands, and examples.
