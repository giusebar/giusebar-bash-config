# Strict NVIDIA Jetson GPU snap troubleshooting

## Start with evidence

Record the snap revision, base, recipe diff, the target's L4T release
(`/etc/nv_tegra_release`), the staged `nvidia-l4t-*` versions, `snap
connections <snap>`, the full command or `snap logs` output, and the kernel log
for the failing run. Find the first causal error, not the last provider
exception.

## Symptoms and checks

| Symptom | Check before changing anything |
| --- | --- |
| `libcuda.so.1` or a driver dependency cannot open | Check whether the installed snap can resolve the expected driver libraries from the connected interface, content provider or staged files. Compare the loaded paths with the recipe. |
| `No matching chip spec found for chip Id=0` / `NvRmGpuLibOpen failed` / `CUDA failure 999`, then CPU fallback | Check the connected plugs and the first driver error. Look for relevant AppArmor denials under `/sys` or `/dev`. On Orin, denied SoC identification reads can cause these errors; CUDA 999 alone does not identify the cause. |
| `EPERM` opening a `/dev` node, with no AppArmor denial | Check whether the connected interface grants that node through the device cgroup. See [Device access failures](#device-access-failures). |
| Correct output, but the profile shows the model on CPU | Check for provider initialization errors or CPU assignment of the main operations. |
| GPU provider active but output wrong only in the snap | Compare the libraries loaded inside and outside the snap. Check for extra staged copies shadowing the expected driver or runtime. |
| Engine rebuilds after every refresh | Check the cache path. `$SNAP_DATA` and `$SNAP_USER_DATA` are per revision; use `$SNAP_COMMON` or `$SNAP_USER_COMMON`. |
| `ImportError` claiming numpy is imported from its source directory | Read the earlier log lines: the cause can be a missing native library, such as `libblas.so.3` loaded by OpenCV. Stage `libblas3` and `liblapack3` and add `usr/lib/<triplet>/{blas,lapack}` to `LD_LIBRARY_PATH`. |

## Orin driver packages

On Orin / JetPack 6, stage `nvidia-l4t-core`, `nvidia-l4t-cuda` and
`nvidia-l4t-dla-compiler` from
NVIDIA's Jetson repository in a `plugin: nil` part. They install the driver
userspace under `usr/lib/aarch64-linux-gnu/nvidia/`. Use the suite for the
target's L4T release and the SoC repository (`t234` for Orin):

```yaml
package-repositories:
  - type: apt
    components: [main]
    suites: [r36.5]
    key-id: 3C6D1FF3100C8C3ABB0869C0E6543461A9996195
    key-server: https://repo.download.nvidia.com/jetson/jetson-ota-public.asc
    url: https://repo.download.nvidia.com/jetson/t234
    architectures: [arm64]
  - type: apt
    components: [main]
    suites: [r36.5]
    key-id: 3C6D1FF3100C8C3ABB0869C0E6543461A9996195
    key-server: https://repo.download.nvidia.com/jetson/jetson-ota-public.asc
    url: https://repo.download.nvidia.com/jetson/common
    architectures: [arm64]
```

A suite can serve several point releases. Map the target's
`/etc/nv_tegra_release` (for example `R36, REVISION: 5.0`) to the package
version with the same release prefix (`36.5.0-*`), list candidates with
`apt-cache madison`, and pin all three packages to it:

```yaml
parts:
  gpu-driver:
    plugin: nil
    stage-packages:
      - nvidia-l4t-core=<version>
      - nvidia-l4t-cuda=<version>
      - nvidia-l4t-dla-compiler=<version>
```

On this Orin setup, the staged library path starts with
`$SNAP/usr/lib/aarch64-linux-gnu/nvidia`. Include the CUDA runtime directory
and staged multiarch directory as needed. For example, with CUDA 12.6:

```yaml
LD_LIBRARY_PATH: "$SNAP/usr/lib/aarch64-linux-gnu/nvidia:/var/lib/snapd/lib/gl:$SNAP/usr/local/cuda-12.6/targets/aarch64-linux/lib:$SNAP/usr/lib/aarch64-linux-gnu"
```

For other Jetsons, use the sources for the installed driver stack. For
example, NVIDIA documents [Thor as using SBSA][jetpack] and lists the
`common` and `som` repositories for [Jetson Linux r38.4][r38-packages]. Use the
installed release and package ownership to select packages and paths before
building; the Orin package list and library path above are specific to r36.

## Proving GPU execution with ONNX Runtime

`session.get_providers()` returns the providers registered on the session. It
does not show which provider ran each operator. Use the profiler:

```python
import json
from collections import Counter

import onnxruntime as ort

opts = ort.SessionOptions()
opts.enable_profiling = True
opts.profile_file_prefix = f"{out_dir}/ort_profile"
sess = ort.InferenceSession(model_path, opts, providers=providers)
result = sess.run(None, {sess.get_inputs()[0].name: x})
with open(sess.end_profiling()) as f:
    events = json.load(f)
by_op = Counter(
    (e["args"]["provider"], e["args"].get("op_name", ""))
    for e in events
    if e.get("cat") == "Node" and "provider" in e.get("args", {})
)
print(by_op)
```

TensorRT usually fuses most of the graph into `TRTKernel_*` partitions. Accept
the run only if the model's main computation (convolutions, matmuls or the
fused partitions containing them) ran under `TensorrtExecutionProvider` or
`CUDAExecutionProvider`. A few small CPU operators around the partitions are
normal. Run once with `providers=["CPUExecutionProvider"]` and confirm the
check fails.

