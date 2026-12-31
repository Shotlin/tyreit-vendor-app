"""python design/cut_art.py : cuts the generated sheets into the app's pictures.

states-sheet.png (3x3, on white) -> assets/img/s-<name>.webp, white outside the drawing made clear.
icons-sheet.png  (4x4, black on white) -> assets/icons/<name>.png, a clear square the app can tint.
"""
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

here = Path(__file__).resolve().parent
assets = here.parent / 'flutter_app/assets'

STATES = ['quiet', 'done', 'oops', 'offline', 'nomoney', 'warranty', 'helpers', 'search', 'closed']
ICONS = ['shop', 'orders', 'stock', 'money',
         'counter', 'numbers', 'warranty', 'alerts',
         'helpers', 'help', 'camera', 'barcode',
         'bill', 'clock', 'truck', 'addtyre']


def bands(ink, n):
    """Splits a line of the sheet into n parts, cutting in the middle of the white gaps."""
    runs = []
    for i, v in enumerate(ink):
        if v:
            if runs and i == runs[-1][1]:
                runs[-1][1] = i + 1
            else:
                runs.append([i, i + 1])
    while len(runs) > n:  # the narrowest gap is inside a picture
        k = min(range(len(runs) - 1), key=lambda k: runs[k + 1][0] - runs[k][1])
        runs[k:k + 2] = [[runs[k][0], runs[k + 1][1]]]
    assert len(runs) == n, f'{len(runs)} pictures where {n} were expected'
    cuts = [0] + [(runs[k][1] + runs[k + 1][0]) // 2 for k in range(n - 1)] + [len(ink)]
    return list(zip(cuts, cuts[1:]))


def cells(sheet, n):
    """The n by n pictures, row by row. Generated grids are never quite even."""
    ink = sheet.convert('L').point(lambda v: 255 if v < 200 else 0)
    for top, bottom in bands([ink.crop((0, y, ink.width, y + 1)).getbbox() for y in range(ink.height)], n):
        row = ink.crop((0, top, ink.width, bottom))
        for left, right in bands([row.crop((x, 0, x + 1, row.height)).getbbox() for x in range(row.width)], n):
            yield sheet.crop((left, top, right, bottom))


def clear_outside(cell):
    """Makes the white that touches the edge clear; white inside a drawing stays."""
    grey = cell.convert('L')
    paper = grey.point(lambda v: 255 if v > 238 else 0)
    framed = Image.new('L', (cell.width + 2, cell.height + 2), 255)
    framed.paste(paper, (1, 1))
    ImageDraw.floodfill(framed, (0, 0), 128)
    outside = framed.crop((1, 1, cell.width + 1, cell.height + 1)).point(lambda v: 255 if v == 128 else 0)
    # Take one more ring of pale pixels, so no white fringe is left on a cream page.
    outside = outside.filter(ImageFilter.MaxFilter(3))
    alpha = ImageChops.invert(outside).filter(ImageFilter.GaussianBlur(.6))
    out = cell.convert('RGBA')
    out.putalpha(alpha)
    return out


def square(im, size, margin):
    box = im.getchannel('A').point(lambda a: 255 if a > 24 else 0).getbbox()
    im = im.crop(box)
    side = round(max(im.size) * (1 + 2 * margin))
    out = Image.new('RGBA', (side, side), (0, 0, 0, 0))
    out.alpha_composite(im, ((side - im.width) // 2, (side - im.height) // 2))
    return out.resize((size, size), Image.LANCZOS)


def states():
    for name, cell in zip(STATES, cells(Image.open(here / 'states-sheet.png').convert('RGB'), 3)):
        square(clear_outside(cell), 420, .02).save(assets / f'img/s-{name}.webp', quality=88, method=6)


def icons():
    (assets / 'icons').mkdir(exist_ok=True)
    for name, cell in zip(ICONS, cells(Image.open(here / 'icons-sheet.png').convert('L'), 4)):
        # The darkness of a pixel is how solid the icon is there.
        alpha = cell.point(lambda v: 255 if v < 70 else 0 if v > 200 else round((200 - v) * 255 / 130))
        im = Image.new('RGBA', cell.size, (0, 0, 0, 255))
        im.putalpha(alpha)
        square(im, 96, .04).save(assets / f'icons/{name}.png', optimize=True)


if __name__ == '__main__':
    states()
    icons()
