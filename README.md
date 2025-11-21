# Linux-Arctis-Manager

## Important Licensing Notice

`Linux-Arctis-Manager` is under the GPLv3 license. While the GPL license does permit commercial use, it is **strongly discouraged** to reuse the work herein for any for-profit purpose as it relates to the usage of a third party proprietary hardware device.


## Overview

The SteelSeries Arctis headsets series include a variety of features, like two mixable channels for VoIP and gaming (known as "ChatMix"), a hardware modulation knob, side-tone management, gain, etc. This is done partly hardware and partly software side, though the SteelSeries Engine (now included in the GG software) is required to setup and manage them all. If no software is used, only the very basic features are enabled (stereo audio out, mic in, hardware mute, possibly ANC).

This project aims to fill the gap, allowing the user to easily manage his/her own device on Linux distributions. On the plus side, this software is way lighter than SteelSeries's original :D

## Install

### Requirements

The software is based on the following prerequisites:

- PulseAudio/PipeWire (PipeWire with PulseAudio compatibility works perfectly on Bazzite)
- `pactl` command line tool (included in `pulseaudio-utils` or `pipewire-pulseaudio`)
- Python 3.9+ with `pip` installed (for building; not needed if using pre-built binaries)
- Python modules (bundled in PyInstaller binaries):
  - [dbus-next](https://github.com/altdesktop/python-dbus-next) - DBus library
  - [PyUSB](https://pyusb.github.io/pyusb/) - USB communication library
  - [qasync](https://github.com/CabbageDevelopment/qasync) - seamless async integration with Qt applications
  - [PyQt6](https://www.riverbankcomputing.com/software/pyqt/) - Qt6 bindings for UI parts

### Build System

This project uses **GNU Make** for efficient, incremental builds. The Makefile provides:

- ✅ **Incremental builds** - Only rebuilds when source files change (5s vs 3min full rebuild)
- ✅ **Parallel builds** - Use `make -j4` to speed up compilation
- ✅ **Persistent venv** - Virtual environment cached between builds
- ✅ **Automatic distro detection** - Detects atomic/immutable distros
- ✅ **Separate build/install** - Build once, install anywhere
- ✅ **Clean targets** - `make clean` (keep venv) or `make distclean` (remove all)

**Quick Start:**
```bash
make              # Build binaries (incremental, caches venv)
make install      # Build and install (auto-detects distro type)
make dev          # Quick dev cycle: build + install to ~/.local
make help         # Show all available targets
```

**Or use the traditional install.sh** (still supported):
```bash
./install.sh      # Builds and installs (always full rebuild)
```

> 💡 **For developers**: The Makefile is significantly faster for iterative development. See `make help` for all options.

### Installation Methods

#### 🎮 For Bazzite / Fedora Atomic / Immutable Distros (Recommended)

> **📖 Bazzite/Atomic users**: See [BAZZITE.md](BAZZITE.md) for comprehensive installation guide, troubleshooting, and atomic distro best practices.

**Prerequisites:** You need Python build tools to compile the binaries:
```bash
# Option 1: Layer build tools (requires reboot)
sudo rpm-ostree install python3-devel gcc
systemctl reboot

# Option 2: Use toolbox (no reboot needed)
toolbox create arctis-build
toolbox enter arctis-build
# Then proceed with installation inside toolbox
```

The installer **automatically detects** atomic/immutable distributions and installs to `~/.local`:

```bash
./install.sh
```

This user-local installation:
- ✅ Survives system updates and rebases
- ✅ Requires no system modifications (except udev rules in `/etc`)
- ✅ Works without layering packages
- ✅ Can be uninstalled with `UNINSTALL=1 ./install.sh`

**Important for Bazzite users:**
- Ensure `~/.local/bin` is in your PATH (usually automatic)
- Udev rules are installed to `/etc/udev/rules.d/` (persists across updates)
- Systemd user service auto-starts on device connection
- After install, unplug and replug your headset to activate

#### 📦 For Traditional Linux Distributions

Standard system-wide installation:

```bash
./install.sh
```

Or with custom prefix:

```bash
PREFIX=/opt/arctis ./install.sh
```

To uninstall:

```bash
UNINSTALL=1 ./install.sh
```

#### 🔧 Advanced: Force Installation Mode

Override automatic detection:

```bash
# Force user-local installation (even on non-atomic distros)
USER_INSTALL=1 ./install.sh

# Force system-wide installation (not recommended on atomic distros!)
USER_INSTALL=0 PREFIX=/usr/local ./install.sh
```

#### Installed files

**For Bazzite/Atomic distros (user-local mode):**
- `/etc/udev/rules.d/91-steelseries-arctis.rules`: udev rules (persists across updates)
- `~/.local/share/systemd/user/arctis-manager.service`: user systemd service
- `~/.local/bin/arctis-manager` and `arctis-manager-launcher`: application binaries
- `~/.local/share/icons/hicolor/scalable/apps/arctis_manager.svg`: app icon
- `~/.local/share/applications/ArctisManager.desktop`: desktop entry

**For traditional distros (system-wide mode):**
- `/usr/lib/udev/rules.d/` or `/etc/udev/rules.d/`: udev rules to set device ownership and create `/dev/steelseries/arctis` symlink
- `/usr/lib/systemd/user/`: user systemd service (starts on device plugin, stops on device removal)
- `$PREFIX/bin/arctis-manager`: application binaries (default: `/usr/local/bin`)
- `/usr/share/icons/hicolor/scalable/apps/arctis_manager.svg`: app icon
- `$PREFIX/share/applications/ArctisManager.desktop`: desktop entry

## Screenshots

### System tray application
![System tray application](docs/img/system_tray_app.png)

### Settings window (in the example: Arctis Nova Pro Wireless)
![Settings window](docs/img/settings_window.png)


**Note**: your device should automatically be configured after installation. If not, please unplug and plug the device again.

## Supported devices

- **Arctis 7+** (original development by [birdls](https://github.com/birdybirdonline))
  - Variants: PS5, XBOX, Destiny (only name and device id are changed)
- **Arctis Nova Pro Wireless** (developed by [Giacomo Furlan](https://github.com/elegos)). Note: the PulseAudio's channel's volume will stay at 100% even turning the knob, because it is managed by the GameDAC gen2 directly, so applying an audio reduction would apply it twice.
  - Variants: X (name and device id changed)

## How to add the support to a new device

The software has been rewritten from scratch from the original project to have an underlaying framework, in order to allow developers easily add new devices to the support list.

In order to support a new device you need to:

- add a new set of rules in [system-config/91-steelseries-arctis.rules](system-config/91-steelseries-arctis.rules) -> if having troubles with udev selector with composite USB devices, you might start from `udevadm info --attribute-walk --name=/dev/input/by-id/usb-SteelSeries_Arctis_[your specific device here]`. Take a look at the Nova Pro Wireless's rules to get an idea.
- Add a new [DeviceManager](arctis_chatmix/device_manager/device_manager.py) and its relative [DeviceStatus](arctis_chatmix/device_manager/device_status.py) in [arctis_chatmix/devices/](arctis_chatmix/devices/). Read the [Arctis Nova Pro Wireless](arctis_chatmix/devices/device_arctis_nova_pro_wireless.py) definition to get the idea.
- Update the [lang/](lang/) json files, if you introduced new `DeviceStatus` attributes and/or values. By default untranslatable items will go untranslated.

The new device will automatically be registered for you in the application.

If your work does the job, consider forking the repository and open a pull request.

Important notes:

- when working on the repository and running the application for debugging, remember to stop the service via `systemctl --user disable --now arctis-pcm.service`. Once finished, you can enable it again via `sysetmctl --user enable arctis-pcm.service`.
- if working with vscode, a launch setup is ready to use (`arctis_chatmix debug`) which will run the software with debug logging
- remember to refresh your installation once finished (see installation section)


### Need help on reverse engineering?

First try the [(Windows) USB analyzer guide](docs/USB_ANALYZER.md)!

Then try looking at the [wireshark guide](docs/WIRESHARK.md)!

### Do I need to override the `DeviceManager.init_device` for my new device?

It really depends. In my experience yes, if you have a GameDAC. If your device uses a GameDAC v2, it is possible that you can simply copy the Arctis Nova Pro Wireless method, which essentially enables the (otherwise missing) mixer functionality. The packets sent by that manager have been recorded using WireShark listening on the USB interface and I'm unsure whether all of them are required or not. If one or more features are missing to your device, you will probably need to tinker with Wireshark (or similar) listening on the USB interfaces and try to figure it out.

# Acknowledgements

Thanks to:
- [birdls](https://github.com/birdybirdonline/) for the [original project](https://github.com/birdybirdonline/Linux-Arctis-7-Plus-ChatMix).
- [Wander Lairson Costa](https://github.com/walac), [mcuee](https://github.com/mcuee) and [Jonas Malaco](https://github.com/jonasmalacofilho) for the [PyUSB](https://github.com/pyusb/pyusb) library
- [lundiasrj](https://github.com/luandiasrj/) for the custom QWidget [QToggle](https://github.com/luandiasrj/QToggle_-_Advanced_QCheckbox_for_PyQT6)

## Development with Makefile

### Quick Development Workflow

The Makefile enables fast iterative development:

```bash
# First build (creates venv, builds binaries)
make build                    # ~3 minutes

# Make code changes
vim arctis_manager/settings_window.py

# Rebuild (incremental, very fast!)
make build                    # ~5-30 seconds (only rebuilds changed files)

# Test locally
./dist/arctis-manager

# Install to ~/.local for testing
make dev                      # Build + install-user in one command

# Clean up for fresh build
make clean                    # Remove build artifacts (keep venv)
make distclean                # Remove everything including venv
```

### Makefile Targets Reference

| Target | Description |
|--------|-------------|
| `make` | Default: build binaries only |
| `make build` | Build both binaries (incremental) |
| `make venv` | Create/update virtual environment |
| `make install` | Build and install (auto-detects atomic distro) |
| `make install-user` | Force install to ~/.local |
| `make install-system` | Force system-wide install to PREFIX |
| `make uninstall` | Remove installation |
| `make dev` | Quick dev cycle: build + install-user |
| `make clean` | Remove build artifacts (keep venv for speed) |
| `make distclean` | Remove everything including venv |
| `make test` | Run build validation tests |
| `make test-containers` | Test in Docker containers (multiple distros) |
| `make packages` | Build RPM and DEB packages |
| `make help` | Show detailed help |

### Makefile Variables

Override with `VARIABLE=value make target`:

```bash
# Install to custom location
make PREFIX=/opt/arctis install-system

# Use specific Python version
make PYTHON=python3.11 build

# Staging directory (for packaging)
make DESTDIR=/tmp/staging PREFIX=/usr install-system
```

### Testing the Build System

Automated test scripts in `scripts/`:

```bash
# Test Makefile functionality locally
./scripts/test-build.sh

# Test in Docker containers (Fedora, Ubuntu, Debian)
./scripts/test-containers.sh

# Test installation on current system (WARNING: installs/uninstalls)
./scripts/test-install.sh

# Run all tests
./scripts/test-all.sh --all
```

See [scripts/README.md](scripts/README.md) for detailed testing documentation.

### Why Makefile vs install.sh?

**Makefile advantages:**
- ⚡ **10-100x faster rebuilds** (incremental builds)
- 🧹 **Persistent venv** (cached dependencies)
- 🔧 **Separate build/install** (build once, install many times)
- 🚀 **Parallel builds** (`make -j4`)
- 📦 **Better for development** (quick iteration)

**install.sh advantages:**
- 🎯 **Simple one-step** (no make knowledge needed)
- ✅ **Always works** (full rebuild every time)
- 📖 **Familiar** (existing documentation)

**Both are supported!** Use install.sh for first-time users, Makefile for development.

## Need support?

Don't hesitate to [open an issue](https://github.com/elegos/Linux-Arctis-ChatMix/issues).

Please include as many details as possible, for example the otuput of `journalctl --user -b -f -u arctis-pcm`.

You can also run the software in debug mode, for increased output:

```bash
$ systemctl --user stop arctis-pcm.service
$ cd ~/.local/bin
$ python3 ./arctis_chatmix.py -v
# Debug level log will show

# To start again the service in normal mode
[CTRL]+[C]
$ systemctl --user start arctis-pcm.service
```
