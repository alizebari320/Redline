"""A small glTF binary reader: world-space triangles by node and material.

Only what scripts/import-cars.py needs. Reads untrusted files, so run it with
python3 -I and never import anything from the download directory.
"""

import json
import struct

import numpy as np

KINDS = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        data = open(path, "rb").read()
        magic, _, _ = struct.unpack_from("<III", data, 0)
        assert magic == 0x46546C67, "not a binary glTF"
        size = struct.unpack_from("<I", data, 12)[0]
        self.doc = json.loads(data[20:20 + size])
        self.blob = memoryview(data)[20 + size + 8:]
        refused = {"KHR_draco_mesh_compression", "EXT_meshopt_compression"} & set(self.doc.get("extensionsRequired", []))
        assert not refused, f"compressed source: {refused}"

    def read(self, index):
        accessor = self.doc["accessors"][index]
        view = self.doc["bufferViews"][accessor["bufferView"]]
        kind = np.dtype(KINDS[accessor["componentType"]])
        width = WIDTHS[accessor["type"]]
        stride = view.get("byteStride", kind.itemsize * width)
        start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        count = accessor["count"]
        raw = np.ndarray((count, width), kind, self.blob, start, (stride, kind.itemsize)).copy()
        if kind.kind == "f":
            return raw.astype(np.float64)
        if accessor.get("normalized"):
            return np.maximum(raw.astype(np.float64) / np.iinfo(kind).max, -1.0)
        return raw.astype(np.int64) if kind.itemsize == 4 or width == 1 else raw.astype(np.float64)

    @staticmethod
    def matrix(node):
        if "matrix" in node:
            return np.array(node["matrix"], float).reshape(4, 4).T
        x, y, z, w = node.get("rotation", [0, 0, 0, 1])
        turn = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                         [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                         [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        out = np.eye(4)
        out[:3, :3] = turn * np.array(node.get("scale", [1, 1, 1]), float)
        out[:3, 3] = node.get("translation", [0, 0, 0])
        return out

    def parts(self):
        """Every primitive as a dictionary: node path, material, points, normals, uv, faces, matrix."""
        out = []

        def walk(index, above, path):
            node = self.doc["nodes"][index]
            place = above @ self.matrix(node)
            path = path + [node.get("name", f"node{index}")]
            if "mesh" in node:
                for primitive in self.doc["meshes"][node["mesh"]]["primitives"]:
                    if primitive.get("mode", 4) != 4:
                        continue
                    names = primitive["attributes"]
                    points = self.read(names["POSITION"])
                    faces = (self.read(primitive["indices"]).reshape(-1, 3) if "indices" in primitive
                             else np.arange(len(points)).reshape(-1, 3))
                    points = points @ place[:3, :3].T + place[:3, 3]
                    turn = np.linalg.inv(place[:3, :3]).T
                    normals = self.read(names["NORMAL"]) @ turn.T if "NORMAL" in names else None
                    if normals is not None:
                        normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-9)
                    if np.linalg.det(place[:3, :3]) < 0:
                        faces = faces[:, [0, 2, 1]]
                    material = self.doc["materials"][primitive["material"]].get("name", f"#{primitive['material']}") if "material" in primitive else ""
                    out.append({"path": path, "node": path[-1], "material": material, "points": points, "normals": normals,
                                "faces": faces.astype(np.int64), "matrix": place,
                                "uv": self.read(names["TEXCOORD_0"]) if "TEXCOORD_0" in names else None,
                                "material_index": primitive.get("material", -1)})
            for child in node.get("children", []):
                walk(child, place, path)

        for root in self.doc["scenes"][self.doc.get("scene", 0)]["nodes"]:
            walk(root, np.eye(4), [])
        return out
