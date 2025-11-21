# -*- mode: python ; coding: utf-8 -*-
from pathlib import Path
import sys
import os

from PyInstaller.utils.hooks import collect_submodules

sys.path.append('.')

hiddenimports = ['PyQt6', 'PyQt6.sip']
hiddenimports += collect_submodules('arctis_manager.devices')

# Get Python executable from virtual environment
# When running from Makefile, we're already in the venv context
python_exe = sys.executable
python_path = Path(python_exe)

# Determine site-packages location
# For venv: .build-venv/lib/pythonX.Y/site-packages
site_packages = python_path.parent.parent / 'lib'

# Find the actual python version directory (e.g., python3.14)
python_dirs = list(site_packages.glob('python3.*'))
if python_dirs:
    site_packages = python_dirs[0] / 'site-packages'
else:
    # Fallback: try to determine from sys.version_info
    major, minor = sys.version_info[:2]
    site_packages = site_packages / f'python{major}.{minor}' / 'site-packages'

pyqt6_path = site_packages / 'PyQt6' / 'Qt6'

print(f'Python executable: {python_exe}')
print(f'Site-packages: {site_packages}')
print(f'PyQt6 path: {pyqt6_path}')

# Check if PyQt6 platforms plugin exists
platforms_path = pyqt6_path / 'plugins' / 'platforms'
if not platforms_path.exists():
    print(f'WARNING: PyQt6 platforms plugin not found at {platforms_path}')
    print('Build may fail or GUI may not work properly')

# Build datas list
datas = [
    ('arctis_manager/images/steelseries_logo.svg', 'arctis_manager/images/'),
    ('arctis_manager/lang/*.json', 'arctis_manager/lang/'),
]

# Only add platforms if it exists
if platforms_path.exists():
    datas.append((str(platforms_path), 'PyQt6/Qt6/plugins/platforms/'))

a = Analysis(
    ['arctis_manager.py'],
    pathex=['.'],
    binaries=[],
    datas=datas,
    hiddenimports=hiddenimports,
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=[],
    noarchive=False,
    optimize=0,
)
pyz = PYZ(a.pure)

exe = EXE(
    pyz,
    a.scripts,
    a.binaries,
    a.datas,
    [],
    name='arctis-manager',
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=True,
    upx_exclude=[],
    runtime_tmpdir=None,
    console=True,
    disable_windowed_traceback=False,
    argv_emulation=False,
    target_arch=None,
    codesign_identity=None,
    entitlements_file=None,
)
