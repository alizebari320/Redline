#!/usr/bin/env python3
"""Turn licensed source models into the game's own car meshes.

    python3 -m venv venv && venv/bin/pip install numpy meshoptimizer==0.2.30a0
    venv/bin/python -I scripts/import-cars.py DOWNLOADS [--only NAME]
    godot --headless --path . --script res://scripts/pack-cars.gd

DOWNLOADS holds the files named in docs/assets.json; each is checked against its
sha256 before it is opened. The first step writes raw levels of detail to
.godot/cars/, the second packs them into vehicles/models/. Nothing in the running
game depends on a model importer, and no source file enters the repository.

What happens to a model: it is turned to face -Z and scaled to its catalog entry,
every material becomes one of the game's finishes (see car_mesh.gd), makers' marks
are dropped, triangles nobody can see are removed, and the rest is simplified to
four near levels and one for traffic. Each of those carries its own far levels.
Simplification keeps original vertices, so the original shading normals survive.
"""

import argparse
import ctypes
import hashlib
import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

import meshoptimizer as mo  # noqa: E402
import numpy as np  # noqa: E402

from glb import Glb  # noqa: E402

# The Python wrapper declares no C types, so ctypes refuses its floats.
_lib = mo.simplifier.lib
_many, _size, _real = ctypes.c_void_p, ctypes.c_size_t, ctypes.c_float
_lib.meshopt_simplifyWithAttributes.argtypes = [_many, _many, _size, _many, _size, _size, _many, _size, _many, _size, _many, _size, _real, ctypes.c_uint, _many]
_lib.meshopt_simplifyWithAttributes.restype = _size

MATTE, COAT, GLASS, METAL, TAIL, STOP, HEAD = range(7)
LED = 9
SECOND, LEATHER, RIMS, CALIPERS, LAMPS = range(1, 6)
LEVELS = ["far", "0", "1", "2", "3"]


def part(group, finish, tint, zone=0):
    """Where a source material goes: groups are joined with "+", tint is sRGB."""
    return {"groups": group.split("+"), "finish": finish, "tint": tint, "zone": zone}


INK, CARBON, GRAPHITE, STEEL, ALLOY = "0b0e14", "1b202a", "353c48", "84919e", "d1dce5"
PAINT = part("shell", COAT, "ffffff")
LENS, ICE, AMBER = "e3172b", "c1eeff", "ffa22b"

# Rules are tried in order against "node|material"; None drops the part.
KAIRO = [
    ("MirrorColor1", PAINT), ("MirrorColor2", part("shell", COAT, "2b2f36", 1)),
    ("License", None), ("Emblem", None), ("BodyUnderside", None), ("Engine|", None), ("Axles", None), ("Pedal", part("cabin", METAL, STEEL)),
    ("WindshieldWipers", part("shell", MATTE, INK)),
    ("BrakeDisc", part("wheel", METAL, "9aa3ad")), ("BrakePad", part("caliper", COAT, "c8202a", CALIPERS)),
    ("|Rim1", part("wheel", METAL, "6a727e", RIMS)), ("|Rim2", part("wheel", METAL, "e2e7ec", RIMS)), ("|Tire", None),
    ("SteeringDash|", part("binnacle", MATTE, INK)),
    ("SteeringWheel01", part("rim+inside", MATTE, "7c1a20", LEATHER)), ("SteeringWheel", part("rim+inside", MATTE, "1c1f26")),
    ("SteeringCylinder", part("rim+inside", MATTE, "252a33")), ("SteeringHandle", part("cabin", METAL, "9aa4b0")), ("Steering", part("cabin+inside", MATTE, "1c1f26")),
    ("Floormat", part("inside+cabin", MATTE, "14161b")),
    ("|Interior 3", part("inside+cabin", MATTE, "471419", LEATHER)), ("|Interior 2", part("inside+cabin", MATTE, "30333c", LEATHER)),
    ("|Interior 1", part("inside+cabin", MATTE, "23262e")), ("|Panel Sides", part("inside+cabin", MATTE, "2a2d36", LEATHER)),
    ("Seats", part("inside+cabin", MATTE, "16181d")),
    ("|Glass", part("glass", GLASS, "1d2c38")), ("|Mirror", part("shell", GLASS, "a6c3d4")),
    ("|Headlight", part("shell", HEAD, ICE, LAMPS)), ("|Brakelight", part("shell", TAIL, LENS)), ("|Signallight", part("shell", LED, AMBER)),
    ("|Paint 1", part("shell+cabin", COAT, "ffffff")), ("RoofPanel|Paint 2", part("shell+cabin", COAT, "14171c", SECOND)),
    ("|Paint 2", part("shell", COAT, "2b2f36", SECOND)),
    ("|Hardware", part("inside+cabin", METAL, "aab2bb")), ("|Mechanical", part("shell+cabin", MATTE, "1a1d24")),
    ("InteriorCage", part("inside+cabin", MATTE, "20242c")), ("InteriorFloor", part("inside+cabin", MATTE, "14161b")),
    ("InteriorPillar", part("inside+cabin", MATTE, "2a2d35")), ("Interior", part("inside+cabin", MATTE, "1c1f26")),
    ("", part("shell+cabin", MATTE, INK)),
]

