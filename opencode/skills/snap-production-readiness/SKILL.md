---
name: snap-production-readiness
description: >
  Hardens an already-packaged snap (most examples are ROS 2, but the patterns
  generalize) into a production-ready, Ubuntu-Core-friendly package: adopting
  a foundational/content-sharing runtime snap to shrink size and share
  updates, wiring a CI workflow (canonical/robotics-actions-workflows),
  designing a minimal-surface configuration model (managed default file +
  install/configure hooks + one quick-set key + full config-file override),
  validating app-specific naming/syntax constraints before they crash the
  daemon, and trimming dead options/verbose comments. Use when asked to make
  a snap "production ready", "harden" a snap, review a snap for production,
  add a content-sharing/foundational snap, reduce snap size, or set up snap
  CI. This is a post-packaging hardening pass -- for the initial
  snapcraft.yaml/packaging pipeline, see the snap-build or
  snapcraft-packaging skills instead.
---

# Hardening a snap for production

This skill assumes a snap already builds and runs (see `snap-build` or
`snapcraft-packaging` for that step). It covers what separates a snap that
merely works from one that's ready for real deployments and fleets of
Ubuntu Core devices. Work through the sections below as a checklist; not
every project needs every item, but each was a genuine issue hit in
practice, not theoretical.

## 1. Adopt a foundational/content-sharing runtime snap (ROS 2)

If the snap bundles a large shared runtime (a full ROS 2 distro is the
common case), check whether a foundational content-sharing snap exists for
it before shipping your own copy in every single app snap.

For ROS 2 there's a snapcraft extension per distro/variant that switches
from "bundle everything" to "share via a content interface":

```yaml
apps:
  my-app:
    extensions: [ros2-jazzy-ros-base]   # instead of ros2-jazzy
```

(requires `SNAPCRAFT_ENABLE_EXPERIMENTAL_EXTENSIONS=1`; verify available
variants with `snapcraft extensions` under that env var). Variants exist per
ROS metapackage: `ros-core`, `ros-base`, `desktop`, etc. -- match the
variant to what your package actually needs; extra packages beyond the
variant's scope (e.g. `cv_bridge`, `image_transport_plugins` are NOT in
`ros-base`) still get staged normally via the colcon plugin's own dependency
resolution.

This is a drop-in replacement -- swapping the extension name auto-injects
everything else needed (a root-level `content` plug with
`default-provider`, `colcon-ros-build-snaps` for the build-time SDK,
`PYTHONPATH` additions, a slimmed-down internal `ros2-launch` part). You
should not need to hand-write any of that.

**What to verify after switching:**

- **Size actually dropped.** Compare `.snap` file size before/after.
- **No new "missing dependency" library-linter warnings**, especially on
  your own package's `.so` files. A narrower extension may stop
  transitively pulling in libraries (`libgomp1`, `libdav1d7`,
  `libcurl3t64-gnutls`, `libslang2` were real examples) that the old
  self-contained extension pulled in for free. If the linter flags your own
  package's library as missing a dependency, add it to `stage-packages`
  explicitly -- don't just suppress the lint warning, it likely means
  `dlopen()`/load failure at runtime.
- **Content interface must be connected for the app to run at all.**
  `default-provider` only auto-installs and auto-connects for snaps
  installed **from the Snap Store**. Sideloaded/`--dangerous` installs
  (local dev, CI) are NOT auto-connected -- this is a snapd behavior, not a
  packaging bug, but it WILL make the app fail with a cryptic dynamic
  linker error (`libclass_loader.so: cannot open shared object file`) if
  missed. Always:
  ```
  sudo snap connect <snap>:<content-plug-name> <provider-snap>
  sudo snap restart <snap>
  ```
  and add this step to every test script / CI job that sideloads the snap.
- **Fail fast with a clear message** in the app's entrypoint if the content
  isn't connected, instead of letting the underlying binary crash with a
  linker error:
  ```bash
  if [ ! -d "$SNAP/opt/ros/underlay_ws/opt/ros/$ROS_DISTRO" ]; then
    echo "my-app: the '<content-tag>' content interface is not connected." >&2
    echo "my-app: run: sudo snap connect $SNAP_NAME:<plug> <provider> && sudo snap restart $SNAP_NAME" >&2
    exit 1
  fi
  ```
- **Launch via `ros2 run <pkg> <exe>`** instead of exec'ing the built binary
  path directly, once the content snap provides `ros2` CLI on `PATH` (it
  does, once connected + `local_setup.bash` sourced). Verify the package is
  discoverable first: `resource_index/packages/<pkg>` must exist under the
  snap's own `opt/ros/<prefix>/share/ament_index/`. Also guard with
  `command -v ros2` in case PATH wiring ever regresses -- fail with a clear
  "please report a bug" message rather than a bare "command not found".
- **Trade-off to accept and document**: the content snap can be refreshed
  independently of your app snap by snapd, which is a shared blast-radius
  (and shared security-patch-delivery) trade-off. Also note for
  network-isolated/factory-seeded Ubuntu Core images: `default-provider`
  auto-install needs store access at runtime; for offline devices the
  content snap must be included in the model assertion/seed at
  image-build time instead.

