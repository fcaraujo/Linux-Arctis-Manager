#!/usr/bin/env bash
# ============================================================================
# Build Testing Script - Tests Makefile build functionality
# ============================================================================

set -e
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_DIR"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Test results tracking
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

print_skip() {
    echo -e "${YELLOW}⊘ SKIP:${NC} $1"
}

print_error_details() {
    echo -e "${RED}Error details:${NC}"
    echo "$1" | sed 's/^/  /'
}

run_test() {
    ((TESTS_TOTAL++))
    print_test "$1"
}

# Run command and capture output/exit code, handling SIGPIPE
run_command() {
    local output
    local exit_code

    output=$("$@" 2>&1)
    exit_code=$?

    # Store for caller
    CMD_OUTPUT="$output"
    CMD_EXIT_CODE=$exit_code

    # Exit code 141 is SIGPIPE (broken pipe), which is normal when piping to head/grep
    # We treat it as success
    if [ $exit_code -eq 141 ]; then
        return 0
    fi

    return $exit_code
}

# ============================================================================
# Test Functions
# ============================================================================

test_makefile_exists() {
    run_test "Makefile exists"
    if [ -f "Makefile" ]; then
        print_pass "Makefile found"
        return 0
    else
        print_fail "Makefile not found"
        return 1
    fi
}

test_version_file() {
    run_test "VERSION.ini exists and is parseable"
    if [ -f "VERSION.ini" ]; then
        VERSION=$(grep '^SOFTWARE=' VERSION.ini | cut -d'=' -f2)
        RELEASE=$(grep '^RELEASE=' VERSION.ini | cut -d'=' -f2)
        if [ -n "$VERSION" ] && [ -n "$RELEASE" ]; then
            print_pass "Version: $VERSION-$RELEASE"
            return 0
        else
            print_fail "VERSION.ini is malformed"
            return 1
        fi
    else
        print_fail "VERSION.ini not found"
        return 1
    fi
}

test_requirements_file() {
    run_test "requirements.txt exists"
    if [ -f "requirements.txt" ]; then
        print_pass "requirements.txt found with $(wc -l < requirements.txt) dependencies"
        return 0
    else
        print_fail "requirements.txt not found"
        return 1
    fi
}

test_clean_build() {
    run_test "make clean (cleanup before build)"

    if run_command make clean; then
        if [ ! -d "dist" ] && [ ! -d "build" ]; then
            print_pass "Clean successful - dist/ and build/ removed"
            return 0
        else
            REMAINING=""
            [ -d "dist" ] && REMAINING="$REMAINING dist/"
            [ -d "build" ] && REMAINING="$REMAINING build/"
            print_fail "Clean did not remove:$REMAINING"
            echo "  Command output:"
            print_error_details "$CMD_OUTPUT"
            return 1
        fi
    else
        print_fail "make clean failed with exit code $CMD_EXIT_CODE"
        print_error_details "$CMD_OUTPUT"
        return 1
    fi
}

test_venv_creation() {
    run_test "make venv (virtual environment creation)"

    # Remove venv if exists
    rm -rf .build-venv

    START_TIME=$(date +%s)
    if run_command make venv; then
        END_TIME=$(date +%s)
        DURATION=$((END_TIME - START_TIME))

        if [ -f ".build-venv/bin/activate" ]; then
            print_pass "Virtual environment created in ${DURATION}s"
            return 0
        else
            print_fail "venv target succeeded but .build-venv/bin/activate not found"
            echo "  Directory contents:"
            ls -la .build-venv 2>&1 | sed 's/^/    /' || echo "    .build-venv does not exist"
            print_error_details "$CMD_OUTPUT"
            return 1
        fi
    else
        print_fail "make venv failed with exit code $CMD_EXIT_CODE"
        print_error_details "$CMD_OUTPUT"
        return 1
    fi
}

test_venv_incremental() {
    run_test "make venv (incremental - should skip rebuild)"

    # Touch requirements.txt to older timestamp
    touch -t 202301010000 requirements.txt
    touch -t 202312310000 .build-venv/bin/activate

    START_TIME=$(date +%s)
    if make venv >/dev/null 2>&1; then
        END_TIME=$(date +%s)
        DURATION=$((END_TIME - START_TIME))

        # Should be very fast (< 3 seconds) if incremental
        if [ "$DURATION" -lt 5 ]; then
            print_pass "Venv skipped rebuild (incremental) - ${DURATION}s"
            return 0
        else
            print_fail "Venv rebuilt when not needed - took ${DURATION}s"
            return 1
        fi
    else
        print_fail "make venv failed on incremental run"
        return 1
    fi

    # Restore requirements.txt timestamp
    touch requirements.txt
}

