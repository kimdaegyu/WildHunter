"""TASK-194. Blender 5.3, run from repo root (omit -- --write for a dry run).
blender -b --factory-startup --python-exit-code 1 -P scripts/blender/fix_boss_skinning_tears.py -- --write

Only the four original Tripo topologies are repair inputs. Repaired assets are
checked in place without smoothing twice. Inspection PNGs go to the OS temp dir.
"""

from pathlib import Path
import sys
from math import radians
from mathutils import Matrix, Vector
from functools import lru_cache
import tempfile
import shutil
import bpy
import bmesh

ROOT = Path(__file__).resolve().parents[2]
BOSSES = {
    5: "2f428d42-c87a-424f-87ee-6276b53c487f",
    6: "add3f48c-87e9-4b4a-ad35-18175f7d376d",
    11: "3fbf79d1-2493-48f1-a5f4-718757fe5c22",
    12: "a7b43c39-5e6f-4f56-bac3-db93835380e3",
}


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(
        filepath=str(path),
        use_custom_normals=True,
        automatic_bone_orientation=False,
        use_image_search=False,
    )
    (rig,) = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    (obj,) = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    return rig, obj


def source(n):
    return ROOT / f"assets/meshes/Boss/stage{n}boss/tripo_convert_{BOSSES[n]}.fbx"


PREFIX = "mixamorig:"
# Boundary sizes on the original Tripo shells. Ignore open accessory backs.
RINGS = {5: [(26, 34)], 6: [(24, 28), (17, 24)], 11: [(23, 24)], 12: [(18, 28), (11, 18)]}


def rings(bm):
    remaining = {e for e in bm.edges if e.is_boundary}
    while remaining:
        e = min(remaining, key=lambda edge: edge.index)
        remaining.remove(e)
        a, b = e.link_loops[0].vert, e.link_loops[0].link_loop_next.vert
        ring = [a]
        while b != a:
            ring.append(b)
            e = next((e for e in b.link_edges if e in remaining), None)
            if e is None:
                break
            remaining.remove(e)
            b = e.other_vert(b)
        else:
            yield ring


def match(short, long):
    # Opposite winding and monotone assignment prevent crossing stitches.
    short = list(reversed(short))
    m, n = len(short), len(long)
    distances = [[(a.co - b.co).length_squared for b in long] for a in short]

    @lru_cache(None)
    def solve(i, j, end):
        if i == m:
            return 0, ()
        cost, indices = solve(i + 1, j + 1, end)
        best = cost + distances[i][j % n], (j,) + indices
        if end - j > m - i:
            best = min(best, solve(i, j + 1, end))
        return best

    _, indices = min(solve(0, j, j + n) for j in range(n))
    for i, start in enumerate(indices):
        a, b = short[i], short[(i + 1) % m]
        end = indices[i + 1] if i + 1 < m else indices[0] + n
        yield a, long[start % n]
        for j in range(start + 1, end):
            # Interpolate face corners (including UVs) along the coarse rim.
            edge = next(e for e in a.link_edges if e.other_vert(a) == b)
            _, a = bmesh.utils.edge_split(edge, a, 1 / (end - j + 1))
            yield a, long[j % n]


