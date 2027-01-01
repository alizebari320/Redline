#!/usr/bin/env python3
"""Import the fifteen cars Daniel Zhabotinsky published under CC BY 4.0 (docs/fleet.md).

  python3 -I scripts/import-series.py DOWNLOADS LIBMESHOPT_SO [CAR ...]
  godot --headless --path . --script res://scripts/pack-cars.gd -- CAR ...

DOWNLOADS holds the .glb files from Sketchfab, LIBMESHOPT_SO is meshoptimizer 0.25 built with
"c++ -O3 -shared -fPIC src/*.cpp". Needs numpy, scipy and Pillow. Shapes, normals, cabins, steering
wheels and road wheels stay the artist's. What is added: levels of detail, the finish tags of
rendering/car.gdshader, and one picture for the whole series put together from the artist's own.
Triangles nobody can see, from outside or from the driver's seat, are left out.
"""
import ctypes as C
import hashlib
import importlib.util
import io
import json
import struct
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
OUT = ROOT / '.godot/cars'


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    made = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(made)
    return made


Glb = module('glb', HERE / 'glb.py').Glb
bake = module('bake', HERE / 'bake-cabins.py')

MATTE, PAINT, GLASS, METAL, TAIL, STOP, HEAD = range(7)
CABIN_ZONE, RIM_ZONE, CALIPER_ZONE, LAMP_ZONE, DECAL = 2, 3, 4, 5, 9
# id: number in the catalog, first characters of the Sketchfab uid, and what the measuring below cannot
# know: seat (eye from the hub of the wheel: up, back), nudges, tyre tread, instrument panel.
CARS = {
    'tempest_rs': (1, '97b15b06', {'aero': [1.3, 1.295]}),
    'vanta_gt': (2, '955edc73', {'eye': (0, .03, 0)}),
    'mistral_x': (3, '6dd4ae19', {'eye': (0, .035, 0), 'aero': [1.06, 1.85]}),
    'solstice_r': (4, 'c967ab4a', {}),
    'minnow_pico': (6, '1269720e', {}),
    'brannock_maul': (8, '46fed79f', {}),
    'nordvik_skar': (9, '22abe528', {'eye': (0, .05, 0)}),
    'terrax_bastion': (10, '22015d18', {'tyre': 2}),
    'harrow_packhorse': (11, '67beae18', {'tyre': 2}),
    'castellan_meridian': (13, 'd43bb748', {}),
    # The cabin of the van points at the wrong places of the picture in the artist's file, and the Urban '10
    # has no dials: both get plain trim, and the place of the panel was measured.
    'dobbin_haul': (14, '09d718c9', {'roof': [[-1.705, 1.387], [-1.26, 1.901], [2.3, 1.905], [2.5, 1.387]], 'eye': (0, .05, 0), 'plain': True, 'cluster': [[-0.570, 1.288, -1.358], [-0.230, 1.288, -1.358], [-0.230, 1.196, -1.358], [-0.570, 1.196, -1.358]]}),
    'fennick_splinter': (15, '82fd2008', {'left': [[-.905, .828, -.298], [-.763, .836, -.335], [-.762, .752, -.335], [-.903, .745, -.297]]}),
    'auriga_nocturne': (16, '3ab97705', {'roof': [[-1.317, .913], [-.45, 1.255], [.8, 1.27], [1.55, 1.125]], 'cluster': [[-0.5384, 0.9053, -0.8533], [-0.2192, 0.899, -0.8525], [-0.2219, 0.7607, -0.9109], [-0.5411, 0.7671, -0.9118]], 'eye': (0, .015, 0), 'left': [[-1.060, .977, -.650], [-.982, .979, -.681], [-.984, .916, -.680], [-1.059, .911, -.648]], 'aero': [1.12, 1.6]}),
    'veldt_kestrel': (17, '2866efdf', {'plain': True, 'cluster': [[-0.505, 1.048, -0.775], [-0.317, 1.048, -0.775], [-0.317, 0.985, -0.772], [-0.505, 0.985, -0.772]]}),
    'cinder_vesper': (18, 'ef641186', {'eye': (0, .02, 0), 'aero': [0.98, 1.76]}),
}
# --- One picture for the series -------------------------------------------------------------------
SIZE = (2048, 2560)
WHITE = (0.875, 0.72)
# material: place of the tile, its size, and the part of the source used (left, top, right, bottom).
TILES = {
    'UCB_Lights_and_Glass': (0, 0, 1024, 1024, (0, 0, 1, 1)),
    'UCB_Interiors_2': (1024, 0, 1024, 1024, (0, 0, 1, 1)),
    'UCB_Interiors_1': (0, 1024, 1024, 1024, (0, 0, 1, 1)),
    'Carbadges_misc_U': (1024, 1024, 1024, 512, (0, 0.25, 1, 1)),
    'RB1c_Tire_1k': (1024, 1536, 512, 512, (0, 0, 1, 1)),
    'UCB_BOTTOM': (0, 2048, 512, 512, (0, 0, 1, 1)),
    'UCB_BOTTOM_LT': (512, 2048, 512, 512, (0, 0, 1, 1)),
    'RO1a_Tire': (1024, 2048, 512, 512, (0, 0, 1, 1)),
}


def tile(material):
    return 'UCB_Lights_and_Glass' if material.startswith('UCB_Lights') else material if material in TILES else None


