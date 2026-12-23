"""
Compagnons des 5 modèles IA (Pixie, Nova, Atlas, Orion, Zénith), d'après assets/icones_ia/modeles.webp.

    blender -b --factory-startup --python tools/blender/ai_pets.py -- <dossier_projet> [dossier_apercu]

Produit :
    assets/pets/<ia>.fbx                                   un fichier par IA, une pièce par couleur
    src/ReplicatedStorage/AI_CORE_Shared/AIPetParts.lua    taille, centre, couleur, groupe animé
    <dossier_apercu>/pets_*.png et PetMeshes.lua           aperçus et maillages pour une place de test

Construit face à -Y (Blender), puis tourné : dans Roblox l'avant est -Z, l'origine le dessous des pieds.
Contour : coque gonflée aux faces retournées (Roblox ne dessine pas l'arrière des faces).
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
ROOT = args[0]
SHOTS = args[1] if len(args) > 1 else None
OUT = os.path.join(ROOT, "assets", "pets")
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

INK = (10, 14, 48)
LINE = 0.05
HEAD_Z = 1.62


class Prim:
    def __init__(self, verts, faces, smooth=True, closed=True):
        self.v = [Vector(p) for p in verts]
        self.f = [tuple(f) for f in faces]
        self.smooth = smooth
        if closed:
            vol = 0
            for f in self.f:
                for i in range(1, len(f) - 1):
                    vol += self.v[f[0]].dot(self.v[f[i]].cross(self.v[f[i + 1]]))
            if vol < 0:
                self.flip()

    def flip(self):
        self.f = [tuple(reversed(f)) for f in self.f]
        return self

    def move(self, m):
        self.v = [m @ p for p in self.v]
        return self

    def normals(self):
        n = [Vector((0, 0, 0)) for _ in self.v]
        for f in self.f:
            a = Vector((0, 0, 0))
            for i in range(1, len(f) - 1):
                a += (self.v[f[i]] - self.v[f[0]]).cross(self.v[f[i + 1]] - self.v[f[0]])
            for i in f:
                n[i] += a
        return [x.normalized() if x.length > 1e-9 else Vector((0, 0, 1)) for x in n]


# ---------------------------------------------------------------- formes
def cube_dirs(seg):
    index, dirs, faces = {}, [], []

    def vert(p):
        k = tuple(round(c, 5) for c in p)
        if k not in index:
            index[k] = len(dirs)
            dirs.append(Vector(p).normalized())
        return index[k]

    for axis in range(3):
        for side in (-1, 1):
            for i in range(seg):
                for j in range(seg):
                    quad = []
                    for di, dj in ((0, 0), (1, 0), (1, 1), (0, 1)):
                        u = math.tan((2 * (i + di) / seg - 1) * math.pi / 4)
                        w = math.tan((2 * (j + dj) / seg - 1) * math.pi / 4)
                        p = [0, 0, 0]
                        p[axis], p[(axis + 1) % 3], p[(axis + 2) % 3] = side, side * u, w
                        quad.append(vert(p))
                    faces.append(quad)
    return dirs, faces


def ell(center, radii, n=2.0, seg=8, rot=None):
    dirs, faces = cube_dirs(seg)
    pts = []
    for d in dirs:
        r = sum(abs(d[i] / radii[i]) ** n for i in range(3)) ** (-1 / n)
        pts.append(d * r)
    p = Prim(pts, faces)
    if rot:
        p.move(rot)
    return p.move(Matrix.Translation(center))


def shell(prim, center, k, keep):
    """Morceau d'une forme, légèrement plus grand (calotte, reflet, casque)."""
    c = Vector(center)
    faces = [f for f in prim.f if keep(sum((prim.v[i] for i in f), Vector()) / len(f) - c)]
    used = sorted({i for f in faces for i in f})
    new = {i: j for j, i in enumerate(used)}
    return Prim([c + (prim.v[i] - c) * k for i in used], [tuple(new[i] for i in f) for f in faces], True, False)


