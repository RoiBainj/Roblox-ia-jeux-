"""
Décors de Developer City (arbres, lampadaire, banc) modélisés pour Roblox.

Lancer (sans ouvrir l'interface) :
    blender -b --factory-startup --python tools/blender/decor_props.py -- <dossier_projet>

Produit :
    assets/meshes/<piece>.fbx        un fichier par pièce (une couleur / un matériau Roblox chacune)
    assets/meshes/manifest.json      taille et centre de chaque pièce, en studs, repère Roblox
    captures/blender/decor_*.png     aperçus

Unités : 1 mètre Blender = 1 stud. Repère Blender Z-haut ; le manifeste est déjà converti en
repère Roblox (Y-haut, avant = -Z), origine = pied du modèle au sol.
"""

import bpy
import bmesh
import json
import math
import os
import random
import sys
from mathutils import Vector, Matrix

ROOT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.getcwd()
MESH_DIR = os.path.join(ROOT, "assets", "meshes")
SHOT_DIR = os.path.join(ROOT, "captures", "blender")
os.makedirs(MESH_DIR, exist_ok=True)
os.makedirs(SHOT_DIR, exist_ok=True)

random.seed(7)

# ---------------------------------------------------------------- scène vide
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ---------------------------------------------------------------- matériaux d'aperçu
def material(name, color, rough=0.5, metal=0.0, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit > 0:
        bsdf.inputs["Emission Color"].default_value = (*color, 1)
        bsdf.inputs["Emission Strength"].default_value = emit
    return m


def srgb(r, g, b):
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (lin(r), lin(g), lin(b))


# Couleurs = celles appliquées dans Roblox (DecorMeshes.lua)
COL = {
    "trunk": srgb(95, 70, 55),
    "leaves": srgb(72, 170, 98),
    "pine": srgb(46, 128, 86),
    "metal": srgb(58, 62, 74),
    "metal_light": srgb(150, 156, 170),
    "wood": srgb(168, 112, 72),
    "cyan": srgb(0, 210, 255),
}
MAT = {
    "trunk": material("trunk", COL["trunk"], 0.85),
    "leaves": material("leaves", COL["leaves"], 0.7),
    "pine": material("pine", COL["pine"], 0.7),
    "metal": material("metal", COL["metal"], 0.35, 1.0),
    "metal_light": material("metal_light", COL["metal_light"], 0.3, 1.0),
    "wood": material("wood", COL["wood"], 0.6),
    "neon": material("neon", COL["cyan"], 0.3, 0.0, 12.0),
}

# ---------------------------------------------------------------- outils
def new_obj(name, bm, mat, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = smooth
    return ob


def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    for mod in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def bevel(ob, width=0.06, segments=2):
    m = ob.modifiers.new("Bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(35)
    m.harden_normals = True
    return m


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        apply_mods(o)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob


def box(name, size, loc, mat, rot=(0, 0, 0), bev=0.06):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    ob = new_obj(name, bm, mat)
    ob.location = loc
    ob.rotation_euler = rot
    if bev:
        bevel(ob, bev)
    return ob


def tapered_cylinder(name, r0, r1, h, segs, mat, z0=0.0, rings=1):
    """Cylindre conique de z0 à z0+h, avec `rings` anneaux intermédiaires."""
    bm = bmesh.new()
    layers = []
    for i in range(rings + 1):
        t = i / rings
        r = r0 + (r1 - r0) * t
        layers.append([bm.verts.new((math.cos(a) * r, math.sin(a) * r, z0 + h * t))
                       for a in (2 * math.pi * k / segs for k in range(segs))])
    for a, b in zip(layers, layers[1:]):
        for k in range(segs):
            bm.faces.new((a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]))
    bm.faces.new(list(reversed(layers[0])))
    bm.faces.new(layers[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_obj(name, bm, mat), bm


# ---------------------------------------------------------------- arbre feuillu
def make_tree(prefix, x):
    # tronc : évasé au pied, légère courbure, 10 côtés
    bm = bmesh.new()
    segs, rings, H = 10, 6, 8.5
    layers = []
    for i in range(rings + 1):
        t = i / rings
        r = 0.55 * (1 - 0.45 * t) + 0.45 * (1 - t) ** 4  # pied évasé
        off = Vector((0.35 * math.sin(t * 2.2), 0.15 * t * t, 0))
        layers.append([bm.verts.new(Vector((math.cos(a) * r, math.sin(a) * r, H * t)) + off)
                       for a in (2 * math.pi * k / segs for k in range(segs))])
    for a, b in zip(layers, layers[1:]):
        for k in range(segs):
            bm.faces.new((a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]))
    bm.faces.new(list(reversed(layers[0])))
    bm.faces.new(layers[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    trunk = new_obj(prefix + "_trunk", bm, MAT["trunk"])

    # deux branches courtes vers la couronne
    branches = []
    for ang, z in ((0.6, 5.2), (3.4, 6.0)):
        b, _ = tapered_cylinder("br", 0.22, 0.1, 2.6, 6, MAT["trunk"])
        b.location = (0.3, 0, z)
        b.rotation_euler = (0, math.radians(50), ang)
        branches.append(b)
    trunk = join([trunk] + branches, prefix + "_trunk")

    # couronne : grappe d'icosphères déformées, facettes plates (style low-poly net)
    blobs = []
    spots = [((0, 0, 10.0), 4.2), ((2.2, 0.8, 11.6), 2.9), ((-2.0, -0.6, 11.0), 3.0),
             ((0.4, -2.0, 11.9), 2.6), ((-0.4, 1.8, 12.8), 2.5), ((0.3, 0.1, 13.6), 2.3)]
    for (cx, cy, cz), r in spots:
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=3, radius=r)
        for v in bm.verts:
            n = v.co.normalized()
            v.co += n * random.uniform(-0.07, 0.07) * r
            v.co.z *= 0.88
        ob = new_obj("blob", bm, MAT["leaves"], smooth=True)
        ob.location = (cx, cy, cz)
        blobs.append(ob)
    canopy = join(blobs, prefix + "_canopy")
    for o in (trunk, canopy):
        o.location.x += x
    return [trunk, canopy]


# ---------------------------------------------------------------- conifère
def make_pine(prefix, x):
    trunk, _ = tapered_cylinder(prefix + "_trunk", 0.45, 0.2, 5.0, 8, MAT["trunk"], rings=2)
    tiers = []
    for i, (z, r, h) in enumerate(((2.6, 3.6, 4.6), (5.2, 2.8, 4.0), (7.6, 2.0, 3.6), (9.8, 1.2, 3.0))):
        bm = bmesh.new()
        ring = []
        segs = 9
        for k in range(segs):
            a = 2 * math.pi * k / segs + i * 0.35
            rr = r * random.uniform(0.9, 1.08)
            ring.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, z + random.uniform(-0.15, 0.15))))
        # retroussé : bord légèrement relevé vers l'intérieur
        inner = [bm.verts.new((v.co.x * 0.55, v.co.y * 0.55, z - 0.35)) for v in ring]
        tip = bm.verts.new((0, 0, z + h))
        for k in range(segs):
            bm.faces.new((ring[k], ring[(k + 1) % segs], tip))
            bm.faces.new((inner[(k + 1) % segs], ring[(k + 1) % segs], ring[k], inner[k]))
        bm.faces.new(list(reversed(inner)))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        tiers.append(new_obj("tier", bm, MAT["pine"], smooth=False))
    canopy = join(tiers, prefix + "_canopy")
    for o in (trunk, canopy):
        o.location.x += x
    return [trunk, canopy]


# ---------------------------------------------------------------- lampadaire
def make_lamp(x):
    # socle octogonal + fût conique + col
    plinth, _ = tapered_cylinder("plinth", 0.9, 0.7, 0.8, 8, MAT["metal"])
    bevel(plinth, 0.08)
    pole, _ = tapered_cylinder("pole", 0.38, 0.22, 14.6, 16, MAT["metal"], z0=0.8, rings=2)
    collar, _ = tapered_cylinder("collar", 0.5, 0.5, 0.35, 16, MAT["metal"], z0=4.55)
    bevel(collar, 0.06)

    # bras courbe : arc tubulaire du haut du fût vers l'avant (+Y Blender = avant Roblox)
    curve = bpy.data.curves.new("arm", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = 0.17
    curve.bevel_resolution = 3
    curve.resolution_u = 16
    sp = curve.splines.new("BEZIER")
    sp.bezier_points.add(1)
    p0, p1 = sp.bezier_points
    p0.co = (0, 0, 15.1)
    p0.handle_left = (0, 0, 14.0)
    p0.handle_right = (0, 0, 16.4)
    p1.co = (0, 4.3, 15.6)
    p1.handle_left = (0, 2.4, 16.5)
    p1.handle_right = (0, 5.0, 15.3)
    arm_ob = bpy.data.objects.new("arm", curve)
    scene.collection.objects.link(arm_ob)
    bpy.context.view_layer.objects.active = arm_ob
    bpy.ops.object.select_all(action="DESELECT")
    arm_ob.select_set(True)
    bpy.ops.object.convert(target="MESH")
    arm = bpy.context.view_layer.objects.active
    arm.data.materials.clear()
    arm.data.materials.append(MAT["metal"])

    # tête : coque profilée (sphère aplatie et allongée)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=10, radius=1.0)
    for v in bm.verts:
        v.co.x *= 0.85
        v.co.y *= 1.55
        v.co.z *= 0.42 if v.co.z > 0 else 0.12
    head = new_obj("head", bm, MAT["metal"])
    head.location = (0, 4.6, 15.45)
    body = join([plinth, pole, collar, arm, head], "lamp_body")

    # néons : diffuseur sous la tête + anneau sur le fût
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=6, radius=1.0)
    for v in bm.verts:
        v.co.x *= 0.62
        v.co.y *= 1.2
        v.co.z *= 0.08
    lens = new_obj("lens", bm, MAT["neon"])
    lens.location = (0, 4.6, 15.3)
    ring = bpy.data.objects.new("ring", bpy.data.meshes.new("ring"))
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.47, radius2=0.47, depth=0.12)
    bm.to_mesh(ring.data)
    bm.free()
    scene.collection.objects.link(ring)
    ring.data.materials.append(MAT["neon"])
    ring.location = (0, 0, 4.72 + 0.4)
    ring2 = ring.copy()
    ring2.data = ring.data.copy()
    scene.collection.objects.link(ring2)
    ring2.location = (0, 0, 4.72 - 0.05)
    glow = join([lens, ring, ring2], "lamp_glow")
    for o in (body, glow):
        o.location.x += x
    return [body, glow]


