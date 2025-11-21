#!/usr/bin/env bash
# ============================================================================
# Quick Incremental Build Test
# ============================================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_DIR"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Incremental Build Diagnostic${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

# Step 1: Clean build
echo -e "${YELLOW}Step 1: Building from scratch${NC}"
make clean >/dev/null 2>&1
time make build
echo ""

# Step 2: Show timestamps before
echo -e "${YELLOW}Step 2: Timestamps after build${NC}"
echo "Binary:"
ls -l dist/arctis-manager | awk '{print $6, $7, $8, $9}'
stat -c '%Y %n' dist/arctis-manager 2>/dev/null || stat -f '%m %N' dist/arctis-manager
echo ""

echo "Key dependencies:"
for f in arctis_manager.py arctis-manager.spec requirements.txt .build-venv/bin/activate; do
    if [ -f "$f" ]; then
        echo -n "  $f: "
        stat -c '%Y' "$f" 2>/dev/null || stat -f '%m' "$f"
    fi
done
echo ""

# Step 3: Touch dependencies to older timestamp
echo -e "${YELLOW}Step 3: Setting all dependencies to Jan 1, 2023${NC}"
find arctis_manager -name '*.py' -exec touch -t 202301010000 {} \;
touch -t 202301010000 arctis_manager.py arctis_manager_launcher.py
touch -t 202301010000 requirements.txt
touch -t 202301010000 arctis-manager.spec arctis-manager-launcher.spec
touch -t 202301010000 .build-venv/bin/activate
echo "Dependencies touched to old timestamp"
echo ""

# Step 4: Touch binary to newer timestamp
echo -e "${YELLOW}Step 4: Setting binary to Dec 31, 2023${NC}"
touch -t 202312310000 dist/arctis-manager
touch -t 202312310000 dist/arctis-manager-launcher
echo "Binary touched to new timestamp"
echo ""

# Step 5: Verify timestamps
echo -e "${YELLOW}Step 5: Verifying timestamp order${NC}"
BINARY_TIME=$(stat -c '%Y' dist/arctis-manager 2>/dev/null || stat -f '%m' dist/arctis-manager)
echo "Binary timestamp: $BINARY_TIME ($(date -d "@$BINARY_TIME" 2>/dev/null || date -r "$BINARY_TIME"))"
echo ""

ALL_OLDER=1
echo "Checking dependencies:"
for f in arctis_manager.py arctis-manager.spec requirements.txt .build-venv/bin/activate; do
    if [ -f "$f" ]; then
        DEP_TIME=$(stat -c '%Y' "$f" 2>/dev/null || stat -f '%m' "$f")
        DEP_DATE=$(date -d "@$DEP_TIME" 2>/dev/null || date -r "$DEP_TIME")
        echo -n "  $f: $DEP_TIME ($DEP_DATE) "
        if [ "$DEP_TIME" -lt "$BINARY_TIME" ]; then
            echo -e "${GREEN}✓ older than binary${NC}"
        else
            echo -e "${RED}✗ NEWER than binary!${NC}"
            ALL_OLDER=0
        fi
    fi
done
echo ""

if [ "$ALL_OLDER" -eq 1 ]; then
    echo -e "${GREEN}✓ All dependencies are older than binary${NC}"
    echo "Make should skip rebuild"
else
    echo -e "${RED}✗ Some dependencies are newer than binary${NC}"
    echo "Make will rebuild"
fi
echo ""

# Step 6: Run make in debug mode
echo -e "${YELLOW}Step 6: Running 'make build' (should skip)${NC}"
echo "Command: make build"
echo "---"
START_TIME=$(date +%s)
OUTPUT=$(make build 2>&1)
END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))
echo "$OUTPUT"
echo "---"
echo "Duration: ${DURATION}s"
echo ""

# Step 7: Check result
echo -e "${YELLOW}Step 7: Result${NC}"
if echo "$OUTPUT" | grep -q "Building arctis-manager"; then
    echo -e "${RED}✗ FAIL: PyInstaller was invoked (should have been skipped)${NC}"
    echo ""
    echo "Debugging: checking timestamps AFTER make:"
    BINARY_TIME_AFTER=$(stat -c '%Y' dist/arctis-manager 2>/dev/null || stat -f '%m' dist/arctis-manager)
    echo "Binary timestamp after: $BINARY_TIME_AFTER"
    if [ "$BINARY_TIME_AFTER" -ne "$BINARY_TIME" ]; then
        echo "  ⚠ Binary was rebuilt (timestamp changed)"
    fi
else
    if [ "$DURATION" -lt 5 ]; then
        echo -e "${GREEN}✓ PASS: Build was skipped (${DURATION}s)${NC}"
        echo "Incremental builds are working correctly!"
    else
        echo -e "${YELLOW}⚠ WARNING: Build took ${DURATION}s (expected < 5s)${NC}"
        echo "Build was skipped but took longer than expected"
    fi
fi

echo ""
echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Diagnostic Complete${NC}"
echo -e "${BLUE}========================================${NC}"