def concept(extra=()):
    """The cars of drcollect/collect-cars share their material names."""
    return list(extra) + [
        ("_Tyre|", None), ("_Tread|", None), ("_Brake|", None), ("Endurance_Void", part("shell", MATTE, INK)), ("_Seam|", part("shell", MATTE, INK)),
        ("_Ring|", part("wheel", LED, ICE)), ("_Cap|", part("wheel", METAL, "20242b", RIMS)), ("_Disc|", part("wheel", METAL, "59626e", RIMS)),
        ("_Cover|", part("wheel", METAL, "b9c1c9", RIMS)), ("_Lip|", part("wheel", METAL, "d6dce2", RIMS)), ("_Nut", part("wheel", METAL, "c9ced4")),
        ("_Rim|", part("wheel", METAL, "3a414c", RIMS)), ("_Spokes|", part("wheel", METAL, "59626e", RIMS)), ("_Hub|", part("wheel", METAL, "84919e", RIMS)),
        ("MirrorGlass", part("shell", GLASS, "a6c3d4")), ("|Glass", part("glass", GLASS, "1a2732")),
        ("|Light_Red", part("shell", TAIL, LENS)), ("|Light_White", part("shell", HEAD, ICE, LAMPS)),
        ("Paint", PAINT), ("|Metal_Brushed", part("shell", METAL, "9aa4ae")), ("|Wheel_Disc", part("shell", METAL, "6b7580")),
        ("|Carbon_Dark", part("shell", MATTE, CARBON)), ("", part("shell", MATTE, INK)),
    ]


CARS = {
    "solstice_r": {
        "asset": "collect-hypercar", "rules": concept([("WingTip", part("shell", LED, ICE)), ("Hypercar_Wing|", part("shell", MATTE, CARBON))]),
        "axles": (1.466, -1.763), "fit": (-1.385, 1.390), "scale": (0.985, 0.965), "ends": (2.20, 2.16), "radius": (0.414, 0.362), "stance": (0.845, 0.845),
        "raised": {"_Intake|": 0.007, "_Scoop|": 0.007, "_Diffuser|": 0.007, "_FrontLight|": 0.016},
        "wheel": "Wheel_RL", "opaque": True, "seats": [(-0.30, 0.16, 0.02, 0.92), (0.30, 0.16, 0.02, 0.92)], "tub": (0.58, 0.34, -1.05, 0.75),
        "budget": {"3": (34000, 6000, 3000, 2400), "2": (17000, 3000, 1500, 1300), "1": (7600, 1200, 600, 520), "0": (3600, 500, 300, 200), "far": (2900, 300, 220, 60)},
    },
    "auriga_nocturne": {
        "asset": "collect-endurance", "rules": concept(),
        "axles": (1.597, -1.655), "fit": (-1.475, 1.455), "scale": (1.0, 1.0), "ends": (2.36, 2.33), "radius": (0.405, 0.378), "stance": (0.84, 0.84),
        "glass_to": -0.17, "wheel": "Wheel_RL", "opaque": True, "seats": [(-0.17, 0.10, -0.02, 0.86)], "tub": (0.42, 0.30, -1.20, 0.55),
        "budget": {"3": (40000, 3000, 3000, 2400), "2": (20000, 1500, 1500, 1300), "1": (8200, 800, 600, 560), "0": (4000, 400, 300, 220), "far": (3100, 200, 220, 60)},
    },
    "terrax_bastion": {
        "asset": "collect-rally", "rules": concept([("Spring", part("shell", METAL, "c8202a"))]),
        "axles": (1.645, -1.605), "fit": (-1.390, 1.390), "scale": (0.93, 0.94), "ends": (2.10, 2.06), "radius": (0.517, 0.438), "stance": (0.845, 0.845),
        "wheel": "Wheel_RL", "hard": True, "opaque": True, "seats": [(-0.36, 0.52, 0.04, 0.95), (0.36, 0.52, 0.04, 0.95)], "tub": (0.72, 0.60, -0.95, 0.80),
        "budget": {"3": (36000, 6000, 1300, 3600), "2": (19000, 3000, 900, 1900), "1": (6900, 1000, 400, 560), "0": (4200, 500, 300, 280), "far": (3200, 300, 220, 70)},
    },
    "kairo_s1": {
        "asset": "carconcept", "rules": KAIRO,
        "axles": (1.488, -1.312), "fit": (-1.378, 1.340), "scale": (0.945, 0.975), "ends": (2.215, 2.10), "radius": (0.385, 0.352), "stance": (0.926, 0.926),
        "wheel": "WheelRearL", "eye": (0.0, 0.975, -0.28), "steering": "InteriorSteeringCylinder", "mirror": "Mirror",
        "budget": {"3": (40000, 9000, 3400, 6000), "2": (20000, 3600, 1800, 2400), "1": (7900, 900, 500, 620), "0": (3300, 420, 260, 260), "far": (2700, 300, 200, 90)},
        "cabin": (26000, 9000), "lining": {"3": 2600, "2": 1600, "1": 800},
    },
}


def srgb(text):
    return [int(text[i:i + 2], 16) for i in (0, 2, 4)] + [255]