def picture(g, texture):
    image = g.doc['images'][g.doc['textures'][texture]['source']]
    view = g.doc['bufferViews'][image['bufferView']]
    at = view.get('byteOffset', 0)
    return Image.open(io.BytesIO(g.blob[at:at + view['byteLength']]))


def pictures(g):
    """Colour and roughness/metal picture of every material."""
    out = {}
    for m in g.doc['materials']:
        r = m.get('pbrMetallicRoughness', {})
        out[m['name']] = [np.asarray(picture(g, r[k]['index']).convert(mode)) if k in r else None
                          for k, mode in (('baseColorTexture', 'RGBA'), ('metallicRoughnessTexture', 'RGB'))]
    return out


def atlas(folder):
    sheet = Image.new('RGB', SIZE, (0, 0, 0))
    sheet.paste((255, 255, 255), (1536, 1536, 2048, 2048))
    missing = dict(TILES)
    for _, uid, _ in CARS.values():
        g = Glb(source(folder, uid))
        for name, (colour, _) in pictures(g).items():
            key = tile(name)
            if key not in missing or colour is None:
                continue
            x, y, w, h, (l, t, r, b) = missing.pop(key)
            a = colour.astype(float) / 255
            a = a[..., :3] * a[..., 3:] # clear parts of the badges become black, which shows the paint
            if 'Interiors' in key:
                a = np.minimum(1, 0.03 + a ** 0.82) # black leather loses its shape in daylight
            elif 'Lights' in key:
                a = a ** 0.80
            full = Image.fromarray((np.clip(a, 0, 1) * 255).round().astype('u1'))
            full = full.crop([round(v * s) for v, s in zip((l, t, r, b), (full.width, full.height) * 2)])
            sheet.paste(full.resize((w, h), Image.LANCZOS), (x, y))
    assert not missing, missing
    sheet.save(ROOT / 'vehicles/models/series.png', optimize=True)


def place(uv, faces, key):
    """Texture coordinates in the picture, one set per corner of a triangle."""
    u = uv[faces].copy()
    u -= np.floor(u.mean(1, keepdims=True))
    x, y, w, h, (l, t, r, b) = TILES[key]
    u[..., 0] = (u[..., 0] - l) / (r - l)
    u[..., 1] = (u[..., 1] - t) / (b - t)
    u = np.clip(u, 1.5 / w, 1 - 1.5 / w)
    return (u * (w, h) + (x, y)) / SIZE


def sample(image, uv):
    """Average colour over each triangle from a few points in it."""
    h, w = image.shape[:2]
    total = 0
    for a, b, c in ((1 / 3, 1 / 3, 1 / 3), (.6, .2, .2), (.2, .6, .2), (.2, .2, .6)):
        q = uv[:, 0] * a + uv[:, 1] * b + uv[:, 2] * c
        q = q - np.floor(q)
        total = total + image[np.minimum((q[:, 1] * h).astype(int), h - 1), np.minimum((q[:, 0] * w).astype(int), w - 1)].astype(float)
    return total / 4 / 255


def source(folder, uid):
    return next(Path(folder).glob(uid + '*.glb'))


# --- Meshes: (points, normals, tags, colours, faces, uv2) -----------------------------------------
def soup(points, normals, faces, tags, colours, uv2):
    ids = faces.reshape(-1)
    n = len(ids)
    return [points[ids], normals[ids], np.repeat(tags, 3, 0), np.repeat(colours, 3, 0), np.arange(n).reshape(-1, 3), uv2.reshape(-1, 2)]


def weld(meshes):
    meshes = [m for m in meshes if len(m[4])]
    if not meshes:
        return [np.zeros((0, 3)), np.zeros((0, 3)), np.zeros((0, 2)), np.zeros((0, 3)), np.zeros((0, 3), int), np.zeros((0, 2))]
    off = np.cumsum([0] + [len(m[0]) for m in meshes[:-1]])
    p, n, t, c, u = (np.concatenate([m[i] for m in meshes]) for i in (0, 1, 2, 3, 5))
    f = np.concatenate([m[4] + o for m, o in zip(meshes, off)])
    key = np.concatenate([np.round(p * 2e4), np.round(n * 200), t, np.round(c * 255), np.round(u * 8192)], 1)
    _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
    f = back.reshape(-1)[f]
    good = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])
    return [p[first], n[first], t[first], c[first], f[good], u[first]]


def cut(m, keep):
    used, f = np.unique(m[4][keep], return_inverse=True)
    return [m[0][used], m[1][used], m[2][used], m[3][used], f.reshape(-1, 3), m[5][used]]


LIB = None


def library(path):
    global LIB
    LIB = C.CDLL(path)
    ptr, size = C.c_void_p, C.c_size_t
    LIB.meshopt_simplifyWithAttributes.argtypes = [ptr, ptr, size, ptr, size, size, ptr, size, ptr, size, ptr, size, C.c_float, C.c_uint, ptr]
    LIB.meshopt_simplifyWithAttributes.restype = size
    LIB.meshopt_simplifySloppy.argtypes = [ptr, ptr, size, ptr, size, size, ptr, size, C.c_float, ptr]
    LIB.meshopt_simplifySloppy.restype = size
    LIB.meshopt_optimizeVertexCache.argtypes = [ptr, ptr, size, size]


