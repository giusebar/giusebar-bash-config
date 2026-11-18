# Workshop Container Environment Instructions

This may run inside a Linux container with no default access to hardware:
displays (X11/Wayland), GPUs, cameras, audio, or USB.

**Protocol for any hardware-dependent task:**
1. Detect first. Don't assume a resource is available.
   - Display: `$DISPLAY`/`$WAYLAND_DISPLAY` env vars, `/tmp/.X11-unix/`
   - GPU: `/dev/dri/*` (Intel/AMD), `/dev/nvidia*` (NVIDIA)
   - Camera: `/dev/video*`
   - Audio: `$PULSE_SERVER`, or a PipeWire socket in `$XDG_RUNTIME_DIR`
   - USB: `/dev/bus/usb/*`
2. If missing but required: stop, state exactly what's missing and why it's
   needed, note whether container reconfiguration is needed, and wait for the
   user. Never fall back to a headless/stub implementation silently, and never
   improvise instead.
