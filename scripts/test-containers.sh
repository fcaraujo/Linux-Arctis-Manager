#!/usr/bin/env bash
# ============================================================================
# Container-based Testing Script
# Tests complete installation workflow using multi-stage Dockerfile
# ============================================================================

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

# Detect container runtime
if command -v podman >/dev/null 2>&1; then
    CONTAINER_CMD="podman"
elif command -v docker >/dev/null 2>&1; then
    CONTAINER_CMD="docker"
else
    echo -e "${RED}ERROR: No container runtime found${NC}"
    echo "Install either Podman or Docker to run container tests"
    exit 1
fi

# ============================================================================
# Helper Functions
# ============================================================================

print_header() {
    echo -e "\n${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}\n"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_info() {
    echo -e "${CYAN}→ $1${NC}"
}

# ============================================================================
# Test Functions
# ============================================================================

test_distro() {
    local distro_name=$1
    local base_image=$2
    local tag_name=$3

    print_header "Testing: $distro_name"
    print_info "Base image: $base_image"
    print_info "Container runtime: $CONTAINER_CMD"
    echo ""

    # Build and test all stages
    print_info "Building and testing all stages..."
    if $CONTAINER_CMD build \
        --file Dockerfile.test \
        --build-arg "BASE_IMAGE=$base_image" \
        --target success \
        --tag "arctis-test:$tag_name" \
        . ; then

        print_success "$distro_name: All tests passed!"
        return 0
    else
        print_error "$distro_name: Tests failed"
        return 1
    fi
}

# ============================================================================
# Main
# ============================================================================

main() {
    print_header "Arctis Manager - Container Installation Tests"
    echo "Using container runtime: $CONTAINER_CMD"
    echo "Testing complete workflow: build → install → verify"
    echo ""

    # Check if Dockerfile exists
    if [ ! -f "Dockerfile.test" ]; then
        print_error "Dockerfile.test not found"
        exit 1
    fi

    # Parse arguments
    local distro="${1:-fedora}"

    case "$distro" in
        fedora|f)
            test_distro "Fedora (latest)" "fedora:latest" "fedora"
            ;;
        ubuntu|u)
            test_distro "Ubuntu (latest)" "ubuntu:latest" "ubuntu"
            ;;
        alpine|a)
            test_distro "Alpine (latest)" "alpine:latest" "alpine"
            ;;
        all)
            print_header "Testing All Distributions"
            local failed=0

            test_distro "Fedora (latest)" "fedora:latest" "fedora" || ((failed++))
            echo ""

            test_distro "Ubuntu (latest)" "ubuntu:latest" "ubuntu" || ((failed++))
            echo ""

            test_distro "Alpine (latest)" "alpine:latest" "alpine" || ((failed++))

            echo ""
            if [ $failed -eq 0 ]; then
                print_success "All distributions passed!"
                exit 0
            else
                print_error "$failed distribution(s) failed"
                exit 1
            fi
            ;;
        *)
            echo "Usage: $0 [DISTRO]"
            echo ""
            echo "DISTRO options:"
            echo "  fedora, f     Test on Fedora (default)"
            echo "  ubuntu, u     Test on Ubuntu"
            echo "  alpine, a     Test on Alpine"
            echo "  all           Test all distributions"
            echo ""
            echo "Examples:"
            echo "  $0              # Test on Fedora (default)"
            echo "  $0 ubuntu       # Test on Ubuntu"
            echo "  $0 all          # Test all distros"
            exit 1
            ;;
    esac
}

main "$@"