def tube(path, radius, closed=False, seg=8, flat=1.0, up=Vector((0, 0, 1))):
    path = [Vector(p) for p in path]
    n, verts, faces = len(path), [], []
    for i, p in enumerate(path):
        a = path[(i - 1) % n] if closed or i > 0 else p
        b = path[(i + 1) % n] if closed or i < n - 1 else p
        t = (b - a).normalized()
        side = t.cross(up)
        side = side.normalized() if side.length > 1e-3 else Vector((1, 0, 0))
        nor = side.cross(t).normalized()
        r = radius(i / max(n - 1, 1)) if callable(radius) else radius
        for s in range(seg):
            q = 2 * math.pi * s / seg
            verts.append(p + side * math.cos(q) * r + nor * math.sin(q) * r * flat)
    for i in range(n if closed else n - 1):
        for s in range(seg):
            j, z = (i + 1) % n, (s + 1) % seg
            faces.append((i * seg + s, i * seg + z, j * seg + z, j * seg + s))
    if not closed:
        faces.append(tuple(range(seg)))
        faces.append(tuple(reversed(range((n - 1) * seg, n * seg))))
    return Prim(verts, faces)


def star(center, r, depth=0.16, tilt=0.0, inner=0.52):
    c, verts, faces = Vector(center), [], []
    for i in range(10):
        a = math.pi / 2 + i * math.pi / 5 + tilt
        k = r if i % 2 == 0 else r * inner
        verts += [c + Vector((math.cos(a) * k, -depth * 0.35, math.sin(a) * k)),
                  c + Vector((math.cos(a) * k, depth * 0.35, math.sin(a) * k))]
    verts += [c + Vector((0, -depth, 0)), c + Vector((0, depth, 0))]
    for i in range(10):
        j = (i + 1) % 10
        faces += [(2 * i, 2 * j, 20), (2 * j + 1, 2 * i + 1, 21), (2 * i, 2 * i + 1, 2 * j + 1, 2 * j)]
    return Prim(verts, faces, smooth=False)


def spike(base, tip, w, d):
    """Pointe à 4 faces (couronne)."""
    b, t = Vector(base), Vector(tip)
    axis = (t - b).normalized()
    out = Vector((b.x, b.y, 0))
    out = out.normalized() if out.length > 1e-3 else Vector((0, -1, 0))
    side = axis.cross(out).normalized()
    v = [b + side * w, b + out * d, b - side * w, b - out * d, t]
    return Prim(v, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)], smooth=False)


def octa(c, x, y, z):
    c = Vector(c)
    v = [c + Vector(p) for p in ((x, 0, 0), (0, -y, 0), (-x, 0, 0), (0, y, 0), (0, 0, z), (0, 0, -z))]
    return Prim(v, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)],
                smooth=False)


def drop(base, tip, r, bend=(0, 0, 0), seg=6, soft=True):
    """Goutte pointue (flamme, plume)."""
    b, t, k = Vector(base), Vector(tip), Vector(bend)
    path = [b.lerp(t, u / 9) + k * math.sin(math.pi * u / 9) for u in range(10)]
    return tube(path, lambda u: max(r * (math.sin(math.pi * min(1, (u * 0.86 + 0.1))) ** 0.8 if soft else
                                         min(1, 0.45 + u * 2.2) * (1 - u) ** 0.85 * 1.15), 0.012), seg=seg, flat=0.55, up=Vector((0, 1, 0)))


# ---------------------------------------------------------------- tête
class Head:
    def __init__(self, a=1.15, b=0.95, c=0.92, n=2.6):
        self.r, self.n, self.z = (a, b, c), n, HEAD_Z

    def mesh(self):
        return ell((0, 0, self.z), self.r, self.n, 10)

    def at(self, x, z, off=0.0):
        a, b, c = self.r
        k = 1 - abs(x / a) ** self.n - abs(z / c) ** self.n
        return Vector((x, -b * max(k, 0) ** (1 / self.n) - off, z + self.z))

    def patch(self, outline, off, rings=5):
        m = len(outline)
        cx, cz = sum(p[0] for p in outline) / m, sum(p[1] for p in outline) / m
        v, f = [self.at(cx, cz, off)], []
        for k in range(1, rings + 1):
            for x, z in outline:
                v.append(self.at(cx + (x - cx) * k / rings, cz + (z - cz) * k / rings, off))
        for i in range(m):
            j = (i + 1) % m
            f.append((0, 1 + i, 1 + j))
            for k in range(rings - 1):
                p, q = 1 + k * m, 1 + (k + 1) * m
                f.append((p + i, q + i, q + j, p + j))
        prim = Prim(v, f, True, False)
        if prim.normals()[0].y > 0:
            prim.flip()
        return prim