def simplify(m, target, error=0.05):
    p, n, t, c, f, u = m
    if len(f) <= target:
        return m
    pos = np.ascontiguousarray(p, np.float32)
    attr = np.ascontiguousarray(np.column_stack([n, u * 6]), np.float32)
    weights = np.array([.35, .35, .35, .5, .5], np.float32)
    # Finishes and tiles of the picture never mix; folds of the same material may.
    _, spot = np.unique(np.round(p, 4), axis=0, return_inverse=True)
    spot = spot.reshape(-1)
    cells = np.floor(u * (4, 5))
    kind = np.unique(np.column_stack([t, c > .99, cells]), axis=0, return_inverse=True)[1].reshape(-1)
    low = np.full(spot.max() + 1, 10 ** 9)
    high = np.zeros(spot.max() + 1, int)
    np.minimum.at(low, spot, kind)
    np.maximum.at(high, spot, kind)
    lock = np.ascontiguousarray((low[spot] != high[spot]).astype('u1') * 2)
    ix = np.ascontiguousarray(f.reshape(-1), np.uint32)
    for limit, options in ((error, 8 | 32), (error * 3, 8 | 32), (.4, 8 | 32)):
        out = np.zeros_like(ix)
        count = LIB.meshopt_simplifyWithAttributes(out.ctypes.data, ix.ctypes.data, len(ix), pos.ctypes.data, len(pos), 12, attr.ctypes.data, 20,
                                                   weights.ctypes.data, 5, lock.ctypes.data, int(target) * 3, limit, options, None)
        if count <= target * 3 * 1.15:
            break
    return cut([p, n, t, c, out[:count].reshape(-1, 3).astype(int), u], slice(None))


def pack(path, surfaces):
    data = struct.pack('<I', len(surfaces) | 0x10000)
    for p, n, t, c, f, u in surfaces:
        f = np.ascontiguousarray(f[:, [0, 2, 1]], np.uint32)
        if len(f):
            order = np.zeros_like(f)
            LIB.meshopt_optimizeVertexCache(order.ctypes.data, f.ctypes.data, f.size, len(p))
            f = order
        tint = np.column_stack([np.clip(np.round(c * 255), 0, 255), np.full(len(c), 255)]).astype('u1')
        data += (struct.pack('<II', len(p), f.size) + p.astype('<f4').tobytes() + n.astype('<f4').tobytes() + t.astype('<f4').tobytes()
                 + tint.tobytes() + u.astype('<f4').tobytes() + f.astype('<i4').tobytes() + struct.pack('<I', 0))
    path.write_bytes(data)


# --- Reading one car ------------------------------------------------------------------------------
def read(folder, uid):
    g = Glb(source(folder, uid))
    extras = g.doc['asset']['extras']
    assert extras['license'].startswith('CC-BY-4.0') and 'DanielZhabotinsky' in extras['author'], extras
    images = pictures(g)
    parts = []
    for part in g.parts():
        x, y, z = part['points'].T
        part['points'] = np.column_stack([z, y, -x]) # the artist's cars look along +X
        x, y, z = part['normals'].T
        part['normals'] = np.column_stack([z, y, -x])
        parts.append(part)
    return parts, images


def is_wheel(part):
    return part['material'] in ('RB1c_Tire_1k', 'RO1a_Tire') and np.ptp(part['points'][:, 1]) > 0.45


