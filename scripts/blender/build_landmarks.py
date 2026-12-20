"""Blender -b --factory-startup --python scripts/blender/build_landmarks.py -- 4 (or 5).
One closed, flat-shaded mesh per swatch. Blender -Y faces Studio +Z.
"""
import sys
from math import cos, sin, tau, pi
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector, Euler

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).parent))
import generate_env_pack as pack

pack.OUT_DIR = str(ROOT / "assets/meshes/env")
meshes = {}


def layer(color):
    if color not in meshes:
        meshes[color] = bmesh.new()
    return meshes[color]


def box(color, pos, size, tilt=0, yaw=0):
    pack.add_beveled_box(layer(color), Vector(pos), Vector(size), .14, Euler((0, tilt, yaw)))


def cone(color, pos, bottom, top, height, sides=10, tilt=0):
    pack.add_frustum(layer(color), Vector(pos), bottom, top, height, sides, Euler((0, tilt, 0)))


def rod(color, start, end, r, tip=None, sides=8):
    delta = Vector(end) - Vector(start)
    pack.add_frustum(layer(color), Vector(start) + delta / 2, r, r if tip is None else tip,
                     delta.length, sides, delta.to_track_quat('Z', 'Y').to_euler())


def gem(color, pos, radius, height, lean=0):
    x, y, z = pos
    shoulder = (x + lean * .74, y, z + .74 * height)
    rod(color, pos, shoulder, radius * .74, radius, 6)
    rod(color, shoulder, (x + lean, y, z + height), radius, 0, 6)


def bar(color, x, y, z, s):
    box(color, (x, y, z), (4*s, .5*s, .5*s))
    for sign in (-1, 1):
        for d, h in ((1.45, 2.1), (2.03, 1.4)):
            box(color, (x+sign*d*s, y, z), (.57*s, .7*s, h*s))


def export(name):
    verts = [v.co for bm in meshes.values() for v in bm.verts]
    lo, hi = [Vector(fn(p) for p in zip(*verts)) for fn in (min, max)]
    print(name, "bounds", hi-lo)
    objects = []
    for index, (color, bm) in enumerate(meshes.items(), 1):
        assert all(e.is_manifold for e in bm.edges), color
        bmesh.ops.translate(bm, vec=(-(lo.x+hi.x)/2, -(lo.y+hi.y)/2, -lo.z), verts=bm.verts[:])
        tag = f"WH{index:02}_{color}"
        mat = pack.make_mat(tag, pack.srgb(*bytes.fromhex(color[:6])))
        obj = pack.create_mesh_object(tag, bm, mat)
        assert len(obj.data.polygons) < 15000 and not obj.data.validate()
        objects.append(obj)
    pack.export_objects_glb(objects, name + ".glb")
    meshes.clear()
    pack.clear_scene()


def mire():
    bark, leaf, glow = "704739", "70BC49", "71FFF2Neon"
    cone(bark, (2, .5, 3), 2.6, 1.8, 6, 9)
    cone(leaf, (2, .5, 6), 2, 1.7, .6, 9)
    cone("DBAC68", (2, .5, 6.29), 1.3, 1.3, .1)
    for i in range(7):
        a = i*tau/7
        rod(bark, (2+cos(a), .5+sin(a), 3.8),
            (2+4*cos(a+.35), .5+4*sin(a+.35), .33), 1.1, .32)
    rod(bark, (3, .5, 3), (5, .6, 8.7), 1, .52)
    rod(bark, (5, .6, 8.4), (7, .6, 8), .6, .3)
    for i in range(6):
        x = 4.3+.55*i
        cone(leaf, (x, .4, 8.35), .99, .52, 1.2, 6)
        rod("27896C", (x, -.2, 8.4), (x-.24, -.3, 4.1+i%3), .4, .08, 5)
    for x, y, s in [(-2, 0, 1), (-4.5, -2, .53), (1, -2.8, .36)]:
        def cap(c, z, a, b, h):
            cone(c, (x, y, z*s), a*s, b*s, h*s, 12)
        cap("FFE3AA", 4.5, 1.45, .7, 9)
        cap(glow, 8.65, 1, 4, 1.4)
        cap("146778", 9.45, 4.18, 4, .45)
        cap("11B5AE", 10.7, 4, 2.25, 2.1)
        cap("57E1BD", 12, 2.25, .9, .6)
        for i in range(8):
            a = i*tau/8
            cone(glow, (x+3.24*s*cos(a), y+3.24*s*sin(a), 10.55*s), .5*s, .32*s, .48*s, 7)
    export("Env_Mire_Props")


