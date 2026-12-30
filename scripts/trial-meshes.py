"""Blender batch conversion for the five-node prepared fleet format, Y up, -Z forward.

Keep glTF coordinates throughout. Bake finishes into REDLINE's vertex channels
so each wheel and the body each cost one surface, with no runtime GLB parsing.
"""
import json
from pathlib import Path
import struct
import sys

import bpy
import bmesh
import numpy as np


def finish(name, color):
    # car_mesh.gd tags and vehicles/bodies/livery.gdshaderinc tint zones.
    if name in ('Coat_paint_primary', 'Coat_car_paint_v3_03', 'Coat_M_CarPaint', 'Coat_Paint1Mtl'):
        return 1, 0, 'ffffff'
    if name == 'Coat_paint_secondary': return 1, 1, '384763'
    if name in ('Coat_Body0451Mtl', 'Coat_M_PaintedMetal'): return 3, 0, '394053'
    if name in ('glass_window', 'M_GlassSide', 'M_GlassDark', 'M_GlassClear', 'Wind1Mtl'): return 2, 0, '6286a8'
    if name in ('taillight_glass', 'taillight_emit', 'M_GlassRed', 'Emission Red', 'Ln4Mtl', 'Fari0051Mtl', 'Wind0011Mtl'):
        return 4, 0, 'ff1630'
    if name in ('headlight_emit', 'headlight_lens', 'HeadLights', 'FariFront1Mtl'): return 6, 5, 'c8edff'
    if name in ('tyre', 'M_Rubber', 'Wheel.001', 'Wheel1Mtl', 'Wheel0031Mtl'): return 0, 0, '161922'
    if name in ('M_Caliper', 'caliper'): return 0, 4, 'ed4523'
    if name in ('M_WheelRim', 'rim', 'rim_accent', 'Wheel0081Mtl', 'Wheel0051Mtl'): return 3, 3, '838e9b'
    if name in ('M_BrakeRotor', 'M_RotorEdge', 'brake_disc', 'Wheel0021Mtl'): return 3, 0, '51535a'
    if name in ('Wheel0041Mtl', 'M_PlasticBlack', 'M_Undercarriage'): return 0, 0, '1c212d'
    if name.startswith(('M_Chrome', 'chrome', 'mirror', 'badge_chrome', 'Ln1Mtl')): return 3, 0, 'c2cdd7'
    if min(color) > .95: return 0, 0, '30343c'  # texture-only trim
    return 0, 0, ''.join(f'{round(255 * max(.003, min(1, c)) ** (1/2.2)):02x}' for c in color)


def straighten_wheel(parts):
    # The Chiron source has toe baked into the two front meshes. Align the
    # narrowest tyre cross-section with the X axis before REDLINE adds steering.
    tyre = next(v for v, _, _, name in parts if name == 'tyre')
    angles = np.deg2rad(np.arange(-30., 30.1, .25))
    axes = np.stack([np.cos(angles), np.sin(angles)])
    c, s = axes[:, np.argmin(np.ptp(tyre[:, [0, 2]] @ axes, axis=0))]
    pivot = (tyre.max(axis=0) + tyre.min(axis=0)) / 2
    for points, _, _, _ in parts:
        points[:] = (points - pivot) @ [[c, 0, -s], [0, 1, 0], [s, 0, c]] + pivot


