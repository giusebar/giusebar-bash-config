---
name: snap-jetson-gpu
description: >
  Package a GPU-accelerated inference node (ONNX Runtime / TensorRT / CUDA,
  usually ROS 2) as a STRICT-confinement snap on an NVIDIA Jetson / Tegra
  (Orin, L4T r36 / JetPack 6). Covers the hard problems: getting the Tegra GPU
  driver USERSPACE SHIMS into the snap reproducibly AND version-matched to the
  running kernel nvgpu driver (a skew shows up as "chip Id=0" /
  "NvRmGpuLibOpen failed", NOT a missing library), without shadowing snapd's
  opengl-injected host libs; and getting GPU DEVICE-NODE access, which the
  opengl interface usually already provides (so system-files is normally
  UNnecessary). Plus bundling/caching TensorRT engines. Use when asked to snap
  a Jetson/Tegra CUDA or TensorRT workload, when CUDA works unconfined but
  fails inside a strict snap (libcuda/libnvos/libnvdla not found, chip Id=0,
  NvRmGpuLibOpen failed, CUDA 999, only CPUExecutionProvider active), or when
  depth/detection output is wrong/blank only inside the snap. For generic
  snapcraft.yaml authoring see snap-build / snapcraft-packaging; for size/CI/
  config hardening see snap-production-readiness. This is the Jetson-GPU-
  specific layer on top of those.
---

# Packaging a Jetson / Tegra GPU workload as a strict snap

Getting CUDA/TensorRT to run under **strict confinement** on a Jetson comes
down to one dominant problem — staging the driver libraries **version-matched to
the kernel nvgpu driver** — plus device-node access (usually free via `opengl`)
and an engine-caching concern. The failures are misleading (a version skew looks
like a device-access problem), so treat this as a checklist.

This skill is the hard-won, generalizable method. A concrete, complete worked
example lives in the `so101-ros-physical-ai` repo:
`so101_depth_demo/snap/snapcraft.yaml` + `docs/ai_vision_ros2_nvidia.md`
(snap `ai-vision-ros2`, Depth Anything V2 + ORT TensorRT on an Orin).

---

## 0. Base / Python / ROS constraints (decide first)

The Jetson `onnxruntime-gpu` wheels (jetson-ai-lab index) are **cp310 =
Python 3.10** only. That forces:

- **`base: core22`** (Ubuntu 22.04 = Python 3.10). `core24`/Py3.12 cannot load
  the cp310 wheel.
- On core22 the ROS content-sharing extension is **`ros2-humble-ros-base`**
  (`ros2-jazzy` is core24-only). Requires
  `SNAPCRAFT_ENABLE_EXPERIMENTAL_EXTENSIONS=1`.

If your node is pure `rclpy` + std message types it runs fine on Humble even if
the rest of the fleet is Jazzy, **provided RMW implementation + `ROS_DOMAIN_ID`
match** across the DDS wire.

Install the ORT-gpu wheel in `override-build` after `craftctl default`, pinned
by URL+sha, into `usr/lib/python3/dist-packages` with `--ignore-installed
--no-compile --target=...`.

---

## 1. The two halves of GPU access

CUDA needs (1) the driver **libraries** and (2) the driver **device nodes**.
Strict confinement affects both, but they are NOT equally hard:

| Half | Reality on Tegra | Fix |
| --- | --- | --- |
| Libraries | You MUST stage them, **version-matched to the kernel nvgpu driver**. `opengl` provides GPU *device nodes* but does NOT inject the Tegra driver *libs* on classic Ubuntu. | §2 stage version-matched shims + `LD_LIBRARY_PATH` |
| Device nodes | Usually handled by the **`opengl`** interface alone (it now carries the Tegra iGPU rules + udev cgroup tags). `system-files` is normally **unnecessary**. | §3 `opengl` first; `system-files` only as a fallback |

The single most misleading failure: a **library version skew** (userspace libs
built for a different kernel driver than the one running) surfaces as
`chip Id=0` / `NvRmGpuLibOpen failed`, which *looks* like a device-access
problem but is not. Always match lib version to the kernel driver (§2) before
reaching for `system-files` (§3).

---

## 2. Driver libraries: stage the SHIMS, version-matched to the kernel

### `opengl` does NOT provide these libs — you must stage them

On classic Ubuntu the `opengl` interface gives you the GPU *device nodes* and
the standard GL host libs, but it does **not** inject the Tegra driver
userspace (`libcuda`, `libnvos`, `libnvrm_*`, `libnvdla_*`, `libnvcudla`,
`libnvsciipc`, ...). If you skip staging them, the ORT TensorRT provider fails
to load with a **cascade** of `cannot open shared object file` — first
`libnvdla_compiler.so`, then `libnvos.so`, etc. So the driver shims must be
staged into the snap (or shared in via a content provider — see §2.4).