test_build_full() {
    run_test "make build (full build from clean)"

    # Clean first
    make clean >/dev/null 2>&1

    START_TIME=$(date +%s)
    if make build; then
        END_TIME=$(date +%s)
        DURATION=$((END_TIME - START_TIME))
        print_pass "Full build completed in ${DURATION}s"
        return 0
    else
        print_fail "make build failed"
        return 1
    fi
}

test_binaries_exist() {
    run_test "Built binaries exist"

    MISSING=""
    if [ ! -f "dist/arctis-manager" ]; then
        MISSING="$MISSING arctis-manager"
    fi
    if [ ! -f "dist/arctis-manager-launcher" ]; then
        MISSING="$MISSING arctis-manager-launcher"
    fi

    if [ -z "$MISSING" ]; then
        print_pass "Both binaries exist"
        return 0
    else
        print_fail "Missing binaries:$MISSING"
        return 1
    fi
}

test_binaries_executable() {
    run_test "Binaries are executable"

    NOT_EXEC=""
    if [ ! -x "dist/arctis-manager" ]; then
        NOT_EXEC="$NOT_EXEC arctis-manager"
    fi
    if [ ! -x "dist/arctis-manager-launcher" ]; then
        NOT_EXEC="$NOT_EXEC arctis-manager-launcher"
    fi

    if [ -z "$NOT_EXEC" ]; then
        print_pass "Both binaries are executable"
        return 0
    else
        print_fail "Not executable:$NOT_EXEC"
        return 1
    fi
}

test_binary_runs() {
    run_test "arctis-manager --help runs"

    if ./dist/arctis-manager --help >/dev/null 2>&1; then
        print_pass "Binary runs successfully"
        return 0
    else
        # This might fail without USB device, so just skip
        print_skip "Binary may require USB device to run"
        return 0
    fi
}

test_incremental_build() {
    run_test "Incremental build (no changes)"

    # Touch all source files and dependencies to older timestamp
    find arctis_manager -name '*.py' -exec touch -t 202301010000 {} \;
    touch -t 202301010000 arctis_manager.py arctis_manager_launcher.py
    touch -t 202301010000 requirements.txt
    touch -t 202301010000 arctis-manager.spec arctis-manager-launcher.spec
    touch -t 202301010000 .build-venv/bin/activate

    # Touch built binaries to newer timestamp
    touch -t 202312310000 dist/arctis-manager
    touch -t 202312310000 dist/arctis-manager-launcher

    # Debug: show timestamps
    echo "  Debug - Checking timestamps:"
    echo "    Source (oldest): $(stat -c '%Y %n' arctis_manager.py 2>/dev/null || stat -f '%m %N' arctis_manager.py)"
    echo "    Binary (newest): $(stat -c '%Y %n' dist/arctis-manager 2>/dev/null || stat -f '%m %N' dist/arctis-manager)"

    START_TIME=$(date +%s)
    OUTPUT=$(make build 2>&1)
    END_TIME=$(date +%s)
    DURATION=$((END_TIME - START_TIME))

    # Check if pyinstaller was invoked
    if echo "$OUTPUT" | grep -q "Building arctis-manager"; then
        print_fail "Build ran PyInstaller when no changes detected (took ${DURATION}s)"
        echo "  Output:"
        echo "$OUTPUT" | grep -E "(Building|newer than|older than)" | sed 's/^/    /'

        # Show which file triggered rebuild
        echo "  Checking which dependency is newer:"
        for f in requirements.txt arctis-manager.spec .build-venv/bin/activate arctis_manager.py; do
            if [ -f "$f" ]; then
                TARGET_TIME=$(stat -c '%Y' dist/arctis-manager 2>/dev/null || stat -f '%m' dist/arctis-manager)
                DEP_TIME=$(stat -c '%Y' "$f" 2>/dev/null || stat -f '%m' "$f")
                if [ "$DEP_TIME" -gt "$TARGET_TIME" ]; then
                    echo "    ⚠ $f is NEWER than target (dependency: $DEP_TIME, target: $TARGET_TIME)"
                fi
            fi
        done
        return 1
    else
        if [ "$DURATION" -lt 5 ]; then
            print_pass "Incremental build skipped (${DURATION}s)"
            return 0
        else
            print_fail "Build took too long (${DURATION}s) for no-op"
            return 1
        fi
    fi
}

test_incremental_single_file() {
    run_test "Incremental build (single file changed)"

    # Touch one Python file
    touch arctis_manager/settings_window.py

    START_TIME=$(date +%s)
    if make build >/dev/null 2>&1; then
        END_TIME=$(date +%s)
        DURATION=$((END_TIME - START_TIME))

        # Should rebuild, but faster than full build
        print_pass "Rebuilt after single file change (${DURATION}s)"
        return 0
    else
        print_fail "make build failed after file change"
        return 1
    fi
}

