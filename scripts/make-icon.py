#!/usr/bin/env python3
"""Cut every icon and in-game logo from the A7 logo of the project's owner. Needs Pillow.

  python3 scripts/make-icon.py [PICTURE] [--proof FOLDER]

PICTURE is a new square original on black; without it the kept master docs/brand/logo.png is
used. Writes the launcher layers, the window icon, the Linux icon and the pictures of the menu.
"""
import argparse
import base64
import io
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
MASTER = ROOT / 'docs/brand/logo.png'
# Middle of the drawing and how far it reaches from there, as shares of the picture.
CENTRE, REACH = (0.515, 0.497), 0.555
EMBLEM = (0.175, 0.122, 0.850, 0.552) # the A7 without the car


def fit(picture, size):
    return picture.resize((size, size), Image.LANCZOS)


def clear(picture):
    """The black ground becomes transparent, as if the drawing were made of light."""
    alpha = ImageChops.lighter(ImageChops.lighter(*picture.split()[:2]), picture.split()[2])
    alpha = alpha.point(lambda v: max(0, v - 6) * 255 // 249)
    out = picture.convert('RGB').convert('RGBA')
    pixels, mask = out.load(), alpha.load()
    for y in range(out.height):
        for x in range(out.width):
            a = mask[x, y]
            r, g, b, _ = pixels[x, y]
            pixels[x, y] = (min(255, r * 255 // a), min(255, g * 255 // a), min(255, b * 255 // a), a) if a else (0, 0, 0, 0)
    return out


def layer(logo):
    """432 px for Android: launchers show the middle 288 and may cut that to a circle."""
    size = round(138 / REACH)
    out = Image.new('RGB', (432, 432))
    out.paste(fit(logo, size), (round(216 - CENTRE[0] * size), round(216 - CENTRE[1] * size)))
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('picture', type=Path, nargs='?')
    parser.add_argument('--proof', type=Path)
    args = parser.parse_args()
    if args.picture:
        MASTER.parent.mkdir(parents=True, exist_ok=True)
        fit(Image.open(args.picture).convert('RGB'), 1024).save(MASTER, optimize=True)
    logo = Image.open(args.picture or MASTER).convert('RGB')
    icons = ROOT / 'mobile/icons'
    front = layer(logo)
    front.save(icons / 'front.png', optimize=True)
    Image.new('RGB', (432, 432)).save(icons / 'back.png', optimize=True)
    main_icon = fit(logo, 192).convert('RGBA')
    mask = Image.new('L', (768, 768))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 767, 767), 130, fill=255)
    main_icon.putalpha(mask.resize((192, 192), Image.LANCZOS))
    main_icon.save(icons / 'main.png', optimize=True)
    window = fit(logo, 256).convert('RGBA')
    window.putalpha(mask.resize((256, 256), Image.LANCZOS))
    window.save(ROOT / 'icon.png', optimize=True)
    data = io.BytesIO()
    window.save(data, 'PNG', optimize=True)
    (ROOT / 'linux/icon.svg').write_text('<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="256" height="256" viewBox="0 0 256 256">'
                                         f'<image width="256" height="256" xlink:href="data:image/png;base64,{base64.b64encode(data.getvalue()).decode()}"/></svg>\n')
    brand = ROOT / 'ui/brand'
    brand.mkdir(exist_ok=True)
    w = logo.width
    emblem = logo.crop([round(v * w) for v in EMBLEM])
    clear(emblem.resize((320, round(320 * emblem.height / emblem.width)), Image.LANCZOS)).save(brand / 'emblem.png', optimize=True)
    clear(fit(logo, 512)).save(brand / 'logo.png', optimize=True)
    fit(logo, 640).save(brand / 'splash.png', optimize=True)
    if args.proof:
        sheet = Image.new('RGB', (1210, 420), '#8a93a5')
        seen = front.crop((72, 72, 360, 360))
        for k, shape in enumerate(('circle', 'round', 'square')):
            cut = Image.new('L', (1152, 1152))
            draw = ImageDraw.Draw(cut)
            draw.ellipse((0, 0, 1151, 1151), fill=255) if k == 0 else draw.rounded_rectangle((0, 0, 1151, 1151), (420, 200)[k - 1], fill=255)
            x = 10
            for size, y in ((288, 10), (96, 308), (48, 308), (36, 308)):
                sheet.paste(seen.resize((size, size), Image.LANCZOS), (10 + k * 298 + (x if y > 10 else 0), y), cut.resize((size, size), Image.LANCZOS))
                x += size + 10 if y > 10 else 0
        sheet.paste(main_icon, (930, 10), main_icon)
        sheet.save(args.proof / 'icon-proof.png')


main()
