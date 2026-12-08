"""Build HL2 UWP branding from locally owned Valve artwork and the original logo font."""
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import struct
import sys

ROOT = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('output', type=Path)
parser.add_argument('--hl2-root', type=Path, required=True)
parser.add_argument('--font-root', type=Path, required=True)
parser.add_argument('--python-tools', type=Path, default=Path(__file__).resolve().parents[2] / 'dependencies' / 'python-tools')
args = parser.parse_args()
sys.path.insert(0, str(args.python_tools))
try:
    from PIL import Image, ImageDraw, ImageFont, ImageOps
except ImportError:
    parser.error('Run build-xbox.cmd to install Pillow into dependencies/python-tools.')

spec = importlib.util.spec_from_file_location('hl2_vpk', ROOT / 'scripts/stage-hl2-ui.py')
vpk = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vpk)
archive = args.hl2_root / 'hl2/hl2_textures_dir.vpk'
texture_name = 'materials/gamepadui/game_logo.vtf'
matches = list(vpk.entries(archive, lambda p: p.as_posix() == texture_name))
if len(matches) != 1:
    parser.error('The installed HL2 textures VPK must contain Valve gamepadui/game_logo.vtf.')
data = matches[0][1]
if data[:4] != b'VTF\0' or struct.unpack_from('<II', data, 4) != (7, 4):
    parser.error('Unexpected logo VTF version; update the decoder for this asset.')
width, height = struct.unpack_from('<HH', data, 16)
if struct.unpack_from('<I', data, 52)[0] != 15 or data[56] != 1 or struct.unpack_from('<H', data, 24)[0] != 1:
    parser.error('Expected a single-frame, single-mip DXT5 logo.')
resources = struct.unpack_from('<I', data, 68)[0]
offsets = [struct.unpack_from('<I', data, 84 + i*8)[0] for i in range(resources)
           if data[80 + i*8:83 + i*8] == b'\x30\0\0' and not data[83+i*8] & 2]
if len(offsets) != 1 or offsets[0] + ((width+3)//4)*((height+3)//4)*16 > len(data):
    parser.error('Malformed high-resolution VTF image resource.')
logo = Image.frombytes('RGBA', (width, height), data[offsets[0]:], 'bcn', (3, 'DXT5'))
fonts = [p for p in args.font_root.glob('*.ttf') if p.name.lower() == 'halflife2.ttf']
if len(fonts) != 1:
    parser.error('Stage the original HL2 HALFLIFE2.ttf logo font before generating assets.')
font_path = fonts[0]
icon_path = Path(__file__).resolve().parent / 'branding' / 'Xbox_Gordon.png'
icon = Image.open(icon_path).convert('RGB') if icon_path.is_file() else None
args.output.mkdir(parents=True, exist_ok=True)


def title_image(max_width, max_height):
    font = ImageFont.truetype(str(font_path), 160)
    bounds = font.getbbox("HALF-LIFE'")
    image = Image.new('RGBA', (bounds[2]-bounds[0], bounds[3]-bounds[1]), (0,0,0,0))
    ImageDraw.Draw(image).text((-bounds[0],-bounds[1]), "HALF-LIFE'", font=font, fill=(255,255,255,255))
    image.thumbnail((max_width, max_height), Image.Resampling.LANCZOS)
    return image


for scale in (1, 2):
    suffix = '' if scale == 1 else '.scale-200'
    for name, w, h in [('StoreLogo',50,50),('Square44x44Logo',44,44),
                       ('Square150x150Logo',150,150),('Square310x310Logo',310,310),
                       ('Wide310x150Logo',310,150),('SplashScreen',620,300)]:
        w, h = w*scale, h*scale
        canvas = Image.new('RGBA',(w,h),(0,0,0,255))
        if name == 'SplashScreen':
            mark = title_image(int(w*0.78), int(h*0.24))
        elif icon is not None:
            mark = ImageOps.fit(icon, (w, h), method=Image.Resampling.LANCZOS).convert('RGBA')
        else:
            ratio = min(w,h)*0.9/max(logo.size)
            mark = logo.resize((max(1,round(logo.width*ratio)),max(1,round(logo.height*ratio))),Image.Resampling.LANCZOS)
        canvas.alpha_composite(mark,((w-mark.width)//2,(h-mark.height)//2))
        canvas.convert('RGB').save(args.output/(name+suffix+'.png'))

(args.output/'branding-provenance.json').write_text(json.dumps({
    'artwork': texture_name, 'archive': archive.name,
    'artwork_sha256': hashlib.sha256(data).hexdigest(),
    'tile_artwork': icon_path.name if icon is not None else texture_name,
    'tile_artwork_sha256': hashlib.sha256(icon_path.read_bytes()).hexdigest() if icon is not None else hashlib.sha256(data).hexdigest(),
    'logo_font': font_path.name,
    'logo_font_sha256': hashlib.sha256(font_path.read_bytes()).hexdigest(),
    'splash': 'HL2 logo rendered from the original font on black; not a verified Orange Box splash bitmap',
    'pillow': '12.0.0',
    'splash_artwork_owned_by': 'Valve',
    'tile_artwork_provided_by': 'project maintainer' if icon is not None else 'Valve'
},indent=2)+'\n',encoding='utf-8')
print('Generated HL2 tile icons and logo splash at base and 200% scale.')
