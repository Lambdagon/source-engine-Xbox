"""Check Store CRT symbol imports against an installed VCLibs framework, without loading DLLs."""
import argparse
import json
from pathlib import Path
import re
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--dumpbin', required=True, type=Path)
parser.add_argument('--framework', required=True, type=Path)
parser.add_argument('--directory', required=True, type=Path)
args = parser.parse_args()

def dump(option, path):
    return subprocess.check_output([str(args.dumpbin), option, str(path)], text=True, errors='replace')

export_cache = {}
results = []
for dll in sorted(args.directory.glob('*.dll')):
    blocks = re.split(r'^\s+(\S+\.dll)\s*$', dump('/imports', dll), flags=re.M | re.I)
    for index in range(1, len(blocks), 2):
        dependency = blocks[index]
        if not dependency.lower().endswith('_app.dll'):
            continue
        if dependency.lower() not in export_cache:
            path = args.framework / dependency
            if not path.exists():
                export_cache[dependency.lower()] = set()
            else:
                export_cache[dependency.lower()] = set(re.findall(
                    r'^\s+\d+\s+[0-9A-F]+\s+[0-9A-F]+\s+(\S+)', dump('/exports', path), flags=re.M))
        imported = set(re.findall(r'^\s+[0-9A-F]+\s+(\S+)\s*$', blocks[index + 1], flags=re.M))
        missing = sorted(imported - export_cache[dependency.lower()])
        results.append({'dll': dll.name, 'framework_dll': dependency, 'symbols': len(imported), 'missing': missing})

report = {'scope': 'Static Store CRT import check; no DLLs executed',
          'framework': str(args.framework), 'results': results,
          'passed': bool(results) and not any(row['missing'] for row in results)}
(args.directory / 'store-import-audit.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
for row in results:
    if row['missing']:
        print(f"{row['dll']} -> {row['framework_dll']}: missing {', '.join(row['missing'])}")
print(f"Store runtime import check: {'PASS' if report['passed'] else 'FAIL'} ({len(results)} dependency groups)")
raise SystemExit(0 if report['passed'] else 1)
