"""Shared helpers: copy the project into a throwaway folder and isolate its user data."""
import os
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[1]
_SKIP_TOP = {line[2:] for line in (ROOT / 'scripts/project-exclude.txt').read_text().split() if '*' not in line}


def copy_project(dest, scripts=()):
    """Copy every runtime file, including subfolders, plus the named development scripts."""
    def ignore(folder, names):
        if Path(folder).resolve() == ROOT:
            return [n for n in names if n in _SKIP_TOP or n.endswith('.md')]
        return [n for n in names if n.endswith('.import') and n != 'series.png.import']
    shutil.copytree(ROOT, dest, ignore=ignore, dirs_exist_ok=True)
    (Path(dest) / 'scripts').mkdir(exist_ok=True)
    for name in scripts:
        shutil.copy(ROOT / 'scripts' / name, Path(dest) / 'scripts')


def isolated_env(folder):
    """Private profile, caches and temporary files. Never touch the player's save."""
    env = os.environ.copy()
    for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'WAYLAND_SOCKET', 'DBUS_SESSION_BUS_ADDRESS',
                'XAUTHORITY', 'XDG_ACTIVATION_TOKEN'):
        env.pop(key, None)
    for key in ('HOME', 'XDG_RUNTIME_DIR', 'XDG_DATA_HOME', 'XDG_CONFIG_HOME',
                'XDG_CACHE_HOME', 'XDG_STATE_HOME', 'TMPDIR'):
        path = Path(folder) / key
        path.mkdir(mode=0o700, exist_ok=True)
        env[key] = str(path)
    # An existing file stops the editor from generating an Android key with Java on every import.
    keys = Path(folder) / 'XDG_DATA_HOME/godot/keystores'
    keys.mkdir(parents=True, exist_ok=True)
    (keys / 'debug.keystore').touch()
    env.update(GIO_USE_VFS='local', NO_AT_BRIDGE='1')
    return env