# ---------------------------------------------------------------- banc
def make_bench(x):
    W = 6.0
    slats = []
    # assise : 5 lattes (avant = +Y Blender)
    for i in range(5):
        y = 0.8 - i * 0.4
        slats.append(box("s", (W, 0.34, 0.14), (0, y, 1.85), MAT["wood"], bev=0.05))
    # dossier : 3 lattes inclinées vers l'arrière (-Y Blender = +Z Roblox)
    for i in range(3):
        z = 2.45 + i * 0.42
        y = -1.05 - (z - 2.2) * 0.25
        slats.append(box("b", (W, 0.12, 0.32), (0, y, z), MAT["wood"], rot=(math.radians(-14), 0, 0), bev=0.04))
    wood = join(slats, "bench_slats")

    # flancs en fonte : profil (pied avant, accoudoir, pied arrière, montant de dossier) extrudé
    frames = []
    prof = [(1.0, 0.0), (0.75, 0.0), (0.55, 1.72), (-0.95, 1.72), (-1.05, 0.0), (-1.3, 0.0),
            (-1.15, 1.72), (-1.55, 3.5), (-1.35, 3.55), (-0.95, 1.95), (0.65, 1.95), (0.85, 2.55),
            (1.05, 2.55), (0.8, 1.72)]
    for side in (-1, 1):
        bm = bmesh.new()
        vs = [bm.verts.new((0, py, pz)) for py, pz in prof]
        f = bm.faces.new(vs)
        ext = bmesh.ops.extrude_face_region(bm, geom=[f])
        nv = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, vec=(0.22, 0, 0), verts=nv)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        ob = new_obj("frame", bm, MAT["metal"], smooth=False)
        ob.location = (side * (W / 2 - 0.45) - 0.11, 0, 0)
        bevel(ob, 0.05)
        frames.append(ob)
    # traverse sous l'assise
    frames.append(box("bar", (W - 0.8, 0.14, 0.14), (0, -0.3, 1.45), MAT["metal"], bev=0.03))
    frame = join(frames, "bench_frame")

    glow_ob = box("bench_glow", (W - 1.2, 0.1, 0.1), (0, 0.95, 1.62), MAT["neon"], bev=0.02)
    apply_mods(glow_ob)
    for o in (wood, frame, glow_ob):
        o.location.x += x
    return [wood, frame, glow_ob]


