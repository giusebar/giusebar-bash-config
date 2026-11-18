"""
Parser for ROS 2 package files: CMakeLists.txt, package.xml, setup.py/setup.cfg,
Cargo.toml, and launch files.

Supports all three ROS 2 build types:
  - ament_cmake   → reads CMakeLists.txt for executables; also scans launch/ files
  - ament_python  → reads setup.py / setup.cfg console_scripts for executables
  - ament_cargo   → reads Cargo.toml [[bin]] (or package name fallback) for executables
"""

import configparser
import re
import xml.etree.ElementTree as ET
from pathlib import Path
from dataclasses import dataclass, field
from typing import Optional

try:
    import tomllib  # Python 3.11+
except ImportError:
    try:
        import tomli as tomllib  # pip install tomli for <3.11
    except ImportError:
        tomllib = None  # type: ignore[assignment]


# ---------------------------------------------------------------------------
# Dataclass
# ---------------------------------------------------------------------------

@dataclass
class PackageInfo:
    name: str = ""
    version: str = ""
    description: str = ""
    maintainer: str = ""
    license: str = ""
    build_type: str = "ament_cmake"   # ament_cmake | ament_python | ament_cargo
    build_depends: list = field(default_factory=list)
    exec_depends: list = field(default_factory=list)
    test_depends: list = field(default_factory=list)
    # All unique dependencies merged
    all_depends: list = field(default_factory=list)
    # Extracted from CMakeLists.txt / setup.py / Cargo.toml
    executables: list = field(default_factory=list)
    libraries: list = field(default_factory=list)
    ros_nodes: list = field(default_factory=list)
    # Launch files found in the package (relative paths)
    launch_files: list = field(default_factory=list)


# ---------------------------------------------------------------------------
# package.xml
# ---------------------------------------------------------------------------

def parse_package_xml(path: Path) -> dict:
    """Parse package.xml and return metadata dict including build_type."""
    tree = ET.parse(path)
    root = tree.getroot()

    def text(tag):
        el = root.find(tag)
        return el.text.strip() if el is not None and el.text else ""

    build_depends = [e.text.strip() for e in root.findall("build_depend") if e.text]
    exec_depends  = [e.text.strip() for e in root.findall("exec_depend")  if e.text]
    test_depends  = [e.text.strip() for e in root.findall("test_depend")  if e.text]
    # format 3: <depend> covers both build + exec
    depends = [e.text.strip() for e in root.findall("depend") if e.text]

    all_depends = sorted(set(build_depends + exec_depends + depends))

    # Build type from <export><build_type>
    build_type = "ament_cmake"
    export_el = root.find("export")
    if export_el is not None:
        bt_el = export_el.find("build_type")
        if bt_el is not None and bt_el.text:
            build_type = bt_el.text.strip()

    return {
        "name":          text("name"),
        "version":       text("version"),
        "description":   text("description"),
        "maintainer":    text("maintainer"),
        "license":       text("license"),
        "build_type":    build_type,
        "build_depends": build_depends + depends,
        "exec_depends":  exec_depends  + depends,
        "test_depends":  test_depends,
        "all_depends":   all_depends,
    }


# ---------------------------------------------------------------------------
# CMakeLists.txt  (ament_cmake)
# ---------------------------------------------------------------------------

def parse_cmake(path: Path) -> dict:
    """Parse CMakeLists.txt — extract executables, libraries, ROS node names."""
    content = path.read_text()

    executables = re.findall(r"add_executable\s*\(\s*(\w+)", content)
    libraries   = re.findall(r"add_library\s*\(\s*(\w+)",    content)
    ros_nodes   = re.findall(r'Node\s*\(\s*["\']([^"\']+)["\']', content)

    return {
        "executables": executables,
        "libraries":   libraries,
        "ros_nodes":   ros_nodes,
    }


# ---------------------------------------------------------------------------
# setup.py / setup.cfg  (ament_python)
# ---------------------------------------------------------------------------

def _parse_setup_py_scripts(path: Path) -> list:
    """
    Extract console_scripts entry point names from setup.py via regex.
    Avoids executing the file — safe static parse.
    """
    content = path.read_text()
    # Match:  'name = module:func'  or  "name = module:func"
    scripts = re.findall(r"""['"](\w[\w\-]*)[ \t]*=[ \t]*[\w\.]+:[\w\.]+['"]""", content)
    return scripts


