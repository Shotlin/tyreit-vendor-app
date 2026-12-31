"""python design/feature.py : the Play Store banner, the generated art with the name set in the app's font."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

here = Path(__file__).resolve().parent
font = here.parent / 'flutter_app/assets/fonts/AnekLatin.ttf'


def type_(size, weight):
    f = ImageFont.truetype(str(font), size)
    f.set_variation_by_axes([100 if a['name'] in (b'Width', 'Width') else weight for a in f.get_variation_axes()])
    return f


art = Image.open(here / 'feature-art.png').convert('RGB')
w, h = 1024, 500
k = max(w / art.width, h / art.height)
art = art.resize((round(art.width * k), round(art.height * k)), Image.LANCZOS)
x, y = (art.width - w) // 2, (art.height - h) // 2
out = art.crop((x, y, x + w, y + h))
d = ImageDraw.Draw(out)
d.text((56, 132), 'Tyre It', font=type_(108, 800), fill=(255, 240, 210))
d.text((56, 236), 'Partner', font=type_(108, 800), fill=(255, 240, 210))
d.text((60, 364), 'For tyre dealers', font=type_(36, 600), fill=(255, 240, 210))
(here / 'store').mkdir(exist_ok=True)
out.save(here / 'store/feature-1024x500.png', optimize=True)
