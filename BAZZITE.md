# Arctis Manager for Bazzite & Atomic Distros

This guide is specifically for **Bazzite**, **Fedora Silverblue/Kinoite**, **Universal Blue**, and other **OSTree-based atomic/immutable distributions**.

## Why Special Instructions?

Atomic distros have an **immutable `/usr` directory** managed by OSTree. Traditional installation methods that write to `/usr/local` or `/usr/lib` won't work properly because:

- Changes to `/usr` are lost on system updates
- The filesystem is read-only by design
- Software should be installed via rpm-ostree layering, Flatpak, or user-local directories

Arctis Manager now **fully supports atomic distros** with automatic detection and proper installation paths.

## Prerequisites

### Build Requirements

The installer builds PyInstaller binaries during installation. You need:

#### Option 1: Install Build Tools (Recommended)
```bash
# Layer python development tools onto your system
sudo rpm-ostree install python3-devel gcc
systemctl reboot
```

**Note**: These are layered packages that persist across updates but require a reboot.

#### Option 2: Use Toolbox (Alternative)
If you don't want to layer packages, build inside a toolbox:

```bash
# Create and enter a Fedora toolbox
toolbox create arctis-build
toolbox enter arctis-build

# Inside toolbox: clone and install normally
git clone https://github.com/elegos/Linux-Arctis-Manager.git
cd Linux-Arctis-Manager
./install.sh

# The binaries will be in ~/.local/bin (shared with host)
# Exit toolbox when done
exit
```

### Runtime Requirements

These should already be installed on Bazzite:
- **PipeWire** with PulseAudio compatibility (provides `pactl` command)
- **Qt6 libraries** (for GUI)
- **Python 3.9+** (base system)

## Quick Start (Recommended Method)

The simplest way to install on Bazzite (after prerequisites):

```bash
git clone https://github.com/elegos/Linux-Arctis-Manager.git
cd Linux-Arctis-Manager
./install.sh
```

The installer will:
1. ✅ Auto-detect you're on an atomic distro
2. ✅ Check and fix `~/.local` ownership (if needed)
3. ✅ Build binaries in isolated Python venv
4. ✅ Install everything to `~/.local` (survives updates)
5. ✅ Create directories with correct user ownership
6. ✅ Place udev rules in `/etc/udev/rules.d/` (persists across updates)
7. ✅ Set up systemd user service
8. ✅ Show you helpful post-install instructions

**During installation you may see:**
- `"Fixing ownership of ~/.local directory (currently root-owned)..."` - Normal if you ran previous installs with sudo
- `"→ Fixing ownership of /home/user/.local/share/icons/..."` - Fixing individual root-owned subdirectories
- Sudo password prompt for udev rules - Expected and required

## What Gets Installed

### User-Local Files (`~/.local`)
- **Binaries**: `~/.local/bin/arctis-manager` and `arctis-manager-launcher`
- **Systemd service**: `~/.local/share/systemd/user/arctis-manager.service`
- **Desktop entry**: `~/.local/share/applications/ArctisManager.desktop`
- **Icon**: `~/.local/share/icons/hicolor/scalable/apps/arctis_manager.svg`

### System Files (requires sudo)
- **Udev rules**: `/etc/udev/rules.d/91-steelseries-arctis.rules`
  - This is the ONLY system modification
  - Required for device detection and permissions
  - Persists across all system updates and rebases

## Post-Installation Steps

### 1. Verify PATH

Ensure `~/.local/bin` is in your PATH. Bazzite usually sets this automatically, but verify:

```bash
echo $PATH | grep -q "$HOME/.local/bin" && echo "✅ PATH is correct" || echo "❌ Need to add to PATH"
```

If needed, add to `~/.bashrc` or `~/.zshrc`:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

Then reload:
```bash
source ~/.bashrc  # or source ~/.zshrc
```

### 2. Activate Your Device

**Unplug and replug your SteelSeries Arctis headset.**

The udev rules create a device symlink at `/dev/steelseries/arctis` which triggers the systemd service.

