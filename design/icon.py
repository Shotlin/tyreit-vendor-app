"""python design/icon.py : the app icon, the customer app's recipe: a cream "i" whose dot is the 3D
logo tyre (design/logo-tyre-big.png, from that app), on red."""
from pathlib import Path
from PIL import Image, ImageDraw

here = Path(__file__).resolve().parent
app = here.parent / 'flutter_app'
res = app / 'android/app/src/main/res'
RED, CREAM = (224, 48, 30, 255), (255, 240, 210, 255)
tyre = Image.open(here / 'logo-tyre-big.png').convert('RGBA')


def mark(size, scale):
    """The i on a clear square; `scale` is its height as a share of the square."""
    S = 2048
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    h = S * scale
    th = h * .56
    tw = th * tyre.width / tyre.height
    top, w = (S - h) / 2, h * .25
    ImageDraw.Draw(im).rounded_rectangle((S / 2 - w / 2, top + th * .9, S / 2 + w / 2, top + h), radius=w * .42, fill=CREAM)
    t = tyre.resize((int(tw), int(th)), Image.LANCZOS)
    glow = Image.new('RGBA', t.size, (90, 8, 4, 0))
    glow.putalpha(t.getchannel('A').point(lambda a: a * 45 // 100))
    im.alpha_composite(glow, (int(S / 2 - tw / 2 + h * .012), int(top + h * .018)))
    im.alpha_composite(t, (int(S / 2 - tw / 2), int(top)))
    return im.resize((size, size), Image.LANCZOS)


def tile(size, scale, round_=0.0):
    im = Image.new('RGBA', (size, size), RED)
    im.alpha_composite(mark(size, scale))
    if round_:
        m = Image.new('L', (size * 4, size * 4), 0)
        ImageDraw.Draw(m).rounded_rectangle((0, 0, size * 4 - 1, size * 4 - 1), radius=size * 4 * round_, fill=255)
        im.putalpha(m.resize((size, size), Image.LANCZOS))
    return im


for name, k in {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}.items():
    tile(round(48 * k), .76, .2).save(res / f'mipmap-{name}/ic_launcher.png')
    (res / f'drawable-{name}').mkdir(exist_ok=True)
    mark(round(108 * k), .52).save(res / f'drawable-{name}/ic_launcher_foreground.png')

(res / 'mipmap-anydpi-v26').mkdir(exist_ok=True)
(res / 'mipmap-anydpi-v26/ic_launcher.xml').write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@color/ic_launcher_background"/>\n'
    '    <foreground android:drawable="@drawable/ic_launcher_foreground"/>\n</adaptive-icon>\n', encoding='utf-8')
(res / 'values/colors.xml').write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">#E0301E</color>\n</resources>\n', encoding='utf-8')

# The mark shown while the app starts, before Android 12 (12 and later use the launcher's).
(res / 'drawable-xxxhdpi').mkdir(exist_ok=True)
mark(576, .8).save(res / 'drawable-xxxhdpi/splash_mark.png')
LAUNCH = ('<?xml version="1.0" encoding="utf-8"?>\n<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n'
          '    <item android:drawable="@color/ic_launcher_background"/>\n'
          '    <item><bitmap android:gravity="center" android:src="@drawable/splash_mark"/></item>\n</layer-list>\n')
for folder in ('drawable', 'drawable-v21'):
    (res / folder / 'launch_background.xml').write_text(LAUNCH, encoding='utf-8')
for folder, parent in (('values-v31', 'Light'), ('values-night-v31', 'Black')):
    (res / folder).mkdir(exist_ok=True)
    (res / folder / 'styles.xml').write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        f'    <style name="LaunchTheme" parent="@android:style/Theme.{parent}.NoTitleBar">\n'
        '        <item name="android:windowSplashScreenBackground">@color/ic_launcher_background</item>\n'
        '        <item name="android:windowSplashScreenAnimatedIcon">@drawable/ic_launcher_foreground</item>\n'
        '    </style>\n</resources>\n', encoding='utf-8')
# Play Store: a full square, the store rounds it itself.
(here / 'store').mkdir(exist_ok=True)
tile(512, .72).convert('RGB').save(here / 'store/icon-512.png')

tile(64, .82, .22).save(app / 'web/favicon.png')
for px in (192, 512):
    tile(px, .72, .22).save(app / f'web/icons/Icon-{px}.png')
    tile(px, .56).save(app / f'web/icons/Icon-maskable-{px}.png')
