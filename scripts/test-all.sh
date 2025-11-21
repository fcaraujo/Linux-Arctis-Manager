#!/usr/bin/env bash
# ============================================================================
# Master Test Script - Runs all test suites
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
CYAN='\033[0;36m'
NC='\033[0m'

# ============================================================================
# Configuration
# ============================================================================

RUN_BUILD_TESTS=1
RUN_CONTAINER_TESTS=0
RUN_INSTALL_TESTS=0
QUICK_MODE=0

# ============================================================================
# Helper Functions
# ============================================================================

print_header() {
    echo -e "\n${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}\n"
}

print_pass() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_fail() {
    echo -e "${RED}✗ $1${NC}"
}

print_info() {
    echo -e "${CYAN}ℹ $1${NC}"
}

show_usage() {
    cat <<EOF
Arctis Manager - Master Test Script

Usage: $0 [OPTIONS]

Options:
  --all              Run all test suites (build + containers + install)
  --build            Run build tests only (default)
  --containers       Run container tests only
  --install          Run installation tests only
  --quick            Quick mode (faster, less thorough)
  --help, -h         Show this help

Test Suites:
  Build Tests        - Tests Makefile functionality, incremental builds
  Container Tests    - Tests in Docker containers (Fedora, Ubuntu, Debian)
  Install Tests      - Tests installation on the current system

Examples:
  $0                 # Run build tests only
  $0 --all           # Run all test suites
  $0 --containers    # Run container tests only
  $0 --quick --all   # Quick run of all tests

Note: Container tests require Docker to be installed and running.
      Install tests will actually install/uninstall on the current system.

EOF
}

# ============================================================================
# Test Suite Runners
# ============================================================================

run_build_tests() {
    print_header "Running Build Tests"
    print_info "Testing Makefile functionality and incremental builds"
    echo ""

    if bash "$SCRIPT_DIR/test-build.sh"; then
        print_pass "Build tests passed"
        return 0
    else
        print_fail "Build tests failed"
        return 1
    fi
}

run_container_tests() {
    print_header "Running Container Tests"
    print_info "Testing in Docker containers for multiple distros"
    echo ""

    # Check Docker
    if ! command -v docker >/dev/null 2>&1; then
        print_fail "Docker not found - skipping container tests"
        print_info "Install Docker to run container tests"
        return 1
    fi

    if ! docker ps >/dev/null 2>&1; then
        print_fail "Cannot connect to Docker daemon - skipping container tests"
        print_info "Start Docker: systemctl start docker"
        return 1
    fi

    local args=""
    [ "$QUICK_MODE" -eq 1 ] && args="--quick"

    if bash "$SCRIPT_DIR/test-containers.sh" $args; then
        print_pass "Container tests passed"
        return 0
    else
        print_fail "Container tests failed"
        return 1
    fi
}

run_install_tests() {
    print_header "Running Installation Tests"
    print_info "Testing installation on the current system"
    echo ""

    # Warning
    echo -e "${YELLOW}WARNING:${NC} This will install and uninstall Arctis Manager on this system"
    echo -n "Continue? (y/N) "
    read -r response

    if [[ ! "$response" =~ ^[Yy]$ ]]; then
        print_info "Installation tests skipped by user"
        return 0
    fi

    if bash "$SCRIPT_DIR/test-install.sh"; then
        print_pass "Installation tests passed"
        return 0
    else
        print_fail "Installation tests failed"
        return 1
    fi
}

# ============================================================================
# Main
# ============================================================================

main() {
    # Parse arguments
    if [ $# -eq 0 ]; then
        RUN_BUILD_TESTS=1
        RUN_CONTAINER_TESTS=0
        RUN_INSTALL_TESTS=0
    else
        RUN_BUILD_TESTS=0
        RUN_CONTAINER_TESTS=0
        RUN_INSTALL_TESTS=0

        while [ $# -gt 0 ]; do
            case "$1" in
                --all)
                    RUN_BUILD_TESTS=1
                    RUN_CONTAINER_TESTS=1
                    RUN_INSTALL_TESTS=1
                    ;;
                --build)
                    RUN_BUILD_TESTS=1
                    ;;
                --containers)
                    RUN_CONTAINER_TESTS=1
                    ;;
                --install)
                    RUN_INSTALL_TESTS=1
                    ;;
                --quick)
                    QUICK_MODE=1
                    ;;
                --help|-h)
                    show_usage
                    exit 0
                    ;;
                *)
                    echo "Unknown option: $1"
                    echo "Run '$0 --help' for usage"
                    exit 1
                    ;;
            esac
            shift
        done
    fi

    # Header
    print_header "Arctis Manager - Test Suite"
    echo "Project: Linux-Arctis-Manager"
    echo "Mode: $([ "$QUICK_MODE" -eq 1 ] && echo "Quick" || echo "Full")"
    echo ""
    echo "Test suites enabled:"
    [ "$RUN_BUILD_TESTS" -eq 1 ] && echo "  ✓ Build Tests"
    [ "$RUN_CONTAINER_TESTS" -eq 1 ] && echo "  ✓ Container Tests"
    [ "$RUN_INSTALL_TESTS" -eq 1 ] && echo "  ✓ Installation Tests"
    echo ""

    # Track results
    SUITES_TOTAL=0
    SUITES_PASSED=0
    SUITES_FAILED=0

    # Run test suites
    if [ "$RUN_BUILD_TESTS" -eq 1 ]; then
        ((SUITES_TOTAL++))
        if run_build_tests; then
            ((SUITES_PASSED++))
        else
            ((SUITES_FAILED++))
        fi
    fi

    if [ "$RUN_CONTAINER_TESTS" -eq 1 ]; then
        ((SUITES_TOTAL++))
        if run_container_tests; then
            ((SUITES_PASSED++))
        else
            ((SUITES_FAILED++))
        fi
    fi

    if [ "$RUN_INSTALL_TESTS" -eq 1 ]; then
        ((SUITES_TOTAL++))
        if run_install_tests; then
            ((SUITES_PASSED++))
        else
            ((SUITES_FAILED++))
        fi
    fi

    # Final summary
    print_header "Final Summary"
    echo -e "Test suites run: ${SUITES_TOTAL}"
    echo -e "${GREEN}Passed: ${SUITES_PASSED}${NC}"
    echo -e "${RED}Failed: ${SUITES_FAILED}${NC}"
    echo ""

    if [ "$SUITES_FAILED" -eq 0 ]; then
        echo -e "${GREEN}========================================${NC}"
        echo -e "${GREEN}ALL TEST SUITES PASSED!${NC}"
        echo -e "${GREEN}========================================${NC}"
        echo ""
        echo "The Makefile is working correctly!"
        exit 0
    else
        echo -e "${RED}========================================${NC}"
        echo -e "${RED}SOME TEST SUITES FAILED${NC}"
        echo -e "${RED}========================================${NC}"
        echo ""
        echo "Check the output above for details"
        exit 1
    fi
}

# Run main
main "$@"
