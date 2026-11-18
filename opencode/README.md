# opencode config

My personal OpenCode setup. Three pillars:

## 1. Reliable tools — `ponytail` plugin

Enabled in `opencode.jsonc`. Keeps changes to the smallest diff that fully
solves the task, and adds review/audit/debt-tracking skills
(`ponytail-review`, `ponytail-audit`, `ponytail-debt`) on top.

## 2. Design — `design-arch` / `design-ui` agents

- `design-arch`: architecture and RFCs. Discusses tradeoffs, writes the
  design doc, won't touch application code until the design is approved.
- `design-ui`: UI/UX review — layout, accessibility, consistency with the
  existing design system, can sketch mockups.

## 3. Robotics packaging — `snap-robotics` / `snapcraft-dev` agents

Snap packaging splits into two different jobs, each with its own agent and
skills:

- `snap-robotics`: packaging/hardening a ROS 2 application as a strict-
  confinement snap (`snap-build`, `snap-jetson-gpu`,
  `snap-production-readiness`).
- `snapcraft-dev`: general-purpose snap packaging for any language, and
  working on snapcraft itself (`snapcraft-packaging`,
  `snapcraft-spread-multipass`).

## Layout

```
agents/   custom agents (design-arch, design-ui, snap-robotics, snapcraft-dev)
skills/   the 5 snapcraft/ROS2 skills backing the two snap agents
AGENTS.md hardware-access safety protocol (container environment)
opencode.jsonc  plugin config (ponytail)
```

`service.json` (local API password) and `cli.json` (terminal UI prefs) are
intentionally not synced — machine-local only.