def screen_outline(w=0.86, h=0.5, z=-0.1, dip=0.0, m=40):
    pts = []
    for i in range(m):
        a = 2 * math.pi * i / m
        c, s = math.cos(a), math.sin(a)
        r = (abs(c) ** 3.4 + abs(s) ** 3.4) ** (-1 / 3.4)
        x, y = w * c * r, h * s * r
        if s > 0:
            y -= dip * math.exp(-((x / 0.24) ** 2))
        pts.append((x, y + z))
    return pts


def eyes(head, kind):
    out = []
    for side in (-1, 1):
        cx, cz = side * 0.37, -0.1
        if kind == "oval":
            o = [(cx + 0.13 * math.cos(a), cz + 0.23 * math.sin(a)) for a in
                 (2 * math.pi * i / 20 for i in range(20))]
            out.append(head.patch(o, 0.045, 3))
        elif kind == "happy":
            path = [head.at(cx + 0.2 * math.cos(a), cz - 0.1 + 0.24 * math.sin(a), 0.03) for a in
                    (math.pi * i / 12 for i in range(13))]
            out.append(tube(path, 0.06, up=Vector((0, 1, 0))))
        else:
            o = []
            for i in range(28):
                a = 2 * math.pi * i / 28
                x, z = 0.27 * math.cos(a), 0.24 * math.sin(a)
                o.append((cx + side * x, cz + min(z, 0.03 + 0.55 * x)))
            out.append(head.patch(o, 0.045, 3))
    return out


def base(eye, dip=0.0, head=None):
    """Tête, visage, oreilles, corps et pieds communs à toute la famille."""
    h = head or Head()
    outline = screen_outline(dip=dip)
    rim = tube([h.at(x, z, 0.0) for x, z in outline], 0.085, closed=True, seg=6, up=Vector((0, 1, 0)))
    body = ell((0, 0.02, 0.62), (0.74, 0.58, 0.55), 2.3, 6)
    feet, caps = [], []
    for s in (-1, 1):
        c = (s * 0.52, -0.4, 0.39)
        foot = ell(c, (0.43, 0.46, 0.39), 2.3, 6)
        feet.append(foot)
        caps.append(ell((s * 0.5, -0.53, 0.54), (0.29, 0.31, 0.25), 2, 6))
    ears = [ell((s * 1.2, 0.02, HEAD_Z - 0.05), (0.19, 0.42, 0.46), 3, 5) for s in (-1, 1)]
    hubs = [ell((s * 1.36, 0.02, HEAD_Z - 0.05), (0.09, 0.22, 0.25), 2.4, 4) for s in (-1, 1)]
    return h, {
        "main": [h.mesh(), rim, body, *feet, *hubs],
        "light": [*ears, *caps],
        "dark": [h.patch(outline, 0.02)],
        "glow": eyes(h, eye),
    }


# ---------------------------------------------------------------- les 5 IA
PETS = {}


def pet(name, colors, parts, anim=None):
    PETS[name] = {"colors": colors, "parts": parts, "anim": anim or {}}


# Pixie
_, p = base("oval")
p["main"] += [tube([(0, 0, 2.48), (0.05, 0, 2.95)], 0.07), ell((0.08, 0, 3.12), (0.27,) * 3, 2, 8),
              ell((0, 0, 2.52), (0.25, 0.25, 0.1), 2.4, 5)]
pet("pixie", {"main": (0, 200, 238), "light": (226, 240, 255), "dark": (8, 10, 24), "glow": (90, 245, 255)}, p)

# Nova
_, p = base("happy", dip=0.06)
p["metal"] = [tube([(0, 0, 2.45), (0, 0, 3.0)], 0.075), ell((0, 0, 2.53), (0.2, 0.2, 0.11), 2.4, 5)]
p["gold"] = [star((0, 0, 3.3), 0.46)]
for a in (20, 160, -28, 208, 62, 118):
    q = math.radians(a)
    d = Vector((math.cos(q), 0, math.sin(q)))
    c = Vector((0, 0, 3.28)) + d * 0.66
    p["gold"].append(ell(c, (0.15, 0.07, 0.07), 2, 5, Matrix.Rotation(-q, 4, "Y")))