### 3. Verify Installation

Check if the service is running:

```bash
systemctl --user status arctis-manager.service
```

Expected output:
```
● arctis-manager.service - Arctis Manager
     Loaded: loaded (/home/youruser/.local/share/systemd/user/arctis-manager.service; enabled)
     Active: active (running)
```

Check logs if needed:
```bash
journalctl --user -u arctis-manager.service -f
```

### 4. Launch the GUI

The system tray icon should appear automatically when your device is connected. You can also launch it manually:

```bash
arctis-manager-launcher
```

## Troubleshooting

### Service Won't Start

```bash
# Reload systemd to pick up the service
systemctl --user daemon-reload

# Try starting manually
systemctl --user start arctis-manager.service

# Check for errors
journalctl --user -u arctis-manager.service --no-pager
```

### Binary Not Found

```bash
# Verify the binary exists
ls -la ~/.local/bin/arctis-manager*

# Check your PATH
echo $PATH

# Try running with full path
~/.local/bin/arctis-manager
```

### Device Not Detected

```bash
# Check if udev rules are loaded
ls -la /etc/udev/rules.d/91-steelseries-arctis.rules

# Reload udev rules
sudo udevadm control --reload-rules
sudo udevadm trigger

# Check for the device symlink (with device plugged in)
ls -la /dev/steelseries/arctis

# Check USB device is recognized
lsusb | grep SteelSeries
```

### Permission Issues

```bash
# Verify your user is in the right groups
groups

# On Bazzite, you should see: wheel, users, etc.
# If USB access issues persist, check:
ls -la /dev/bus/usb/*/
```

### Build Failures

#### Error: "python3-venv is not available"

The installer needs Python development tools to build binaries.

**Solution 1 - Layer build tools (recommended):**
```bash
sudo rpm-ostree install python3-devel gcc
systemctl reboot
# Then re-run ./install.sh
```

**Solution 2 - Use toolbox:**
```bash
toolbox create arctis-build
toolbox enter arctis-build
# Clone and install inside toolbox
git clone https://github.com/elegos/Linux-Arctis-Manager.git
cd Linux-Arctis-Manager
./install.sh
```

#### Error: "externally-managed-environment" (OLD - Should be fixed)

If you see this error, you're using an old version of the installer that tried to install pipenv globally.

**Update to latest version:**
```bash
cd Linux-Arctis-Manager
git pull
./install.sh
```

The new installer uses Python venv instead of pipenv and is fully PEP 668 compliant.

#### PyInstaller build fails with "ModuleNotFoundError"

This usually means a dependency is missing.

**Solution:**
```bash
# Ensure requirements.txt exists
ls -la requirements.txt

# If missing, you may have an incomplete clone
git pull

# Clean up and retry
rm -rf .build-venv dist build
./install.sh
```

#### Build succeeds but binaries don't work

Check for missing system libraries:

```bash
# Try running the binary directly to see errors
~/.local/bin/arctis-manager

# Common missing dependencies on Bazzite (should be pre-installed):
# - Qt6 platform plugins
# - PipeWire/PulseAudio compatibility layer

# Verify pactl works
pactl info

# Verify PipeWire is running
systemctl --user status pipewire pipewire-pulse
```

#### Permission Denied errors during installation

If you see "Permission denied" errors when copying files to `~/.local`:

**Root cause:** Directories in `~/.local` are owned by root instead of your user.

This can happen if you previously ran commands with `sudo` that created directories in `~/.local` (like `sudo mkdir -p ~/.local/share/icons/...`).

**Automatic Fix:**
The installer now **automatically detects and fixes** root-owned directories:

1. Checks if `~/.local` is owned by root
2. If yes, runs `sudo chown -R $USER:$USER ~/.local`
3. Creates all subdirectories as your user (not root)
4. Verifies write permissions before copying files

**If you still see errors:**