def read_glb(path):
    data = path.read_bytes()
    magic, version, size, n = struct.unpack_from('<4sIII', data)
    assert magic == b'glTF' and version == 2 and size == len(data)
    doc = json.loads(data[20:20+n])
    assert len(doc['nodes']) == 5 and doc['nodes'][0]['name'] == 'Chassis_0'

    def array(i):
        a = doc['accessors'][i]
        buf = doc['bufferViews'][a['bufferView']]
        assert 'byteStride' not in buf and 'sparse' not in a
        fmt = {5126: '<f4', 5125: '<u4', 5123: '<u2'}[a['componentType']]
        start = 28 + n + buf.get('byteOffset', 0) + a.get('byteOffset', 0)
        return np.frombuffer(data, fmt, a['count'] * (3 if a['type'] == 'VEC3' else 1), start).reshape(-1, 3)

    materials, parts = [], [[] for _ in range(5)]
    for mat in doc['materials']:
        color = mat.get('pbrMetallicRoughness', {}).get('baseColorFactor', [1, 1, 1, 1])
        materials.append(finish(mat['name'], color[:3]))
    for slot, node in enumerate(doc['nodes']):
        assert not any(k in node for k in ('matrix', 'rotation', 'scale'))
        for p in doc['meshes'][node['mesh']]['primitives']:
            mid = p['material']
            name = doc['materials'][mid]['name']
            # The GR86 has an identical, transparent second paint shell.
            if name in ('Coat_Paint2Mtl', 'headlight_cover', 'Cupper1Mtl', 'M_PlateShadow'): continue
            vertices = array(p['attributes']['POSITION']) + node['translation']
            faces = array(p['indices']).astype(np.int32)
            center = vertices[faces].mean(axis=1)
            owner = np.full(len(faces), slot, np.int32)
            if path.stem == 'lamborghini_revuelto':
                # The old cache cut the back wheels at z=1.24 instead of 1.49.
                # Reunite tires, spokes and rotors across all nodes; keep calipers still.
                rolling = name in ('Wheel.001', 'M_WheelRim', 'M_BrakeRotor', 'M_RotorEdge')
                owner[:] = 0
                if rolling: owner = 1 + (center[:, 0] > 0).astype(int) + 2 * (center[:, 2] > 0)
            elif path.stem == 'toyota_gr86_zn8_2023' and name in ('Wheel1Mtl', 'Wheel0031Mtl', 'Wheel0081Mtl', 'Wheel0021Mtl'):
                owner = 1 + (center[:, 0] > 0).astype(int) + 2 * (center[:, 2] > 0)
            for part in np.unique(owner):
                used, indices = np.unique(faces[owner == part].ravel(), return_inverse=True)
                parts[part].append((vertices[used], indices.reshape(-1, 3), mid, name))
    if path.stem == 'bugatti_chiron_2017':
        for wheel in parts[1:3]: straighten_wheel(wheel)
    return materials, parts


def trim_details(bm, materials, limit):
    # Rivets, grille perforations and interior stitching can be thousands of
    # isolated shells. Decimate cannot collapse a shell's last triangles.
    drop = []
    for start in bm.verts:
        if start.tag: continue
        group = [start]
        start.tag = True
        for vertex in group:
            for edge in vertex.link_edges:
                other = edge.other_vert(vertex)
                if not other.tag:
                    other.tag = True
                    group.append(other)
        if len(group) > 400: continue
        if any(materials[f.material_index][0] in (1, 2, 4, 6) for v in group for f in v.link_faces): continue
        if max(np.ptp([v.co[:] for v in group], axis=0)) < limit: drop.extend(group)
    if drop: bmesh.ops.delete(bm, geom=drop, context='VERTS')