anim = {}
for s, tag in ((-1, "L"), (1, "R")):
    b = Vector((s * 0.98, 0.1, 0.62))
    p["flame" + tag] = [ell(b + Vector((s * 0.14, 0, 0.12)), (0.34, 0.2, 0.32), 2, 5),
                        drop(b, b + Vector((s * 0.72, 0, 1.3)), 0.36, (s * 0.24, 0, -0.16), 7, False),
                        drop(b, b + Vector((s * 0.98, 0, 0.72)), 0.3, (s * 0.14, 0, -0.2), 7, False),
                        drop(b, b + Vector((s * 0.26, 0, 1.12)), 0.28, (s * 0.16, 0, 0), 7, False)]
    p["ember" + tag] = [ell(b + Vector((s * 0.16, -0.12, 0.1)), (0.2, 0.14, 0.2), 2, 5),
                         drop(b + Vector((s * 0.12, -0.15, 0.06)), b + Vector((s * 0.5, -0.12, 0.82)), 0.2,
                              (s * 0.15, 0, -0.08), 7, False)]
    anim["flame" + tag] = anim["ember" + tag] = ("flame" + tag, b)
pet("nova", {"main": (255, 142, 16), "light": (240, 240, 255), "dark": (14, 8, 12), "glow": (255, 206, 60),
             "metal": (92, 88, 100), "gold": (255, 200, 40), "flameL": (255, 120, 10), "flameR": (255, 120, 10),
             "emberL": (255, 220, 70), "emberR": (255, 220, 70)}, p, anim)

# Atlas
h, p = base("angry", dip=0.1, head=Head(1.2, 0.98, 0.94, 2.7))
p["main"] += [ell((0, 0.02, HEAD_Z + 0.46), (0.4, 0.8, 0.54), 3, 7)]
for s in (-1, 1):
    p["main"] += [ell((s * 0.86, -0.12, HEAD_Z + 0.6), (0.36, 0.62, 0.32), 3, 7,
                      Matrix.Rotation(s * math.radians(35), 4, "Y")),
                  ell((s * 0.98, -0.5, HEAD_Z + 0.36), (0.17, 0.2, 0.17), 3, 5)]
    p["light"] += [ell((s * 0.53, -0.42, HEAD_Z + 0.72), (0.11, 0.36, 0.13), 3, 5,
                       Matrix.Rotation(s * math.radians(12), 4, "Y"))]
    p["light"] += [ell((s * 0.74, -0.74, HEAD_Z + 0.62), (0.055,) * 3, 2, 4)]
p["main"] += [tube([(0, 0, 2.5), (0, 0, 2.85)], 0.08), ell((0, 0, 2.6), (0.3, 0.3, 0.13), 2.4, 5)]
G, GR = Vector((0, 0, 3.24)), 0.46
p["sea"] = [ell(G, (GR,) * 3, 2, 9)]
LANDS = [
    [(-125, 62), (-95, 72), (-62, 58), (-58, 46), (-78, 30), (-82, 24), (-97, 18), (-108, 26), (-122, 40)],
    [(-80, 8), (-62, 10), (-37, -6), (-42, -24), (-62, -42), (-70, -54), (-75, -30)],
    [(-16, 16), (-4, 35), (30, 32), (48, 10), (38, -14), (26, -34), (16, -26), (8, 2)],
    [(-6, 44), (10, 58), (60, 70), (120, 72), (150, 58), (122, 36), (106, 14), (78, 14), (52, 28), (28, 42)],
    [(114, -22), (132, -12), (148, -20), (150, -37), (132, -33), (116, -34)],
]
p["land"] = []
for land in LANDS:
    fine = []
    for i, a in enumerate(land):
        b = land[(i + 1) % len(land)]
        fine += [(a[0] + (b[0] - a[0]) * t / 3, a[1] + (b[1] - a[1]) * t / 3) for t in range(3)]
    m = len(fine)
    cx, cy = sum(q[0] for q in fine) / m, sum(q[1] for q in fine) / m

    def on_globe(lon, lat, r=GR * 1.045):
        x, y = math.radians(lon + 62), math.radians(lat)  # l'Amérique face au joueur
        return G + Vector((math.sin(x) * math.cos(y), -math.cos(x) * math.cos(y), math.sin(y))) * r

    v, f = [on_globe(cx, cy)], []
    for k in range(1, 5):
        v += [on_globe(cx + (q[0] - cx) * k / 4, cy + (q[1] - cy) * k / 4) for q in fine]
    v += [on_globe(*q, r=GR * 0.98) for q in fine]
    for i in range(m):
        j = (i + 1) % m
        f.append((0, 1 + i, 1 + j))
        f += [(1 + k * m + i, 1 + (k + 1) * m + i, 1 + (k + 1) * m + j, 1 + k * m + j) for k in range(4)]
    prim = Prim(v, f, True, False)
    if prim.normals()[0].dot(v[0] - G) < 0:
        prim.flip()
    p["land"].append(prim)
