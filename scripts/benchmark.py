"""Run the benchmark in an isolated copy (Linux). Uses a private Mutter compositor, or --xvfb.

  benchmark.py [--xvfb] [--method gl_compatibility|forward_plus] [--size 1920x1080] [--gpu 0|1]
               [--seconds 30] [--presets 1,2] [--csv results.csv]

--gpu 1 selects the discrete GPU on a hybrid laptop (DRI_PRIME plus the NVIDIA offload variables).
The CSV holds one row per scene: average, 1 % and 0.1 % low frame rates, frame times, script,
physics and render times on the CPU, GPU time where the driver reports it, draw calls, primitives,
video and main memory. Results from Xvfb use a software rasteriser and say nothing about real hardware.
"""
import argparse
from pathlib import Path
import os
import shutil
import subprocess as sp
import sys
import tempfile

HEADER = ('scene,renderer,resolution,scale,frames,fps_average,fps_1pct_low,fps_01pct_low,frame_ms_average,frame_ms_p50,'
          'frame_ms_p99,frame_ms_max,process_ms,physics_ms,render_cpu_ms,gpu_ms,draw_calls,primitives,objects,'
          'video_memory_mb,static_memory_mb,object_count,node_count')

from sandbox import copy_project, isolated_env


def run(args, project, env, timeout):
    result = sp.run(args, cwd=project, env=env, stdout=sp.PIPE, stderr=sp.STDOUT,
                    text=True, timeout=timeout)
    if result.returncode or 'ERROR:' in result.stdout:
        raise SystemExit(result.stdout)
    return result.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--xvfb', action='store_true')
    parser.add_argument('--method', default='gl_compatibility', choices=('gl_compatibility', 'forward_plus', 'mobile'))
    parser.add_argument('--size', default='1280x720')
    parser.add_argument('--gpu', default=os.getenv('DRI_PRIME', '0'))
    parser.add_argument('--seconds', type=float, default=4.0, help='measured time per scene')
    parser.add_argument('--presets', default='1,0,2,3', help='quality presets to drive with, 0 is the lowest')
    parser.add_argument('--warm-only', action='store_true', help='skip the start with empty caches')
    parser.add_argument('--csv', type=Path)
    args = parser.parse_args()
    godot = shutil.which(os.getenv('GODOT', 'godot'))
    if not godot:
        raise SystemExit('Set GODOT to the path to a Godot 4.8 executable.')
    with tempfile.TemporaryDirectory(prefix='redline-benchmark-') as tmp:
        project = Path(tmp) / 'project'
        copy_project(project, ('.gdignore', 'benchmark.gd'))
        env = isolated_env(tmp)
        env.update(XDG_SESSION_TYPE='x11' if args.xvfb else 'wayland', vblank_mode='0',
                   __GL_SYNC_TO_VBLANK='0', DRI_PRIME=args.gpu, REDLINE_BENCH_SIZE=args.size,
                   REDLINE_BENCH_SECONDS=str(args.seconds),
                   REDLINE_BENCH_PRESETS=args.presets)
        if args.gpu != '0':
            env.update(__NV_PRIME_RENDER_OFFLOAD='1', __GLX_VENDOR_LIBRARY_NAME='nvidia', __VK_LAYER_NV_optimus='NVIDIA_only')
        run([godot, '--headless', '--import'], project, env, 90)
        # Timestamp immediately before exec, excluding imports and compositor startup.
        launch = ('import os,sys,time\n'
                  'os.environ["REDLINE_BENCH_START"] = str(time.time())\n'
                  'os.execv(sys.argv[1], sys.argv[1:])')
        width, height = args.size.split('x')
        host = (['xvfb-run', '-a', '-s', f'-screen 0 {width}x{height}x24 +extension GLX'] if args.xvfb else
                ['dbus-run-session', '--', 'mutter', '--headless', '--wayland', '--virtual-monitor=2560x1600@240', '--'])
        for cache in ('cold', 'warm')[args.warm_only:]:
            output = run([*host, sys.executable, '-c', launch,
                          godot, '--display-driver', 'x11' if args.xvfb else 'wayland', '--rendering-method', args.method,
                          '--audio-driver', 'Dummy', '--resolution', args.size, '--disable-vsync',
                          '--verbose', '--script', 'res://scripts/benchmark.gd', '--', cache], project, env, 90 + 10 * args.seconds)
            if 'BENCH_PASS' not in output:
                raise SystemExit(output)
            rows = [line[4:] for line in output.splitlines() if line.startswith('CSV,')]
            if args.csv and rows:
                args.csv.write_text('\n'.join([HEADER, *rows]) + '\n')
                print(f'Wrote {args.csv}')
            for line in output.splitlines():
                if line.startswith(('Godot Engine', 'OpenGL', 'Vulkan', 'BENCH', 'WARNING:', 'Leaked instance:')):
                    print(line, flush=True)


if __name__ == '__main__':
    main()
