"""
Generator for snapcraft.yaml from parsed ROS 2 package info.

Interface mappings are derived from docs/SNAP_PATTERNS.md rules (hardcoded
in this module as _DEP_TO_PLUGS). All interface names are verified against
https://snapcraft.io/docs/reference/interfaces/.
"""

import re
from pathlib import Path

from .parser import PackageInfo

import yaml


# Hardcoded mapping derived directly from docs/SNAP_PATTERNS.md rules (verified
# against https://snapcraft.io/docs/reference/interfaces/).
# Key: ROS 2 package/dependency name  →  Value: list of plug spec dicts
#
# Each plug spec is a dict with at minimum {"interface": "<name>"}.
# Extra attributes (e.g. private: true for shared-memory) are included
# where required by the interface specification.
_DEP_TO_PLUGS: dict[str, list[dict]] = {
    # --- Camera / Sensors ---
    "sensor_msgs":          [{"interface": "camera"}],
    "cv_bridge":            [{"interface": "camera"}],
    "image_transport":      [{"interface": "camera"}],
    # --- Networking ---
    "nav_msgs":             [{"interface": "network"}, {"interface": "network-bind"}],
    "nav2_msgs":            [{"interface": "network"}, {"interface": "network-bind"}],
    "nav2_bringup":         [{"interface": "network"}, {"interface": "network-bind"}],
    "rclcpp_action":        [{"interface": "network"}, {"interface": "network-bind"}],
    "action_msgs":          [{"interface": "network"}, {"interface": "network-bind"}],
    # --- Hardware / Serial ---
    "serial_driver":        [{"interface": "serial-port"}, {"interface": "hardware-observe"}],
    "ros2_control":         [{"interface": "serial-port"}, {"interface": "hardware-observe"}],
    "hardware_interface":   [{"interface": "serial-port"}, {"interface": "hardware-observe"}],
    # geometry_msgs alone does NOT imply serial-port; only when used with
    # hardware control packages. Include it here only as a secondary trigger
    # when other hardware deps are also present (handled in map fn below).
    # --- Shared Memory (FastRTPS / rmw) ---
    # private: true enables auto-connect; required for intra-snap shm use.
    "rmw_fastrtps_cpp":         [{"interface": "shared-memory", "private": True}],
    "rmw_fastrtps_dynamic_cpp": [{"interface": "shared-memory", "private": True}],
    "fastrtps":                 [{"interface": "shared-memory", "private": True}],
}

# Dependencies that add hardware-control plugs ONLY if other hardware deps
# are already present (secondary triggers).
_HARDWARE_SECONDARY = {"geometry_msgs"}
_HARDWARE_PRIMARY = {
    "serial_driver", "ros2_control", "hardware_interface",
}

# ROS distro detection: ordered list of (marker_substring, ros_distro, snap_base).
# Checked against the joined dependency string; first match wins.
_DISTRO_MARKERS: list[tuple[str, str, str]] = [
    ("jazzy",    "jazzy",    "core24"),
    ("iron",     "iron",     "core22"),
    ("humble",   "humble",   "core22"),
    ("galactic", "galactic", "core20"),
    ("foxy",     "foxy",     "core20"),
]

# Non-ROS packages required by the colcon plugin in every build.
_COLCON_BUILD_PACKAGES = [
    "python3-colcon-common-extensions",
    "python3-rosdep",
]

# Extra build packages required for ament_cargo packages.
_COLCON_CARGO_BUILD_PACKAGES = [
    "cargo",
    "rustc",
    "python3-colcon-cargo",
    "python3-colcon-ros",
]

# Apt package names that already have the correct form (no ros-<distro>- prefix needed).
_APT_PASSTHROUGH_PREFIXES = ("python3-", "lib", "ros-")
_APT_PASSTHROUGH_EXACT = {
    "cmake", "git", "wget", "curl", "make", "gcc", "g++",
}


def _detect_ros_distro(depends: list) -> tuple[str, str]:
    """
    Guess the ROS 2 distro and snapcraft base from dependency names.
    Returns (ros_distro, snap_base). Defaults to ("humble", "core22").
    """
    dep_str = " ".join(depends).lower()
    for marker, distro, base in _DISTRO_MARKERS:
        if marker in dep_str:
            return distro, base
    return "humble", "core22"


def _ros_dep_to_apt(dep: str, distro: str) -> str:
    """
    Convert a ROS package name to its Ubuntu apt package name.

    Examples (distro=humble):
      rclcpp        → ros-humble-rclcpp
      sensor_msgs   → ros-humble-sensor-msgs
      python3-yaml  → python3-yaml       (passthrough)
      libopencv-dev → libopencv-dev      (passthrough)
    """
    if dep in _APT_PASSTHROUGH_EXACT:
        return dep
    for prefix in _APT_PASSTHROUGH_PREFIXES:
        if dep.startswith(prefix):
            return dep
    # ROS packages: underscores → hyphens in apt names
    return f"ros-{distro}-{dep.replace('_', '-')}"


