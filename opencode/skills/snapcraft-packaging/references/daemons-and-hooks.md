# Daemons and Hooks

## Daemon Types

Set `daemon` on an app to run it as a systemd service.

| Type | Behavior |
|------|----------|
| `simple` | Process runs in the foreground. systemd considers it started immediately. |
| `forking` | Process forks and the parent exits. systemd tracks the child PID. |
| `oneshot` | Runs to completion then exits. Use with `timer` for periodic tasks. |
| `notify` | Process must send `READY=1` via `sd_notify()` before systemd considers it active. Requires `daemon-notify` plug. |

## Daemon Configuration Keys

| Key | Type | Description |
|-----|------|-------------|
| `restart-condition` | string | `on-failure` (default), `on-success`, `on-abnormal`, `on-abort`, `on-watchdog`, `always`, `never` |
| `install-mode` | string | `enable` (default, starts on install) or `disable` (must be started manually) |
| `before` | list | This service starts before the listed services (same snap) |
| `after` | list | This service starts after the listed services (same snap) |
| `start-timeout` | string | Max time to wait for startup (e.g., `60s`) |
| `stop-timeout` | string | Max time to wait for graceful stop (default `30s`) |
| `stop-command` | string | Command to run when stopping the service |
| `post-stop-command` | string | Command to run after the service stops |
| `reload-command` | string | Command for `snap restart --reload` |
| `watchdog-timeout` | string | Watchdog interval; service must call `sd_notify(WATCHDOG=1)` within this period. Requires `daemon-notify` plug. |
| `restart-delay` | string | Delay before restarting (e.g., `5s`) |
| `timer` | string | Schedule for `oneshot` daemons. Cron-like: `mon,10:00-12:00,,fri,13:00` |
| `refresh-mode` | string | `restart` (default, restart on refresh) or `endure` (keep running during refresh) |

## Examples

### Simple daemon

```yaml
apps:
  my-service:
    command: bin/my-service
    daemon: simple
    restart-condition: on-failure
    plugs: [network, network-bind]
```

### Notify daemon with watchdog

```yaml
apps:
  my-service:
    command: bin/my-service
    daemon: notify
    watchdog-timeout: 30s
    restart-condition: on-failure
    plugs: [network, network-bind, daemon-notify]
```

### Forking daemon

```yaml
apps:
  my-legacy-service:
    command: bin/my-legacy-service --daemon
    daemon: forking
    stop-command: bin/my-legacy-service --stop
    plugs: [network, network-bind]
```

### Periodic task with timer

```yaml
apps:
  cleanup:
    command: bin/cleanup.sh
    daemon: oneshot
    timer: 00:00-24:00/288   # every 5 minutes
    plugs: [network]
```

### Ordered services

```yaml
apps:
  database:
    command: bin/database
    daemon: simple
    plugs: [network-bind]

  api-server:
    command: bin/api-server
    daemon: notify
    after: [database]
    plugs: [network, network-bind, daemon-notify]
```

### Disabled by default

```yaml
apps:
  optional-worker:
    command: bin/worker
    daemon: simple
    install-mode: disable
    plugs: [network]
```

The user must explicitly start it: `sudo snap start my-snap.optional-worker`

## Managing Daemons

```bash
# List services and their status
snap services my-snap

# Start/stop/restart a specific service
sudo snap start my-snap.my-service
sudo snap stop my-snap.my-service
sudo snap restart my-snap.my-service

# View logs
sudo snap logs my-snap.my-service
sudo snap logs my-snap.my-service -n 100   # last 100 lines
sudo snap logs my-snap.my-service -f        # follow

# Enable/disable (persists across reboots)
sudo snap start --enable my-snap.my-service
sudo snap stop --disable my-snap.my-service
```

The underlying systemd unit is at `/etc/systemd/system/snap.my-snap.my-service.service`. You can also use `systemctl` and `journalctl` directly:

