#!/usr/bin/env python3
"""Cut a first-person cabin out of each car's own artist-made body.

  godot --headless --path . --script res://scripts/dump-cars.gd -- FOLDER bmw_m4 bmw_e30 tesla_model3
  python3 scripts/bake-cabins.py FOLDER [CAR ...]        writes .godot/cars/
  godot --headless --path . --script res://scripts/pack-cars.gd -- bmw_m4 bmw_e30 tesla_model3

The first importer chose the cabin by material name. That lost pillars, roof lining, door tops and
mirrors, and left loose pieces in the air. This one keeps every triangle that can be seen from any
place the driver's head can be, whatever it is called, and nothing else. No shape is made up here.

RECIPES holds what was measured on each model, in metres in the space of the car (origin on the road,
forward -Z). Quads run top left, top right, bottom right, bottom left as the driver sees them.
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

VERSION = 1
MATTE, COAT, GLASS, METAL = 0, 1, 2, 3
RECIPES = {
    'bmw_m4': {
        'eye': [-0.346, 1.105, 0.22], 'cowl': -0.745,
        'wheel': {'near': [-0.348, 0.845, -0.235], 'source': 'rim'},
        'cluster': [[-0.486, 0.914, -0.486], [-0.200, 0.914, -0.486], [-0.200, 0.797, -0.450], [-0.486, 0.797, -0.450]],
        'screen': [[-0.136, 0.907, -0.444], [0.119, 0.910, -0.408], [0.166, 0.824, -0.369], [-0.109, 0.819, -0.407]],
        'mirror': [[-0.104, 1.150, -0.235], [0.097, 1.151, -0.234], [0.103, 1.116, -0.234], [-0.108, 1.114, -0.235]],
        'side': [[-0.946, 0.988, -0.323], [-0.810, 1.004, -0.370], [-0.797, 0.910, -0.350], [-0.918, 0.914, -0.314]],
    },
    'bmw_e30': {
        'eye': [-0.296, 1.070, 0.235], 'cowl': -0.80, 'lift': 0.11,
        'wheel': {'near': [-0.296, 0.776, -0.242], 'source': 'body'},
        'cluster': [[-0.420, 0.893, -0.392], [-0.172, 0.893, -0.392], [-0.172, 0.7845, -0.392], [-0.420, 0.7845, -0.392]],
        'mirror': [[-0.085, 1.147, -0.202], [0.072, 1.146, -0.200], [0.086, 1.100, -0.218], [-0.091, 1.101, -0.219]],
        'side': [[-0.807, 0.932, -0.355], [-0.685, 0.932, -0.404], [-0.689, 0.860, -0.406], [-0.805, 0.861, -0.354]],
    },
    'tesla_model3': {
        'eye': [-0.425, 1.13, 0.06], 'cowl': -1.25,
        'wheel': {'near': [-0.427, 0.822, -0.428], 'source': 'rim'},
        # Everything is on the centre screen, as in the real car.
        'screen': [[-0.165, 0.957, -0.544], [0.161, 0.957, -0.544], [0.161, 0.707, -0.486], [-0.165, 0.707, -0.486]],
        'mirror': [[-0.100, 1.248, -0.302], [0.100, 1.248, -0.302], [0.099, 1.187, -0.301], [-0.099, 1.187, -0.301]],
        'side': [[-1.058, 1.010, -0.514], [-0.942, 1.012, -0.571], [-0.929, 0.906, -0.578], [-1.085, 0.918, -0.500]],
    },
}
TRIM = np.array([0.155, 0.160, 0.170])


def load(path):
    data = path.read_bytes()
    points, corners = struct.unpack_from('<II', data)
    place, out = 8, []
    for count, width, kind in ((points, 3, '<f4'), (points, 3, '<f4'), (points, 2, '<f4'), (points, 4, '<f4'), (corners // 3, 3, '<i4')):
        out.append(np.frombuffer(data, kind, count * width, place).reshape(-1, width).copy())
        place += count * width * 4
    return out


def pack(path, mesh, keep):
    p, n, t, c, f = mesh
    used, f = np.unique(f[keep], return_inverse=True)
    tint = np.clip(np.round(c[used] * 255), 0, 255).astype('u1')
    path.write_bytes(struct.pack('<III', 1, len(used), f.size) + p[used].astype('<f4').tobytes() + n[used].astype('<f4').tobytes()
                     + t[used].astype('<f4').tobytes() + tint.tobytes() + f.astype('<i4').tobytes() + struct.pack('<I', 0))


def seen_from(p, f, eye, size=640):
    """Which triangles win at least one pixel in the six directions around the eye."""
    found = np.zeros(len(f), bool)
    x, y, z = np.eye(3)
    for right, up, back in ((x, y, z), (-x, y, -z), (-z, y, x), (z, y, -x), (x, z, -y), (x, -z, y)):
        q = (p - eye) @ np.column_stack([right, up, back])
        depth = -q[:, 2]
        corners = f[(depth[f] > 0.03).all(1)]
        ids = np.nonzero((depth[f] > 0.03).all(1))[0]
        sx = size / 2 * (1 + q[:, 0] / np.maximum(depth, 1e-4))
        sy = size / 2 * (1 - q[:, 1] / np.maximum(depth, 1e-4))
        buffer = np.full((size, size), np.inf)
        owner = np.full((size, size), -1)
        for id_, tri in zip(ids, corners):
            a, b = sx[tri], sy[tri]
            x0, x1 = max(0, int(a.min())), min(size - 1, int(np.ceil(a.max())))
            y0, y1 = max(0, int(b.min())), min(size - 1, int(np.ceil(b.max())))
            if x0 > x1 or y0 > y1:
                continue
            area = (b[1] - b[2]) * (a[0] - a[2]) + (a[2] - a[1]) * (b[0] - b[2])
            if abs(area) < 1e-9:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            u = ((b[1] - b[2]) * (gx - a[2]) + (a[2] - a[1]) * (gy - b[2])) / area
            v = ((b[2] - b[0]) * (gx - a[2]) + (a[0] - a[2]) * (gy - b[2])) / area
            w = 1 - u - v
            inside = (u >= 0) & (v >= 0) & (w >= 0)
            if not inside.any():
                continue
            d = 1 / (u / depth[tri[0]] + v / depth[tri[1]] + w / depth[tri[2]])
            part = buffer[y0:y1 + 1, x0:x1 + 1]
            inside &= d < part
            part[inside] = d[inside]
            owner[y0:y1 + 1, x0:x1 + 1][inside] = id_
        found[owner[owner >= 0]] = True
    return found


def pieces(p, f):
    _, same = np.unique(np.round(p, 4), axis=0, return_inverse=True)
    e = same.reshape(-1)[f]
    links = coo_matrix((np.ones(2 * len(e)), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 2]])), shape=(e.max() + 1,) * 2)
    return connected_components(links, directed=False)[1][e[:, 0]]


def column(p):
    """Axis, centre and radius of a steering wheel from the points of its rim."""
    middle = (p.min(0) + p.max(0)) / 2
    for _ in range(4):
        far = np.linalg.norm(p - middle, axis=1)
        rim = p[far > 0.88 * far.max()]
        axis = np.linalg.eigh(np.cov(rim.T))[1][:, 0]
        axis *= np.sign(axis[2])
        up = np.cross(axis, [1.0, 0, 0])
        up /= np.linalg.norm(up)
        flat = np.column_stack([rim[:, 0], rim @ up])
        # Least-squares circle: the spokes and the hub do not pull the centre aside.
        a, b, c = np.linalg.lstsq(np.column_stack([2 * flat, np.ones(len(flat))]), (flat ** 2).sum(1), rcond=None)[0]
        middle = np.array([a, 0, 0]) + up * b + axis * np.median(rim @ axis)
    # A column never leans sideways; what is left of that comes from the coarse rim.
    axis[0] = 0.0
    middle[0] = (p[:, 0].min() + p[:, 0].max()) / 2
    return axis / np.linalg.norm(axis), middle, float(np.sqrt(c + a * a + b * b))


def bake(folder, out, car):
    recipe = RECIPES[car]
    body = load(folder / f'{car}-body-3.0.bin')
    info = json.loads((folder / f'{car}.json').read_text())
    p, n, t, c, f = body
    near = np.array(recipe['wheel']['near'])
    part = pieces(p, f)
    # The wheel: pieces that lie completely inside the cylinder its rim sweeps.
    biggest = max(np.unique(part), key=lambda k: -1 if np.linalg.norm((p[f[part == k]].reshape(-1, 3).min(0) + p[f[part == k]].reshape(-1, 3).max(0)) / 2 - near) > 0.06
                  else np.ptp(p[f[part == k]].reshape(-1, 3)[:, 0]) * (np.ptp(p[f[part == k]].reshape(-1, 3)[:, 2]) < 0.25))
    axis, middle, radius = column(p[np.unique(f[part == biggest])])
    wheel = np.zeros(len(f), bool)
    for k in np.unique(part):
        own = part == k
        q = p[np.unique(f[own])] - middle
        along = q @ axis
        across = np.linalg.norm(q - along[:, None] * axis, axis=1)
        if across.max() < radius + 0.014 and along.min() > -0.095 and along.max() < 0.07:
            wheel |= own
    rim = load(folder / f'{car}-rim.0.bin') if recipe['wheel']['source'] == 'rim' else None
    if rim is not None:
        rim[0] = rim[0] + np.array(info['steering']['at']).astype('f4')
        axis, middle, radius = column(rim[0])
        steering = (rim, np.ones(len(rim[4]), bool))
    else:
        steering = (body, wheel)
    eye = np.array(recipe['eye'])
    # Seat height, leaning and looking over a shoulder, see camera_rig.gd.
    places = [(0, 0, 0), (0, 0.06, 0), (0, -0.06, 0), (0.08, 0, -0.06), (-0.08, 0, -0.06)]
    rest = np.nonzero(~wheel)[0]
    shown = np.zeros(len(f), bool)
    for place in places:
        shown[rest[seen_from(p, f[rest], eye + place)]] = True
    ahead = p[f][:, :, 2].max(1) < recipe['cowl']
    # Inside the doors the body is a single sheet: trim colour, not paint or lamps.
    centre = p[f].mean(1)
    half = np.abs(p[:, 0]).max()
    inner = ~ahead & (np.abs(centre[:, 0]) < half - 0.03) & (centre[:, 1] < np.array(recipe['side'])[:, 1].max() + 0.02)
    inner |= ~ahead & (centre[:, 2] > recipe['cowl'] + 0.25) & (np.abs(centre[:, 0]) < half * 0.80)
    glass = np.array(recipe['side'])
    inner &= ~((np.abs(centre[:, 0]) > np.abs(glass[:, 0]).min() - 0.02) & (centre[:, 1] > glass[:, 1].min() - 0.02) & (centre[:, 2] < glass[:, 2].max() + 0.05))
    swap = inner & (t[f[:, 0], 0] != MATTE) & (t[f[:, 0], 0] != METAL)
    extra = len(p)
    ids = f[swap].reshape(-1)
    p, n = np.concatenate([p, p[ids]]), np.concatenate([n, n[ids]])
    t = np.concatenate([t, np.tile([MATTE, 2.0], (len(ids), 1))])
    c = np.concatenate([c, np.tile([*TRIM, 1.0], (len(ids), 1))])
    f = f.copy()
    f[swap] = np.arange(extra, extra + len(ids)).reshape(-1, 3)
    # Some small panels of the M4's dashboard have no colour in the model.
    c[(t[:, 0] == MATTE) & (c[:, :3].min(1) > .8) & (p[:, 2] < -.3), :3] = [.19, .20, .23]
    # Pure black plastic hides every shape in daylight.
    fresh = rim is not None and 'baked' not in info # a rim from an earlier run is done already
    for mesh_c, mesh_t in ((c, t), (rim[3], rim[2])) if fresh else ((c, t),):
        dark = (mesh_t[:, 0] == MATTE) & (mesh_c[:, :3].max(1) < 0.13)
        mesh_c[dark, :3] = 0.095 + 0.45 * mesh_c[dark, :3]
    if 'lift' in recipe: # a cabin that faces away from the light
        dark = (t[:, 0] == MATTE) & (c[:, :3].max(1) < 0.2)
        c[dark, :3] = recipe['lift'] + 0.9 * c[dark, :3]
    body = [p, n, t, c, f]
    if rim is None:
        steering = (body, wheel)
    mesh, keep = steering
    moved = [mesh[0] - middle.astype('f4'), *mesh[1:]]
    pack(out / f'{car}-rim.bin', moved, keep)
    pack(out / f'{car}-cabin.bin', body, shown & ~ahead)
    pack(out / f'{car}-nose.bin', body, shown & ahead)
    for old in ('binnacle', 'mirrors'):
        info.pop(old, None)
    flip = lambda quad: [[-quad[i][0], quad[i][1], quad[i][2]] for i in (1, 0, 3, 2)]
    info.update({'baked': VERSION, 'eye': recipe['eye'], 'cowl': recipe['cowl'],
                 'steering': {'at': middle.round(4).tolist(), 'axis': axis.round(4).tolist(), 'radius': round(radius, 4)},
                 'panes': {'mirror': recipe['mirror'], 'left': recipe['side'], 'right': flip(recipe['side']),
                           **{key: recipe[key] for key in ('cluster', 'screen') if key in recipe}}})
    (out / f'{car}.json').write_text(json.dumps(info))
    print(f'{car}: cabin {int((shown & ~ahead).sum())}, bonnet {int((shown & ahead).sum())}, wheel {int(keep.sum())} triangles; '
          f'column {axis.round(3)} at {middle.round(3)}, radius {radius:.3f}; {int(swap.sum())} recoloured')


if __name__ == '__main__':
    source = Path(sys.argv[1])
    target = Path(__file__).resolve().parents[1] / '.godot/cars'
    target.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[2:] or RECIPES:
        bake(source, target, name)
