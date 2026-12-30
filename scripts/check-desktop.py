"""Drive an exported executable with native input on a private Mutter desktop."""
import json
import os
from pathlib import Path
import selectors
import signal
import struct
import subprocess as sp
import sys
import tempfile
import time


def isolated(exe, backend):
    with tempfile.TemporaryDirectory(prefix='redline-desktop-') as folder:
        root = Path(folder)
        env = os.environ.copy()
        for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'WAYLAND_SOCKET', 'DBUS_SESSION_BUS_ADDRESS',
                    'XAUTHORITY', 'XDG_ACTIVATION_TOKEN'):
            env.pop(key, None)
        for key in ('HOME', 'TMPDIR', 'XDG_DATA_HOME', 'XDG_CONFIG_HOME', 'XDG_CACHE_HOME',
                    'XDG_STATE_HOME', 'XDG_RUNTIME_DIR'):
            path = root / key
            path.mkdir(mode=0o700)
            env[key] = str(path)
        env.update(XDG_SESSION_TYPE='wayland', GIO_USE_VFS='local', NO_AT_BRIDGE='1',
                   REDLINE_DESKTOP_ROOT=folder, PYTHONUNBUFFERED='1')
        args = ['dbus-run-session', '--', 'mutter', '--headless', '--wayland',
                '--virtual-monitor=1600x1000@60', '--', sys.executable, str(Path(__file__).resolve()),
                str(exe), backend]
        result = sp.run(args, cwd=root, env=env, capture_output=True, text=True, timeout=100)
        if result.returncode or not (root / 'passed').is_file():
            raise SystemExit(result.stdout[-2800:] + result.stderr[-1800:])
        print(result.stdout.strip())


def exercise(exe, backend):
    from gi.repository import Gio, GLib
    root = Path(os.environ['REDLINE_DESKTOP_ROOT'])
    if not root.name.startswith('redline-desktop-') or Path(os.environ['XDG_RUNTIME_DIR']) != root / 'XDG_RUNTIME_DIR':
        raise SystemExit('Test requires a private desktop.')
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    dest = 'org.gnome.Mutter.RemoteDesktop'

    def call(path, interface, method, args=None):
        return bus.call_sync(dest, path, interface, method, args, None, Gio.DBusCallFlags.NONE, 5000, None).unpack()

    session, = call('/org/gnome/Mutter/RemoteDesktop', dest, 'CreateSession')

    def notify(method, args=None):
        call(session, dest + '.Session', method, args)

    def key(code, pressed):
        notify('NotifyKeyboardKeycode', GLib.Variant('(ub)', (code, pressed)))

    def tap(code):
        key(code, True)
        time.sleep(0.05)
        key(code, False)

    notify('Start')
    # The virtual keyboard appears on its first input. Create it before the
    # game gets focus so Mutter can deliver the first real menu selection.
    notify('NotifyPointerMotionRelative', GLib.Variant('(dd)', (1.0, 1.0)))
    tap(42)
    # Exported Godot builds buffer stdout when connected to a pipe. Flush each
    # state transition before the test sends the next compositor key event.
    args = ['stdbuf', '-oL', str(exe), '--verbose', '--print-fps', '--display-driver', backend,
            '--audio-driver', 'Dummy', '--accessibility', 'disabled', '--resolution', '1280x720']
    log = bytearray()
    pending = bytearray()
    proc = sp.Popen(args, stdout=sp.PIPE, stderr=sp.STDOUT, bufsize=0, start_new_session=True)
    events = selectors.DefaultSelector()
    events.register(proc.stdout, selectors.EVENT_READ)

    def expect(text):
        token = text.encode()
        deadline = time.monotonic() + 30
        while token not in pending:
            if not events.select(max(0, deadline - time.monotonic())):
                raise AssertionError('Timed out waiting for ' + text)
            data = proc.stdout.read(16384)
            if not data:
                raise AssertionError('Game closed before ' + text)
            pending.extend(data)
            log.extend(data)
        del pending[:pending.index(token) + len(token)]

    try:
        expect('REDLINE state: menu')
        expect('FPS:')
        tap(28)  # Enter -> Free drive
        expect('REDLINE state: drive')
        key(17, True)  # W and Shift, held together in real time.
        key(42, True)
        time.sleep(1.85)
        key(42, False)
        key(17, False)
        tap(25)  # P
        expect('REDLINE state: photo')
        tap(28)
        expect('REDLINE photo saved')
        tap(25)
        expect('REDLINE state: drive')
        tap(50)  # M, Down twice selects North pass
        expect('REDLINE state: map')
        tap(108)
        tap(108)
        tap(28)
        tap(50)
        expect('REDLINE state: drive')
        tap(1)
        expect('REDLINE state: pause')
        tap(103)  # Up wraps to Quit game
        tap(28)
        expect('"dialog":true')
        tap(106)  # Right moves from Cancel to Quit.
        tap(28)
        log.extend(proc.communicate(timeout=10)[0])
        assert proc.returncode == 0 and b'ERROR:' not in log
        profile = root / 'XDG_DATA_HOME/redline-midnight-rush'
        save = json.loads((profile / 'driver.json').read_text())
        assert save['max_speed'] > 10 and save['distance'] > 1 and save['pos'][1] < 264, save
        assert save['waypoint'][1] < -480, save
        photo, = (profile / 'photos').glob('*.png')
        with photo.open('rb') as source:
            header = source.read(24)
        assert header.startswith(b'\x89PNG\r\n\x1a\n') and struct.unpack('>II', header[16:24]) == (1280, 720)
        assert photo.stat().st_size > 20000
        print(f"PASS {backend}: {save['distance']:.1f} m, {save['max_speed']:.1f} km/h, "
              f"1280x720 photo ({photo.stat().st_size} bytes), GPS saved, menu quit")
        for line in log.decode(errors='replace').splitlines():
            if 'Using Device:' in line or 'ObjectDB' in line:
                print(line)
        (root / 'passed').touch()
    except Exception:
        print(log.decode(errors='replace')[-2600:])
        raise
    finally:
        events.close()
        if proc.poll() is None:
            os.killpg(proc.pid, signal.SIGTERM)
            proc.wait(timeout=5)
        notify('Stop')


if __name__ == '__main__':
    if len(sys.argv) != 3 or sys.argv[2] not in ('x11', 'wayland'):
        raise SystemExit('Usage: python3 scripts/check-desktop.py /path/to/redline wayland|x11')
    run = exercise if os.environ.get('REDLINE_DESKTOP_ROOT') else isolated
    run(Path(sys.argv[1]).resolve(strict=True), sys.argv[2])