class Soup:
    """Indexed triangles with a finish, zone and tint per vertex."""

    def __init__(self):
        self.p, self.n, self.c, self.t, self.f = [np.zeros((0, 3))], [np.zeros((0, 3))], [np.zeros((0, 4))], [np.zeros((0, 2))], [np.zeros((0, 3), int)]
        self.size = 0

    def add(self, p, n, f, look):
        self.p.append(p)
        self.n.append(n)
        self.c.append(np.tile(srgb(look["tint"]), (len(p), 1)))
        self.t.append(np.tile([look["finish"], look["zone"]], (len(p), 1)))
        self.f.append(f + self.size)
        self.size += len(p)
        return self

    def done(self):
        for key in "pnctf":
            value = getattr(self, key)
            if isinstance(value, list):
                setattr(self, key, np.concatenate(value))
        return self

    def faces(self, keep):
        out = Soup()
        used, back = np.unique(self.f[keep], return_inverse=True)
        out.p, out.n, out.c, out.t, out.f = self.p[used], self.n[used], self.c[used], self.t[used], back.reshape(-1, 3)
        out.size = len(used)
        return out

    def __add__(self, other):
        out = Soup()
        for a in (self, other):
            if len(a.f):
                for key in "pnct":
                    getattr(out, key).append(getattr(a, key))
                out.f.append(a.f + out.size)
                out.size += len(a.p)
        return out.done()


def warp(recipe, p):
    """Source space to the car's: scaled, turned to -Z, axles and ends where the game has them."""
    front, rear = recipe["axles"]
    to_front, to_rear = recipe["fit"]
    high = recipe["ends"]
    z = p[:, 2]
    reach = recipe["reach"]
    # Overhangs are only stretched beyond the wheel arches, which have to stay round.
    clear = recipe["radius"][0] * 1.16
    s = recipe["scale"]
    along = (to_rear - to_front) / (front - rear)
    out = np.empty_like(p)
    out[:, 0] = -p[:, 0] * s[0]
    out[:, 1] = p[:, 1] * s[1] + recipe.get("lift", 0.0)
    nose0, tail0 = front + clear, rear - clear
    mid = to_front + (front - z) * along
    knots = [(reach[1], -high[0]), (nose0, to_front - clear * along), (tail0, to_rear + clear * along), (reach[0], high[1])]
    if knots[0][0] <= nose0 + 0.02:
        knots[0] = (nose0 + 1.0, knots[1][1] - along)
    if knots[3][0] >= tail0 - 0.02:
        knots[3] = (tail0 - 1.0, knots[2][1] + along)
    a = knots[1][1] + (z - nose0) / (knots[0][0] - nose0) * (knots[0][1] - knots[1][1])
    b = knots[2][1] + (z - tail0) / (knots[3][0] - tail0) * (knots[3][1] - knots[2][1])
    out[:, 2] = np.where(z > nose0, a, np.where(z < tail0, b, mid))
    return out


def turned(recipe, p, n):
    """Normals under the same map, by its local scale."""
    step = 1e-3
    grow = np.stack([(warp(recipe, p + d) - warp(recipe, p - d)) @ np.ones(3) / (2 * step) for d in np.eye(3) * step], 1)
    out = n / grow
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)


# --- Removing what cannot be seen -------------------------------------------------

def samples(p, f, pitch):
    a, b, c = p[f[:, 0]], p[f[:, 1]], p[f[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2
    count = np.clip(np.ceil(area / pitch ** 2), 1, 4000).astype(int)
    owner = np.repeat(np.arange(len(f)), count)
    rng = np.random.default_rng(7)
    u, v = rng.random((2, len(owner)))
    over = u + v > 1
    u[over], v[over] = 1 - u[over], 1 - v[over]
    pts = a[owner] + (b - a)[owner] * u[:, None] + (c - a)[owner] * v[:, None]
    middle = (a + b + c) / 3
    corners = [middle * 0.2 + q * 0.8 for q in (a, b, c)]
    every = np.arange(len(f))
    return np.concatenate([pts, middle] + corners), np.concatenate([owner] + [every] * 4)


def from_outside(p, f, pitch=0.008, views=72, low=-0.10):
    """Faces visible from somewhere a camera can go: never from under the road."""
    pts, owner = samples(p, f, pitch * 0.7)
    seen = np.zeros(len(f), bool)
    k = np.arange(views) + 0.5
    lift = low + (1 - low) * k / views
    turn = k * np.pi * (1 + 5 ** 0.5)
    for y, t in zip(lift, turn):
        flat = (1 - y * y) ** 0.5
        way = np.array([flat * np.cos(t), y, flat * np.sin(t)])
        u = np.cross([0.0, 1.0, 0.0], way)
        u = u / np.linalg.norm(u) if np.linalg.norm(u) > 1e-6 else np.array([1.0, 0, 0])
        v = np.cross(way, u)
        grid = np.floor(np.stack([pts @ u, pts @ v], 1) / pitch).astype(int)
        grid -= grid.min(0)
        cell = grid[:, 0] * (grid[:, 1].max() + 1) + grid[:, 1]
        depth = -(pts @ way)
        near = np.full(cell.max() + 1, np.inf)
        np.minimum.at(near, cell, depth)
        seen[owner[depth < near[cell] + pitch * 1.6]] = True
    return seen


def struck(origin, way, p, f, reach):
    """Which rays meet the mesh within reach of their origin."""
    a, e1, e2 = p[f[:, 0]], p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]
    hit = np.zeros(len(origin), bool)
    for i in range(0, len(origin), 400):
        o, d = origin[i:i + 400, None], way[i:i + 400, None]
        h = np.cross(d, e2[None])
        det = (e1[None] * h).sum(2)
        inv = 1.0 / np.where(np.abs(det) < 1e-12, np.inf, det)
        s = o - a[None]
        u = (s * h).sum(2) * inv
        q = np.cross(s, e1[None])
        v = (d * q).sum(2) * inv
        t = (e2[None] * q).sum(2) * inv
        hit[i:i + 400] = ((u >= 0) & (v >= 0) & (u + v <= 1) & (t > 1e-4) & (t < reach) & (np.abs(det) > 1e-12)).any(1)
    return hit


def halved(s, which):
    """The chosen faces in four parts each."""
    f = s.f[which]
    size = len(s.p)
    out = Soup()
    mids = [(s.p[f[:, i]] + s.p[f[:, j]]) / 2 for i, j in ((0, 1), (1, 2), (2, 0))]
    norms = [s.n[f[:, i]] + s.n[f[:, j]] for i, j in ((0, 1), (1, 2), (2, 0))]
    norms = [n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9) for n in norms]
    out.p, out.n = np.concatenate([s.p] + mids), np.concatenate([s.n] + norms)
    out.c, out.t = np.concatenate([s.c] + [s.c[f[:, 0]]] * 3), np.concatenate([s.t] + [s.t[f[:, 0]]] * 3)
    a, b, c = (np.arange(len(f)) + size + k * len(f) for k in range(3))
    new = np.concatenate([np.stack(x, 1) for x in ((f[:, 0], a, c), (a, f[:, 1], b), (c, b, f[:, 2]), (a, b, c))])
    out.f = np.concatenate([s.f[~which], new])
    out.size = len(out.p)
    return out


