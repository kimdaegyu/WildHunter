"""
WildHunter — Blender 5.3.1 Headless Low-Poly 3D Environment Pack Generator
Generates Roblox-ready GLB assets (1 unit = 1 stud, Y-up via glTF, bottom pivot at (0,0,0),
strictly < 15,000 tris per MeshPart, biome-tintable separate MeshParts) + visual preview renders.

Run:
    D:\Blender\blender.exe --background --python d:\WildHunter\scripts\blender\generate_env_pack.py
"""

import math
import os
import random
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

OUT_DIR = r"d:\WildHunter\assets\meshes\env"
PREVIEW_DIR = r"C:\Users\user\.gemini\antigravity\brain\61dded08-5f98-4798-8e6e-71725ac3fd28\scratch"
os.makedirs(OUT_DIR, exist_ok=True)



# ---------------------------------------------------------------------------
# Deterministic 2D value / ridged fractal noise (no external dependencies)
# ---------------------------------------------------------------------------
def _hash2(ix: int, iy: int, seed: int) -> float:
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n = n ^ (n >> 16)
    return (n & 0xFFFFFF) / float(0xFFFFFF)


def _smoothstep(t: float) -> float:
    return t * t * (3.0 - 2.0 * t)


def noise2d(x: float, y: float, seed: int = 11) -> float:
    ix = math.floor(x)
    iy = math.floor(y)
    fx = _smoothstep(x - ix)
    fy = _smoothstep(y - iy)
    v00 = _hash2(ix, iy, seed)
    v10 = _hash2(ix + 1, iy, seed)
    v01 = _hash2(ix, iy + 1, seed)
    v11 = _hash2(ix + 1, iy + 1, seed)
    vx0 = v00 + (v10 - v00) * fx
    vx1 = v01 + (v11 - v01) * fx
    return vx0 + (vx1 - vx0) * fy


def fbm2d(x: float, y: float, octaves: int = 4, seed: int = 11) -> float:
    total = 0.0
    amp = 0.5
    freq = 1.0
    norm = 0.0
    for i in range(octaves):
        total += noise2d(x * freq, y * freq, seed + i * 31) * amp
        norm += amp
        amp *= 0.5
        freq *= 2.05
    return total / norm


def ridged2d(x: float, y: float, octaves: int = 4, seed: int = 101) -> float:
    total = 0.0
    amp = 0.55
    freq = 1.0
    norm = 0.0
    for i in range(octaves):
        n = noise2d(x * freq, y * freq, seed + i * 47)
        r = 1.0 - abs(n * 2.0 - 1.0)
        r = r * r
        total += r * amp
        norm += amp
        amp *= 0.5
        freq *= 2.1
    return total / norm


# ---------------------------------------------------------------------------
# Scene & Material helpers
# ---------------------------------------------------------------------------
def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, rgba, roughness: float = 0.85, metallic: float = 0.0, emission_strength: float = 0.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (rgba[0], rgba[1], rgba[2], 1.0)
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if emission_strength > 0.0:
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = (rgba[0], rgba[1], rgba[2], 1.0)
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def srgb(r: int, g: int, b: int):
    def c(v):
        x = v / 255.0
        return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    return (c(r), c(g), c(b))


def finalize_flat_mesh(obj, mat):
    mesh = obj.data
    if mat is not None:
        if len(mesh.materials) == 0:
            mesh.materials.append(mat)
        else:
            mesh.materials[0] = mat
    for poly in mesh.polygons:
        poly.use_smooth = False
    mesh.update()
    return obj


def create_mesh_object(name: str, bm: bmesh.types.BMesh, mat, parent=None):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    finalize_flat_mesh(obj, mat)
    if parent is not None:
        obj.parent = parent
    return obj


def export_objects_glb(objects, filename: str):
    bpy.ops.object.select_all(action='DESELECT')
    total_tris = 0
    for obj in objects:
        obj.select_set(True)
        if obj.type == 'MESH':
            tris = len(obj.data.polygons)
            total_tris += tris
            print(f"    [{filename}] {obj.name}: {tris} tris, dim=({obj.dimensions.x:.1f}, {obj.dimensions.y:.1f}, {obj.dimensions.z:.1f})")
    bpy.context.view_layer.objects.active = objects[0]
    filepath = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials='EXPORT',
        export_normals=True,
    )
    size_kb = os.path.getsize(filepath) / 1024.0
    print(f"  => Exported {filename} ({total_tris} total tris, {size_kb:.1f} KB)")
    return filepath


# ---------------------------------------------------------------------------
# Reusable Low-Poly Tree & Boulder bmesh builders (Blender Z-up; exported Y-up)
# ---------------------------------------------------------------------------
def add_pine_tree_to_bmeshes(
    bm_trunk: bmesh.types.BMesh,
    bm_canopy: bmesh.types.BMesh,
    pos: Vector,
    scale: float = 1.0,
    yaw: float = 0.0,
    tiers: int = 3,
    lean_deg: float = 0.0,
    rng: random.Random = None,
):
    if rng is None:
        rng = random.Random(1)
    rot_m = Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Rotation(math.radians(lean_deg), 4, 'X')
    base_m = Matrix.Translation(pos) @ rot_m

    # Tapered 6-sided flared wood trunk
    trunk_h = (5.2 if tiers == 3 else 6.8) * scale
    r_bot = 1.15 * scale
    r_mid = 0.72 * scale
    r_top = 0.35 * scale
    sides = 6

    def ring_verts(bm, z, rad, twist=0.0):
        vs = []
        for s in range(sides):
            a = (s / sides) * math.tau + twist
            jr = rad * (0.92 + 0.16 * rng.random())
            p = base_m @ Vector((math.cos(a) * jr, math.sin(a) * jr, z))
            vs.append(bm.verts.new(p))
        return vs

    v0 = ring_verts(bm_trunk, -0.6 * scale, r_bot)
    v1 = ring_verts(bm_trunk, trunk_h * 0.45, r_mid, 0.2)
    v2 = ring_verts(bm_trunk, trunk_h, r_top, 0.4)
    for s in range(sides):
        ns = (s + 1) % sides
        bm_trunk.faces.new((v0[s], v0[ns], v1[ns], v1[s]))
        bm_trunk.faces.new((v1[s], v1[ns], v2[ns], v2[s]))
    bm_trunk.faces.new(list(reversed(v0)))

    # Overlapping jagged faceted star-cone foliage tiers
    z_cursor = trunk_h * 0.58
    base_rad = (4.6 if tiers == 3 else 4.9) * scale
    tier_h = (4.8 if tiers == 3 else 4.7) * scale
    star_pts = 10  # alternating outer tips and inner notches -> iconic cartoon stylized pine!

    for t in range(tiers):
        frac = t / max(1, tiers - 1)
        r_outer = base_rad * (1.0 - 0.52 * frac)
        r_inner = r_outer * 0.68
        h_this = tier_h * (1.08 - 0.14 * frac)
        twist = t * 0.42
        skirt = []
        for s in range(star_pts):
            a = (s / star_pts) * math.tau + twist
            is_tip = (s % 2 == 0)
            rad = r_outer if is_tip else r_inner
            rad *= (0.93 + 0.14 * rng.random())
            drop = (-0.35 * scale) if is_tip else (0.35 * scale)
            p = base_m @ Vector((math.cos(a) * rad, math.sin(a) * rad, z_cursor + drop))
            skirt.append(bm_canopy.verts.new(p))

        apex_p = base_m @ Vector((0.0, 0.0, z_cursor + h_this))
        apex = bm_canopy.verts.new(apex_p)
        under_p = base_m @ Vector((0.0, 0.0, z_cursor + 0.45 * scale))
        under = bm_canopy.verts.new(under_p)

        for s in range(star_pts):
            ns = (s + 1) % star_pts
            bm_canopy.faces.new((skirt[s], skirt[ns], apex))
            bm_canopy.faces.new((skirt[ns], skirt[s], under))

        z_cursor += h_this * 0.58


