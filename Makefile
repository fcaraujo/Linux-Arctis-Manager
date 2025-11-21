# Makefile for Linux-Arctis-Manager
# Run 'make help' for usage information

.POSIX:
.SUFFIXES:
SHELL := /bin/bash

# Configuration Variables

# Version management
VERSION_FILE := VERSION.ini
VERSION := $(shell grep '^SOFTWARE=' $(VERSION_FILE) | cut -d'=' -f2)
RELEASE := $(shell grep '^RELEASE=' $(VERSION_FILE) | cut -d'=' -f2)

# Python configuration
PYTHON := python3
PIP := .build-venv/bin/pip
PYINSTALLER := .build-venv/bin/pyinstaller

# Build directories
BUILD_DIR := build
DIST_DIR := dist
VENV_DIR := .build-venv
VENV_STAMP := $(VENV_DIR)/bin/activate

# Installation paths (can be overridden)
PREFIX ?= /usr/local
DESTDIR ?=
INSTALL := install
INSTALL_PROGRAM := $(INSTALL) -m 755
INSTALL_DATA := $(INSTALL) -m 644

# Binary names
BIN_MANAGER := arctis-manager
BIN_LAUNCHER := arctis-manager-launcher

# Source files
PYTHON_SOURCES := $(shell find arctis_manager -type f -name '*.py' 2>/dev/null)
PYTHON_SOURCES += arctis_manager.py arctis_manager_launcher.py
RESOURCES := arctis_manager/images/steelseries_logo.svg
RESOURCES += $(wildcard arctis_manager/lang/*.json)

# Spec files
SPEC_MANAGER := arctis-manager.spec
SPEC_LAUNCHER := arctis-manager-launcher.spec

# System files
SYSTEMD_SERVICE := systemd/arctis-manager.service
UDEV_RULES := udev/91-steelseries-arctis.rules
DESKTOP_FILE := ArctisManager.desktop
ICON_FILE := arctis_manager/images/steelseries_logo.svg

# Detect atomic distro (only when not in container)
IS_ATOMIC := $(shell [ ! -f /.dockerenv ] && ( \
                     [ -f /etc/ostree/remotes.d/fedora.conf ] || \
                     [ -f /etc/ostree/remotes.d/fedora-atomic.conf ] || \
                     [ -d /sysroot/ostree ] || \
                     grep -q ostree /proc/cmdline 2>/dev/null ) && echo 1 || echo 0)

# Phony Targets

.PHONY: all build venv install install-user install-system uninstall \
        clean distclean packages rpm deb test test-containers test-quick \
        help check-version print-vars debug dev

# Default Target

all: build

# Help Target

help:
	@echo "Linux-Arctis-Manager Build System"
	@echo "=================================="
	@echo ""
	@echo "Build Targets:"
	@echo "  make              - Build binaries (default, incremental)"
	@echo "  make venv         - Create/update Python virtual environment"
	@echo "  make clean        - Remove build artifacts (keep venv)"
	@echo "  make distclean    - Remove everything including venv"
	@echo ""
	@echo "Installation Targets:"
	@echo "  make install      - Build and install (auto-detects atomic distro)"
	@echo "  make install-user - Install to ~/.local (for Bazzite/Atomic)"
	@echo "  make install-system - Install system-wide to PREFIX"
	@echo "  make uninstall    - Remove installation"
	@echo "  make dev          - Quick: build + install-user (for development)"
	@echo ""
	@echo "Package Targets:"
	@echo "  make packages     - Build RPM and DEB packages (Docker-based)"
	@echo "  make rpm          - Build RPM packages only"
	@echo "  make deb          - Build DEB packages only"
	@echo ""
	@echo "Testing Targets:"
	@echo "  make test         - Run basic validation tests"
	@echo "  make test-containers - Run full tests in Docker containers"
	@echo "  make test-quick   - Quick sanity check (binary exists, runs --help)"
	@echo ""
	@echo "Debug Targets:"
	@echo "  make help         - Show this help"
	@echo "  make check-version - Check version consistency"
	@echo "  make print-vars   - Print Makefile variables"
	@echo ""
	@echo "Variables (override with VAR=value):"
	@echo "  PREFIX=/path      - Installation prefix (default: /usr/local)"
	@echo "  DESTDIR=/path     - Staging directory for packaging"
	@echo "  USER_INSTALL=1    - Force user-local installation"
	@echo "  PYTHON=python3.X  - Python interpreter to use"
	@echo ""
	@echo "Examples:"
	@echo "  make                           # Just build (incremental)"
	@echo "  make install                   # Build and install"
	@echo "  make PREFIX=/usr install       # Install to /usr"
	@echo "  make USER_INSTALL=1 install    # Force install to ~/.local"
	@echo "  make -j4                       # Parallel build (4 jobs)"
	@echo "  make dev                       # Quick dev cycle: build + install-user"
	@echo "  make test-containers           # Full test suite in containers"
	@echo ""
	@echo "Current Configuration:"
	@echo "  Version: $(VERSION)-$(RELEASE)"
	@echo "  Python: $(PYTHON)"
	@echo "  Atomic distro detected: $(IS_ATOMIC)"

# Virtual Environment

$(VENV_STAMP): requirements.txt
	@echo "==> Creating/updating Python virtual environment..."
	@if ! $(PYTHON) -m venv --help >/dev/null 2>&1; then \
		echo "ERROR: python3-venv not available"; \
		echo ""; \
		echo "Install dependencies:"; \
		echo "  Fedora/RHEL: sudo dnf install python3-devel gcc"; \
		echo "  Ubuntu/Debian: sudo apt install python3-dev python3-venv gcc"; \
		echo "  Bazzite/Atomic: sudo rpm-ostree install python3-devel gcc && systemctl reboot"; \
		echo ""; \
		exit 1; \
	fi
	$(PYTHON) -m venv .build-venv
	.build-venv/bin/pip install --upgrade pip wheel setuptools
	.build-venv/bin/pip install pyinstaller
	.build-venv/bin/pip install -r requirements.txt
	@touch $@
	@echo "==> Virtual environment ready"

venv: $(VENV_STAMP)

# Build Targets

# Use .PHONY for build steps that need dependency checking
# This forces Make to always check timestamps, but we only run pyinstaller if needed
.PHONY: check-manager-deps check-launcher-deps

check-manager-deps: $(PYTHON_SOURCES) $(RESOURCES) $(SPEC_MANAGER) requirements.txt $(VENV_STAMP)
	@# This target is always considered out of date, but recipe is empty

check-launcher-deps: arctis_manager_launcher.py $(SPEC_LAUNCHER) $(VENV_STAMP)
	@# This target is always considered out of date, but recipe is empty

$(DIST_DIR)/$(BIN_MANAGER): check-manager-deps
	@mkdir -p $(DIST_DIR)
	@# Check if binary exists and is newer than all dependencies
	@NEEDS_BUILD=0; \
	if [ ! -f "$@" ]; then \
		NEEDS_BUILD=1; \
	else \
		for dep in $(SPEC_MANAGER) requirements.txt arctis_manager.py $(VENV_STAMP); do \
			if [ "$$dep" -nt "$@" ]; then \
				NEEDS_BUILD=1; \
				break; \
			fi; \
		done; \
		for pyfile in $$(find arctis_manager -name '*.py' -newer "$@" 2>/dev/null); do \
			NEEDS_BUILD=1; \
			break; \
		done; \
	fi; \
	if [ $$NEEDS_BUILD -eq 1 ]; then \
		echo "==> Building $(BIN_MANAGER)..."; \
		.build-venv/bin/pyinstaller $(SPEC_MANAGER); \
		touch $@; \
		echo "==> Built $(DIST_DIR)/$(BIN_MANAGER)"; \
	else \
		echo "==> $(BIN_MANAGER) is up to date"; \
	fi

$(DIST_DIR)/$(BIN_LAUNCHER): check-launcher-deps
	@mkdir -p $(DIST_DIR)
	@# Check if binary exists and is newer than all dependencies
	@NEEDS_BUILD=0; \
	if [ ! -f "$@" ]; then \
		NEEDS_BUILD=1; \
	else \
		for dep in $(SPEC_LAUNCHER) arctis_manager_launcher.py $(VENV_STAMP); do \
			if [ "$$dep" -nt "$@" ]; then \
				NEEDS_BUILD=1; \
				break; \
			fi; \
		done; \
	fi; \
	if [ $$NEEDS_BUILD -eq 1 ]; then \
		echo "==> Building $(BIN_LAUNCHER)..."; \
		.build-venv/bin/pyinstaller $(SPEC_LAUNCHER); \
		touch $@; \
		echo "==> Built $(DIST_DIR)/$(BIN_LAUNCHER)"; \
	else \
		echo "==> $(BIN_LAUNCHER) is up to date"; \
	fi

build: $(DIST_DIR)/$(BIN_MANAGER) $(DIST_DIR)/$(BIN_LAUNCHER)
	@echo ""
	@echo "=========================================="
	@echo "Build complete!"
	@echo "=========================================="
	@echo "Binaries:"
	@echo "  - $(DIST_DIR)/$(BIN_MANAGER)"
	@echo "  - $(DIST_DIR)/$(BIN_LAUNCHER)"
	@echo ""
	@echo "Next steps:"
	@echo "  make install       # Install to system"
	@echo "  make test-quick    # Test binaries"
	@echo "  make dev           # Install to ~/.local (dev mode)"
	@echo "=========================================="

# Installation Targets

# Auto-detect installation mode
install: build
ifeq ($(IS_ATOMIC),1)
ifndef USER_INSTALL
	@echo "==> Detected atomic/immutable distro"
	@echo "==> Using user-local installation to ~/.local"
	@$(MAKE) install-user
else
	@$(MAKE) install-user
endif
else
ifdef USER_INSTALL
	@$(MAKE) install-user
else
	@$(MAKE) install-system
endif
endif

# User-local installation (Bazzite, Fedora Atomic, etc.)
install-user: build
	@echo "==> Installing to ~/.local (user mode)..."
	@# Uninstall previous version (arctis-chatmix name change)
	@echo "==> Checking for old arctis-chatmix installation..."
	@bash uninstall_old_arctis_chatmix.sh
	@# Fix ~/.local ownership if needed
	@if [ -d "$(HOME)/.local" ]; then \
		owner=$$(stat -c '%U' "$(HOME)/.local" 2>/dev/null || stat -f '%Su' "$(HOME)/.local" 2>/dev/null); \
		if [ "$$owner" = "root" ]; then \
			echo "==> Fixing ownership of ~/.local..."; \
			sudo chown -R $(USER):$(USER) "$(HOME)/.local"; \
		fi; \
	fi
	@# Create directories with ownership verification
	@echo "==> Creating installation directories..."
	@mkdir -p $(HOME)/.local/bin 2>/dev/null || true
	@if [ -d "$(HOME)/.local/bin" ]; then \
		owner=$$(stat -c '%U' "$(HOME)/.local/bin" 2>/dev/null || stat -f '%Su' "$(HOME)/.local/bin" 2>/dev/null); \
		if [ "$$owner" = "root" ]; then \
			echo "  → Fixing ownership of $(HOME)/.local/bin (currently root-owned)"; \
			sudo chown -R $(USER):$(USER) "$(HOME)/.local/bin"; \
		fi; \
		if [ ! -w "$(HOME)/.local/bin" ]; then \
			echo "ERROR: Cannot write to $(HOME)/.local/bin even after ownership fix"; \
			ls -ld "$(HOME)/.local/bin"; \
			exit 1; \
		fi; \
	else \
		echo "ERROR: Failed to create directory $(HOME)/.local/bin"; \
		exit 1; \
	fi
	@mkdir -p $(HOME)/.local/share/applications 2>/dev/null || true
	@if [ -d "$(HOME)/.local/share/applications" ]; then \
		owner=$$(stat -c '%U' "$(HOME)/.local/share/applications" 2>/dev/null || stat -f '%Su' "$(HOME)/.local/share/applications" 2>/dev/null); \
		if [ "$$owner" = "root" ]; then \
			echo "  → Fixing ownership of $(HOME)/.local/share/applications (currently root-owned)"; \
			sudo chown -R $(USER):$(USER) "$(HOME)/.local/share/applications"; \
		fi; \
		if [ ! -w "$(HOME)/.local/share/applications" ]; then \
			echo "ERROR: Cannot write to $(HOME)/.local/share/applications even after ownership fix"; \
			ls -ld "$(HOME)/.local/share/applications"; \
			exit 1; \
		fi; \
	else \
		echo "ERROR: Failed to create directory $(HOME)/.local/share/applications"; \
		exit 1; \
	fi
	@mkdir -p $(HOME)/.local/share/icons/hicolor/scalable/apps 2>/dev/null || true
	@if [ -d "$(HOME)/.local/share/icons/hicolor/scalable/apps" ]; then \
		owner=$$(stat -c '%U' "$(HOME)/.local/share/icons/hicolor/scalable/apps" 2>/dev/null || stat -f '%Su' "$(HOME)/.local/share/icons/hicolor/scalable/apps" 2>/dev/null); \
		if [ "$$owner" = "root" ]; then \
			echo "  → Fixing ownership of $(HOME)/.local/share/icons/hicolor/scalable/apps (currently root-owned)"; \
			sudo chown -R $(USER):$(USER) "$(HOME)/.local/share/icons/hicolor/scalable/apps"; \
		fi; \
		if [ ! -w "$(HOME)/.local/share/icons/hicolor/scalable/apps" ]; then \
			echo "ERROR: Cannot write to $(HOME)/.local/share/icons/hicolor/scalable/apps even after ownership fix"; \
			ls -ld "$(HOME)/.local/share/icons/hicolor/scalable/apps"; \
			exit 1; \
		fi; \
	else \
		echo "ERROR: Failed to create directory $(HOME)/.local/share/icons/hicolor/scalable/apps"; \
		exit 1; \
	fi
	@mkdir -p $(HOME)/.local/share/systemd/user 2>/dev/null || true
	@if [ -d "$(HOME)/.local/share/systemd/user" ]; then \
		owner=$$(stat -c '%U' "$(HOME)/.local/share/systemd/user" 2>/dev/null || stat -f '%Su' "$(HOME)/.local/share/systemd/user" 2>/dev/null); \
		if [ "$$owner" = "root" ]; then \
			echo "  → Fixing ownership of $(HOME)/.local/share/systemd/user (currently root-owned)"; \
			sudo chown -R $(USER):$(USER) "$(HOME)/.local/share/systemd/user"; \
		fi; \
		if [ ! -w "$(HOME)/.local/share/systemd/user" ]; then \
			echo "ERROR: Cannot write to $(HOME)/.local/share/systemd/user even after ownership fix"; \
			ls -ld "$(HOME)/.local/share/systemd/user"; \
			exit 1; \
		fi; \
	else \
		echo "ERROR: Failed to create directory $(HOME)/.local/share/systemd/user"; \
		exit 1; \
	fi
	@# Install binaries
	@echo "==> Installing binaries in $(HOME)/.local/bin"
	$(INSTALL_PROGRAM) $(DIST_DIR)/$(BIN_MANAGER) $(HOME)/.local/bin/ || { echo "ERROR: Failed to copy $(BIN_MANAGER)"; exit 1; }
	$(INSTALL_PROGRAM) $(DIST_DIR)/$(BIN_LAUNCHER) $(HOME)/.local/bin/ || { echo "ERROR: Failed to copy $(BIN_LAUNCHER)"; exit 1; }
	@chmod +x $(HOME)/.local/bin/$(BIN_MANAGER)
	@chmod +x $(HOME)/.local/bin/$(BIN_LAUNCHER)
	@# Install desktop file with absolute path for launcher
	@# Desktop files may not inherit user shell PATH on systemd-based desktop environments
	@echo "==> Installing desktop file with absolute launcher path..."
	@sed -e "s|Exec=arctis-manager-launcher|Exec=$(HOME)/.local/bin/arctis-manager-launcher|g" \
	     -e "/^Exec=/a TryExec=$(HOME)/.local/bin/arctis-manager-launcher" \
	     $(DESKTOP_FILE) > $(DESKTOP_FILE).tmp
	$(INSTALL_DATA) $(DESKTOP_FILE).tmp $(HOME)/.local/share/applications/ArctisManager.desktop
	@rm -f $(DESKTOP_FILE).tmp
	@# Update desktop database
	@if command -v update-desktop-database >/dev/null 2>&1; then \
		echo "==> Updating desktop database..."; \
		update-desktop-database $(HOME)/.local/share/applications 2>/dev/null || true; \
	fi
	@# Install icon
	$(INSTALL_DATA) $(ICON_FILE) $(HOME)/.local/share/icons/hicolor/scalable/apps/arctis_manager.svg
	@# Install systemd service
	@systemctl --user disable --now arctis-manager.service 2>/dev/null || true
	$(INSTALL_DATA) $(SYSTEMD_SERVICE) $(HOME)/.local/share/systemd/user/
	@systemctl --user daemon-reload
	@systemctl --user enable --now arctis-manager.service
	@# Enable user lingering so service starts on boot (before login)
	@echo "==> Enabling user lingering for auto-start on boot..."
	@loginctl enable-linger $(USER) 2>/dev/null || \
		{ echo "WARNING: Could not enable lingering. Service will only start after login."; \
		  echo "Run manually: loginctl enable-linger \$$USER"; }
	@# Install udev rules (needs sudo)
	@echo "==> Installing udev rules (requires sudo)..."
	@sudo mkdir -p /etc/udev/rules.d
	@sudo $(INSTALL_DATA) $(UDEV_RULES) /etc/udev/rules.d/
	@sudo udevadm control --reload 2>/dev/null || true
	@sudo udevadm trigger 2>/dev/null || true
	@echo ""
	@echo "=========================================="
	@echo "Installation complete for atomic distro!"
	@echo "=========================================="
	@echo ""
	@echo "Installed to: $(HOME)/.local"
	@echo ""
	@echo "IMPORTANT NOTES FOR BAZZITE/ATOMIC DISTROS:"
	@echo "1. Binaries are in $(HOME)/.local/bin"
	@echo "   - Make sure $(HOME)/.local/bin is in your \$$PATH"
	@echo "   - Add to ~/.bashrc if needed: export PATH=\"\$$HOME/.local/bin:\$$PATH\""
	@echo ""
	@echo "2. The systemd service has been enabled AND user lingering is enabled"
	@echo "   - Service will auto-start on boot (before login)"
	@echo "   - Check status: systemctl --user status arctis-manager.service"
	@echo "   - Check lingering: loginctl show-user \$$USER | grep Linger"
	@echo ""
	@echo "3. Udev rules installed to /etc/udev/rules.d/"
	@echo "   - These persist across system updates"
	@echo "   - Unplug and replug your device to activate"
	@echo ""
	@echo "4. This installation survives system updates!"
	@echo ""
	@echo "To uninstall:"
	@echo "  make uninstall"
	@echo "=========================================="

# System-wide installation
install-system: build
	@echo "==> Installing system-wide to $(PREFIX)..."
	@# When DESTDIR is set, we're in packaging mode
	@if [ -n "$(DESTDIR)" ]; then \
		echo "==> Packaging mode: installing to DESTDIR=$(DESTDIR)"; \
	fi
	@# Create directories
	$(INSTALL) -d $(DESTDIR)$(PREFIX)/bin
	$(INSTALL) -d $(DESTDIR)$(PREFIX)/share/applications
	@# Icon location depends on prefix
	@if [ "$(PREFIX)" = "/usr" ]; then \
		$(INSTALL) -d $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps; \
	else \
		$(INSTALL) -d $(DESTDIR)/usr/share/icons/hicolor/scalable/apps; \
	fi
	$(INSTALL) -d $(DESTDIR)/usr/lib/systemd/user
	@# Install binaries
	@echo "==> Installing binaries in $(DESTDIR)$(PREFIX)/bin"
	$(INSTALL_PROGRAM) $(DIST_DIR)/$(BIN_MANAGER) $(DESTDIR)$(PREFIX)/bin/ || { echo "ERROR: Failed to copy $(BIN_MANAGER)"; exit 1; }
	$(INSTALL_PROGRAM) $(DIST_DIR)/$(BIN_LAUNCHER) $(DESTDIR)$(PREFIX)/bin/ || { echo "ERROR: Failed to copy $(BIN_LAUNCHER)"; exit 1; }
	@# Install desktop file (no modification needed for system install, PATH should be available)
	@echo "==> Installing desktop file"
	$(INSTALL_DATA) $(DESKTOP_FILE) $(DESTDIR)$(PREFIX)/share/applications/ || { echo "ERROR: Failed to copy desktop file"; exit 1; }
	@# Update desktop database (only if not in packaging mode)
	@if [ -z "$(DESTDIR)" ] && command -v update-desktop-database >/dev/null 2>&1; then \
		echo "==> Updating desktop database..."; \
		sudo update-desktop-database $(PREFIX)/share/applications 2>/dev/null || true; \
	fi
	@# Install icon (location depends on prefix)
	@echo "==> Installing icon file"
	@if [ "$(PREFIX)" = "/usr" ]; then \
		$(INSTALL_DATA) $(ICON_FILE) $(DESTDIR)$(PREFIX)/share/icons/hicolor/scalable/apps/arctis_manager.svg || { echo "ERROR: Failed to copy icon file"; exit 1; }; \
	else \
		$(INSTALL_DATA) $(ICON_FILE) $(DESTDIR)/usr/share/icons/hicolor/scalable/apps/arctis_manager.svg || { echo "ERROR: Failed to copy icon file"; exit 1; }; \
	fi
	@# Install systemd service
	@echo "==> Installing systemd service"
	$(INSTALL_DATA) $(SYSTEMD_SERVICE) $(DESTDIR)/usr/lib/systemd/user/ || { echo "ERROR: Failed to copy systemd service"; exit 1; }
	@# Install udev rules (location depends on PREFIX)
	@echo "==> Installing udev rules"
ifeq ($(PREFIX),/usr)
	$(INSTALL) -d $(DESTDIR)/etc/udev/rules.d
	$(INSTALL_DATA) $(UDEV_RULES) $(DESTDIR)/etc/udev/rules.d/ || { echo "ERROR: Failed to copy udev rules"; exit 1; }
else
	$(INSTALL) -d $(DESTDIR)/usr/lib/udev/rules.d
	$(INSTALL_DATA) $(UDEV_RULES) $(DESTDIR)/usr/lib/udev/rules.d/ || { echo "ERROR: Failed to copy udev rules"; exit 1; }
endif
	@# Only enable services and reload udev if not in packaging mode
	@if [ -z "$(DESTDIR)" ]; then \
		echo "==> Enabling systemd service..."; \
		systemctl --user enable --now arctis-manager.service 2>/dev/null || true; \
		echo "==> Reloading udev..."; \
		sudo udevadm control --reload 2>/dev/null || true; \
		sudo udevadm trigger 2>/dev/null || true; \
	fi
	@echo ""
	@echo "=========================================="
	@echo "Installation complete!"
	@echo "=========================================="
	@echo "Installed to: $(PREFIX)"
	@if [ -n "$(DESTDIR)" ]; then \
		echo "Build root: $(DESTDIR)"; \
	fi
	@echo "=========================================="

# Uninstallation
uninstall:
	@echo "==> Uninstalling Arctis Manager..."
	@# Detect installation mode and uninstall accordingly
	@if [ -f "$(HOME)/.local/bin/$(BIN_MANAGER)" ]; then \
		echo "==> Detected user installation, removing from ~/.local"; \
		systemctl --user disable --now arctis-manager.service 2>/dev/null || true; \
		rm -f $(HOME)/.local/bin/$(BIN_MANAGER); \
		rm -f $(HOME)/.local/bin/$(BIN_LAUNCHER); \
		rm -f $(HOME)/.local/share/applications/ArctisManager.desktop; \
		if command -v update-desktop-database >/dev/null 2>&1; then \
			echo "==> Updating desktop database..."; \
			update-desktop-database $(HOME)/.local/share/applications 2>/dev/null || true; \
		fi; \
		rm -f $(HOME)/.local/share/icons/hicolor/scalable/apps/arctis_manager.svg; \
		rm -f $(HOME)/.local/share/systemd/user/arctis-manager.service; \
		systemctl --user daemon-reload; \
		echo "NOTE: User lingering was enabled during installation and is still active."; \
		echo "      If you want to disable it (only if no other user services need it):"; \
		echo "      loginctl disable-linger \$$USER"; \
		sudo rm -f /etc/udev/rules.d/91-steelseries-arctis.rules 2>/dev/null || true; \
		sudo udevadm control --reload 2>/dev/null || true; \
		sudo udevadm trigger 2>/dev/null || true; \
		echo "==> User installation removed"; \
	elif [ -f "$(PREFIX)/bin/$(BIN_MANAGER)" ]; then \
		echo "==> Detected system installation, removing from $(PREFIX)"; \
		systemctl --user disable --now arctis-manager.service 2>/dev/null || true; \
		sudo rm -f $(PREFIX)/bin/$(BIN_MANAGER); \
		sudo rm -f $(PREFIX)/bin/$(BIN_LAUNCHER); \
		sudo rm -f $(PREFIX)/share/applications/ArctisManager.desktop; \
		sudo rm -f /usr/share/icons/hicolor/scalable/apps/arctis_manager.svg; \
		sudo rm -f /usr/lib/systemd/user/arctis-manager.service; \
		sudo rm -f /etc/udev/rules.d/91-steelseries-arctis.rules; \
		sudo rm -f /usr/lib/udev/rules.d/91-steelseries-arctis.rules; \
		sudo udevadm control --reload 2>/dev/null || true; \
		sudo udevadm trigger 2>/dev/null || true; \
		echo "==> System installation removed"; \
	else \
		echo "WARNING: No installation found"; \
		echo "Checked:"; \
		echo "  - $(HOME)/.local/bin/$(BIN_MANAGER)"; \
		echo "  - $(PREFIX)/bin/$(BIN_MANAGER)"; \
	fi
	@echo "==> Uninstallation complete!"

# Package Building

packages: rpm deb

rpm: build
	@echo "==> Building RPM packages..."
	cd package_managers && bash fedora.sh

deb: build
	@echo "==> Building DEB packages..."
	cd package_managers && bash ubuntu.sh

# Testing Targets

test-quick: build
	@echo "==> Running quick sanity tests..."
	@echo -n "Checking if $(BIN_MANAGER) exists... "
	@test -f $(DIST_DIR)/$(BIN_MANAGER) && echo "OK" || (echo "FAIL" && exit 1)
	@echo -n "Checking if $(BIN_LAUNCHER) exists... "
	@test -f $(DIST_DIR)/$(BIN_LAUNCHER) && echo "OK" || (echo "FAIL" && exit 1)
	@echo -n "Checking if $(BIN_MANAGER) is executable... "
	@test -x $(DIST_DIR)/$(BIN_MANAGER) && echo "OK" || (echo "FAIL" && exit 1)
	@echo -n "Testing $(BIN_MANAGER) --help... "
	@$(DIST_DIR)/$(BIN_MANAGER) --help >/dev/null 2>&1 && echo "OK" || echo "SKIP (may require device)"
	@echo ""
	@echo "==> Quick tests passed!"

test: test-quick
	@echo "==> Running extended tests..."
	@bash scripts/test-build.sh

test-containers:
	@echo "==> Running tests in Docker containers..."
	@bash scripts/test-containers.sh

# Development Shortcuts

dev: build install-user
	@echo ""
	@echo "==> Development installation complete!"
	@echo "    Binary installed to ~/.local/bin/"
	@echo "    Service running: systemctl --user status arctis-manager"

# Cleaning

clean:
	@echo "==> Cleaning build artifacts..."
	rm -rf $(BUILD_DIR)
	rm -rf $(DIST_DIR)
	rm -rf __pycache__
	find . -type d -name '__pycache__' -exec rm -rf {} + 2>/dev/null || true
	find . -type f -name '*.pyc' -delete 2>/dev/null || true
	find . -type f -name '*.pyo' -delete 2>/dev/null || true
	find . -type f -name '*.spec.bak' -delete 2>/dev/null || true
	@echo "==> Clean complete (venv preserved for faster rebuilds)"

distclean: clean
	@echo "==> Removing virtual environment..."
	rm -rf $(VENV_DIR)
	rm -rf package_managers/rpm
	rm -rf package_managers/deb
	@echo "==> Deep clean complete (next build will be from scratch)"

# Debug/Development Targets

print-vars:
	@echo "=========================================="
	@echo "Makefile Configuration"
	@echo "=========================================="
	@echo "VERSION=$(VERSION)"
	@echo "RELEASE=$(RELEASE)"
	@echo "PYTHON=$(PYTHON)"
	@echo "PREFIX=$(PREFIX)"
	@echo "DESTDIR=$(DESTDIR)"
	@echo "IS_ATOMIC=$(IS_ATOMIC)"
	@echo "VENV_DIR=$(VENV_DIR)"
	@echo "DIST_DIR=$(DIST_DIR)"
	@echo "BUILD_DIR=$(BUILD_DIR)"
	@echo "=========================================="
	@echo "Source Files: $(words $(PYTHON_SOURCES)) Python files"
	@echo "Resources: $(words $(RESOURCES)) files"
	@echo "=========================================="

debug: print-vars
	@echo ""
	@echo "Python source files:"
	@for f in $(PYTHON_SOURCES); do echo "  $$f"; done
	@echo ""
	@echo "Resources:"
	@for f in $(RESOURCES); do echo "  $$f"; done

check-version:
	@echo "Version information:"
	@echo "  VERSION.ini: $(VERSION)-$(RELEASE)"
	@echo -n "  arctis_manager.py: "
	@grep -E "version\s*=.*['\"]" arctis_manager.py | head -1 | sed "s/.*['\"]//;s/['\"].*//" || echo "NOT FOUND"
	@echo ""
	@echo "Checking for version mismatches..."
	@if grep -q "version.*=.*['\"]$(VERSION)['\"]" arctis_manager.py; then \
		echo "  ✓ Versions match!"; \
	else \
		echo "  ✗ WARNING: Version mismatch detected!"; \
		echo "    Update arctis_manager.py to match VERSION.ini"; \
	fi

