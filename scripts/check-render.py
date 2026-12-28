"""Exercise the project in an isolated Linux compositor; never touch the player's save."""
import os
import subprocess as sp
from pathlib import Path
import shutil
import sys
import tempfile

project=Path(__file__).resolve().parents[1]
dest=Path(sys.argv[1]).resolve()
backend=sys.argv[2] if len(sys.argv)>2 else 'wayland'
assert backend in ('wayland','x11')
dest.mkdir(parents=True,exist_ok=True)
with tempfile.TemporaryDirectory(prefix='redline-render-') as sandbox:
    env=os.environ.copy()
    for k in ('DISPLAY','WAYLAND_DISPLAY','WAYLAND_SOCKET','DBUS_SESSION_BUS_ADDRESS','XAUTHORITY','XDG_ACTIVATION_TOKEN'):
        env.pop(k,None)
    for k in ('HOME','XDG_RUNTIME_DIR','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME','XDG_STATE_HOME','TMPDIR'):
        path=Path(sandbox)/k
        path.mkdir(mode=0o700)
        env[k]=str(path)
    env.update(XDG_SESSION_TYPE='wayland',GIO_USE_VFS='local',NO_AT_BRIDGE='1')
    game=Path(sandbox)/'game'
    (game/'scripts').mkdir(parents=True)
    for source in [*project.glob('*.gd'),project/'project.godot',project/'main.tscn',project/'icon.svg']:
        shutil.copy(source,game)
    for name in ('.gdignore','render-proof.gd'):
        shutil.copy(project/'scripts'/name,game/'scripts')
    shutil.copytree(project/'fonts',game/'fonts',ignore=shutil.ignore_patterns('*.import'))
    editor=os.getenv('GODOT','godot')
    imported=sp.run([editor,'--headless','--import'],env=env,cwd=game,capture_output=True,text=True,timeout=45)
    if imported.returncode or 'ERROR:' in imported.stdout+imported.stderr:
        raise SystemExit(imported.stdout+imported.stderr)
    args=['dbus-run-session','--','mutter','--headless','--wayland','--virtual-monitor=1600x1000@60','--',
          editor,'--verbose','--display-driver',backend,'--rendering-method','gl_compatibility',
          '--audio-driver','Dummy','--resolution','1280x720','--disable-vsync','--fixed-fps','60','--quit-after','1300',
          '--script','res://scripts/render-proof.gd','--',str(dest)]
    result=sp.run(args,env=env,cwd=game,stdout=sp.PIPE,stderr=sp.STDOUT,text=True,timeout=150)
    (dest/'run.log').write_text(result.stdout)
    print('\n'.join(line for line in result.stdout.splitlines() if not line.startswith(('libmutter-','dbus-daemon','Gdk-')))[-4000:])
    if result.returncode or 'RENDER_PASS 18' not in result.stdout or 'ERROR:' in result.stdout or 'Leaked instance:' in result.stdout:
        raise SystemExit('Renderer test failed. Full output: '+str(dest/'run.log'))