def canyon():
    red, gold, green = "BC5035", "FFB737Metal", "359966"
    for z, w, h, c in [( .55, 6, 1.1, red), (1.5, 5, .85, "ED9254"), (2, 4.6, .42, gold),
                       (7, 4, 9.8, red), (11.8, 4.5, .65, gold), (12.5, 4.8, .8, "ED9254")]:
        box(c, (2, 0, z), (w, w, h))
    pack.add_frustum(layer(red), Vector((2, 0, 14.35)), 3.25, .12, 3, 4, Euler((0, 0, pi/4)))
    box("773C36", (2, -2, 8), (3.6, .25, 4.4))
    bar(gold, 2, -2.16, 8.7, .7)
    for z in (5, 6.95):
        box(gold, (2, -2.1, z), (.98, .22, .98), pi/4)
    for x, y, s in [(-3.6, 0, 1), (-1.7, -2.5, .44)]:
        for d, h in [(0, 10), (-2, 7), (2, 8.5)]:
            a, r = x+d*s, (.94 if not d else .62)*s
            base = (h-3)*s if d else 0
            if d:
                rod(green, (x, y, base-s), (a, y, base+.25*s), r, r)
            cone(green, (a, y, (base+h*s)/2), r, r, h*s-base, 8)
            cone("87CA54", (a, y, h*s+.23*s), r, r*.6, .52*s, 8)
            if d <= 0:
                for k in (-1, 0, 1):
                    gem("FF5162", (a, y, h*s+.4*s), .28*s, s, k*.55*s)
    export("Env_Canyon_Props")


def volcanic():
    dark, iron, lava = "302A47", "686584Metal", "FF831CNeon"
    for x, y, h, lean in [(-3, 1, 16, -1), (-5, 0, 9, -2), (-2, -1, 7, 1), (0, 2, 11, 2)]:
        gem(dark, (x, y, 0), h*.135, h, lean)
        for i in range(3):
            z = h*(.18+.18*i)
            a = x+lean*z/h
            box(lava, (a, y-h*(.09+.009*i), z), (h*.125, .38, .35), (-1)**i*.54)
    for z, r, t, h, c in [(1, 4, 3.6, 2, dark), (2, 3.55, 3.55, .42, lava),
                           (2.65, 3.6, 3, 1, dark), (3.7, 2.8, 1.55, 1.3, iron),
                           (5, 1.55, 2.35, 1.5, iron)]:
        cone(c, (3, -1, z), r, t, h, 8)
    box(iron, (3, -1, 6.4), (7, 3.3, 1.6))
    box("B1B8C8Metal", (3, -1, 7.38), (7.2, 3.5, .44))
    rod(iron, (6, -1, 6.4), (10, -1, 7.2), 1.23, .1)
    box(lava, (3, -2.7, 6.45), (.9, .25, .9), pi/4)
    export("Env_Volcanic_Props")


def frost():
    cone("574263", (2, 1, 4), 1.25, .74, 8)
    for i in range(4):
        r = 5-i*.8
        z = 3.4+i*3
        cone("185584", (2, 1, z+2.5), r, .3, 5, 9)
        cone("EFFAFF", (2, 1, z+3.2), r*.94, 0, 5, 9)
        for k in range(9):
            a = tau*k/9
            cone("EFFAFF", (2+.79*r*cos(a), 1+.79*r*sin(a), z+.85), r*.18, r*.09, 1.1, 6)
    for x, y, h, dx, c in [(-3, 0, 14, -1.5, "43CEFFIce"), (-5, -1, 8, -2, "638BFAIce"),
                            (-2, -2, 7, 2, "89F7FFNeon"), (4, -1, 5, 2, "43CEFFIce")]:
        gem(c, (x, y, 0), h*.15, h, dx)
    export("Env_Frost_Props")


def fountain():
    stone, gold, blue = "C8D9EA", "FFC343Metal", "29DFFFNeon"
    for i in range(24):
        a = tau*i/24
        for r, z, w, h, c in [(20, .4, 5, .8, "475889"), (19, 1, 4, .65, stone),
                              (18, 1.48, 2.8, .38, gold), (17.6, 1.94, 2.7, .6, stone)]:
            box(c, (r*cos(a), r*sin(a), z), (w, .26*r, h), yaw=a)
        if i%3 == 0:
            x, y = 18*cos(a), 18*sin(a)
            cone("475889", (x, y, 2.6), 2, 1.45, 2, 8)
            cone(gold, (x, y, 3.6), 1.68, 1.68, .5, 8)
            gem(blue, (x, y, 3.8), 1.13, 3)
    cone("207ACF", (0, 0, .18), 16.6, 16.6, .05, 48)
    for r in (5, 9, 13):
        pack.add_faceted_ring(layer(blue), Vector((0, 0, .23)), r, .12, 36, 6)
    gem("66EEFFIce", (0, 0, .2), 2.3, 9.5)
    for i in range(6):
        a = i*tau/6
        rod(blue, (1.5*cos(a), 1.5*sin(a), .2), (3.6*cos(a), 3.6*sin(a), 5), .5, .91, 6)
        rod(blue, (3.6*cos(a), 3.6*sin(a), 5), (4*cos(a), 4*sin(a), 6.4), .91, 0, 6)
    export("Env_Lobby_BluePortalFountain")