pet("atlas", {"main": (24, 98, 236), "light": (222, 234, 255), "dark": (6, 8, 24), "glow": (70, 190, 255),
              "sea": (30, 150, 255), "land": (92, 214, 70)}, p, {"sea": ("globe", G), "land": ("globe", G)})

# Orion
h, p = base("angry")
hat = h.mesh()
p["main"] += [shell(hat, (0, 0, HEAD_Z), 1.09, lambda q: q.z > 0.4),
              tube([h.at(x, 0.4 + 0.05 * math.cos(x * 1.3), 0.03) for x in
                    (-0.98 + 1.96 * i / 14 for i in range(15))], 0.1, up=Vector((0, 1, 0))),
              ell((-0.5, 0.12, HEAD_Z + 0.84), (0.62, 0.62, 0.42), 2.4, 8, Matrix.Rotation(math.radians(-20), 4, "Y")),
              drop((-0.55, 0.12, HEAD_Z + 0.75), (-1.0, 0.2, HEAD_Z + 1.52), 0.42, (-0.1, 0, 0.06))]
p["gold"] = [star(h.at(-0.46, 0.6, 0.12), 0.2, 0.1), star(h.at(0, 0.64, 0.13), 0.29, 0.12),
             star(h.at(0.46, 0.6, 0.12), 0.2, 0.1)]
RC = Vector((0, 0, HEAD_Z + 0.5))
RM = Matrix.Translation(RC) @ Matrix.Rotation(math.radians(-24), 4, "Y") @ Matrix.Rotation(math.radians(-27), 4, "X")
p["ring"] = [tube([RM @ Vector((1.72 * math.cos(a), 1.72 * math.sin(a), 0)) for a in
                   (2 * math.pi * i / 40 for i in range(40))], 0.085, closed=True, seg=6),
             ell(RM @ Vector((1.72, 0, 0)), (0.2,) * 3, 2, 6), ell(RM @ Vector((-1.72, 0, 0)), (0.13,) * 3, 2, 5)]
pet("orion", {"main": (255, 52, 158), "light": (255, 205, 236), "dark": (18, 4, 20), "glow": (255, 130, 240),
              "gold": (255, 206, 48), "ring": (255, 190, 40)}, p,
    {"ring": ("ring", RC, RM.to_3x3() @ Vector((0, 0, 1)))})

# Zénith
h, p = base("angry", dip=0.17)
p["gold"] = [tube([(0.9 * math.cos(a), 0.78 * math.sin(a), HEAD_Z + 0.66 + 0.05 * math.sin(a)) for a in
                   (2 * math.pi * i / 36 for i in range(36))], 0.13, closed=True)]
for deg, hh, w in ((-90, 1.15, 0.3), (-48, 0.86, 0.23), (-132, 0.86, 0.23), (-8, 0.66, 0.2), (-172, 0.66, 0.2),
                   (35, 0.52, 0.18), (145, 0.52, 0.18), (90, 0.6, 0.2)):
    a = math.radians(deg)
    b = Vector((0.88 * math.cos(a), 0.76 * math.sin(a), HEAD_Z + 0.68))
    p["gold"].append(spike(b, b + Vector((0.34 * math.cos(a), 0.2 * math.sin(a), hh)), w, 0.13))
