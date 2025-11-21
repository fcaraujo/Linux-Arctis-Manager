#!/usr/bin/env bash

# Detect if we're on an atomic/immutable distro
is_atomic_distro() {
    [ -f /etc/ostree/remotes.d/fedora.conf ] || \
    [ -f /etc/ostree/remotes.d/fedora-atomic.conf ] || \
    [ -d /sysroot/ostree ] || \
    grep -q "ostree" /proc/cmdline 2>/dev/null
}

# Auto-detect atomic distro and set user mode unless explicitly overridden
if [ -z "${USER_INSTALL}" ] && [ -z "${CHROOT}" ]; then
    if is_atomic_distro; then
        echo "Detected atomic/immutable distro (OSTree-based)"
        echo "Enabling user-local installation mode (USER_INSTALL=1)"
        echo "This installs to ~/.local and is compatible with Bazzite/Fedora Atomic"
        echo ""
        USER_INSTALL=1
    fi
fi

# Determine installation mode and paths
if [ -n "${USER_INSTALL}" ]; then
    # User-local installation for atomic distros (Bazzite, Fedora Atomic, etc.)
    install_prefix="${HOME}/.local"
    use_sudo=0
    udev_location="etc" # /etc/udev/rules.d/ is writable on atomic distros
    systemd_location="user"
    echo "Installing in USER mode to ${install_prefix}"
elif [ -z "${PREFIX}" ]; then
    install_prefix=/usr/local
    use_sudo=1
    udev_location="usr"
    systemd_location="system"
else
    install_prefix=${PREFIX}
    use_sudo=1
    # For /usr prefix (RPM packages), use /etc for udev rules
    if [ "${PREFIX}" = "/usr" ]; then
        udev_location="etc"
    else
        udev_location="usr"
    fi
    systemd_location="system"
fi

if [ -n "${CHROOT}" ]; then
    chroot_path="${CHROOT%/}"
    use_sudo=0
else
    chroot_path=""
fi

# Files to install
bin_files=("dist/arctis-manager" "dist/arctis-manager-launcher")
systemd_service_file="systemd/arctis-manager.service"
udev_rules_file="udev/91-steelseries-arctis.rules"
desktop_file="ArctisManager.desktop"
icon_file="arctis_manager/images/steelseries_logo.svg"

# Install directories (no trailing slashes for consistency)
if [ -n "${USER_INSTALL}" ]; then
    # User-local paths for atomic distros
    applications_dir="${chroot_path}${install_prefix}/share/applications"
    icons_dir="${chroot_path}${install_prefix}/share/icons/hicolor/scalable/apps"
    bin_dir="${chroot_path}${install_prefix}/bin"
    udev_dir="${chroot_path}/etc/udev/rules.d"
    systemd_dir="${chroot_path}${install_prefix}/share/systemd/user"
else
    # Traditional system-wide paths
    applications_dir="${chroot_path}${install_prefix}/share/applications"

    # Icon location depends on prefix
    if [ "${install_prefix}" = "/usr" ]; then
        icons_dir="${chroot_path}${install_prefix}/share/icons/hicolor/scalable/apps"
    else
        icons_dir="${chroot_path}/usr/share/icons/hicolor/scalable/apps"
    fi

    bin_dir="${chroot_path}${install_prefix}/bin"

    # Udev rules location depends on udev_location
    if [ "${udev_location}" = "etc" ]; then
        udev_dir="${chroot_path}/etc/udev/rules.d"
    else
        udev_dir="${chroot_path}/usr/lib/udev/rules.d"
    fi

    # Systemd user units for system-wide installation
    systemd_dir="${chroot_path}/usr/lib/systemd/user"
fi

function superuserdo() {
    if [ "${chroot_path}" != "" ] || [ "${use_sudo}" = "0" ]; then
        $@
    else
        sudo $@
    fi
}

# Function to ensure a directory exists with correct user ownership
# For USER_INSTALL mode, creates directories as user and fixes ownership if needed
function ensure_user_dir() {
    local dir_path="$1"

    if [ -n "${USER_INSTALL}" ]; then
        # Create directory as user (not root)
        mkdir -p "${dir_path}" 2>/dev/null

        # Check if directory exists and is owned by root
        if [ -d "${dir_path}" ]; then
            local dir_owner=$(stat -c '%U' "${dir_path}" 2>/dev/null || stat -f '%Su' "${dir_path}" 2>/dev/null)
            if [ "${dir_owner}" = "root" ]; then
                echo "  → Fixing ownership of ${dir_path} (currently root-owned)"
                sudo chown -R ${USER}:${USER} "${dir_path}"
            fi

            # Verify we can write to it
            if [ ! -w "${dir_path}" ]; then
                echo "ERROR: Cannot write to ${dir_path} even after ownership fix"
                ls -ld "${dir_path}"
                return 1
            fi
        else
            echo "ERROR: Failed to create directory ${dir_path}"
            return 1
        fi
    else
        # System-wide install, use superuserdo
        superuserdo mkdir -p "${dir_path}"
    fi

    return 0
}