### THE #1 lesson: match the lib version to the KERNEL nvgpu driver

The shims are tightly coupled to the running kernel `nvgpu` driver. Stage them
from the **same source and version** as that kernel driver. Which repo that is
depends on how the device was built:

- **Canonical Ubuntu-for-Tegra** (classic or Core; driver from the
  `ubuntu-tegra` PPA, packages `nvidia-tegra-drivers-36-*`, versions like
  `36.5.NNN-0ubuntu1`): stage from the **PPA**.
- **Stock NVIDIA JetPack / L4T** (driver from `repo.download.nvidia.com`,
  packages `nvidia-l4t-*`, versions like `36.4.7`): stage from **NVIDIA's
  repo** — this is what Canonical's `tegra-snap-samples` assume (and why they
  need no PPA).

Check the running version and pin to it:
```
dpkg-query -W nvidia-tegra-drivers-36-igpu-cuda   # Canonical/PPA
dpkg-query -W nvidia-l4t-core                      # NVIDIA/L4T
```

> **A skew is silent and misleading.** Mixing (say) NVIDIA `36.4.7` userspace
> with a Canonical `36.5` kernel driver does NOT error at load time — the libs
> load fine, then `libnvrm_gpu` reads the chip id as zeros and dies:
> `No matching chip spec found for chip Id=0` / `NvRmGpuLibOpen failed`, and ORT
> silently falls back to `CPUExecutionProvider`. If you see that, it's a
> version mismatch, not a device-node problem.

### PPA example

```yaml
package-repositories:
  - type: apt
    ppa: ubuntu-tegra/updates
```

Shims live in `nvidia-tegra-drivers-36-{igpu-cuda,graphic,nvsci}`. Pull the
pinned debs in a `plugin: nil` part, extract, and copy the shim `.so` closure
to `$SNAP/usr/lib/aarch64-linux-gnu/nvidia`. (For the NVIDIA-repo case the libs
are in `nvidia-l4t-{core,cuda,dla-compiler}`.)

> **Copy from the canonical `.../nvidia/` subdir only.** The `nvidia-l4t-*` debs
> ship each lib twice: the real file under `.../aarch64-linux-gnu/nvidia/` AND a
> flat symlink `.../aarch64-linux-gnu/libX.so -> nvidia/libX.so`. Flattening
> both into one dir leaves the relative symlinks **dangling** (a false
> "MISSING libX.so" from your `test -e` check). `find x -path '*/nvidia/*'` for
> the copy; the PPA debs keep the real files in `nvidia/` so a direct
> `cp -a src/nvidia/${base}.so*` works there.

### THE critical lesson: prune to the shim allowlist

On the Orin the full `nvidia` lib dir is ~150 files. **Staging all of them
breaks GPU output** (blank/garbage depth, wrong detections) even though CUDA
appears to initialise. Reason: the full dir includes GPU **compute-core** libs
(`libnvidia-*.so`, `ptxjitcompiler`, `nvvm`, `gpucomp`, the `*.540.x` set) that
**shadow the HOST copies snapd injects** via the `opengl` interface at
`/var/lib/snapd/lib/gl`. The snap must use the host's compute core (kernel-
matched) and bring only the thin **shims**.

Copy an explicit allowlist (~16 libs), not the whole tree:

```
libcuda libnvcucompat libnvcudla libnvdla_compiler libnvdla_runtime
libnvos libnvrm_chip libnvrm_gpu libnvrm_host1x libnvrm_mem
libnvrm_sync libnvsciipc libnvsocsys libnvtegrahv
```

Add a build-time sanity check that fails the build if the critical shims
(`libcuda.so.1 libnvcudla.so libnvcucompat.so libnvsciipc.so
libnvdla_compiler.so`) didn't land.

> Debugging note: this symptom is NOT a precision bug. fp16 vs fp32 was ruled
> out; the shadowing was the cause. If GPU output is wrong ONLY inside the
> snap, suspect a shadowed host lib before touching model/precision.

### Put the staged shims on `LD_LIBRARY_PATH` (first)

Point `LD_LIBRARY_PATH` at the staged dir, first, so all Tegra driver libs
resolve to that one consistent set:

```
LD_LIBRARY_PATH: "$SNAP/usr/lib/aarch64-linux-gnu/nvidia:/var/lib/snapd/lib/gl:/var/lib/snapd/lib/gl32:$SNAP/usr/local/cuda-12.6/targets/aarch64-linux/lib:$SNAP/usr/lib/aarch64-linux-gnu:$LD_LIBRARY_PATH"
```

