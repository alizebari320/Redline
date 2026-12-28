"""Run the 720p benchmark on Mesa in a private Mutter compositor (Linux)."""
import os
from pathlib import Path
import shutil
import subprocess as sp
import sys
import tempfile


def run(args, project, env, timeout):
    result = sp.run(args, cwd=project, env=env, stdout=sp.PIPE, stderr=sp.STDOUT,
                    text=True, timeout=timeout)
    if result.returncode or 'ERROR:' in result.stdout:
        raise SystemExit(result.stdout)
    return result.stdout


def main():
    source = Path(__file__).resolve().parents[1]
    godot = shutil.which(os.getenv('GODOT', 'godot'))
    if not godot:
        raise SystemExit('Set GODOT to the path to a Godot 4.8 executable.')
    with tempfile.TemporaryDirectory(prefix='redline-benchmark-') as tmp:
        project = Path(tmp) / 'project'
        (project / 'scripts').mkdir(parents=True)
        for path in [*source.glob('*.gd'), source / 'project.godot', source / 'main.tscn', source / 'icon.svg']:
            shutil.copy(path, project)
        shutil.copytree(source / 'fonts', project / 'fonts', ignore=shutil.ignore_patterns('*.import'))
        for name in ('.gdignore', 'benchmark.gd'):
            shutil.copy(source / 'scripts' / name, project / 'scripts')

        env = os.environ.copy()
        for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'WAYLAND_SOCKET', 'DBUS_SESSION_BUS_ADDRESS',
                    'XAUTHORITY', 'XDG_ACTIVATION_TOKEN'):
            env.pop(key, None)
        for key in ('HOME', 'XDG_RUNTIME_DIR', 'XDG_DATA_HOME', 'XDG_CONFIG_HOME',
                    'XDG_CACHE_HOME', 'XDG_STATE_HOME', 'TMPDIR'):
            folder = Path(tmp) / key
            folder.mkdir(mode=0o700)
            env[key] = str(folder)
        env.update(XDG_SESSION_TYPE='wayland', GIO_USE_VFS='local', NO_AT_BRIDGE='1',
                   vblank_mode='0', DRI_PRIME=env.get('DRI_PRIME', '0'))
        run([godot, '--headless', '--import'], project, env, 45)
        # Timestamp immediately before exec, excluding imports and compositor startup.
        launch = ('import os,sys,time\n'
                  'os.environ["REDLINE_BENCH_START"] = str(time.time())\n'
                  'os.execv(sys.argv[1], sys.argv[1:])')
        for cache in ('cold', 'warm'):
            output = run(['dbus-run-session', '--', 'mutter', '--headless', '--wayland',
                          '--virtual-monitor=1600x1000@240', '--', sys.executable, '-c', launch,
                          godot, '--display-driver', 'wayland', '--rendering-method', 'gl_compatibility',
                          '--audio-driver', 'Dummy', '--resolution', '1280x720', '--disable-vsync',
                          '--verbose', '--script', 'res://scripts/benchmark.gd', '--', cache], project, env, 65)
            if 'BENCH_PASS' not in output:
                raise SystemExit(output)
            for line in output.splitlines():
                if line.startswith(('Godot Engine', 'OpenGL', 'BENCH', 'WARNING:', 'Leaked instance:')):
                    print(line, flush=True)


if __name__ == '__main__':
    main()