def load_snap_patterns() -> dict:
    """
    Return the dep→plugs mapping derived from docs/SNAP_PATTERNS.md rules.

    The mapping is hardcoded rather than parsed from prose, since SNAP_PATTERNS.md
    is a spec document and its authoritative rules are encoded in _DEP_TO_PLUGS.

    Returns a dict: dep_name -> list of plug spec dicts.
    """
    return dict(_DEP_TO_PLUGS)


def map_dependencies_to_plugs(depends: list, patterns: dict) -> dict:
    """
    Map a list of ROS dependency names to snap plugs using patterns dict.

    Returns a dict keyed by plug name, suitable for the snapcraft.yaml
    `plugs` section. Each value is the plug attribute dict.

    Special case: geometry_msgs only triggers hardware plugs when at least
    one primary hardware dep (serial_driver, ros2_control, hardware_interface)
    is also present.
    """
    dep_set = set(depends)
    has_hardware_primary = bool(dep_set & _HARDWARE_PRIMARY)

    plugs: dict[str, dict] = {}

    for dep in depends:
        specs = patterns.get(dep)
        if not specs:
            if dep in _HARDWARE_SECONDARY and has_hardware_primary:
                specs = [{"interface": "serial-port"}, {"interface": "hardware-observe"}]
            else:
                continue

        for spec in specs:
            plug_key = spec["interface"]
            if plug_key not in plugs:
                plugs[plug_key] = dict(spec)

    return plugs


def _sanitize_app_name(name: str) -> str:
    """
    Snap app names must match [a-z0-9]([a-z0-9-]*[a-z0-9])? — lowercase,
    hyphens allowed, no underscores, no leading/trailing hyphens.
    """
    name = name.lower().replace("_", "-")
    name = re.sub(r"[^a-z0-9-]", "", name)
    name = name.strip("-")
    return name or "app"


def generate_snapcraft_yaml(info: PackageInfo) -> str:
    """
    Generate a strict-confinement snapcraft.yaml string from PackageInfo.
    Supports ament_cmake, ament_python, and ament_cargo build types.
    Always validates the output with PyYAML before returning.
    """
    patterns = load_snap_patterns()
    plugs = map_dependencies_to_plugs(info.all_depends, patterns)

    ros_distro, snap_base = _detect_ros_distro(info.all_depends)

    # Build package list — add cargo toolchain for ament_cargo packages
    extra_build = _COLCON_CARGO_BUILD_PACKAGES if info.build_type == "ament_cargo" else []
    build_apt = sorted(set(
        _COLCON_BUILD_PACKAGES +
        extra_build +
        [_ros_dep_to_apt(d, ros_distro) for d in info.build_depends]
    ))
    stage_apt = sorted(set(
        [_ros_dep_to_apt(d, ros_distro) for d in info.exec_depends]
    ))

    # Command path: all three build types use the same colcon install layout.
    # Launch files get a ros2 launch wrapper instead of a direct binary call.
    launch_file_set = set(info.launch_files)

    def _command_for(exe: str) -> str:
        # Check if this executable name corresponds to a launch file
        for lf in info.launch_files:
            stem = Path(lf).stem
            if "." in stem:
                stem = stem.split(".")[0]
            if stem == exe or exe == Path(lf).name:
                return f"opt/ros/{ros_distro}/bin/ros2 launch {info.name} {Path(lf).name}"
        return f"opt/ros/{ros_distro}/lib/{info.name}/{exe}"

    # Build apps section
    apps: dict = {}
    plug_list = list(plugs.keys())
    for exe in info.executables:
        app_key = _sanitize_app_name(exe)
        apps[app_key] = {
            "command": _command_for(exe),
            "plugs": plug_list if plug_list else [],
        }

    # Snap name must also be sanitized (lowercase, hyphens only)
    snap_name = _sanitize_app_name(info.name)

    # ROS apt repository entry — required so the LXD build container can
    # resolve ros-<distro>-* packages.  The key URL and signing key vary by
    # distro base (core22 → Ubuntu 22.04 / Jammy; core24 → Ubuntu 24.04 / Noble).
    ubuntu_codename = "noble" if snap_base == "core24" else "jammy"
    ros_repo = {
        "type": "apt",
        "url": "http://packages.ros.org/ros2/ubuntu",
        "suites": [ubuntu_codename],
        "components": ["main"],
        "key-id": "C1CF6E31E6BADE8868B172B4F42ED6FBAB17C654",
        "key-server": "keyserver.ubuntu.com",
    }

    snap: dict = {
        "name": snap_name,
        "version": info.version or "0.1.0",
        "summary": (info.description[:78] if info.description
                    else f"ROS 2 package {info.name}"),
        "description": info.description or f"ROS 2 package {info.name}",
        "confinement": "strict",
        "grade": "stable",
        "base": snap_base,
        "package-repositories": [ros_repo],
        "parts": {
            info.name: {
                "plugin": "colcon",
                "source": ".",
                "build-packages": build_apt,
                "stage-packages": stage_apt,
            }
        },
    }

    if apps:
        snap["apps"] = apps

    if plugs:
        snap["plugs"] = plugs

    result = yaml.dump(snap, default_flow_style=False, sort_keys=False, allow_unicode=True)

    # Validate round-trip
    yaml.safe_load(result)

    return result