def beneath(shell, glass, rounds):
    """Splits a closed body along the edge of its canopy: (body, what the glass covers)."""
    glass = softer(glass, min(3000, len(glass.f)))
    low, high = glass.p.min(0) - 0.05, glass.p.max(0) + 0.05
    def covered(p, n):
        near = ((p > [low[0], -9, low[2]]) & (p < high)).all(1)
        out = np.zeros(len(p), bool)
        k = np.nonzero(near)[0]
        up = np.tile([0.0, 1.0, 0.0], (len(k), 1))
        # (a hair off the surface, so that glass lying on the paint counts)
        out[k] = struck(p[k] - n[k] * 0.012, n[k], glass.p, glass.f, 1.6) & (struck(p[k] - up * 0.012, up, glass.p, glass.f, 0.9) | (n[k][:, 2] < -0.5))
        return out
    for _ in range(rounds):
        at = covered(shell.p, shell.n)[shell.f]
        mixed = at.any(1) & ~at.all(1)
        long = np.linalg.norm(shell.p[shell.f] - shell.p[np.roll(shell.f, 1, 1)], axis=2).max(1) > 0.02
        if not (mixed & long).any():
            break
        shell = halved(shell, mixed & long)
    middle, n = shell.p[shell.f].mean(1), shell.n[shell.f].sum(1)
    under = covered(middle, n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9))
    return shell.faces(np.nonzero(~under)[0]), shell.faces(np.nonzero(under)[0])


def from_eye(p, f, eye, pitch=0.0045):
    """Faces the driver can see, moving the head a little."""
    pts, owner = samples(p, f, 0.005)
    seen = np.zeros(len(f), bool)
    for shift in ([0, 0, 0], [0.09, 0.02, 0], [-0.09, 0.02, 0], [0, 0.07, -0.08], [0, -0.06, 0.05], [0, 0.05, 0.10]):
        d = pts - (np.array(eye) + shift)
        r = np.linalg.norm(d, axis=1)
        yaw = np.arctan2(d[:, 0], -d[:, 2])
        up = np.arcsin(np.clip(d[:, 1] / np.maximum(r, 1e-6), -1, 1))
        wide = int(np.pi / pitch) + 2
        cell = ((yaw + np.pi) / (2 * pitch)).astype(int) * wide + ((up + np.pi / 2) / pitch).astype(int)
        near = np.full(cell.max() + 1, np.inf)
        np.minimum.at(near, cell, r)
        ok = (r < near[cell] + 0.012) & (np.abs(yaw) < 2.5) & (r > 0.06)
        seen[owner[ok]] = True
    return seen


# --- Levels of detail ---------------------------------------------------------------

def weld(s):
    key = np.concatenate([np.round(s.p, 5), np.round(s.n, 2), s.t, s.c], 1)
    _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
    out = Soup()
    out.p, out.n, out.c, out.t = s.p[first], s.n[first], s.c[first], s.t[first]
    f = back.reshape(-1)[s.f]
    out.f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
    out.size = len(first)
    return out


def simpler(s, f, target, normals=0.35, limit=0.06):
    """Fewer faces over the same vertices; returns them and the error in metres."""
    if len(f) <= target:
        return f, 0.0
    src = np.ascontiguousarray(f.reshape(-1), np.uint32)
    dst = np.zeros_like(src)
    error = np.zeros(1, np.float32)
    points = np.ascontiguousarray(s.p, np.float32)
    count = mo.simplify_with_attributes(dst, src, points, np.ascontiguousarray(s.n, np.float32), np.full(3, normals, np.float32),
                                        target_index_count=int(target) * 3, target_error=limit, options=mo.SIMPLIFY_PRUNE, result_error=error)
    out = dst[:count].reshape(-1, 3).astype(int)
    return out, float(error[0]) * mo.simplify_scale(points)


def rougher(s, target):
    """For rims in the distance: merges parts that simpler() has to keep apart."""
    src = np.ascontiguousarray(s.f.reshape(-1), np.uint32)
    dst = np.zeros_like(src)
    count = mo.simplify_sloppy(dst, src, np.ascontiguousarray(s.p, np.float32), target_index_count=int(target) * 3, target_error=0.5)
    return tidy(s.faces(np.arange(len(s.f)))) if count == 0 else _with(s, dst[:count].reshape(-1, 3).astype(int))