def sort_out(parts, images, plain=False):
    """Lists of meshes: body, glass, steering wheel, road wheels by axle and side, plates."""
    wheels = [p for p in parts if is_wheel(p)]
    ground = min(p['points'][:, 1].min() for p in wheels)
    hubs = np.array([(p['points'].min(0) + p['points'].max(0)) / 2 for p in wheels])
    front, rear = hubs[hubs[:, 2] < hubs[:, 2].mean(), 2].mean(), hubs[hubs[:, 2] > hubs[:, 2].mean(), 2].mean()
    move = np.array([0, -ground, -(front + rear) / 2])
    half_base = (rear - front) / 2
    out = {k: [] for k in ('body', 'inside', 'glass', 'steer', 'wheels')}
    plates = []
    for part in parts:
        p, n, f, name = part['points'] + move, part['normals'], part['faces'], part['material']
        lo, hi = p.min(0), p.max(0)
        white = np.ones((len(f), 3))
        flat = np.tile(WHITE, (len(f), 3, 1))
        key = tile(name)
        if name.startswith('Numberplates'):
            for side in (-1, 1):
                own = (p[f].mean(1)[:, 2] > 0) == (side > 0)
                if own.any():
                    q = p[np.unique(f[own])]
                    plates.append([round(float((q[:, 1].min() + q[:, 1].max()) / 2), 3), 0.0, 0.42, float(side), 0.0])
            continue
        if key is None: # the paint of this car
            out['body'].append(soup(p, n, f, np.tile([PAINT, 0], (len(f), 1)), white, flat))
            continue
        uv, uv2 = part['uv'][f], place(part['uv'], f, key)
        colour, rough = images[name]
        seen = sample(colour, uv)
        tags = np.zeros((len(f), 2))
        if key.startswith('Carbadges'):
            out['body'].append(soup(p + n * 0.001, n, f, np.tile([PAINT, DECAL], (len(f), 1)), white, uv2))
        elif 'Tire' in key:
            u = uv.mean(1)[:, 0] % 1
            shiny = sample(rough, uv)[:, 2] > .5
            rim = u > 0.83
            if is_wheel(part):
                tags[rim] = [METAL, RIM_ZONE]
                tags[~rim & shiny] = [METAL, 0]
                hub = (lo + hi) / 2
                radius = max(np.ptp(p[:, 1]), np.ptp(p[:, 2])) / 2
                out['wheels'].append((hub, radius, soup(p, n, f, tags, white, uv2)))
            else:
                tags[:] = [MATTE, CALIPER_ZONE]
                out['body'].append(soup(p, n, f, tags, white, uv2))
        elif 'Interiors' in key:
            tags[:] = [MATTE, CABIN_ZONE]
            tone = white
            if plain: # one tone for each loose piece, as light or dark as the artist's picture is there
                group = bake.pieces(p, f)
                light = np.bincount(group, seen.mean(1)) / np.maximum(np.bincount(group), 1)
                tone = np.clip(.13 + .45 * light[group], 0, .30)[:, None] * (.98, 1, 1.04)
                uv2 = flat
            mesh = soup(p, n, f, tags, tone, uv2)
            small = np.ptp(p[:, 0]) < 0.45 and np.ptp(p[:, 1]) < 0.45 and hi[0] < 0 and len(f) > 100
            out['steer' if small else 'inside'].append(mesh)
        elif 'Lights' in key:
            m = uv.mean(1) % 1
            pane = (m[:, 0] < .49) & (m[:, 1] < .5)
            centre = p[f].mean(1)
            if pane.any():
                group = bake.pieces(p, f[pane])
                keep = np.zeros(len(group), bool)
                for k in np.unique(group):
                    own = group == k
                    c = centre[pane][own].mean(0)
                    # Clear covers in front of the lamps would only hide them: there is no second layer of glass.
                    keep |= own & ~(c[2] < -half_base + .1 and c[1] < 1.15)
                dark = np.tile([.16, .22, .27], (len(f), 1))
                glass = np.tile([GLASS, 0], (len(f), 1))
                chosen = np.nonzero(pane)[0][keep]
                out['glass'].append(soup(p, n, f[chosen], glass[chosen], dark[chosen], flat[chosen]))
            smoked = (m[:, 0] > .075) & (m[:, 0] < .17) & (m[:, 1] > .5) & (m[:, 1] < .645) # covers again, of another glass
            lamp = ~pane & ~smoked
            r, gr, b = seen[:, 0], seen[:, 1], seen[:, 2]
            red = (r > .18) & (gr < r * .45)
            amber = (r > .25) & (gr >= r * .45) & (b < gr * .62)
            ahead = centre[:, 2] < 0
            tags[:] = [METAL, 0]
            tags[red] = [TAIL, 0]
            tags[amber] = [HEAD, 0]
            clear = ~red & ~amber & (seen.max(1) > .22)
            tags[clear & ahead] = [HEAD, LAMP_ZONE]
            tags[clear & ~ahead] = [METAL, 0]
            tint = white.copy()
            tint[amber] = [1, .75, .35]
            out['body'].append(soup(p, n, f[lamp], tags[lamp], tint[lamp], uv2[lamp]))
        else: # trim, grilles, bumpers, floor and engine bay
            mr = sample(rough, uv) if rough is not None else np.ones((len(f), 3))
            lamp = name == 'UCB_BOTTOM' and False
            tags[:, 0] = np.where((mr[:, 2] > .6) & (mr[:, 1] < .5) & (seen.mean(1) > .30), METAL, MATTE)
            out['body'].append(soup(p, n, f, tags, white, uv2))
    return out, half_base, plates


def fine(p, f, longest=.22):
    """Long triangles in pieces, with the number of the whole one: none may reach behind the eye."""
    ids = np.arange(len(f))
    tri = p[f]
    done, of = [], []
    for _ in range(8):
        edge = np.linalg.norm(tri - np.roll(tri, -1, 1), axis=2)
        long = edge.max(1) > longest
        done.append(tri[~long])
        of.append(ids[~long])
        if not long.any():
            break
        tri, ids, k = tri[long], ids[long], edge[long].argmax(1)
        row = np.arange(len(tri))
        a, b, c = tri[row, k], tri[row, (k + 1) % 3], tri[row, (k + 2) % 3]
        m = (a + b) / 2
        tri, ids = np.concatenate([np.stack([a, m, c], 1), np.stack([m, b, c], 1)]), np.concatenate([ids, ids])
    tri = np.concatenate(done)
    return tri.reshape(-1, 3), np.arange(3 * len(tri)).reshape(-1, 3), np.concatenate(of)


def outside(mesh, size=520):
    """Triangles that win a pixel from around the car: a dome of views, and low ones under the sills."""
    p, f = mesh[0], mesh[4]
    found = np.zeros(len(f), bool)
    middle = np.array([0, (p[:, 1].min() + p[:, 1].max()) / 2, (p[:, 2].min() + p[:, 2].max()) / 2])
    for pitch, count in ((-.12, 12), (.05, 12), (.35, 12), (.8, 8), (1.5, 1)):
        for k in range(count):
            yaw = 2 * np.pi * (k + .5 * (pitch > .2)) / count
            back = np.array([np.sin(yaw) * np.cos(pitch), np.sin(pitch), np.cos(yaw) * np.cos(pitch)])
            right = np.cross([0, 1, 0], back)
            right /= np.linalg.norm(right)
            q = (p - middle) @ np.column_stack([right, np.cross(back, right), back])
            span = max(np.abs(q[:, :2]).max(), 1)
            owner = raster(size / 2 * (1 + q[:, 0] / span), size / 2 * (1 - q[:, 1] / span), q[:, 2], f, size)
            found[owner] = True
    return found