def _parse_setup_cfg_scripts(path: Path) -> list:
    """Extract console_scripts from setup.cfg [options.entry_points]."""
    cfg = configparser.ConfigParser()
    cfg.read(path)
    scripts: list[str] = []
    section = "options.entry_points"
    if cfg.has_section(section) and cfg.has_option(section, "console_scripts"):
        raw = cfg.get(section, "console_scripts")
        for line in raw.strip().splitlines():
            line = line.strip()
            if "=" in line:
                scripts.append(line.split("=")[0].strip())
    return scripts


def parse_ament_python(pkg_dir: Path) -> dict:
    """
    Parse executables from setup.py and/or setup.cfg for ament_python packages.
    Returns a dict compatible with parse_cmake() return shape.
    """
    executables: list[str] = []

    setup_py  = pkg_dir / "setup.py"
    setup_cfg = pkg_dir / "setup.cfg"

    if setup_py.exists():
        executables.extend(_parse_setup_py_scripts(setup_py))
    if setup_cfg.exists():
        executables.extend(_parse_setup_cfg_scripts(setup_cfg))

    # Deduplicate while preserving first-seen order
    seen: set[str] = set()
    unique: list[str] = []
    for e in executables:
        if e not in seen:
            seen.add(e)
            unique.append(e)

    return {"executables": unique, "libraries": [], "ros_nodes": []}


# ---------------------------------------------------------------------------
# Cargo.toml  (ament_cargo)
# ---------------------------------------------------------------------------

def parse_cargo_toml(path: Path) -> dict:
    """
    Parse Cargo.toml to extract binary names.

    Precedence:
      1. Explicit [[bin]] entries (name field)
      2. Implicit binary: [package] name (if src/main.rs exists)
      3. Any src/bin/*.rs filenames
    """
    executables: list[str] = []

    if tomllib is None:
        # Fallback: regex extraction — handles the common cases
        content = path.read_text()
        # [[bin]] name = "foo"
        bin_names = re.findall(r'\[\[bin\]\][^\[]*?name\s*=\s*"([^"]+)"', content, re.DOTALL)
        if bin_names:
            executables.extend(bin_names)
        else:
            # [package] name = "foo"
            pkg_name = re.search(r'\[package\][^\[]*?name\s*=\s*"([^"]+)"', content, re.DOTALL)
            if pkg_name:
                executables.append(pkg_name.group(1))
    else:
        data = tomllib.loads(path.read_text())
        bin_entries = data.get("bin", [])
        if bin_entries:
            executables.extend(b["name"] for b in bin_entries if "name" in b)
        else:
            # Implicit binary from src/main.rs
            pkg_dir = path.parent
            if (pkg_dir / "src" / "main.rs").exists():
                pkg_name = data.get("package", {}).get("name", "")
                if pkg_name:
                    executables.append(pkg_name)
            # Additional binaries from src/bin/*.rs
            bin_dir = pkg_dir / "src" / "bin"
            if bin_dir.is_dir():
                executables.extend(f.stem for f in bin_dir.glob("*.rs"))

    return {"executables": executables, "libraries": [], "ros_nodes": []}


# ---------------------------------------------------------------------------
# Launch file scanner (all build types)
# ---------------------------------------------------------------------------

_LAUNCH_EXTENSIONS = {".launch.py", ".launch.xml", ".launch.yaml", ".launch"}


def _is_launch_file(path: Path) -> bool:
    """Return True if the file looks like a ROS 2 launch file."""
    name = path.name
    for ext in _LAUNCH_EXTENSIONS:
        if name.endswith(ext):
            return True
    return False


def _extract_nodes_from_launch_py(content: str) -> list[str]:
    """
    Heuristically extract executable names from a Python launch file.
    Looks for Node(executable='foo') or Node(executable="foo") patterns.
    """
    return re.findall(r"""executable\s*=\s*['"]([^'"]+)['"]""", content)


def _extract_nodes_from_launch_xml(content: str) -> list[str]:
    """Extract pkg/exec pairs from XML launch files (<node exec="...">)."""
    return re.findall(r"""exec\s*=\s*['"]([^'"]+)['"]""", content)


