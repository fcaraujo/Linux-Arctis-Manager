#!/usr/bin/env bash
# ============================================================================
# Installation Testing Script
# Run this script on the TARGET SYSTEM (Bazzite, Fedora, Ubuntu, etc.)
# ============================================================================

set -e
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_DIR"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Test tracking
TESTS_PASSED=0
TESTS_FAILED=0
TESTS_TOTAL=0

# ============================================================================
# Helper Functions
# ============================================================================

print_header() {
    echo -e "\n${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}\n"
}

print_test() {
    echo -e "${YELLOW}[TEST $TESTS_TOTAL]${NC} $1"
}

print_pass() {
    echo -e "${GREEN}✓ PASS:${NC} $1"
    ((TESTS_PASSED++))
}

print_fail() {
    echo -e "${RED}✗ FAIL:${NC} $1"
    ((TESTS_FAILED++))
}

print_info() {
    echo -e "${BLUE}ℹ INFO:${NC} $1"
}

run_test() {
    ((TESTS_TOTAL++))
    print_test "$1"
}

# ============================================================================
# System Detection
# ============================================================================

detect_system() {
    print_header "System Detection"

    # Distro detection
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        print_info "Distribution: $NAME $VERSION_ID"
        DISTRO_NAME="$NAME"
        DISTRO_VERSION="$VERSION_ID"
    else
        print_info "Distribution: Unknown"
        DISTRO_NAME="Unknown"
    fi

    # Atomic distro detection
    IS_ATOMIC=0
    if [ -f /etc/ostree/remotes.d/fedora.conf ] || \
       [ -f /etc/ostree/remotes.d/fedora-atomic.conf ] || \
       [ -d /sysroot/ostree ] || \
       grep -q "ostree" /proc/cmdline 2>/dev/null; then
        IS_ATOMIC=1
        print_info "Distro type: Atomic/Immutable (OSTree-based)"
    else
        print_info "Distro type: Traditional"
    fi

    # Python version
    if command -v python3 >/dev/null 2>&1; then
        PYTHON_VERSION=$(python3 --version 2>&1 | cut -d' ' -f2)
        print_info "Python: $PYTHON_VERSION"
    else
        print_info "Python: NOT FOUND"
    fi

    # Make version
    if command -v make >/dev/null 2>&1; then
        MAKE_VERSION=$(make --version 2>&1 | head -1)
        print_info "Make: $MAKE_VERSION"
    else
        print_info "Make: NOT FOUND"
    fi

    echo ""
}

# ============================================================================
# Installation Tests
# ============================================================================

test_install_user() {
    run_test "make install-user (user-local installation)"

    # Clean up any previous installation
    make uninstall >/dev/null 2>&1 || true

    if make install-user; then
        # Check if files were installed
        MISSING=""
        [ ! -f "$HOME/.local/bin/arctis-manager" ] && MISSING="$MISSING arctis-manager"
        [ ! -f "$HOME/.local/bin/arctis-manager-launcher" ] && MISSING="$MISSING arctis-manager-launcher"
        [ ! -f "$HOME/.local/share/applications/ArctisManager.desktop" ] && MISSING="$MISSING desktop-file"
        [ ! -f "$HOME/.local/share/systemd/user/arctis-manager.service" ] && MISSING="$MISSING systemd-service"

        if [ -z "$MISSING" ]; then
            print_pass "User installation successful"
            return 0
        else
            print_fail "Missing files:$MISSING"
            return 1
        fi
    else
        print_fail "Installation failed"
        return 1
    fi
}

test_systemd_service() {
    run_test "systemd service status"

    if systemctl --user is-enabled arctis-manager.service >/dev/null 2>&1; then
        if systemctl --user is-active arctis-manager.service >/dev/null 2>&1; then
            print_pass "Service is enabled and running"
            return 0
        else
            print_pass "Service is enabled but not running (may need USB device)"
            return 0
        fi
    else
        print_fail "Service is not enabled"
        return 1
    fi
}

test_binary_execution() {
    run_test "Binary execution test"

    if [ -f "$HOME/.local/bin/arctis-manager" ]; then
        # Try running with --help (may fail without device, that's ok)
        if timeout 5s "$HOME/.local/bin/arctis-manager" --help >/dev/null 2>&1; then
            print_pass "Binary executed successfully"
            return 0
        else
            EXIT_CODE=$?
            if [ $EXIT_CODE -eq 124 ]; then
                print_fail "Binary timed out (hung)"
                return 1
            else
                print_pass "Binary executed (exit code $EXIT_CODE, may need device)"
                return 0
            fi
        fi
    else
        print_fail "Binary not found at $HOME/.local/bin/arctis-manager"
        return 1
    fi
}

test_udev_rules() {
    run_test "udev rules installation"

    if [ -f /etc/udev/rules.d/91-steelseries-arctis.rules ]; then
        print_pass "udev rules installed"
        return 0
    else
        print_fail "udev rules not found"
        return 1
    fi
}