A `$SNAP`-relative path is enough (a top-level `layout` bind-mounting the dir to
`/usr/lib/aarch64-linux-gnu/nvidia` also works if something insists on the real
path, but it's not required). Note `layout` can only surface content already
inside `$SNAP` — it CANNOT import a host library, which is another reason the
libs must be staged.

### CUDA / cuDNN / TensorRT runtime (the normal half)

These DO come from NVIDIA's Jetson apt repos via `stage-packages`, versions
tracking the on-device JetPack (e.g. r36.4 → CUDA 12.6 / cuDNN 9.3 / TensorRT
10.3): `cuda-cudart-12-6`, `libcublas-12-6`, `libcufft-12-6`, `libcudla-12-6`,
`libcudnn9-cuda-12`, `tensorrt-libs`. `libcufft` and `libcudla` are `dlopen`'d
by ORT's providers (linter flags them as missing deps of the provider `.so`s) —
stage them even though nothing links them directly. (These *compute* libs are
version-tolerant against the kernel driver; only the §2 *driver shims* must
match it.)

### 2.4 Alternative: share the driver via a content-provider snap

Canonical's `tegra-snap-samples` (github.com/canonical/tegra-snap-samples)
don't bundle the driver per app — they ship it once in an `nvidia-tegra-runtime`
snap exposed over the `graphics-core22` content interface, and consumers plug
`graphics-core22` (+ `opengl` for device nodes). This is the productionised
shape (no driver duplicated across app snaps) and is what Ubuntu Core images
use. It works offline with local builds + manual `snap connect` (strip
`default-provider:` for the offline build; see snap-production-readiness).
Same version rule applies: build the provider from the source that matches the
kernel driver (PPA on Canonical images, NVIDIA repo on JetPack).

---

## 3. Device nodes: `opengl` first — `system-files` is usually unnecessary

The `opengl` interface now carries the Tegra iGPU device rules **and their udev
cgroup tags**: `/dev/nvhost-*`, `/dev/nvmap`,
`/dev/nvgpu/igpu*/{power,ctrl,prof}`, `/dev/host1x-fence`, `/dev/nvidia*`. On a
current snapd this is **enough** for CUDA/TensorRT to open the GPU — empirically
verified: a snap with `opengl` (no `system-files`) and version-matched driver
libs runs on the GPU. And `opengl` **auto-connects** on classic Ubuntu, so the
snap gets GPU access on install with no manual `snap connect`.

So the default plug set is just:

```yaml
plugs:
  - opengl
  - hardware-observe        # not auto-connected; verify it's needed
  - network
  - network-bind
```

> Earlier versions of this skill claimed a `system-files` `/dev/nvgpu/*` list
> was required. That was wrong — the failure that looked like missing device
> access (`chip Id=0` / `NvRmGpuLibOpen`) was actually a **driver-lib version
> skew** (§2). With version-matched libs, `opengl` alone works.

### Fallback: `system-files` for nodes `opengl` doesn't cover

ONLY if, with correctly version-matched libs, you still hit `CUDA failure 999` /
EPERM at `cudaSetDevice`, does `opengl`'s node coverage fall short (its
`/dev/nvgpu/igpu*/` set is only `power,ctrl,prof`; a workload may need `as`,
`channel`, `tsg`, ...). Then add a `system-files` plug listing each missing node
individually (`system-files` sets up BOTH the AppArmor rule AND the device-cgroup
allowance per EXACT path; granting the directory is not enough). Enumerate with
`ls -R /dev/nvgpu /dev/nvhost-*`; it's **not auto-connected** (`snap connect
<snap>:tegra-gpu`). On Ubuntu Core the clean equivalent is a gadget
`custom-device` slot rather than an app-side `system-files` plug.

### Approaches that DO NOT work (don't waste time on them)

- **`system-files` read on `/usr`** — blocked by the base-snap `/usr`
  overmount, and not Store-safe anyway.
- **`mount-control`** — super-privileged, fragile, host-layout-dependent;
  rejected.
- **`layout` to import host libs** — layouts only expose `$SNAP` content.

### Ubuntu Core vs classic Ubuntu

The `tegra-snap-samples` are validated primarily on **Ubuntu Core** Jetson
images, where the gadget + kernel snaps provision device nodes/udev/cgroups and
the driver is a content snap — so confined snaps get GPU access "for free". On
**classic Ubuntu-for-Tegra** (apt, `ubuntu-tegra` PPA driver) you stage the
driver libs yourself (§2) and rely on `opengl` for nodes. The mechanism differs;
the version-match rule (§2) is the same.

---

## 4. TensorRT engine caching

ORT-TRT builds a device-specific engine on first inference (~1–2 min) and
caches it. Filename encodes model-graph hash + precision + SM arch, e.g.
`..._fp16_sm87.engine` (`sm87` = Orin CC 8.7). Both the `.engine` and its tiny
`.profile` sibling are needed.

- **Cache location:** default it to `$SNAP_COMMON/trt_engines` (NOT
  `$SNAP_DATA`/`current`). `$SNAP_COMMON` is shared across revisions/channels,
  so the engine survives `snap refresh` / channel swaps and is built once.
- **Ship a prebuilt engine (optional speed-up):** build once on a reference
  device, copy the cache files into a source dir, `dump` them to
  `$SNAP/prebuilt_engines/`, and have the launcher seed them on startup with
  **no-clobber**:

  ```sh
  mkdir -p "$ENGINE_CACHE_DIR"
  [ -d "$SNAP/prebuilt_engines" ] && \
    cp -an "$SNAP/prebuilt_engines/." "$ENGINE_CACHE_DIR/" 2>/dev/null || true
  ```

  `-n` means a locally-rebuilt engine always wins. If the bundled engine
  doesn't match this device (different GPU/TRT version/model/precision), **ORT
  validates and rebuilds automatically** — so the bundled one is a fast-path
  optimisation, never a correctness requirement.
- **You cannot regenerate the bundled engine in the build.** A TensorRT engine
  requires the actual GPU; `snapcraft --use-lxd` (and CI) run GPU-less. The
  bundled blob is a static file captured from a real device — refresh it
  manually (re-copy from `$SNAP_COMMON/trt_engines`, repack) only when you
  change model/precision/TRT. Keep the device-specific blobs out of git.

---

## 5. Build & verify

- Build on the Jetson (arm64 native):
  `SNAPCRAFT_ENABLE_EXPERIMENTAL_EXTENSIONS=1 snapcraft --use-lxd`
  (`--destructive-mode` also works but pollutes the host; prefer LXD).
- `--dangerous` local installs **cannot** use channels — for the
  `snap refresh --channel` swap story you need the Store (unlisted/private OK).
- Verify GPU is actually active, not silent CPU fallback:
  - `snap logs <name> -f` → look for
    `providers(active)=[TensorrtExecutionProvider, ...]`. Only
    `CPUExecutionProvider` = GPU access failed: check for a `cannot open shared
    object file` cascade (§2, libs not staged) or `chip Id=0` /
    `NvRmGpuLibOpen` (§2, version skew) before suspecting device nodes.
  - Force a clean engine build to test the seed/build path:
    `sudo rm -rf /var/snap/<name>/common/trt_engines/*` then restart.
  - `ros2 topic hz <output>` for throughput; sanity-check the actual output
    values (a blank/uniform depth map = the §2 shadowing bug even though CUDA
    "worked").

---

## 6. `opencv-python-headless` in strict snaps (recurring gotcha)

`cv2` `dlopen`s `libblas.so.3`/`liblapack.so.3`, absent from a strict snap's
default search path. The crash-loop shows a MISLEADING
`ImportError: ... numpy from its source directory`; the real cause a few lines
up in `snap logs` is `libblas.so.3: cannot open shared object file`. Fix: stage
`liblapack3`/`libblas3` and add `usr/lib/<triplet>/{lapack,blas}` to
`LD_LIBRARY_PATH`. (`cv_bridge` in the camera snap needs the identical fix.)

---

## Quick failure → cause map

| Failure | Likely cause |
| --- | --- |
| `libnvos.so` / `libnvdla_compiler.so` / `libcuda.so.1: cannot open shared object file` (cascade) | driver shims not staged / not on `LD_LIBRARY_PATH` — `opengl` does NOT inject them (§2) |
| `No matching chip spec found for chip Id=0` / `NvRmGpuLibOpen failed`, then CPU fallback | driver-lib **version skew** vs the kernel nvgpu driver — match the lib source/version to the kernel (§2). NOT a device-node problem |
| Only `CPUExecutionProvider` active | libs missing/skewed (§2) — check the lines just above for which |
| `CUDA failure 999` / EPERM at `cudaSetDevice` (with correctly-matched libs) | `opengl` node coverage short of what the workload needs — add the missing `/dev/nvgpu/*` node via `system-files` (§3 fallback) |
| Depth/detection output blank/garbage ONLY in snap | staged the full nvidia dir; compute-core libs shadow host `opengl` libs — prune to shim allowlist (§2). NOT a precision bug |
| False build-time `MISSING libX.so` from a `test -e` check | dangling flat symlink — copy from the `.../nvidia/` subdir only (§2) |
| `ImportError ... numpy source directory`, crash loop | actually missing BLAS/LAPACK for cv2 (§6) |
| Slow ~1–2 min every restart | engine cache in `$SNAP_DATA` (wiped on refresh) instead of `$SNAP_COMMON` (§4) |