for s in (-1, 1):
    foot_c = (s * 0.52, -0.4, 0.39)
    p["gold"].append(shell(ell(foot_c, (0.43, 0.46, 0.39), 2.3, 10), foot_c, 1.035, lambda q: q.z < -0.2))
p["gold"].append(tube([(0.62 * math.cos(a), 0.02 + 0.6 * math.sin(a), 0.86) for a in
                       (2 * math.pi * i / 24 for i in range(24))], 0.09, closed=True))
p["gem"] = [octa((0, -0.98, HEAD_Z + 0.7), 0.22, 0.14, 0.34)]
anim = {}
for s, tag in ((-1, "L"), (1, "R")):
    root = Vector((s * 0.78, 0.42, 1.0))
    feathers = []
    for i, (ang, ln, r) in enumerate(((66, 1.65, 0.21), (46, 1.6, 0.22), (26, 1.42, 0.21), (6, 1.2, 0.2),
                                      (-14, 0.95, 0.18), (-34, 0.7, 0.16))):
        a = math.radians(ang)
        d = Vector((s * math.cos(a), 0.12, math.sin(a)))
        feathers.append(drop(root, root + d * ln, r, (s * 0.1, 0.03 * i, -0.12)))
    for ang, ln in ((56, 1.0), (30, 0.95), (4, 0.8)):
        a = math.radians(ang)
        feathers.append(drop(root + Vector((0, -0.1, 0)), root + Vector((s * math.cos(a) * ln, -0.06, math.sin(a) * ln)),
                             0.19, (s * 0.06, 0, -0.08)))
    p["wing" + tag] = feathers
    anim["wing" + tag] = ("wing" + tag, root)
pet("zenith", {"main": (246, 246, 255), "light": (255, 255, 255), "dark": (12, 8, 14), "glow": (255, 206, 70),
               "gold": (255, 188, 28), "gem": (255, 236, 130), "wingL": (255, 196, 40), "wingR": (255, 196, 40)},
    p, anim)

NEON = {"glow", "emberL", "emberR", "gem"}
NO_LINE = {"glow", "dark", "land", "emberL", "emberR"}


def hull(prims):
    out = []
    for q in prims:
        n = q.normals()
        out.append(Prim([v + n[i] * LINE for i, v in enumerate(q.v)], q.f, True, False).flip())
    return out


def flatten(prims):
    """Un seul maillage ; les facettes nettes ont leurs propres sommets."""
    v, f, smooth = [], [], []
    for q in prims:
        if q.smooth:
            o = len(v)
            v += q.v
            f += [tuple(i + o for i in face) for face in q.f]
        else:
            for face in q.f:
                f.append(tuple(range(len(v), len(v) + len(face))))
                v += [q.v[i] for i in face]
        smooth += [q.smooth] * len(q.f)
    return v, f, smooth


def srgb(c):
    return [((x / 255) / 12.92 if x / 255 <= 0.04045 else ((x / 255 + 0.055) / 1.055) ** 2.4) for x in c]


def material(name, color, neon, cull):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*srgb(color), 1)
    b.inputs["Roughness"].default_value = 0.35
    if neon:
        b.inputs["Emission Color"].default_value = (*srgb(color), 1)
        b.inputs["Emission Strength"].default_value = 1.6
    m.use_backface_culling = cull
    return m


def to_rbx(q):  # après rotation de 180° : Blender (-x, -y, z) -> Roblox (x, z, -y)
    return (-q.x, q.z, q.y)


lua = ["--!strict", "-- Produit par tools/blender/ai_pets.py : ne pas modifier à la main.",
       "-- size / center / pivot en studs, origine sous les pieds, avant = -Z. group = pièce animée.",
       "return {"]
