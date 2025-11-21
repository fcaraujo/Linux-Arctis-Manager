# Test Scripts for Arctis Manager Makefile

This directory contains automated test scripts to validate the Makefile build and installation system.

## 📋 Available Scripts

### 🔧 `test-build.sh` - Build System Tests
Tests the Makefile functionality locally on your development machine.

**What it tests:**
- Makefile syntax and targets
- Virtual environment creation and caching
- Full build from scratch
- Incremental build detection
- Build after single file change
- Build after requirements.txt change
- Parallel builds (`make -j4`)
- Clean and distclean targets

**Usage:**
```bash
./scripts/test-build.sh
```

**Requirements:** Python 3, make, gcc, python3-venv

**Time:** ~5-10 minutes (includes multiple builds)

---

### 🐳 `test-containers.sh` - Multi-Distro Container Tests
Tests the **complete installation workflow** in clean containers using multi-stage Docker builds.

**What it tests:**
- ✅ Build stage: `make build` (pyinstaller packaging)
- ✅ System installation: `make install-system` with DESTDIR (package building simulation)
- ✅ User installation: `make install-user` to ~/.local (Bazzite/Atomic workflow)
- ✅ Binary execution and verification
- ✅ File permissions
- ✅ systemd service file validity
- ✅ Complete end-to-end workflow on Fedora, Ubuntu, and Alpine

**Usage:**
```bash
# Test on Fedora (default)
./scripts/test-containers.sh

# Test on specific distro
./scripts/test-containers.sh ubuntu
./scripts/test-containers.sh alpine

# Test all distributions
./scripts/test-containers.sh all
```

**Requirements:** Docker or Podman

**Time:**
- Single distro: ~3-5 minutes
- All distros: ~10-15 minutes

---

### 📦 `test-install.sh` - Installation Tests
Tests the actual installation process on the current system.

**⚠️ WARNING:** This script will:
- Build Arctis Manager
- Install to `~/.local`
- Enable systemd service
- Install udev rules (requires sudo)
- Test the installation
- Uninstall everything
- Reinstall
- Uninstall again (cleanup)

**What it tests:**
- User-local installation (`make install-user`)
- File installation to correct locations
- systemd service enablement
- Binary execution
- udev rules installation
- Desktop integration
- Uninstallation
- Reinstallation

**Usage:**
```bash
# Run on target system (Bazzite, Fedora, Ubuntu, etc.)
./scripts/test-install.sh
```

**Requirements:** make, python3, python3-venv, python3-devel, gcc, sudo

**Time:** ~5-8 minutes

---

### 🎯 `test-all.sh` - Master Test Runner
Runs all test suites with a single command.

**Usage:**
```bash
# Default: build tests only
./scripts/test-all.sh

# Run all test suites
./scripts/test-all.sh --all

# Run specific suites
./scripts/test-all.sh --build
./scripts/test-all.sh --containers
./scripts/test-all.sh --install

# Quick mode (faster, less thorough)
./scripts/test-all.sh --quick --all
```

**Time:** Depends on options (5 minutes to 45 minutes)

---

## Testing Workflow

### For Developers (Local Development)

1. **After making code changes:**
   ```bash
   ./scripts/test-build.sh
   ```
   This validates incremental builds work correctly.

2. **Before committing:**
   ```bash
   ./scripts/test-all.sh --build
   ```
   Quick sanity check.

3. **Before creating a PR:**
   ```bash
   ./scripts/test-containers.sh
   ```
   Validates installation workflow on Fedora.

---

### For Testing on Target Systems

If you want to test installation on a **real system** (Bazzite, Fedora, etc.):

1. **Copy project to target system:**
   ```bash
   # On development machine
   rsync -av --exclude='.build-venv' --exclude='dist' --exclude='build' \
         /path/to/bazzite/ user@target-system:~/arctis-test/
   ```

2. **SSH into target system:**
   ```bash
   ssh user@target-system
   cd ~/arctis-test
   ```