function install() {
    echo "Installing Arctis Manager..."

    # For USER_INSTALL mode, ensure ~/.local has correct ownership
    if [ -n "${USER_INSTALL}" ] && [ "${chroot_path}" == "" ]; then
        if [ -d "${HOME}/.local" ]; then
            local local_owner=$(stat -c '%U' "${HOME}/.local" 2>/dev/null || stat -f '%Su' "${HOME}/.local" 2>/dev/null)
            if [ "${local_owner}" = "root" ]; then
                echo "Fixing ownership of ~/.local directory (currently root-owned)..."
                sudo chown -R ${USER}:${USER} "${HOME}/.local"
            fi
        fi
    fi

    echo "Running pyinstaller to generate binary files"
    echo "Creating isolated build environment..."

    # Check if python3-venv is available
    if ! python3 -m venv --help >/dev/null 2>&1; then
        echo "ERROR: python3-venv is not available"
        if [ -n "${USER_INSTALL}" ]; then
            echo ""
            echo "On Bazzite/Atomic distros, you need to install python3 build tools:"
            echo "  sudo rpm-ostree install python3-devel gcc"
            echo "  systemctl reboot"
            echo ""
            echo "Alternatively, use a pre-built RPM package or build in toolbox:"
            echo "  toolbox create arctis-build"
            echo "  toolbox enter arctis-build"
            echo "  # Then run install.sh inside the toolbox"
        else
            echo "Please install python3-venv package for your distribution"
        fi
        exit 1
    fi

    # Create temporary virtual environment
    python3 -m venv .build-venv
    if [ $? -ne 0 ]; then
        echo "ERROR: Failed to create virtual environment"
        exit 1
    fi

    # Activate venv
    source .build-venv/bin/activate

    # Upgrade pip and install build dependencies
    echo "Installing build dependencies..."
    pip install --upgrade pip wheel setuptools
    pip install pyinstaller

    # Install runtime dependencies from requirements.txt
    if [ -f requirements.txt ]; then
        pip install -r requirements.txt
    else
        echo "WARNING: requirements.txt not found, installing from Pipfile"
        pip install PyQt6==6.8.0 pyusb==1.3.0 qasync==0.27.1 dbus-next==0.2.3
    fi

    # Build binaries with PyInstaller
    echo "Building arctis-manager binary..."
    pyinstaller arctis-manager.spec
    if [ $? -ne 0 ]; then
        echo "ERROR: Failed to build arctis-manager"
        deactivate
        rm -rf .build-venv
        exit 1
    fi

    echo "Building arctis-manager-launcher binary..."
    pyinstaller arctis-manager-launcher.spec
    if [ $? -ne 0 ]; then
        echo "ERROR: Failed to build arctis-manager-launcher"
        deactivate
        rm -rf .build-venv
        exit 1
    fi

    # Deactivate and cleanup
    deactivate
    rm -rf .build-venv

    echo "Build completed successfully!"

    # Create installation directories with proper ownership
    echo "Creating installation directories..."
    ensure_user_dir "${bin_dir}" || exit 1
    ensure_user_dir "${applications_dir}" || exit 1
    ensure_user_dir "${icons_dir}" || exit 1

    echo "Installing binaries in ${bin_dir}"
    for file in "${bin_files[@]}"; do
        dest_file="${bin_dir}/$(basename "${file}")"
        superuserdo cp "${file}" "${dest_file}" || { echo "ERROR: Failed to copy ${file}"; exit 1; }
        superuserdo chmod +x "${dest_file}"
    done

    echo "Installing desktop file in ${applications_dir}"
    dest_file="${applications_dir}/$(basename "${desktop_file}")"

    # For USER_INSTALL, we need to use absolute path in desktop file
    # Desktop files launched by systemd-based desktop environments may not inherit
    # the user's shell PATH, so ~/.local/bin might not be available
    if [ -n "${USER_INSTALL}" ]; then
        echo "  → Adjusting desktop file to use absolute path for launcher"
        # Create a temporary modified desktop file with absolute paths
        sed -e "s|Exec=arctis-manager-launcher|Exec=${bin_dir}/arctis-manager-launcher|g" \
            -e "/^Exec=/a TryExec=${bin_dir}/arctis-manager-launcher" \
            "${desktop_file}" > "${desktop_file}.tmp"
        superuserdo cp "${desktop_file}.tmp" "${dest_file}" || { echo "ERROR: Failed to copy desktop file"; rm -f "${desktop_file}.tmp"; exit 1; }
        rm -f "${desktop_file}.tmp"
    else
        superuserdo cp "${desktop_file}" "${dest_file}" || { echo "ERROR: Failed to copy desktop file"; exit 1; }
    fi

    # Update desktop database to ensure the desktop file is recognized
    if [ "${chroot_path}" == "" ]; then
        if [ -n "${USER_INSTALL}" ]; then
            echo "  → Updating desktop database"
            if command -v update-desktop-database >/dev/null 2>&1; then
                update-desktop-database "${applications_dir}" 2>/dev/null || true
            fi
        else
            if command -v update-desktop-database >/dev/null 2>&1; then
                superuserdo update-desktop-database "${applications_dir}" 2>/dev/null || true
            fi
        fi
    fi

    echo "Installing icon file in ${icons_dir}"
    dest_file="${icons_dir}/arctis_manager.svg"
    superuserdo cp "${icon_file}" "${dest_file}" || { echo "ERROR: Failed to copy icon file"; exit 1; }

    # Udev rules
    echo "Installing udev rules."
    superuserdo mkdir -p "${udev_dir}"
    superuserdo cp "${udev_rules_file}" "${udev_dir}"
    if [ "${chroot_path}" == "" ]; then
        if [ -n "${USER_INSTALL}" ]; then
            # On atomic distros, udev rules in /etc need sudo
            echo "NOTE: udev rules require sudo to install to /etc/udev/rules.d/"
            sudo mkdir -p /etc/udev/rules.d/
            sudo cp "${udev_rules_file}" /etc/udev/rules.d/
            sudo udevadm control --reload
            sudo udevadm trigger
        else
            superuserdo udevadm control --reload
            superuserdo udevadm trigger
        fi
    fi

    # SystemD service
    echo "Installing and enabling systemd user service."
    if [ "${chroot_path}" == "" ]; then
        systemctl --user disable --now "$(basename ${systemd_service_file})" 2>/dev/null
    fi
    ensure_user_dir "${systemd_dir}" || exit 1
    superuserdo cp "${systemd_service_file}" "${systemd_dir}" || { echo "ERROR: Failed to copy systemd service"; exit 1; }
    if [ "${chroot_path}" == "" ]; then
        if [ -n "${USER_INSTALL}" ]; then
            # For user installs, enable the service from ~/.local/share/systemd/user/
            systemctl --user daemon-reload
            systemctl --user enable --now "$(basename ${systemd_service_file})"
        else
            systemctl --user enable --now "$(basename ${systemd_service_file})"
        fi
    fi

    # Post-install instructions for atomic distros
    if [ -n "${USER_INSTALL}" ] && [ "${chroot_path}" == "" ]; then
        echo ""
        echo "=========================================="
        echo "Installation complete for atomic distro!"
        echo "=========================================="
        echo ""
        echo "Installed to: ${install_prefix}"
        echo ""
        echo "IMPORTANT NOTES FOR BAZZITE/ATOMIC DISTROS:"
        echo "1. Binaries are in ${bin_dir}"
        echo "   - Make sure ${bin_dir} is in your \$PATH"
        echo "   - Add to ~/.bashrc if needed: export PATH=\"\$HOME/.local/bin:\$PATH\""
        echo ""
        echo "2. The systemd service has been enabled"
        echo "   - Check status: systemctl --user status arctis-manager.service"
        echo ""
        echo "3. Udev rules installed to /etc/udev/rules.d/"
        echo "   - These persist across system updates"
        echo "   - Unplug and replug your device to activate"
        echo ""
        echo "4. This installation survives system updates!"
        echo "=========================================="
        echo ""
    fi
}

