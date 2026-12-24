"""Generate a human-inspectable contact sheet from the captured PNGs."""
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[2] / 'reference' / 'captures'
manifest = json.loads((root / 'manifest.json').read_text(encoding='utf-8'))
captures = manifest['captures']
labels = {
    'edge-isolated-1x': 'Isolated edge / DPR 1',
    'edge-isolated-2x': 'Isolated edge / DPR 2',
    'edge-default-1x': 'Default edge / DPR 1',
    'edge-default-2x': 'Default edge / DPR 2',
    'edge-frost-tint': 'Frost and tint / shadow',
    'frost-isolated-1x': 'Frost and tint / isolated',
    'radial-card': 'Radial card',
    'bezel-spectral': 'Spectral bezel',
    'overlap-ordered': 'Ordered overlap',
    'moving-press-a': 'Motion / state A',
    'moving-press-b': 'Motion / state B',
    'droplet-melt': 'Droplet union',
    'environment-reflection': 'Environmental reflection',
}

cols, gap, tile_w, tile_h = 3, 16, 320, 224
header_h, label_h = 80, 36
rows = (len(captures) + cols - 1) // cols
sheet = Image.new('RGB', (cols * (tile_w + gap) + gap,
    header_h + rows * (tile_h + label_h + gap) + gap), '#121722')
draw = ImageDraw.Draw(sheet)
font = ImageFont.load_default(size=16)
small = ImageFont.load_default(size=13)
title = ImageFont.load_default(size=23)
draw.text((gap, 12), 'Liquid glass | Pinned upstream optical reference', font=title, fill='#f4f7fc')
draw.text((gap, 44), 'Actual WebGL2 shader | synthetic input | DPR 2 thumbnails reduced for display', font=small, fill='#afbacd')
for i, capture in enumerate(captures):
    x = gap + (i % cols) * (tile_w + gap)
    y = header_h + (i // cols) * (tile_h + label_h + gap)
    entry = capture['composite']
    path = root / entry['file']
    if hashlib.sha256(path.read_bytes()).hexdigest() != entry['sha256']:
        raise ValueError(f'Hash mismatch: {path}')
    with Image.open(path) as png:
        tile = png.convert('RGB').resize((tile_w, tile_h), Image.Resampling.LANCZOS)
        sheet.paste(tile, (x, y))
    draw.text((x, y + tile_h + 3), labels.get(capture['id'], capture['id']), font=font, fill='#f4f7fc')
    draw.text((x, y + tile_h + 21), f"{capture['width']}x{capture['height']} | {capture['id']}", font=small, fill='#afbacd')

destination = root / 'montage.png'
sheet.save(destination)
print(f'{destination}: {sheet.width}x{sheet.height}')
