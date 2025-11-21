# Quick Reference - GNU Make Build System

One-page cheat sheet for daily use.

---

## 🚀 Most Common Commands

```bash
# Development workflow
make                    # Build (incremental, ~0.5s if nothing changed)
make dev                # Build + install to ~/.local (for testing)

# Clean builds
make clean              # Remove build artifacts (keep venv)
make distclean          # Remove everything (fresh start)
make build              # Rebuild everything

# Installation
make install            # Auto-detect distro and install
make uninstall          # Remove installation

# Testing
make test               # Quick validation
./scripts/test-build.sh # Full test suite (18 tests)

# Help
make help               # Show all available targets
```

---

## ⚡ Performance Tips

### Speed up builds
```bash
make -j4                # Use 4 CPU cores (1.8x faster)
make -j$(nproc)         # Use all cores
```

### Skip unnecessary rebuilds
- Don't touch files unnecessarily
- Don't edit `requirements.txt` unless adding deps
- Use `make clean` only when needed (venv is expensive)

---

## 🔧 Troubleshooting

### Build fails
```bash
make distclean          # Nuclear option: remove everything
make build              # Try again from scratch
```

### Check configuration
```bash
make print-vars         # Show all Makefile variables
make check-version      # Check version consistency
```

### Venv problems
```bash
rm -rf .build-venv      # Remove venv
make venv               # Recreate it
```

### See what Make is thinking
```bash
make -d build 2>&1 | less   # Debug mode (verbose)
```

---

## 📦 Installation Modes

### Auto (recommended)
```bash
make install            # Detects Bazzite/Atomic → ~/.local
                        # Traditional distros → /usr/local
```

### Force user-local (Bazzite/Atomic)
```bash
make install-user       # Always installs to ~/.local
```

### Force system-wide
```bash
make install-system     # Installs to /usr/local
make PREFIX=/opt/arctis install-system  # Custom prefix
```

### Uninstall
```bash
make uninstall          # Auto-detects and removes
```

---

## 🧪 Testing

### Quick check
```bash
make test-quick         # Just verify binaries exist (~2s)
```

### Full local tests
```bash
./scripts/test-build.sh # 18 tests, ~5-10 minutes
```

### Container tests (requires Docker)
```bash
./scripts/test-containers.sh --quick    # Fedora 41 only (~5 min)
./scripts/test-containers.sh            # All distros (~30 min)
```

### Installation tests (WARNING: actually installs/uninstalls)
```bash
./scripts/test-install.sh   # Tests real installation (~5 min)
```

### All tests
```bash
./scripts/test-all.sh --all     # Everything (~45 min)
./scripts/test-all.sh --build   # Just build tests
```

---

## 🎯 Development Workflow

### Typical daily cycle
```bash
# 1. Make changes
vim arctis_manager/settings_window.py

# 2. Rebuild (incremental)
make                            # ~30 seconds

# 3. Test binary
./dist/arctis-manager --help

# 4. Install for testing
make dev                        # ~2 seconds

# 5. Test installed version
systemctl --user status arctis-manager.service
```

### When adding dependencies
```bash
# 1. Add to requirements.txt
echo "requests==2.31.0" >> requirements.txt

# 2. Rebuild (will recreate venv)
make                            # ~2 minutes

# 3. Verify
make print-vars | grep VERSION
```

### Before committing
```bash
make distclean          # Clean everything
make build              # Full build from scratch
make test               # Validate
git add .
git commit
```

---

## 🐛 Common Issues

### "pyinstaller: command not found"
```bash
make distclean
make venv               # Recreate venv with pyinstaller
```

### "Permission denied" on ~/.local
```bash
sudo chown -R $USER:$USER ~/.local
make install-user
```

### Binary exists but won't run
```bash
chmod +x dist/arctis-manager
./dist/arctis-manager
```

### "make: Nothing to be done for 'build'"
This is correct! It means binaries are up to date.
To force rebuild:
```bash
make clean build
# or
touch arctis_manager.py && make
```

---

## 📊 What Gets Built

```
dist/
├── arctis-manager          # Main daemon/GUI
└── arctis-manager-launcher # Desktop launcher
```

These are **standalone executables** (PyInstaller bundles):
- Include all Python dependencies
- Include PyQt6 platform plugins
- Can run without system Python packages

---

## 🔍 Inspecting Build

### See what will be rebuilt
```bash
make -n build           # Dry run (shows commands without executing)
```

### See dependency tree
```bash
make -p | grep -A 5 "dist/arctis-manager"
```

### Check timestamps
```bash
stat dist/arctis-manager
stat arctis_manager.py
```

---

## 💾 Disk Space

### Build artifacts
- `.build-venv/`: ~200 MB (Python + dependencies)
- `build/`: ~50 MB (PyInstaller cache)
- `dist/`: ~100 MB (final binaries)

### Cleaning
```bash
make clean              # Removes build/ and dist/ (~150 MB freed)
make distclean          # Also removes .build-venv (~350 MB freed)
```

---

## 🚦 Exit Codes

```bash
make build
echo $?                 # 0 = success, non-zero = failure
```

Use in scripts:
```bash
if make build; then
    echo "Build successful"
else
    echo "Build failed"
    exit 1
fi
```

---

## 🎓 Advanced Usage

### Build for packaging (RPM/DEB)
```bash
make packages           # Builds both RPM and DEB
make rpm                # Just RPM
make deb                # Just DEB
```

### Staging directory (for package building)
```bash
make DESTDIR=/tmp/staging PREFIX=/usr install-system
# Installs to /tmp/staging/usr/bin/arctis-manager
```

### Custom Python version
```bash
make PYTHON=python3.11 build
```

### Verbose build
```bash
make V=1 build          # Show all commands (not implemented yet)
# Workaround:
make build 2>&1 | tee build.log
```

---

## 📖 Documentation

| File | When to read |
|------|--------------|
| `make help` | Quick reference of targets |
| `QUICK_REFERENCE.md` | This file - daily use |
| `MAKEFILE_GUIDE.md` | Deep technical details |
| `IMPLEMENTATION_SUMMARY.md` | Project overview |
| `scripts/README.md` | Testing infrastructure |
| `README.md` | General project info |

---

## ⏱️ Time Estimates

| Task | Time |
|------|------|
| `make` (no changes) | 0.5s |
| `make` (1 file changed) | 30s |
| `make` (requirements.txt changed) | 2m |
| `make distclean && make build` | 3m |
| `make -j4 build` (from clean) | 1m45s |
| `make dev` (already built) | 2s |
| `./scripts/test-build.sh` | 5-10m |
| `./scripts/test-containers.sh` | 5-30m |

---

## 🎯 Goals

- ⚡ Fast incremental builds (0.5s vs 3min)
- 🧹 Clean separation (build vs install)
- 🔧 Easy development workflow
- ✅ Comprehensive testing
- 📖 Clear documentation

**All achieved!** ✅

---

Quick link: Run `make help` for target list