def _with(s, f):
    out = Soup()
    out.p, out.n, out.c, out.t, out.f, out.size = s.p, s.n, s.c, s.t, f, len(s.p)
    return tidy(out)


def softer(s, target):
    """Simplify a faceted model: hard edges split its vertices, which would lock them in
    place, so join by position first and find the edges again afterwards."""
    key = np.concatenate([np.round(s.p, 4), s.t, s.c], 1)
    _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
    one = Soup()
    one.p, one.n, one.c, one.t = s.p[first], np.zeros((len(first), 3)), s.c[first], s.t[first]
    np.add.at(one.n, back.reshape(-1), s.n)
    one.n /= np.maximum(np.linalg.norm(one.n, axis=1, keepdims=True), 1e-9)
    f = back.reshape(-1)[s.f]
    f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
    f, _ = simpler(one, f, target, 0.05, 0.12)
    flat = np.cross(one.p[f[:, 1]] - one.p[f[:, 0]], one.p[f[:, 2]] - one.p[f[:, 0]])
    unit = flat / np.maximum(np.linalg.norm(flat, axis=1, keepdims=True), 1e-12)
    # Corners share a normal with the neighbours that turn less than 38 degrees. Positions, not
    # vertices: paint and trim meet in one place.
    _, spot = np.unique(np.round(one.p, 4), axis=0, return_inverse=True)
    corner = spot.reshape(-1)[f].reshape(-1)
    order = np.argsort(corner, kind="stable")
    starts = np.searchsorted(corner[order], np.arange(corner.max() + 2))
    normals = np.zeros((len(corner), 3))
    for a, b in zip(starts, starts[1:]):
        here = order[a:b]
        faces = here // 3
        near = unit[faces] @ unit[faces].T > 0.79
        normals[here] = near @ flat[faces]
    normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-12)
    out = Soup()
    flat_index = f.reshape(-1)
    out.p, out.n, out.c, out.t = one.p[flat_index], normals, one.c[flat_index], one.t[flat_index]
    out.f, out.size = np.arange(len(flat_index)).reshape(-1, 3), len(flat_index)
    return tidy(weld(out))


def level(groups, budget, soft=False):
    """One level: each group cut to its own budget, joined, with farther levels over the same vertices."""
    whole = Soup().done()
    for s, target in zip(groups, budget):
        if s is None or not len(s.f) or target <= 0:
            continue
        if soft and len(s.f) > target:
            whole = whole + softer(s, target)
            continue
        f, _ = simpler(s, s.f, target)
        whole = whole + _with(s, f)
    return tidy(whole)


def parked(recipe, rim, steps=14):
    """Four plain wheels standing under a traffic car, which has no moving ones."""
    reach = np.abs(rim.p[:, 1:]).max()
    line = [(-0.12, 0.90), (-0.10, 1.0), (0.10, 1.0), (0.128, 0.94), (0.131, reach)]
    turn = np.arange(steps) * 2 * np.pi / steps
    tyre = Soup()
    for (xa, ra), (xb, rb) in zip(line, line[1:]):
        slope = np.array([rb - ra, xa - xb]) / np.hypot(rb - ra, xb - xa)
        ring = lambda x, r: np.stack([np.full(steps, x), np.cos(turn) * r, np.sin(turn) * r], 1)
        normal = np.stack([np.full(steps, -slope[0]), -slope[1] * np.cos(turn), -slope[1] * np.sin(turn)], 1)
        i = np.arange(steps)
        j = (i + 1) % steps
        faces = np.concatenate([np.stack([i, j, j + steps], 1), np.stack([i, j + steps, i + steps], 1)])
        tyre.add(np.concatenate([ring(xa, ra), ring(xb, rb)]), np.concatenate([normal, normal]), faces, part("", MATTE, "151820"))
    wheel = tyre.done() + rim
    out = Soup().done()
    for side in (-1, 1):
        for z, x in zip(recipe["fit"], recipe["stance"]):
            one = Soup()
            one.p = wheel.p * [side, recipe["radius"][1], side * recipe["radius"][1]] + [side * x, recipe["radius"][1], z]
            one.n, one.c, one.t, one.f, one.size = wheel.n * [side, 1, side], wheel.c, wheel.t, wheel.f, len(wheel.p)
            out = out + one
    return out


def tidy(s):
    flat = np.ascontiguousarray(s.f.reshape(-1), np.uint32)
    ordered = np.zeros_like(flat)
    mo.optimize_vertex_cache(ordered, flat, len(flat), len(s.p))
    f = ordered.reshape(-1, 3).astype(int)
    used, back = np.unique(f.reshape(-1), return_index=True)
    order = used[np.argsort(back)]
    place = np.empty(len(s.p), int)
    place[order] = np.arange(len(order))
    out = Soup()
    out.p, out.n, out.c, out.t, out.f, out.size = s.p[order], s.n[order], s.c[order], s.t[order], place[f], len(order)
    return out


def blob(s, far=()):
    """Vertices, faces and far levels as read by scripts/pack-cars.gd."""
    f = s.f[:, [0, 2, 1]]  # Godot's front faces run clockwise
    out = struct.pack("<II", len(s.p), f.size)
    out += s.p.astype("<f4").tobytes() + s.n.astype("<f4").tobytes() + s.t.astype("<f4").tobytes() + s.c.astype("u1").tobytes() + f.astype("<i4").tobytes()
    lods, last = [], len(s.f)
    for target in far:
        small, error = simpler(s, s.f, target, 0.12, 0.35)
        if len(small) < last * 0.8 and len(small) > 20:
            lods.append((max(error, 0.002 if not lods else lods[-1][0] * 1.6), small))
            last = len(small)
    out += struct.pack("<I", len(lods))
    for error, small in lods:
        out += struct.pack("<fI", error, small.size) + small[:, [0, 2, 1]].astype("<i4").tobytes()
    return out, [len(s.f)] + [len(small) for _, small in lods]


