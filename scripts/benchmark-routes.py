#!/usr/bin/env python3
"""Measure fixed drives in an isolated copy of the game (Linux), and compare two results.

  benchmark-routes.py --json OUT.json [--csv OUT.csv] [--routes NAME,NAME] [--preset 0..3]
                      [--desktop] [--fps 60|30] [--stretch 1.0] [--allocations] [--xvfb] [--root DIR]
  benchmark-routes.py --compare BEFORE.json AFTER.json

Routes: old_city (busiest traffic and crowd), bazaar, coast, race, chase (heat 5), night_rain,
top_speed (342 km/h), cockpit, map (opened and closed), loop (six laps, for memory growth).

By default there is no picture: the engine runs headless in real time and the script measures
what the main thread does in each picture, in microseconds: game code, scene changes and
freeing. Time during which other programs had the processor is left out. "low1" is the rate
at which the slowest 1 % of pictures could follow each other if nothing but this work existed.
--allocations counts memory allocations of the main thread instead (needs a C compiler).
--xvfb draws ten places of each route with a software renderer and counts draw calls,
primitives and video memory; it says nothing about the speed of a graphics chip.
A phone is assumed (mobile presets, touch controls); --desktop measures the desktop game.
--root measures another checkout with the scripts of this one.

--repeat N drives everything N times. Each number is then the median of the runs, and "steady"
is made of the quickest run of each picture: the car passes the same place at the same moment
each time, so a disturbance by other programs rarely survives, while work that the game does
there always does. Use at least 3 on a busy machine.
--also FILE:FUNCTION,... times more functions; --slowest prints the slowest pictures of
"steady" with what took the time. Together they show where a spike comes from.

None of these are frame rates of a real phone. They show whether a change made the work
smaller, with the same command before and after.
"""
import argparse
import csv
import json
import math
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess as sp
import sys
import tempfile

import sandbox

HERE = Path(__file__).resolve().parent
OWN = ('benchmark_routes.gd', 'meter.gd')
# file, function, label, whether to take off the time other programs had the processor
PARTS = [
    ('drive.gd', 'step', 'car', False), ('traffic.gd', 'step', 'traffic', True),
    ('police/force.gd', 'step', 'traffic: police', False), ('events.gd', 'step', 'race', False),
    ('climate.gd', 'step', 'climate', False), ('navigation.gd', 'step', 'gps', False),
    ('camera_rig.gd', 'drive', 'camera', False), ('effects.gd', 'step', 'effects', False),
    ('main.gd', '_update_hud', 'hud data', False), ('hud.gd', '_draw', 'draw hud', True),
    ('mobile/touch.gd', '_paint', 'draw touch', False), ('interface.gd', '_draw', 'draw menu', True),
]
LOOPS = {'module.drive_step(dt)': 'BenchMeter.drive(module, dt)', 'module.frame(dt)': 'BenchMeter.frame(module, dt)',
         'module.hud(state)': 'BenchMeter.hud(module, state)'}


def instrument(project, also=()):
    """Add a stopwatch to the copy. A part that is not found is reported, not measured."""
    missing = []
    parts = PARTS + [(*part.split(':'), part, True) for part in also if part]
    for name, function, label, exact in parts:
        path = project / name
        text = path.read_text() if path.exists() else ''
        found = re.search(rf'^func {function}\((.*?)\)( -> \w+)?:', text, re.M)
        if not found:
            missing.append(f'{name}:{function}')
            continue
        names = ', '.join(re.split(r'[:=]', part)[0].strip() for part in found[1].split(',') if part.strip())
        kind = found[2] or ''
        gives = kind != ' -> void' and kind or not kind and re.search(r'^\treturn \S', text[found.end():text.find('\nfunc ', found.end())], re.M)
        begin, end = ('begin_exact', 'end_exact') if exact else ('begin', 'end')
        text = text[:found.start()] + f'func _bench_{function}({found[1]}){kind}:' + text[found.end():]
        text += (f'\n\nfunc {function}({found[1]}){kind}:\n\tvar bench_from = BenchMeter.{begin}()\n'
                 f'\t{"var bench_out = " if gives else ""}_bench_{function}({names})\n\tBenchMeter.{end}("{label}", bench_from)\n'
                 + ('\treturn bench_out\n' if gives else ''))
        path.write_text(text)
    main = project / 'main.gd'
    text = main.read_text()
    for call, timed in LOOPS.items():
        if call not in text:
            missing.append(call)
        text = text.replace(call, timed)
    main.write_text(text)
    for name in {part[0] for part in parts}:
        path = project / name
        if path.exists() and 'BenchMeter.' in path.read_text():
            path.write_text(path.read_text() + '\n\nconst BenchMeter = preload("res://scripts/meter.gd")\n')
    return missing


