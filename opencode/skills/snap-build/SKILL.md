---
name: snap-build
description: Full automated pipeline for packaging a ROS 2 package as a strict-confinement snap. Parses package metadata, generates snapcraft.yaml, builds with snapcraft, generates and runs smoke tests, iterates on failures. Use when the user wants to snap-package a ROS 2 package, generate a snapcraft.yaml, or build a .snap file from a colcon workspace.
---

# Snap Build Pipeline

Automates packaging a ROS 2 package as a strict-confinement Ubuntu Core snap:

1. Parse package metadata and dependencies
2. Generate a validated `snapcraft.yaml`
3. Build the snap with `snapcraft`
4. Generate and run smoke tests
5. Iterate on failures until all pass

## Step 1 -- Parse the ROS 2 package

```bash
python3 -m snapcrafter_for_ros2.snap_cli parse <package_path>
```

Prints a JSON `PackageInfo` summary. If parse fails (missing `package.xml` or `CMakeLists.txt`), report the error and stop.

The script is bundled at [scripts/snapcrafter_for_ros2/](scripts/snapcrafter_for_ros2/). Run from the directory containing the `snapcrafter_for_ros2` package (or add its parent to `PYTHONPATH`).

## Step 2 -- Generate snapcraft.yaml

```bash
python3 -m snapcrafter_for_ros2.snap_cli generate <package_path> --output <package_path>/snap/snapcraft.yaml
```

**Check the detected ROS distro.** The generator auto-detects from dependency names. Verify `base:` matches:
- ROS 2 Humble: `base: core22`
- ROS 2 Jazzy: `base: core24`

If wrong, edit `snap/snapcraft.yaml` before building.

**Validate YAML before proceeding:**

```bash
python3 -c "import yaml; yaml.safe_load(open('<package_path>/snap/snapcraft.yaml'))" && echo "YAML OK"
```

If validation fails, fix in place and re-validate.

## Step 3 -- Run snapcraft

### Always build from /tmp

**Never run snapcraft directly from the package path.** `craft-parts` writes `user.*` xattrs on extracted stage-packages. This fails on network/virtual filesystems (SSHFS, NFS, CIFS, vboxsf, overlayfs).

```bash
SNAP_PKG=<package_path>
SNAP_NAME=$(basename "$SNAP_PKG")
BUILD_DIR="/tmp/${SNAP_NAME}_snap_build"

rm -rf "$BUILD_DIR"
cp -r "$SNAP_PKG" "$BUILD_DIR"
cd "$BUILD_DIR"
snapcraft 2>&1 | tee /tmp/snapcraft_build.log
cp "$BUILD_DIR"/*.snap "$SNAP_PKG/"
```

### Build environment rules

- LXD is preferred -- do NOT use `--destructive-mode` or `sudo snapcraft`
- If snapcraft not installed: `sudo snap install snapcraft --classic`
- If LXD not initialized: `sudo lxd init --auto && newgrp lxd`
- In containers where LXD is unavailable: use `snapcraft --destructive-mode` as `ubuntu` user (not root)
- ROS 2 snaps MUST declare `package-repositories` (the LXD container has no ROS apt repo):

```yaml
package-repositories:
  - type: apt
    url: http://packages.ros.org/ros2/ubuntu
    suites: [noble]          # noble = core24/Jazzy; jammy = core22/Humble
    components: [main]
    key-id: C1CF6E31E6BADE8868B172B4F42ED6FBAB17C654
    key-server: keyserver.ubuntu.com
```

### Build failure patterns

| Failure pattern | Fix |
|---|---|
| `colcon: command not found` | Add `colcon` to `build-packages` |
| `Could not find package '<dep>'` | Add missing ROS dep to `stage-packages` |
| `Missing required interface plug` | Add plug to `plugs:` and app's `plugs:` list |
| `YAML error` | Fix `snapcraft.yaml` syntax |
| `grade: stable` with `confinement: devmode` | Fix to `confinement: strict` |
| Part source errors | Verify `source: .` and package is in working directory |

After each fix, re-run snapcraft. **Limit: 5 build iterations** before asking user.

## Step 4 -- Generate smoke tests

Write to `<package_path>/snap/smoke_tests.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

SNAP_FILE=$(ls <package_path>/*.snap | head -1)
SNAP_NAME=<snap_name>

echo "=== Installing snap ==="
sudo snap install "$SNAP_FILE" --dangerous
sleep 3  # wait for AppArmor policies

echo "=== Checking snap is installed ==="
snap list "$SNAP_NAME"

echo "=== Running each app ==="
for app in <list_of_apps>; do
  echo "--- Testing $SNAP_NAME.$app ---"
  timeout 2 snap run "$SNAP_NAME.$app" --help 2>&1 || true
done

echo "=== Checking snap interfaces ==="
snap connections "$SNAP_NAME"

echo "=== Smoke tests passed ==="
```

Fill in `<snap_name>`, `<list_of_apps>`, `<package_path>` from parsed PackageInfo. Make executable: `chmod +x`.

## Step 5 -- Run smoke tests

```bash
bash <package_path>/snap/smoke_tests.sh 2>&1 | tee /tmp/smoke_test.log
```

### Test failure patterns

| Failure | Fix |
|---|---|
| `snap: command not found` | Not on snapd system; cannot test here |
| `cannot install snap` | Rebuild (corrupt or wrong arch) |
| App exits code 2+ | Missing interface plug -- add to yaml, rebuild |
| `network: permission denied` | Add `network` plug |
| `shared memory` errors | Add `shared-memory` plug with `private: true` |

After each fix, return to Step 3. **Limit: 3 test-fix iterations** before asking user.

## Interface mapping constraints

Consult [SNAP_PATTERNS.md](SNAP_PATTERNS.md) before mapping dependencies to interfaces.

Key rules:
- Only use interface names from https://snapcraft.io/docs/reference/interfaces/
- `shared-memory` for FastRTPS requires `private: true`
- `ros-opt-data` does NOT work on Ubuntu Core -- never add it for Core targets
- `serial-port` requires a gadget slot; warn about manual connection
- Always `confinement: strict` unless user explicitly requests otherwise

## Advanced topics

**FastRTPS/DDS UDP-only transport and Rust/cargo-ament-build workarounds:**
See [FASTRTPS_AND_CARGO.md](FASTRTPS_AND_CARGO.md)

## Smoke test authoring notes

- After `snap install --dangerous`, add `sleep 3` for AppArmor activation
- After starting DDS publishers, add `sleep 3` for participant discovery
- Use `SNAP_REV=$(snap list <name> | tail -1 | awk '{print $3}')` for user data path
- Each `--dangerous` install increments local revision (x1, x2, x3...)
- Verify publisher script paths before DDS live tests (common silent failure)

## Output checklist

Before reporting done:
- [ ] `snap/snapcraft.yaml` exists and is valid YAML
- [ ] `confinement: strict` is set
- [ ] `base:` matches ROS distro (`core22` for Humble, `core24` for Jazzy)
- [ ] All apps declare their plugs
- [ ] `.snap` file built successfully (or report last error clearly)
- [ ] Smoke tests ran (or explain why they could not)
- [ ] `snap/smoke_tests.sh` exists and is executable
