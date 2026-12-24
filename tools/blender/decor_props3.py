"""
Décors Developer City, lot 3 : comptoir des départements du Market, quai de transport de
l'atrium, poubelle des parcs.

    blender -b --factory-startup --python tools/blender/decor_props3.py -- <dossier_projet>

Mêmes conventions que decor_props.py (1 m = 1 stud ; avant Roblox -Z = +Y Blender ; origine = pied
du modèle au sol). Les pièces sont ajoutées à assets/meshes/manifest.json.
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
from bkit import apply_mods, bevel, box, cylinder, join, lathe, material, new_obj, srgb  # noqa: E402

ROOT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.getcwd()
MESH_DIR = os.path.join(ROOT, "assets", "meshes")
SHOT_DIR = os.path.join(ROOT, "captures", "blender")
random.seed(23)

bpy.ops.wm.read_factory_settings(use_empty=True)

# Couleurs = celles appliquées dans Roblox (DecorMeshes.lua)
MAT = {
    "marble": material("marble", srgb(235, 238, 245), 0.25),
    "glass": material("glass", srgb(24, 26, 34), 0.05, 0.3),
    "metal": material("metal", srgb(28, 32, 44), 0.3, 1.0),
    "steel": material("steel", srgb(150, 156, 170), 0.3, 1.0),
    "neon": material("neon", srgb(0, 210, 255), 0.3, 0.0, 12.0),
}


def arc_slab(name, r_in, r_out, a0, a1, z0, z1, segs, mat):
    """Secteur d'anneau (vu de dessus) extrudé de z0 à z1, centré sur l'axe +Y Blender."""
    bm = bmesh.new()
    rings = []
    for r in (r_in, r_out):
        for z in (z0, z1):
            rings.append([bm.verts.new((math.cos(a) * r, math.sin(a) * r, z))
                          for a in (a0 + (a1 - a0) * k / segs for k in range(segs + 1))])
    ib, it, ob, ot = rings
    for k in range(segs):
        bm.faces.new((ob[k], ob[k + 1], ot[k + 1], ot[k]))      # face extérieure
        bm.faces.new((ib[k + 1], ib[k], it[k], it[k + 1]))      # face intérieure
        bm.faces.new((it[k], ot[k], ot[k + 1], it[k + 1]))      # dessus
        bm.faces.new((ib[k + 1], ob[k + 1], ob[k], ib[k]))      # dessous
    for e in (0, segs):
        q = (ib[e], ob[e], ot[e], it[e])
        bm.faces.new(q if e == segs else tuple(reversed(q)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_obj(name, bm, mat)


# ---------------------------------------------------------------- comptoir de département
def make_counter(x):
    """Comptoir d'accueil arrondi, ~9.4 de large, dessus à 3.5 ; le client est côté +Y (avant)."""
    R = 7.0  # rayon de courbure : arc ouvert vers l'arrière (-Y), bombé vers le client
    span = math.asin(4.6 / R)
    c = -math.pi / 2  # centre de l'arc vers -Y : l'arc est devant (côté +Y) après décalage
    body = arc_slab("body", R - 2.4, R, -span + math.pi / 2, span + math.pi / 2, 0.15, 3.2, 24, MAT["marble"])
    body.location = (0, -R + 1.3, 0)
    bevel(body, 0.08, 2, 30)
    plinth = arc_slab("plinth", R - 2.2, R - 0.15, -span + math.pi / 2, span + math.pi / 2, 0.0, 0.18, 24, MAT["metal"])
    plinth.location = (0, -R + 1.3, 0)
    body_ob = join([body, plinth], "counter_body")

    top = arc_slab("top", R - 2.7, R + 0.25, -span * 1.04 + math.pi / 2, span * 1.04 + math.pi / 2,
                   3.2, 3.48, 28, MAT["glass"])
    top.location = (0, -R + 1.3, 0)
    bevel(top, 0.06, 2, 30)
    top_ob = join([top], "counter_top")

    # liseré néon : fine bande sur l'avant, à 0.45 du sol, et sous le plateau
    g1 = arc_slab("g1", R + 0.01, R + 0.07, -span * 0.96 + math.pi / 2, span * 0.96 + math.pi / 2,
                  0.4, 0.52, 28, MAT["neon"])
    g2 = arc_slab("g2", R + 0.01, R + 0.07, -span * 0.96 + math.pi / 2, span * 0.96 + math.pi / 2,
                  3.06, 3.14, 28, MAT["neon"])
    for g in (g1, g2):
        g.location = (0, -R + 1.3, 0)
    glow = join([g1, g2], "counter_glow")
    for o in (body_ob, top_ob, glow):
        o.location.x += x
    return [body_ob, top_ob, glow]


