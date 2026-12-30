#!/usr/bin/env python3
"""Drive the real game in an isolated display and capture frames; never touch the player's save.

  check-render.py DEST [--backend wayland|x11|xvfb] [--method gl_compatibility|forward_plus|mobile]
                       [--shots NAME ...] [--size 1280x720] [--jobs N]

Without --shots, runs the full proof (scripts/render-proof.gd). With --shots, runs the named
scenes from scripts/shots.gd, each in its own engine, several at a time. "--shots list" lists them.
The wayland and x11 backends need Mutter and D-Bus; xvfb needs Xvfb and is the fallback.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import shutil
import subprocess as sp
import tempfile

from sandbox import copy_project, isolated_env

parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument('dest', type=Path)
parser.add_argument('backend_name', nargs='?', choices=('wayland', 'x11', 'xvfb'))
parser.add_argument('--backend', choices=('wayland', 'x11', 'xvfb'))
parser.add_argument('--method', default='gl_compatibility', choices=('gl_compatibility', 'forward_plus', 'mobile'))
parser.add_argument('--shots', nargs='+')
parser.add_argument('--trial', action='store_true', help='include the private, locally prepared cars')
parser.add_argument('--size', default='1280x720')
parser.add_argument('--jobs', type=int, default=2)
parser.add_argument('--timeout', type=int, default=280)
args = parser.parse_args()
backend = args.backend or args.backend_name or ('wayland' if shutil.which('mutter') else 'xvfb')
dest = args.dest.resolve()
dest.mkdir(parents=True, exist_ok=True)
editor = os.getenv('GODOT', 'godot')


def launch(sandbox, name, script, extra, limit):
    box = Path(sandbox) / f'redline-render-{name}'
    box.mkdir()
    env = isolated_env(box)
    command = [editor, '--verbose', '--path', str(Path(sandbox) / 'game'),
               '--display-driver', 'x11' if backend == 'xvfb' else backend, '--rendering-method', args.method,
               '--audio-driver', 'Dummy', '--resolution', args.size, '--disable-vsync', '--fixed-fps', '60',
               '--quit-after', str(limit), '--script', f'res://scripts/{script}', '--', str(dest), *extra]
    if backend == 'xvfb':
        width, height = args.size.split('x')
        env['XDG_SESSION_TYPE'] = 'x11'
        command = ['xvfb-run', '-a', '-s', f'-screen 0 {width}x{height}x24 +extension GLX', *command]
    else:
        env['XDG_SESSION_TYPE'] = 'wayland'
        command = ['dbus-run-session', '--', 'mutter', '--headless', '--wayland', '--virtual-monitor=1600x1000@60', '--', *command]
    result = sp.run(command, env=env, stdout=sp.PIPE, stderr=sp.STDOUT, text=True, timeout=args.timeout)
    log = dest / (f'{name}.log')
    log.write_text(result.stdout)
    failed = result.returncode or 'RENDER_PASS' not in result.stdout or 'ERROR:' in result.stdout or 'Leaked instance:' in result.stdout
    noise = ('libmutter-', 'dbus-daemon', 'Gdk-', 'Loading resource', 'REDLINE state', '   at:')
    shown = [line for line in result.stdout.splitlines() if line.startswith(('SHOT', 'RENDER', 'Engine mix', 'Saved', 'ASSERT', 'ERROR', 'SCRIPT ERROR', 'WARNING', 'NOTE'))
             or (failed and not line.startswith(noise))]
    print('\n'.join(shown[-60:] if failed else shown), flush=True)
    return f'{name}: see {log}' if failed else None


with tempfile.TemporaryDirectory(prefix='redline-render-') as sandbox:
    copy_project(Path(sandbox) / 'game', ('.gdignore', 'render-proof.gd', 'shots.gd'))
    if args.trial:
        from trial import install_trial
        install_trial(Path(sandbox) / 'game', making_atlas=args.shots == ['thumbnails'])
    # The scripts folder is hidden from exports, but must be visible to this copy.
    (Path(sandbox) / 'game/scripts/.gdignore').unlink()
    imported = sp.run([editor, '--headless', '--path', str(Path(sandbox) / 'game'), '--import'],
                      env=isolated_env(sandbox), capture_output=True, text=True, timeout=90)
    if imported.returncode or 'ERROR:' in imported.stdout + imported.stderr:
        raise SystemExit(imported.stdout + imported.stderr)
    if args.shots:
        with ThreadPoolExecutor(args.jobs) as pool:
            results = list(pool.map(lambda name: launch(sandbox, name, 'shots.gd', (name,), 4000), args.shots))
    else:
        results = [launch(sandbox, 'proof', 'render-proof.gd', (), 1300)]
    problems = [r for r in results if r]
    if problems:
        raise SystemExit('Render check failed. ' + '; '.join(problems))
