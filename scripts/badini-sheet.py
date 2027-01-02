#!/usr/bin/env python3
"""Review the Badini texts in a spreadsheet instead of in core/badini_text.gd.

  badini-sheet.py export FILE.csv    write every text: English, Badini, Correction, Uncertain, Note
  badini-sheet.py import FILE.csv    put the corrections back into core/badini_text.gd

The sheet is UTF-8 with a mark at the start, so that Excel and Google Sheets show it properly. The
most visible texts come first. Uncertain and Note come from docs/badini-review.md, which also
explains the work to the reviewer. Only Correction is read back; empty means "fine as it is".

The sheet comes from outside and is not trusted: only texts that are in the game are changed, and only
their Badini side. A correction must keep the places for figures, names and buttons. What is refused
is listed with its line, and the exit code is then 1.
"""
import argparse
import csv
import io
from pathlib import Path
import re
import sys
import unicodedata

ROOT = Path(__file__).resolve().parents[1]
TEXTS = ROOT / 'core/badini_text.gd'
REVIEW = ROOT / 'docs/badini-review.md'
COLUMNS = ['English', 'Badini', 'Correction', 'Uncertain', 'Note']
LINE = re.compile(r'^\t"((?:[^"\\]|\\.)*)": "((?:[^"\\]|\\.)*)",$')
# Headings of core/badini_text.gd that are read first and last; the others keep their order between.
FIRST = ['Main menu and pages', 'Touch buttons', 'Touch buttons and tilt', 'Instruments', 'Pause, map and lists', 'Driving',
         'Settings: names and explanations', 'Settings: values', 'Text size, holding, steering side, Essentials', 'Menus: shared words',
         'Controls', 'Garage', 'Cars', 'Kinds of events', 'Driving: messages', 'Driver', 'Online']
LAST = ['Settings: explanations', 'Career: events', 'Career: story', 'Drivers', 'City jobs', 'Police radio', 'Places and streets']
# Letters and digits of other keyboards, and marks that cannot be seen.
LETTERS = {ord(a): b for a, b in zip('يىكھ\u00a0٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹', 'ییکه ' + '0123456789' * 2)}
LETTERS.update(dict.fromkeys([0x200b, 0x200c, 0x200d, 0x200e, 0x200f, *range(0x202a, 0x202f), *range(0x2066, 0x206a), 0xfeff]))
LARGEST = 8_000_000


def decode(quoted):
    return re.sub(r'\\(.)', lambda m: {'n': '\n', 't': '\t'}.get(m[1], m[1]), quoted)


def encode(text):
    return text.replace('\\', '\\\\').replace('"', '\\"')


def read_texts():
    """The lines of the file, and for each text {English: [line, Badini, heading]}."""
    lines = TEXTS.read_bytes().decode('utf-8').split('\n')
    texts, heading = {}, ''
    for i, line in enumerate(lines):
        if line.startswith('\t# '):
            heading = re.split(r'\. ', line[3:])[0]
        elif found := LINE.match(line):
            texts[decode(found[1])] = [i, decode(found[2]), heading]
    return lines, texts


def read_doubts():
    """Rows of the tables of uncertain choices: [names of the texts, chosen words, note]."""
    rows, inside = [], False
    for line in REVIEW.read_text('utf-8').splitlines():
        cells = [cell.strip() for cell in line.strip('|').split('|')] if line.startswith('|') else []
        if len(cells) != 4:
            inside = False
        elif cells[:2] == ['English', 'Chosen']:
            inside = True
        elif inside and not cells[0].startswith('---'):
            english = re.sub(r'\([^)]*\)', '', cells[0]).replace('"', '').lower()
            names = {name.strip(' .') for name in re.split(r'[,;/]', english) + [english]}
            chosen = {word.strip() for word in re.split(r'[،,;/]', cells[1])}
            rows.append([names, chosen, ' '.join(filter(None, [f'Or: {cells[2]}.' if cells[2] else '', cells[3]]))])
    return rows


def find_doubts(texts, rows):
    """{English: note} for the texts these rows speak about: the text itself, or a longer one with the word in it."""
    notes = {}
    for names, chosen, note in rows:
        exact = [key for key, (_, value, _) in texts.items() if value in chosen or key.lower().replace('{0}', 'x').rstrip('.') in names]
        words = '|'.join(re.escape(name).replace('…', '.*') for name in sorted(names))
        for key in exact or [key for key in texts if re.search(rf'(?<!\w)(?:{words})(?!\w)', key.lower())]:
            notes[key] = ' — '.join(filter(None, [notes.get(key), note]))
    return notes


def guard(text):
    """A space keeps a spreadsheet from running a text as a formula. Import takes it off."""
    return ' ' + text if text[:1] in tuple('=+-@') else text