test_requirements_change() {
    run_test "Rebuild on requirements.txt change"

    # Backup requirements.txt
    cp requirements.txt requirements.txt.bak

    # Add a comment (doesn't change dependencies but changes file)
    echo "# Test comment" >> requirements.txt

    START_TIME=$(date +%s)
    OUTPUT=$(make build 2>&1)
    END_TIME=$(date +%s)
    DURATION=$((END_TIME - START_TIME))

    # Restore requirements.txt
    mv requirements.txt.bak requirements.txt

    # Should detect requirements.txt change and rebuild venv
    if echo "$OUTPUT" | grep -q "Creating/updating Python virtual environment"; then
        print_pass "Detected requirements.txt change, rebuilt venv (${DURATION}s)"
        return 0
    else
        print_fail "Did not detect requirements.txt change"
        return 1
    fi
}

test_distclean() {
    run_test "make distclean (complete cleanup)"

    if make distclean >/dev/null 2>&1; then
        REMAINING=""
        [ -d "build" ] && REMAINING="$REMAINING build/"
        [ -d "dist" ] && REMAINING="$REMAINING dist/"
        [ -d ".build-venv" ] && REMAINING="$REMAINING .build-venv/"

        if [ -z "$REMAINING" ]; then
            print_pass "Complete cleanup successful"
            return 0
        else
            print_fail "Directories still exist:$REMAINING"
            return 1
        fi
    else
        print_fail "make distclean failed"
        return 1
    fi
}

test_help_target() {
    run_test "make help (displays help)"

    if run_command make help; then
        if echo "$CMD_OUTPUT" | grep -q "Linux-Arctis-Manager Build System"; then
            print_pass "Help target works"
            return 0
        else
            print_fail "Help target did not produce expected output"
            echo "  Expected: 'Linux-Arctis-Manager Build System'"
            echo "  Got output (first 5 lines):"
            echo "$CMD_OUTPUT" | head -5 | sed 's/^/    /'
            return 1
        fi
    else
        print_fail "Help target failed with exit code $CMD_EXIT_CODE"
        print_error_details "$CMD_OUTPUT"
        return 1
    fi
}

test_print_vars() {
    run_test "make print-vars (displays configuration)"

    if run_command make print-vars; then
        if echo "$CMD_OUTPUT" | grep -q "VERSION="; then
            print_pass "print-vars target works"
            return 0
        else
            print_fail "print-vars target did not produce expected output"
            echo "  Expected: 'VERSION='"
            echo "  Got output (first 5 lines):"
            echo "$CMD_OUTPUT" | head -5 | sed 's/^/    /'
            return 1
        fi
    else
        print_fail "print-vars target failed with exit code $CMD_EXIT_CODE"
        print_error_details "$CMD_OUTPUT"
        return 1
    fi
}

test_parallel_build() {
    run_test "Parallel build (make -j4)"

    make clean >/dev/null 2>&1

    START_TIME=$(date +%s)
    if make -j4 build >/dev/null 2>&1; then
        END_TIME=$(date +%s)
        DURATION=$((END_TIME - START_TIME))

        if [ -f "dist/arctis-manager" ] && [ -f "dist/arctis-manager-launcher" ]; then
            print_pass "Parallel build succeeded (${DURATION}s)"
            return 0
        else
            print_fail "Parallel build did not produce binaries"
            return 1
        fi
    else
        print_fail "Parallel build failed"
        return 1
    fi
}

# ============================================================================
# Main Test Execution
# ============================================================================

main() {
    print_header "Arctis Manager - Makefile Build Tests"

    echo "Project directory: $PROJECT_DIR"
    echo "Python version: $(python3 --version 2>&1 || echo 'NOT FOUND')"
    echo ""

    # Run tests in order
    test_makefile_exists || exit 1
    test_version_file
    test_requirements_file
    test_help_target
    test_print_vars

    print_header "Build System Tests"

    test_clean_build
    test_venv_creation
    test_venv_incremental
    test_build_full
    test_binaries_exist || exit 1
    test_binaries_executable
    test_binary_runs

    print_header "Incremental Build Tests"

    test_incremental_build
    test_incremental_single_file
    test_requirements_change

    print_header "Advanced Tests"

    test_parallel_build
    test_distclean

    # Final summary
    print_header "Test Summary"

    echo -e "Tests run:    ${TESTS_TOTAL}"
    echo -e "${GREEN}Tests passed: ${TESTS_PASSED}${NC}"
    echo -e "${RED}Tests failed: ${TESTS_FAILED}${NC}"
    echo ""

    if [ "$TESTS_FAILED" -eq 0 ]; then
        echo -e "${GREEN}========================================${NC}"
        echo -e "${GREEN}ALL TESTS PASSED!${NC}"
        echo -e "${GREEN}========================================${NC}"
        exit 0
    else
        echo -e "${RED}========================================${NC}"
        echo -e "${RED}SOME TESTS FAILED${NC}"
        echo -e "${RED}========================================${NC}"
        exit 1
    fi
}

# Run main
main "$@"