def add_faceted_rock_to_bmesh(
    bm: bmesh.types.BMesh,
    center: Vector,
    radii: Vector,
    yaw: float = 0.0,
    seed: int = 1,
    subdivisions: int = 1,
    flatten_bottom: bool = True,
):
    rng = random.Random(seed)
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdivisions, radius=1.0)
    rot_m = Matrix.Rotation(yaw, 4, 'Z')
    for v in tmp.verts:
        # Angular low-poly craggy rock distortion
        n = fbm2d(v.co.x * 1.9 + seed * 0.7, v.co.y * 1.9 - v.co.z * 1.3, 3, seed)
        d = 0.72 + n * 0.56
        x = v.co.x * radii.x * d
        y = v.co.y * radii.y * d
        z = v.co.z * radii.z * d
        if flatten_bottom and z < -radii.z * 0.25:
            z = -radii.z * 0.25 + (z + radii.z * 0.25) * 0.18
        p = center + (rot_m @ Vector((x, y, z)))
        v.co = p

    # Copy into target bmesh
    vert_map = {}
    for v in tmp.verts:
        vert_map[v] = bm.verts.new(v.co)
    for f in tmp.faces:
        try:
            bm.faces.new([vert_map[v] for v in f.verts])
        except ValueError:
            pass
    tmp.free()


