# Snapcraft & ROS 2 Confinement Rules

When generating `snapcraft.yaml` files or architecture diagrams for ROS 2, you MUST adhere to the following rules:

## 1. Base and Confinement
- ALWAYS use `confinement: strict` unless explicitly instructed otherwise.
- For ROS 2 Humble, use `base: core22`.
- For ROS 2 Jazzy, use `base: core24`.

## 2. Parts & Plugins
- The primary part should be named after the ROS workspace (e.g., `ros-workspace`).
- ALWAYS use `plugin: colcon`.
- ALWAYS specify `source: .`

## 3. Interface Mapping (Plugs & Slots)

Map ROS 2 dependencies to Ubuntu Core interfaces as follows. All interface names below are verified against the official Snap documentation (https://snapcraft.io/docs/reference/interfaces/).

### Sensor / Camera
- `sensor_msgs`, `cv_bridge`, `image_transport` → `camera`
  - Auto-connect: **no** (requires manual connection or store approval)

### Networking / Communication
- `nav2_msgs`, `nav2_bringup`, `rclcpp_action`, `action_msgs` → `network`, `network-bind`
  - `network`: auto-connect **yes**
  - `network-bind`: auto-connect **yes**

### Hardware Control / Serial
- `geometry_msgs` (when used with motor controllers or hardware interfaces), `serial_driver`, `ros2_control`, `hardware_interface` → `serial-port`, `hardware-observe`
  - `serial-port`: auto-connect **no** — requires slot definition pointing to a specific device
  - `hardware-observe`: auto-connect **no**

### Shared Memory (FastRTPS / rmw_fastrtps_cpp)
- `rmw_fastrtps_cpp`, `rmw_fastrtps_dynamic_cpp`, `fastrtps` → `shared-memory` with `private: true`
  - `private: true` enables auto-connect; without it, auto-connect is **no** and requires same-publisher slot.
  - Example plug definition:
    ```yaml
    plugs:
      shared-memory:
        interface: shared-memory
        private: true
    ```

### ROS-specific Interfaces
- Any ROS 2 package needing access to `/opt/ros/*` host data (e.g., URDF sharing) → `ros-opt-data`
  - Auto-connect: **yes**
  - **CRITICAL**: `ros-opt-data` is NOT supported on Ubuntu Core. Only use on classic Ubuntu systems.
  - Requires snapd 2.62+.
  - Mounted read-only at `/var/lib/snapd/hostfs/opt/ros/` inside the snap.

## 4. App Definition
- Define an `app` under the `apps:` key that runs the main ROS 2 launch file or executable.
- The app must declare the `plugs` it requires from the list above.

## 5. serial-port Slot Declaration
The `serial-port` interface requires an explicit slot referencing the device path. Do not add this plug without also noting that the gadget snap or system snap must provide the matching slot:
```yaml
plugs:
  serial-port:
    interface: serial-port
```
The connection must be made manually: `snap connect <snap>:serial-port <gadget>:serial-port`
