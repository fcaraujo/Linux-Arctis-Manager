#!/usr/bin/env bash
# ============================================================================
# Debug Test Script - Quick diagnostic for troubleshooting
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
echo -e "${BLUE}Diagnostic Test for Makefile${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

echo "Current directory: $(pwd)"
echo "Script directory: $SCRIPT_DIR"
echo "Project directory: $PROJECT_DIR"
echo ""

echo -e "${YELLOW}Test 1: Makefile exists${NC}"
if [ -f "Makefile" ]; then
    echo -e "${GREEN}✓ Makefile found${NC}"
else
    echo -e "${RED}✗ Makefile NOT found${NC}"
    exit 1
fi
echo ""

echo -e "${YELLOW}Test 2: make command available${NC}"
if command -v make >/dev/null 2>&1; then
    echo -e "${GREEN}✓ make command found: $(command -v make)${NC}"
    echo "  Version: $(make --version | head -1)"
else
    echo -e "${RED}✗ make command NOT found${NC}"
    exit 1
fi
echo ""

echo -e "${YELLOW}Test 3: make help (raw execution)${NC}"
echo "Running: make help"
echo "---"
make help 2>&1
EXIT_CODE=$?
echo "---"
echo "Exit code: $EXIT_CODE"
if [ $EXIT_CODE -eq 0 ] || [ $EXIT_CODE -eq 141 ]; then
    echo -e "${GREEN}✓ make help executed (exit code $EXIT_CODE is OK)${NC}"
else
    echo -e "${RED}✗ make help failed with exit code $EXIT_CODE${NC}"
fi
echo ""

echo -e "${YELLOW}Test 4: make help (captured output)${NC}"
OUTPUT=$(make help 2>&1)
EXIT_CODE=$?
echo "Exit code: $EXIT_CODE"
echo "Output length: ${#OUTPUT} characters"
echo "First 300 characters:"
echo "$OUTPUT" | head -10
echo ""

echo -e "${YELLOW}Test 5: Checking for expected string${NC}"
if echo "$OUTPUT" | grep -q "Linux-Arctis-Manager Build System"; then
    echo -e "${GREEN}✓ Found 'Linux-Arctis-Manager Build System' in output${NC}"
else
    echo -e "${RED}✗ String NOT found${NC}"
    echo "Full output:"
    echo "$OUTPUT"
fi
echo ""

echo -e "${YELLOW}Test 6: make help piped to grep${NC}"
if make help 2>&1 | grep -q "Linux-Arctis-Manager Build System"; then
    echo -e "${GREEN}✓ Pipe to grep worked${NC}"
else
    EXIT_CODE=$?
    echo -e "${RED}✗ Pipe to grep failed (exit code: $EXIT_CODE)${NC}"
fi
echo ""

echo -e "${YELLOW}Test 7: make print-vars${NC}"
OUTPUT=$(make print-vars 2>&1)
EXIT_CODE=$?
echo "Exit code: $EXIT_CODE"
if echo "$OUTPUT" | grep -q "VERSION="; then
    echo -e "${GREEN}✓ Found 'VERSION=' in output${NC}"
    echo "$OUTPUT" | grep "VERSION="
else
    echo -e "${RED}✗ String NOT found${NC}"
    echo "Output:"
    echo "$OUTPUT"
fi
echo ""

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Diagnostic Complete${NC}"
echo -e "${BLUE}========================================${NC}"
