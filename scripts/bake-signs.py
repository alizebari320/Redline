#!/usr/bin/env python3
"""Draw the sign texts of world/signs.gd into world/signs.res, with their widths in
world/sign_metrics.gd. Run after changing the table. Needs Xvfb.

  bake-signs.py [--preview DIR]    also keep the picture as DIR/signs.png
"""
import argparse
from pathlib import Path
import shutil
import subprocess as sp
import tempfile

from sandbox import ROOT, copy_project, isolated_env

parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument('--preview', type=Path)
args = parser.parse_args()
with tempfile.TemporaryDirectory(prefix='redline-signs-') as box:
    game = Path(box) / 'game'
    copy_project(game, ('bake-signs.gd',))
    env = isolated_env(box)
    sp.run(['godot', '--headless', '--path', str(game), '--import'], env=env, capture_output=True, timeout=200)
    env['XDG_SESSION_TYPE'] = 'x11'
    made = sp.run(['xvfb-run', '-a', '-s', '-screen 0 640x360x24 +extension GLX', 'godot', '--path', str(game), '--display-driver', 'x11',
                   '--rendering-method', 'gl_compatibility', '--audio-driver', 'Dummy', '--script', 'res://scripts/bake-signs.gd', '--', box],
                  env=env, stdout=sp.PIPE, stderr=sp.STDOUT, text=True, timeout=600)
    lines = [line for line in made.stdout.splitlines() if line.startswith(('BAKED', 'ERROR', 'SCRIPT ERROR', '   at:'))]
    print('\n'.join(lines))
    if not any(line.startswith('BAKED') for line in lines) or 'no glyph' in made.stdout:
        raise SystemExit(made.stdout)
    for name in ('signs.res', 'sign_metrics.gd'):
        shutil.copy(Path(box) / name, ROOT / 'world' / name)
    if args.preview:
        args.preview.mkdir(parents=True, exist_ok=True)
        shutil.copy(Path(box) / 'signs.png', args.preview)