# ---------------------------------------------------------------------------
# 1 & 2. 360° Seamless Low-Poly Alpine Mountain Rings (500 & 200)
# ---------------------------------------------------------------------------
def build_mountain_ring(
    name: str,
    inner_half: float,       # squircle half-extent of inner shoreline (strictly outside playable islands!)
    hill_depth: float,       # radial width of green rolling foothills
    peak_depth: float,       # radial width of jagged rocky/snowy alpine peaks behind hills
    hill_height: float,
    peak_height: float,
    snowline_z: float,
    num_ang: int,
    tree_count: int,
    boulder_count: int,
    seed: int,
):
    print(f"Building {name}...")
    rng = random.Random(seed)

    # Rounded-square (squircle p=4) radial distance function so corners NEVER clip 500x500 or 200x200!
    def squircle_radius(angle: float, half_ext: float, p: float = 4.2) -> float:
        c = abs(math.cos(angle))
        s = abs(math.sin(angle))
        denom = (c ** p + s ** p) ** (1.0 / p)
        return half_ext / max(denom, 1e-5)

    # Radial profiles: underwater skirt -> rolling faceted green hills -> front rocky crags -> rear razor alpine spires -> outer skirt
    radial_stops = [
        (-20.0, "skirt_in"),
        (0.0,   "shore"),
        (hill_depth * 0.22, "hill_low"),
        (hill_depth * 0.48, "hill_mid"),
        (hill_depth * 0.74, "hill_crest"),
        (hill_depth * 1.00, "hill_back"),
        (hill_depth + peak_depth * 0.18, "crag_front"),
        (hill_depth + peak_depth * 0.38, "crag_ridge"),
        (hill_depth + peak_depth * 0.56, "alpine_valley"),
        (hill_depth + peak_depth * 0.78, "peak_ridge"),
        (hill_depth + peak_depth * 1.00, "peak_slope_out"),
        (hill_depth + peak_depth * 1.20, "skirt_out"),
    ]
    num_rad = len(radial_stops)

    grid = [[None for _ in range(num_ang)] for _ in range(num_rad)]
    hill_spawn_samples = []  # (Vector, slope_ok) for placing trees and boulders

    # Precompute sharp serrated alpine spire peaks around the 360° skyline (20-26 dramatic distinct triangular peaks like 목표지형2.png!)
    num_spires = 24 if inner_half >= 200 else 16
    spire_angles = [(i / num_spires) * math.tau + (rng.random() - 0.5) * (math.tau / num_spires) * 0.45 for i in range(num_spires)]
    spire_heights = [0.68 + rng.random() * 0.52 for _ in range(num_spires)]
    spire_widths = [0.09 + rng.random() * 0.08 for _ in range(num_spires)]

    num_crags = 28 if inner_half >= 200 else 18
    crag_angles = [((i + 0.5) / num_crags) * math.tau + (rng.random() - 0.5) * 0.12 for i in range(num_crags)]
    crag_heights = [0.36 + rng.random() * 0.34 for _ in range(num_crags)]
    crag_widths = [0.07 + rng.random() * 0.06 for _ in range(num_crags)]

    def eval_spires(ang: float, centers, heights, widths) -> float:
        best = 0.0
        for c_a, h_s, w_s in zip(centers, heights, widths):
            da = abs((ang - c_a + math.pi) % math.tau - math.pi)
            if da < w_s:
                # Sharp triangular alpine cone profile (linear slope near tip -> razor peaks!)
                t = 1.0 - (da / w_s)
                val = h_s * (t ** 1.15)
                if val > best:
                    best = val
        return best

    for ia in range(num_ang):
        angle = (ia / num_ang) * math.tau
        ca, sa = math.cos(angle), math.sin(angle)
        # Organic bay / peninsula coastline modulation
        shore_wave = (fbm2d(ca * 2.4 + 5.1, sa * 2.4 + 1.7, 3, seed + 5) - 0.5) * (hill_depth * 0.36)
        base_r = squircle_radius(angle, inner_half) + shore_wave

        spire_val = eval_spires(angle, spire_angles, spire_heights, spire_widths)
        crag_val = eval_spires(angle, crag_angles, crag_heights, crag_widths)
        hill_wave = fbm2d(ca * 3.8 - 2.0, sa * 3.8 + 2.0, 3, seed + 33)

        for ir, (dr, zone) in enumerate(radial_stops):
            # Subtle angular & radial vertex jitter for crisp organic faceted triangles
            ang_jitter = 0.0
            rad_jitter = 0.0
            if zone not in ("skirt_in", "skirt_out"):
                ang_jitter = (noise2d(ia * 0.83, ir * 1.47, seed + 200) - 0.5) * (math.tau / num_ang) * 0.52
                rad_jitter = (noise2d(ia * 1.21, ir * 0.93, seed + 250) - 0.5) * (hill_depth * 0.16)

            a_j = angle + ang_jitter
            r_j = max(inner_half * 0.85, base_r + dr + rad_jitter)
            wx = math.cos(a_j) * r_j
            wy = math.sin(a_j) * r_j

            n_detail = fbm2d(wx * 0.018, wy * 0.018, 3, seed + 77)
            n_ridge = ridged2d(wx * 0.014, wy * 0.014, 3, seed + 313)

            if zone == "skirt_in":
                wz = -26.0
            elif zone == "shore":
                wz = -4.2 + n_detail * 7.2
            elif zone == "hill_low":
                wz = hill_height * (0.24 + 0.34 * hill_wave + 0.24 * n_detail)
            elif zone == "hill_mid":
                wz = hill_height * (0.50 + 0.42 * hill_wave + 0.28 * n_detail)
            elif zone == "hill_crest":
                wz = hill_height * (0.68 + 0.48 * hill_wave + 0.26 * n_ridge)
            elif zone == "hill_back":
                wz = hill_height * (0.58 + 0.36 * hill_wave + 0.22 * n_detail)
            elif zone == "crag_front":
                wz = hill_height * 0.70 + peak_height * (0.14 + 0.36 * crag_val + 0.10 * n_ridge)
            elif zone == "crag_ridge":
                wz = hill_height * 0.60 + peak_height * (0.22 + 0.72 * crag_val + 0.14 * n_ridge)
            elif zone == "alpine_valley":
                wz = peak_height * (0.34 + 0.26 * spire_val + 0.18 * crag_val)
            elif zone == "peak_ridge":
                # Sharp hero alpine spires matching 목표지형2.png!
                wz = peak_height * (0.32 + 0.88 * spire_val + 0.14 * n_ridge)
            elif zone == "peak_slope_out":
                wz = peak_height * (0.20 + 0.32 * spire_val)
            else:  # skirt_out
                wz = -30.0

            grid[ir][ia] = Vector((wx, wy, wz))
            if zone in ("hill_low", "hill_mid", "hill_crest", "hill_back") and wz > 4.0:
                hill_spawn_samples.append((Vector((wx, wy, wz)), zone))

    # Split triangles cleanly into 3 biome-tintable MeshParts:
    #   Hills_Ring (ir 0..5), Peaks_Rock (ir 6..10 below snowline), Peaks_Snow (ir 6..10 above undulating snowline)
    bm_hills = bmesh.new()
    bm_rock = bmesh.new()
    bm_snow = bmesh.new()

    def add_tri(bm, p0, p1, p2):
        v0 = bm.verts.new(p0)
        v1 = bm.verts.new(p1)
        v2 = bm.verts.new(p2)
        try:
            bm.faces.new((v0, v1, v2))
        except ValueError:
            pass

    for ir in range(num_rad - 1):
        for ia in range(num_ang):
            ia_next = (ia + 1) % num_ang
            p00 = grid[ir][ia]
            p10 = grid[ir + 1][ia]
            p01 = grid[ir][ia_next]
            p11 = grid[ir + 1][ia_next]

            # Alternate diagonal orientation deterministically for natural jagged low-poly facets!
            if (ir + ia) % 2 == 0:
                tris = [(p00, p01, p11), (p00, p11, p10)]
            else:
                tris = [(p00, p01, p10), (p01, p11, p10)]

            for t0, t1, t2 in tris:
                centroid = (t0 + t1 + t2) / 3.0
                max_z = max(t0.z, t1.z, t2.z)
                if ir <= 5:
                    # Inner rolling green hills
                    add_tri(bm_hills, t0, t1, t2)
                else:
                    # Alpine mountain range: crisp dramatic snow caps descending down upper spire facets
                    ang = math.atan2(centroid.y, centroid.x)
                    local_snow = snowline_z + (fbm2d(math.cos(ang) * 5.0, math.sin(ang) * 5.0, 2, seed + 505) - 0.5) * (peak_height * 0.16)
                    if (centroid.z >= local_snow or max_z >= local_snow + peak_height * 0.18) and ir in (6, 7, 8, 9):
                        add_tri(bm_snow, t0, t1, t2)
                    else:
                        add_tri(bm_rock, t0, t1, t2)

    # Merge nearby vertices per bmesh cleanly (flat shading is applied per polygon, so shared verts stay crisp!)
    for bm in (bm_hills, bm_rock, bm_snow):
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.05)

    # Populate stylized low-poly pine trees along the green foothills (like 목표지형2.png!)
    bm_trunks = bmesh.new()
    bm_canopies = bmesh.new()
    bm_boulders = bmesh.new()

    # Interpolate random surface points directly on hill triangles for natural organic groves
    hill_tris = []
    for ir in range(1, 6):
        for ia in range(num_ang):
            ia_next = (ia + 1) % num_ang
            p00 = grid[ir][ia]
            p10 = grid[ir + 1][ia]
            p01 = grid[ir][ia_next]
            p11 = grid[ir + 1][ia_next]
            hill_tris.append((p00, p01, p11))
            hill_tris.append((p00, p11, p10))

    placed_trees = 0
    attempts = 0
    tree_positions = []
    min_tree_sep = 14.0 if inner_half >= 200 else 10.0

    while placed_trees < tree_count and attempts < tree_count * 12:
        attempts += 1
        t0, t1, t2 = rng.choice(hill_tris)
        u = rng.random()
        v = rng.random()
        if u + v > 1.0:
            u = 1.0 - u
            v = 1.0 - v
        p = t0 + (t1 - t0) * u + (t2 - t0) * v
        if p.z < 5.0 or p.z > hill_height * 1.15:
            continue
        # Check spacing
        too_close = False
        for tp in tree_positions:
            if (tp.x - p.x) ** 2 + (tp.y - p.y) ** 2 < min_tree_sep ** 2:
                too_close = True
                break
        if too_close:
            continue
        tree_positions.append(p)
        sc = (1.15 + rng.random() * 0.95) * (1.0 if inner_half >= 200 else 0.78)
        tiers = 3 if rng.random() < 0.7 else 4
        # Sink tree base slightly (-1.5) into sloped hill so trunk NEVER floats!
        add_pine_tree_to_bmeshes(
            bm_trunks,
            bm_canopies,
            Vector((p.x, p.y, p.z - 1.8 * sc)),
            scale=sc,
            yaw=rng.random() * math.tau,
            tiers=tiers,
            lean_deg=(rng.random() - 0.5) * 7.0,
            rng=rng,
        )
        placed_trees += 1

    # Place chunky faceted boulders along shoreline & green hill bases
    for b_idx in range(boulder_count):
        t0, t1, t2 = rng.choice(hill_tris)
        u = rng.random()
        v = rng.random()
        if u + v > 1.0:
            u = 1.0 - u
            v = 1.0 - v
        p = t0 + (t1 - t0) * u + (t2 - t0) * v
        if p.z < -1.0:
            continue
        sc = (6.0 + rng.random() * 9.0) * (1.0 if inner_half >= 200 else 0.65)
        add_faceted_rock_to_bmesh(
            bm_boulders,
            Vector((p.x, p.y, p.z - sc * 0.25)),
            Vector((sc * (0.9 + rng.random() * 0.4), sc * (0.8 + rng.random() * 0.4), sc * (0.65 + rng.random() * 0.4))),
            yaw=rng.random() * math.tau,
            seed=seed + 1000 + b_idx,
            subdivisions=1,
            flatten_bottom=False,
        )

    # Materials matching 목표지형2.png bright stylized alpine palette
    mat_hill = make_mat("Mat_MountainHills", srgb(98, 184, 128), roughness=0.9)
    mat_rock = make_mat("Mat_MountainRock", srgb(154, 178, 198), roughness=0.88)
    mat_snow = make_mat("Mat_MountainSnow", srgb(238, 246, 255), roughness=0.75)
    mat_trunk = make_mat("Mat_TreeTrunk", srgb(122, 82, 54), roughness=0.92)
    mat_canopy = make_mat("Mat_TreeCanopy", srgb(56, 138, 118), roughness=0.85)
    mat_boulder = make_mat("Mat_HillBoulder", srgb(138, 152, 166), roughness=0.88)

    objs = [
        create_mesh_object("Hills_Ring", bm_hills, mat_hill),
        create_mesh_object("Peaks_Rock", bm_rock, mat_rock),
        create_mesh_object("Peaks_Snow", bm_snow, mat_snow),
        create_mesh_object("Slope_Rocks", bm_boulders, mat_boulder),
        create_mesh_object("Slope_Trunks", bm_trunks, mat_trunk),
        create_mesh_object("Slope_Canopies", bm_canopies, mat_canopy),
    ]
    export_objects_glb(objs, f"{name}.glb")
    return objs