def export(path):
    texts = read_texts()[1]
    notes = find_doubts(texts, read_doubts())

    def place(key):
        heading = texts[key][2]
        return (0, FIRST.index(heading)) if heading in FIRST else (2, LAST.index(heading)) if heading in LAST else (1, 0)

    with open(path, 'w', encoding='utf-8-sig', newline='') as file:
        sheet = csv.writer(file)
        sheet.writerow(COLUMNS)
        for key in sorted(texts, key=place): # texts of one heading stay in the order of the file
            sheet.writerow([guard(key), guard(texts[key][1]), '', 'yes' if key in notes else '', guard(notes.get(key, ''))])
    print(f'{len(texts)} texts written to {path}, {len(notes)} of them uncertain.')


def tidy(text):
    """What someone typed, with the letters of this file and without invisible marks."""
    text = unicodedata.normalize('NFC', text).replace('ه\u200c', 'ە')
    return text.translate(LETTERS).strip().removeprefix("'").strip()


def refuse(key, old, new):
    """Why a correction cannot be used, or ""."""
    if any(unicodedata.category(c)[0] == 'C' or c in '\u2028\u2029' for c in new): return 'it has a line break or a control character'
    if len(new) > max(40, 3 * len(old)): return 'it is far longer than the text it replaces'
    if 'ة' in new: return 'ة is not a letter of Badini'
    if not re.search('[\u0620-\u06ff]', new) and re.search('[\u0620-\u06ff]', old): return 'it has no Kurdish letter'
    wanted, given = re.findall(r'[#@]', key), re.findall(r'([#@])([1-9]?)', new)
    if sorted(wanted) != sorted(sign for sign, _ in given): return 'it needs as many # and @ as the English: ' + (' '.join(wanted) or 'none')
    numbers = [number for _, number in given if number]
    if numbers:
        if sorted(numbers) != [str(i + 1) for i in range(len(wanted))] or any(wanted[int(n) - 1] != sign for sign, n in given):
            return 'the numbers behind # and @ must name each place of the English once'
    elif [sign for sign, _ in given] != wanted: return '# and @ changed places; number them like #2 @1'
    places = re.findall(r'\{[^{}]*\}', key)
    if sorted(places) != sorted(re.findall(r'\{[^{}]*\}', new)) or any(new.count(c) != len(places) for c in '{}'):
        return 'it needs the same places for names: ' + (' '.join(places) or 'none')
    if re.findall(' {2,}', old) != re.findall(' {2,}', new): return 'keep the wide gaps between the parts'
    return ''


def read_sheet(path):
    """[line, row] for each row. Excel may save with other signs between the cells."""
    data = Path(path).read_bytes()
    if len(data) > LARGEST: raise SystemExit(f'{path} is too large for this sheet.')
    try: text = data.decode('utf-16' if data[:2] in (b'\xff\xfe', b'\xfe\xff') else 'utf-8-sig')
    except UnicodeDecodeError: raise SystemExit(f'{path} is not UTF-8. Save it as "CSV UTF-8".')
    for between in ',;\t':
        sheet = csv.reader(io.StringIO(text, newline=''), delimiter=between)
        try:
            head = [cell.strip() for cell in next(sheet, [])]
            if not {'English', 'Correction'} <= set(head): continue
            return [[sheet.line_num, dict(zip(head, row))] for row in sheet]
        except csv.Error as problem: raise SystemExit(f'{path}, line {sheet.line_num}: {problem}')
    raise SystemExit(f'{path} needs the columns English and Correction in its first line.')


def bring(path):
    lines, texts = read_texts()
    done, refused, longer, used = 0, [], [], {}
    for number, row in read_sheet(path):
        typed = row.get('English', '').strip()
        key = next((k for k in (typed, typed.removeprefix("'")) if k in texts), None)
        new, seen = tidy(row.get('Correction', '')), row.get('Badini', '').strip().removeprefix("'")
        say = lambda why: refused.append(f'line {number}, {typed[:60]!a}: {why}')
        if key is None:
            if typed or new: say('this English text is not in the game')
            continue
        at, old, _ = texts[key]
        if not new:
            if seen and seen != old and used.get(key) is None: say('the Badini column differs from the game; write changes into Correction')
            continue
        if key in used and used[key] != new:
            say('there is another correction for it further up')
            continue
        used[key] = new
        if new == old: continue
        why = refuse(key, old, new)
        if why:
            say(why)
            continue
        lines[at] = f'\t"{LINE.match(lines[at])[1]}": "{encode(new)}",'
        done += 1
        if len(new) > 1.3 * len(old) + 2: longer.append(key)
    if done:
        fresh = TEXTS.with_suffix('.tmp')
        fresh.write_bytes('\n'.join(lines).encode('utf-8'))
        fresh.replace(TEXTS)
    print(f'{done} texts corrected in core/badini_text.gd.')
    if longer: print('Clearly longer than before, look at them in the game: ' + ', '.join(f'{key[:40]!a}' for key in longer))
    for line in refused: print('REFUSED ' + line)
    if done: print('Now run: bash tests/run.sh badini')
    return 1 if refused else 0


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('action', choices=['export', 'import'])
    parser.add_argument('file')
    args = parser.parse_args()
    sys.exit(export(args.file) if args.action == 'export' else bring(args.file))