data = ["return {"]
for k, (name, spec) in enumerate(PETS.items()):
    pieces = {}
    for part, prims in spec["parts"].items():
        pieces[part] = (prims, spec["colors"][part], part in NEON, spec["anim"].get(part), False)
    lines = {}
    for part, prims in spec["parts"].items():
        if part not in NO_LINE:
            a = spec["anim"].get(part)
            lines.setdefault(a[0] if a else "", [[], a])[0].extend(hull(prims))
    for g, (prims, a) in lines.items():
        pieces["line" + (g[0].upper() + g[1:] if g else "")] = (prims, INK, False, a, True)
    objs, total = [], 0
    lua.append(f"\t{name} = {{")
    data.append(f"{name} = {{")
    for part, (prims, color, neon, a, line) in pieces.items():
        v, f, smooth = flatten(prims)
        tris = sum(len(x) - 2 for x in f)
        total += tris
        me = bpy.data.meshes.new(f"{name}_{part}")
        me.from_pydata([(-q.x, -q.y, q.z) for q in v], [], f)
        me.polygons.foreach_set("use_smooth", smooth)
        ob = bpy.data.objects.new(f"{name}_{part}", me)
        scene.collection.objects.link(ob)
        me.materials.append(material(ob.name, color, neon, line))
        objs.append(ob)
        r = [to_rbx(q) for q in v]
        lo, hi = [min(q[i] for q in r) for i in range(3)], [max(q[i] for q in r) for i in range(3)]
        size, ctr = [hi[i] - lo[i] for i in range(3)], [(hi[i] + lo[i]) / 2 for i in range(3)]
        vec = lambda q: "Vector3.new(" + ", ".join(f"{x:.3f}".rstrip("0").rstrip(".") for x in q) + ")"  # noqa: E731
        extra = ""
        if a:
            extra = f', group = "{a[0]}", pivot = {vec(to_rbx(a[1]))}'
            if len(a) > 2:
                extra += f", axis = {vec(to_rbx(a[2]))}"
        if neon:
            extra += ", neon = true"
        lua.append(f'\t\t{{ part = "{part}", size = {vec(size)}, center = {vec(ctr)}, '
                   f"color = Color3.fromRGB({color[0]}, {color[1]}, {color[2]}){extra} }},")
        vs = ",".join(str(round((q[i] - ctr[i]) * 1000)) for q in r for i in range(3))
        fs = ",".join(str(i + 1) for face in f for t in range(1, len(face) - 1)
                      for i in (face[0], face[t], face[t + 1]))
        data.append(f"{part} = {{ v = {{{vs}}}, f = {{{fs}}} }},")
        assert tris < 20000, (name, part, tris)
    lua.append("\t},")
    data.append("},")
    print("PET", name, len(pieces), "pièces", total, "triangles")
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs:
        ob.select_set(True)
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, name + ".fbx"), use_selection=True, object_types={"MESH"},
                             axis_forward="-Z", axis_up="Y", apply_scale_options="FBX_SCALE_UNITS",
                             mesh_smooth_type="OFF", use_mesh_modifiers=True, bake_space_transform=True)
    for ob in objs:
        ob.location.x = (2 - k) * 4.6  # vus de face (+Y), Pixie à gauche
lua.append("}")
data.append("}")
with open(os.path.join(ROOT, "src", "ReplicatedStorage", "AI_CORE_Shared", "AIPetParts.lua"), "w", encoding="utf-8",
          newline="\n") as fh:
    fh.write("\n".join(lua) + "\n")

if SHOTS:
    with open(os.path.join(SHOTS, "PetMeshes.lua"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(data))
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.75, 0.8, 1, 1)
    bg.inputs["Strength"].default_value = 0.7
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3
    sun.rotation_euler = (math.radians(-45), math.radians(25), 0)
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 23.5
    for e in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            scene.render.engine = e
            break
        except TypeError:
            pass
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = 2000, 460
    for shot, yaw, pitch in (("face", 0, 4), ("dos", 180, 14), ("cote", 40, 14)):
        r = Matrix.Rotation(math.radians(yaw), 3, "Z")
        for ob in scene.objects:
            if ob.type == "MESH":
                ob.rotation_euler = (0, 0, math.radians(yaw))
        cam.location = (0, 30, 1.9 + 30 * math.tan(math.radians(pitch)))
        cam.rotation_euler = (Vector((0, 0, 1.9)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(SHOTS, f"pets_{shot}.png")
        bpy.ops.render.render(write_still=True)