def spread(values):
    values = sorted(values)
    if not values:
        return {}
    few = max(1, round(len(values) * 0.01))
    pick = lambda part: values[max(0, math.ceil(len(values) * part) - 1)]
    return {'mean': sum(values) / len(values), 'p50': pick(0.5), 'p95': pick(0.95), 'p99': pick(0.99), 'max': values[-1], 'worst1': sum(values[-few:]) / few}


def middle(values):
    """The median of the runs, for numbers anywhere inside nested results."""
    if isinstance(values[0], dict):
        return {key: middle([value[key] for value in values if key in value]) for key in values[0]}
    if isinstance(values[0], list):
        return [middle(list(group)) for group in zip(*values)]
    return statistics.median(values) if isinstance(values[0], (int, float)) else values[0]


def merge(runs, slowest):
    taken = [{name: route.pop('pictures', None) for name, route in run['routes'].items()} for run in runs]
    result = middle(runs)
    for name, route in result['routes'].items():
        pictures = [run[name] for run in taken if run.get(name)]
        if not pictures:
            continue
        quickest = [min(range(len(pictures)), key=lambda run: pictures[run]['total'][i]) for i in range(min(len(run['total']) for run in pictures))]
        steady = [pictures[run]['total'][i] for i, run in enumerate(quickest)]
        route['steady'] = spread(steady)
        route['late'] = max(run['routes'][name]['late'] for run in runs)
        route['slowest'] = []
        for i in sorted(range(len(steady)), key=lambda i: -steady[i])[:6]:
            parts = {part: values[i] for part, values in pictures[quickest[i]].items() if part != 'total'}
            route['slowest'].append({'picture': i, 'total': steady[i], 'parts': dict(sorted(parts.items(), key=lambda part: -part[1])[:9])})
            if slowest:
                print(f'{name} picture {i}: {steady[i]:.0f} us ', ', '.join(f'{part} {value:.0f}' for part, value in route['slowest'][-1]['parts'].items()))
    return result


def measure(args):
    runs = []
    for i in range(args.repeat):
        if args.repeat > 1:
            print(f'Run {i + 1} of {args.repeat}', flush=True)
        runs.append(measure_once(args))
    result = merge(runs, args.slowest)
    revision = sp.run(['git', '-C', str(args.root or HERE.parent), 'describe', '--always', '--dirty'], capture_output=True, text=True).stdout.strip()
    result['what'] = {'revision': revision, 'kind': 'software renderer' if args.xvfb else 'headless processor time', 'runs': args.repeat,
                      'unit': 'allocations' if args.allocations else 'us', 'preset': args.preset, 'phone': not args.desktop, 'fps': args.fps}
    return result


