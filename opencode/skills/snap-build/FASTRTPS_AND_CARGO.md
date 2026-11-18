# FastRTPS / DDS and Rust / cargo-ament-build

Advanced workarounds for DDS inter-process communication under strict confinement and for packaging Rust-based ROS 2 nodes.

## FastRTPS shared memory transport

ROS 2 uses FastRTPS (Fast DDS) with a hybrid SHM+UDP transport by default. Under strict confinement this causes two problems.

### Problem 1 -- SHM blocked across snap boundary

Even with `shared-memory: {private: true}`, a snap and a host ROS 2 process land in different SHM namespaces. Cross-process SHM discovery fails.

**Solution -- bake a UDP-only FastRTPS XML profile into the snap:**

1. Add a dump part:

```yaml
parts:
  fastrtps-config:
    plugin: nil
    override-build: |
      mkdir -p $SNAPCRAFT_PART_INSTALL/etc/<snap_name>
      cat > $SNAPCRAFT_PART_INSTALL/etc/<snap_name>/fastrtps_no_shm.xml << 'EOF'
      <?xml version="1.0" encoding="UTF-8" ?>
      <profiles xmlns="http://www.eprosima.com/XMLSchemas/fastRTPS_Profiles">
          <transport_descriptors>
              <transport_descriptor>
                  <transport_id>UDPv4Transport</transport_id>
                  <type>UDPv4</type>
              </transport_descriptor>
          </transport_descriptors>
          <participant profile_name="default_xrce_dds_profile" is_default_profile="true">
              <rtps>
                  <userTransports>
                      <transport_id>UDPv4Transport</transport_id>
                  </userTransports>
                  <useBuiltinTransports>false</useBuiltinTransports>
              </rtps>
          </participant>
      </profiles>
      EOF
```

2. Point the app at it:

```yaml
apps:
  <app_name>:
    environment:
      FASTRTPS_DEFAULT_PROFILES_FILE: $SNAP/etc/<snap_name>/fastrtps_no_shm.xml
```

3. **Host-side**: any host ROS 2 process communicating with the snap must also export:

```bash
export FASTRTPS_DEFAULT_PROFILES_FILE="$HOME/.config/<snap_name>/fastrtps_no_shm.xml"
```

Copy the XML from the snap: `sudo cat /snap/<snap_name>/current/etc/<snap_name>/fastrtps_no_shm.xml`

### Problem 2 -- shared-memory plug requires private: true

Keep `shared-memory` in the plug list (needed for same-snap IPC), but `private: true` is mandatory for auto-connect:

```yaml
plugs:
  shared-memory:
    interface: shared-memory
    private: true
```

Without `private: true`, snapd refuses auto-connect and `snap connections` shows it disconnected.

---

## Rust / cargo-ament-build snaps (ROS 2 + Cargo)

Packaging a Rust ROS 2 node (built with `cargo-ament-build` via `colcon-ros-cargo`) requires workarounds beyond standard `plugin: colcon`.

### 1 -- Rust toolchain version

`edition = "2024"` requires Rust >= 1.85. Ubuntu 24.04 apt package (`rustc`) is 1.75. Install rustup:

```yaml
override-build: |
  if ! command -v rustup &>/dev/null; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path
  fi
  export PATH="$HOME/.cargo/bin:$PATH"
  rustup default stable
  ...
```

### 2 -- colcon-ros-cargo writes config.toml to wrong directory

`colcon-ros-cargo`'s `_prepare()` writes `.cargo/config.toml` (with `[patch.crates-io]` entries) to `Path.cwd()` (the snapcraft build dir), not `pkg.path` where cargo runs. Fix with a two-pass build:

```yaml
override-build: |
  export PATH="$HOME/.cargo/bin:$PATH"
  # Pass 1: let colcon write .cargo/config.toml (this will fail)
  colcon build --packages-up-to <package> \
    --cmake-args -DCMAKE_BUILD_TYPE=Release 2>&1 || true
  # Copy config into source tree
  if [ -f ".cargo/config.toml" ]; then
    mkdir -p "$SNAPCRAFT_PART_SRC/.cargo"
    cp .cargo/config.toml "$SNAPCRAFT_PART_SRC/.cargo/config.toml"
  fi
  # Pass 2: build succeeds
  colcon build --packages-up-to <package> \
    --cmake-args -DCMAKE_BUILD_TYPE=Release
  cp -r install/. $SNAPCRAFT_PART_INSTALL/
```

### 3 -- Pre-generated Rust message crates

Patches in `.cargo/config.toml` point to `/opt/ros/<distro>/share/*/rust/` (from `rosidl-generator-rs`). Add `ros-jazzy-rosidl-generator-rs` to `build-packages`.

### 4 -- Binary install path

`cargo-ament-build` installs to `$install_base/<package_name>/lib/<package_name>/<binary_name>`, not the standard path. Update `apps.<app>.command:` accordingly:

```bash
find /snap/<snap_name>/current -type f -executable
```

### 5 -- Runtime library path

ROS 2 shared libs land under `opt/ros/<distro>/lib` inside the snap. Add both paths:

```yaml
apps:
  <app_name>:
    environment:
      LD_LIBRARY_PATH: $SNAP/opt/ros/jazzy/lib:$SNAP/usr/lib/x86_64-linux-gnu
```

### 6 -- Missing rosidl C libraries at link time

If undefined references to rosidl-generated C symbols, add to both `build-packages` and `stage-packages`:

- `ros-jazzy-example-interfaces`
- `ros-jazzy-test-msgs`
- `ros-jazzy-rosgraph-msgs`
- `ros-jazzy-rcl-action`
- `libspdlog1.12` (or equivalent)
- `liblttng-ust1t64` (tracing; required at runtime by `rcl`)