def scan_launch_files(pkg_dir: Path) -> tuple[list[str], list[str]]:
    """
    Scan for launch files under pkg_dir.

    Returns:
        launch_files  — relative path strings of all launch files found
        launch_nodes  — executable names declared inside those launch files
    """
    launch_files: list[str] = []
    launch_nodes: list[str] = []

    candidates: list[Path] = []

    # Primary: dedicated launch/ directory
    launch_dir = pkg_dir / "launch"
    if launch_dir.is_dir():
        candidates.extend(launch_dir.rglob("*"))

    # Secondary: any .launch.* file anywhere in the package
    for f in pkg_dir.rglob("*"):
        if f not in candidates and _is_launch_file(f):
            candidates.append(f)

    for f in candidates:
        if not f.is_file():
            continue
        if not _is_launch_file(f):
            continue

        rel = str(f.relative_to(pkg_dir))
        launch_files.append(rel)

        try:
            content = f.read_text(errors="ignore")
        except OSError:
            continue

        if f.suffix == ".py":
            launch_nodes.extend(_extract_nodes_from_launch_py(content))
        elif f.suffix in {".xml", ".yaml"}:
            launch_nodes.extend(_extract_nodes_from_launch_xml(content))

    # Deduplicate nodes while preserving order
    seen: set[str] = set()
    unique_nodes: list[str] = []
    for n in launch_nodes:
        if n not in seen:
            seen.add(n)
            unique_nodes.append(n)

    return launch_files, unique_nodes


# ---------------------------------------------------------------------------
# Top-level entry point
# ---------------------------------------------------------------------------

def parse_package(package_path: str) -> PackageInfo:
    """
    Parse a ROS 2 package directory and return a PackageInfo dataclass.

    Supports ament_cmake, ament_python, and ament_cargo build types.
    package.xml is always required; CMakeLists.txt is only required for
    ament_cmake packages.
    """
    pkg_dir = Path(package_path)

    xml_path = pkg_dir / "package.xml"
    if not xml_path.exists():
        raise FileNotFoundError(f"package.xml not found in {pkg_dir}")

    xml_data  = parse_package_xml(xml_path)
    build_type = xml_data["build_type"]

    executables: list[str] = []
    libraries:   list[str] = []
    ros_nodes:   list[str] = []

    if build_type == "ament_cmake":
        cmake_path = pkg_dir / "CMakeLists.txt"
        if not cmake_path.exists():
            raise FileNotFoundError(f"CMakeLists.txt not found in {pkg_dir} (required for ament_cmake packages)")
        cmake_data = parse_cmake(cmake_path)
        executables = cmake_data["executables"]
        libraries   = cmake_data["libraries"]
        ros_nodes   = cmake_data["ros_nodes"]

    elif build_type == "ament_python":
        py_data     = parse_ament_python(pkg_dir)
        executables = py_data["executables"]

    elif build_type == "ament_cargo":
        cargo_path = pkg_dir / "Cargo.toml"
        if not cargo_path.exists():
            raise FileNotFoundError(f"Cargo.toml not found in {pkg_dir} (required for ament_cargo packages)")
        cargo_data  = parse_cargo_toml(cargo_path)
        executables = cargo_data["executables"]

    else:
        # Unknown build type — attempt CMake fallback, warn but don't crash
        cmake_path = pkg_dir / "CMakeLists.txt"
        if cmake_path.exists():
            cmake_data  = parse_cmake(cmake_path)
            executables = cmake_data["executables"]
            libraries   = cmake_data["libraries"]
            ros_nodes   = cmake_data["ros_nodes"]

    # Scan launch files for all build types
    launch_files, launch_nodes = scan_launch_files(pkg_dir)

    # Merge launch-declared executables; prefer those already found, then add new ones
    known = set(executables)
    for n in launch_nodes:
        if n not in known:
            executables.append(n)
            known.add(n)

    # If no executables found at all, use launch file names (stem) as fallback
    if not executables and launch_files:
        for lf in launch_files:
            stem = Path(lf).stem
            # Strip double extension: "foo.launch" → "foo"
            if "." in stem:
                stem = stem.split(".")[0]
            if stem not in known:
                executables.append(stem)
                known.add(stem)

    return PackageInfo(
        name         = xml_data["name"],
        version      = xml_data["version"],
        description  = xml_data["description"],
        maintainer   = xml_data["maintainer"],
        license      = xml_data["license"],
        build_type   = build_type,
        build_depends= xml_data["build_depends"],
        exec_depends = xml_data["exec_depends"],
        test_depends = xml_data["test_depends"],
        all_depends  = xml_data["all_depends"],
        executables  = executables,
        libraries    = libraries,
        ros_nodes    = ros_nodes,
        launch_files = launch_files,
    )
