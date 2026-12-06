"""Apply narrow build fixes for the pinned ANGLE/Chromium build revision."""
import argparse
from pathlib import Path
import re
import subprocess
import sys

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('source', type=Path)
parser.add_argument('--sdk', default='10.0.26100.0')
args = parser.parse_args()
if not re.fullmatch(r'\d+\.\d+\.\d+\.\d+', args.sdk):
    parser.error('Invalid SDK version')

for relative in ('build/vs_toolchain.py', 'build/toolchain/win/setup_toolchain.py'):
    path = args.source / relative
    original = path.read_text(encoding='utf-8')
    updated, count = re.subn(r"^SDK_VERSION = '[^']+'$", f"SDK_VERSION = '{args.sdk}'", original, flags=re.M)
    if count != 1:
        raise RuntimeError(f'Unexpected SDK configuration in {relative}')
    if updated != original:
        path.write_text(updated, encoding='utf-8')

path = args.source / 'build/config/win/visual_studio_version.gni'
original = path.read_text(encoding='utf-8')
updated = original.replace('visual_studio_runtime_dirs = []', 'visual_studio_runtime_dirs = "None"')
updated = updated.replace('visual_studio_runtime_dirs = ""', 'visual_studio_runtime_dirs = "None"')
if updated != original:
    path.write_text(updated, encoding='utf-8')

path = args.source / 'build/config/win/BUILD.gn'
original = path.read_text(encoding='utf-8')
updated = original.replace('NTDDI_VERSION=NTDDI_WIN11_BR', 'NTDDI_VERSION=NTDDI_WIN10')
if updated != original:
    path.write_text(updated, encoding='utf-8')

subprocess.run([sys.executable, 'build/util/lastchange.py', '-o', 'build/util/LASTCHANGE'],
               cwd=args.source, check=True)
