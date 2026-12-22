"""
Décors Developer City, lot 2 : bureau et fauteuil des studios, fontaine des parcs, buisson fleuri
et rocher.

    blender -b --factory-startup --python tools/blender/decor_props2.py -- <dossier_projet>

Mêmes conventions que decor_props.py (1 m = 1 stud ; avant Roblox -Z = +Y Blender) ; les pièces
sont ajoutées à assets/meshes/manifest.json.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bkit  # noqa: E402
from bkit import box, cylinder, join, lathe, material, new_obj, srgb, bevel, apply_mods  # noqa: E402

ROOT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.getcwd()
MESH_DIR = os.path.join(ROOT, "assets", "meshes")
SHOT_DIR = os.path.join(ROOT, "captures", "blender")
os.makedirs(MESH_DIR, exist_ok=True)
os.makedirs(SHOT_DIR, exist_ok=True)
random.seed(11)

bpy.ops.wm.read_factory_settings(use_empty=True)

# Couleurs = celles appliquées dans Roblox (DecorMeshes.lua)
MAT = {
    "dark": material("dark", srgb(24, 26, 34), 0.35),
    "metal": material("metal", srgb(150, 156, 170), 0.3, 1.0),
    "fabric": material("fabric", srgb(58, 62, 74), 0.8),
    "neon": material("neon", srgb(0, 210, 255), 0.3, 0.0, 12.0),
    "stone": material("stone", srgb(205, 208, 216), 0.6),
    "water": material("water", srgb(40, 140, 220), 0.05, 0.0, 0.0, 0.55),
    "leaves": material("leaves", srgb(58, 140, 78), 0.7),
    "flowers": material("flowers", srgb(255, 120, 190), 0.6),
    "rock": material("rock", srgb(120, 124, 134), 0.85),
}


# ---------------------------------------------------------------- bureau
def make_desk(x):
    """Origine = pied du bureau ; plateau 7 x 3.2, dessus à 3.6 (comme l'ancien bloc)."""
    top = box("top", (7.0, 3.2, 0.18), (0, 0, 3.51), MAT["dark"], bev=0.08)
    panel = box("panel", (6.0, 0.12, 1.9), (0, -1.25, 2.35), MAT["dark"], bev=0.03)
    # caisson à tiroirs côté droit
    drawers = [box("caisson", (1.5, 2.4, 2.9), (2.2, -0.1, 1.85), MAT["dark"], bev=0.05)]
    body = join([top, panel] + drawers, "desk_body")

    frames = []
    for sx in (-1, 1):
        # cadre trapèze en tube : 2 pieds inclinés + barre au sol + barre sous plateau
        for sy in (-1, 1):
            leg = box("leg", (0.16, 0.16, 3.5), (sx * 3.15, sy * 1.15, 1.71), MAT["metal"],
                      rot=(math.radians(sy * -6), 0, 0), bev=0.04)
            frames.append(leg)
        frames.append(box("foot", (0.2, 2.9, 0.14), (sx * 3.15, 0, 0.07), MAT["metal"], bev=0.04))
        frames.append(box("rail", (0.18, 2.6, 0.12), (sx * 3.15, 0, 3.36), MAT["metal"], bev=0.03))
    # poignées du caisson
    for z in (0.9, 1.85, 2.8):
        frames.append(box("handle", (0.8, 0.06, 0.06), (2.2, 1.12, z), MAT["metal"], bev=0.02))
    frame = join(frames, "desk_frame")

    glow = join([box("g1", (6.8, 0.06, 0.06), (0, 1.62, 3.42), MAT["neon"], bev=0),
                 box("g2", (0.06, 0.06, 2.6), (1.43, 1.13, 1.85), MAT["neon"], bev=0)], "desk_glow")
    for o in (body, frame, glow):
        o.location.x += x
    return [body, frame, glow]


# ---------------------------------------------------------------- fauteuil
def make_chair(x):
    """Origine = sol sous l'assise ; l'assise regarde -Y Blender (= +Z Roblox, vers le bureau)."""
    # assise rembourrée
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(2.3, 2.3, 0.42), verts=bm.verts)
    seat = new_obj("seat", bm, MAT["fabric"])
    seat.location = (0, 0, 1.75)
    bevel(seat, 0.18, 4, 30)
    sub = seat.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    # dossier incurvé
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=8, y_segments=6, size=1.0)
    for v in bm.verts:
        u, w = v.co.x, v.co.y  # -1..1
        v.co = Vector((u * 1.1, 0.25 * u * u, 2.5 + (w + 1) * 1.15))
    ret = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
    bmesh.ops.translate(bm, vec=(0, 0.28, 0),
                        verts=[g for g in ret["geom"] if isinstance(g, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    back = new_obj("back", bm, MAT["fabric"])
    back.location = (0, 1.05, 0)
    back.rotation_euler = (math.radians(-10), 0, 0)
    bevel(back, 0.1, 3, 30)
    # accoudoirs
    arms = []
    for sx in (-1, 1):
        arms.append(box("armpad", (0.32, 1.4, 0.16), (sx * 1.3, -0.1, 2.75), MAT["fabric"], bev=0.06))
    seat_ob = join([seat, back] + arms, "chair_seat")

    parts = []
    parts.append(cylinder("gas", 0.18, 1.15, 12, MAT["metal"], z0=0.45))
    parts.append(cylinder("hub", 0.32, 0.18, 12, MAT["metal"], z0=0.4))
    for k in range(5):
        a = 2 * math.pi * k / 5
        leg = box("star", (1.25, 0.2, 0.12), (math.cos(a) * 0.65, math.sin(a) * 0.65, 0.45), MAT["metal"],
                  rot=(0, 0, a), bev=0.04)
        parts.append(leg)
        wheel = cylinder("wheel", 0.15, 0.14, 10, MAT["metal"])
        wheel.rotation_euler = (math.radians(90), 0, a)
        wheel.location = (math.cos(a) * 1.2, math.sin(a) * 1.2, 0.15)
        parts.append(wheel)
    for sx in (-1, 1):
        parts.append(box("armpost", (0.14, 0.14, 0.85), (sx * 1.3, -0.1, 2.27), MAT["metal"], bev=0.03))
        parts.append(box("armbar", (0.14, 1.0, 0.1), (sx * 1.3 - sx * 0.1, 0.1, 1.85), MAT["metal"], bev=0.03))
    base = join(parts, "chair_base")
    for o in (seat_ob, base):
        o.location.x += x
    return [seat_ob, base]


# ---------------------------------------------------------------- fontaine
def make_fountain(x):
    """Origine = sol au centre ; bassin Ø 16 (comme l'ancien rebord), coupe centrale sous l'holo (y 5)."""
    basin = lathe("basin", [(7.25, 0.5), (7.6, 0.5), (7.75, 0.0), (8.0, 0.0), (8.15, 0.15), (8.15, 1.1),
                            (8.0, 1.3), (7.4, 1.3), (7.25, 1.15), (7.25, 0.5)], 48, MAT["stone"], cap_top=False,
                  cap_bottom=False)
    floor = cylinder("floor", 7.3, 0.5, 48, MAT["stone"])
    column = lathe("column", [(1.4, 0.5), (1.4, 0.8), (0.75, 1.1), (0.5, 1.8), (0.55, 2.4), (0.9, 2.65),
                              (2.3, 2.95), (2.3, 3.15), (2.05, 3.15), (2.0, 2.95), (0.01, 2.85)], 32, MAT["stone"],
                   cap_bottom=True, cap_top=False)
    stone = join([basin, floor, column], "fountain_stone")

    water_main = lathe("w1", [(7.26, 0.98), (1.35, 0.98)], 48, MAT["water"], cap_top=False, cap_bottom=False)
    bowl_water = cylinder("w2", 1.98, 0.05, 24, MAT["water"], z0=3.0)
    water = join([water_main, bowl_water], "fountain_water")

    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=64, radius1=7.7, radius2=7.7, depth=0.08)
    inner = bmesh.new()
    glow = new_obj("fountain_glow", bm, MAT["neon"])
    inner.free()
    # anneau : on retire le disque central avec un booléen simple (cylindre plus petit)
    cutter = cylinder("cut", 7.45, 1.0, 64, MAT["neon"], z0=-0.5)
    mod = glow.modifiers.new("Bool", "BOOLEAN")
    mod.object = cutter
    mod.operation = "DIFFERENCE"
    glow.location = (0, 0, 1.34)
    cutter.location = (0, 0, 1.34)
    apply_mods(glow)
    bpy.data.objects.remove(cutter)
    for o in (stone, water, glow):
        o.location.x += x
    return [stone, water, glow]


# ---------------------------------------------------------------- buisson fleuri
def make_bush(x):
    blobs, pts = [], []
    for (cx, cy, cz), r in (((0, 0, 1.1), 1.35), ((0.9, 0.3, 0.95), 1.0), ((-0.85, -0.2, 0.9), 1.05),
                            ((0.1, 0.8, 1.0), 0.9), ((0.0, -0.1, 1.85), 0.85)):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
        for v in bm.verts:
            v.co += v.co.normalized() * random.uniform(-0.08, 0.08) * r
            v.co.z *= 0.85
            pts.append(Vector((cx, cy, cz)) + v.co)
        ob = new_obj("b", bm, MAT["leaves"])
        ob.location = (cx, cy, cz)
        blobs.append(ob)
    leaves = join(blobs, "bush_leaves")
    # fleurs sur la moitié haute, en surface
    flowers = []
    top = [p for p in pts if p.z > 1.2]
    for p in random.sample(top, 16):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.17)
        f = new_obj("f", bm, MAT["flowers"], smooth=False)
        f.location = p * 1.03
        flowers.append(f)
    fl = join(flowers, "bush_flowers")
    for o in (leaves, fl):
        o.location.x += x
    return [leaves, fl]


# ---------------------------------------------------------------- rocher
def make_rock(x):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
    for v in bm.verts:
        n = v.co.normalized()
        v.co += n * random.uniform(-0.12, 0.12)
        v.co.x *= 1.6
        v.co.y *= 1.1
        v.co.z = max(v.co.z, -0.3) * 0.75 + 0.22
    ob = new_obj("rock", bm, MAT["rock"], smooth=False)
    dec = ob.modifiers.new("Dec", "DECIMATE")
    dec.ratio = 0.35
    apply_mods(ob)
    for p in ob.data.polygons:
        p.use_smooth = False
    ob.location.x += x
    return [ob]


groups = {
    "desk": make_desk(-24),
    "chair": make_chair(-17),
    "fountain": make_fountain(-3),
    "bush": make_bush(9),
    "rock": make_rock(13),
}

manifest = bkit.export_groups(groups, MESH_DIR)
for g, objs in groups.items():
    for o in objs:
        e = manifest[o.name]
        print("PIECE", o.name, e["size"], e["center"], e["tris"])

# chaise placée devant le bureau pour l'aperçu
for o in groups["chair"]:
    o.location += Vector((-7, 2.9, 0))
bkit.preview(
    {
        "decor2_ensemble": ((-4, 46, 18), (-4, 0, 1.5)),
        "decor2_poste": ((-18, 13, 7), (-24, 0, 3)),
    },
    SHOT_DIR,
    lights=[("POINT", (-3, 4, 6), srgb(0, 210, 255), 400)],
)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(MESH_DIR, "decor_props2.blend"))
print("DONE")