Use the path returned by `end_profiling()` for that invocation. If the GPU
provider fails to initialize, ONNX Runtime can write a profile for the failed
session before retrying on CPU, so the newest file in the directory is not
necessarily the one to check.

For other frameworks, use equivalent evidence, such as the device of the output
tensors in PyTorch or TensorRT engine execution logs, and test it with the GPU
disabled in the same way.

## Device access failures

On Orin / JetPack 6, start with `opengl` for GPU nodes and connect
`hardware-observe` and `kernel-module-observe` for SoC, fuse and module reads.
After installing, run `sudo snap connect <snap>:hardware-observe` and
`sudo snap connect <snap>:kernel-module-observe`.
On other Jetsons, compare failures with the paths used by the passing host run.
If a failure persists:

- Run once and read `sudo journalctl -k` for `apparmor="DENIED"` entries from
  the `snap.<snap>.<app>` profile at that time. The entry names the path.
  Repeated denials for `/sys/fs/cgroup/memory.stat` during a TensorRT engine
  build do not block GPU execution; look past them.
- A device-cgroup denial does not appear in the AppArmor log; it shows up as
  `EPERM` on `open`. snapd admits a device to the cgroup only if a connected
  interface tags it through udev. `system-files` adds AppArmor rules but no udev
  tag, so it cannot fix this.
- On Ubuntu Core, a gadget `custom-device` slot can grant both the path and the
  udev tag.
- On classic Ubuntu, if no available interface covers the path, report it as a
  blocker. Do not use `system-files` on `/usr`, `mount-control`, or a layout to
  reach host files.

## Single-image starter

Reuse the host test's command, preprocessing and model. Stage the model with a
checksum and keep test inputs outside the snap. For a Python CLI, install the
pinned wheels into a staged directory on `PYTHONPATH` and resolve the script and
model relative to `$SNAP`. On Orin / JetPack 6, start with these plugs:

```yaml
apps:
  my-inference:
    command: bin/my-inference
    plugs: [opengl, hardware-observe, kernel-module-observe, home]
    environment:
      PYTHONPATH: $SNAP/wheels
```

`bin/my-inference` can be a two-line launcher that runs the base's interpreter:

```sh
#!/bin/sh
exec /usr/bin/python3 -B "$SNAP/infer.py" "$@"
```

Add the library paths for the target stack. On other Jetsons, check which GPU
and observe plugs the target needs. After installing, connect the required
plugs and run the normal `my-inference` command on a known image at a
non-hidden path in the user's home directory.
Check the command output and the profile from that run before adding services
or other input paths.

## Worked example

