"""TASK-263. Run with blender --background --factory-startup --python-exit-code 1 --python <this file>."""
from pathlib import Path
import math
import bpy
import bmesh
from mathutils import Vector, Matrix

BASE = Path(__file__).resolve().parents[2] / "assets/meshes/Dummy"
OUT = BASE / "normalized"
SLABS = {16, 17, 18, 19, 21, 22, 25, 26, 27, 28}
HEIGHT = 6.72


def bounds(bm):
    axes = list(zip(*(v.co for v in bm.verts)))
    return Vector(map(min, axes)), Vector(map(max, axes))


def section(bm, h):
    points = []
    for edge in bm.edges:
        a, b = (v.co for v in edge.verts)
        if min(a.z, b.z) <= h < max(a.z, b.z):
            points.append(a.lerp(b, (h - a.z) / (b.z - a.z)))
    if not points:
        return [0, 0]
    return [max(axis) - min(axis) for axis in list(zip(*points))[:2]]


def cut_slab(bm):
    lo, hi = bounds(bm)
    height = hi.z - lo.z
    def area(t):
        return math.prod(section(bm, lo.z + height * t))
    # The box extends across both boots. Find the first sustained footprint drop.
    slab = area(.025)
    transition = next(t / 10000 for t in range(300, 851)
                      if area(t / 10000) < .72 * slab and area(t / 10000 + .004) < .72 * slab)
    # Include the upper bevel on uneven slabs, then clear the top by 0.04% of height.
    depth = section(bm, lo.z + .025 * height)[1]
    levels = {v.co.z for v in bm.verts if abs((v.co.z - lo.z) / height - transition) < .006}
    top = max(z for z in levels if section(bm, z - .00001)[1] > depth * .82)
    # Lv16's unfinished sole loops extend two quantization steps above its slab.
    top = max([top] + [v.co.z for e in bm.edges if e.is_boundary
                       for v in e.verts if v.co.z < top + .005 * height])
    h = top + height * .0004
    assert area((h - lo.z) / height) < .72 * slab
    bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
                           plane_co=(0, 0, h), plane_no=(0, 0, 1), dist=1e-7, clear_inner=True)
    # bisect_plane has no use_fill option in BMesh. Fill just the new sole boundaries.
    rim = [e for e in bm.edges if e.is_boundary and all(abs(v.co.z - h) < 1e-6 for v in e.verts)]
    caps = bmesh.ops.holes_fill(bm, edges=rim, sides=0)["faces"]
    if not rim:
        # Separate watertight boots (Lv22) start immediately above the slab.
        bottom = min(v.co.z for v in bm.verts if v.link_faces)
        assert 0 < bottom - h < .003 and sum(abs(v.co.z-bottom) < 1e-6 for v in bm.verts) >= 6
        return (h - lo.z) / height
    assert len(caps) == 2, (len(caps), h, len(rim))
    for cap in caps:
        assert cap.calc_area() > .003
        # Keep cap UVs inside one boot texel, away from unrelated atlas islands.
        uv = bm.loops.layers.uv.active
        sample = next(loop[uv].uv.copy() for v in cap.verts for loop in v.link_loops if loop.face != cap)
        for loop in cap.loops:
            loop[uv].uv = sample + loop.vert.co.xy * .0001
    return (h - lo.z) / height


def clean(bm):
    seen, remove = set(), []
    for face in bm.faces:
        key = tuple(sorted(tuple(v.co) for v in face.verts))
        if key in seen or face.calc_area() < 1e-12:
            remove.append(face)
        seen.add(key)
    bmesh.ops.delete(bm, geom=remove, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")


def process(level):
    name = f"TrainingDummy_Lv{level}"
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.import_scene.gltf(filepath=str(BASE / f"Dummy_Lv{level}.glb"))
    obj, = bpy.context.selected_objects
    mesh = obj.data
    assert mesh.uv_layers.active and len(mesh.materials) == 1
    mat = mesh.materials[0]
    mat.name = name + "_Surface"
    mat.use_backface_culling = True
    image, = [node.image for node in mat.node_tree.nodes if node.type == "TEX_IMAGE"]
    assert tuple(image.size) == (1024, 1024)
    obj.name = mesh.name = name
    bm = bmesh.new()
    bm.from_mesh(mesh)
    # Tripo faces glTF +Z. Blender's +Y maps to glTF -Z.
    bm.transform(Matrix.Diagonal((-1, -1, 1, 1)) @ obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    # UVs are per loop, so welding identical positions keeps split UV islands.
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-7)
    clean(bm)
    cut = cut_slab(bm) if level in SLABS else 0
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    clean(bm)
    # On open trim islands Blender's volume heuristic can turn the exterior inward.
    # Keep consistent winding, choosing the side that agrees with the source by area.
    bm.normal_update()
    prior = {f: f.normal.copy() for f in bm.faces}
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.normal_update()
    pending = set(bm.faces)
    while pending:
        island = [pending.pop()]
        for face in island:
            for edge in face.edges:
                if edge.is_manifold:
                    for neighbor in edge.link_faces:
                        if neighbor in pending:
                            pending.remove(neighbor)
                            island.append(neighbor)
        if sum(f.calc_area() * prior[f].dot(f.normal) for f in island) < 0:
            bmesh.ops.reverse_faces(bm, faces=island)
    bm.normal_update()
    lo, hi = bounds(bm)
    mid = (lo + hi) / 2
    mid.z = lo.z
    scale = HEIGHT / (hi.z - lo.z)
    for v in bm.verts:
        v.co = (v.co - mid) * scale
    lo, hi = bounds(bm)
    assert max(abs(lo.x), abs(hi.x)) <= 3.35 and abs(lo.z) < 1e-5 and abs(hi.z - HEIGHT) < 1e-5
    if cut:
        soles = [f for f in bm.faces if all(abs(v.co.z) < 1e-5 for v in f.verts)]
        assert soles and all(f.normal.z < -0.99 for f in soles)
        assert not any(e.is_boundary and min(v.co.z for v in e.verts) < .001 for e in bm.edges)
    assert 2500 <= len(bm.faces) <= 5000
    print("RESULT", level, round(cut, 7), tuple(round(x, 6) for x in (hi-lo).xzy),
          len(bm.faces), "boundary", sum(e.is_boundary for e in bm.edges), flush=True)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    bpy.ops.export_scene.gltf(filepath=str(OUT / (name + ".glb")), export_format="GLB",
                              use_selection=True, export_yup=True, export_animations=False,
                              export_image_format="AUTO", export_keep_originals=False)
    bpy.data.objects.remove(obj, do_unlink=True)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for number in range(16, 31):
        process(number)
