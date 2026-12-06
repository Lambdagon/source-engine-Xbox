"""Stage the Microsoft UWP CRT import closure beside the app executable."""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import zipfile


def imports(data):
    """Read normal and delay-load imports from an x64 PE image."""
    pe = struct.unpack_from('<I', data, 60)[0]
    assert data[pe:pe+4] == b'PE\0\0'
    optional = pe + 24
    assert struct.unpack_from('<H', data, optional)[0] == 0x20b
    section_count = struct.unpack_from('<H', data, pe+6)[0]
    section_start = optional + struct.unpack_from('<H', data, pe+20)[0]

    def offset(rva):
        for index in range(section_count):
            section = section_start + index*40
            virtual_size, address, size, raw = struct.unpack_from('<IIII', data, section+8)
            if address <= rva < address + max(virtual_size, size):
                return raw + rva - address
        raise ValueError(f'Invalid import RVA: {rva:x}')

    result = set()
    for directory, stride, name_field in ((1, 20, 12), (13, 32, 4)):
        rva = struct.unpack_from('<I', data, optional+112+directory*8)[0]
        if not rva:
            continue
        cursor = offset(rva)
        while any(data[cursor:cursor+stride]):
            name_rva = struct.unpack_from('<I', data, cursor+name_field)[0]
            start = offset(name_rva)
            result.add(data[start:data.index(b'\0', start)].decode('ascii').lower())
            cursor += stride
    return result


def stage(destination, archive):
    with zipfile.ZipFile(archive) as runtime:
        available = {Path(n).name.lower(): n for n in runtime.namelist() if n.lower().endswith('_app.dll')}
        pending = list(destination.glob('*.dll')) + list(destination.glob('*.exe'))
        copied = {}
        while pending:
            module = pending.pop()
            for name in imports(module.read_bytes()):
                if name in available and name not in copied:
                    data = runtime.read(available[name])
                    target = destination / name
                    target.write_bytes(data)
                    copied[name] = hashlib.sha256(data).hexdigest()
                    pending.append(target)
                elif name.endswith('_app.dll') and name not in available:
                    raise RuntimeError(f'UWP runtime missing {name} (required by {module.name})')
        assert 'vcruntime140_app.dll' in copied, 'No UWP CRT imports found'
        (destination / 'runtime-provenance.json').write_text(json.dumps({
            'source': archive.name, 'source_sha256': hashlib.file_digest(archive.open('rb'), 'sha256').hexdigest(),
            'dll_sha256': copied}, indent=2) + '\n', encoding='utf-8')
        print(f'Staged {len(copied)} app-local UWP CRT DLLs')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('destination', type=Path)
    parser.add_argument('archive', type=Path)
    args = parser.parse_args()
    stage(args.destination, args.archive)