# ---------------------------------------------------------------------------
# 3. Individual Modular Props (Trees, Boulders, Boss Gate, Portal Altar, Lantern)
# ---------------------------------------------------------------------------
def build_pine_tree_asset(filename: str, tiers: int, scale: float, lean: float, seed: int):
    clear_scene()
    rng = random.Random(seed)
    bm_t = bmesh.new()
    bm_c = bmesh.new()
    add_pine_tree_to_bmeshes(bm_t, bm_c, Vector((0, 0, 0)), scale=scale, yaw=0.0, tiers=tiers, lean_deg=lean, rng=rng)
    mat_trunk = make_mat("Mat_PineTrunk", srgb(116, 76, 48), roughness=0.92)
    mat_canopy = make_mat("Mat_PineCanopy", srgb(48, 152, 82), roughness=0.82)
    objs = [
        create_mesh_object("Trunk", bm_t, mat_trunk),
        create_mesh_object("Canopy", bm_c, mat_canopy),
    ]
    export_objects_glb(objs, filename)


def build_boulder_cluster_asset(filename: str, tall: bool, seed: int):
    clear_scene()
    bm_r = bmesh.new()
    bm_m = bmesh.new()
    if not tall:
        add_faceted_rock_to_bmesh(bm_r, Vector((0.0, 0.0, 2.1)), Vector((3.8, 3.2, 2.8)), 0.3, seed, 2, True)
        add_faceted_rock_to_bmesh(bm_r, Vector((3.0, -1.6, 1.3)), Vector((2.3, 2.0, 1.8)), 1.4, seed + 7, 1, True)
        add_faceted_rock_to_bmesh(bm_r, Vector((-2.6, 1.5, 1.1)), Vector((1.9, 2.1, 1.5)), 2.5, seed + 13, 1, True)
        add_faceted_rock_to_bmesh(bm_m, Vector((0.2, -0.3, 4.45)), Vector((2.5, 2.2, 0.95)), 0.5, seed + 21, 1, False)
    else:
        add_faceted_rock_to_bmesh(bm_r, Vector((0.0, 0.0, 4.2)), Vector((3.4, 3.0, 5.4)), 0.6, seed, 2, True)
        add_faceted_rock_to_bmesh(bm_r, Vector((2.8, 1.2, 2.0)), Vector((2.4, 2.2, 2.7)), 1.9, seed + 9, 1, True)
        add_faceted_rock_to_bmesh(bm_r, Vector((-2.9, -1.0, 1.5)), Vector((2.2, 2.0, 2.0)), 2.8, seed + 19, 1, True)
        add_faceted_rock_to_bmesh(bm_m, Vector((2.7, 1.1, 4.4)), Vector((1.9, 1.7, 0.85)), 1.2, seed + 29, 1, False)

    # Seat exact bottom to Z = 0
    for bm in (bm_r,):
        min_z = min(v.co.z for v in bm.verts)
        if min_z != 0:
            for v in bm_r.verts:
                v.co.z -= min_z
            for v in bm_m.verts:
                v.co.z -= min_z

    mat_rock = make_mat("Mat_ClusterRock", srgb(132, 144, 156), roughness=0.88)
    mat_moss = make_mat("Mat_ClusterMoss", srgb(84, 178, 76), roughness=0.85)
    objs = [
        create_mesh_object("Rocks", bm_r, mat_rock),
        create_mesh_object("Moss", bm_m, mat_moss),
    ]
    export_objects_glb(objs, filename)


def add_box(bm: bmesh.types.BMesh, center: Vector, size: Vector, rot: Euler = None):
    m = Matrix.Translation(center)
    if rot is not None:
        m = m @ rot.to_matrix().to_4x4()
    m = m @ Matrix.Diagonal((size.x, size.y, size.z, 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)


def add_beveled_box(bm: bmesh.types.BMesh, center: Vector, size: Vector, bevel: float = 0.22, rot: Euler = None):
    """Creates a crisp chamfered (1-segment bevel) architectural stone/metal block."""
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0)
    for v in tmp.verts:
        v.co.x *= size.x
        v.co.y *= size.y
        v.co.z *= size.z
    max_b = min(size.x, size.y, size.z) * 0.35
    b_amt = min(bevel, max_b)
    if b_amt > 0.01:
        bmesh.ops.bevel(
            tmp,
            geom=tmp.edges[:],
            offset=b_amt,
            offset_type='OFFSET',
            segments=1,
            profile=0.5,
            affect='EDGES',
            clamp_overlap=True,
        )
    m = Matrix.Translation(center)
    if rot is not None:
        m = m @ rot.to_matrix().to_4x4()
    bmesh.ops.transform(tmp, matrix=m, verts=tmp.verts[:])
    vmap = {v: bm.verts.new(v.co) for v in tmp.verts}
    for f in tmp.faces:
        try:
            bm.faces.new([vmap[v] for v in f.verts])
        except ValueError:
            pass
    tmp.free()


def add_frustum(
    bm: bmesh.types.BMesh,
    center: Vector,
    r_bot: float,
    r_top: float,
    height: float,
    segments: int = 8,
    rot: Euler = None,
    mat_override: Matrix = None,
):
    m = mat_override if mat_override is not None else Matrix.Translation(center)
    if mat_override is None and rot is not None:
        m = m @ rot.to_matrix().to_4x4()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=True,
        segments=segments,
        radius1=r_bot,
        radius2=r_top,
        depth=height,
        matrix=m,
    )


def add_crystal(bm: bmesh.types.BMesh, center: Vector, radius: float, height: float, segments: int = 6, rot: Euler = None):
    """Faceted double-pyramid fantasy crystal."""
    m = Matrix.Translation(center)
    if rot is not None:
        m = m @ rot.to_matrix().to_4x4()
    bmesh.ops.create_cone(
        bm, cap_ends=False, segments=segments, radius1=radius, radius2=0.0, depth=height * 0.62,
        matrix=m @ Matrix.Translation(Vector((0, 0, height * 0.31))),
    )
    bmesh.ops.create_cone(
        bm, cap_ends=False, segments=segments, radius1=0.0, radius2=radius, depth=height * 0.38,
        matrix=m @ Matrix.Translation(Vector((0, 0, -height * 0.19))),
    )


def add_faceted_ring(bm: bmesh.types.BMesh, center: Vector, major_r: float, minor_r: float, major_segs: int = 16, minor_segs: int = 6, rot: Euler = None):
    """Lightweight low-poly chamfered torus ring (for arcane halos & iron collars)."""
    m = Matrix.Translation(center)
    if rot is not None:
        m = m @ rot.to_matrix().to_4x4()
    rings = []
    for i in range(major_segs):
        a = (i / major_segs) * math.tau
        ca, sa = math.cos(a), math.sin(a)
        ring = []
        for j in range(minor_segs):
            b = (j / minor_segs) * math.tau
            r = major_r + math.cos(b) * minor_r
            z = math.sin(b) * minor_r
            p = m @ Vector((ca * r, sa * r, z))
            ring.append(bm.verts.new(p))
        rings.append(ring)
    for i in range(major_segs):
        ni = (i + 1) % major_segs
        for j in range(minor_segs):
            nj = (j + 1) % minor_segs
            bm.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj]))


