#!/usr/bin/env python3
"""Play unattended for a long time in accelerated game time, with private user data.

  stress.py [--minutes 30] [--seed 1] [--xvfb]

Runs every mode with restarts, traffic, weather, cameras, maximum police heat, the garage,
menus, saving, online sessions on 127.0.0.1, replays and photo mode in rounds. Prints memory
and object counts after each round and fails on engine errors, non-finite states or steady
growth. Headless by default; --xvfb renders in software, which is slow but counts video memory.
"""
import argparse
import os
import shutil
import subprocess as sp
import sys
import tempfile
from pathlib import Path

from sandbox import copy_project, isolated_env

parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument('--minutes', type=float, default=30, help='minutes of game time')
parser.add_argument('--seed', type=int, default=1)
parser.add_argument('--xvfb', action='store_true')
args = parser.parse_args()
godot = shutil.which(os.getenv('GODOT', 'godot'))
if not godot:
    sys.exit('Set GODOT to the path to a Godot 4.8 executable.')

with tempfile.TemporaryDirectory(prefix='redline-stress-') as tmp:
    project = Path(tmp) / 'project'
    copy_project(project, ('stress.gd',))
    env = isolated_env(tmp)
    env.update(REDLINE_STRESS=str(args.minutes), REDLINE_STRESS_SEED=str(args.seed))
    sp.run([godot, '--headless', '--path', project, '--import'], env=env, check=True, stdout=sp.DEVNULL, stderr=sp.DEVNULL, timeout=120)
    host = ['xvfb-run', '-a', '-s', '-screen 0 640x360x24 +extension GLX'] if args.xvfb else []
    display = ['--display-driver', 'x11', '--rendering-method', 'gl_compatibility', '--resolution', '640x360'] if args.xvfb else ['--headless']
    process = sp.Popen([*host, 'stdbuf', '-oL', godot, *display, '--audio-driver', 'Dummy', '--fixed-fps', '60', '--disable-vsync', '--path', project,
                        '--script', 'res://scripts/stress.gd'], env=env, stdout=sp.PIPE, stderr=sp.STDOUT, text=True)
    passed, errors, detail = False, 0, 0
    try:
        for line in process.stdout:
            passed |= line.startswith('STRESS_PASS')
            if 'ERROR:' in line or 'leaked' in line:
                errors += 1
                detail = 5
            if line.startswith('STRESS') or (detail > 0 and errors <= 10):
                print(line, end='', flush=True)
            detail -= 1
        code = process.wait()
    finally:
        if process.poll() is None:
            process.terminate()
            process.wait()
if errors:
    print(f'{errors} engine errors')
sys.exit(0 if passed and code == 0 and not errors else 1)
