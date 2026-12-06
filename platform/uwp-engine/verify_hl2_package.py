"""Verify HL2 APPX block hashes, required content and native UWP module headers."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import struct
import xml.etree.ElementTree as ET
import zipfile
from runtime import imports


def verify(path):
    ns = {'m': 'http://schemas.microsoft.com/appx/manifest/foundation/windows10',
          'b': 'http://schemas.microsoft.com/appx/2010/blockmap'}
    with zipfile.ZipFile(path) as package:
        names = package.namelist()
        assert len(names) == len(set(n.lower() for n in names)), 'Duplicate package paths'
        manifest = ET.fromstring(package.read('AppxManifest.xml'))
        identity = manifest.find('m:Identity', ns).attrib
        assert (identity['Name'], identity['Publisher'], identity['ProcessorArchitecture']) == (
            'SourceHL2Uwp', 'CN=SourceXboxProbeDevelopment', 'x64'), 'Wrong identity'
        dependencies = manifest.find('m:Dependencies', ns)
        assert any(d.attrib.get('Name') == 'Windows.Universal' for d in dependencies), 'Universal target missing'
        assert not manifest.findall('m:Dependencies/m:PackageDependency', ns), 'Unexpected external framework dependency'
        assert not any(n.lower().endswith(('.vpk', '.bsp')) for n in names), 'Retail content included'
        for name in names:
            if name.lower().endswith(('.dll', '.exe')):
                missing = {i for i in imports(package.read(name)) if i.endswith('_app.dll')} - {n.lower() for n in names}
                assert not missing, f'Missing app-local CRT imports for {name}: {missing}'
        modules = ['tier0', 'vstdlib', 'togl', 'shaderapidx9', 'materialsystem', 'stdshader_dx9',
                   'steam_api', 'filesystem_stdio', 'datacache', 'studiorender', 'soundemittersystem',
                   'inputsystem', 'vgui2', 'vguimatsurface', 'GameUI', 'gamepadui', 'vphysics',
                   'engine', 'launcher', 'client', 'server', 'video_services', 'scenefilecache',
                   'vaudio_minimp3', 'SDL2', 'libEGL', 'libGLESv2']
        native = ['SourceHL2.exe'] + [m + '.dll' for m in modules]
        required = native + ['d3dcompiler_47.dll', 'hl2/bin/client.dll', 'hl2/bin/server.dll',
                             'hl2/bin/gamepadui.dll', 'overrides/gamepadui/mainmenu.res',
                             'overrides/cfg/source_uwp_controller.cfg', 'vcruntime140_app.dll',
                             'runtime-provenance.json']
        for name in required:
            assert name in names, 'Missing required payload: ' + name
        for scale in (1, 2):
            suffix = '' if scale == 1 else '.scale-200'
            for asset, width, height in [('StoreLogo',50,50),('Square44x44Logo',44,44),
                                         ('Square150x150Logo',150,150),('Square310x310Logo',310,310),
                                         ('Wide310x150Logo',310,150),('SplashScreen',620,300)]:
                name = f'Assets/{asset}{suffix}.png'
                data = package.read(name)
                assert data[:8] == b'\x89PNG\r\n\x1a\n', 'Invalid PNG: ' + name
                assert struct.unpack_from('>II', data, 16) == (width*scale, height*scale), 'Wrong asset dimensions: ' + name
        assert 'Assets/branding-provenance.json' in names, 'Missing artwork provenance'
        for name in native:
            with package.open(name) as stream:
                header = stream.read(65536)
            pe = struct.unpack_from('<I', header, 60)[0]
            assert header[:2] == b'MZ' and header[pe:pe+4] == b'PE\0\0', 'Invalid PE: ' + name
            assert struct.unpack_from('<H', header, pe+4)[0] == 0x8664, 'Not x64: ' + name
            optional = pe + 24
            assert struct.unpack_from('<H', header, optional)[0] == 0x20b, 'Not PE32+: ' + name
            assert struct.unpack_from('<H', header, optional+70)[0] & 0x1000, 'Not AppContainer: ' + name
        assert package.read('client.dll') == package.read('hl2/bin/client.dll'), 'Stale game client copy'
        assert package.read('gamepadui.dll') == package.read('hl2/bin/gamepadui.dll'), 'Stale GamepadUI copy'
        blockmap = ET.fromstring(package.read('AppxBlockMap.xml'))
        assert blockmap.attrib['HashMethod'].endswith('#sha256'), 'Wrong block hash algorithm'
        files = blocks = payload_bytes = 0
        for file in blockmap.findall('b:File', ns):
            name = file.attrib['Name'].replace('\\', '/')
            expected = file.findall('b:Block', ns)
            size = count = 0
            with package.open(name) as stream:
                while data := stream.read(65536):
                    assert count < len(expected), 'Too few block hashes: ' + name
                    digest = base64.b64encode(hashlib.sha256(data).digest()).decode()
                    assert digest == expected[count].attrib['Hash'], 'Block hash mismatch: ' + name
                    count += 1
                    size += len(data)
            assert count == len(expected) and size == int(file.attrib['Size']), 'Payload size mismatch: ' + name
            files += 1
            blocks += count
            payload_bytes += size
        assert package.read('AppxSignature.p7x').startswith(b'PKCX'), 'Missing signature container'
        with path.open('rb') as stream:
            digest = hashlib.file_digest(stream, 'sha256').hexdigest()
        return dict(identity=identity, sha256=digest, payload_files_verified=files,
                    sha256_blocks_verified=blocks, payload_bytes=payload_bytes,
                    native_x64_appcontainer_modules_verified=len(native),
                    signature_container_present=True, xbox_hardware_tested=False)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('package', type=Path)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    report = verify(args.package)
    if args.output:
        args.output.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(f"PASS: {report['payload_files_verified']} files, {report['sha256_blocks_verified']} SHA-256 blocks, "
          f"{report['native_x64_appcontainer_modules_verified']} x64 AppContainer modules")
