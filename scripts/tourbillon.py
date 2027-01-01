"""Build an isolated Godot preview using the owner's prepared Tourbillon ZIP.

Usage: python3 scripts/tourbillon.py STARTER.zip NEW_DIRECTORY
Requires Godot 4.8 and NumPy. No downloads or source project changes.
"""
import argparse
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
from zipfile import ZipFile

import numpy as np

from sandbox import ROOT, copy_project, isolated_env

# Four selectable mesh budgets. Positions come from the prepared wheel pivots.
LEVELS = ['distant', 'drive', 'mobile', 'desktop']
LIVERY = {'PaintPrimary': (1, 0), 'PaintSecondary': (1, 1), 'Glass': (2, 0),
          'LampFront': (6, 5), 'LampRear': (4, 0), 'TrimMetal': (3, 0),
          'RimFar': (3, 3), 'Alloy': (3, 3), 'WheelFinish': (3, 3), 'BrakeCaliper': (0, 4)}
SPEC = dict(id='tourbillon', title='Bugatti Tourbillon', style='HYPERCAR', maker='Bugatti',
            model=103, paint=1, mass=1990., front_weight=.44, front_drive=.32, torque=1450.,
            redline=9000., top=380., wheelbase=2.74, wheel_radius=.365, half_length=2.40,
            half_width=1.10, downforce=1.26, tire_grip=1.10, cylinders=16,
            gears=[3.5, 2.38, 1.78, 1.38, 1.12, .92, .74, .63])
SPEC['class'] = 'hyper'


def convert(data, out):
    magic, version, size, length = struct.unpack_from('<4sIII', data)
    if (magic, version, size) != (b'glTF', 2, len(data)):
        raise ValueError('Expected a GLB 2.0 file')
    doc = json.loads(data[20:20 + length])
    nodes = {n['name']: n for n in doc['nodes']}

    def array(index):
        item = doc['accessors'][index]
        view = doc['bufferViews'][item['bufferView']]
        if 'byteStride' in view or 'sparse' in item:
            raise ValueError('Expected tightly packed starter meshes')
        dtype = {5126: '<f4', 5125: '<u4', 5123: '<u2'}[item['componentType']]
        width = {'SCALAR': 1, 'VEC3': 3, 'VEC4': 4}[item['type']]
        offset = 28 + length + view.get('byteOffset', 0) + item.get('byteOffset', 0)
        return np.frombuffer(data, dtype, item['count'] * width, offset).reshape(-1, width)

    for slot, suffix in enumerate(['', 'FL', 'FR', 'RL', 'RR']):
        pivot = nodes['Pivot_' + suffix]['translation'] if slot else [0., 0., 0.]
        mesh = nodes['Wheel_' + suffix if slot else 'Body']['mesh']
        columns = [[], [], [], [], []]
        count = 0
        mirror = np.array([-1, 1, -1] if slot % 2 else [1, 1, 1])
        radius = pivot[1] if slot else 1.
        scale = np.array([1., radius, radius])
        for part in doc['meshes'][mesh]['primitives']:
            attr = part['attributes']
            mat = doc['materials'][part['material']]['name']
            vertices = array(attr['POSITION']) * mirror / scale
            normals = array(attr['NORMAL']) * mirror * scale
            normals /= np.maximum(1e-8, np.linalg.norm(normals, axis=1, keepdims=True))
            uv = np.tile(LIVERY.get(mat, (0, 0)), (len(vertices), 1))
            colors = np.ones((len(vertices), 4))
            if 'COLOR_0' in attr:
                colors[:, :3] = np.clip(array(attr['COLOR_0'])[:, :3], 0, 1) ** (1 / 2.2)
            faces = array(part['indices']).astype(np.uint32).reshape(-1, 3)[:, ::-1] + count
            for col, values in zip(columns, [vertices, normals, uv, colors * 255, faces]):
                col.append(values)
            count += len(vertices)
        out.write(struct.pack('<3fII', *pivot, count, sum(a.size for a in columns[-1])))
        for col, dtype in zip(columns, ['<f4', '<f4', '<f4', 'u1', '<u4']):
            out.write(np.concatenate(col).astype(dtype).tobytes())