def boundary(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    count = sum(e.is_boundary for e in bm.edges)
    bm.free()
    return count


def stitch(n, obj):
    mesh = obj.data
    before, opened = len(mesh.vertices), boundary(mesh)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bm = bmesh.from_edit_mesh(mesh)
    if n == 12:
        # Dragon shorts have an internal triangle fan instead of an open rim.
        (hub,) = [v for v in bm.verts if len(v.link_edges) == 18 and 48 < v.co.y < 49]
        assert all(len(f.verts) == 3 for f in hub.link_faces)
        bmesh.ops.delete(bm, geom=[hub], context="VERTS")
    loops = list(rings(bm))
    pairs = []
    for sizes in RINGS[n]:
        waist = sizes[1] in (28, 34)
        for side in ([0] if waist else [-1, 1]):

            def region(r):
                x, y, _ = sum((v.co for v in r), Vector()) / len(r)
                return (44 < y < 54 and abs(x) < 2) if waist else (29 < y < 39 and 6 < x * side < 15)

            def find_ring(size):
                (result,) = [r for r in loops if len(r) == size and region(r)]
                return result

            small, large = map(find_ring, sizes)
            pairs.extend(match(small, large))
    # Isolated openings in the gorilla shorts and dragon crotch.

    if n == 6:
        slits = [
            e
            for e in bm.edges
            if e.is_boundary
            and all(37 < v.co.y < 41 and -16 < v.co.x < -3 and v.co.z > 5 for v in e.verts)
        ]
        assert len(slits) == 8
        bmesh.ops.holes_fill(bm, edges=slits)
    for r in loops:
        if n == 12 and len(r) == 4 and all(abs(v.co.x) < 2 and 34 < v.co.y < 36 for v in r):
            edges = {e for v in r for e in v.link_edges if e.is_boundary}
            bmesh.ops.holes_fill(bm, edges=list(edges))
    print("max registration", max((a.co - b.co).length for a, b in pairs))
    for a, b in pairs:
        assert (a.co - b.co).length < 6
        a.co = b.co = (a.co + b.co) * 0.5
        a.select_set(True)
        b.select_set(True)
    bmesh.update_edit_mesh(mesh)
    count = len(bm.verts)
    bpy.ops.mesh.remove_doubles(threshold=0.002, use_unselected=False)
    bm = bmesh.from_edit_mesh(mesh)
    assert count - len(bm.verts) == len(pairs)
    assert all(e.is_manifold and e.is_contiguous for v in bm.verts if v.select for e in v.link_edges)
    bpy.ops.object.mode_set(mode="OBJECT")
    seam = [v.index for v in mesh.vertices if v.select]
    assert len(seam) == len(pairs)
    print(
        f"B{n}: {before}->{len(mesh.vertices)}, welds={len(pairs)}, boundaries={opened}->{boundary(mesh)}"
    )
    return seam


def smooth(n, rig, obj):
    names = ["Hips"]
    if n != 11:
        names.extend(["Spine", "Spine1"])
    if n != 5:
        names.extend(["LeftUpLeg", "RightUpLeg"])
    groups = {obj.vertex_groups[PREFIX + k].index for k in names}
    transform = obj.matrix_world.inverted() @ rig.matrix_world
    hip = (transform @ rig.data.bones[PREFIX + "Hips"].head_local).y
    for v in obj.data.vertices:
        dy = v.co.y - hip
        band = (n != 11 and -7 < dy < 13) or (n != 5 and -20 < dy < 4)
        v.select = (
            band and abs(v.co.x) < 21 and any(g.group in groups and g.weight > 0 for g in v.groups)
        )

    def weights():
        return [dict((g.group, g.weight) for g in v.groups) for v in obj.data.vertices]

    original = weights()
    selected = {v.index for v in obj.data.vertices if v.select}
    print("band", len(selected))
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.5, repeat=3, expand=0.25)
    bpy.ops.object.mode_set(mode="OBJECT")
    weights_after = weights()
    changed = {i for i, w in enumerate(weights_after) if original[i] != w}
    # The ALL operator can also add group entries outside the mask.
    for i in changed - selected:
        for group in weights_after[i].keys() - original[i].keys():
            obj.vertex_groups[group].remove([i])
        for group, weight in original[i].items():
            obj.vertex_groups[group].add([i], weight, "REPLACE")
    assert changed & selected
    assert all(w == original[i] for i, w in enumerate(weights()) if i not in selected)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)


def snapshot(rig, obj):
    assert obj.find_armature() == rig
    bones = {
        b.name: (b.parent.name if b.parent else None, rig.matrix_world @ b.matrix_local)
        for b in rig.data.bones
    }
    names = ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"]
    for side in ("Left", "Right"):
        names.extend(side + k for k in ("Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot"))
    assert all(PREFIX + k in bones for k in names)
    images = {
        node.image.packed_file.data
        for mat in obj.data.materials
        for node in mat.node_tree.nodes
        if node.type == "TEX_IMAGE" and node.image
    }
    assert images
    return bones, images, len(obj.data.uv_layers), len(obj.data.materials)


def check_weights(obj):
    for v in obj.data.vertices:
        assert 0 < len(v.groups) <= 4 and abs(sum(g.weight for g in v.groups) - 1) < 1e-5


def render(target, direction, path):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.color_type = "SINGLE"
    scene.display.shading.show_cavity = True
    scene.display.render_aa = "FXAA"
    scene.render.resolution_x = scene.render.resolution_y = 480
    scene.render.resolution_percentage = 100
    cam = bpy.data.cameras.new("Inspection")
    camera = bpy.data.objects.new("Inspection", cam)
    scene.collection.objects.link(camera)
    scene.camera = camera
    cam.type = "ORTHO"
    cam.ortho_scale = 0.51
    camera.location = target + direction
    camera.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(camera, do_unlink=True)
    bpy.data.cameras.remove(cam)