# ---------------------------------------------------------------- construction
groups = {
    "tree": make_tree("tree", -14),
    "pine": make_pine("pine", -5),
    "lamp": make_lamp(4),
    "bench": make_bench(12),
}

# ---------------------------------------------------------------- export + manifeste
manifest = {}
for group, objs in groups.items():
    gx = None
    for ob in objs:
        apply_mods(ob)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        if gx is None:
            gx = ob.location.x
        # boîte englobante en coordonnées du groupe (origine = pied du modèle)
        pts = [ob.matrix_world @ v.co - Vector((gx, 0, 0)) for v in ob.data.vertices]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        size, ctr = hi - lo, (hi + lo) / 2
        tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        # Blender (x, y, z) -> Roblox (x, z, -y)
        manifest[ob.name] = {
            "group": group,
            "size": [round(size.x, 3), round(size.z, 3), round(size.y, 3)],
            "center": [round(ctr.x, 3), round(ctr.z, 3), round(-ctr.y, 3)],
            "tris": tris,
        }
        # export centré sur l'origine du monde (Roblox recentre de toute façon)
        saved = ob.location.copy()
        ob.location = (saved.x - gx, saved.y, saved.z)
        bpy.ops.export_scene.fbx(
            filepath=os.path.join(MESH_DIR, ob.name + ".fbx"),
            use_selection=True,
            object_types={"MESH"},
            axis_forward="-Z",
            axis_up="Y",
            apply_scale_options="FBX_SCALE_UNITS",
            mesh_smooth_type="OFF",
            use_mesh_modifiers=True,
            bake_space_transform=True,
        )
        ob.location = saved

