---
name: snapcraft-spread-multipass
description: Use when running snapcraft's spread tests from source with a locally built snapcraft snap on the multipass backend (e.g. tests/spread/extensions, ros2-jazzy/humble tasks). Covers building the snap, placing it where prepare.sh expects it, selecting the multipass backend, running manual suites, reuse, and cleanup. Trigger on "run spread", "spread multipass", "spread from source", "build snapcraft snap for spread".
---

# Running snapcraft spread tests from source (multipass, local build)

This is the fixed, verified procedure for iterating on snapcraft's spread tests
using a **snapcraft snap built from the local checkout** and the **multipass**
backend. Run every command from the **snapcraft repo root** (the directory that
contains `spread.yaml`), unless stated otherwise.

## Mental model (why the steps are what they are)

- `spread.yaml` sets `path: /snapcraft/`. Spread syncs the whole repo into each
  instance at `/snapcraft/`. So a host file at `<repo>/tests/foo.snap` appears
  in the instance as `/snapcraft/tests/foo.snap`.
- `tests/spread/tools/prepare.sh` → `install_snapcraft()` decides how snapcraft
  gets installed inside the instance:
  - If `SNAPCRAFT_CHANNEL` is **set** → it installs from that store channel
    (this bypasses your local build entirely).
  - If `SNAPCRAFT_CHANNEL` is **unset/empty** → it runs
    `snap install --classic --dangerous /snapcraft/tests/*.snap`.
- Therefore, to test your local build you must (a) leave `SNAPCRAFT_CHANNEL`
  unset and (b) put your freshly built snap in `<repo>/tests/`. A snap left at
  the repo root will NOT be picked up.

## Prerequisites (check once)

- `multipass`, `snapcraft`, and `go` are available.
  - `which multipass snapcraft go`
- **`spread` must be built from source** (do NOT `go install ...@latest`; a
  pinned/patched local checkout is required). Clone `canonical/spread`
  (`https://github.com/canonical/spread.git`) and build it:
  ```bash
  # in the spread source checkout
  go build -o bin/spread ./cmd/spread
  ```
  This yields `bin/spread`. Invoke that binary directly (it is typically NOT on
  PATH) using its full path, or add its directory to PATH for the session.
  Building with `go install ./cmd/spread` from the checkout instead drops the
  binary in `$GOPATH/bin` (e.g. `~/go/bin/spread`).
- The `snapd-testing-tools` submodule is populated, or the spread `prepare`
  aborts:
  - `git submodule update --init` (run in the snapcraft repo root)
  - Verify: `tests/spread/tools/snapd-testing-tools/` is non-empty.

## Procedure

### 1. Build the snapcraft snap from source

From the repo root:

```bash
snapcraft pack
```

This produces `snapcraft_<version>_<arch>.snap` in the repo root.

### 2. Put the snap where prepare.sh looks

```bash
rm -f tests/*.snap          # avoid stale/ambiguous snaps (glob is tests/*.snap)
mv snapcraft_*.snap tests/
```

Only one snap should match `tests/*.snap`; multiple matches make the install
step ambiguous.

### 3. Make sure you are NOT pinned to a store channel

```bash
unset SNAPCRAFT_CHANNEL
```

(If it is set, prepare.sh installs snapcraft from the store and silently ignores
your local build.)

### 4. Run spread against the multipass backend

The task selector format is `multipass:<system>:<test-path>`. Systems available
for multipass in `spread.yaml`: `ubuntu-22.04-64`, `ubuntu-24.04-64`,
`ubuntu-26.04-64`.

Use the locally built binary (shown here as `spread`; substitute the full path
to your built `bin/spread` if it is not on PATH):

```bash
# a single task
spread -v multipass:ubuntu-24.04-64:tests/spread/extensions/ros2-jazzy-meta-talker-listener

# a whole suite/directory
spread -v multipass:ubuntu-24.04-64:tests/spread/plugins/craft-parts/
```

Notes:
- Match the system to the test's own `systems:` list. E.g. the humble
  talker-listener task requires `ubuntu-22.04*`; the jazzy one requires
  `ubuntu-24.04*`. Selecting the wrong Ubuntu series silently skips the task.
- Multipass launches with `--disk 20G --memory 2G` per the backend `allocate`
  block; ensure the host can spare that.

### 5. Manual suites must be named explicitly

Suites marked `manual: true` in `spread.yaml` are skipped unless you name them
directly. This includes:
- `tests/spread/extensions/` (the ros2 extension tests)
- `tests/spread/snaps/`
- `tests/spread/store/`, `tests/spread/pro/`

Naming the exact path (as in step 4) is enough to opt in.

## Fast iteration with reuse

Re-provisioning multipass every run is slow. Keep the instance between runs:

```bash
# first run: create and keep the instance
spread -reuse -v multipass:ubuntu-24.04-64:tests/spread/extensions/ros2-jazzy-meta-talker-listener
```

Spread writes reuse state to `.spread-reuse.<pid>.yaml` and increments the
`.spread_multipass` counter in the repo root. Subsequent `-reuse` runs reconnect
to the kept instance. When you change snapcraft itself, rebuild (steps 1–2) — a
kept instance still re-runs `prepare` and reinstalls from `tests/*.snap`, so it
picks up the new snap.

To tear kept instances down:

```bash
spread -discard multipass:ubuntu-24.04-64
# or manually:
multipass list
multipass delete --purge <instance-name>
```

## Common failures → cause

- "Expected a snap to exist in /snapcraft/tests/" → you skipped step 2, or the
  snap is at the repo root instead of `tests/`.
- Test uses the store snapcraft, not your changes → `SNAPCRAFT_CHANNEL` is set
  (step 3), or an old snap is still in `tests/`.
- "submodule 'snapd-testing-tools' does not exist" → run
  `git submodule update --init`.
- Task appears to do nothing / is skipped → wrong Ubuntu series for the task's
  `systems:`, or the suite is `manual: true` and you selected the parent dir
  loosely instead of naming it.

## Quick checklist

0. Build spread from source: `go build -o bin/spread ./cmd/spread` (in the spread checkout)
1. `git submodule update --init`
2. `snapcraft pack`
3. `rm -f tests/*.snap && mv snapcraft_*.snap tests/`
4. `unset SNAPCRAFT_CHANNEL`
5. `<path-to>/spread -v multipass:<system>:<test-path>` (add `-reuse` when iterating)
