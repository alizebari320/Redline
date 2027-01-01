#!/usr/bin/env python3
"""Put the frames of check-render.py into one labelled sheet: contact-sheet.py FOLDER OUT.jpg [--columns 2] [--width 640]"""
import argparse
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('folder', type=Path)
parser.add_argument('out', type=Path)
parser.add_argument('--columns', type=int, default=2)
parser.add_argument('--width', type=int, default=640)
args = parser.parse_args()
files = sorted(args.folder.glob('*.png'))
if not files:
    raise SystemExit('No frames in ' + str(args.folder))
font = ImageFont.truetype(str(Path(__file__).resolve().parents[1] / 'fonts/barlow/Barlow-Bold.ttf'), 20)
pictures = []
for file in files:
    picture = Image.open(file).convert('RGB')
    picture = picture.resize((args.width, round(args.width * picture.height / picture.width)), Image.LANCZOS)
    ImageDraw.Draw(picture).text((8, 4), file.stem, 'white', font, stroke_width=3, stroke_fill='black')
    pictures.append(picture)
rows = [pictures[i:i + args.columns] for i in range(0, len(pictures), args.columns)]
sheet = Image.new('RGB', (args.width * args.columns, sum(max(p.height for p in row) for row in rows)))
y = 0
for row in rows:
    for i, picture in enumerate(row):
        sheet.paste(picture, (i * args.width, y))
    y += max(p.height for p in row)
sheet.save(args.out, quality=88)
print(args.out, sheet.size)
