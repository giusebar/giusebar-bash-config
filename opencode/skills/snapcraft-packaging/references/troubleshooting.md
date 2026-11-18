# Troubleshooting

## Missing Shared Libraries

**Symptom**: App crashes with `error while loading shared libraries: libfoo.so.1: cannot open shared object file`

**Steps**:

1. Find which package provides the library:
   ```bash
   apt-cache search libfoo
   dpkg -S libfoo.so
   ```

2. Add the package to `stage-packages` in the relevant part:
   ```yaml
   parts:
     my-part:
       stage-packages:
         - libfoo1
   ```

3. If the library is in a non-standard path inside the snap, set `LD_LIBRARY_PATH`:
   ```yaml
   environment:
      LD_LIBRARY_PATH: $SNAP/usr/lib/$CRAFT_ARCH_TRIPLET_BUILD_FOR:$SNAP/usr/lib:$LD_LIBRARY_PATH
   ```

4. Verify the library is actually in the snap:
   ```bash
   unsquashfs -l my-app.snap | grep libfoo
   ```

## Confinement Debugging

**Symptom**: App works with `confinement: devmode` but fails with `confinement: strict`.

See `confinement-and-interfaces.md` for the full debugging workflow including snappy-debug, journal monitoring, and denial-to-interface mapping.

## Hardcoded Paths

**Symptom**: App cannot find config at `/etc/my-app/config.yaml` or data at `/usr/share/my-app/`.

**Solutions** (choose one):

- **Layouts** (preferred): Remap system paths to snap paths:
  ```yaml
  layout:
    /etc/my-app:
      bind: $SNAP_DATA/etc/my-app
  ```

- **Environment variables**: Override the config path if the app supports it:
  ```yaml
  apps:
    my-app:
      environment:
        MY_APP_CONFIG: $SNAP_DATA/config.yaml
  ```

- **Patch the source**: Modify the application to read paths from environment variables or use paths relative to `$SNAP`.

- **organize**: Place files at the expected relative paths within the snap:
  ```yaml
  parts:
    my-part:
      organize:
        config.yaml: etc/my-app/config.yaml
  ```

## Build Failures

### Debugging build environments

| Flag | Effect |
|---|---|
| `snapcraft clean` | Reset all build state and start fresh |
| `snapcraft --debug` | Drop into the build environment shell on failure |
| `snapcraft --shell` | Enter the build environment before building |
| `snapcraft --shell-after` | Enter the build environment after a successful build |

### Common build issues

- **Package not found in stage-packages**: Verify the package exists in the Ubuntu archive for the base you are using. For core24, packages come from Ubuntu 24.04 (Noble).
- **Build-packages vs stage-packages**: `build-packages` are installed in the build environment only (compilers, headers). `stage-packages` are bundled into the snap (runtime libraries).
- **Multipass failures**: Try `multipass delete snapcraft-my-app && multipass purge` then rebuild, or switch to `--use-lxd`.

## Python-Specific Issues

### ModuleNotFoundError

Ensure the module is available. There are two mechanisms:

- `python-packages` in the Python plugin (installed via pip into the snap):
  ```yaml
  parts:
    my-part:
      plugin: python
      python-packages:
        - requests
        - flask==3.0
  ```

- `stage-packages` for system-packaged Python modules:
  ```yaml
  parts:
    my-part:
      stage-packages:
        - python3-yaml
  ```

Use `python-packages` for pip packages and `stage-packages` for system-packaged libraries with C extensions that are complex to build.

### PYTHONPATH not set

If Python cannot find modules bundled in the snap:

```yaml
environment:
  PYTHONPATH: $SNAP/usr/lib/python3/dist-packages:$SNAP/lib/python3.12/site-packages
```

## snap try for Rapid Iteration

Avoid full rebuild cycles during development:

```bash
# 1. Build up to the prime step (does not create .snap file)
snapcraft prime

# 2. Mount the prime directory as an installed snap
sudo snap try prime/

# 3. Edit files directly in prime/
vim prime/bin/my-script.sh

# 4. Test immediately — changes take effect without reinstall
snap run my-app

# 5. When satisfied, build the final .snap
snapcraft
```

This is especially useful for debugging scripts, configuration files, and wrapper scripts.

## Version Not Updating on Rebuild

If you use `adopt-info` with `override-pull` to set the version dynamically, the version is set during the pull step. Snapcraft caches completed steps.

**Fix**: Clean the part to force re-execution of the pull step:

```bash
snapcraft clean my-part
snapcraft
```

## File Not Found in Snap

If an expected file is missing from the built snap:

1. **Check stage/prime filters**: A `-` exclusion pattern in `stage:` or `prime:` may be filtering it out.

2. **List all files in the snap**:
   ```bash
   unsquashfs -l my-app.snap | grep my-file
   ```

3. **Verify organize mappings**: If using `organize:`, confirm the source path matches what the plugin actually installs.

4. **Check the install directory**: Use `snapcraft --shell-after` and inspect `$CRAFT_PART_INSTALL` to see what the plugin produced.

## Debugging with snap run --shell

Get an interactive shell inside the snap's confinement:

```bash
snap run --shell my-app.my-command
```

Inside the shell:
- Inspect `$SNAP`, `$SNAP_DATA`, and other environment variables
- Test commands manually within the confined environment
- Verify file paths and permissions
- Check which interfaces are available

This is the most direct way to understand what your application sees at runtime.

## Daemon Not Starting

If a daemon snap installs but the service does not start:

1. Check the service status:
   ```bash
   snap services my-app
   sudo systemctl status snap.my-app.my-daemon
   ```

2. Check logs:
   ```bash
   sudo snap logs my-app -f
   sudo journalctl -u snap.my-app.my-daemon --no-pager -n 50
   ```

3. Common causes:
   - Missing executable or wrong `command:` path
   - Missing library (see shared libraries section above)
   - Permission denied due to missing interface connection
   - Crash loop — check `restart-condition` and `restart-delay` settings