```bash
systemctl status snap.my-snap.my-service.service
journalctl -u snap.my-snap.my-service.service -f
```

---

## Hook Scripts

Hooks are executable scripts in `snap/hooks/` in the source tree. They are installed to `meta/hooks/` inside the built snap.

Hooks must be:
- Executable (`chmod +x`)
- Complete within a timeout (default varies by hook type)
- Exit 0 for success; non-zero aborts the operation

### Lifecycle Hooks

| Hook | Trigger | Use Case |
|------|---------|----------|
| `install` | First install of the snap | Initialize data directories, set default configuration |
| `pre-refresh` | Before a snap update | Back up data, stop gracefully |
| `post-refresh` | After a snap update | Migrate data, run database migrations |
| `remove` | Before snap removal | Clean up external resources |
| `configure` | On install, refresh, and `snap set` | Apply configuration changes |
| `default-configure` | On first install only | Set up initial config (runs before `configure`) |

### Interface Hooks

Triggered when interfaces are connected or disconnected:

| Hook | Trigger |
|------|---------|
| `connect-plug-<interface>` | When a plug is connected |
| `disconnect-plug-<interface>` | When a plug is disconnected |
| `connect-slot-<interface>` | When a slot is connected |
| `disconnect-slot-<interface>` | When a slot is disconnected |
| `prepare-plug-<interface>` | Before plug connection (can block it) |
| `unprepare-plug-<interface>` | After plug disconnection cleanup |
| `prepare-slot-<interface>` | Before slot connection |
| `unprepare-slot-<interface>` | After slot disconnection cleanup |

### snapctl in Hooks

`snapctl` is available inside hook scripts to interact with the snap system:

```bash
# Configuration
snapctl get <key>                    # read a config value
snapctl get -d <key>                 # read as JSON document
snapctl set <key>=<value>            # set a config value
snapctl unset <key>                  # remove a config value

# Interface status
snapctl is-connected <interface>     # exit 0 if connected, 1 if not

# Service management
snapctl start <snap>.<app>           # start a service
snapctl stop <snap>.<app>            # stop a service
snapctl restart <snap>.<app>         # restart a service
snapctl services <snap>              # list services

# Health reporting
snapctl set-health okay
snapctl set-health waiting "waiting for database"
snapctl set-health error "config file missing"
```

### Configure Hook Example

```bash
#!/bin/sh
set -e

# Read configuration with defaults
port=$(snapctl get port)
if [ -z "$port" ]; then
    port=8080
    snapctl set port="$port"
fi

log_level=$(snapctl get log-level)
if [ -z "$log_level" ]; then
    log_level=info
    snapctl set log-level="$log_level"
fi

# Validate
if [ "$port" -lt 1 ] || [ "$port" -gt 65535 ] 2>/dev/null; then
    echo "Invalid port: $port" >&2
    exit 1
fi

# Write config file for the daemon
cat > "$SNAP_DATA/config.env" <<EOF
PORT=$port
LOG_LEVEL=$log_level
EOF

# Restart the service to pick up changes
snapctl restart "$SNAP_NAME.my-service"
```

The user sets configuration with:

```bash
sudo snap set my-snap port=9090 log-level=debug
```

### Install Hook Example

```bash
#!/bin/sh
set -e

# Create data directories
mkdir -p "$SNAP_DATA/data"
mkdir -p "$SNAP_DATA/logs"
mkdir -p "$SNAP_COMMON/cache"

# Set default configuration
snapctl set port=8080
snapctl set log-level=info
snapctl set max-connections=100
```

### Pre-refresh Hook Example

```bash
#!/bin/sh
set -e

# Back up database before update
if [ -f "$SNAP_DATA/data/app.db" ]; then
    cp "$SNAP_DATA/data/app.db" "$SNAP_DATA/data/app.db.backup"
fi
```

### Interface Hook Example

```bash
#!/bin/sh
# snap/hooks/connect-plug-network
# Runs when the network plug is connected

snapctl set-health okay "network available"
```