function uninstall() {
    echo "Uninstalling Arctis Manager..."
    echo

    echo "Removing udev rules."
    if [ -n "${USER_INSTALL}" ]; then
        sudo rm -f /etc/udev/rules.d/$(basename ${udev_rules_file}) 2>/dev/null
        sudo udevadm control --reload 2>/dev/null
        sudo udevadm trigger 2>/dev/null
    else
        superuserdo rm -f "${udev_dir}/$(basename ${udev_rules_file})" 2>/dev/null
    fi

    echo "Removing user systemd service."
    # systemd service
    systemctl --user disable --now "$(basename ${systemd_service_file})" 2>/dev/null
    if [ -n "${USER_INSTALL}" ]; then
        rm -f "${systemd_dir}/$(basename ${systemd_service_file})" 2>/dev/null
        systemctl --user daemon-reload
    else
        superuserdo rm -f "${systemd_dir}/$(basename ${systemd_service_file})" 2>/dev/null
    fi

    echo "Removing desktop file."
    superuserdo rm -f "${applications_dir}/$(basename ${desktop_file})" 2>/dev/null

    # Update desktop database after removing desktop file
    if [ "${chroot_path}" == "" ]; then
        if [ -n "${USER_INSTALL}" ]; then
            if command -v update-desktop-database >/dev/null 2>&1; then
                update-desktop-database "${applications_dir}" 2>/dev/null || true
            fi
        else
            if command -v update-desktop-database >/dev/null 2>&1; then
                superuserdo update-desktop-database "${applications_dir}" 2>/dev/null || true
            fi
        fi
    fi

    echo "Removing icon file."
    superuserdo rm -f "${icons_dir}/arctis_manager.svg" 2>/dev/null

    # Remove binaries
    echo "Removing binaries."
    for file in "${bin_files[@]}"; do
        superuserdo rm -f "${bin_dir}/$(basename "${file}")" 2>/dev/null
    done

    if [ -n "${USER_INSTALL}" ]; then
        echo ""
        echo "Uninstallation complete!"
        echo "Note: ~/.local directories are preserved (may contain other apps)"
    fi
}

# Uninstall previous version
./uninstall_old_arctis_chatmix.sh

if [[ -v UNINSTALL ]]; then
    uninstall
else
    install
fi
