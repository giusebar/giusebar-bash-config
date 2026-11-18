#!/usr/bin/env python3
"""
snap_cli.py — Command-line interface for the ROS 2 snap packaging pipeline.

Used by the snap-build skill (loaded inside OpenCode) to parse packages
and generate snapcraft.yaml artifacts.

Commands:
  parse    <package_path>                          Parse and print PackageInfo as JSON
  generate <package_path> [--output <path>]        Generate snapcraft.yaml (stdout + optional file)

Invocation (from the project root):
  python3 -m snapcrafter_for_ros2.snap_cli parse <package_path>
  python3 -m snapcrafter_for_ros2.snap_cli generate <package_path> --output <path>
"""

import argparse
import json
import sys
from pathlib import Path

from .parser import parse_package, PackageInfo
from .generator_snap import generate_snapcraft_yaml


def cmd_parse(args):
    """Parse a ROS 2 package and print PackageInfo as JSON."""
    try:
        info = parse_package(args.package_path)
    except FileNotFoundError as e:
        print(f"ERROR: {e}", file=sys.stderr)
        sys.exit(1)
    except Exception as e:
        print(f"ERROR: Failed to parse package: {e}", file=sys.stderr)
        sys.exit(1)

    data = {
        "name": info.name,
        "version": info.version,
        "description": info.description,
        "maintainer": info.maintainer,
        "license": info.license,
        "build_type": info.build_type,
        "build_depends": info.build_depends,
        "exec_depends": info.exec_depends,
        "test_depends": info.test_depends,
        "all_depends": info.all_depends,
        "executables": info.executables,
        "libraries": info.libraries,
        "ros_nodes": info.ros_nodes,
        "launch_files": info.launch_files,
    }
    print(json.dumps(data, indent=2))


def cmd_generate(args):
    """Generate snapcraft.yaml for a ROS 2 package."""
    try:
        info = parse_package(args.package_path)
    except FileNotFoundError as e:
        print(f"ERROR: {e}", file=sys.stderr)
        sys.exit(1)

    try:
        yaml_content = generate_snapcraft_yaml(info)
    except Exception as e:
        print(f"ERROR: Failed to generate snapcraft.yaml: {e}", file=sys.stderr)
        sys.exit(1)

    # Always print to stdout
    print(yaml_content)

    # Optionally write to file
    if args.output:
        out_path = Path(args.output)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(yaml_content)
        print(f"Written to: {out_path}", file=sys.stderr)


def main():
    parser = argparse.ArgumentParser(
        description="ROS 2 snap packaging pipeline CLI"
    )
    subparsers = parser.add_subparsers(dest="command", required=True)

    # parse command
    p_parse = subparsers.add_parser("parse", help="Parse a ROS 2 package and print PackageInfo as JSON")
    p_parse.add_argument("package_path", help="Path to the ROS 2 package directory")

    # generate command
    p_generate = subparsers.add_parser("generate", help="Generate snapcraft.yaml for a ROS 2 package")
    p_generate.add_argument("package_path", help="Path to the ROS 2 package directory")
    p_generate.add_argument("--output", "-o", help="Write snapcraft.yaml to this file path (e.g. <pkg>/snap/snapcraft.yaml)")

    args = parser.parse_args()

    if args.command == "parse":
        cmd_parse(args)
    elif args.command == "generate":
        cmd_generate(args)


if __name__ == "__main__":
    main()