def add_curved_horn(bm: bmesh.types.BMesh, base_pos: Vector, side: int, scale: float = 1.0):
    """Sculpted curved low-poly beast horn arching outward & upward for Boss Gate centerpiece."""
    steps = 6
    sides = 5
    rings = []
    for i in range(steps):
        t = i / (steps - 1)
        # Outward sweep then sharp dramatic upward curve
        hx = side * (1.8 + t * 5.2 + (t ** 2) * 1.4) * scale
        hy = (-0.6 + math.sin(t * math.pi) * 1.4) * scale
        hz = (t * 2.2 + (t ** 2.4) * 5.6) * scale
        rad = (1.15 * (1.0 - t * 0.88)) * scale
        # Tangent approximation
        tx = side * (5.2 + 2.8 * t)
        ty = math.cos(t * math.pi) * math.pi * 1.4
        tz = 2.2 + 2.4 * 5.6 * (max(t, 0.01) ** 1.4)
        tangent = Vector((tx, ty, tz)).normalized()
        up = Vector((0, 1, 0))
        u_axis = tangent.cross(up).normalized()
        v_axis = tangent.cross(u_axis).normalized()
        c = base_pos + Vector((hx, hy, hz))
        if i == steps - 1:
            tip = bm.verts.new(c)
            rings.append([tip])
        else:
            ring = []
            for s in range(sides):
                a = (s / sides) * math.tau
                p = c + (u_axis * math.cos(a) + v_axis * math.sin(a)) * rad
                ring.append(bm.verts.new(p))
            rings.append(ring)
    for i in range(steps - 2):
        for s in range(sides):
            ns = (s + 1) % sides
            bm.faces.new((rings[i][s], rings[i][ns], rings[i + 1][ns], rings[i + 1][s]))
    # Cap base & tip
    bm.faces.new(list(reversed(rings[0])))
    tip = rings[-1][0]
    for s in range(sides):
        ns = (s + 1) % sides
        bm.faces.new((rings[-2][s], rings[-2][ns], tip))


def build_boss_colosseum_gate():
    """Hero Sculpted Fantasy Colosseum Boss Gate (~2,400 tris, strictly <= 3,000 tris).
    Clear opening: 18 studs wide x 20.5 studs tall so giant bosses & players pass cleanly."""
    clear_scene()
    bm_stone = bmesh.new()
    bm_dark = bmesh.new()
    bm_gold = bmesh.new()
    bm_rune = bmesh.new()
    bm_fire = bmesh.new()

    # 1. Twin Beveled Castle Bastion Towers (X = ±13.0 -> inner opening = 18.6 studs clear!)
    for side in (-1, 1):
        px = side * 13.0
        # 3-tier chamfered foundation plinth
        add_beveled_box(bm_dark, Vector((px, 0.0, 0.9)), Vector((9.6, 9.4, 1.8)), 0.35)
        add_beveled_box(bm_stone, Vector((px, 0.0, 2.5)), Vector((8.6, 8.4, 1.6)), 0.30)
        add_box(bm_dark, Vector((px, 0.0, 3.6)), Vector((7.9, 7.7, 0.8)))

        # Diagonal sloped corner buttresses anchoring each tower solidly into the ground
        for bx_s in (-1, 1):
            for by_s in (-1, 1):
                if bx_s == -side:
                    continue
                bpos = Vector((px + bx_s * 3.8, by_s * 3.6, 4.2))
                brot = Euler((by_s * math.radians(-12), bx_s * math.radians(14), 0))
                add_beveled_box(bm_stone, bpos, Vector((2.2, 2.2, 8.2)), 0.25, brot)
                add_box(bm_dark, Vector((px + bx_s * 3.4, by_s * 3.2, 8.2)), Vector((2.5, 2.5, 0.9)))

        # Main chamfered tower shaft with alternating stepped relief bands
        add_beveled_box(bm_stone, Vector((px, 0.0, 12.8)), Vector((6.8, 6.6, 17.8)), 0.40)
        for bz in (7.0, 12.8, 18.6):
            add_box(bm_dark, Vector((px, 0.0, bz)), Vector((7.5, 7.3, 1.0)))
            add_box(bm_gold, Vector((px, 0.0, bz)), Vector((7.7, 7.5, 0.28)))

        # Recessed gothic rune lancets on front & back faces of both towers
        for fy in (-3.35, 3.35):
            add_box(bm_dark, Vector((px, fy, 12.8)), Vector((2.2, 0.7, 10.6)))
            add_crystal(bm_rune, Vector((px, fy + (0.28 if fy > 0 else -0.28), 12.8)), 0.62, 8.6, segments=6)

        # Flared corbelled turret crown & beveled castle battlements
        add_box(bm_dark, Vector((px, 0.0, 22.1)), Vector((7.8, 7.6, 1.2)))
        add_beveled_box(bm_stone, Vector((px, 0.0, 23.6)), Vector((8.6, 8.4, 2.0)), 0.30)
        add_box(bm_gold, Vector((px, 0.0, 24.7)), Vector((8.8, 8.6, 0.26)))
        # 4 corner merlons + center turret spire finial
        for mx in (-3.1, 3.1):
            for my in (-3.0, 3.0):
                add_box(bm_stone, Vector((px + mx, my, 25.9)), Vector((2.1, 2.1, 2.3)))
                add_box(bm_dark, Vector((px + mx, my, 27.2)), Vector((2.3, 2.3, 0.45)))
        # Central golden spear finial atop each bastion tower
        add_frustum(bm_dark, Vector((px, 0.0, 25.5)), 1.5, 0.9, 1.8, segments=6)
        add_frustum(bm_gold, Vector((px, 0.0, 27.6)), 0.65, 0.0, 2.8, segments=6)

        # Twin Sculpted Octagonal Fire Braziers flanking the front entrance (Y = -6.4 -> front side!)
        bx, by = px, -6.4
        add_frustum(bm_dark, Vector((bx, by, 0.7)), 2.5, 2.2, 1.4, segments=6)
        add_frustum(bm_stone, Vector((bx, by, 2.8)), 1.8, 1.25, 3.0, segments=6)
        add_faceted_ring(bm_gold, Vector((bx, by, 4.3)), 1.45, 0.22, major_segs=8, minor_segs=4)
        # Flared faceted iron fire bowl
        add_frustum(bm_dark, Vector((bx, by, 5.2)), 1.2, 2.4, 1.6, segments=8)
        add_faceted_ring(bm_gold, Vector((bx, by, 6.0)), 2.35, 0.20, major_segs=8, minor_segs=4)
        # Stylized multi-tongue low-poly roaring flame!
        add_frustum(bm_fire, Vector((bx, by, 6.2)), 1.9, 1.5, 0.7, segments=6)
        add_frustum(bm_fire, Vector((bx, by, 8.1)), 1.35, 0.0, 3.8, segments=5)
        add_frustum(bm_fire, Vector((bx - 0.75, by + 0.35, 7.4)), 0.78, 0.0, 2.4, segments=5, rot=Euler((0.15, -0.22, 0.3)))
        add_frustum(bm_fire, Vector((bx + 0.70, by - 0.30, 7.5)), 0.72, 0.0, 2.6, segments=5, rot=Euler((-0.12, 0.24, -0.4)))

    # 2. Grand 11-Segment Sculpted Beveled Archway (stepped alternating masonry -> ZERO Z-fighting!)
    arch_segs = 11
    for i in range(arch_segs):
        t = (i / (arch_segs - 1)) * 2.0 - 1.0  # -1..+1
        ax = t * 11.2
        az = 21.8 + (1.0 - t * t) * 4.2
        tilt = -t * 0.34
        is_keystone = abs(t) < 0.14
        is_dark = (i % 2 == 1)
        w = 3.2 if is_keystone else 2.85
        h = 5.4 if is_keystone else (3.9 if is_dark else 3.5)
        dy = 6.8 if is_keystone else (6.2 if is_dark else 5.5)
        bm_target = bm_dark if is_dark else bm_stone
        add_beveled_box(bm_target, Vector((ax, 0.0, az)), Vector((w, dy, h)), 0.22, Euler((0, tilt, 0)))
    # Continuous recessed vaulted inner soffit beam (zero gaps, zero coplanar faces)
    for i in range(arch_segs - 1):
        t = ((i + 0.5) / (arch_segs - 1)) * 2.0 - 1.0
        ax = t * 11.2
        az = 21.5 + (1.0 - t * t) * 4.2
        tilt = -t * 0.34
        add_box(bm_stone, Vector((ax, 0.0, az)), Vector((2.9, 4.5, 2.6)), Euler((0, tilt, 0)))

    # 3. Hero Centerpiece Crest: Golden Horned Beast Medallion + Glowing Boss Jewel atop Keystone!
    crest_z = 26.8
    # Layered octagonal shield backing
    add_frustum(bm_dark, Vector((0, 0, crest_z)), 3.2, 2.9, 7.0, segments=8, rot=Euler((math.radians(90), 0, 0)))
    add_faceted_ring(bm_gold, Vector((0, 3.4, crest_z)), 2.55, 0.36, major_segs=8, minor_segs=4, rot=Euler((math.radians(90), 0, 0)))
    add_faceted_ring(bm_gold, Vector((0, -3.4, crest_z)), 2.55, 0.36, major_segs=8, minor_segs=4, rot=Euler((math.radians(90), 0, 0)))
    # Glowing faceted boss jewel on front & back
    add_crystal(bm_rune, Vector((0, 3.6, crest_z)), 1.55, 3.6, segments=6)
    add_crystal(bm_rune, Vector((0, -3.6, crest_z)), 1.55, 3.6, segments=6)
    # Twin Sweeping Curved Golden/Ivory Beast Horns crowning the archway!
    add_curved_horn(bm_gold, Vector((0.0, 0.0, crest_z - 0.6)), side=-1, scale=1.05)
    add_curved_horn(bm_gold, Vector((0.0, 0.0, crest_z - 0.6)), side=1, scale=1.05)
    # Crown spike atop crest
    add_frustum(bm_gold, Vector((0, 0, crest_z + 4.4)), 1.05, 0.0, 3.2, segments=6)

    mat_stone = make_mat("Mat_GateStone", srgb(156, 164, 176), roughness=0.86)
    mat_dark = make_mat("Mat_GateDarkTrim", srgb(74, 82, 96), roughness=0.78, metallic=0.20)
    mat_gold = make_mat("Mat_GateGold", srgb(236, 186, 68), roughness=0.42, metallic=0.75)
    mat_rune = make_mat("Mat_GateRune", srgb(255, 118, 38), roughness=0.22, emission_strength=2.8)
    mat_fire = make_mat("Mat_GateFire", srgb(255, 194, 58), roughness=0.20, emission_strength=3.6)

    objs = [
        create_mesh_object("Gate_Stone", bm_stone, mat_stone),
        create_mesh_object("Gate_DarkTrim", bm_dark, mat_dark),
        create_mesh_object("Gate_GoldAccent", bm_gold, mat_gold),
        create_mesh_object("Gate_RuneGlow", bm_rune, mat_rune),
        create_mesh_object("Gate_Embers", bm_fire, mat_fire),
    ]
    export_objects_glb(objs, "Env_BossColosseumGate.glb")


