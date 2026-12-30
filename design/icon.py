"""python design/icon.py : the interim app icon, the tyre on the "i" of today's logo (lib/ui/logo.dart).
Replace it when the customer app announces the client's new logo."""
import math
from pathlib import Path
from PIL import Image, ImageDraw

app = Path(__file__).resolve().parent.parent / 'flutter_app'
res = app / 'android/app/src/main/res'
RED, WHITE, R, HUB = (224, 48, 30, 255), (255, 255, 255, 255), 134, 62


def tyre(px, share, back=None, round_=0.0):
    """A square of `px`, the tyre filling `share` of it."""
    big = px * 4
    im = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    pen = ImageDraw.Draw(im)
    if back:
        pen.rounded_rectangle((0, 0, big - 1, big - 1), radius=big * round_, fill=back)
    k = big * share / 2 / R
    n, s = 26, math.tau / 26
    pts = []
    for i in range(n):
        for a, r in ((0, R), (.35, R + .6), (.7, R), (.78, R - 11), (.92, R - 11)):
            t = (i + a) * s
            pts.append((big / 2 + math.cos(t) * r * k, big / 2 + math.sin(t) * r * k))
    pen.polygon(pts, fill=WHITE)

    def circle(r, **kw):
        pen.ellipse((big / 2 - r * k, big / 2 - r * k, big / 2 + r * k, big / 2 + r * k), **kw)

    circle(98, outline=back or RED, width=max(1, round(7 * k)))
    circle(HUB, fill=back or (0, 0, 0, 0))
    return im.resize((px, px), Image.LANCZOS)


for name, scale in {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}.items():
    tyre(round(48 * scale), .68, RED, .22).save(res / f'mipmap-{name}/ic_launcher.png')
    (res / f'drawable-{name}').mkdir(exist_ok=True)
    tyre(round(108 * scale), .52).save(res / f'drawable-{name}/ic_launcher_foreground.png')

(res / 'mipmap-anydpi-v26').mkdir(exist_ok=True)
(res / 'mipmap-anydpi-v26/ic_launcher.xml').write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@color/ic_launcher_background"/>\n'
    '    <foreground android:drawable="@drawable/ic_launcher_foreground"/>\n</adaptive-icon>\n', encoding='utf-8')
(res / 'values/colors.xml').write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">#E0301E</color>\n</resources>\n', encoding='utf-8')

tyre(64, .8, RED, .22).save(app / 'web/favicon.png')
for px in (192, 512):
    tyre(px, .68, RED, .22).save(app / f'web/icons/Icon-{px}.png')
    tyre(px, .52, RED).save(app / f'web/icons/Icon-maskable-{px}.png')
