"""Cuts the generated tyre sheet (pure green ground) into flutter_app/assets/img/t-*.webp."""
from PIL import Image
from pathlib import Path

root = Path(__file__).resolve().parent.parent
out = root / 'flutter_app/assets/img'
sheet = Image.open(root / 'design/tyres-sheet.png').convert('RGBA')

def key(im):
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            spill = g - max(r, b)
            if spill > 8:
                alpha = max(0, min(255, int(255 * (1 - (spill - 8) / 150))))
                px[x, y] = (r, min(g, max(r, b) + 4), b, alpha)
    return im

def square(im, size=420):
    im = im.crop(im.getchannel('A').point(lambda v: 255 if v > 20 else 0).getbbox())
    side = int(max(im.size) * 1.04)
    s = Image.new('RGBA', (side, side))
    s.alpha_composite(im, ((side - im.width) // 2, (side - im.height) // 2))
    return s.resize((size, size), Image.LANCZOS)

w, h = sheet.width // 3, sheet.height // 2
for i, name in enumerate(['bike', 'scv', 'truck', 'otr', 'tube', 'retread']):
    x, y = i % 3 * w, i // 3 * h
    square(key(sheet.crop((x, y, x + w, y + h)))).save(out / f't-{name}.webp', quality=88)
# The car tyre is the customer app's photo.
car = root.parent / 'Tyre It User Application/flutter_app/assets/img/tyre-ceat.webp'
square(Image.open(car).convert('RGBA')).save(out / 't-car.webp', quality=88)