def build_portal_altar():
    """Hero Sculpted Arcane Sanctuary Portal Altar (~2,400 tris, strictly <= 3,000 tris).
    Encircles PORTAL_RADIUS = 16 studs cleanly with 4 open cardinal entryways."""
    clear_scene()
    bm_stone = bmesh.new()
    bm_dark = bmesh.new()
    bm_gold = bmesh.new()
    bm_rune = bmesh.new()

    segs = 12
    r_inner = 15.8
    r_outer = 20.6

    # 1. Two-Tier Stepped Chamfered 12-Sided Sanctuary Ring (alternating heights -> ZERO Z-fighting!)
    for i in range(segs):
        a = (i / segs) * math.tau
        rm = (r_inner + r_outer) * 0.5
        chord = 2.0 * rm * math.sin(math.pi / segs) * 1.10
        rot = Euler((0, 0, a + math.pi * 0.5))
        # Outer low bevel step (walkable smooth curb)
        r_step = r_outer + 1.15
        chord_out = 2.0 * r_step * math.sin(math.pi / segs) * 1.08
        add_box(
            bm_dark if i % 2 == 0 else bm_stone,
            Vector((math.cos(a) * r_step, math.sin(a) * r_step, 0.22 if i % 2 == 0 else 0.28)),
            Vector((chord_out, 2.3, 0.44 if i % 2 == 0 else 0.56)),
            rot,
        )
        # Main carved altar ring masonry (light stone beveled; recessed dark stone crisp box -> <= 2,850 tris!)
        if i % 2 == 0:
            add_beveled_box(bm_stone, Vector((math.cos(a) * rm, math.sin(a) * rm, 0.58)), Vector((chord, 4.4, 1.16)), 0.18, rot)
            rune_z = 1.22
        else:
            add_box(bm_dark, Vector((math.cos(a) * rm, math.sin(a) * rm, 0.46)), Vector((chord, 3.8, 0.92)), rot)
            rune_z = 0.98
        # Glowing arcane rune channel tracing the inner portal lip
        add_box(bm_rune, Vector((math.cos(a) * (r_inner + 0.45), math.sin(a) * (r_inner + 0.45), rune_z)), Vector((chord * 0.72, 0.58, 0.22)), rot)

    # 2. 4 Cardinal Entry Threshold Chevrons (N/S/E/W: low walkable welcome pads + twin mini rune bollards!)
    for idx in range(4):
        a = math.radians(idx * 90)
        dir_v = Vector((math.cos(a), math.sin(a), 0.0))
        tan_v = Vector((-math.sin(a), math.cos(a), 0.0))
        rot = Euler((0, 0, a + math.pi * 0.5))
        # Glowing directional chevron inlay at outer approach
        p_chev = dir_v * (r_outer + 2.6) + Vector((0, 0, 0.16))
        add_box(bm_rune, p_chev, Vector((3.2, 1.2, 0.16)), rot)
        # Twin flanking low ornate sanctuary bollards on either side of each entry
        for side in (-1, 1):
            bp = dir_v * (r_outer + 0.4) + tan_v * (side * 4.2)
            add_frustum(bm_dark, bp + Vector((0, 0, 0.75)), 1.25, 1.05, 1.5, segments=6)
            add_frustum(bm_stone, bp + Vector((0, 0, 2.15)), 0.95, 0.75, 1.4, segments=6)
            add_frustum(bm_gold, bp + Vector((0, 0, 2.9)), 1.0, 0.9, 0.28, segments=6)
            add_crystal(bm_rune, bp + Vector((0, 0, 3.95)), 0.52, 1.75, segments=5)

    # 3. 4 Dramatic Sculpted Split-Prong Arcane Monoliths (at 45° / 135° / 225° / 315°)
    for idx in range(4):
        a = math.radians(45 + idx * 90)
        r_pil = 19.2
        px, py = math.cos(a) * r_pil, math.sin(a) * r_pil
        rot_z = Euler((0, 0, a))

        # Multi-tier beveled hexagonal shrine plinth
        add_frustum(bm_dark, Vector((px, py, 0.85)), 3.9, 3.5, 1.7, segments=6, rot=rot_z)
        add_frustum(bm_stone, Vector((px, py, 2.25)), 3.1, 2.6, 1.2, segments=6, rot=rot_z)
        add_faceted_ring(bm_gold, Vector((px, py, 2.9)), 2.75, 0.22, major_segs=8, minor_segs=4, rot=rot_z)

        # Inward-arching sculpted monolith spine
        lean_mat = (
            Matrix.Translation(Vector((px, py, 2.7)))
            @ Matrix.Rotation(a, 4, 'Z')
            @ Matrix.Rotation(math.radians(-15), 4, 'Y')
        )
        # Main lower tapered 6-sided obelisk shaft
        add_frustum(bm_stone, Vector(), 1.95, 1.25, 9.2, segments=6, mat_override=lean_mat @ Matrix.Translation(Vector((0, 0, 4.6))))
        # Forged dark slate & gold mid-collar bands
        add_frustum(bm_dark, Vector(), 1.85, 1.65, 1.3, segments=6, mat_override=lean_mat @ Matrix.Translation(Vector((0, 0, 4.4))))
        add_frustum(bm_rune, Vector(), 1.60, 1.50, 0.85, segments=6, mat_override=lean_mat @ Matrix.Translation(Vector((0, 0, 6.2))))
        add_frustum(bm_dark, Vector(), 1.52, 1.42, 1.1, segments=6, mat_override=lean_mat @ Matrix.Translation(Vector((0, 0, 8.8))))

        # Split Twin Curving Stone Prongs cradling the floating Arcane Crystal!
        for ps in (-1, 1):
            prong_m = (
                lean_mat
                @ Matrix.Translation(Vector((0.0, ps * 1.05, 9.2)))
                @ Matrix.Rotation(ps * math.radians(14), 4, 'X')
            )
            add_frustum(bm_stone, Vector(), 0.72, 0.22, 6.6, segments=5, mat_override=prong_m @ Matrix.Translation(Vector((0, 0, 3.3))))
            add_frustum(bm_gold, Vector(), 0.56, 0.48, 0.55, segments=5, mat_override=prong_m @ Matrix.Translation(Vector((0, 0, 2.2))))

        # Floating Hero Arcane Crystal + Tilted Golden Halo Ring nestled between the twin prongs!
        cryst_world = lean_mat @ Vector((0.0, 0.0, 13.6))
        add_crystal(bm_rune, cryst_world, 1.35, 4.8, segments=6, rot=Euler((0, 0, a)))
        add_faceted_ring(bm_gold, cryst_world, 2.15, 0.18, major_segs=8, minor_segs=4, rot=Euler((math.radians(24), math.radians(-18), a)))
        # Tiny orbiting rune crystal shard above crown
        add_crystal(bm_rune, cryst_world + Vector((0, 0, 3.6)), 0.52, 1.6, segments=5)

        # Floating Ancient Stone Fragment hovering gracefully beside monolith tip toward portal center
        frag_a = a + math.radians(22)
        frag_p = Vector((math.cos(frag_a) * 16.5, math.sin(frag_a) * 16.5, 11.2))
        add_box(bm_stone, frag_p, Vector((1.7, 1.2, 2.4)), Euler((0.25, -0.30, frag_a)))
        add_crystal(bm_rune, frag_p + Vector((0, 0, 1.9)), 0.38, 1.15, segments=5)

    mat_stone = make_mat("Mat_AltarStone", srgb(168, 176, 188), roughness=0.84)
    mat_dark = make_mat("Mat_AltarDark", srgb(70, 80, 98), roughness=0.76, metallic=0.22)
    mat_gold = make_mat("Mat_AltarGold", srgb(240, 194, 76), roughness=0.38, metallic=0.78)
    mat_rune = make_mat("Mat_AltarRune", srgb(56, 228, 255), roughness=0.18, emission_strength=3.2)

    objs = [
        create_mesh_object("Altar_Stone", bm_stone, mat_stone),
        create_mesh_object("Altar_DarkTrim", bm_dark, mat_dark),
        create_mesh_object("Altar_GoldTrim", bm_gold, mat_gold),
        create_mesh_object("Altar_Runes", bm_rune, mat_rune),
    ]
    export_objects_glb(objs, "Env_PortalAltar.glb")