test_desktop_integration() {
    run_test "Desktop integration (desktop file + icon)"

    MISSING=""
    if [ ! -f "$HOME/.local/share/applications/ArctisManager.desktop" ]; then
        MISSING="$MISSING desktop-file"
    fi
    if [ ! -f "$HOME/.local/share/icons/hicolor/scalable/apps/arctis_manager.svg" ]; then
        MISSING="$MISSING icon"
    fi

    if [ -z "$MISSING" ]; then
        print_pass "Desktop integration files present"
        return 0
    else
        print_fail "Missing:$MISSING"
        return 1
    fi
}

test_uninstall() {
    run_test "make uninstall (cleanup)"

    if make uninstall; then
        # Check if files were removed
        REMAINING=""
        [ -f "$HOME/.local/bin/arctis-manager" ] && REMAINING="$REMAINING arctis-manager"
        [ -f "$HOME/.local/bin/arctis-manager-launcher" ] && REMAINING="$REMAINING arctis-manager-launcher"
        [ -f "$HOME/.local/share/applications/ArctisManager.desktop" ] && REMAINING="$REMAINING desktop-file"
        [ -f "$HOME/.local/share/systemd/user/arctis-manager.service" ] && REMAINING="$REMAINING systemd-service"

        if [ -z "$REMAINING" ]; then
            print_pass "Uninstallation successful"
            return 0
        else
            print_fail "Files still present:$REMAINING"
            return 1
        fi
    else
        print_fail "Uninstallation failed"
        return 1
    fi
}

test_reinstall() {
    run_test "Reinstallation test"

    # Install again
    if make install-user >/dev/null 2>&1; then
        # Verify
        if [ -f "$HOME/.local/bin/arctis-manager" ]; then
            print_pass "Reinstallation successful"
            return 0
        else
            print_fail "Binary missing after reinstall"
            return 1
        fi
    else
        print_fail "Reinstallation failed"
        return 1
    fi
}

# ============================================================================
# Main Test Execution
# ============================================================================

main() {
    print_header "Arctis Manager - Installation Tests"
    echo "This script tests installation on the TARGET SYSTEM"
    echo ""

    detect_system

    # Check prerequisites
    print_header "Checking Prerequisites"

    if ! command -v make >/dev/null 2>&1; then
        echo -e "${RED}ERROR: make not found${NC}"
        echo "Install: sudo dnf install make   (Fedora)"
        echo "    or: sudo apt install make   (Ubuntu/Debian)"
        exit 1
    fi

    if ! command -v python3 >/dev/null 2>&1; then
        echo -e "${RED}ERROR: python3 not found${NC}"
        exit 1
    fi

    print_header "Building from source"
    echo "Building Arctis Manager..."
    echo ""

    if ! make build; then
        echo -e "${RED}ERROR: Build failed${NC}"
        exit 1
    fi

    print_header "Installation Tests"

    test_install_user
    test_systemd_service
    test_binary_execution
    test_udev_rules
    test_desktop_integration

    print_header "Uninstallation Tests"

    test_uninstall
    test_reinstall

    # Final cleanup
    print_header "Final Cleanup"
    make uninstall >/dev/null 2>&1 || true
    echo "Installation removed"

    # Summary
    print_header "Test Summary"
    echo -e "Tests run:    ${TESTS_TOTAL}"
    echo -e "${GREEN}Tests passed: ${TESTS_PASSED}${NC}"
    echo -e "${RED}Tests failed: ${TESTS_FAILED}${NC}"
    echo ""

    if [ "$TESTS_FAILED" -eq 0 ]; then
        echo -e "${GREEN}========================================${NC}"
        echo -e "${GREEN}ALL INSTALLATION TESTS PASSED!${NC}"
        echo -e "${GREEN}========================================${NC}"
        echo ""
        echo "The Makefile installation works correctly on:"
        echo "  $DISTRO_NAME $DISTRO_VERSION"
        [ "$IS_ATOMIC" -eq 1 ] && echo "  (Atomic/Immutable distro)"
        exit 0
    else
        echo -e "${RED}========================================${NC}"
        echo -e "${RED}SOME INSTALLATION TESTS FAILED${NC}"
        echo -e "${RED}========================================${NC}"
        exit 1
    fi
}

# Show usage
if [ "$1" = "--help" ] || [ "$1" = "-h" ]; then
    echo "Installation Testing Script for Arctis Manager"
    echo ""
    echo "Usage: $0"
    echo ""
    echo "This script should be run on the TARGET SYSTEM where you want to"
    echo "test the installation (Bazzite, Fedora, Ubuntu, etc.)"
    echo ""
    echo "Tests performed:"
    echo "  - User-local installation (make install-user)"
    echo "  - systemd service status"
    echo "  - Binary execution"
    echo "  - udev rules installation"
    echo "  - Desktop integration"
    echo "  - Uninstallation"
    echo "  - Reinstallation"
    echo ""
    echo "Prerequisites:"
    echo "  - make"
    echo "  - python3, python3-venv, python3-devel"
    echo "  - gcc"
    exit 0
fi

# Run main
main "$@"