3. **Run installation tests:**
   ```bash
   ./scripts/test-install.sh
   ```

4. **Or manually test:**
   ```bash
   make build
   make install-user
   systemctl --user status arctis-manager
   make uninstall
   ```

---

### For CI/CD Integration

You can integrate these scripts into GitHub Actions, GitLab CI, etc.

**Example GitHub Actions:**
```yaml
name: Build and Installation Tests
on: [push, pull_request]
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - name: Run build tests
        run: ./scripts/test-build.sh

  container-tests:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      - name: Test installation workflow (Fedora)
        run: ./scripts/test-containers.sh fedora
      - name: Test installation workflow (Ubuntu)
        run: ./scripts/test-containers.sh ubuntu
```

---

## Test Output

All test scripts provide:
- ✓ Green checkmarks for passing tests
- ✗ Red X marks for failing tests
- ⊘ Yellow skip marks for skipped tests
- Detailed failure messages
- Summary at the end

**Example output:**
```
========================================
Test Summary
========================================
Tests run:    18
Tests passed: 17
Tests failed: 1

✗ FAIL: Incremental build rebuilt unnecessarily
```

---

## Troubleshooting

### Build tests fail on venv creation
**Symptom:** `ERROR: python3-venv not available`

**Fix:**
```bash
# Fedora/RHEL
sudo dnf install python3-devel gcc

# Ubuntu/Debian
sudo apt install python3-dev python3-venv gcc

# Bazzite/Atomic
sudo rpm-ostree install python3-devel gcc
systemctl reboot
```

---

### Container tests fail with runtime errors
**Symptom:** `Cannot connect to Docker daemon` or `No container runtime found`

**Fix:**
```bash
# For Docker
sudo systemctl start docker
sudo usermod -aG docker $USER  # logout/login required

# For Podman (recommended)
# Usually works without additional setup
podman version
```

---

### Installation tests fail on Bazzite
**Symptom:** Permission errors in `~/.local`

**Fix:** The script should auto-fix this, but if not:
```bash
sudo chown -R $USER:$USER ~/.local
```

---

## Adding New Tests

To add new tests to `test-build.sh`:

```bash
test_new_feature() {
    run_test "Description of test"

    if [[ condition ]]; then
        print_pass "Success message"
        return 0
    else
        print_fail "Failure message"
        return 1
    fi
}

# Add to main() function
main() {
    # ... existing tests ...
    test_new_feature
}
```

---

## Test Coverage

Current test coverage:

- ✅ Makefile syntax and targets
- ✅ Virtual environment creation
- ✅ Incremental build detection
- ✅ Full builds from scratch
- ✅ Parallel builds
- ✅ Clean/distclean targets
- ✅ Multi-distro compatibility (Fedora, Ubuntu, Alpine)
- ✅ User-local installation (~/.local)
- ✅ System-wide installation with DESTDIR/PREFIX
- ✅ Atomic distro detection
- ✅ systemd service integration
- ✅ udev rules installation
- ✅ Desktop integration
- ✅ Uninstallation
- ✅ Container-based installation testing (multi-stage builds)
- ✅ Binary execution verification
- ✅ File permissions validation
- ⬜ RPM package building (TODO)
- ⬜ DEB package building (TODO)
- ⬜ Version consistency checks (TODO)

---

## Performance Benchmarks

Typical test execution times on modern hardware:

| Test Suite | First Run | Cached Run |
|------------|-----------|------------|
| Build Tests | ~8 min | ~3 min |
| Container Tests (single) | ~5 min | ~2 min |
| Container Tests (all) | ~15 min | ~8 min |
| Install Tests | ~6 min | ~4 min |

*Cached runs benefit from container image layers and venv caching*

---

## Questions?

If tests fail unexpectedly:
1. Check test output for specific error messages
2. Run individual test suites to isolate the issue
3. Check system logs: `journalctl --user -u arctis-manager.service`
4. Verify all dependencies are installed
5. Report issues at: https://github.com/your-repo/issues