def build_lego_lantern_post():
    """Stylized Lego Street Lantern matching 목표지형3.png."""
    clear_scene()
    bm_stone = bmesh.new()
    bm_wood = bmesh.new()
    bm_iron = bmesh.new()
    bm_glow = bmesh.new()

    add_box(bm_stone, Vector((0, 0, 0.4)), Vector((2.2, 2.2, 0.8)))
    add_box(bm_stone, Vector((0, 0, 1.05)), Vector((1.7, 1.7, 0.5)))
    add_box(bm_wood, Vector((0, 0, 3.9)), Vector((0.85, 0.85, 5.2)))
    add_box(bm_iron, Vector((0, 0, 6.65)), Vector((1.65, 1.65, 0.35)))
    # Lantern glow glass core
    add_box(bm_glow, Vector((0, 0, 7.65)), Vector((1.25, 1.25, 1.65)))
    # 4 corner iron struts
    for sx in (-0.68, 0.68):
        for sy in (-0.68, 0.68):
            add_box(bm_iron, Vector((sx, sy, 7.65)), Vector((0.18, 0.18, 1.75)))
    # Stepped pyramid cap
    add_box(bm_iron, Vector((0, 0, 8.65)), Vector((1.85, 1.85, 0.35)))
    add_box(bm_iron, Vector((0, 0, 9.05)), Vector((1.1, 1.1, 0.45)))
    add_box(bm_iron, Vector((0, 0, 9.4)), Vector((0.45, 0.45, 0.35)))

    mat_stone = make_mat("Mat_PostStone", srgb(152, 162, 174), roughness=0.88)
    mat_wood = make_mat("Mat_PostWood", srgb(98, 66, 42), roughness=0.90)
    mat_iron = make_mat("Mat_PostIron", srgb(48, 54, 64), roughness=0.65, metallic=0.55)
    mat_glow = make_mat("Mat_LanternGlow", srgb(255, 224, 96), roughness=0.2, emission_strength=3.5)

    objs = [
        create_mesh_object("Post_Base", bm_stone, mat_stone),
        create_mesh_object("Post_Wood", bm_wood, mat_wood),
        create_mesh_object("Post_Iron", bm_iron, mat_iron),
        create_mesh_object("Lantern_Glow", bm_glow, mat_glow),
    ]
    export_objects_glb(objs, "Env_LegoLanternPost.glb")


