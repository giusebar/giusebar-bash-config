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

## 3. Ship pipeline — `ship` agent + `/ship` command

`ship` orchestrates explore → plan (adversarially reviewed) → implement →
review → commit, via subagents `ship-explore`, `ship-plan`, `ship-adversary`,
`ship-review-opus`, `ship-review-sol`. Run with `/ship <task>` (cost estimate:
`/ship-cost`).

## 4. Robotics packaging — `snap-robotics` / `snapcraft-dev` agents

Snap packaging splits into two different jobs, each with its own agent and
skills:

- `snap-robotics`: packaging/hardening a ROS 2 application as a strict-
  confinement snap (`snap-build`, `snap-nvidia-gpu`,
  `snap-production-readiness`).
- `snapcraft-dev`: general-purpose snap packaging for any language, and
  working on snapcraft itself (`snapcraft-packaging`,
  `snapcraft-spread-multipass`).

## Borrowed skills (not mine, kept for attribution/licensing)

- `grill-me` / `grilling` — interviews you about a plan round-by-round until
  nothing is assumed, before any code gets written. By Matt Pocock
  ([mattpocock/skills](https://github.com/mattpocock/skills), MIT).
- `handoff` — compacts a session into a doc so a fresh session/agent can pick
  up the work. By Matt Pocock (same repo, MIT).
- `stop-slop` — strips AI writing tells (em dashes, throat-clearing, filler)
  from generated prose. By Hardik Pandya
  ([hardikpandya/stop-slop](https://github.com/hardikpandya/stop-slop), MIT).

## Layout

```
agents/   custom agents (design-arch, design-ui, ship + ship-*, snap-robotics,
          snapcraft-dev)
commands/ slash commands (ship, ship-cost)
skills/   the 5 snapcraft/ROS2 skills, plus borrowed grill-me/handoff/stop-slop
AGENTS.md hardware-access safety protocol (container environment)
opencode.jsonc  plugin config (ponytail)
```

`service.json` (local API password) and `cli.json` (terminal UI prefs) are
intentionally not synced — machine-local only.
