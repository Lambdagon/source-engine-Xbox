"""Stage source-compatible UI resources from a locally installed SDK Base 2013."""
import argparse
import json
import struct
import zlib
from pathlib import Path, PurePosixPath


def wanted(path):
    return (path.parts[0] == 'resource' and path.suffix.lower() in ('.res', '.txt', '.ttf')) or (
        path.as_posix() in ('scripts/kb_act.lst', 'scripts/kb_def.lst') or
        path.parts[0] == 'cfg' and path.suffix.lower() == '.scr')


def entries(archive, predicate=None):
    if predicate is None:
        predicate = wanted
    with archive.open('rb') as stream:
        magic, version, size = struct.unpack('<III', stream.read(12))
        if magic != 0x55aa1234 or version not in (1, 2):
            raise ValueError(f'Unsupported VPK: {archive}')
        header = 28 if version == 2 else 12
        stream.seek(header)
        tree = stream.read(size)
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
                crc, preload, chunk, offset, length, marker = struct.unpack_from('<IHHIIH', tree, position)
                position += 18
                prefix = tree[position:position + preload]
                position += preload
                if marker != 0xffff or len(prefix) != preload:
                    raise ValueError('Malformed VPK tree')
                path = PurePosixPath(folder) / (name + '.' + extension)
                if path.is_absolute() or '..' in path.parts or '\\' in str(path) or ':' in str(path):
                    raise ValueError(f'Invalid VPK path: {path}')
                if not predicate(path):
                    continue
                payload = archive if chunk == 0x7fff else archive.with_name(
                    archive.name.removesuffix('_dir.vpk') + f'_{chunk:03}.vpk')
                if chunk == 0x7fff:
                    offset += header + size
                with payload.open('rb') as stream:
                    stream.seek(offset)
                    data = prefix + stream.read(length)
                if len(data) != preload + length or zlib.crc32(data) != crc:
                    raise ValueError(f'VPK CRC/length mismatch: {path}')
                yield Path(*path.parts), data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sdk-root', type=Path, default=Path(
        'C:/Program Files (x86)/Steam/steamapps/common/Source SDK Base 2013 Singleplayer'))
    parser.add_argument('--destination', type=Path, required=True)
    args = parser.parse_args()
    if not (args.sdk_root / 'hl2/hl2_misc_dir.vpk').is_file():
        parser.error('Install Source SDK Base 2013 Singleplayer or pass --sdk-root.')
    assets = {}
    # Shared platform first, then the game's overrides, like normal Source paths.
    for folder in ('platform', 'hl2'):
        root = args.sdk_root / folder
        for archive in sorted(root.glob('*_dir.vpk')):
            for relative, data in entries(archive):
                assets[relative] = data
        for prefix in ('resource', 'scripts', 'cfg'):
            for source in (root / prefix).rglob('*'):
                if source.is_file() and wanted(PurePosixPath(source.relative_to(root).as_posix())):
                    assets[source.relative_to(root)] = source.read_bytes()
    for relative, data in assets.items():
        target = args.destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    (args.destination / 'ui-staging-manifest.json').write_text(json.dumps({
        'source': str(args.sdk_root), 'files': sorted(p.as_posix() for p in assets),
        'scope': 'UI layouts, localization, fonts and menu definitions only'}, indent=2) + '\n')
    print(f'Staged {len(assets)} Source SDK 2013 UI resources in {args.destination}')


if __name__ == '__main__':
    main()
