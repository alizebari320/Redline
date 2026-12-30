"""Prepare a private, non-commercial preview from three already prepared local GLBs.

No assets are fetched. Only the sandbox of an explicit --trial build gets the
models, their catalog entries, credits and extended thumbnail sheet.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from sandbox import ROOT, isolated_env

CACHE = ROOT / '.cache/trial'
# Arcade tuning, separate from the release catalog. Keep these ids stable for saves.
CARS = [
    dict(id='toyota_gr86_zn8_2023', title='Toyota GR86', style='SPORT COUPE', maker='Toyota',
         model=100, paint=0, omit=['paint2', 'caliper_paint'], mass=1280., front_weight=.53, torque=475., redline=7500., top=226.,
         cylinders=4, voice_pitch=.86, wheelbase=2.57, wheel_radius=.315, half_length=2.13, half_width=.91),
    dict(id='lamborghini_revuelto', title='Lamborghini Revuelto', style='HYBRID SUPERCAR', maker='Lamborghini',
         model=101, paint=2, omit=['paint2'], mass=1772., front_weight=.44, front_drive=.28, torque=1230., redline=9500., top=345.,
         cylinders=12, voice_pitch=1.10, wheelbase=2.78, wheel_radius=.34, half_length=2.47, half_width=1.02,
         downforce=1.35, tire_grip=1.12, gears=[3.7, 2.55, 1.95, 1.55, 1.27, 1.08, .91, .75]),
    dict(id='bugatti_chiron_2017', title='Bugatti Chiron', style='QUAD-TURBO GT', maker='Bugatti',
         model=102, paint=1, mass=1995., front_weight=.45, front_drive=.34, torque=1600., redline=6700., top=390.,
         cylinders=16, voice_pitch=.78, wheelbase=2.61, wheel_radius=.35, half_length=2.27, half_width=1.03,
         downforce=1.24, tire_grip=1.12, gears=[3.5, 2.38, 1.78, 1.38, 1.12, .92, .74]),
]


def install_trial(project, making_atlas=False):
    """Copy only known files into a temporary project, never the working tree."""
    if project.resolve() == ROOT:
        raise ValueError('Trial builds need a sandbox')
    dest = project / 'trial'
    dest.mkdir()
    for car in CARS:
        for level in range(4):
            shutil.copy(CACHE / f'{car["id"]}-{level}.scn', dest)
    shutil.copy(CACHE / 'CREDITS.txt', dest)
    shutil.copy(CACHE / 'extra.gd', project / 'vehicles')
    if not making_atlas:
        shutil.copy(CACHE / 'cars.webp', project / 'ui')


def prepare(fleet):
    credits = ['Private, non-commercial vehicle preview. Simplified and re-rigged for REDLINE.']
    lines = []
    for car, category in zip(CARS, ('sport', 'super', 'hyper')):
        data = json.loads((fleet / (car['id'] + '.json')).read_text())
        if data['key'] != car['id'] or not all(data.get(k) for k in ('name', 'author', 'license', 'source')):
            raise ValueError(f"Missing provenance for {car['title']}")
        car.update({'price': 0, 'class': category})
        license_name = data['license'].split(' (')[0]
        license_id = {'CC BY 4.0': 'by', 'CC BY-NC 4.0': 'by-nc'}.get(license_name)
        if not license_id: raise ValueError(f"Review the license for {car['title']}: {data['license']}")
        license_url = f'https://creativecommons.org/licenses/{license_id}/4.0/'
        credits.extend(['', data['name'], data['author'], data['source'], data['license'], license_url])
        lines.extend([car['title'] + '   /   ' + data['author'], license_name + '   /   ' + license_url, data['source']])
    with tempfile.TemporaryDirectory(prefix='redline-cars-') as job:
        work = Path(job)
        env = isolated_env(work)
        env['ALSOFT_DRIVERS'] = 'null'
        (work / 'project.godot').write_text('config_version=5\n')
        shutil.copy(ROOT / 'scripts/trial-pack.gd', work)
        keys = [car['id'] for car in CARS]
        subprocess.run(['blender', '--background', '--factory-startup', '-noaudio', '--python-exit-code', '1',
                        '--python', ROOT / 'scripts/trial-meshes.py', '--', fleet.resolve(), work, *keys], env=env, check=True)
        keys = [f'{key}-{level}' for key in keys for level in range(4)]
        subprocess.run([os.getenv('GODOT', 'godot'), '--headless', '--path', work, '--script',
                        'res://trial-pack.gd', '--', *keys], env=env, check=True, timeout=90)
        CACHE.mkdir(exist_ok=True, parents=True)
        (CACHE / 'cars.webp').unlink(missing_ok=True)
        for key in keys:
            shutil.copy(work / (key + '.scn'), CACHE)
        (CACHE / 'CREDITS.txt').write_text('\n'.join(credits) + '\n')
        models = ', '.join(f'{car["model"]}: "res://trial/{car["id"]}"' for car in CARS)
        (CACHE / 'extra.gd').write_text('extends RefCounted\nconst DATA = ' + json.dumps(CARS)
                                       + '\nconst MODELS = {' + models + '}\nconst CREDITS = ' + json.dumps(lines) + '\n')
        print('Private models ready:', CACHE)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('fleet', type=Path)
    prepare(parser.parse_args().fleet)
