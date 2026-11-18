# Plugin Selection Guide

Choose a snapcraft plugin based on your project's language, framework, and build system.

## Quick Reference

| Language/Framework | Build System | Plugin | Key Properties |
|--------------------|-------------|--------|----------------|
| Python | pip/setuptools | `python` | `python-requirements`, `python-packages`, `python-constraints` |
| Python | Poetry | `poetry` | `poetry-with` |
| Python | uv | `uv` | `uv-extras`, `uv-groups` |
| Go | go modules | `go` | `go-channel`, `go-buildtags`, `go-generate` |
| Rust | Cargo | `rust` | `rust-channel`, `rust-features`, `rust-path` |
| C/C++ | autotools | `autotools` | `autotools-configure-parameters` |
| C/C++ | CMake | `cmake` | `cmake-parameters`, `cmake-generator` |
| C/C++ | Make | `make` | `make-parameters`, `make-install-var` |
| C/C++ | Meson | `meson` | `meson-parameters` |
| Java | Maven | `maven` | `maven-parameters` |
| Java | Gradle | `gradle` | `gradle-parameters` |
| Node.js | npm | `npm` | `npm-node-version` |
| .NET | dotnet | `dotnet` | `dotnet-build-configuration`, `dotnet-self-contained-runtime-identifier` |
| Flutter | Flutter | `flutter` | `flutter-target` |
| ROS 2 | colcon | `colcon` | `colcon-cmake-args`, `colcon-packages` |
| ROS 1 | catkin | `catkin` | `catkin-cmake-args`, `catkin-packages` |
| Pre-built binary | n/a | `dump` | `source`, `organize` |
| Custom/none | n/a | `nil` | Use `override-build` |

---

## Python — `python` plugin

For projects using pip, setuptools, or a `requirements.txt`.

The plugin runs `pip install .` in the source directory, so projects with a `pyproject.toml` or `setup.py` are installed automatically — their declared dependencies are pulled in without needing `python-requirements` or `python-packages`. Only use those properties for additional packages not declared in the project metadata.

```yaml
parts:
  my-app:
    plugin: python
    source: .
    # No python-requirements needed if pyproject.toml declares dependencies
    python-packages:
      - gunicorn            # extra packages not in pyproject.toml
    python-constraints:
      - constraints.txt
    build-packages:
      - python3-dev         # only needed for C extensions
      - libpq-dev
    stage-packages:
      - libpq5
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `python-requirements` | list | Paths to requirements files (not needed if pyproject.toml declares dependencies) |
| `python-packages` | list | Additional pip packages beyond what the project declares |
| `python-constraints` | list | Paths to constraint files |

The plugin creates a virtual environment in the snap. `PYTHONPATH` is set automatically.

**Entry point commands:** If the project defines `[project.scripts]` in `pyproject.toml` (e.g., `greeter = "greeter.cli:main"`), pip installs the script to `bin/<script-name>`. Use that as the `command:` value in your app definition (e.g., `command: bin/greeter`).

## Python — `poetry` plugin

For projects using Poetry with `pyproject.toml` and `poetry.lock`.

```yaml
parts:
  my-app:
    plugin: poetry
    source: .
    poetry-with:
      - server
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `poetry-with` | list | Optional dependency groups to include |

## Python — `uv` plugin

For projects using the uv package manager.

```yaml
parts:
  my-app:
    plugin: uv
    source: .
    uv-extras:
      - server
    uv-groups:
      - dev
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `uv-extras` | list | Optional extras to install |
| `uv-groups` | list | Dependency groups to include |

---

## Go — `go` plugin

For projects with `go.mod`.

```yaml
parts:
  my-app:
    plugin: go
    source: .
    build-snaps:
      - go/1.22/stable
    go-buildtags:
      - production
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `go-channel` | string | Snap channel for the Go toolchain (e.g., `1.22/stable`). Alternative to specifying `build-snaps: [go/1.22/stable]` — both achieve the same result. |
| `go-buildtags` | list | Build tags passed to `-tags` |
| `go-generate` | list | Patterns for `go generate` before build |

The binary is installed to `$CRAFT_PART_INSTALL/bin/`. The binary name is the last element of the Go module path (e.g., module `example.com/myorg/healthcheck` produces `bin/healthcheck`). Use this name in your app's `command:` field.

---

## Rust — `rust` plugin

For projects with `Cargo.toml`.

```yaml
parts:
  my-app:
    plugin: rust
    source: .
    rust-channel: stable
    rust-features:
      - feature-a
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `rust-channel` | string | Rust toolchain channel: `stable`, `beta`, `nightly`, or a specific version |
| `rust-features` | list | Cargo features to enable |
| `rust-path` | list | Paths to crates to build (for workspaces) |

---

## C/C++ — `autotools` plugin

For projects using `./configure && make && make install`.

```yaml
parts:
  my-app:
    plugin: autotools
    source: https://example.com/my-app-1.0.tar.gz
    autotools-configure-parameters:
      - --prefix=/usr
      - --disable-static
    build-packages:
      - gcc
      - make
      - autoconf
      - automake
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `autotools-configure-parameters` | list | Arguments passed to `./configure` |

## C/C++ — `cmake` plugin

For projects using `CMakeLists.txt`.