def build(archive, dest):
    if dest.resolve().is_relative_to(ROOT) or dest.exists():
        raise ValueError('Choose a new private directory outside the repository')
    with tempfile.TemporaryDirectory() as tmp, ZipFile(archive) as pack:
        work = Path(tmp)
        env = isolated_env(work)
        (work / 'project.godot').write_text('config_version=5\n')
        shutil.copy(ROOT / 'scripts/trial-pack.gd', work)
        keys = []
        for index, level in enumerate(LEVELS):
            key = f'tourbillon-{index}'
            keys.append(key)
            with (work / (key + '.bin')).open('wb') as out:
                convert(pack.read(f'review/models/tourbillon_{level}.glb'), out)
        subprocess.run(['godot', '--headless', '--path', work, '-s', 'trial-pack.gd', '--', *keys], env=env, check=True)
        project = work / 'private'
        copy_project(project)
        (project / 'trial').mkdir()
        for key in keys:
            shutil.copy(work / (key + '.scn'), project / 'trial')
        (project / 'vehicles/extra.gd').write_text('extends RefCounted\nconst DATA = ' + json.dumps([SPEC]) +
            '\nconst MODELS = {103: "res://trial/tourbillon"}\nconst CREDITS = ["Private Tourbillon preview"]\n')
        # Extend only the private garage atlas. Use the owner's front render.
        (work / 'front.jpg').write_bytes(pack.read('previews/mobile_front.jpg'))
        (work / 'atlas.gd').write_text('''extends SceneTree
func _initialize():
	var atlas = Image.load_from_file("res://private/ui/cars.webp")
	var tile = Image.load_from_file("res://front.jpg")
	var dest = Image.create(1536, 512, false, Image.FORMAT_RGBA8)
	atlas.convert(Image.FORMAT_RGBA8)
	tile.convert(Image.FORMAT_RGBA8)
	tile.resize(roundi(128.0 * tile.get_width() / tile.get_height()), 128, Image.INTERPOLATE_LANCZOS)
	dest.blit_rect(atlas, Rect2i(0,0,1536,384), Vector2i.ZERO)
	dest.blit_rect(tile, Rect2i(maxi(0,(tile.get_width()-256)/2),0,256,128), Vector2i(maxi(0,(256-tile.get_width())/2),384))
	quit(dest.save_webp("res://private/ui/cars.webp", true, 0.94))
''')
        subprocess.run(['godot', '--headless', '--path', work, '-s', 'atlas.gd'], env=env, check=True)
        config = project / 'project.godot'
        config.write_text(config.read_text().replace('redline-midnight-rush', 'alpha-go-private-preview'))
        main = project / 'main.gd'
        marker = '\tprofile.restore()'
        if main.read_text().count(marker) != 1:
            raise ValueError('Profile initialization changed')
        main.write_text(main.read_text().replace(marker, marker + """
	if not FileAccess.file_exists(profile.file) and not FileAccess.file_exists(profile.file + ".bak"):
		profile.active = Profile.Catalog.index_of("tourbillon")
		profile.settings.language = 1"""))
        presets = project / 'export_presets.cfg'
        presets.write_text(presets.read_text().replace('io.redline.midnightrush', 'io.redline.midnightrush.tourbillon')
                           .replace('package/name="REDLINE: Midnight Rush"', 'package/name="Alpha Go Badini"')
                           .replace('version/code=0', 'version/code=1'))
        shutil.copytree(project, dest)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('starter', type=Path)
    parser.add_argument('destination', type=Path)
    args = parser.parse_args()
    build(args.starter, args.destination)
