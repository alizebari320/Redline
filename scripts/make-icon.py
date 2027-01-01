#!/usr/bin/env python3
"""Draw the TEMPORARY "ALPHA 7" icon: an original car front under a wordmark set in Barlow.

It stands in until the real Alpha 7 logo is supplied. To replace it, put the logo into
docs/brand/front.svg (432 x 432, everything important inside the middle circle of 264 px) and
docs/brand/back.svg (432 x 432, no transparency), then run only the second command.

  python3 scripts/make-icon.py                  needs fonttools; writes docs/brand/*.svg
  godot --headless --path . --script res://scripts/render-icon.gd
"""
from pathlib import Path

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parents[1]
FONT = TTFont(ROOT / 'fonts/barlow/Barlow-BlackItalic.ttf')
GLYPHS, CHARS, WIDTHS = FONT.getGlyphSet(), FONT.getBestCmap(), FONT['hmtx']


def text(words, middle, base, height, spread=0.0):
    """The outline of a line of capitals, centred, with the given height."""
    scale = height / FONT['OS/2'].sCapHeight
    names = [CHARS[ord(c)] for c in words]
    wide = sum(WIDTHS[n][0] * scale + spread for n in names) - spread
    x, out = middle - wide / 2, []
    for name in names:
        pen = SVGPathPen(GLYPHS, ntos=lambda v: f'{v:.1f}'.rstrip('0').rstrip('.'))
        GLYPHS[name].draw(TransformPen(pen, (scale, 0, 0, -scale, x, base)))
        out.append(pen.getCommands())
        x += WIDTHS[name][0] * scale + spread
    return ' '.join(out)


def mirror(points):
    """Both halves of a symmetric outline, from the points of its left side, top to bottom."""
    left = [(216 - x, y) for x, y in points]
    return 'M' + ' L'.join(f'{x:g} {y:g}' for x, y in left + [(432 - x, y) for x, y in reversed(left)]) + 'Z'


def both(path):
    return f'<g>{path}</g><g transform="matrix(-1 0 0 1 432 0)">{path}</g>'


DEFS = '''<defs>
<linearGradient id="night" x2="0" y2="1"><stop stop-color="#0a1230"/><stop offset=".55" stop-color="#1b1f52"/><stop offset="1" stop-color="#070b1c"/></linearGradient>
<linearGradient id="red" x2="0" y2="1"><stop stop-color="#ff7a55"/><stop offset=".45" stop-color="#f5283a"/><stop offset="1" stop-color="#a80f38"/></linearGradient>
<linearGradient id="glass" x2="0" y2="1"><stop stop-color="#5a6ab0"/><stop offset="1" stop-color="#121735"/></linearGradient>
<linearGradient id="gold" x2="0" y2="1"><stop stop-color="#ffe08a"/><stop offset="1" stop-color="#ff9a2e"/></linearGradient>
</defs>'''
BACK = '''<rect width="432" height="432" fill="url(#night)"/>
<path fill="#f5283a" opacity=".20" d="M0 330 250 0h70L0 424ZM112 432 432 8v92L182 432Z"/>'''
CAR = '\n'.join([
    f'<path fill="#050816" d="{mirror([(40, 236), (70, 262), (112, 268), (120, 300), (112, 334), (78, 334), (74, 322), (20, 326)])}"/>',
    f'<path fill="url(#red)" d="{mirror([(52, 222), (76, 258), (110, 266), (116, 290), (110, 312), (60, 320)])}"/>',
    f'<path fill="url(#glass)" d="{mirror([(47, 229), (67, 259), (40, 263)])}"/>',
    both('<path fill="#fff6df" d="m108 280 42 7-6 9-34-5Z"/><path fill="#72e9ff" d="m110 295 30 5-2 4-27-4Z"/>'),
    f'<path fill="#0a0f24" d="{mirror([(44, 292), (50, 316), (34, 322)])}"/>',
    '<path fill="#ff9a72" d="M150 268q66-9 132 0l-8 5q-58-6-116 0Z"/>',
])
FRONT = f'''<g transform="translate(216 216) scale(.93) translate(-216 -216)"><path fill="#ffffff" d="{text('ALPHA', 209, 152, 46, 2)}"/>
<path fill="url(#gold)" d="{text('7', 222, 258, 96)}"/>
<path fill="#ffffff" d="m126 168 44 0-5 8h-44Zm-9 15 46 0-5 8h-46Zm150-15h44l-5 8h-44Zm-7 15h46l-5 8h-46Z"/>
{CAR}</g>'''


def page(body, box='0 0 432 432'):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="432" height="432" viewBox="{box}">\n{DEFS}\n{body}\n</svg>\n'


if __name__ == '__main__':
    out = ROOT / 'docs/brand'
    out.mkdir(exist_ok=True)
    (out / 'back.svg').write_text(page(BACK))
    (out / 'front.svg').write_text(page(FRONT))
    # One picture for the desktop and old launchers: the visible part of both layers.
    clip = '<clipPath id="shape"><rect x="72" y="72" width="288" height="288" rx="62"/></clipPath>'
    (ROOT / 'icon.svg').write_text(page(f'{clip}\n<g clip-path="url(#shape)">\n{BACK}\n{FRONT}\n</g>', '72 72 288 288').replace('width="432" height="432" viewBox', 'width="256" height="256" viewBox'))
