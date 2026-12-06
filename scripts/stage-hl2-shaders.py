"""Inspect/stage compatible local Source VPK shaders without modifying Steam files."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import struct
import tempfile
import zlib

ROOT = Path(__file__).resolve().parents[1]
CORE = (
    'lightmappedgeneric_ps20b', 'vertexlit_and_unlit_generic_ps20b',
    'vertexlit_and_unlit_generic_bump_ps20b', 'skin_ps20b',
)


def shader_entries(archive):
    with archive.open('rb') as stream:
        magic, version, tree_size = struct.unpack('<III', stream.read(12))
        if magic != 0x55AA1234 or version not in (1, 2):
            raise ValueError('Expected a Source VPK v1/v2 directory archive.')
        header_size = 28 if version == 2 else 12
        stream.seek(header_size)
        tree = stream.read(tree_size)
    position = 0

    def string():
        nonlocal position
        end = tree.index(0, position)
        value = tree[position:end].decode('utf-8')
        position = end + 1
        return value

    while extension := string():
        while folder := string():
            while name := string():
                crc, preload, chunk, offset, length, terminator = struct.unpack_from('<IHHIIH', tree, position)
                position += 18
                if terminator != 0xffff or position + preload > len(tree):
                    raise ValueError('Invalid VPK directory entry.')
                prefix = tree[position:position + preload]
                position += preload
                if extension != 'vcs':
                    continue
                relative = PurePosixPath(folder) / (name + '.vcs')
                if relative.is_absolute() or '..' in relative.parts or relative.parts[0] != 'shaders' or '\\' in str(relative):
                    raise ValueError(f'Unexpected shader path: {relative}')
                chunk_path = archive if chunk == 0x7fff else archive.with_name(
                    archive.name.removesuffix('_dir.vpk') + f'_{chunk:03}.vpk')
                if chunk == 0x7fff:
                    offset += header_size + tree_size
                yield relative, chunk_path, offset, length, prefix, crc


def read_entry(entry, limit=None):
    _, path, offset, length, prefix, _ = entry
    with path.open('rb') as stream:
        stream.seek(offset)
        data = prefix + stream.read(length if limit is None else min(length, max(0, limit - len(prefix))))
    if limit is None and (len(data) != len(prefix) + length or zlib.crc32(data) != entry[5]):
        raise ValueError(f'VPK length/CRC check failed: {entry[0]}')
    return data if limit is None else data[:limit]


def generated_stride(name):
    for folder in ('fxctmp9', 'vshtmp9'):
        include = ROOT / 'materialsystem/stdshaders' / folder / (name + '.inc')
        if not include.exists():
            continue
        source = include.read_text(encoding='utf-8', errors='replace')
        match = re.search(r'class\s+' + re.escape(name) + r'_Static_Index\b(.*?)class\s+' + re.escape(name) + r'_Dynamic_Index\b', source, re.S)
        if not match:
            return None
        expression = re.search(r'int GetIndex\(\).*?return\s+(.*?);', match[1], re.S)
        factors = re.findall(r'\(\s*(\d+)\s*\*\s*m_n', expression[1]) if expression else []
        return min(map(int, factors)) if factors else None
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--archive', type=Path, required=True, help='Local *_dir.vpk containing compatible shaders')
    parser.add_argument('--stage', action='store_true', help='Copy verified shaders into the staged HL2 directory')
    parser.add_argument('--destination', type=Path, default=ROOT / 'build/hl2-win64/hl2', help='Staged game directory')
    args = parser.parse_args()
    archive = args.archive.resolve(strict=True)
    if not archive.name.endswith('_dir.vpk'):
        parser.error('--archive must name a *_dir.vpk file')
    entries = list(shader_entries(archive))
    by_name = {entry[0].stem: entry for entry in entries}
    mismatches = []
    checks = []
    for name in CORE:
        if name not in by_name:
            raise ValueError(f'Required shader missing: {name}')
    for name, entry in by_name.items():
        expected = generated_stride(name)
        if expected is None:
            continue
        header = struct.unpack('<7I', read_entry(entry, 28))
        if header[0] == 4 and name not in CORE:
            continue  # Legacy assembly shaders use the older dictionary layout.
        if header[0] not in (5, 6) or header[2] != expected:
            mismatches.append(f'{name}: expected dynamic stride {expected}, archive has {header[2]} (v{header[0]})')
        checks.append({'shader': name, 'expected_dynamic_combos': expected, 'actual_dynamic_combos': header[2]})
    if mismatches:
        raise ValueError('Incompatible shader layout:\n' + '\n'.join(mismatches))
    if any(generated_stride(name) is None for name in CORE):
        raise ValueError('Cannot verify generated headers for the required shaders.')
    print(f'Compatible dynamic strides: {len(checks)}; shader files available: {len(entries)}')
    for check in checks:
        if check['shader'] in CORE:
            print(f"  {check['shader']}: {check['actual_dynamic_combos']}")
    if not args.stage:
        return
    destination = args.destination.resolve()
    destination.mkdir(parents=True, exist_ok=True)
    manifest = []
    # Verify every payload before installing any shader. Existing differing
    # shaders require manual review; do not silently replace a custom overlay.
    with tempfile.TemporaryDirectory(prefix='shader-stage-', dir=ROOT / 'build') as temp:
        temporary = Path(temp)
        for entry in entries:
            relative = Path(*entry[0].parts)
            data = read_entry(entry)
            target = destination / relative
            digest = hashlib.sha256(data).hexdigest()
            if target.exists() and hashlib.sha256(target.read_bytes()).hexdigest() != digest:
                raise ValueError(f'Existing shader differs; review it before staging: {target}')
            staged = temporary / relative
            staged.parent.mkdir(parents=True, exist_ok=True)
            staged.write_bytes(data)
            manifest.append({'path': entry[0].as_posix(), 'bytes': len(data), 'sha256': digest})
        for item in manifest:
            relative = Path(item['path'])
            target = destination / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            (temporary / relative).replace(target)
    report = {
        'source_archive': str(archive),
        'directory_archive_sha256': hashlib.sha256(archive.read_bytes()).hexdigest(),
        'dynamic_stride_checks': checks,
        'files': manifest,
        'limitations': 'Matching strides do not establish complete shader ABI or visual compatibility; validate in game.',
    }
    (destination / 'shader-staging-manifest.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(f'Staged {len(manifest)} CRC-verified shaders in {destination / "shaders"}')


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, struct.error) as error:
        raise SystemExit(str(error)) from error