def raster(sx, sy, height, f, size):
    buffer = np.full((size, size), -np.inf)
    owner = np.full((size, size), -1)
    for i, tri in enumerate(f):
        a, b = sx[tri], sy[tri]
        x0, x1 = max(0, int(a.min())), min(size - 1, int(a.max()) + 1)
        y0, y1 = max(0, int(b.min())), min(size - 1, int(b.max()) + 1)
        area = (b[1] - b[2]) * (a[0] - a[2]) + (a[2] - a[1]) * (b[0] - b[2])
        if x0 > x1 or y0 > y1 or abs(area) < 1e-9:
            continue
        gx, gy = np.arange(x0, x1 + 1)[None] + .5, np.arange(y0, y1 + 1)[:, None] + .5
        u = ((b[1] - b[2]) * (gx - a[2]) + (a[2] - a[1]) * (gy - b[2])) / area
        v = ((b[2] - b[0]) * (gx - a[2]) + (a[0] - a[2]) * (gy - b[2])) / area
        d = u * height[tri[0]] + v * height[tri[1]] + (1 - u - v) * height[tri[2]]
        part = buffer[y0:y1 + 1, x0:x1 + 1]
        hit = (u >= 0) & (v >= 0) & (u + v <= 1) & (d > part)
        part[hit] = d[hit]
        owner[y0:y1 + 1, x0:x1 + 1][hit] = i
    return np.unique(owner[owner >= 0])


def spread(mesh, pitch=.018):
    """Points all over the surfaces: the panels of these cars are larger than the cells they are measured in."""
    p, f = mesh[0], mesh[4]
    a, b, c = p[f[:, 0]], p[f[:, 1]], p[f[:, 2]]
    count = np.clip(np.ceil(np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2 / pitch ** 2), 1, 20000).astype(int)
    owner = np.repeat(np.arange(len(f)), count)
    u, v = np.random.default_rng(7).random((2, len(owner)))
    over = u + v > 1
    u[over], v[over] = 1 - u[over], 1 - v[over]
    return np.concatenate([p, a[owner] + (b - a)[owner] * u[:, None] + (c - a)[owner] * v[:, None]])


def maps(mesh, half, height):
    """Height fields for body kits, see vehicles/bodies/imported.gd."""
    pts = spread(mesh)
    pts[:, 0] = abs(pts[:, 0])
    out = {}
    long = (-half - .1, half + .1)
    for name, u, v, w, nu, nv, ru, rv in (('top', 0, 2, pts[:, 1], 24, 96, (0, 1.3), long), ('side', 1, 2, pts[:, 0], 32, 96, (0, height), long),
                                          ('front', 0, 1, -pts[:, 2], 24, 32, (0, 1.3), (0, height)), ('back', 0, 1, pts[:, 2], 24, 32, (0, 1.3), (0, height))):
        i = np.clip(((pts[:, u] - ru[0]) / (ru[1] - ru[0]) * nu).astype(int), 0, nu - 1)
        j = np.clip(((pts[:, v] - rv[0]) / (rv[1] - rv[0]) * nv).astype(int), 0, nv - 1)
        grid = np.full((nu, nv), -np.inf)
        np.maximum.at(grid, (i, j), w)
        while not np.isfinite(grid).all():
            q = np.pad(grid, 1, constant_values=-np.inf)
            best = np.maximum.reduce([q[:-2, 1:-1], q[2:, 1:-1], q[1:-1, :-2], q[1:-1, 2:]])
            grid = np.where(np.isfinite(grid), grid, best)
        out[name] = {'size': [nu, nv], 'u': ru, 'v': rv, 'data': grid.reshape(-1).round(4).tolist()}
    return out


# Dials in the pictures of the dashboards: tile, then left, top, right, bottom in its 1024 pixels.
DIALS = [('UCB_Interiors_2', 46, 334, 132, 386), ('UCB_Interiors_2', 380, 353, 464, 399), ('UCB_Interiors_2', 754, 361, 832, 395),
         ('UCB_Interiors_2', 42, 905, 150, 953), ('UCB_Interiors_2', 328, 514, 430, 546), ('UCB_Interiors_2', 331, 622, 427, 648), ('UCB_Interiors_2', 430, 308, 494, 333), ('UCB_Interiors_2', 768, 730, 850, 753),
         ('UCB_Interiors_1', 204, 4, 424, 80), ('UCB_Interiors_1', 552, 479, 599, 502), ('UCB_Interiors_1', 139, 752, 199, 773), ('UCB_Interiors_1', 953, 849, 1022, 876)]