## 2. Minimal, validated configuration surface

Resist the urge to expose a `snap set` key for every single parameter the
underlying app accepts. Every extra key is a permanent maintenance
liability (you must track every new upstream parameter forever) and most
apps that already accept a config file (ROS params YAML, JSON, TOML, ...)
don't need per-key snap options duplicating that file's own schema.

**Pattern that worked well:**

- **`install` hook** (runs once, at first install only -- not on refresh):
  seed a managed, human-editable default config file under `$SNAP_COMMON`
  from a template bundled in the snap, idempotently (never overwrite an
  existing file):
  ```bash
  mkdir -p "$SNAP_COMMON/config"
  if [ ! -f "$SNAP_COMMON/config/app.yaml" ]; then
    cp "$SNAP/usr/share/<snap>/default-config.yaml" "$SNAP_COMMON/config/app.yaml"
  fi
  ```
- **`configure` hook defensive re-seed**: `install` does NOT re-run on
  refresh, so upgraders from an older snap revision that predates the
  `install` hook need the same seed check repeated in `configure`.
- **One quick-set key** for the single most common tweak (e.g. a device
  path), named to match the underlying config key it edits, using the
  snap-set dash convention instead of the app's own underscore convention
  (`video-device` for a `video_device` param) -- see naming note below.
  Implement as a targeted `sed` patch of the known template line, not a
  full regenerate, so it never clobbers other hand-edited fields:
  ```bash
  sed -i "s|video_device: \"[^\"]*\"|video_device: \"$VIDEO_DEVICE\"|" "$MANAGED_FILE"
  ```
  Only apply this patch when no full-override file is configured (see
  next point) -- document that the shortcut is ignored otherwise.
- **Full override via `config-file`**: accept either a local path (must
  live under `$SNAP_COMMON` so the strictly-confined snap can read it
  without extra interfaces) or a URL (downloaded fresh on **every** daemon
  start, to a *different* filename than the managed default -- never reuse
  the same path, or a URL override will silently clobber your seeded
  default). This takes precedence over everything else; document the
  precedence explicitly.
- **Everything else**: tell users to edit the managed file directly + run
  `sudo snap restart <snap>` to apply. No snap-set key needed for every
  field.
