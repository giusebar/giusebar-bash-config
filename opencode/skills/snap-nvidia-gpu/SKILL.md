---
name: snap-nvidia-gpu
description: >-
  Package an AI vision or other CUDA/TensorRT inference workload as a strict
  snap on an NVIDIA Jetson/Tegra integrated GPU, and prove it runs on the GPU.
  Use when snapping a Jetson inference app, staging driver libraries matched to
  the target, or when inference fails or silently falls back to CPU only inside
  the snap: missing libcuda/libnvos, "chip Id=0", "NvRmGpuLibOpen failed", CUDA
  error 999, or wrong output.
---

# Strict NVIDIA Jetson GPU snap

The goal is a reproducible strict snap that runs the workload on the target
Jetson. It is done when the final installed artifact starts through its normal
command or service, accepts its intended input, produces a valid result through
its intended output, and shows that the main inference operations ran on the
expected GPU backend.

This skill guides you through packaging GPU inference as a strict snap on NVIDIA
Jetson. The worked packaging approach is validated on Jetson Orin Nano with
L4T r36 / JetPack 6 on classic Ubuntu. For a different Jetson, identify the
target stack before adapting the Orin example.

For a discrete NVIDIA GPU, snapd's `opengl` interface exposes
the host driver's `libcuda`/`libnvidia-*`; do not bundle them, and do not apply
the staging rules below.

Work through three gates in order. Do not start the next gate until the
current one passes.

1. Run one known input on the target, outside the snap, and prove GPU execution.
2. Build and install the strict snap for that target.
3. Run the same input through the installed snap with the same checks.

Then verify the final workload through its normal entry point.

Read [the troubleshooting reference](references/troubleshooting.md) when a gate
fails. It also holds Jetson package details, a single-image starter recipe, a
worked example and the validated scope.

## Gate 1: prove the workload on the target

Before writing a recipe, read the repository's instructions, entry points,
dependencies and tests. Reuse its launcher, pins and model source when they
exist.

### Identify the target stack

1. Record the board, `/etc/os-release`, `/etc/nv_tegra_release`, `uname -r`,
   and `snap version`. Check the configured NVIDIA APT sources and the
   documentation for that board and L4T release. The Ubuntu release alone
   does not identify the driver stack or its package repository. For a new
   install, check the exact board and certified Ubuntu release in the
   [Ubuntu Certified hardware directory][ubuntu-certified].
2. Record the working backend, CUDA and any cuDNN or TensorRT versions it
   needs, and the Python ABI and ARM64 wheel if applicable. Choose a snap
   base that can run those binaries: `core22` is a candidate for a compatible
   `cp310` wheel, and `core24` for a compatible `cp312` wheel. Check native
   library compatibility as well as the Python tag. Keep the host test's
   Python dependencies isolated.

[ubuntu-certified]: https://ubuntu.com/certified/search?vendor=NVIDIA

### Prove the backend

1. Pick one known input (an image file, not a camera) and write a short check
   that runs inference on it and validates the output for this model: expected
   shape, value range, and a stable property such as a detected class or a
   depth ordering between two regions. "Not blank" is not enough.
2. Collect runtime evidence of where the model ran. With ONNX Runtime, enable
   profiling and confirm the model's operators ran under
   `TensorrtExecutionProvider` or `CUDAExecutionProvider`; see the reference.
   `session.get_providers()` lists registered providers, not where operators
   ran.
3. Find the `libcuda.so.1` the passing host run loaded (for example, in
   `/proc/<pid>/maps` while the process is running). Use `dpkg-query -S` on the
   resolved library path to identify its owning package if the host uses APT.
4. Run the check once with only the CPU provider. The GPU-evidence step must
   fail even if the output is still correct. If it passes, the check proves
   nothing.

If gate 1 fails outside the snap, fix the host or workload first. Packaging
cannot fix it.

## Gate 2: build and install the strict snap