def verify_pose(n, rig, obj, seam, folder):
    bones = rig.pose.bones

    def turn(name, angle, axis):
        bone = bones[PREFIX + name]
        basis = (rig.matrix_world @ bone.bone.matrix_local).to_quaternion()
        bone.rotation_mode = "QUATERNION"
        bone.rotation_quaternion = (
            basis.inverted() @ Matrix.Rotation(radians(angle), 3, axis).to_quaternion() @ basis
        )

    def inspect():
        bpy.context.view_layer.update()
        posed = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        assert any(
            (posed.vertices[i].co - obj.data.vertices[i].co).length > 0.1
            for i in range(len(posed.vertices))
        )
        bm = bmesh.new()
        bm.from_mesh(posed)
        bm.verts.ensure_lookup_table()
        for i in seam:
            assert all(e.is_manifold for e in bm.verts[i].link_edges), (n, i)
            assert all(f.calc_area() > 1e-7 for f in bm.verts[i].link_faces)
        bm.free()

    def reset():
        for bone in bones:
            bone.matrix_basis = Matrix.Identity(4)
        bpy.context.view_layer.update()

    hips = rig.matrix_world @ bones[PREFIX + "Hips"].head
    turn("Spine", 22, "X")
    turn("Spine1", 22, "X")
    inspect()
    if folder:
        render(hips, Vector((0, 2, 0.5)), folder / f"{n}-rear.png")
    reset()
    for side, sign in [("Left", 1), ("Right", -1)]:
        turn(side + "UpLeg", -40, "X")
        bone = bones[PREFIX + side + "UpLeg"]
        basis = (rig.matrix_world @ bone.bone.matrix_local).to_quaternion()
        spread = Matrix.Rotation(radians(-sign * 20), 3, "Y").to_quaternion()
        bone.rotation_quaternion = basis.inverted() @ spread @ basis @ bone.rotation_quaternion
        # Move the hands away from the outer thigh for the inspection camera.
        turn(side + "Arm", -sign * 65, "Y")
    inspect()
    if folder:
        center = hips + Vector((0, -0.05, -0.11))
        render(center, Vector((0, -2, -0.85)), folder / f"{n}-inner.png")
        render(center, Vector((2, 0.65, -0.25)), folder / f"{n}-outer.png")
    reset()


def process(n, tmp, folder):
    path = source(n)
    rig, obj = load(shutil.copy(path, tmp))
    bones, images, uv, slots = snapshot(rig, obj)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    # Validate already processed files without progressively blurring weights.
    fixed = {5: (5575, 340), 6: (5233, 28), 11: (5179, 60), 12: (5336, 135)}
    if (len(obj.data.vertices), boundary(obj.data)) == fixed[n]:
        check_weights(obj)
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        # Trace the body shell from the top of the head, excluding accessories.
        root = max(bm.faces, key=lambda f: f.calc_center_median().y)
        seen = frontier = {root}
        while frontier:
            frontier = {g for f in frontier for e in f.edges for g in e.link_faces} - seen
            seen = seen | frontier
        low = 44 if n == 5 else 29
        high = 39 if n == 11 else 54
        region = [
            v.index
            for v in {v for f in seen for v in f.verts}
            if low < v.co.y < high and abs(v.co.x) < 19
        ]
        # A belt loop touches B5 at a single vertex. Check the body edges separately.
        assert all(
            e.is_manifold for f in seen for e in f.edges if any(v.index in region for v in e.verts)
        )
        bm.verts.ensure_lookup_table()
        region = [i for i in region if all(f in seen for f in bm.verts[i].link_faces)]
        assert len(region) > 100
        bm.free()
        verify_pose(n, rig, obj, region, folder)
        print(f"B{n}: already repaired, checked {len(region)} body vertices")
        return None
    seam = stitch(n, obj)
    smooth(n, rig, obj)
    check_weights(obj)
    verify_pose(n, rig, obj, seam, folder)
    rest = [obj.matrix_world @ v.co for v in obj.data.vertices]
    edges = boundary(obj.data)
    assert (len(rest), edges) == fixed[n]
    out = tmp / "export" / path.name
    out.parent.mkdir()
    bpy.ops.export_scene.fbx(
        filepath=str(out),
        object_types={"ARMATURE", "MESH"},
        path_mode="COPY",
        embed_textures=True,
        add_leaf_bones=False,
        bake_anim=False,
        use_mesh_modifiers=False,
    )
    assert all(data in out.read_bytes() for data in images)
    rig, obj = load(out)
    actual, textures, layers, materials = snapshot(rig, obj)
    assert (textures, layers, materials) == (images, uv, slots)
    assert actual.keys() == bones.keys()
    for name, (parent, matrix) in bones.items():
        p, m = actual[name]
        assert p == parent and (m.translation - matrix.translation).length < 1e-5, name
    check_weights(obj)
    assert boundary(obj.data) == edges
    assert len(rest) == len(obj.data.vertices)
    assert max((obj.matrix_world @ v.co - rest[v.index]).length for v in obj.data.vertices) < 1e-5
    print(f"B{n}: round-trip OK, {len(bones)} bones, {len(images)} packed textures")
    return out


if __name__ == "__main__":
    folder = Path(tempfile.mkdtemp(prefix="boss-poses-"))
    print("Pose checks:", folder, flush=True)
    with tempfile.TemporaryDirectory() as work:
        outputs = {}
        for stage in BOSSES:
            tmp = Path(work) / str(stage)
            tmp.mkdir()
            outputs[stage] = process(stage, tmp, folder)
        if "--write" in sys.argv:
            for stage, out in outputs.items():
                if out:
                    shutil.copyfile(out, source(stage))
