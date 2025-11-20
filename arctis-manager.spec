# -*- mode: python ; coding: utf-8 -*-
from pathlib import Path
import sys
import subprocess
import os

from PyInstaller.utils.hooks import collect_submodules

sys.path.append('.')

hiddenimports = ['PyQt6', 'PyQt6.sip']
hiddenimports += collect_submodules('arctis_manager.devices')

python_ver_p = subprocess.run('python --version', shell=True, check=True, stdout=subprocess.PIPE)
python_ver = '.'.join(python_ver_p.stdout.decode('utf-8').replace('Python ', '').split('.')[0:2])
which_python_p = subprocess.run('which python', shell=True, check=True, stdout=subprocess.PIPE)
pyqt6_path = Path(which_python_p.stdout.decode('utf-8')).parent.parent.joinpath('lib64', f'python{python_ver}', 'site-packages', 'PyQt6', 'Qt6')

print(str(pyqt6_path))

# Icon variant selection (can be overridden with ICON_VARIANT environment variable)
# The install.sh script will set this when building
icon_variant = os.environ.get('ICON_VARIANT', 'light')
if icon_variant == 'light':
    icon_source = 'arctis_manager/images/steelseries_logo_light.svg'
else:
    icon_source = 'arctis_manager/images/steelseries_logo.svg'

print(f'Using icon variant: {icon_variant} ({icon_source})')

# Temporarily replace the default icon with the selected variant for the build
# This is safe because the original is in git and can be restored anytime
import shutil
default_icon = 'arctis_manager/images/steelseries_logo.svg'

if icon_variant == 'light' and Path(default_icon).exists():
    shutil.copy2(icon_source, default_icon)

a = Analysis(
    ['arctis_manager.py'],
    pathex=['.'],
    binaries=[],
    datas=[
        ('arctis_manager/images/steelseries_logo.svg', 'arctis_manager/images/'),
        ('arctis_manager/lang/*.json', 'arctis_manager/lang/'),
        (pyqt6_path.joinpath('plugins', 'platforms'), 'PyQt6/Qt6/plugins/platforms/'),
    ],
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