def pavilion():
    wood, gold, red, stone = "814533", "FFBE3AMetal", "D62F40", "C8C4A9"
    box(stone, (0, 0, .6), (32, 17, 1.2))
    for side in (-1, 1):
        x = side*12
        for y in (-5, 5):
            for z, w, h, c in [(2.5, 5, 3, stone), (4, 4.4, .85, gold), (10, 3, 12, wood),
                               (15, 4.2, 1, gold), (16, 5, 1.3, wood)]:
                box(c, (x, y, z), (w, w, h))
            rod(wood, (x, y, 11), (side*7, y, 16), .88)
        box(wood, (0, side*5, 17), (34, 2, 2.1))
        box(gold, (0, side*5, 18.1), (35, 2.4, .6))
        for i in range(6):
            box("234663" if i%2 else "296385", (side*(1.5+i*3), 0, 26-i*1.48), (3.7, 20, 1.4), side*.46)
        box(gold, (side*17, 0, 18), (2, 21, 1.1))
        rod(wood, (0, -8, 26), (side*17, -8, 18), 1)
        for z, r, h, c in [(13, 1.3, 3, "FFD675Neon"), (11.4, 1.55, .55, gold), (14.7, 1.55, .6, gold)]:
            cone(c, (side*12, -8, z), r, r, h, 8)
        rod(wood, (side*12, -8, 15), (side*12, -8, 19), .25)
    box(gold, (0, 0, 26.7), (2, 22, 1.7))
    box(gold, (0, -8.6, 20), (13, 1, 1))
    box(red, (0, -8.6, 14.2), (10.6, .6, 11.4))
    box(red, (0, -8.6, 11.1), (7.45, .55, 7.45), pi/4)
    bar("FFF8D8", 0, -9, 14.5, 1.85)
    export("Env_Lobby_GuildPavilion")


def crown():
    gold, light, fur = "F5A121Metal", "FFDD60Metal", "FFAE47"
    for z, r, t, h, c in [(1, 9, 8, 2, "3456A5"), (4, 8, 6, 4, "77DFFFIce"),
                           (6, 7, 7, .8, light), (7, 7, 6, 1.5, "EFFAFF")]:
        cone(c, (0, 0, z), r, t, h, 12)
    bar(gold, 0, 0, 13, 6)
    for side in (-1, 1):
        box(light, (side*8.7, -2.1, 13), (1, .32, 11.6))
        gem(fur, (side*3.6, -2, 16.5), 2.3, 6.2, side*1.6)
        gem("9C453B", (side*4, -3.2, 17.8), 1, 3.2, side*.9)
    def disk(c, x, y, z, r):
        rod(c, (x, y, z), (x, y-.94, z), r, .93*r, 12)
    disk(gold, 0, 0, 15, 7.6)
    disk(fur, 0, -.89, 15, 6.6)
    disk("FFF4C4", 0, -1.74, 12.6, 4.55)
    for side in (-1, 1):
        disk("FFF4C4", side*3.7, -1.8, 14, 2.6)
        disk("332035", side*2.6, -2.68, 15.8, .93)
        disk("FFF4C4", side*2.6-.26, -3.52, 16.1, .27)
    disk("332035", 0, -2.86, 13.7, 1.1)
    disk("ED5571", 0, -2.86, 11.6, .84)
    cone(gold, (0, 0, 22), 4.7, 5.7, 3, 10)
    cone(light, (0, 0, 20.8), 5.2, 5.2, .85, 10)
    for i in range(5):
        a = tau*i/5-pi/2
        x, y = 4.45*cos(a), 4.45*sin(a)
        cone(light, (x, y, 25.2), 2.2, .24, 4.6, 5)
        gem("48EBFFNeon", (x, y, 27), .81, 1.8)
    export("Env_B15_PomeranianCrownMonument")


if __name__ == "__main__":
    pack.clear_scene()
    batches = {"4": (mire, canyon, volcanic, frost), "5": (fountain, pavilion, crown)}
    for build in batches[sys.argv[-1]]:
        build()