def measure_once(args):
    godot = shutil.which(os.getenv('GODOT', 'godot'))
    if not godot:
        sys.exit('Set GODOT to the path to a Godot 4.8 executable.')
    if args.root:
        sandbox.ROOT = args.root.resolve()
    with tempfile.TemporaryDirectory(prefix='redline-routes-') as tmp:
        project = Path(tmp) / 'project'
        sandbox.copy_project(project)
        for name in OWN:
            shutil.copy(HERE / name, project / 'scripts')
        missing = instrument(project, args.also.split(','))
        if missing:
            print('Not measured separately:', ', '.join(missing))
        env = sandbox.isolated_env(tmp)
        out = Path(tmp) / 'out.json'
        env.update(REDLINE_BENCH_OUT=str(out), REDLINE_BENCH_KIND='draw' if args.xvfb else 'cpu', REDLINE_BENCH_ROUTES=args.routes,
                   REDLINE_BENCH_PRESET=str(args.preset), REDLINE_BENCH_PHONE=str(int(not args.desktop)),
                   REDLINE_BENCH_FPS=str(args.fps), REDLINE_BENCH_STRETCH=str(args.stretch), vblank_mode='0')
        sp.run([godot, '--headless', '--path', project, '--import'], env=env, check=True, stdout=sp.DEVNULL, stderr=sp.DEVNULL, timeout=180)
        if args.allocations:
            library = Path(tmp) / 'meter.so'
            sp.run([shutil.which('cc') or sys.exit('--allocations needs a C compiler.'), '-O2', '-shared', '-fPIC', '-o', library, HERE / 'meter_alloc.c'], check=True)
            total = Path(tmp) / 'total'
            total.write_bytes(bytes(16))
            env.update(REDLINE_BENCH_ALLOC=str(total))
        if args.shots:
            args.shots.mkdir(parents=True, exist_ok=True)
            env.update(REDLINE_BENCH_SHOTS=str(args.shots.resolve()))
        host = []
        display = ['--headless']
        if args.xvfb:
            width, height = args.size.split('x')
            env['XDG_SESSION_TYPE'] = 'x11'
            host = ['xvfb-run', '-a', '-s', f'-screen 0 {width}x{height}x24 +extension GLX']
            display = ['--display-driver', 'x11', '--rendering-method', 'gl_compatibility', '--resolution', args.size]
        preload = [f'LD_PRELOAD={library}'] if args.allocations else []
        process = sp.Popen([*host, 'env', *preload, 'stdbuf', '-oL', godot, *display, '--audio-driver', 'Dummy', '--fixed-fps', str(args.fps), '--disable-vsync',
                            '--path', project, '--script', 'res://scripts/benchmark_routes.gd'], env=env, stdout=sp.PIPE, stderr=sp.STDOUT, text=True)
        passed, bad = False, 0
        try:
            for line in process.stdout:
                passed |= line.startswith('BENCH_PASS')
                if 'ERROR:' in line:
                    bad = 6
                if line.startswith(('ROUTE', 'LAP', 'LOAD')) or bad > 0:
                    print(line, end='', flush=True)
                bad -= 1
            process.wait(60)
        finally:
            if process.poll() is None:
                process.terminate()
                process.wait()
        if not passed or not out.exists():
            sys.exit('The benchmark did not finish.')
        return json.loads(out.read_text())


def rows(result):
    """One flat row for each route."""
    for name, route in result['routes'].items():
        row = {'route': name}
        if 'total' in route:
            row.update({'frames': route['frames'], 'low1_fps': route['low1_fps']})
            for part, values in (('total', route['total']), ('steady', route['steady']), *sorted(route['systems'].items())):
                row.update({f'{part} {key}': value for key, value in values.items()})
            row.update({'late': route['late'], 'longest_upload_us': route['longest_upload'], 'squares': route['squares'],
                        'full_ahead_least': route.get('full_ahead', {}).get('least', ''), 'any_ahead_least': route.get('any_ahead', {}).get('least', ''),
                        **{f'end {key}': value for key, value in route['end'].items()}})
        else:
            row.update({f'{kind} {key}': value for kind in ('mean', 'peak') for key, value in route[kind].items()})
        yield row