```bash
# Check ownership of ~/.local tree
ls -la ~/.local
ls -la ~/.local/share

# Look for root-owned directories (should show your username)
find ~/.local -user root 2>/dev/null

# If found, fix ownership manually
sudo chown -R $USER:$USER ~/.local

# Re-run installation
./install.sh
```

**Understanding the issue:**
- ✅ **Correct**: `~/.local` and all subdirectories owned by your user
- ❌ **Wrong**: Any directory owned by `root` inside `~/.local`
- The installer now ensures this is always correct!

**For udev rules** (`/etc/udev/rules.d/`), sudo is required:
- This is expected and normal
- The installer will prompt for your password
- These rules persist across all system updates

## Uninstalling

To remove Arctis Manager:

```bash
cd Linux-Arctis-Manager
UNINSTALL=1 ./install.sh
```

This removes:
- All files from `~/.local`
- Udev rules from `/etc`
- Systemd service (stops and disables it first)

## Alternative: RPM Package (Future)

For the cleanest integration with Bazzite, an RPM package can be created and layered:

```bash
# Build RPM (from source directory)
rpmbuild -bb package_managers/ArctisManager.spec

# Install via rpm-ostree
rpm-ostree install /path/to/arctis-manager*.rpm
systemctl reboot
```

**Note**: The current RPM spec has been updated for atomic distros (uses `/usr` prefix and `/etc` for udev rules).

## Why This Approach Works

### ✅ Atomic-Friendly
- No modifications to immutable `/usr` filesystem
- Everything in `~/.local` survives updates and rebases
- `/etc` is writable and persists (for udev rules)

### ✅ No rpm-ostree Layering Required
- Avoids bloating the system image
- Faster updates and rollbacks
- Easier to remove if needed

### ✅ Standard Compliant
- Follows [XDG Base Directory Specification](https://specifications.freedesktop.org/basedir-spec/basedir-spec-latest.html)
- Matches Bazzite community best practices
- Compatible with Universal Blue philosophy

## Bazzite-Specific Tips

### Using with Gaming Mode (Steam Deck UI)

If you're using Bazzite in Gaming Mode (Steam Deck UI):
1. The system tray icon works in Desktop Mode
2. Settings persist across sessions
3. The systemd service runs in both modes

### Flatpak PipeWire Compatibility

Bazzite uses PipeWire with PulseAudio compatibility. Arctis Manager uses `pactl` commands which work perfectly with PipeWire's pulse compatibility layer.

If you encounter issues:
```bash
# Verify PipeWire is running
systemctl --user status pipewire pipewire-pulse

# Check pactl works
pactl info
```

### Updating Arctis Manager

Since this is a user-local install, updates are manual:

```bash
cd Linux-Arctis-Manager
git pull
UNINSTALL=1 ./install.sh  # Remove old version
./install.sh              # Install new version
```

Or use the same directory and reinstall:
```bash
cd Linux-Arctis-Manager
git pull
./install.sh  # Overwrites existing files
```

## Contributing

If you're a Bazzite user and find issues, please report them:
- [GitHub Issues](https://github.com/elegos/Linux-Arctis-Manager/issues)
- Include: `uname -a` output and Bazzite version
- Attach logs: `journalctl --user -u arctis-manager.service`

## Advanced: Creating a ujust Recipe

For Bazzite power users, you can create a custom `ujust` recipe:

```bash
# Add to your custom recipe file (~/.local/share/ublue-os/just/custom.just)
install-arctis-manager:
    #!/usr/bin/bash
    echo "Installing Arctis Manager..."
    cd /tmp
    git clone https://github.com/elegos/Linux-Arctis-Manager.git
    cd Linux-Arctis-Manager
    ./install.sh
    cd ..
    rm -rf Linux-Arctis-Manager
    echo "✅ Installation complete!"
```

Then run:
```bash
ujust install-arctis-manager
```

## Credits

- Original installer adapted for atomic distros
- Tested on Bazzite 3.5+ (Fedora 40-based)
- Community contributions welcome!

---

**Need help?** Check the main [README.md](README.md) or [open an issue](https://github.com/elegos/Linux-Arctis-Manager/issues).