Start from the smallest recipe that runs the gate 1 check: the model, the
inference code, its runtimes and access to the driver. Add the real input path,
ROS 2, a daemon or configuration as required after the single-image test in
gate 3 passes. Adapt the layout from the
[single-image starter](references/troubleshooting.md#single-image-starter)
or the [worked example](references/troubleshooting.md#worked-example), and
select versions for the target.

### Driver userspace

Check whether the target's snapd interfaces or a supported content provider
expose the matching driver userspace. Verify which `libcuda.so.1` the strict
snap resolves after connecting the required plugs. Reuse a working driver
source. If the driver is unavailable in the snap, stage the userspace packages
for the target from its documented repository; do not copy host directories
or stage kernel driver packages. On the tested [Orin / JetPack 6 setup][orin],
the snap stages the driver userspace while `opengl` grants device access.

Pin staged driver packages as `package=version` and derive
`LD_LIBRARY_PATH` from the actual staged paths. Record the target L4T release
in the recipe. Review the pins and rerun gate 3 after an L4T update.

[orin]: references/troubleshooting.md#orin-driver-packages

### Compute runtimes and Python

Stage the compute runtimes the passing host backend needs, such as CUDA,
cuDNN and TensorRT, from the package sources for the target stack. Inference
frameworks load libraries with `dlopen`, so `DT_NEEDED` and the library linter
cannot tell you everything the workload needs. Confirm by running the check.

Pin wheels by URL and hash and install them into the path the base's Python
searches. Ship the model in the snap or download it at build time with a
checksum.

### Caches

If the backend caches engines, point it at a writable directory under
`$SNAP_USER_COMMON` for a user CLI or `$SNAP_COMMON` for a system service.
These directories are shared across revisions. Start with an empty test cache
so the first inference builds the engine on the device.

### Device access

Use `opengl` for supported GPU device nodes. On Orin / JetPack 6, start with
`opengl`, `hardware-observe` and `kernel-module-observe`. The observe plugs
give access to SoC, fuse and module information under `/sys`; connect them
manually for local tests. On other targets, verify that the interfaces cover
the device nodes and hardware information used by the passing host run.
Use the [device access checks](references/troubleshooting.md#device-access-failures)
to diagnose denied paths.

### Build

Build natively on arm64, normally on the Jetson with `snapcraft pack --use-lxd`.
Check that the build environment can reach its package repositories and pinned
assets. Check for active builds before syncing a context, cleaning parts or
stopping a managed instance. Try incremental builds first, clean only the
implicated part, and preserve full logs.

Before installing, inspect the `.snap` with `unsquashfs -ll`: model, runtimes
and any staged driver libraries present. Inspect
ELF dependencies with `readelf -d` on extracted files; do not run `ldd` on an
untrusted artifact. For a local strict test use `sudo snap install --dangerous
./<artifact>.snap` without `--devmode` or `--classic`. Connect any required
manual plugs and verify them with `snap connections <snap>`.

## Gate 3: prove the snap on the GPU

Run the gate 1 check through the installed snap against the same input. If the
workload uses an engine cache, start with an empty test cache. Provide the input
and collect the profile through paths the snap can access.

1. The output check passes within the workload's numeric tolerance.
2. The runtime evidence shows the main model operations on the expected GPU
   backend. Repeat the CPU-only control if the installed workload supports it.
3. If the workload uses a TensorRT engine cache, a second run reuses it.

If GPU execution fails, use the reference's symptom table. Check plug
connections first, then AppArmor denials for that run, then missing libraries.
CUDA error 999 alone does not distinguish these failures.

Shipping a prebuilt engine is a later startup optimization, not part of the
gates. Add it only if measured first-run time justifies it; see the reference.

## Verify the final workload

Install the exact artifact you intend to hand back. Start it through its normal
command or service, using its intended configuration and interface connections.
Feed it an input through its real input path (file, camera, ROS topic or
stream), and check the actual result through its intended output (file, topic
or stream). If the single-image test already uses the final artifact and this
same path, it can also serve as the acceptance test.

Collect GPU execution evidence from that run. For ONNX Runtime, use the
profile to confirm that the model's main operators or fused partitions ran on
the expected GPU provider. Seeing a provider in startup logs or a single GPU
operation in a profile does not establish that the main inference ran there.
Measure throughput on representative input and check any latency or throughput
target the workload must meet.

Report the artifact identity, target driver and JetPack versions, the input
and output checked, the GPU evidence, and any unverified configurations. If
only the single-image test passed, report that result separately from final
workload validation.