# ---------------------------------------------------------------- quai de transport (atrium)
def make_hubpad(x):
    """Plateforme de téléportation Ø ~7, épaisseur 0.45 ; origine = sol au centre."""
    base = lathe("base", [(3.5, 0.0), (3.5, 0.18), (3.35, 0.32), (2.9, 0.4), (2.9, 0.42), (0.01, 0.42)],
                 48, MAT["metal"], cap_top=False)
    # 6 encoches rayonnantes en relief
    ribs = []
    for k in range(6):
        a = 2 * math.pi * k / 6
        r = box("rib", (0.22, 0.55, 0.08), (math.cos(a) * 3.0, math.sin(a) * 3.0, 0.42), MAT["steel"],
                rot=(0, 0, a - math.pi / 2), bev=0.02)
        ribs.append(r)
    base_ob = join([base] + ribs, "hubpad_base")

    rings = []
    for r_in, r_out, z in ((2.55, 2.75, 0.43), (1.55, 1.65, 0.43), (3.38, 3.5, 0.2)):
        bm = bmesh.new()
        bmesh.ops.create_circle(bm, cap_ends=False, segments=64, radius=r_out)
        outer = list(bm.verts)
        inner = [bm.verts.new((v.co.x * r_in / r_out, v.co.y * r_in / r_out, 0)) for v in outer]
        n = len(outer)
        for k in range(n):
            bm.faces.new((outer[k], outer[(k + 1) % n], inner[(k + 1) % n], inner[k]))
        ret = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
        bmesh.ops.translate(bm, vec=(0, 0, 0.04),
                            verts=[g for g in ret["geom"] if isinstance(g, bmesh.types.BMVert)])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        ring = new_obj("ring", bm, MAT["neon"])
        ring.location = (0, 0, z)
        rings.append(ring)
    # point central
    dot = cylinder("dot", 0.45, 0.05, 24, MAT["neon"], z0=0.43)
    glow = join(rings + [dot], "hubpad_glow")
    for o in (base_ob, glow):
        o.location.x += x
    return [base_ob, glow]


# ---------------------------------------------------------------- poubelle de parc
def make_bin(x):
    """Poubelle cylindrique arrondie, hauteur ~3.2 ; ouverture vers l'avant (+Y)."""
    body = lathe("bin", [(0.75, 0.0), (0.85, 0.12), (0.88, 2.6), (0.8, 2.85), (0.55, 3.1), (0.01, 3.15)],
                 32, MAT["metal"], cap_top=False)
    # ouverture frontale : bloc sombre en retrait
    slot = box("slot", (0.9, 0.2, 0.35), (0, 0.82, 2.45), MAT["glass"], bev=0.05)
    feet = [box("foot", (0.3, 0.3, 0.12), (math.cos(a) * 0.55, math.sin(a) * 0.55, 0.06), MAT["steel"], bev=0.03)
            for a in (0.8, 2.37, 3.93, 5.5)]
    body_ob = join([body, slot] + feet, "bin_body")

    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=False, segments=40, radius=0.9)
    outer = list(bm.verts)
    inner = [bm.verts.new((v.co.x * 0.96, v.co.y * 0.96, 0)) for v in outer]
    for v in outer + inner:
        v.co.z = 0
    n = len(outer)
    ring_faces = [bm.faces.new((outer[k], outer[(k + 1) % n], inner[(k + 1) % n], inner[k])) for k in range(n)]
    ret = bmesh.ops.extrude_face_region(bm, geom=ring_faces)
    bmesh.ops.translate(bm, vec=(0, 0, 0.12), verts=[g for g in ret["geom"] if isinstance(g, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    band = new_obj("band", bm, MAT["neon"])
    band.location = (0, 0, 1.9)
    glow = join([band], "bin_glow")
    for o in (body_ob, glow):
        o.location.x += x
    return [body_ob, glow]


groups = {
    "counter": make_counter(-10),
    "hubpad": make_hubpad(2),
    "bin": make_bin(9),
}
manifest = bkit.export_groups(groups, MESH_DIR)
for g, objs in groups.items():
    for o in objs:
        e = manifest[o.name]
        print("PIECE", o.name, e["size"], e["center"], e["tris"])

bkit.preview(
    {
        "decor3_ensemble": ((-1, 20, 9), (-1, 0, 1.6)),
        "decor3_comptoir": ((-10, 9, 5), (-10, 0, 2)),
    },
    SHOT_DIR,
    ground_color=(205, 208, 216),
    lights=[("POINT", (2, 2, 4), srgb(0, 210, 255), 300)],
)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(MESH_DIR, "decor_props3.blend"))
print("DONE")
