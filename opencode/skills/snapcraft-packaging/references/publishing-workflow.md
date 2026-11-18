# Publishing Workflow

End-to-end guide for publishing snaps to the Snap Store.

## Prerequisites

1. Create an Ubuntu SSO account at https://login.ubuntu.com
2. Authenticate the Snapcraft CLI:

```bash
snapcraft login
```

This opens a browser for Ubuntu SSO authentication.

## Step 1: Register a Snap Name

Snap names are globally unique across the entire Snap Store.

```bash
snapcraft register my-app
```

Rules for snap names:
- Lowercase letters, digits, and hyphens only
- Must start with a letter
- Maximum 40 characters
- Cannot start or end with a hyphen

If the name is taken, you can request a dispute through the store dashboard.

## Step 2: Build the Snap

```bash
# Default: builds in a Multipass VM
snapcraft

# Alternative: build in an LXD container (faster on Linux)
snapcraft --use-lxd

# Alternative: build directly on the host (use with caution)
snapcraft --destructive-mode
```

Output file: `<name>_<version>_<arch>.snap`

### Multi-architecture builds

For building on architectures you don't have locally:

```bash
# Build remotely on Launchpad (free, supports amd64, arm64, armhf, etc.)
snapcraft remote-build
```

Or define multiple platforms in `snapcraft.yaml` and build locally with emulation:

```yaml
platforms:
  amd64:
  arm64:
```

## Step 3: Upload to the Store

```bash
# Upload only (does not release to any channel)
snapcraft upload my-app_1.0_amd64.snap

# Upload and release to a channel in one step
snapcraft upload my-app_1.0_amd64.snap --release=edge
```

Each upload gets a unique, incrementing **revision** number assigned by the store.

## Step 4: Release to a Channel

```bash
# Release revision 12 to the stable channel
snapcraft release my-app 12 stable

# Release to multiple channels at once
snapcraft release my-app 12 stable,candidate
```

### Channel Format

Channels have the format: `<track>/<risk>/<branch>`

**Tracks** are version streams:
- `latest` is the default track (used when no track is specified)
- Custom tracks (e.g., `2.0`, `3.x`) must be requested via the store dashboard
- Users switch tracks explicitly: `snap install my-app --channel=2.0/stable`

**Risk levels** (in order of stability):
| Risk | Purpose |
|---|---|
| `stable` | Production-ready releases |
| `candidate` | Release candidates, final testing |
| `beta` | Feature-complete but may have bugs |
| `edge` | Bleeding-edge, automated builds |

If a channel has no release, it falls through to the next more-stable level. For example, if `candidate` has no release, users tracking `candidate` get the `stable` release.

**Branches** are temporary channels that auto-close after 30 days:
```bash
snapcraft release my-app 15 stable/hotfix-123
```

### Grade and Channel Restrictions

| Grade | Allowed channels |
|---|---|
| `grade: devel` | edge, beta only |
| `grade: stable` | All channels (edge, beta, candidate, stable) |

Set `grade: stable` in your `snapcraft.yaml` before releasing to candidate or stable.

## Step 5: Verify the Release

```bash
# Check release status across all channels
snapcraft status my-app

# Check the store listing
snapcraft list-revisions my-app
```

Users install from channels:

```bash
snap install my-app                    # latest/stable (default)
snap install my-app --channel=beta     # latest/beta
snap install my-app --channel=2.0      # 2.0/stable
```

## Store Dashboard

The web dashboard at https://snapcraft.io/snaps provides:

- Release management (drag-and-drop between channels)
- Install metrics and active device counts
- Store listing editor (description, screenshots, icon, categories)
- Collaboration (add collaborators to your snap)
- Signing key management

## Updating Store Metadata

Update the store listing without rebuilding or re-uploading:

```bash
snapcraft upload-metadata
snapcraft upload-metadata --force   # overwrite store-side changes
```

Metadata fields that can be updated: title, summary, description, icon, screenshots, website, contact, license, and categories.

## CI/CD Integration

### Export credentials for automation

```bash
# Create a scoped credential file
snapcraft export-login --snaps=my-app --channels=edge,beta exported.txt
```

Use the exported credentials in CI pipelines:

```bash
export SNAPCRAFT_STORE_CREDENTIALS=$(cat exported.txt)
snapcraft upload my-app_1.0_amd64.snap --release=edge
```

### GitHub Actions

The `snapcore/action-publish@v1` action handles upload and release:

```yaml
- uses: snapcore/action-publish@v1
  env:
    SNAPCRAFT_STORE_CREDENTIALS: ${{ secrets.STORE_LOGIN }}
  with:
    snap: my-app_1.0_amd64.snap
    release: edge
```

### Launchpad Snap Builds

Launchpad can build snaps automatically from a Git repository:

1. Link your GitHub/GitLab repo at https://launchpad.net
2. Configure automatic builds on commit
3. Launchpad builds for all configured architectures
4. Optionally auto-release to a channel

## Workflow Summary

```
snapcraft register my-app          # One-time name registration
snapcraft                          # Build the snap
snapcraft upload *.snap            # Upload to store (gets revision N)
snapcraft release my-app N edge    # Release to edge for testing
# ... test ...
snapcraft release my-app N stable  # Promote to stable
```