# --- Measuring for body kits ---------------------------------------------------------

def gauge(s, half, high):
    """Height of the top, width of the side and depth of both ends on coarse grids."""
    pts, _ = samples(s.p, s.f, 0.006)
    pts[:, 0] = np.abs(pts[:, 0])
    out = {}
    nx, ny, nz = 24, 32, 96
    lo_z, hi_z = -half - 0.05, half + 0.05
    for name, u, v, w, nu, nv, ru, rv in (
            ("top", pts[:, 0], pts[:, 2], pts[:, 1], nx, nz, (0, 1.1), (lo_z, hi_z)),
            ("side", pts[:, 1], pts[:, 2], pts[:, 0], ny, nz, (0, high), (lo_z, hi_z)),
            ("front", pts[:, 0], pts[:, 1], -pts[:, 2], nx, ny, (0, 1.1), (0, high)),
            ("back", pts[:, 0], pts[:, 1], pts[:, 2], nx, ny, (0, 1.1), (0, high))):
        i = np.clip(((u - ru[0]) / (ru[1] - ru[0]) * nu).astype(int), 0, nu - 1)
        j = np.clip(((v - rv[0]) / (rv[1] - rv[0]) * nv).astype(int), 0, nv - 1)
        grid = np.full((nu, nv), -np.inf)
        np.maximum.at(grid, (i, j), w)
        # Holes take the value of the nearest filled cell.
        for _ in range(nu + nv):
            empty = ~np.isfinite(grid)
            if not empty.any():
                break
            pad = np.pad(grid, 1, constant_values=-np.inf)
            best = np.max([pad[:-2, 1:-1], pad[2:, 1:-1], pad[1:-1, :-2], pad[1:-1, 2:]], axis=0)
            grid[empty] = best[empty]
        out[name] = {"size": [nu, nv], "u": list(ru), "v": list(rv), "data": [round(float(x), 4) for x in grid.reshape(-1)]}
    return out


# --- One car ---------------------------------------------------------------------------

def furnish(recipe, assets, downloads):
    """Seats and a dark tub for a source without a cabin. The seat is the middle one of the concept car."""
    out = Soup().done()
    wide, low, front, back = recipe["tub"]
    high = recipe.get("tub_high", low + 0.36)
    box = Soup()
    for corners, normal, tint in (
            ([(-wide, low, front), (wide, low, front), (wide, low, back), (-wide, low, back)], (0, 1, 0), "0d0f13"),
            ([(-wide, low, back), (wide, low, back), (wide, high, back + 0.12), (-wide, high, back + 0.12)], (0, 0, -1), "15181e"),
            ([(-wide, low, front), (-wide, low, back), (-wide, high, back + 0.12), (-wide, high, front)], (1, 0, 0), "15181e"),
            ([(wide, low, front), (wide, low, back), (wide, high, back + 0.12), (wide, high, front)], (-1, 0, 0), "15181e"),
            ([(-wide, high - 0.02, front), (wide, high - 0.02, front), (wide, high - 0.05, front + 0.55), (-wide, high - 0.05, front + 0.55)], (0, 1, 0), "1c1f26"),
            ([(-wide, high - 0.05, front + 0.55), (wide, high - 0.05, front + 0.55), (wide, low, front + 0.48), (-wide, low, front + 0.48)], (0, 0, 1), "23262e")):
        p = np.array(corners, float)
        f = np.array([[0, 1, 2], [0, 2, 3]])
        if np.cross(p[1] - p[0], p[2] - p[0]) @ normal < 0:
            f = f[:, [0, 2, 1]]
        box.add(p, np.tile(np.array(normal, float), (4, 1)), f, part("", MATTE, tint, LEATHER))
    out = out + box.done()
    seat = Soup()
    for p in Glb(downloads / assets["carconcept"]["file"]).parts():
        if not p["node"].startswith("InteriorSeats"):
            continue
        middle = p["points"][p["faces"]].mean(1)
        keep = (np.abs(middle[:, 0]) < 0.30) & (middle[:, 2] > -0.42)
        tint = {"InteriorSeatsColor1": "6d3a2a", "InteriorSeatsColor2": "30333c"}.get(p["node"], "1b1e25")
        used, back = np.unique(p["faces"][keep], return_inverse=True)
        if len(used):
            seat.add(p["points"][used] * [-1, 1, -1], p["normals"][used] * [-1, 1, -1], back.reshape(-1, 3), part("", MATTE, tint, LEATHER))
    seat.done()
    for x, y, z, size in recipe["seats"]:
        one = Soup()
        one.p, one.n, one.c, one.t, one.f, one.size = seat.p * size + [x, y - 0.10 * size, z], seat.n, seat.c, seat.t, seat.f, len(seat.p)
        out = out + one
    return out