# ---------------------------------------------------------------------------
# Preview Renderer (Cycles CPU with fast denoiser — crisp cartoon daylight!)
# ---------------------------------------------------------------------------
def setup_preview_lighting_and_camera(cam_loc: Vector, cam_target: Vector, lens: float = 34.0):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'AgX'

    # Bright cartoon sky world
    world = bpy.data.worlds.new("CartoonSky")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (*srgb(122, 198, 248), 1.0)
        bg.inputs["Strength"].default_value = 0.85

    # Warm crisp sunlight
    sun_data = bpy.data.lights.new("Sun", type='SUN')
    sun_data.energy = 3.8
    sun_data.color = srgb(255, 248, 232)
    sun_data.angle = math.radians(2.0)
    sun_obj = bpy.data.objects.new("Sun", sun_data)
    scene.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = Euler((math.radians(48), math.radians(16), math.radians(38)))

    # Camera
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = lens
    cam_data.clip_end = 5000.0
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam_obj)
    cam_obj.location = cam_loc
    direction = cam_target - cam_loc
    cam_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    scene.camera = cam_obj


def render_mountain_previews():
    clear_scene()
    # Rebuild 500 ring for preview (exact same seed as exported file)
    build_mountain_ring(
        name="LowPoly_MountainRing_500",
        inner_half=288.0,
        hill_depth=96.0,
        peak_depth=168.0,
        hill_height=62.0,
        peak_height=218.0,
        snowline_z=118.0,
        num_ang=116,
        tree_count=205,
        boulder_count=56,
        seed=42,
    )

    # Add temporary mock turquoise water plane & sample Lego green island ONLY for visual preview!
    bm_water = bmesh.new()
    add_box(bm_water, Vector((0, 0, -2.5)), Vector((1600, 1600, 0.5)))
    create_mesh_object("Preview_Water", bm_water, make_mat("PreviewWater", srgb(76, 198, 232), roughness=0.25))

    bm_isl = bmesh.new()
    add_box(bm_isl, Vector((0, 0, -1.0)), Vector((440, 440, 2.0)))
    create_mesh_object("Preview_Island", bm_isl, make_mat("PreviewGrass", srgb(82, 196, 72), roughness=0.85))

    # 1. Eye-level view matching 목표지형2.png framing!
    setup_preview_lighting_and_camera(Vector((0, -195, 16)), Vector((0, 380, 72)), lens=28.0)
    bpy.context.scene.render.filepath = os.path.join(PREVIEW_DIR, "preview_mountain_500_eyelevel.png")
    bpy.ops.render.render(write_still=True)

    # 2. High aerial panorama
    setup_preview_lighting_and_camera(Vector((0, -520, 390)), Vector((0, 60, 20)), lens=26.0)
    bpy.context.scene.render.filepath = os.path.join(PREVIEW_DIR, "preview_mountain_500_aerial.png")
    bpy.ops.render.render(write_still=True)


def render_props_showcase():
    clear_scene()
    # Dedicated beauty close-up of the two upgraded Hero Landmarks!
    hero_placements = [
        ("Env_BossColosseumGate.glb", Vector((-24, 6, 0)), Euler((0, 0, math.radians(-14)))),  # front braziers facing camera!
        ("Env_PortalAltar.glb", Vector((24, 8, 0)), Euler((0, 0, math.radians(20)))),
    ]
    for fname, loc, rot in hero_placements:
        fpath = os.path.join(OUT_DIR, fname)
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=fpath)
        added = [o for o in bpy.context.scene.objects if o not in before]
        for o in added:
            if o.parent is None:
                o.location += loc
                o.rotation_euler = rot

    bm_floor = bmesh.new()
    add_box(bm_floor, Vector((0, 4, -0.5)), Vector((160, 120, 1.0)))
    create_mesh_object("Preview_Floor", bm_floor, make_mat("PreviewStage", srgb(106, 194, 96), roughness=0.88))

    setup_preview_lighting_and_camera(Vector((0, -76, 23)), Vector((0, 6, 13)), lens=32.0)
    bpy.context.scene.render.filepath = os.path.join(PREVIEW_DIR, "preview_hero_landmarks.png")
    bpy.ops.render.render(write_still=True)

    # Full props showcase
    clear_scene()
    placements = [
        ("Env_BossColosseumGate.glb", Vector((-22, 12, 0)), Euler((0, 0, math.radians(-10)))),
        ("Env_PortalAltar.glb", Vector((24, 14, 0)), Euler((0, 0, math.radians(15)))),
        ("Env_PineTree_A.glb", Vector((-16, -16, 0)), Euler((0, 0, 0))),
        ("Env_PineTree_B.glb", Vector((-4, -18, 0)), Euler((0, 0, 0))),
        ("Env_BoulderCluster_A.glb", Vector((8, -14, 0)), Euler((0, 0, 0))),
        ("Env_BoulderCluster_B.glb", Vector((19, -15, 0)), Euler((0, 0, 0))),
        ("Env_LegoLanternPost.glb", Vector((29, -12, 0)), Euler((0, 0, 0))),
    ]
    for fname, loc, rot in placements:
        fpath = os.path.join(OUT_DIR, fname)
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=fpath)
        added = [o for o in bpy.context.scene.objects if o not in before]
        for o in added:
            if o.parent is None:
                o.location += loc
                o.rotation_euler = rot

    bm_floor2 = bmesh.new()
    add_box(bm_floor2, Vector((4, 0, -0.5)), Vector((140, 100, 1.0)))
    create_mesh_object("Preview_Floor2", bm_floor2, make_mat("PreviewStage2", srgb(106, 194, 96), roughness=0.88))

    setup_preview_lighting_and_camera(Vector((6, -72, 26)), Vector((4, 4, 11)), lens=34.0)
    bpy.context.scene.render.filepath = os.path.join(PREVIEW_DIR, "preview_props_showcase.png")
    bpy.ops.render.render(write_still=True)


def main():
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    print("=== WildHunter Low-Poly 3D Environment Pack Generation ===")

    # 1. 500x500 Mountain Ring (Lobby & B1F-B15F Dungeons) + previews
    render_mountain_previews()

    # 2. 200x200 Mountain Ring (Tutorial Boss Arena)
    clear_scene()
    build_mountain_ring(
        name="LowPoly_MountainRing_200",
        inner_half=122.0,
        hill_depth=48.0,
        peak_depth=88.0,
        hill_height=36.0,
        peak_height=126.0,
        snowline_z=66.0,
        num_ang=88,
        tree_count=125,
        boulder_count=36,
        seed=108,
    )

    # 3. Modular Environment Props
    build_pine_tree_asset("Env_PineTree_A.glb", tiers=3, scale=1.15, lean=1.5, seed=21)
    build_pine_tree_asset("Env_PineTree_B.glb", tiers=4, scale=1.35, lean=-3.0, seed=55)
    build_boulder_cluster_asset("Env_BoulderCluster_A.glb", tall=False, seed=71)
    build_boulder_cluster_asset("Env_BoulderCluster_B.glb", tall=True, seed=93)
    build_boss_colosseum_gate()
    build_portal_altar()
    build_lego_lantern_post()

    # 4. Props showcase render
    render_props_showcase()

    print("=== ALL GLB ASSETS & PREVIEWS GENERATED SUCCESSFULLY ===")


if __name__ == "__main__":
    main()
