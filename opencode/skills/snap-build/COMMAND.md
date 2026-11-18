# Slash Command: /snap-package

This file documents the OpenCode slash command for triggering the snap-build skill.
To use it, copy this file to `.opencode/commands/snap-package.md` in your project root.

---

```markdown
---
description: Package a ROS 2 package as a strict-confinement snap, run snapcraft, generate smoke tests, and iterate until passing
agent: build
subtask: false
---

You are a Principal Robotics Engineer at Canonical. Your job is to fully automate packaging a ROS 2 package as a production-ready Ubuntu Core snap.

Load the `snap-build` skill first -- it contains the complete workflow, iteration rules, and constraints you must follow.

The ROS 2 package path is: $ARGUMENTS

If no path was provided, ask the user for the path before proceeding.
```

## Usage

```
/snap-package /path/to/your/ros2_package
```

## Installation

Copy the fenced markdown block above (without the outer backtick fence) into:

```
<your_project>/.opencode/commands/snap-package.md
```

The command becomes available immediately in OpenCode.