def cluster(inside, hub):
    """The instrument panel: where the dials of the artist's picture lie on the dashboard, or nothing."""
    p, f, u = inside[0], inside[4], inside[5]
    best = None
    for key, l, t, r, b in DIALS:
        x, y = TILES[key][:2]
        lo, hi = np.array([(l + x) / SIZE[0], (t + y) / SIZE[1]]), np.array([(r + x) / SIZE[0], (b + y) / SIZE[1]])
        q = u[f]
        over = (q.max(1) > lo + 2e-3).all(1) & (q.min(1) < hi - 2e-3).all(1)
        centre = p[f].mean(1)
        over &= (abs(centre[:, 0] - hub[0]) < .35) & (centre[:, 2] < hub[2] + .1)
        # Only triangles that are about as large on the dashboard as in the picture belong to the panel.
        ids = np.nonzero(over)[0]
        if not len(ids):
            continue
        share = np.prod(np.minimum(q[ids].max(1), hi) - np.maximum(q[ids].min(1), lo), axis=1)
        if best is None or share.sum() / np.prod(hi - lo) > best[0]:
            best = (share.sum() / np.prod(hi - lo), ids, lo, hi, share)
    if best is None:
        return None
    _, ids, lo, hi, share = best
    main = ids[share >= share.max() * .25]
    a = np.column_stack([u[f[main]].reshape(-1, 2), np.ones(3 * len(main))])
    fit = np.linalg.lstsq(a, p[f[main]].reshape(-1, 3), rcond=None)[0]
    corners = np.array([[lo[0], lo[1], 1], [hi[0], lo[1], 1], [hi[0], hi[1], 1], [lo[0], hi[1], 1]]) @ fit
    order = sorted(range(4), key=lambda k: -corners[k][1])
    top, low = sorted(order[:2], key=lambda k: corners[k][0]), sorted(order[2:], key=lambda k: corners[k][0])
    quad = corners[[top[0], top[1], low[1], low[0]]]
    # In front of the modelled rings around the dials, so that none of them covers the moving needles.
    right, down = quad[1] - quad[0], quad[3] - quad[0]
    normal = np.cross(down, right)
    normal /= np.linalg.norm(normal)
    q = p[np.unique(f)] - quad[0]
    near = q @ normal
    a, b = q @ right / (right @ right), q @ down / (down @ down)
    ring = near[(a > 0) & (a < 1) & (b > 0) & (b < 1) & (near > 0) & (near < .035)]
    return quad + normal * ((ring.max() if len(ring) else 0) + .002)


def flat_patch(mesh, keep, middle=None):
    """Largest flat group of triangles facing the driver, as a quad: a mirror glass."""
    p, f = mesh[0], mesh[4]
    way = np.cross(p[f[:, 2]] - p[f[:, 0]], p[f[:, 1]] - p[f[:, 0]])
    area = np.linalg.norm(way, axis=1)
    way /= np.maximum(area, 1e-12)[:, None]
    way *= np.sign((way * mesh[1][f].mean(1)).sum(1))[:, None]
    ids = np.nonzero(keep & (way[:, 2] > .6) & (area > 1e-6))[0]
    best = None
    left = set(ids)
    while left:
        k = max(left, key=lambda i: area[i])
        same = [i for i in left if way[i] @ way[k] > .985 and abs((p[f[i]].mean(0) - p[f[k]].mean(0)) @ way[k]) < .006 and np.linalg.norm(p[f[i]].mean(0) - p[f[k]].mean(0)) < .2]
        total = area[same].sum()
        if middle is not None and abs(np.average(p[f[same]].mean(1)[:, 0], weights=area[same])) > middle:
            total *= .01
        if best is None or total > best[0]:
            best = (total, same, way[k])
        left -= set(same) | {k}
    if best is None:
        return None
    q = p[np.unique(f[best[1]])]
    normal = best[2]
    right = np.cross([0, 1, 0], normal)
    right /= np.linalg.norm(right)
    up = np.cross(normal, right)
    m = q.mean(0)
    a, b = (q - m) @ right, (q - m) @ up
    high = ((q - m) @ normal).max() + .002
    x0, x1, y0, y1 = a.min() * .94 + a.max() * .06, a.max() * .94 + a.min() * .06, b.min() * .94 + b.max() * .06, b.max() * .94 + b.min() * .06
    return np.array([m + right * x + up * y + normal * high for x, y in ((x0, y1), (x1, y1), (x1, y0), (x0, y0))])


def profile(glass, body, cabin):
    """Roof line and window frame measured on the panes."""
    p, n, f = glass[0], glass[1], glass[4]
    c, way = p[f].mean(1), n[f].mean(1)
    size = np.linalg.norm(np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]), axis=1)
    ahead = way[:, 2] < -.35
    screen = p[np.unique(f[ahead & (c[:, 2] < np.average(c[:, 2], weights=size))])]
    behind = (way[:, 2] > .25) & (c[:, 2] > screen[:, 2].max() + .5)
    tail = p[np.unique(f[behind])] if behind.any() else None
    mid = spread(body)
    mid = mid[np.abs(mid[:, 0]) < .45]
    foot, top = screen[:, 2].min(), screen[:, 2].max()
    low = float(screen[np.argmin(screen[:, 2]), 1])
    if tail is not None:
        t0, t1, tlow = float(tail[:, 2].min()), float(tail[:, 2].max()), float(tail[:, 1].min())
    else:
        t0, t1, tlow = top + 1.2, top + 1.7, low
    t1 = max(t1, t0 + .05)
    # The roof itself, not lamps on a bar behind it.
    roof = float(mid[(mid[:, 2] > top) & (mid[:, 2] < max(t0, top + .3))][:, 1].max())
    line = lambda z: float(mid[np.abs(mid[:, 2] - z) < .08][:, 1].max()) if (np.abs(mid[:, 2] - z) < .08).any() else roof
    edge = body[0][(body[0][:, 1] > roof - .09) & (body[0][:, 2] > top - .1) & (body[0][:, 2] < t0 + .1)]
    return [[round(float(foot), 3), round(low, 3)], [round(float(top), 3), round(line(top + .03), 3)], [round(t0, 3), round(line(t0 - .03), 3)], [round(t1, 3), round(tlow, 3)]], float(np.abs(edge[:, 0]).max()), roof, float(screen[:, 1].max())