with open(os.path.join(MESH_DIR, "manifest.json"), "w", encoding="utf-8") as f:
    json.dump(manifest, f, indent=2, ensure_ascii=False)
print("MANIFEST", json.dumps(manifest))

# ---------------------------------------------------------------- aperçu (coucher de soleil néon)
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs["Color"].default_value = (*srgb(60, 70, 110), 1)
bg.inputs["Strength"].default_value = 0.6

sun_d = bpy.data.lights.new("sun", "SUN")
sun_d.energy = 3.0
sun_d.color = srgb(255, 190, 140)
sun = bpy.data.objects.new("sun", sun_d)
sun.rotation_euler = (math.radians(58), 0, math.radians(150))
scene.collection.objects.link(sun)

lamp_d = bpy.data.lights.new("lamp", "SPOT")
lamp_d.energy = 900
lamp_d.color = COL["cyan"]
lamp_d.spot_size = math.radians(110)
lamp_l = bpy.data.objects.new("lamp", lamp_d)
lamp_l.location = (4, 4.6, 15.0)
scene.collection.objects.link(lamp_l)

bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=40)
ground = new_obj("ground", bm, material("ground", srgb(70, 150, 85), 0.9))

cam_d = bpy.data.cameras.new("cam")
cam_d.lens = 40
cam = bpy.data.objects.new("cam", cam_d)
scene.collection.objects.link(cam)
scene.camera = cam


def aim(loc, target):
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


engines = [i.identifier for i in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "CYCLES"):
    if eng in engines:
        try:
            scene.render.engine = eng
            break
        except TypeError:
            pass
if scene.render.engine == "CYCLES":
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
scene.view_settings.view_transform = "AgX" if "AgX" in [
    i.identifier for i in bpy.types.ColorManagedViewSettings.bl_rna.properties["view_transform"].enum_items
] else scene.view_settings.view_transform
scene.render.resolution_x = 1600
scene.render.resolution_y = 800
scene.render.image_settings.file_format = "PNG"

shots = {
    "decor_ensemble": ((2, 42, 12), (-1, 0, 7.5)),
}
for name, (loc, tgt) in shots.items():
    aim(loc, tgt)
    scene.render.filepath = os.path.join(SHOT_DIR, name + ".png")
    bpy.ops.render.render(write_still=True)
print("ENGINE", scene.render.engine)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(MESH_DIR, "decor_props.blend"))
print("DONE")
