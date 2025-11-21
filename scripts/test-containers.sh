#!/usr/bin/env bash
# ============================================================================
# Container-based Testing Script
# Tests Makefile build in clean containers for various distros
# Supports both Docker and Podman
# ============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_DIR"

# Detect container runtime (prefer podman, fallback to docker)
if command -v podman >/dev/null 2>&1; then
    CONTAINER_CMD="podman"
elif command -v docker >/dev/null 2>&1; then
    CONTAINER_CMD="docker"
else
    CONTAINER_CMD=""
fi

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Test tracking
DISTROS_TESTED=0
DISTROS_PASSED=0
DISTROS_FAILED=0

# ============================================================================
# Helper Functions
# ============================================================================

print_header() {
    echo -e "\n${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}\n"
}

print_distro() {
    echo -e "${CYAN}[DISTRO $DISTROS_TESTED]${NC} Testing: $1"
}

print_pass() {
    echo -e "${GREEN}✓ PASS:${NC} $1"
    ((DISTROS_PASSED++))
}

print_fail() {
    echo -e "${RED}✗ FAIL:${NC} $1"
    ((DISTROS_FAILED++))
}

# ============================================================================
# Test Functions
# ============================================================================

test_distro() {
    local distro_name=$1
    local docker_image=$2
    local package_manager=$3

    ((DISTROS_TESTED++))
    print_distro "$distro_name ($docker_image)"

    # Create test script for inside container
    local test_script=$(mktemp)
    cat > "$test_script" <<'EOF'
#!/bin/sh
set -e

echo "==> Installing build dependencies..."
if command -v apk >/dev/null 2>&1; then
    apk add --no-cache python3 py3-pip python3-dev gcc musl-dev make git findutils bash 2>&1 | tail -5
elif command -v dnf >/dev/null 2>&1; then
    dnf install -y python3 python3-pip python3-devel gcc make git findutils 2>&1 | tail -5
elif command -v apt-get >/dev/null 2>&1; then
    apt-get update >/dev/null 2>&1
    apt-get install -y python3 python3-pip python3-venv python3-dev gcc make git 2>&1 | tail -5
fi

cd /workspace

echo ""
echo "==> Testing make help..."
make help | head -5

echo ""
echo "==> Testing make clean..."
make clean

echo ""
echo "==> Testing make build..."
time make build

echo ""
echo "==> Verifying binaries..."
ls -lh dist/

echo ""
echo "==> Testing incremental build (should be fast)..."
time make build | tee /tmp/build.log

# Check that incremental build didn't rebuild
if grep -q "Building arctis-manager" /tmp/build.log; then
    echo "WARNING: Incremental build rebuilt unnecessarily"
else
    echo "✓ Incremental build skipped correctly"
fi

echo ""
echo "==> Testing make clean..."
make clean

echo ""
echo "==> Testing make distclean..."
make distclean

echo ""
echo "==> SUCCESS: All tests passed on this distro!"
EOF

    chmod +x "$test_script"

    # Run test in container
    echo ""
    # Use sh for Alpine, bash for others
    local shell_cmd="bash"
    if [[ "$docker_image" == *"alpine"* ]]; then
        shell_cmd="sh"
    fi

    echo -e "${YELLOW}Running container with $shell_cmd...${NC}"
    set +e  # Don't exit on error, we want to see the output
    $CONTAINER_CMD run --rm \
        -v "$PROJECT_DIR:/workspace:ro" \
        -v "$test_script:/test.sh:ro" \
        -w /workspace \
        --tmpfs /tmp \
        "$docker_image" \
        $shell_cmd -c "cp -r /workspace /tmp/build && cd /tmp/build && $shell_cmd /test.sh"
    local exit_code=$?
    set -e

    if [ $exit_code -eq 0 ]; then
        print_pass "$distro_name"
        rm -f "$test_script"
        return 0
    else
        echo -e "${RED}Container exited with code: $exit_code${NC}"
        print_fail "$distro_name"
        rm -f "$test_script"
        return 1
    fi
}