```yaml
parts:
  my-app:
    plugin: cmake
    source: .
    cmake-parameters:
      - -DCMAKE_INSTALL_PREFIX=/usr
      - -DCMAKE_BUILD_TYPE=Release
    cmake-generator: Ninja
    build-packages:
      - gcc
      - cmake
      - ninja-build
      - libssl-dev
    stage-packages:
      - libssl3t64
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `cmake-parameters` | list | Arguments passed to `cmake` |
| `cmake-generator` | string | CMake generator (`Unix Makefiles` (default) or `Ninja`) |

## C/C++ — `make` plugin

For projects with a plain `Makefile`.

```yaml
parts:
  my-app:
    plugin: make
    source: .
    make-parameters:
      - DESTDIR=$CRAFT_PART_INSTALL
      - PREFIX=/usr
    build-packages:
      - gcc
      - make
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `make-parameters` | list | Arguments passed to `make` |
| `make-install-var` | string | Variable for install destination (default: `DESTDIR`) |

## C/C++ — `meson` plugin

For projects using `meson.build`.

```yaml
parts:
  my-app:
    plugin: meson
    source: .
    meson-parameters:
      - --prefix=/usr
      - -Dfeature=enabled
    build-packages:
      - meson
      - ninja-build
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `meson-parameters` | list | Arguments passed to `meson setup` |

---

## Java — `maven` plugin

For projects with `pom.xml`.

```yaml
parts:
  my-app:
    plugin: maven
    source: .
    maven-parameters:
      - -DskipTests
    build-snaps:
      - jdk/21/stable
    stage-packages:
      - default-jre-headless
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `maven-parameters` | list | Arguments passed to `mvn` |

## Java — `gradle` plugin

For projects with `build.gradle` or `build.gradle.kts`.

```yaml
parts:
  my-app:
    plugin: gradle
    source: .
    gradle-parameters:
      - shadowJar
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `gradle-parameters` | list | Arguments/tasks passed to `gradle` |

---

## Node.js — `npm` plugin

For projects with `package.json`.

```yaml
parts:
  my-app:
    plugin: npm
    source: .
    npm-node-version: "20.11.0"
```

**Properties:**

| Property | Type | Description |
|----------|------|-------------|
| `npm-node-version` | string | Node.js version to use |

---

## .NET — `dotnet` plugin

For projects with `.csproj` or `.sln` files.

```yaml
parts:
  my-app:
    plugin: dotnet
    source: .
    dotnet-build-configuration: Release
    dotnet-self-contained-runtime-identifier: linux-x64
```

Consider using the `.NET` extension if available for your base.

---

## Flutter — `flutter` plugin

```yaml
parts:
  my-app:
    plugin: flutter
    source: .
    flutter-target: lib/main.dart
```

Use with the `flutter-*` extensions for desktop integration.

---

## ROS 2 — `colcon` plugin

For ROS 2 workspaces.

```yaml
parts:
  my-ros-app:
    plugin: colcon
    source: .
    colcon-cmake-args:
      - -DCMAKE_BUILD_TYPE=Release
    colcon-packages:
      - my_package
```

Use with `ros2-jazzy` (core24) or `ros2-humble` (core22) extensions, which set up the ROS 2 runtime environment.

---

## Pre-built Binary — `dump` plugin

For shipping pre-compiled binaries, assets, or extracted archives.

```yaml
parts:
  my-app:
    plugin: dump
    source: https://example.com/my-app-linux-amd64.tar.gz
    organize:
      my-app: usr/bin/my-app
      config.yaml: etc/my-app/config.yaml
    stage-packages:
      - libssl3t64
```

The `dump` plugin simply unpacks the source into the part's install directory. Use `organize` to move files into the expected layout.

---

## Custom / No Build — `nil` plugin

When you need full control over the build process or there is nothing to build.

```yaml
parts:
  my-app:
    plugin: nil
    source: .
    override-build: |
      # Custom build commands
      ./build.sh --release
      mkdir -p $CRAFT_PART_INSTALL/usr/bin
      cp build/output/my-app $CRAFT_PART_INSTALL/usr/bin/
```

Also useful for pulling in only stage-packages with no source:

```yaml
parts:
  runtime-deps:
    plugin: nil
    stage-packages:
      - curl
      - jq
```

---

## Common Dependency Patterns

### Build packages by language

| Language | Typical `build-packages` |
|----------|-------------------------|
| C/C++ | `gcc`, `g++`, `make`, `cmake`, `pkg-config`, `libssl-dev` |
| Python | `python3-dev`, `python3-venv` |
| Go | Usually none (uses Go snap) |
| Rust | Usually none (downloads toolchain) |
| Java | Usually none (uses JDK snap) |
| Node.js | `node-gyp` (for native addons) |

### Finding runtime dependencies

Use `ldd` on built binaries to find required shared libraries, then map them to Ubuntu packages:

```bash
ldd build/my-app | grep "not found"
dpkg -S libfoo.so.1    # find the package providing a library
apt-cache show libfoo1  # verify the package name
```

---

## Extensions

Extensions pre-configure parts, plugs, environment variables, and layouts for common frameworks. Always prefer an extension when one is available.

| Extension | Base | Purpose |
|-----------|------|---------|
| `gnome` | core24, core22 | GTK 4 / GNOME desktop apps |
| `kde-neon-6` | core24, core22 | Qt 6 / KDE apps |
| `flutter-beta/dev/master` | core22 | Flutter desktop apps |
| `ros2-jazzy` | core24 | ROS 2 Jazzy workspace |
| `ros2-humble` | core22 | ROS 2 Humble workspace |
| `gpu-2404` | core24 | GPU/graphics support |

```yaml
apps:
  my-app:
    extensions: [gnome]
    command: bin/my-app
    plugs: [home]
```

To see what an extension adds to your snap:

```bash
snapcraft expand-extensions
```