def simplify(parts, budget, materials, level, slot):
    mesh = bpy.data.meshes.new('Panels')
    vertices, faces, finishes = [], [], []
    for points, tris, mid, name in parts:
        if level < 2 and name in ('M_Stitch', 'M_Alcantara', 'M_Seatbelt_Plastic', 'M_Leather', 'M_Screw', 'wheel_nut', 'engine_text'): continue
        if level == 0 and name == 'rim_accent': continue
        if level < 2 and name == 'grill':
            tris = tris[points[tris[:, 0], 2] < 0] # keep the nose, skip the rear perforations
            used, indices = np.unique(tris.ravel(), return_inverse=True)
            points, tris = points[used], indices.reshape(-1, 3)
        faces.extend((tris + len(vertices)).tolist())
        vertices.extend(points.tolist())
        finishes.extend([int(mid)] * len(tris))
    mesh.from_pydata(vertices, [], faces)
    mesh.polygons.foreach_set('material_index', np.array(finishes, dtype=np.int32))
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=.00008)
    if level < 2 and not slot: trim_details(bm, materials, .115 if level == 0 else .045)
    if level == 0 and not slot:
        # Intersections with more than two faces block edge collapses on the Revuelto.
        bmesh.ops.split_edges(bm, edges=[e for e in bm.edges if len(e.link_faces) > 2])
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new('Part', mesh)
    bpy.context.collection.objects.link(obj)
    mod = obj.modifiers.new('Mobile', 'DECIMATE')
    mod.ratio = min(1., budget / len(mesh.polygons))
    mod.use_collapse_triangulate = True
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    result = evaluated.to_mesh()
    # Split hard creases, retain smooth bodywork between them.
    result.set_sharp_from_angle(angle=.85)
    result.calc_loop_triangles()
    return obj, evaluated, result


def write_part(out, parts, materials, slot, level):
    body, wheel = [(4600, 475), (10500, 1100), (18500, 1900), (28000, 2700)][level]
    obj, evaluated, mesh = simplify(parts, body if slot == 0 else wheel, materials, level, slot)
    origin = np.zeros(3)
    if slot:
        tires = np.vstack([v for v, _, _, name in parts if name in ('tyre', 'Wheel.001', 'Wheel1Mtl')])
        extent = np.ptp(tires, axis=0)
        assert .5 < extent[1] < .8 and .5 < extent[2] < .8, (slot, extent)
        origin = (tires.max(axis=0) + tires.min(axis=0)) / 2
        assert (origin[0] < 0) == (slot % 2 == 1) and (origin[2] < 0) == (slot <= 2)
    # Godot rotates its left wheels 180 degrees and scales a unit tire in Y/Z.
    left = slot % 2 == 1
    mirror = np.array([-1, 1, -1] if left else [1, 1, 1])
    radius = extent[1] / 2 if slot else 1.
    scale = np.array([1., radius, radius])
    index, vertices, normals, colors, tags, faces = {}, [], [], [], [], []
    normal = mesh.corner_normals
    for triangle in mesh.loop_triangles:
        tag, zone, rgb = materials[triangle.material_index]
        # glTF winding is counter-clockwise. Godot expects clockwise.
        for loop in reversed(triangle.loops):
            vi = mesh.loops[loop].vertex_index
            norm = normal[loop].vector[:]
            key = (vi, tag, zone, rgb, norm)
            if key not in index:
                index[key] = len(vertices)
                vertices.append((np.array(mesh.vertices[vi].co) - origin) * mirror / scale)
                n = np.array(norm) * mirror * scale
                normals.append(n / max(1e-8, np.linalg.norm(n)))
                colors.append(bytes.fromhex(rgb + 'ff'))
                tags.append((tag, zone))
            faces.append(index[key])
    if slot: origin[1] = radius
    assert len(faces) and len(set(tags)) > 1, (slot, len(faces), set(tags))
    out.write(struct.pack('<3fII', *origin, len(vertices), len(faces)))
    for a in (vertices, normals, tags): out.write(np.array(a, dtype='<f4').tobytes())
    out.write(b''.join(colors))
    out.write(np.array(faces, dtype='<i4').tobytes())
    evaluated.to_mesh_clear()
    bpy.data.objects.remove(obj, do_unlink=True)
    return len(faces) // 3


fleet, target, *keys = sys.argv[sys.argv.index('--') + 1:]
for key in keys:
    materials, pieces = read_glb(Path(fleet) / (key + '.glb'))
    for level in range(4):
        with (Path(target) / f'{key}-{level}.bin').open('wb') as out:
            counts = [write_part(out, p, materials, i, level) for i, p in enumerate(pieces)]
            print(key, level, sum(counts), 'triangles, chassis + wheels:', counts, flush=True)
            assert sum(counts) <= (7000, 16000, 27000, 39000)[level], (key, level, counts)