- **Snap-set key naming**: snapd only *warns* (doesn't reject) on
  underscore keys for `base: core24` and earlier, but **hard-rejects** them
  for `base: core26+`. Use dash-separated keys everywhere for
  forward-compatibility, even when the underlying config uses underscores.

**Validate app-specific syntax constraints in the hook, not at runtime.**
If the wrapped application enforces its own naming/format rules (ROS 2
namespaces/node names allow only `[a-zA-Z_][a-zA-Z0-9_]*` per segment, no
dashes, for example), validate `snap set` values against those exact rules
in the `configure` hook and fail immediately with
`snapctl set-health blocked "<actionable message>"` plus a suggested fix.
Otherwise the failure surfaces as a cryptic crash-loop three log lines deep
at runtime (e.g. `rcl`'s "Couldn't parse remap rule" abort) instead of an
immediate, fixable `snap set` error:
```bash
is_valid_token() { printf '%s' "$1" | grep -qE '^[a-zA-Z_][a-zA-Z0-9_]*$'; }
if [ -n "$NAMESPACE" ] && ! validate_namespace "$NAMESPACE"; then
  suggestion="$(printf '%s' "$NAMESPACE" | tr '-' '_')"
  echo "my-app: invalid namespace '$NAMESPACE' -- ... Try: namespace=$suggestion" >&2
  snapctl set-health blocked "invalid namespace '$NAMESPACE': ... e.g. $suggestion"
  exit 1
fi
```

**Be deliberate about the default health/readiness gate.** Decide
explicitly whether the daemon should auto-start against a guessed default
(e.g. `/dev/video0`) or stay in a `waiting` health state until the admin
opts in with real configuration -- don't let this be an accidental
side-effect of another change (e.g. seeding a non-empty default in the
config template silently removes the "waiting" gate if the readiness check
only looks at whether the field is non-empty). Whichever you choose, base
readiness on the **persisted state of the config**, not the ephemeral
`snap set` value for the current hook run, so health stays correct across
a later `snap unset`:
```bash
if [ -n "$CONFIG_FILE" ]; then READY=true
elif grep -qE 'video_device: "[^"]+"' "$MANAGED_FILE"; then READY=true
fi
```

## 3. CI/CD

For robotics/ROS snaps, use Canonical's reusable workflow instead of
hand-rolling build/test/publish:

```yaml
jobs:
  snap:
    permissions:
      contents: read
    uses: canonical/robotics-actions-workflows/.github/workflows/snap.yaml@main
    secrets:
      snapstore-login: ${{ secrets.SNAPSTORE_LOGIN }}
    with:
      snapcraft-enable-experimental-extensions: true   # if using a ros2-*-ros-base/experimental extension
      snap-install-args: --dangerous
      snap-test-script: |
        #!/bin/bash
        set -euxo pipefail
        # If using a content-sharing extension, connect it -- CI sideloads
        # with --dangerous, so this does NOT happen automatically:
        sudo snap connect "$SNAP_NAME":<plug> <provider>
        ...
```

- Grant only `contents: read` at the job level (least privilege); the
  reusable workflow documents exactly what each sub-workflow needs.
- Mirror every manual "gotcha" step (content-interface connect, etc.) in
  the CI test script -- CI uses the same sideloaded install path as local
  dev, so it hits the same auto-connect gap.
- Add regression tests for every hardening fix as you make it (config-file
  precedence, invalid-value rejection, naming validation, ...) so CI keeps
  catching them.

## 4. Testing pyramid (cheapest to most expensive)

1. **Static**: `bash -n`, `shellcheck` on every hook/script; `python3 -c
   "import yaml; yaml.safe_load(open(...))"` on every YAML file.
2. **Standalone hook/launcher testing without snapd**: fake `snapctl` as a
   simple script backed by a flat key=value file, export `SNAP`,
   `SNAP_DATA`, `SNAP_COMMON`, `SNAP_NAME` as plain directories, and run the
   hook/launcher scripts directly. This catches almost every logic bug
   (precedence, validation, health-state transitions, file-path collisions)
   in seconds, without needing a real build or install:
   ```bash
   cat > snapctl <<'EOF'
   #!/bin/bash
   STORE="./store.env"; touch "$STORE"
   case "$1" in
     get) key="${2//-/_}"; grep -E "^${key}=" "$STORE" | tail -1 | cut -d= -f2- ;;
     set) shift; for kv in "$@"; do key="${kv%%=*}"; key="${key//-/_}"; val="${kv#*=}"
          grep -v -E "^${key}=" "$STORE" > "$STORE.tmp" 2>/dev/null; mv "$STORE.tmp" "$STORE"
          echo "${key}=${val}" >> "$STORE"; done ;;
     set-health) echo "HEALTH: $2 $3" >&2 ;;
     start|restart) echo "SNAPCTL: $*" >&2 ;;
   esac
   EOF
   ```
   Test every branch: valid input, invalid input (exact reproduction of a
   real bug report), precedence between two competing options, and state
   surviving an "unset".
3. **Real build**: `snapcraft` (LXD backend preferred; large ROS builds can
   take a long time on slow networks -- prefer a single long-timeout
   foreground call over backgrounding, since backgrounded builds can get
   silently killed when the invoking shell session ends).
4. **Packaged-content diff check**: `unsquashfs` the built `.snap` and diff
   hooks/scripts against source to catch install-step bugs (wrong
   permissions, stale copies, build caching serving an old version):
   ```bash
   unsquashfs -d out pkg.snap meta/hooks usr/bin/my-launcher
   diff out/meta/hooks/configure snap/hooks/configure && echo IDENTICAL
   ```
5. **Library linter review**: check `snapcraft`'s own lint output for new
   "missing dependency" warnings (not just "unused library" -- those are
   informational) after any dependency-set change.
6. **Smoke test script** (`snap/smoke_tests.sh`): a real `snap install
   --dangerous`, connect required interfaces, exercise every config
   pathway with safe/fake values (e.g. a non-existent device path), and
   leave real-hardware steps as clearly-marked manual/interactive steps.
7. **CI**: automate everything from steps 3-6 above on every push/PR.

## 5. Code and docs hygiene

- Comments should explain **why**, not restate the code. Every comment
  that survived review in this pass explained a non-obvious constraint
  (why a lib needs explicit staging, why a health check exists, why two
  file paths must differ) -- delete comments that just repeat the next
  line.
- Trim removed features fully: if a `snap set` key is removed, remove it
  from the hook, the launcher, the README, the CI test script, and the
  smoke test script in the same change -- a stale doc reference to a
  removed key or deleted test script is a common, easy-to-miss loose end.
  Grep for the old key/filename across the whole repo before calling a
  removal done.
- Keep one canonical README location (don't let docs fork between
  `snap/README.md` and a root `README.md`).

## 6. Quick checklist

- [ ] Foundational/content-sharing extension used where one exists for the
      runtime being bundled (ROS 2: check `ros2-<distro>-ros-base` etc.)
- [ ] Content interface connect step documented + scripted for
      sideloaded/CI installs; app fails fast with an actionable message if
      not connected
- [ ] Library linter shows no new "missing dependency" warnings, especially
      on the package's own libraries
- [ ] Config surface is minimal: managed default file + install/configure
      hook seeding + at most one quick-set shortcut key + full config-file
      override, not a key per parameter
- [ ] Snap-set keys are dash-separated (core26-safe)
- [ ] App-specific naming/format constraints validated in the hook with an
      actionable error, not left to crash the daemon at runtime
- [ ] Health/readiness gate is a deliberate choice, based on persisted
      config state
- [ ] CI wired via `canonical/robotics-actions-workflows` (or equivalent)
      with least-privilege permissions and the same manual gotchas as local
      dev scripted into the test step
- [ ] Standalone hook tests exist for every validation/precedence rule
- [ ] Packaged content diffed against source at least once per change
- [ ] READMEs and test scripts updated in the same change as any removed
      key/file -- no stale references