The depth variant of [ai-vision-ros2-demo][demo-recipe] is a ROS 2 + ONNX
Runtime + TensorRT daemon on Orin. Reuse its structure, not its values:

| Part | Purpose | Adapt |
| --- | --- | --- |
| `depth-demo` | Workload, CUDA/cuDNN/TensorRT runtimes, pinned `onnxruntime-gpu` wheel | Entry point, runtime versions, wheel URL and hash |
| `model` | Downloads the ONNX model at build time | Model URL and checksum |
| `launcher` | Sets the engine cache directory, then starts the app | Command and environment |
| `gpu-driver` | `nvidia-l4t-{core,cuda,dla-compiler}` | Pin to the target's version |
| `prebuilt-engine` | Seeds a TensorRT engine | Leave out until first-run time matters |

## Optional: seeding a prebuilt engine

Add this only after gate 3 passes and first-run time is measured to matter.
The engine must be built on a matching device; GPU-less build environments
cannot produce it. Keep device-specific blobs out of git and document how to
regenerate them.

Run before starting the workload:

```sh
mkdir -p "$ENGINE_CACHE_DIR"
if [ -d "$SNAP/prebuilt_engines" ]; then
  cp -an "$SNAP/prebuilt_engines/." "$ENGINE_CACHE_DIR/"
fi
```

`-n` keeps any engine already in the cache. ONNX Runtime's TensorRT provider
names engines by model hash, precision and compute capability and needs the
matching `.profile` file too. It rebuilds an engine that does not match.

## Inspect the payload

```bash
unsquashfs -ll app.snap | grep -E 'nvidia/|libcud|libnvinfer'
unsquashfs -d ./payload app.snap usr/lib/aarch64-linux-gnu/nvidia
readelf -d ./payload/usr/lib/aarch64-linux-gnu/nvidia/libcuda.so.1
```

## Scope

Validated on Jetson Orin Nano with L4T r36 / JetPack 6, classic Ubuntu, `core22`
and ONNX Runtime's TensorRT execution provider. Recheck package names,
versions and interface coverage for other Jetson generations, L4T releases,
Ubuntu Core, content-provider driver snaps and PyTorch-only stacks.

## Sources

- [snapd `opengl` interface implementation][opengl-src]
- [NVIDIA JetPack SDK][jetpack]
- [Jetson Linux r38.4 package repositories][r38-packages]
- [hardware-observe interface][hardware-observe]
- [kernel-module-observe interface][kernel-module-observe]
- [system-files interface][system-files]
- [custom-device interface][custom-device]
- [Snap layouts][layouts]
- [Data locations and environment variables][env]
- [ONNX Runtime TensorRT execution provider][ort-trt]
- [ONNX Runtime profiling][ort-profiling]
- [craft-parts versioned stage packages][craft-parts-apt]

[demo-recipe]: https://github.com/canonical/ai-vision-ros2-demo/blob/b6a7dc33e028b5a3b6072449892a99705ae77d44/so101_depth_demo/snap/snapcraft.yaml
[opengl-src]: https://github.com/canonical/snapd/blob/master/interfaces/builtin/opengl.go
[jetpack]: https://developer.nvidia.com/embedded/jetpack
[r38-packages]: https://docs.nvidia.com/jetson/archives/r38.4/DeveloperGuide/SD/SoftwarePackagesAndTheUpdateMechanism.html
[hardware-observe]: https://snapcraft.io/docs/hardware-observe-interface
[kernel-module-observe]: https://snapcraft.io/docs/kernel-module-observe-interface
[system-files]: https://snapcraft.io/docs/system-files-interface
[custom-device]: https://snapcraft.io/docs/custom-device-interface
[layouts]: https://snapcraft.io/docs/snap-layouts
[env]: https://snapcraft.io/docs/environment-variables
[ort-trt]: https://onnxruntime.ai/docs/execution-providers/TensorRT-ExecutionProvider.html
[ort-profiling]: https://onnxruntime.ai/docs/performance/tune-performance/profiling-tools.html
[craft-parts-apt]: https://github.com/canonical/craft-parts/blob/main/craft_parts/packages/apt_cache.py