def compare(before, after):
    a, b = (json.loads(path.read_text()) for path in (before, after))
    print(f'Before: {a["what"]}\nAfter:  {b["what"]}\n')

    def change(x, y):
        return f'{x:,.0f} → {y:,.0f} ({(y - x) / x * 100:+.0f} %)' if x else f'{x:,.0f} → {y:,.0f}'
    shared = [name for name in a['routes'] if name in b['routes']]
    if shared and 'total' in a['routes'][shared[0]]:
        print('| Route | mean | p50 | p95 | p99 | slowest 1 % | steady p99 | steady max | late | full road ahead, least |\n|' + '---|' * 10)
        for name in shared:
            x, y = a['routes'][name], b['routes'][name]
            cells = [change(x['total'][key], y['total'][key]) for key in ('mean', 'p50', 'p95', 'p99', 'worst1')]
            # Results from before --repeat existed have no "steady".
            cells += [change(x['steady'][key], y['steady'][key]) if 'steady' in x and 'steady' in y else '–' for key in ('p99', 'max')]
            ahead = [r.get('full_ahead', {}).get('least', 0) for r in (x, y)]
            print(f'| {name} | {" | ".join(cells)} | {x["late"]} → {y["late"]} | {ahead[0]:.0f} → {ahead[1]:.0f} m |')
        print()
        parts = {}
        for name in shared:
            for side, result in enumerate((a, b)):
                for part, values in result['routes'][name]['systems'].items():
                    parts.setdefault(part, {}).setdefault(name, [0, 0])[side] = values['mean']
        print('| Part (mean) | ' + ' | '.join(shared) + ' |\n|' + '---|' * (1 + len(shared)))
        for part, values in sorted(parts.items(), key=lambda item: -max(v[0] for v in item[1].values())):
            if max(max(v) for v in values.values()) >= 15:
                print(f'| {part} | ' + ' | '.join('{:.0f} → {:.0f}'.format(*values.get(name, (0, 0))) for name in shared) + ' |')
    elif shared:
        keys = ('draw_calls', 'primitives', 'drawn', 'video_mb', 'texture_mb', 'buffer_mb')
        print('| Route | ' + ' | '.join(keys) + ' |\n|' + '---|' * (1 + len(keys)))
        for name in shared:
            print(f'| {name} | ' + ' | '.join(change(a['routes'][name]['mean'][key], b['routes'][name]['mean'][key]) for key in keys) + ' |')
    for side, result in (('Before', a), ('After', b)):
        load = result['load']
        print(f'\n{side}: menu after {load["to_menu_ms"]:.0f} ms, map plan {load["plan_left_ms"]:.0f} ms more, first drive {load["first_drive_ms"]:.0f} ms, {load["memory_mb"]:.1f} MB', end='')
        if result.get('laps'):
            print('; laps ' + ', '.join(f'{lap["memory_mb"]:.2f}' for lap in result['laps']) + ' MB, objects '
                  + ', '.join(f'{lap["objects"]:.0f}' for lap in result['laps']), end='')
    print()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--json', type=Path)
    parser.add_argument('--csv', type=Path)
    parser.add_argument('--routes', default='')
    parser.add_argument('--preset', type=int, default=0, choices=range(4))
    parser.add_argument('--desktop', action='store_true')
    parser.add_argument('--fps', type=int, default=60, choices=(60, 30))
    parser.add_argument('--stretch', type=float, default=1.0, help='longer or shorter routes')
    parser.add_argument('--allocations', action='store_true')
    parser.add_argument('--xvfb', action='store_true')
    parser.add_argument('--size', default='800x360')
    parser.add_argument('--shots', type=Path, help='with --xvfb: save the pictures here')
    parser.add_argument('--root', type=Path)
    parser.add_argument('--also', default='', help='FILE:FUNCTION,... to time as well')
    parser.add_argument('--slowest', action='store_true')
    parser.add_argument('--repeat', type=int, default=1)
    parser.add_argument('--compare', type=Path, nargs=2)
    args = parser.parse_args()
    if args.compare:
        compare(*args.compare)
        return
    result = measure(args)
    if args.json:
        args.json.write_text(json.dumps(result, indent=1))
    if args.csv:
        table = list(rows(result))
        fields = list(dict.fromkeys(key for row in table for key in row))
        with args.csv.open('w', newline='') as file:
            writer = csv.DictWriter(file, fields)
            writer.writeheader()
            writer.writerows(table)


if __name__ == '__main__':
    main()
