#!/usr/bin/env python3
"""Run the dedicated server and several players as separate processes on 127.0.0.1.

Checks joining, driving, a wrong password, a hard kill with automatic reconnection,
a taken port and a clean stop by signal. Uses a private copy and private user data.
"""
import argparse
import json
from pathlib import Path
import signal
import socket
import subprocess
import sys
import tempfile
import time

from sandbox import copy_project, isolated_env

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--players', type=int, default=3)
parser.add_argument('--package', type=Path, help='test this unpacked server package instead of the checkout')
args = parser.parse_args()

failures = 0


def check(ok, text):
    global failures
    failures += not ok
    print(('ok    ' if ok else 'FAIL  ') + text, flush=True)


with tempfile.TemporaryDirectory(prefix='redline-server-check-') as folder:
    folder = Path(folder)
    env = isolated_env(folder)
    game = folder / 'game'
    copy_project(game, ['server_bot.gd'])
    subprocess.run(['godot', '--headless', '--path', game, '--import'], env=env, check=True, capture_output=True, timeout=90)
    launcher = (args.package.resolve() if args.package else game / 'server') / 'redline-server'
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(('127.0.0.1', 0))
        port = probe.getsockname()[1]
    (folder / 'server.cfg').write_text(f'port = {port}\npassword = pw\nname = Check\nlog = server.log\n')
    running = []

    def serve():
        out = open(folder / 'server.out', 'a+')
        start = out.seek(0, 2)
        p = subprocess.Popen([launcher, '--config', 'server.cfg'], cwd=folder, env=env, stdin=subprocess.DEVNULL, stdout=out, stderr=out)
        running.append(p)
        for _ in range(200):
            time.sleep(0.1)
            if 'Listening on' in (folder / 'server.out').read_text()[start:]:
                return p
            if p.poll() is not None:
                break
        print((folder / 'server.out').read_text())
        sys.exit('FAIL  the server did not start')

    def bot(name, seconds, password='pw'):
        p = subprocess.Popen(['godot', '--headless', '--path', game, '--script', 'res://scripts/server_bot.gd', '--', str(port), name, str(seconds), password],
                             env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        running.append(p)
        return p

    def answer(p):
        text = p.communicate(timeout=60)[0]
        line = next((l for l in text.splitlines() if l.startswith('BOT {')), None)
        if line is None or 'ERROR' in text:
            print(text)
        return (json.loads(line[4:]) if line else {}), text

    try:
        server = serve()
        check(True, 'the server starts through its launcher')
        second = subprocess.run([launcher, '--config', 'server.cfg'], cwd=folder, env=env, capture_output=True, text=True, timeout=30)
        check(second.returncode == 1 and 'Is another server running' in second.stderr, 'a second server on the same port explains itself')

        bots = [bot(f'Bot{i}', 20) for i in range(args.players)]
        wrong = bot('Wrong', 8, 'no')
        time.sleep(9)
        # Kill the engine itself, as a crash would.
        child = subprocess.run(['pgrep', '-P', str(server.pid)], capture_output=True, text=True).stdout.split()
        for pid in child:
            subprocess.run(['kill', '-9', pid])
        server.wait(timeout=10)
        check(server.returncode == 137, f'the launcher reports a crash (exit {server.returncode})')
        server = serve()
        results = [answer(p)[0] for p in bots]
        for r in results:
            print('      ', r)
        check(all(r.get('joins', 0) >= 2 and r['online'] for r in results), 'every player comes back after the server crashed')
        check(all(r.get('seen', 0) == args.players - 1 for r in results), 'every player sees all others')
        check(all(r.get('meters', 0) > 30 for r in results), 'every player drives')
        check('password' in answer(wrong)[1], 'a wrong password is refused')

        last = bot('Last', 60)
        time.sleep(5)
        began = time.time()
        server.send_signal(signal.SIGTERM)
        code = server.wait(timeout=15)
        text = answer(last)[1]
        check(code == 0 and time.time() - began < 5, f'SIGTERM stops the server cleanly (exit {code})')
        check('The server is closing' in text, 'players are told')
        log = (folder / 'server.log').read_text()
        check(log.rstrip().endswith('Stopped') and 'joined' in log, 'the log file is complete')
        check(not list(Path(env['TMPDIR']).glob('redline-server.*')), 'no temporary files are left')
        check('ERROR' not in (folder / 'server.out').read_text(), 'no engine errors')
    finally:
        for p in running:
            if p.poll() is None:
                p.terminate()
                try:
                    p.wait(10)
                except subprocess.TimeoutExpired:
                    p.kill()
    if failures:
        print((folder / 'server.out').read_text()[-3000:])
print('SERVER_PASS' if not failures else f'{failures} checks failed')
sys.exit(failures > 0)