def lining(shell, target):
    """Dark inner skin: the gaps between panels are real in the source and would show the street behind."""
    painted = shell.faces(np.nonzero((shell.t[shell.f][:, :, 0] == COAT).all(1))[0])
    s = softer(painted, target)
    s.p = s.p - s.n * 0.030
    # Where the coarse skin comes out through the paint it goes.
    n = s.n[s.f].sum(1)
    n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    out = np.zeros(len(s.f), bool)
    painted = softer(painted, min(9000, len(painted.f)))
    for w in ([1, 1, 1], [4, 1, 1], [1, 4, 1], [1, 1, 4]):
        spot = (s.p[s.f] * (np.array(w) / sum(w))[None, :, None]).sum(1)
        out |= struck(spot, -n, painted.p, painted.f, 0.05)
    s = s.faces(np.nonzero(~out)[0])
    s.t = np.tile([float(MATTE), 0.0], (len(s.p), 1))
    s.c = np.tile(srgb("06070a"), (len(s.p), 1))
    return s


def convert(name, recipe, source, out, assets, downloads):
    model = Glb(source)
    parts = model.parts()
    body = np.concatenate([p["points"] for p in parts if "Wheel" not in "/".join(p["path"]) or recipe.get("wheel_in_reach")])
    recipe = dict(recipe, reach=(body[:, 2].min(), body[:, 2].max()))
    groups, dropped = {}, {}
    wheel_name = recipe["wheel"]
    for p in parts:
        full = p["node"] + "|" + p["material"]
        rule = next(rule for pattern, rule in recipe["rules"] if pattern in full)
        if rule is None:
            dropped[p["node"]] = len(p["faces"])
            continue
        if p["normals"] is None:
            raise SystemExit(f"{full} has no normals")
        for group in rule["groups"]:
            if group == "wheel":
                if wheel_name not in "/".join(p["path"]):
                    continue
                groups.setdefault(group, Soup()).add(p["points"], p["normals"], p["faces"], rule)
                continue
            points, normals, faces = warp(recipe, p["points"]), turned(recipe, p["points"], p["normals"]), p["faces"]
            lift = next((by for name_part, by in recipe.get("raised", {}).items() if name_part in full), 0.0)
            points = points + normals * lift  # trim that the source sinks into the paint
            if group == "glass" and "glass_to" in recipe:
                faces = faces[points[faces][:, :, 2].mean(1) < recipe["glass_to"]]
            groups.setdefault(group, Soup()).add(points, normals, faces, rule)
    groups = {key: weld(s.done()) for key, s in groups.items()}
    report = {"dropped": dropped}

    # The outside: what can be seen of the shell and, through the glass, of the cabin.
    empty = Soup().done()
    shell = groups["shell"] + groups.get("caliper", empty)
    inside = groups.get("inside", empty)
    cut = len(shell.f)
    if recipe.get("opaque"):  # a closed body under dark glass: open it up, then furnish it
        shell, tub = beneath(shell, groups["glass"], 0 if recipe.get("hard") else 4)  # flat panels have their own edges there
        tub = tub.faces(np.nonzero(from_outside(tub.p, tub.f))[0])
        tub.t = np.tile([float(MATTE), 0.0], (len(tub.p), 1))
        tub.c = np.tile(srgb("0b0d12"), (len(tub.p), 1))
        both = shell + groups["glass"]
        seen = from_outside(both.p, both.f)[:len(shell.f)]
        shell = shell.faces(np.nonzero(seen)[0]) + tub
        inside = furnish(recipe, assets, downloads)
    else:
        both = shell + inside
        seen = from_outside(both.p, both.f)
        shell, inside = shell.faces(np.nonzero(seen[:cut])[0]), inside.faces(np.nonzero(seen[cut:])[0])
    report["hidden"] = int((~seen).sum())
    glass = groups["glass"]
    middle = glass.p[glass.f].mean(1)
    face = np.cross(glass.p[glass.f[:, 1]] - glass.p[glass.f[:, 0]], glass.p[glass.f[:, 2]] - glass.p[glass.f[:, 0]])
    away = middle - np.stack([np.zeros(len(middle)), np.full(len(middle), 0.55), middle[:, 2] * 0.85], 1)
    glass = glass.faces(np.nonzero((face * away).sum(1) > 0)[0]) if recipe.get("solid_glass", True) else glass

    # The wheel, on its own axle: +X is the outside, radius one in Y and Z.
    wheel = groups["wheel"]
    hub = np.array([wheel.p[:, 0].mean(), (wheel.p[:, 1].min() + wheel.p[:, 1].max()) / 2, (wheel.p[:, 2].min() + wheel.p[:, 2].max()) / 2])
    side = np.sign(hub[0])
    r = recipe["radius"][0]
    hub[0] = side * recipe["stance"][1] / recipe["scale"][0]
    wheel.p = (wheel.p - hub) * [side, 1.0, side] / [1.0 / recipe["scale"][0], r, r]
    wheel.n = wheel.n * [side, 1.0, side]
    if recipe.get("rim_reach"):
        wheel.p[:, 1:] *= recipe["rim_reach"] / np.abs(wheel.p[:, 1:]).max()
    wheel = wheel.faces(np.nonzero(from_outside(wheel.p * [1, r, r], wheel.f, 0.004, 48, -1.0) & (wheel.p[wheel.f][:, :, 0].max(1) > -0.02))[0])

    out.mkdir(parents=True, exist_ok=True)
    counts = {}
    for key, (n_shell, n_inside, n_glass, n_wheel) in recipe["budget"].items():
        soft = key in ("far", "0") or (key == "1" and recipe.get("hard", False))
        solid = level([shell, inside], [n_shell, n_inside], soft)
        if recipe.get("lining", {}).get(key):
            solid = tidy(solid + lining(shell, recipe["lining"][key]))
        pane = level([glass], [n_glass], soft)
        disc = level([wheel], [n_wheel], soft)
        if key == "far":
            disc = rougher(wheel, n_wheel)
            solid = tidy(solid + pane + parked(recipe, disc))
            raw, a = blob(solid, [len(solid.f) // 3, len(solid.f) // 8, 420])
            (out / f"{name}-body-far.bin").write_bytes(struct.pack("<I", 1) + raw)
            counts[key] = {"body": a, "vertices": len(solid.p)}
            continue
        total = len(solid.f)
        raw, a = blob(solid, [total // 3, total // 9, 620])
        raw2, b = blob(pane, [len(pane.f) // 4, 40])
        (out / f"{name}-body-{key}.bin").write_bytes(struct.pack("<I", 2) + raw + raw2)
        raw, c = blob(disc, [n_wheel // 4, 60])
        (out / f"{name}-wheel-{key}.bin").write_bytes(struct.pack("<I", 1) + raw)
        counts[key] = {"body": a, "glass": b, "rim": c, "vertices": len(solid.p) + len(pane.p)}
    everything = shell + glass
    half = max(-everything.p[:, 2].min(), everything.p[:, 2].max())
    info = {"gauge": gauge(everything, half, float(everything.p[:, 1].max()) + 0.05), "rim": round(float(np.abs(wheel.p[:, 1:]).max()), 4),
            "low": everything.p.min(0).round(3).tolist(), "high": everything.p.max(0).round(3).tolist()}

    # The cabin as the driver sees it.
    if "eye" in recipe:
        cabin = groups["cabin"]
        # What lies farther forward or outside is cut from the coachwork as it is now: see cockpit.gd.
        cabin = cabin.faces(np.nonzero((cabin.p[cabin.f][:, :, 2].max(1) > -1.62) & (np.abs(cabin.p[cabin.f][:, :, 0]).max(1) < 1.03))[0])
        around = cabin + groups["binnacle"]
        seen = from_eye(around.p, around.f, recipe["eye"])
        # Panels seen from behind, such as the wheel arches, are trimmed rather than painted.
        n = np.cross(cabin.p[cabin.f[:, 1]] - cabin.p[cabin.f[:, 0]], cabin.p[cabin.f[:, 2]] - cabin.p[cabin.f[:, 0]])
        behind = ((np.array(recipe["eye"]) - cabin.p[cabin.f].mean(1)) * n).sum(1) < 0
        behind &= (cabin.t[cabin.f][:, :, 0] == COAT).all(1)
        back = cabin.faces(np.nonzero(behind & seen[:len(cabin.f)])[0])
        back.t = np.tile([float(MATTE), 0.0], (len(back.p), 1))
        back.c = np.tile(srgb("1a1d24"), (len(back.p), 1))
        keep = cabin.faces(np.nonzero(seen[:len(cabin.f)] & ~behind)[0]) + back + groups["binnacle"]
        rim = groups["rim"]
        place = warp(recipe, next(p["matrix"] for p in parts if p["node"] == recipe["steering"])[:3, 3][None])[0]
        axis = next(p["matrix"] for p in parts if p["node"] == recipe["steering"])[:3, 1]
        for i, key in enumerate(["fine", "plain"]):
            solid = level([keep], [recipe["cabin"][i]])
            raw, a = blob(solid)
            (out / f"{name}-cabin-{key}.bin").write_bytes(struct.pack("<I", 1) + raw)
            counts["cabin " + key] = a
        local = Soup()
        local.p, local.n, local.c, local.t, local.f, local.size = rim.p - place, rim.n, rim.c, rim.t, rim.f, rim.size
        raw, a = blob(level([local], [4200]))
        (out / f"{name}-rim.bin").write_bytes(struct.pack("<I", 1) + raw)
        counts["steering wheel"] = a
        info["steering"] = {"at": place.round(4).tolist(), "axis": (axis * [-1, 1, -1]).round(4).tolist()}
        info["eye"] = list(recipe["eye"])
        glass = [(warp(recipe, p["points"]), turned(recipe, p["points"], p["normals"])) for p in parts if p["material"] == recipe["mirror"]]
        info["mirrors"] = [{"at": ((p.min(0) + p.max(0)) / 2).round(4).tolist(), "size": (p.max(0) - p.min(0)).round(4).tolist()} for p, n in sorted(glass, key=lambda g: g[0][:, 0].mean())]
        box = groups["binnacle"]
        info["binnacle"] = [box.p.min(0).round(3).tolist(), box.p.max(0).round(3).tolist()]
    (out / f"{name}.json").write_text(json.dumps(info))
    report["levels"] = counts
    report["bounds"] = [info["low"], info["high"]]
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("downloads", type=Path)
    parser.add_argument("--only", nargs="*", default=list(CARS))
    parser.add_argument("--out", type=Path, default=ROOT / ".godot" / "cars")
    args = parser.parse_args()
    assets = {entry["id"]: entry for entry in json.loads((ROOT / "docs/assets.json").read_text())["used"]}
    for name in args.only:
        entry = assets[CARS[name]["asset"]]
        source = args.downloads / entry["file"]
        found = hashlib.sha256(source.read_bytes()).hexdigest()
        if found != entry["sha256"]:
            raise SystemExit(f"{source}: sha256 {found} is not the one in docs/assets.json")
        report = convert(name, CARS[name], source, args.out, assets, args.downloads)
        print(name, json.dumps(report, indent=1))


if __name__ == "__main__":
    main()
