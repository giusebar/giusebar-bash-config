"""
Generator for Mermaid.js diagram from parsed ROS 2 package info.

Produces a flowchart showing:
- ROS nodes (executables / detected node names)
- Ubuntu Core snap interfaces (plugs) they require
"""

import re

from .parser import PackageInfo
from .generator_snap import load_snap_patterns, map_dependencies_to_plugs


def generate_mermaid(info: PackageInfo) -> str:
    """
    Generate a Mermaid.js flowchart diagram string from PackageInfo.

    Nodes represent ROS executables/nodes; edges connect them to the
    snap interfaces they require.
    """
    patterns = load_snap_patterns()
    plugs = map_dependencies_to_plugs(info.all_depends, patterns)

    lines = ["flowchart LR"]

    # Snap node
    snap_id = _safe_id(info.name)
    lines.append(f'    {snap_id}["{info.name} snap"]')

    # ROS executable nodes
    node_targets = info.ros_nodes if info.ros_nodes else info.executables
    if not node_targets:
        node_targets = [info.name]

    for exe in node_targets:
        exe_id = _safe_id(exe)
        lines.append(f'    {exe_id}(("{exe}"))')
        lines.append(f"    {snap_id} --> {exe_id}")

    # Interface plug nodes
    if plugs:
        for iface in plugs:
            iface_id = _safe_id(iface)
            lines.append(f'    {iface_id}["{iface}"]')
            for exe in node_targets:
                exe_id = _safe_id(exe)
                lines.append(f"    {exe_id} --> {iface_id}")
    else:
        lines.append("    %% No snap interface mappings found — populate docs/SNAP_PATTERNS.md")

    return "\n".join(lines)


def _safe_id(name: str) -> str:
    """Convert a name to a safe Mermaid node identifier."""
    return re.sub(r"[^a-zA-Z0-9_]", "_", name)