test_alpine() {
    test_distro "Alpine Linux (latest)" "alpine:latest" "apk"
}

test_fedora() {
    test_distro "Fedora (latest)" "fedora:latest" "dnf"
}

test_ubuntu() {
    test_distro "Ubuntu (latest)" "ubuntu:latest" "apt"
}

# ============================================================================
# Quick Single Distro Test
# ============================================================================

test_quick() {
    print_header "Quick Container Test (Alpine Linux)"
    echo "Using lightweight Alpine Linux for fast testing"
    echo ""
    test_alpine
}

# ============================================================================
# Main Test Execution
# ============================================================================

main() {
    # Check if container runtime is available
    if [ -z "$CONTAINER_CMD" ]; then
        echo -e "${RED}ERROR: No container runtime found${NC}"
        echo "Container tests require either Podman or Docker to be installed"
        exit 1
    fi

    echo "Using container runtime: $CONTAINER_CMD"

    if ! $CONTAINER_CMD ps >/dev/null 2>&1; then
        echo -e "${RED}ERROR: Cannot connect to $CONTAINER_CMD${NC}"
        if [ "$CONTAINER_CMD" = "docker" ]; then
            echo "Make sure Docker is running: systemctl start docker"
        else
            echo "Make sure Podman is working properly"
        fi
        exit 1
    fi

    print_header "Arctis Manager - Container Build Tests"
    echo "This will test the Makefile in clean containers ($CONTAINER_CMD)"
    echo ""

    # Parse arguments
    local test_all=false
    for arg in "$@"; do
        case "$arg" in
            --all|-a)
                test_all=true
                ;;
            --quick|-q)
                test_quick
                ;;
        esac
    done

    # Default: run Alpine only (fast and lightweight)
    if [ "$#" -eq 0 ]; then
        print_header "Default Test (Alpine Linux - lightweight & fast)"
        echo "Tip: Use --all to test all distros, --quick for even faster testing"
        echo ""
        test_alpine
    elif [ "$test_all" = true ]; then
        print_header "Testing Multiple Distributions"
        echo "This may take several minutes..."
        echo ""

        echo -e "${CYAN}Starting Alpine test...${NC}"
        test_alpine || echo -e "${YELLOW}Alpine test completed with errors${NC}"

        echo -e "\n${CYAN}Starting Fedora test...${NC}"
        test_fedora || echo -e "${YELLOW}Fedora test completed with errors${NC}"

        echo -e "\n${CYAN}Starting Ubuntu test...${NC}"
        test_ubuntu || echo -e "${YELLOW}Ubuntu test completed with errors${NC}"
    fi

    # Summary
    print_header "Container Test Summary"
    echo -e "Distributions tested: ${DISTROS_TESTED}"
    echo -e "${GREEN}Passed: ${DISTROS_PASSED}${NC}"
    echo -e "${RED}Failed: ${DISTROS_FAILED}${NC}"
    echo ""

    if [ "$DISTROS_FAILED" -eq 0 ]; then
        echo -e "${GREEN}========================================${NC}"
        echo -e "${GREEN}ALL CONTAINER TESTS PASSED!${NC}"
        echo -e "${GREEN}========================================${NC}"
        exit 0
    else
        echo -e "${RED}========================================${NC}"
        echo -e "${RED}SOME CONTAINER TESTS FAILED${NC}"
        echo -e "${RED}========================================${NC}"
        exit 1
    fi
}

# Show usage
if [ "$1" = "--help" ] || [ "$1" = "-h" ]; then
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  (none)         Default: Test Alpine Linux only (fast & lightweight)"
    echo "  --quick, -q    Even faster test (minimal output)"
    echo "  --all, -a      Test all distributions (Alpine, Fedora, Ubuntu)"
    echo "  --help, -h     Show this help"
    echo ""
    echo "Examples:"
    echo "  $0              # Quick Alpine test (default)"
    echo "  $0 --quick      # Fastest test"
    echo "  $0 --all        # Test all distros"
    exit 0
fi

# Run main
main "$@"
