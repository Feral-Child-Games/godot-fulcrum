#!/usr/bin/env python3
"""Copies a pack of models for a download: the same files, whose shapes a .zip then packs better.

    python3 tools/packing/slim_pack.py <pack folder> <new folder>

A direction or a spot on a picture is a number of 23 binary digits, of which nobody sees more than the first eight to
sixteen; the rest is noise that no zip can pack. Here that rest is made zero, and nothing else changes: names, extras,
simpler versions and pictures stay as they are, byte for byte. So do places: rounded, two walls that lie in one slanting
plane no longer do, and the wrong one is seen. Meshes with attributes of our own (skeletons, finishes) stay whole.
gltfpack and gltf-transform throw away the simpler versions that surfaces name in their extras, and round places.
"""
import json, shutil, struct, sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np

FLOAT = 5126
WIDE = {"VEC2": 2, "VEC3": 3, "VEC4": 4}
STEPS = {"NORMAL": 2 ** 10, "TANGENT": 2 ** 8, "TEXCOORD_0": 2 ** 16}       # from 0 to 1


def slim(path: str) -> None:
    data = bytearray(Path(path).read_bytes())
    long = struct.unpack_from("<I", data, 12)[0]
    facts = json.loads(data[20:20 + long])
    surfaces = [surface["attributes"] for mesh in facts["meshes"] for surface in mesh["primitives"]]
    whole = {index for one in surfaces if one.keys() - STEPS.keys() != {"POSITION"} for index in one.values()}
    for index, steps in {(one[name], STEPS[name]) for one in surfaces for name in one.keys() & STEPS.keys()}:
        about = facts["accessors"][index]
        view = facts["bufferViews"][about["bufferView"]]
        if index in whole or about["componentType"] != FLOAT:
            continue
        assert "byteStride" not in view and "sparse" not in about, path
        start = 28 + long + view.get("byteOffset", 0) + about.get("byteOffset", 0)
        values = np.frombuffer(data, "<f4", about["count"] * WIDE[about["type"]], start)
        values[:] = np.round(values.astype("f8") * steps) / steps + 0.0         # + 0.0: there are two zeros
    Path(path).write_bytes(data)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    to = Path(sys.argv[2])
    shutil.copytree(sys.argv[1], to, ignore=shutil.ignore_patterns(".*"))
    models = sorted(map(str, to.rglob("*.glb")))
    with ProcessPoolExecutor(8) as pool:
        list(pool.map(slim, models))
    print(f"{to}: {len(models)} models")