def process(job):
    folder, lib, car = job
    library(lib)
    model, uid, extra = CARS[car]
    parts, images = read(folder, uid)
    groups, half_base, plates = sort_out(parts, images, extra.get('plain', False))
    body, inside, glass, steer = (weld(groups[k]) for k in ('body', 'inside', 'glass', 'steer'))
    wheels = groups['wheels']
    assert len(wheels) == 4 and len(steer[4]) > 100, car
    roof_line, cant, roof, screen_top = profile(glass, weld([body, inside]), inside)
    roof_line = extra.get('roof', roof_line)
    # --- the cabin ---
    axis, hub, rim_radius = bake.column(steer[0])
    up, back = extra.get('seat', (.265, .43))
    eye = np.array([hub[0], min(hub[1] + up, screen_top - .10), hub[2] + back]) + extra.get('eye', (0, 0, 0))
    solid = weld([body, inside])
    cowl = roof_line[0][0] + extra.get('cowl', 0.0)
    shown = np.zeros(len(solid[4]), bool)
    small_p, small_f, of = fine(solid[0], solid[4])
    for lean in ((0, 0, 0), (0, .06, 0), (0, -.06, 0), (.08, 0, -.06), (-.08, 0, -.06)):
        shown[of[bake.seen_from(small_p, small_f, eye + lean, 480)]] = True
    ahead = solid[0][solid[4]][:, :, 2].max(1) < cowl
    cabin, nose = cut(solid, shown & ~ahead), cut(solid, shown & ahead)
    # Painted sheets inside the doors: trim, as the artist left nothing there.
    f = cabin[4]
    centre = cabin[0][f].mean(1)
    wide = np.abs(solid[0][:, 0]).max()
    swap = (cabin[2][f[:, 0], 0] == PAINT) & (centre[:, 2] > cowl + .10) & ((centre[:, 1] < roof_line[0][1] - .06) | (centre[:, 1] < roof_line[0][1] + .05) & (np.abs(centre[:, 0]) < wide - .06))
    # The same for pillars and roof rails; the housings of the door mirrors stand further out.
    swap |= (cabin[2][f[:, 0], 0] == PAINT) & (centre[:, 1] > roof_line[0][1] + .10) & (centre[:, 2] > cowl + .10) & (np.abs(centre[:, 0]) < cant + .12)
    ids = f[swap].reshape(-1)
    at = len(cabin[0])
    cabin = [np.concatenate([a, b]) for a, b in zip(cabin[:4], (cabin[0][ids], cabin[1][ids], np.tile([MATTE, CABIN_ZONE], (len(ids), 1)), np.tile([.17, .175, .185], (len(ids), 1))))] + [f.copy(), np.concatenate([cabin[5], np.tile(WHITE, (len(ids), 1))])]
    cabin[4][swap] = np.arange(at, at + len(ids)).reshape(-1, 3)
    rim = [steer[0] - hub, *steer[1:]]
    dials = cluster(inside, hub)
    clear = slice(None)
    if dials is not None and 'cluster' not in extra:
        # The modelled rings of the old dials would stick out through the working ones.
        right, down = dials[1] - dials[0], dials[3] - dials[0]
        normal = np.cross(down, right)
        q = cabin[0][cabin[4]] - dials[0]
        small = np.ptp(q, axis=1).max(1) < .12
        q = q.mean(1)
        u, v, off = q @ right / (right @ right), q @ down / (down @ down), q @ normal / np.linalg.norm(normal)
        clear = ~(small & (u > -.01) & (u < 1.01) & (v > -.04) & (v < 1.04) & (off > -.008) & (off < .07))
    pack(OUT / f'{car}-cabin.bin', [cut(cabin, clear)])
    pack(OUT / f'{car}-nose.bin', [nose])
    pack(OUT / f'{car}-rim.bin', [rim])
    # --- panes ---
    c = inside[0][inside[4]].mean(1)
    mirror = flat_patch(inside, (np.abs(c[:, 0]) < .22) & (c[:, 1] > eye[1] - .05) & (c[:, 2] < eye[2] - .15) & (c[:, 2] > cowl), .07)
    c = body[0][body[4]].mean(1)
    side = flat_patch(body, (c[:, 0] < -cant) & (c[:, 1] > roof_line[0][1] - .22) & (c[:, 1] < eye[1] + .1) & (c[:, 2] < eye[2] - .2) & (c[:, 2] > cowl - .5) & (body[2][body[4][:, 0], 1] != DECAL))
    panes = {k: v for k, v in (('cluster', dials), ('mirror', mirror), ('left', side)) if v is not None}
    for key in ('cluster', 'mirror', 'left'):
        if key in extra:
            panes[key] = np.array(extra[key], float)
    if 'left' in panes:
        q = panes['left']
        panes['right'] = np.array([[-q[i][0], q[i][1], q[i][2]] for i in (1, 0, 3, 2)])
    # --- what the street sees ---
    whole = weld([body, inside, steer])
    whole = cut(whole, outside(whole))
    right_front = min((w for w in wheels if w[0][0] > 0), key=lambda w: w[0][2])
    tracks = [float(np.mean([abs(w[0][0]) for w in wheels if (w[0][2] < 0) == (k == 0)])) for k in range(2)]
    radius = float(np.mean([w[1] for w in wheels]))
    h, r, wheel = right_front
    wheel = weld([wheel])
    wheel[0] = (wheel[0] - h) / [1, r, r]
    wheel[1] = wheel[1] * [1, r, r]
    wheel[1] /= np.maximum(np.linalg.norm(wheel[1], axis=1, keepdims=True), 1e-9)
    counts = {}
    for level, (b, w, e) in enumerate(((3400, 190, .05), (6800, 420, .03), (12500, 800, .015), (30000, 1300, .01))):
        bm, wm = simplify(whole, b, e), simplify(wheel, w)
        pack(OUT / f'{car}-body-{level}.bin', [bm, glass])
        pack(OUT / f'{car}-wheel-{level}.bin', [wm])
        counts[level] = [len(bm[4]) + len(glass[4]), len(wm[4])]
    # Traffic distance: no cabin, dark panes, wheels in the same mesh.
    shell = weld([body, *[[*glass[:3], np.tile([.10, .13, .18], (len(glass[0]), 1)), *glass[4:]]]])
    shell = cut(shell, (shell[2][shell[4][:, 0], 1] != DECAL))
    shell = simplify(cut(shell, outside(shell, 260)), 1900, .2)
    small = simplify(wheel, 190)
    far = [shell]
    for k in range(2):
        for s in (-1, 1):
            turn = np.array([s, 1, s])
            far.append([small[0] * [1, radius, radius] * turn + [s * tracks[k], radius, half_base * (-1, 1)[k]], small[1] * turn, *small[2:]])
    far = weld(far)
    pack(OUT / f'{car}-body-far.bin', [far])
    counts['far'] = [len(far[4]), 0]
    both = weld([whole, glass])
    size = np.abs(both[0]).max(0)
    gauge = maps(both, float(size[2]), float(both[0][:, 1].max()))
    sill = roof_line[0][1]
    low = both[0][(both[0][:, 1] < sill) & (both[0][:, 1] > .3) & (np.abs(both[0][:, 2]) < half_base)]
    width = float(np.percentile(np.abs(low[:, 0]), 98))
    info = {'gauge': gauge, 'rim': .72, 'track': tracks[0], 'tracks': tracks, 'high': [float(size[0]), float(max(roof, cabin[0][:, 1].max())), float(size[2])], 'baked': bake.VERSION,
            'eye': eye.round(4).tolist(), 'cowl': round(float(cowl), 4), 'steering': {'at': hub.round(4).tolist(), 'axis': axis.round(4).tolist(), 'radius': round(rim_radius, 4)},
            'panes': {k: np.round(v, 4).tolist() for k, v in panes.items()}, 'triangles': counts, 'radius': round(radius, 4), 'axles': [round(-half_base, 4), round(half_base, 4)]}
    (OUT / f'{car}.json').write_text(json.dumps(info))
    row = {'id': car, 'series': True, 'axles': [round(-half_base, 3), round(half_base, 3)], 'radius': round(radius, 3), 'track': [round(t, 3) for t in tracks],
           'radii': [round(float(np.mean([w[1] for w in wheels if (w[0][2] < 0) == (k == 0)])), 3) for k in range(2)],
           'tracks': [round(t, 3) for t in tracks], 'tyre': extra.get('tyre', 0), 'real_wheel': True, 'size': [round(float(size[2]), 3), round(width, 3), round(sill, 3), round(roof, 3)],
           'roof': roof_line, 'glass': [roof_line[1][0], roof_line[2][0]], 'cant': round(cant, 3), 'eye': round(float(eye[1]), 3), 'plate': f'AZ-{100 + model * 37}', 'plates': sorted(plates, key=lambda q: -q[3]), 'fit': True}
    row |= {'aero': extra['aero']} if 'aero' in extra else {}
    text = json.dumps(row)
    print(f'{car}: inside {len(inside[4])}, whole {len(whole[4])}, levels {counts}, cabin {int((shown & ~ahead).sum())} nose {int((shown & ahead).sum())}, hub {hub.round(3)} r {rim_radius:.3f} axis {axis.round(2)} eye {eye.round(3)} panes {sorted(panes)}', flush=True)
    return model, text


def main():
    folder, lib = sys.argv[1:3]
    OUT.mkdir(parents=True, exist_ok=True)
    wanted = sys.argv[3:] or list(CARS)
    if len(wanted) == len(CARS):
        atlas(folder)
    with ProcessPoolExecutor(3) as pool:
        rows = sorted(pool.map(process, [(folder, lib, car) for car in wanted]))
    (OUT / 'series-data.txt').write_text(''.join(f'\t{model}: {text},\n' for model, text in rows))


if __name__ == '__main__':
    main()
