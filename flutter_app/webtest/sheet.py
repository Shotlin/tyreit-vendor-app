"""python sheet.py shots/en-360 : joins the screenshots into a few contact sheets."""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

d = Path(sys.argv[1])
files = sorted(p for p in d.glob('[0-9]*.png'))
for k in range(0, len(files), 8):
    ims = [Image.open(f).convert('RGB') for f in files[k:k + 8]]
    w, h = ims[0].size
    sheet = Image.new('RGB', (4 * w + 36, 2 * (h + 24) + 12), (90, 90, 90))
    pen = ImageDraw.Draw(sheet)
    for i, im in enumerate(ims):
        x, y = i % 4 * (w + 12), i // 4 * (h + 36)
        pen.text((x + 4, y + 6), files[k + i].stem, fill=(255, 255, 255))
        sheet.paste(im, (x, y + 24))
    sheet.save(d / f'sheet-{k // 8 + 1}.png')
