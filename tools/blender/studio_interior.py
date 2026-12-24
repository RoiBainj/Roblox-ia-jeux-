"""
Intérieur des studios : matériel du shop, mobilier, coque et 12 pièces centrales
(docs/superpowers/specs/2026-12-23-interieur-studios-design.md).

    blender -b --factory-startup -P tools/blender/studio_interior.py -- [--shots dossier] [kind ...]

Même sortie que neo_city.py (assets/meshes/neo). Origine au sol, avant = +Y Blender = -Z Roblox.
Un objet du bureau pose sur z = 0 = plateau ; une tour de PC sur z = 0 = sol, vitre vers l'avant,
baie intérieure commune à toutes les tours (x ±0,7, z 0,5 à 2,5) pour carte, processeur et tubes.
Pièces mobiles des cœurs : _spinN_ (tourne autour de l'axe), _floatN_ (monte et descend), _pulse_.
"""

import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from neo_kit import TAU, Build, export_kind, orient, paint, render, rounded_rect, superellipse  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.environ.get("NEO_OUT") or os.path.join(ROOT, "assets", "meshes", "neo")
KINDS = {}
FLAT = ("crystal", "screen", "beam")  # facettes nettes


def kind(name, budget=1500, **shot):
    def deco(fn):
        KINDS[name] = (fn, budget, shot)
        return fn

    return deco


class Kit:
    """Pièces d'un décor, rangées par nom ; k("spin1_metal") crée la pièce au premier appel."""

    def __init__(self, name):
        self.name, self.parts = name.lower(), {}

    def __call__(self, suffix):
        return self.parts.setdefault(f"{self.name}_{suffix}", Build())


# ===================================================================== formes

def rot(x=0, y=0, z=0):
    x, y, z = map(math.radians, (x, y, z))
    X = np.array([[1, 0, 0], [0, math.cos(x), -math.sin(x)], [0, math.sin(x), math.cos(x)]])
    Y = np.array([[math.cos(y), 0, math.sin(y)], [0, 1, 0], [-math.sin(y), 0, math.cos(y)]])
    Z = np.array([[math.cos(z), -math.sin(z), 0], [math.sin(z), math.cos(z), 0], [0, 0, 1]])
    return Z @ Y @ X


def put(dst, src, at=(0, 0, 0), r=None, s=1.0):
    v = np.asarray(src.v, float) * s
    if r is not None:
        v = v @ r.T
    dst.add(v + np.array(at, float), src.f, np.array(src.c))


def loft(b, rings, color=(1, 1, 1), cap=True):
    """Peau tendue entre des contours fermés de même nombre de points, bouts fermés."""
    P = np.asarray(rings, float)
    n = P.shape[1]
    base = b.grid(P, close_v=True, color=color)
    if cap:
        b.f.append(tuple(base + i for i in reversed(range(n))))
        b.f.append(tuple(base + (len(P) - 1) * n + i for i in range(n)))


def rbox(b, size, at=(0, 0, 0), r=0.15, bevel=None, turn=None, color=(1, 1, 1), corner=None):
    """Bloc arrondi centré : coins verticaux de rayon r, arêtes hautes et basses adoucies."""
    if r <= 0.03:  # trop petit pour qu'un arrondi se voie
        b.box(size, at, turn, color)
        return
    corner = corner or (2 if r >= 0.15 else 1)
    x, y, z = np.array(size, float) / 2
    r = min(r, x * 0.98, y * 0.98)
    e = min(r * 0.6 if bevel is None else bevel, z * 0.9, r * 0.95)
    o = rounded_rect(-x, -y, x, y, r, corner, 1)
    i = rounded_rect(-x + e, -y + e, x - e, y - e, max(r - e, 0.01), corner, 1)
    n = len(o)
    rows = [np.column_stack([c, np.full(n, h)]) for c, h in ((i, -z), (o, -z + e), (o, z - e), (i, z))]
    t = Build()
    loft(t, rows, color)
    put(b, t, at, turn)


def lathe(b, profile, seg=24, at=(0, 0, 0), color=(1, 1, 1), turn=None, sx=1.0, sy=1.0):
    a = np.arange(seg) * TAU / seg
    t = Build()
    loft(t, [np.column_stack([max(r, 0.004) * np.cos(a) * sx, max(r, 0.004) * np.sin(a) * sy, np.full(seg, z)])
             for r, z in profile], color)
    put(b, t, at, turn)


def cyl(b, r, h, at=(0, 0, 0), seg=16, turn=None, color=(1, 1, 1), bevel=0.0):
    p = [(r, 0), (r, h)] if not bevel else [(r - bevel, 0), (r, bevel), (r, h - bevel), (r - bevel, h)]
    lathe(b, p, seg, at, color, turn)


def torus(b, R, r, at=(0, 0, 0), seg=40, sides=6, turn=None, color=(1, 1, 1), squash=1.0):
    a = np.arange(seg) * TAU / seg
    t = Build()
    t.tube(np.column_stack([R * np.cos(a), R * np.sin(a), 0 * a]), r, sides, closed=True, color=color,
           up=(0, 0, 1), squash=squash)
    put(b, t, at, turn)


def arc(R, a0, a1, n, z=0.0):
    a = np.radians(np.linspace(a0, a1, n))
    return np.column_stack([R * np.cos(a), R * np.sin(a), np.full(n, z)])


FRONT = rot(x=-90)  # l'axe z d'une forme regarde l'avant (+Y)


# ===================================================================== matériel

def tower(k, w, h, d, r=0.22, window=(0.5, 2.5)):
    """Boîtier de PC ouvert devant : montants, fond, socle, toit ; la baie se voit derrière une vitre."""
    z0, z1 = window
    body = k("white")
    rbox(body, (w, d, z0), (0, 0, z0 / 2), r)
    rbox(body, (w, d, h - z1), (0, 0, (h + z1) / 2), r)
    # paroi : le même contour arrondi, ouvert devant
    q = w / 2 - r
    corner = lambda sx, sy, a0: [(sx * q + r * math.cos(a), sy * (d / 2 - r) + r * math.sin(a))  # noqa: E731
                                 for a in np.radians(np.linspace(a0, a0 - 90, 4))]
    path = corner(1, 1, 90) + corner(1, -1, 0) + corner(-1, -1, -90) + corner(-1, 1, 180)
    body.shell(np.array([[(x * 0.975, y * 0.98, z) for z in (z0 - 0.04, z1 + 0.04)] for x, y in path]), 0.07)
    k("dark").box((w - 0.2, 0.1, z1 - z0), (0, -d / 2 + 0.2, (z0 + z1) / 2))
    k("clear").box((2 * q, 0.04, z1 - z0), (0, d / 2 - 0.06, (z0 + z1) / 2))
    # carte mère : toujours là, pour que la baie ne soit jamais vide
    rbox(k("metal"), (1.05, 0.06, 1.7), (0, -d / 2 + 0.42, 1.5), 0.05)
    for x, z in ((-0.35, 2.05), (0.3, 2.15), (0.42, 1.2), (-0.4, 0.95)):
        rbox(k("dark"), (0.2, 0.12, 0.14), (x, -d / 2 + 0.5, z), 0.03)
    return body


@kind("GearPC1", view=(-0.7, 1.5, 0.5))
def pc1():
    k = Kit("GearPC1")
    tower(k, 1.7, 2.9, 2.3, r=0.12)
    cyl(k("neon"), 0.07, 0.05, (0.6, 1.16, 0.25), 10, FRONT)
    for i in range(4):
        rbox(k("dark"), (0.5, 0.04, 0.03), (-0.45, 1.16, 0.14 + i * 0.07), 0.01)
    return k.parts


@kind("GearPC2", view=(-0.7, 1.5, 0.5))
def pc2():
    k = Kit("GearPC2")
    tower(k, 1.75, 3.2, 2.4, r=0.22)
    for s in (-1, 1):
        rbox(k("neon"), (0.05, 0.05, 2.2), (s * 0.68, 1.2, 1.5), 0.02)
    for i in range(5):
        rbox(k("dark"), (1.1, 0.12, 0.05), (0, -0.7 + i * 0.32, 3.2), 0.02)
    return k.parts


@kind("GearPC3", view=(-0.7, 1.5, 0.5))
def pc3():
    k = Kit("GearPC3")
    tower(k, 1.8, 3.5, 2.5, r=0.26)
    for s in (-1, 1):
        k("neon").tube([(s * 0.68, 1.25, 0.15), (s * 0.68, 1.25, 2.6), (s * 0.4, 1.25, 3.1), (0, 1.25, 3.25)], 0.045, 5)
        rbox(k("metal"), (0.12, 2.2, 0.5), (s * 0.55, 0, 3.6), 0.05)
    cyl(k("dark"), 0.55, 0.06, (0, -0.1, 3.5), 20)
    torus(k("neon"), 0.56, 0.04, (0, -0.1, 3.57), 24, 5)
    return k.parts


@kind("GearPC4", view=(-0.7, 1.5, 0.5))
def pc4():
    k = Kit("GearPC4")
    tower(k, 1.8, 3.6, 2.6, r=0.28)
    # ailes en pétales, comme les tours du Lotus
    for s in (-1, 1):
        t = np.linspace(0, 1, 9)
        path = np.column_stack([s * (0.9 - 0.75 * t**3), -0.6 + 0.9 * t, 2.7 + 1.9 * t])
        k("white").tube(path, 0.32 * (1 - t) ** 0.6 + 0.03, 6, squash=0.45)
        k("neon").tube(path + (0, 0.2, 0.05), 0.035, 4)
    for s in (-1, 1):
        k("neon").tube([(s * 0.66, 1.3, 0.2), (s * 0.66, 1.3, 2.7), (s * 0.35, 1.3, 3.2)], 0.035, 4)
    lathe(k("crystal"), [(0, 0), (0.24, 0.3), (0.16, 0.75), (0, 1.1)], 6, (0, 0.2, 3.55))
    return k.parts


@kind("GearPC5", view=(-0.7, 1.5, 0.5))
def pc5():
    k = Kit("GearPC5")
    tower(k, 1.8, 2.9, 2.6, r=0.28)
    lathe(k("white"), [(0.88, 0), (0.95, 0.1), (0.7, 0.3), (0.55, 0.35)], 24, (0, 0, 2.85))
    lathe(k("clear"), [(0.6, 0), (0.72, 0.6), (0.72, 1.4), (0.55, 1.95)], 20, (0, 0, 3.15))
    lathe(k("crystal"), [(0, 0), (0.3, 0.4), (0.34, 0.9), (0, 1.6)], 6, (0, 0, 3.3))
    lathe(k("white"), [(0.6, 0), (0.62, 0.12), (0.3, 0.3), (0, 0.34)], 24, (0, 0, 5.05))
    for i, z in enumerate((3.5, 4.1, 4.7)):
        torus(k("neon"), 0.8, 0.04, (0, 0, z), 18, 3, rot(x=12 * (-1) ** i))
    for s in (-1, 1):
        rbox(k("neon"), (0.05, 0.05, 2.2), (s * 0.66, 1.3, 1.5), 0.02)
    return k.parts


def screen_body(k, w, h, curve, stand=True, z0=0.85, lines=9, seed=1):
    """Écran (courbe si curve > 0) avec du code et un graphique allumés."""
    nx = 9 if curve else 2
    xs = np.linspace(-w / 2, w / 2, nx)
    bow = lambda x: curve * (np.asarray(x) / (w / 2)) ** 2  # noqa: E731 — les bords avancent vers le joueur
    rim = 0.09
    frame, panel = Build(), Build()
    P = np.array([[(x, bow(x), z) for z in (z0, z0 + h)] for x in xs])
    frame.shell(P, 0.14)
    X = np.linspace(-w / 2 + rim, w / 2 - rim, nx)
    # épaisseur même pour l'image : une feuille plate n'a pas de recto sûr, et Roblox n'en montre qu'un
    panel.shell(np.array([[(x, bow(x) + 0.075, z) for z in (z0 + rim, z0 + h - rim)] for x in X]), 0.02)
    put(k("white"), frame)
    put(k("screen"), panel)
    rng = np.random.default_rng(seed)

    def dash(x0, x1, z, t, piece, color=(1, 1, 1)):
        n = max(2, int(np.ceil((x1 - x0) / w * nx)) + 1) if curve else 2
        q = np.linspace(x0, x1, n)
        piece.shell(np.array([[(x, bow(x) + 0.09, zz) for zz in (z - t / 2, z + t / 2)] for x in q]), 0.02, color=color)

    left = -w / 2 + rim + 0.12
    step = (h - 2 * rim - 0.2) / lines
    for i in range(lines):
        z = z0 + h - rim - 0.14 - i * step
        x = left + 0.12 * int(rng.integers(0, 3))
        for _ in range(int(rng.integers(1, 3))):
            L = rng.uniform(0.18, 0.5) * w * 0.4
            if x + L > w * 0.12:
                break
            c = [(1, 1, 1), (0.6, 0.75, 1), (1, 0.85, 0.6)][int(rng.integers(0, 3))]
            dash(x, x + L, z, step * 0.42, k("neon"), c)
            x += L + 0.08
    for i in range(6):  # graphique qui monte
        x = w * 0.18 + i * w * 0.045
        H = h * (0.14 + 0.07 * i + 0.05 * (i % 2))
        dash(x, x + w * 0.03, z0 + rim + 0.12 + H / 2, H, k("beam"), (0.45 + 0.09 * i, 0.8, 1))
    for b in k.parts.values():  # vu de +Y, la gauche du joueur est +X
        b.v = [(-x, y, z) for x, y, z in b.v]
        b.f = [tuple(reversed(f)) for f in b.f]  # le miroir retourne les faces ; Roblox n'en montre qu'un côté
    if stand:
        k("metal").tube([(0, -0.12, z0 + h * 0.4), (0, -0.4, z0 + 0.1), (0, -0.25, 0.05)], 0.09, 6)
        rbox(k("metal"), (min(1.5, w * 0.4), 0.8, 0.07), (0, -0.15, 0.035), 0.2)


@kind("GearScreen", view=(-0.5, 1.5, 0.4))
def screen():
    k = Kit("GearScreen")
    screen_body(k, 2.9, 1.75, 0)
    return k.parts


@kind("GearScreen4K", view=(-0.5, 1.5, 0.4))
def screen4k():
    k = Kit("GearScreen4K")
    screen_body(k, 5.4, 2.3, 0.55, lines=11, seed=4)
    k("neon").tube([(x, 0.55 * (x / 2.7) ** 2 - 0.1, 0.8) for x in np.linspace(-2.6, 2.6, 9)], 0.04, 4)
    return k.parts


@kind("GearMouse", view=(0.5, -1.2, 1.1))
def mouse():
    k = Kit("GearMouse")
    rbox(k("dark"), (1.5, 1.2, 0.05), (0, 0, 0.025), 0.15)
    o = rounded_rect(-0.75, -0.6, 0.75, 0.6, 0.15, 4, 1)
    k("neon").tube(np.column_stack([o, np.full(len(o), 0.05)]), 0.03, 4, closed=True, up=(0, 0, 1))
    k("white").ico((0, 0, 0.12), 1, 2, scale=(0.2, 0.34, 0.17))
    rbox(k("neon"), (0.05, 0.16, 0.08), (0, -0.2, 0.27), 0.02)
    return k.parts


@kind("GearKeyboard", view=(0.4, -1.2, 1.2))
def keyboard():
    k = Kit("GearKeyboard")
    tilt = rot(x=-5)
    base, keys, glow = Build(), Build(), Build()
    rbox(base, (2.7, 1.0, 0.12), (0, 0, 0.1), 0.1)
    rbox(glow, (2.6, 0.9, 0.03), (0, 0, 0.175), 0.08)
    rng = np.random.default_rng(3)
    for row in range(4):
        n = 13 if row else 5
        widths = np.ones(n) if row else np.array([1.2, 1.2, 6.2, 1.2, 1.2])
        widths = widths / widths.sum() * 2.5
        x = -1.25
        for w in widths:
            c = (0.55, 0.62, 0.8) if rng.random() < 0.14 else (1, 1, 1)
            keys.box((w - 0.05, 0.16, 0.1), (x + w / 2, 0.32 - row * 0.21, 0.23), color=c)
            x += w
    for src, name in ((base, "metal"), (keys, "white"), (glow, "neon")):
        put(k(name), src, (0, 0, 0), tilt)
    return k.parts


@kind("GearCooling", view=(-0.4, 1.5, 0.3))
def cooling():
    """Tubes lumineux dans la baie de la tour (repère de la tour)."""
    k = Kit("GearCooling")
    for s in (-1, 1):
        k("neon").tube([(s * 0.14, 0.35, 1.72), (s * 0.3, 0.6, 1.75), (s * 0.55, 0.66, 1.6), (s * 0.6, 0.66, 1.1),
                        (s * 0.6, 0.6, 0.75)], 0.055, 6)
    lathe(k("clear"), [(0.15, 0), (0.15, 0.6)], 12, (0.56, 0.5, 0.5))
    lathe(k("neon"), [(0.11, 0), (0.11, 0.42)], 10, (0.56, 0.5, 0.54))
    rbox(k("metal"), (0.42, 0.3, 0.5), (-0.52, 0.5, 0.72), 0.06)
    for i in range(5):
        rbox(k("dark"), (0.36, 0.04, 0.04), (-0.52, 0.66, 0.54 + i * 0.09), 0.01)
    return k.parts


@kind("GearCPU", view=(-0.4, 1.5, 0.5))
def cpu():
    """Cristal sous verre, au centre de la carte mère (repère de la tour)."""
    k = Kit("GearCPU")
    at = np.array((0, -0.35, 1.72))
    rbox(k("copper"), (0.5, 0.5, 0.1), at, 0.06, turn=FRONT)
    lathe(k("crystal"), [(0, 0), (0.13, 0.1), (0.15, 0.3), (0, 0.55)], 6, at + (0, 0.05, 0), turn=FRONT)
    torus(k("beam"), 0.22, 0.025, at + (0, 0.1, 0), 20, 4, FRONT, (0.75, 0.65, 1))
    lathe(k("clear"), [(0.24, 0), (0.24, 0.4), (0.14, 0.6), (0, 0.64)], 12, at + (0, 0.06, 0), turn=FRONT)
    return k.parts


@kind("GearGPU", view=(-0.4, 1.5, 0.3))
def gpu():
    """Carte à deux ventilateurs, tournée vers la vitre (repère de la tour)."""
    k = Kit("GearGPU")
    rbox(k("dark"), (1.24, 0.2, 0.58), (0, 0.35, 1.0), 0.08)
    rbox(k("white"), (1.3, 0.12, 0.1), (0, 0.42, 1.3), 0.04)
    rbox(k("white"), (1.3, 0.12, 0.08), (0, 0.42, 0.7), 0.04)
    for s in (-1, 1):
        at = np.array((s * 0.31, 0.47, 1.0))
        torus(k("neon"), 0.25, 0.03, at, 20, 4, FRONT)
        cyl(k("metal"), 0.07, 0.06, at - (0, 0.03, 0), 10, FRONT)
        for i in range(7):
            a = i * TAU / 7
            k("metal").box((0.15, 0.02, 0.07), at + 0.14 * np.array((math.cos(a), 0, math.sin(a))),
                           rot(y=-math.degrees(a)) @ rot(x=25))
    return k.parts


@kind("GearCoolingTank", view=(-0.6, 1.5, 0.35))
def tank():
    k = Kit("GearCoolingTank")
    lathe(k("white"), [(1.7, 0), (1.8, 0.15), (1.8, 0.7), (1.45, 1.0)], 24)
    lathe(k("white"), [(1.45, 0), (1.75, 0.3), (1.7, 0.7), (0.9, 1.0)], 24, (0, 0, 7.4))
    lathe(k("clear"), [(1.35, 0), (1.35, 6.5)], 20, (0, 0, 0.95))
    t = np.linspace(0, 1, 60)
    a = t * TAU * 5
    k("neon").tube(np.column_stack([0.85 * np.cos(a), 0.85 * np.sin(a), 1.1 + 6.1 * t]), 0.1, 4)
    rng = np.random.default_rng(5)
    for _ in range(11):
        r, b = rng.uniform(0, 0.55), rng.uniform(0, TAU)
        k("beam").ico((r * math.cos(b), r * math.sin(b), rng.uniform(1.4, 7)), rng.uniform(0.07, 0.17), 1,
                      color=(0.7, 0.95, 1))
    for s in (-1, 1):
        k("metal").tube([(s * 1.6, 0, 0.5), (s * 2, 0, 0.9), (s * 2, 0, 7.4), (s * 1.6, 0, 7.8)], 0.12, 6)
    torus(k("neon"), 1.62, 0.06, (0, 0, 0.86), 30, 4)
    return k.parts


@kind("GearCPUColumn", view=(-0.6, 1.5, 0.35))
def cpu_column():
    k = Kit("GearCPUColumn")
    lathe(k("white"), [(1.8, 0), (1.9, 0.15), (1.5, 0.6), (1.1, 0.9), (0.9, 1.4)], 22)
    lathe(k("white"), [(0.9, 0), (1.2, 0.5), (1.6, 0.8), (1.6, 1.1)], 22, (0, 0, 7.2))
    lathe(k("crystal"), [(0, 0), (0.75, 1.3), (0.85, 3.4), (0.3, 5.2), (0, 5.6)], 6, (0, 0, 1.5))
    for i in range(6):
        b = i * TAU / 6 + 0.3
        lathe(k("crystal"), [(0, 0), (0.17, 0.4), (0, 1.3)], 5, (0.95 * math.cos(b), 0.95 * math.sin(b), 1.15),
              turn=rot(z=math.degrees(b)) @ rot(y=22))
    for i, z in enumerate((3.0, 4.3, 5.6)):
        torus(k("copper"), 1.35, 0.08, (0, 0, z), 18, 4, rot(x=10 * (-1) ** i, y=8))
        torus(k("neon"), 1.52, 0.04, (0, 0, z), 18, 3, rot(x=10 * (-1) ** i, y=8))
    for i in range(3):
        b = i * TAU / 3 + 0.5
        c, s = 1.75 * math.cos(b), 1.75 * math.sin(b)
        k("metal").tube([(c * 0.9, s * 0.9, 0.3), (c, s, 2), (c, s, 6.5), (c * 0.85, s * 0.85, 7.9)], 0.07, 5)
    return k.parts


@kind("GearServer", view=(-0.6, 1.5, 0.35))
def server():
    k = Kit("GearServer")
    rbox(k("white"), (3.4, 2.4, 0.4), (0, 0, 0.2), 0.3)
    rbox(k("white"), (3.4, 2.4, 0.4), (0, 0, 7.4), 0.3)
    for s in (-1, 1):
        rbox(k("white"), (0.25, 2.2, 6.9), (s * 1.55, 0, 3.8), 0.1)
        rbox(k("neon"), (0.06, 0.06, 6.6), (s * 1.42, 1.1, 3.8), 0.02)
    rbox(k("dark"), (2.9, 1.7, 6.9), (0, -0.2, 3.8), 0.05)
    rng = np.random.default_rng(8)
    for i in range(9):
        z = 0.85 + i * 0.72
        k("metal").box((2.7, 0.2, 0.56), (0, 0.72, z))
        for j in range(5):
            if rng.random() < 0.75:
                c = [(0.4, 1, 0.6), (0.5, 0.8, 1), (1, 0.75, 0.35)][int(rng.integers(0, 3))]
                k("beam").box((0.12, 0.05, 0.09), (-1.15 + j * 0.2, 0.84, z + 0.1), color=c)
        k("neon").box((1.0, 0.05, 0.07), (0.65, 0.84, z), color=(1, 1, 1))
        k("dark").box((1.0, 0.04, 0.05), (0.65, 0.84, z - 0.14))
    return k.parts


# ===================================================================== mobilier

@kind("StudioDesk", view=(-0.8, 1.3, 0.8))
def desk():
    """Plateau à z = 3,6, 7 x 3,2 ; le joueur s'assoit côté +Y."""
    k = Kit("StudioDesk")
    n = 25
    x = np.linspace(-3.5, 3.5, n)
    front = 1.6 - 0.75 * np.exp(-((x / 1.7) ** 4))  # échancrure devant le fauteuil
    back = -1.6 + 0.25 * (x / 3.5) ** 2
    out = np.vstack([np.column_stack([x, front]), np.column_stack([x[::-1], back[::-1]])])
    c = out.mean(0)
    rows = [np.column_stack([c + (out - c) * s, np.full(len(out), z)])
            for s, z in ((0.97, 3.36), (1, 3.42), (1, 3.55), (0.985, 3.6))]
    loft(k("white"), rows)
    k("neon").tube(np.column_stack([x, front - 0.02, np.full(n, 3.33)]), 0.045, 4)
    for s in (-1, 1):
        t = np.linspace(0, 1, 10)
        k("white").tube(np.column_stack([s * (3.0 - 0.7 * np.sin(t * math.pi)), -0.9 + 1.5 * t, 0.12 + 3.25 * t**0.8]),
                        0.3 - 0.1 * t, 6, squash=0.6)
        rbox(k("metal"), (0.6, 2.7, 0.14), (s * 2.95, 0, 0.07), 0.2)
    rbox(k("wood"), (5.0, 0.12, 1.5), (0, -1.1, 2.4), 0.05)
    rbox(k("dark"), (2.9, 1.0, 0.03), (0, 0.35, 3.61), 0.1)
    return k.parts


@kind("StudioChair", view=(0.9, 1.2, 0.6))
def chair():
    """Fauteuil : on s'assoit face à +Y, assise à z = 1,85."""
    k = Kit("StudioChair")
    rbox(k("fabric"), (2.0, 1.9, 0.4), (0, 0.05, 1.65), 0.5)
    t = np.linspace(0, 1, 9)
    xs = np.linspace(-1, 1, 9)
    P = np.array([[(x * (1.05 - 0.28 * v**3), -0.95 - 0.5 * v + 0.32 * x * x, 1.7 + 3.1 * v) for v in t] for x in xs])
    k("white").shell(P, 0.16)
    k("fabric").shell(P * (0.82, 1, 0.9) + (0, 0.16, 0.36), 0.14)
    edge = np.vstack([P[0], P[1:-1, -1], P[-1][::-1]])
    k("neon").tube(edge, 0.04, 4)
    for s in (-1, 1):
        k("white").tube([(s * 1.0, -0.8, 1.7), (s * 1.25, -0.5, 2.5), (s * 1.25, 0.4, 2.6)], 0.11, 6)
    cyl(k("metal"), 0.14, 1.1, (0, 0, 0.4), 10)
    for i in range(5):
        a = i * TAU / 5 + 0.3
        k("metal").tube([(0, 0, 0.45), (0.95 * math.cos(a), 0.95 * math.sin(a), 0.2)], [0.12, 0.07], 5)
        k("dark").ico((0.95 * math.cos(a), 0.95 * math.sin(a), 0.13), 0.13, 1)
    return k.parts


@kind("StudioSofa", view=(0.7, 1.3, 0.7))
def sofa():
    k = Kit("StudioSofa")
    n = 21
    a = np.linspace(-0.62, 0.62, n)
    R = 6.2

    def sweep(b, profile):
        rings = []
        for t in a:
            s, c = math.sin(t), math.cos(t)
            rings.append([((R + y) * s, R - (R + y) * c, z) for y, z in profile])
        loft(b, rings)

    sweep(k("white"), [(-1.3, 0.15), (1.5, 0.15), (1.7, 1.0), (1.7, 3.1), (1.35, 3.25), (1.2, 1.1), (-1.3, 0.75)])
    sweep(k("fabric"), [(-1.4, 0.8), (1.15, 0.8), (1.1, 1.6), (-1.25, 1.65), (-1.45, 1.4)])
    sweep(k("fabric"), [(0.7, 1.6), (1.25, 1.6), (1.35, 3.1), (1.05, 3.15)])
    k("neon").tube([((R - 1.25) * math.sin(t), R - (R - 1.25) * math.cos(t), 0.1) for t in a], 0.05, 4)
    for t in (-0.42, 0.3):
        rbox(k("white"), (1.0, 0.35, 1.0), ((R + 0.45) * math.sin(t), R - (R + 0.45) * math.cos(t), 2.15), 0.17,
             turn=rot(z=math.degrees(t)) @ rot(x=-15))
    return k.parts


@kind("StudioArcade", view=(0.8, 1.3, 0.5))
def arcade():
    k = Kit("StudioArcade")
    prof = np.array([(-1.4, 0), (1.3, 0), (1.3, 2.6), (1.55, 2.9), (0.6, 3.3), (0.1, 5.2), (0.9, 5.5), (0.9, 6.3), (-0.9, 6.5), (-1.4, 5.6)])
    for s in (-1, 1):
        loft(k("dark"), [np.column_stack([np.full(len(prof), s * x), prof]) for x in (1.25, 1.42)])
        k("neon").tube(np.column_stack([np.full(len(prof), s * 1.42), prof]), 0.05, 4, closed=True, up=(1, 0, 0))
    loft(k("white"), [np.column_stack([np.full(len(prof), x), (prof - prof.mean(0)) * (0.94, 0.97) + prof.mean(0)]) for x in (-1.25, 1.25)])
    tilt = rot(x=-75)
    rbox(k("screen"), (2.1, 1.65, 0.06), (0, 0.42, 4.25), 0.1, turn=tilt)
    # labyrinthe et vaisseau du jeu à l'écran
    rng = np.random.default_rng(2)
    n = np.array((0, math.sin(math.radians(75)), math.cos(math.radians(75))))
    up = np.array((0, -math.cos(math.radians(75)), math.sin(math.radians(75))))
    for i in range(9):
        x, z = -0.8 + 0.2 * i, rng.uniform(-0.2, 0.6)
        k("beam").box((0.13, 0.03, 0.13), np.array((x, 0.42, 4.25)) + up * z + n * 0.05, tilt @ rot(x=90),
                      [(1, 0.5, 0.7), (0.5, 0.9, 1), (1, 0.9, 0.4)][i % 3])
    k("beam").box((0.4, 0.03, 0.12), np.array((0, 0.42, 4.25)) - up * 0.6 + n * 0.05, tilt @ rot(x=90), (0.6, 1, 0.7))
    rbox(k("beam"), (2.2, 0.08, 0.6), (0, 0.92, 5.9), 0.03, color=(1, 0.85, 0.5))
    cyl(k("metal"), 0.05, 0.4, (-0.6, 1.1, 3.05), 8)
    k("neon").ico((-0.6, 1.1, 3.5), 0.14, 1)
    for i in range(4):
        cyl(k("beam"), 0.1, 0.1, (0.1 + 0.27 * (i % 2) + 0.27 * (i // 2), 0.95 + 0.25 * (i % 2), 3.12 - 0.1 * (i % 2)), 10,
            color=[(1, 0.4, 0.5), (0.4, 0.8, 1), (0.5, 1, 0.6), (1, 0.85, 0.4)][i])
    rbox(k("metal"), (0.8, 0.06, 0.9), (0, 1.3, 1.3), 0.06)
    return k.parts


@kind("StudioVending", view=(0.6, 1.4, 0.4))
def vending():
    k = Kit("StudioVending")
    rbox(k("white"), (3.2, 0.5, 6.4), (0, -1.1, 3.2), 0.2)
    rbox(k("white"), (3.2, 2.6, 1.4), (0, 0, 0.7), 0.4)
    rbox(k("white"), (3.2, 2.6, 0.6), (0, 0, 6.2), 0.4)
    for s in (-1, 1):
        rbox(k("white"), (0.2, 2.4, 5), (s * 1.5, 0, 3.6), 0.08)
    rbox(k("clear"), (2.8, 0.08, 4.5), (0, 1.1, 3.65), 0.03)
    colors = [(1, 0.45, 0.5), (0.45, 0.8, 1), (0.6, 1, 0.55), (1, 0.8, 0.4), (0.8, 0.6, 1)]
    for r in range(4):
        z = 1.55 + r * 1.1
        rbox(k("metal"), (2.7, 1.6, 0.06), (0, 0, z), 0.03, corner=1)
        for i in range(5):
            cyl(k("white"), 0.17, 0.62, (-1.05 + i * 0.52, 0.4, z + 0.04), 6, color=colors[(i + r) % 5], bevel=0.04)
        k("neon").box((2.6, 0.05, 0.05), (0, 0.85, z))
    rbox(k("dark"), (1.8, 0.1, 0.5), (-0.4, 1.3, 0.75), 0.05)
    rbox(k("neon"), (2.6, 0.06, 0.12), (0, 1.3, 6.2), 0.03)
    return k.parts


@kind("StudioTable", view=(0.7, 1.3, 0.8))
def table():
    k = Kit("StudioTable")
    o = superellipse(6, 2.6, 2.6, 40)
    loft(k("white"), [np.column_stack([o * s, np.full(40, z)]) for s, z in ((0.93, 2.75), (1, 2.85), (1, 2.98), (0.985, 3.02))])
    k("neon").tube(np.column_stack([o * 0.97, np.full(40, 2.74)]), 0.05, 3, closed=True, up=(0, 0, 1))
    for s in (-1, 1):
        lathe(k("white"), [(1.1, 0), (1.0, 0.15), (0.35, 0.9), (0.4, 1.9), (1.1, 2.8)], 20, (s * 2.8, 0, 0))
    lathe(k("dark"), [(0.9, 0), (0.9, 0.05)], 24, (0, 0, 3.01))
    torus(k("neon"), 0.75, 0.04, (0, 0, 3.08), 20, 3)
    rng = np.random.default_rng(4)
    for x, y, a in ((-3.8, 1.2, 10), (3.6, -1.1, 190), (-2.2, -1.4, 170), (2.6, 1.4, -8)):
        rbox(k("screen"), (0.9, 0.65, 0.05), (x, y, 3.05), 0.06, turn=rot(z=a))
        k("beam").box((0.5, 0.06, 0.02), (x, y + rng.uniform(-0.1, 0.1), 3.09), rot(z=a), (0.6, 0.9, 1))
    return k.parts


@kind("StudioShelf", view=(0.5, 1.5, 0.35))
def shelf():
    """Étagère à trophées, contre un mur : 16 x 9, trois niveaux, coupes et niches allumées."""
    k = Kit("StudioShelf")
    rbox(k("white"), (16, 0.3, 9), (0, -0.7, 4.5), 0.14)
    for x in (-7.9, 7.9):
        rbox(k("white"), (0.3, 1.7, 9), (x, 0, 4.5), 0.12)
    for z in (0.3, 3.2, 6.1, 8.9):
        rbox(k("white"), (16, 1.7, 0.25), (0, 0, z), 0.12)
        if z > 1:
            k("neon").box((15.4, 0.08, 0.08), (0, -0.45, z - 0.18))
    cup = [(0.42, 0), (0.42, 0.12), (0.12, 0.25), (0.1, 0.55), (0.4, 0.8), (0.52, 1.35), (0.46, 1.35), (0.3, 0.9)]
    for i, x in enumerate((-6.2, -3.1, 0, 3.1, 6.2)):
        lathe(k("copper"), [(r * 1.25, z * 1.25) for r, z in cup], 11, (x, 0.05, 0.43), color=(1, 0.9 + 0.02 * i, 0.85))
    for x, s in ((-5.2, 1), (0, 1.25), (5.2, 1)):
        lathe(k("crystal"), [(0, 0), (0.42 * s, 0.7 * s), (0.3 * s, 1.4 * s), (0, 1.8 * s)], 6, (x, 0.1, 3.35))
    return k.parts


# ===================================================================== coque

@kind("RoomRib", budget=1500, view=(0.6, 1.5, 0.3))
def rib():
    """Arche blanche d'un mur à l'autre (61 x 27), ligne de lumière dessous."""
    k = Kit("RoomRib")
    t = np.linspace(0, math.pi, 41)
    n = 3.4
    c, s = np.cos(t), np.sin(t)
    x, z = 30.4 * np.sign(c) * np.abs(c) ** (2 / n), 27.1 * np.abs(s) ** (2 / n)
    path = np.column_stack([x, 0 * t, z])
    b = Build()
    w = 0.55 + 0.35 * np.abs(c) ** 2
    b.tube(path, w, 8, up=(0, 1, 0))
    put(k("white"), b)
    k("neon").tube(np.column_stack([x * 0.975, 0 * t, z * 0.965]), 0.12, 5, up=(0, 1, 0))
    return k.parts


@kind("RoomRing", budget=2500, view=(0.6, 1.3, -0.6))
def ring():
    """Anneau de plafond, suspendu (z = 0 au centre de l'anneau)."""
    k = Kit("RoomRing")
    torus(k("white"), 7.2, 0.42, seg=64, sides=8, squash=0.6)
    torus(k("neon"), 6.75, 0.13, (0, 0, -0.12), 56, 5)
    for i in range(3):
        a = i * TAU / 3
        k("metal").tube([(7.2 * math.cos(a), 7.2 * math.sin(a), 0.2), (5.8 * math.cos(a), 5.8 * math.sin(a), 3.4)], 0.06, 5)
    return k.parts


@kind("HeartPlinth", budget=2500, view=(0.6, 1.3, 0.6))
def plinth():
    """Socle de la pièce centrale : rayon 4,4, dessus à z = 2."""
    k = Kit("HeartPlinth")
    lathe(k("white"), [(4.4, 0), (4.45, 0.12), (4.2, 0.5), (3.4, 0.7), (3.1, 1.1), (3.3, 1.6), (3.7, 1.85), (3.65, 2.0)], 56)
    torus(k("neon"), 4.25, 0.07, (0, 0, 0.52), 56, 4)
    torus(k("neon"), 3.35, 0.06, (0, 0, 2.0), 48, 4)
    lathe(k("dark"), [(3.2, 0), (3.2, 0.05)], 40, (0, 0, 1.99))
    for i in range(12):
        a = i * 30
        k("metal").box((0.5, 0.12, 0.5), rot(z=a) @ np.array((0, 3.12, 1.2)), rot(z=a))
    return k.parts


@kind("ServerGlass", budget=2500, view=(1.4, 0.9, 0.6))
def server_glass():
    """Vitrage de la salle serveur (centre du sol de la salle) : côté allée x = 6,5 avec passage de 6, et avant."""
    k = Kit("ServerGlass")
    H = 12.6

    def pane(x0, y0, x1, y1):
        d = np.array((x1 - x0, y1 - y0))
        L = np.linalg.norm(d)
        a = rot(z=math.degrees(math.atan2(d[1], d[0])))
        mid = ((x0 + x1) / 2, (y0 + y1) / 2)
        rbox(k("clear"), (L, 0.14, H - 0.7), (*mid, H / 2 + 0.05), 0.05, turn=a, corner=1)
        rbox(k("white"), (L + 0.3, 0.6, 0.4), (*mid, 0.2), 0.15, turn=a)
        rbox(k("white"), (L + 0.3, 0.6, 0.5), (*mid, H - 0.25), 0.15, turn=a)
        rbox(k("neon"), (L - 0.4, 0.1, 0.08), (*mid, 0.44), 0.03, turn=a, corner=1)

    def post(x, y):
        rbox(k("white"), (0.5, 0.5, H), (x, y, H / 2), 0.2)

    # Roblox z = -y : l'avant de la salle est y = +10,5, le passage est tout près (z -9 à -3)
    pane(6.5, -10.3, 6.5, -3.9)
    pane(6.5, -3.9, 6.5, 2.9)
    pane(6.5, 9.1, 6.5, 10.3)
    pane(-6.3, 10.4, 0.1, 10.4)
    pane(0.1, 10.4, 6.4, 10.4)
    for p in ((6.5, -10.3), (6.5, -3.7), (6.5, 2.9), (6.5, 9.1), (6.5, 10.4), (0.1, 10.4)):
        post(*p)
    t = np.linspace(0, math.pi, 13)  # arche du passage
    k("white").tube(np.column_stack([np.full(13, 6.5), 6 + 3.0 * np.cos(t), 9.2 + 2.6 * np.sin(t)]), 0.28, 6, up=(1, 0, 0))
    k("neon").tube(np.column_stack([np.full(13, 6.72), 6 + 2.75 * np.cos(t), 9.1 + 2.4 * np.sin(t)]), 0.07, 4, up=(1, 0, 0))
    rbox(k("white"), (0.6, 6.4, 0.5), (6.5, 6, H - 0.25), 0.15)
    return k.parts


# ===================================================================== pièces centrales (sur le socle, rayon 4)

def core(name, **shot):
    return kind(name, budget=6000, **{"view": (0.7, 1.4, 0.45), "fill": 1.15, **shot})


@core("CoreNovaForge")
def nova():
    k = Kit("CoreNovaForge")
    lathe(k("copper"), [(1.0, 0), (1.1, 0.2), (0.5, 0.5), (0.6, 1.0), (1.8, 1.6), (2.7, 2.6), (3.0, 3.5), (2.8, 3.5),
                        (2.5, 2.7), (1.6, 1.9), (0.3, 1.5)], 40)
    for i in range(3):
        a = i * TAU / 3
        c, s = math.cos(a), math.sin(a)
        k("copper").tube([(3.3 * c, 3.3 * s, 0), (2.9 * c, 2.9 * s, 1.2), (3.2 * c, 3.2 * s, 2.9), (2.95 * c, 2.95 * s, 3.6)],
                         [0.3, 0.2, 0.2, 0.12], 7)
    lathe(k("beam"), [(2.35, 0), (0.0, 0.25)], 28, (0, 0, 2.7), color=(1, 0.42, 0.12))
    # étoile : noyau agité et pointes de plasma
    k("pulse_beam").ico((0, 0, 5.6), 1.35, 3, (1, 0.72, 0.3), noise=0.09, seed=3)
    rng = np.random.default_rng(6)
    for i in range(11):
        d = rng.normal(size=3)
        d /= np.linalg.norm(d)
        k("pulse_beam").tube([np.array((0, 0, 5.6)) + d * r for r in (1.2, 1.7, 2.25)], [0.3, 0.16, 0.02], 5, color=(1, 0.5, 0.15))
    lathe(k("clear"), [(2.75, 0), (3.0, 1.2), (2.75, 2.6), (1.9, 3.7), (0.9, 4.2)], 32, (0, 0, 3.5))
    torus(k("copper"), 0.95, 0.16, (0, 0, 7.7), 28, 6)
    torus(k("spin1_copper"), 3.35, 0.1, (0, 0, 5.6), 48, 5, rot(x=24))
    torus(k("spin2_copper"), 3.65, 0.08, (0, 0, 5.6), 48, 5, rot(x=-35, y=15))
    for i in range(8):
        a = i * TAU / 8
        k("spin1_beam").ico(rot(x=24) @ np.array((3.35 * math.cos(a), 3.35 * math.sin(a), 0)) + (0, 0, 5.6), 0.17, 1, (1, 0.7, 0.3))
    return k.parts


@core("CorePixelHorizon", view=(0.35, 1.5, 0.25))
def pixel():
    k = Kit("CorePixelHorizon")
    p = 0.5
    stops = np.array([(1, 0.35, 0.6), (1, 0.55, 0.4), (1, 0.85, 0.35)])
    for i in range(-7, 8):  # soleil : disque de pixels, rayé en bas
        for j in range(-7, 8):
            if i * i + j * j > 52 or (j < 0 and j % 3 == 0):
                continue
            t = (j + 7) / 14 * 2
            c = stops[int(min(t, 1.999))] * (1 - t % 1) + stops[min(int(t) + 1, 2)] * (t % 1)
            d = 0.9 if i * i + j * j < 25 else 0.55
            k("float1_beam").box((p * 0.94, d, p * 0.94), (i * p, 0, 6.0 + j * p), color=np.round(c * 5) / 5)
    rng = np.random.default_rng(1)
    for ring_, (r, base) in enumerate(((3.4, 0.6), (2.5, 1.3), (1.6, 1.7))):  # collines de cubes devant et derrière
        n = int(TAU * r / 0.72)
        for i in range(n):
            a = i * TAU / n
            h = base * (0.55 + 0.45 * math.sin(3 * a + ring_)) + rng.choice([0.25, 0.5, 0.75])
            h = round(h / 0.25) * 0.25
            shade = (0.75, 0.55, 1) if i % 2 else (0.5, 0.42, 0.85)
            k("white").box((0.68, 0.68, h), (round(r * math.cos(a) / 0.35) * 0.35, round(r * math.sin(a) / 0.35) * 0.35, h / 2), color=shade)
    for x, y, z, w in ((-3.2, 0.9, 4.6, 4), (2.9, -0.9, 7.6, 3), (3.0, 1.1, 5.4, 3), (-2.9, -0.8, 8.3, 3)):
        for i in range(w):
            k("float2_white").box((0.46, 0.46, 0.46), (x + (i - w / 2) * 0.48, y, z))
            if 0 < i < w - 1:
                k("float2_white").box((0.46, 0.46, 0.46), (x + (i - w / 2) * 0.48, y, z + 0.48))
    return k.parts


@core("CoreQuantumBricks")
def bricks():
    k = Kit("CoreQuantumBricks")
    lathe(k("metal"), [(2.2, 0), (2.2, 0.3), (0.6, 0.6), (0.35, 1.2)], 6)
    s, gap = 1.3, 1.62
    for x in (-1, 0, 1):
        for y in (-1, 0, 1):
            for z in (-1, 0, 1):
                far = abs(x) + abs(y) + abs(z)
                if far == 0:
                    continue
                out = 1 + 0.12 * (far - 1)
                at = np.array((x, y, z)) * gap * out + (0, 0, 5.2)
                name = f"float{(x + 2 * y + 3 * z) % 4 + 1}_"
                tone = [(0.45, 0.85, 0.6), (0.85, 0.95, 0.9), (0.3, 0.62, 0.5), (0.65, 0.9, 0.75)][(x * 5 + y * 3 + z) % 4]
                rbox(k(name + "white"), (s, s, s), at, 0.16, color=tone, corner=1)
                if far == 1:  # face en creux allumée
                    d = np.array((x, y, z))
                    size = np.where(d != 0, 0.06, 0.7)
                    k(name + "neon").box(size, at + d * (s / 2 + 0.02))
    k("pulse_neon").box((1.15, 1.15, 1.15), (0, 0, 5.2))
    return {n: turn_about(b, (0, 0, 5.2), rot(x=35.26) @ rot(z=45)) if "metal" not in n else b for n, b in k.parts.items()}


def turn_about(b, c, r):
    out = Build()
    v = (np.asarray(b.v) - c) @ r.T + c
    out.add(v, b.f, np.array(b.c))
    return out


@core("CoreNeonArcade", view=(0.45, 1.5, 0.45))
def pad():
    k = Kit("CoreNeonArcade")
    lathe(k("dark"), [(1.7, 0), (1.5, 0.3), (0.4, 0.7), (0.3, 2.6)], 24)
    b = {n: Build() for n in ("white", "dark", "neon", "beam", "metal")}
    # corps : contour de manette, gonflé
    t = np.arange(48) * TAU / 48
    x = 3.7 * np.cos(t) * (1 + 0.05 * np.cos(2 * t))
    y = 1.55 * np.sin(t) + 0.35 * np.cos(2 * t) - 0.35
    o = np.column_stack([x, y])
    loft(b["white"], [np.column_stack([o * s_, np.full(48, z)]) for s_, z in
                      ((0.7, -0.62), (0.92, -0.42), (1, -0.05), (0.95, 0.32), (0.8, 0.5))])
    for s in (-1, 1):  # poignées
        b["white"].tube([(s * 2.6, -0.4, 0), (s * 3.25, -1.6, -0.15), (s * 3.45, -2.9, -0.45), (s * 3.3, -3.4, -0.6)],
                        [0.85, 0.9, 0.72, 0.4], 12)
        cyl(b["dark"], 0.72, 0.16, (s * 1.25, -0.95, 0.44), 24)
        torus(b["neon"], 0.74, 0.06, (s * 1.25, -0.95, 0.6), 28, 5)
        cyl(b["metal"], 0.2, 0.5, (s * 1.25, -0.95, 0.5), 12)
        lathe(b["dark"], [(0.45, 0), (0.55, 0.12), (0.5, 0.26), (0.3, 0.2)], 20, (s * 1.25, -0.95, 0.95))
        rbox(b["dark"], (1.5, 0.5, 0.4), (s * 2.3, 1.25, 0.1), 0.2, turn=rot(z=-s * 14))
    for w, h in ((1.15, 0.38), (0.38, 1.15)):
        rbox(b["dark"], (w, h, 0.24), (-2.45, 0.25, 0.58), 0.08)
    for i, c in enumerate(((1, 0.35, 0.6), (0.35, 0.85, 1), (1, 0.8, 0.3), (0.45, 1, 0.6))):
        a = i * TAU / 4
        cyl(b["beam"], 0.25, 0.24, (2.45 + 0.52 * math.cos(a), 0.25 + 0.52 * math.sin(a), 0.42), 16, color=c, bevel=0.05)
    rbox(b["dark"], (1.5, 0.8, 0.1), (0, 0.45, 0.52), 0.15)
    rbox(b["neon"], (1.0, 0.1, 0.06), (0, 0.45, 0.6), 0.04)
    ring3 = np.column_stack([o * 1.005, np.full(48, -0.06)])
    b["neon"].tube(ring3, 0.07, 5, closed=True, up=(0, 0, 1))
    for n, src in b.items():
        put(k("float1_" + n), src, (0, 0, 5.4), rot(x=-52) @ rot(z=180))
    # pièces lumineuses qui tournent autour
    for i in range(6):
        a = i * TAU / 6
        cyl(k("spin1_beam"), 0.34, 0.12, (3.7 * math.cos(a), 3.7 * math.sin(a), 2.0 + 0.5 * (i % 2)), 14,
            rot(z=math.degrees(a)) @ rot(y=90), (1, 0.8, 0.35))
    return k.parts


@core("CoreSkylineGames")
def skyline():
    k = Kit("CoreSkylineGames")
    a = np.arange(28) * TAU / 28
    rng = np.random.default_rng(12)
    rows = []
    for r, z in ((0.1, 1.2), (0.8, 1.9), (1.7, 2.6), (2.7, 3.2), (3.5, 3.6)):  # île : roche dessous
        rr = r * (1 + rng.uniform(-0.12, 0.12, 28))
        rows.append(np.column_stack([rr * np.cos(a), rr * np.sin(a), z + rng.uniform(-0.12, 0.12, 28)]))
    rows.append(np.column_stack([3.6 * np.cos(a), 3.6 * np.sin(a), np.full(28, 3.8)]))
    loft(k("float1_rock"), rows)
    lathe(k("float1_white"), [(3.7, 0), (3.75, 0.1), (3.6, 0.2)], 40, (0, 0, 3.75))
    torus(k("float1_green"), 3.15, 0.22, (0, 0, 3.96), 40, 5, squash=0.6)
    spots = [(0, 0, 4.6, 0.62)]
    for i in range(6):
        b = i * TAU / 6 + 0.2
        spots.append((1.35 * math.cos(b), 1.35 * math.sin(b), rng.uniform(2.2, 3.4), 0.42))
    for i in range(11):
        b = i * TAU / 11
        spots.append((2.4 * math.cos(b), 2.4 * math.sin(b), rng.uniform(0.9, 1.9), 0.34))
    for i, (x, y, h, r) in enumerate(spots):
        z0, twist = 3.94, 60 if i % 3 == 0 else 0
        n = 6 if i % 2 else 4
        ring_ = np.arange(n) * TAU / n + 0.4
        steps = 5
        rows = []
        for j in range(steps + 1):
            t = j / steps
            q = r * (1 - 0.35 * t)
            ph = ring_ + math.radians(twist * t)
            rows.append(np.column_stack([x + q * np.cos(ph), y + q * np.sin(ph), np.full(n, z0 + h * t)]))
        loft(k("float1_glass"), rows)
        for j in range(1, steps + 1):
            t = j / steps - 0.1
            q = r * (1 - 0.35 * t) * 1.06
            ph = ring_ + math.radians(twist * t)
            k("float1_neon").tube(np.column_stack([x + q * np.cos(ph), y + q * np.sin(ph), np.full(n, z0 + h * t)]), 0.03, 3,
                                  closed=True, up=(0, 0, 1))
        k("float1_white").tube([(x, y, z0 + h), (x, y, z0 + h * 1.18)], [0.06, 0.01], 4)
    for i in range(4):  # petits véhicules
        b = i * TAU / 4
        rbox(k("spin1_beam"), (0.5, 0.18, 0.14), (3.0 * math.cos(b), 3.0 * math.sin(b), 5.6 + 0.7 * (i % 2)), 0.06,
             turn=rot(z=math.degrees(b) + 90), color=(1, 0.8, 0.5) if i % 2 else (0.6, 0.85, 1), corner=1)
    for i in range(3):
        k("spin2_white").ico((3.6 * math.cos(i * 2.1), 3.6 * math.sin(i * 2.1), 6.6 + 0.6 * i), 0.4, 1, scale=(1.5, 0.8, 0.55))
        k("spin2_white").ico((3.6 * math.cos(i * 2.1) + 0.4, 3.6 * math.sin(i * 2.1), 6.8 + 0.6 * i), 0.3, 1)
    cyl(k("neon"), 0.12, 1.6, (0, 0, 0), 8)
    return k.parts


@core("CoreByteTitans", view=(0.5, 1.5, 0.3))
def titan():
    k = Kit("CoreByteTitans")
    w, m, d = k("white"), k("metal"), k("dark")
    rbox(m, (5.2, 2.6, 0.7), (0, 0, 0.35), 0.4)
    # torse et épaules
    loft(w, [np.column_stack([superellipse(a, b, 3, 24), np.full(24, z)]) for a, b, z in
             ((1.6, 1.0, 0.7), (2.1, 1.3, 1.6), (2.7, 1.45, 2.8), (2.4, 1.25, 3.4), (1.2, 0.9, 3.8))])
    for s in (-1, 1):
        w.ico((s * 3.0, 0, 2.9), 1.15, 2, scale=(0.95, 1, 0.95))
        torus(k("neon"), 0.75, 0.07, (s * 3.75, 0, 2.9), 24, 5, rot(y=90))
        cyl(m, 0.65, 0.35, (s * 3.75 - (0.0 if s > 0 else 0.35), 0, 2.9), 20, rot(y=90))
        rbox(m, (1.0, 1.1, 1.5), (s * 3.05, 0, 1.45), 0.3)
        for i in range(3):
            rbox(d, (0.9, 0.12, 0.1), (s * 1.15, 1.36, 1.7 + i * 0.3), 0.04, turn=rot(y=-s * 14))
        m.tube([(s * 0.9, -0.6, 3.5), (s * 0.95, -0.7, 4.3), (s * 0.65, -0.5, 5.0)], 0.16, 7)
    lathe(k("neon"), [(0.42, 0), (0.42, 0.1)], 6, (0, 1.42, 2.55), turn=FRONT)
    torus(m, 0.58, 0.1, (0, 1.45, 2.55), 6, 5, FRONT)
    for z in (3.85, 4.1, 4.35):
        torus(d, 0.72, 0.15, (0, 0, z), 20, 6)
    # tête, posée sur un cou mobile
    loft(w, [np.column_stack([superellipse(a, b, 3.2, 24) + (0, y), np.full(24, z)]) for a, b, y, z in
             ((0.9, 0.85, 0.15, 4.5), (1.3, 1.2, 0.1, 4.9), (1.5, 1.35, 0, 5.8), (1.45, 1.3, -0.05, 6.8), (1.1, 1.0, -0.1, 7.4),
              (0.5, 0.5, -0.1, 7.6))])
    rbox(d, (2.3, 0.5, 0.85), (0, 1.16, 6.15), 0.2)
    k("pulse_neon").tube([(x, 1.47 - 0.05 * x * x, 6.15) for x in np.linspace(-0.95, 0.95, 7)], 0.13, 6)
    rbox(m, (1.1, 0.4, 0.55), (0, 1.12, 5.15), 0.15)
    for i in range(4):
        d.box((0.08, 0.06, 0.4), (-0.33 + i * 0.22, 1.34, 5.15))
    for s in (-1, 1):
        cyl(m, 0.5, 0.35, (s * 1.5 - (0 if s > 0 else 0.35), 0, 6.0), 18, rot(y=90))
        m.tube([(s * 1.75, 0, 6.2), (s * 1.9, -0.2, 7.3), (s * 1.75, -0.4, 8.5)], [0.14, 0.1, 0.04], 6)
        k("neon").ico((s * 1.75, -0.4, 8.55), 0.13, 1)
    loft(m, [np.column_stack([np.full(5, x), np.array([(1.2, 6.9), (0.5, 7.9), (-0.9, 8.0), (-1.3, 7.0), (0, 7.2)])]) for x in (-0.14, 0.14)])
    for x in (-2.3, -1.6, 1.6, 2.3):
        m.ico((x, 1.3, 0.45), 0.12, 1)
    return k.parts


@core("CoreEchoLabs")
def echo():
    k = Kit("CoreEchoLabs")
    lathe(k("dark"), [(1.5, 0), (1.3, 0.4), (0.5, 0.7), (0.5, 0.9)], 28)
    n = 13
    for i in range(n):  # onde figée : le rayon suit une forme d'onde
        t = i / (n - 1)
        r = 0.7 + 2.7 * math.sin(math.pi * t) ** 1.2 * (0.55 + 0.45 * abs(math.cos(4.5 * math.pi * t)))
        z = 1.4 + 7.2 * t
        glow = i % 3 == 1
        torus(k(f"float{i % 4 + 1}_" + ("neon" if glow else "white")), r, 0.075 if glow else 0.13, (0, 0, z), 40, 5)
    k("pulse_neon").ico((0, 0, 5.0), 0.75, 2)
    for i in range(3):
        a = i * TAU / 3
        k("metal").tube([(0.45 * math.cos(a), 0.45 * math.sin(a), 0.8), (0.45 * math.cos(a), 0.45 * math.sin(a), 8.8)], 0.05, 5)
    lathe(k("dark"), [(0.55, 0), (0.6, 0.15), (0.2, 0.35)], 20, (0, 0, 8.75))
    return k.parts


def petal_grid(L, W, a0, a1, cup, nu=5, nv=9):
    v = np.linspace(0, 1, nv)
    ang = np.radians(a0 + (a1 - a0) * v)
    y = np.concatenate([[0], np.cumsum(np.cos(ang[1:]) * L / (nv - 1))])
    z = np.concatenate([[0], np.cumsum(np.sin(ang[1:]) * L / (nv - 1))])
    w = W * np.sin(np.pi * np.clip(v * 0.94 + 0.05, 0, 1)) ** 0.7
    u = np.linspace(-1, 1, nu)
    return np.array([[(x * w[j] / 2, y[j] - cup * x * x * w[j] * math.sin(ang[j]) * -0.5, z[j] + cup * x * x * w[j] * math.cos(ang[j]) * 0.5)
                      for j in range(nv)] for x in u])


@core("CoreLumenWorks")
def flower():
    k = Kit("CoreLumenWorks")
    lathe(k("copper"), [(1.6, 0), (1.4, 0.25), (0.35, 0.7), (0.25, 2.4), (0.6, 3.1), (0.9, 3.4)], 24)
    for i in range(3):
        a = i * 120 + 20
        P = petal_grid(2.4, 1.1, 60, -10, 0.3, 5, 8)
        b = Build()
        b.shell(P, 0.07)
        put(k("green"), b, (0, 0, 0.9), rot(z=a))
    for layer, (n, L, W, a0, a1, z, name) in enumerate((
        (8, 4.0, 2.0, 5, 55, 3.2, "white"), (8, 3.7, 1.8, 35, 78, 3.3, "spin1_white"), (6, 3.2, 1.5, 60, 98, 3.4, "float1_white"))):
        P = petal_grid(L, W, a0, a1, 0.35)
        for i in range(n):
            b, line = Build(), Build()
            shade = np.repeat(np.linspace(0, 1, 9)[None, :, None], 5, 0)
            col = np.array((1, 0.98, 0.94)) * (1 - shade) + np.array((1, 0.78, 0.42)) * shade
            b.shell(P, 0.08, color=col.reshape(-1, 3))
            r = rot(z=i * 360 / n + layer * 22)
            put(k(name), b, r @ np.array((0, 0.45, 0)) + (0, 0, z), r)
            if layer < 2:
                line.tube(P[2] + (0, 0, 0.09), 0.035, 3)
                put(k(name.replace("white", "beam")), line, r @ np.array((0, 0.45, 0)) + (0, 0, z), r)
    k("pulse_beam").ico((0, 0, 5.0), 0.72, 2, (1, 0.86, 0.5))
    for i in range(9):
        a = i * TAU / 9
        k("beam").tube([(0.3 * math.cos(a), 0.3 * math.sin(a), 3.5), (0.75 * math.cos(a), 0.75 * math.sin(a), 6.3)], 0.03, 3, color=(1, 0.8, 0.4))
        k("beam").ico((0.75 * math.cos(a), 0.75 * math.sin(a), 6.35), 0.1, 1, (1, 0.85, 0.5))
    return k.parts


@core("CoreOrbitStudio")
def orbit():
    k = Kit("CoreOrbitStudio")
    lathe(k("metal"), [(1.5, 0), (1.4, 0.3), (0.3, 0.6), (0.18, 3.8)], 24)
    c = np.array((0, 0, 5.0))
    k("pulse_beam").ico(c, 1.05, 3, (1, 0.82, 0.42), noise=0.02)
    tilt = [rot(x=10), rot(x=-14, y=8), rot(x=18, y=-10), rot(x=-6, y=-16)]
    planets = [(1.7, 0.24, (0.95, 0.6, 0.4)), (2.35, 0.38, (0.4, 0.7, 1)), (3.1, 0.6, (0.95, 0.8, 0.55)), (3.8, 0.42, (0.6, 0.95, 0.85))]
    for i, ((R, r, col), T) in enumerate(zip(planets, tilt)):
        torus(k(f"spin{i + 1}_metal"), R, 0.035, c, 56, 4, T)
        a = 1.3 + i * 2.2
        at = c + T @ np.array((R * math.cos(a), R * math.sin(a), 0))
        k(f"spin{i + 1}_white").ico(at, r, 2, col)
        if i == 2:
            for q, s in ((0.95, 0.05), (1.12, 0.03)):
                torus(k("spin3_beam"), q, s, at, 32, 4, rot(x=28), (1, 0.9, 0.7), squash=0.5)
        if i == 1:
            k("spin2_white").ico(at + (0.5, 0.2, 0.25), 0.1, 1)
        if i == 3:
            torus(k("spin4_beam"), 0.43, 0.04, at, 20, 4, rot(y=20), (0.6, 1, 0.9))
    rng = np.random.default_rng(9)
    for i in range(26):
        a = rng.uniform(0, TAU)
        k("spin3_rock").ico(c + tilt[2] @ np.array((rng.uniform(2.65, 2.85) * math.cos(a), rng.uniform(2.65, 2.85) * math.sin(a), rng.uniform(-0.08, 0.08))),
                            rng.uniform(0.04, 0.09), 1)
    return k.parts


@core("CoreVertexDynamics")
def vertex():
    k = Kit("CoreVertexDynamics")
    lathe(k("white"), [(2.0, 0), (1.3, 0.6), (0.2, 1.7)], 5)
    c = np.array((0, 0, 5.2))
    inner = Build()
    inner.ico((0, 0, 0), 1.45, 1)
    F, V = inner.f, np.array(inner.v)
    rng = np.random.default_rng(3)
    for f in F:  # chaque facette est une pyramide légèrement écartée, teintée
        q = V[list(f)]
        nrm = q.mean(0) / np.linalg.norm(q.mean(0))
        t = rng.uniform(0.55, 1)
        out = [p + nrm * 0.18 for p in q] + [nrm * 0.7, q.mean(0) + nrm * (0.18 + rng.uniform(0.05, 0.75))]
        k("spin1_crystal").add([c + p for p in out], [(0, 1, 4), (1, 2, 4), (2, 0, 4), (1, 0, 3), (2, 1, 3), (0, 2, 3)],
                               (1, 0.45 + 0.4 * t, 0.3 + 0.35 * t))
    k("pulse_beam").ico(c, 0.85, 1, (1, 0.62, 0.35))
    # icosaèdre en fil de métal : arêtes d'un solide de 20 faces
    phi = (1 + 5**0.5) / 2
    P = np.array([p for a in (-1, 1) for b in (-phi, phi) for p in ((0, a, b), (a, b, 0), (b, 0, a))])
    P = P / np.linalg.norm(P[0]) * 3.25
    for i in range(12):
        k("spin2_beam").ico(c + P[i], 0.15, 1, (1, 0.7, 0.45))
        for j in range(i):
            if np.linalg.norm(P[i] - P[j]) < 3.6:
                k("spin2_metal").tube([c + P[i], c + P[j]], 0.055, 4)
    for i in range(7):
        a = i * TAU / 7
        lathe(k(f"float{i % 2 + 1}_crystal"), [(0, 0), (0.2, 0.3), (0, 0.7)], 3,
              (3.5 * math.cos(a), 3.5 * math.sin(a), 1.0 + 0.6 * (i % 3)), color=(1, 0.7, 0.55), turn=rot(x=20 * i, y=13 * i))
    return k.parts


@core("CoreCyberNest")
def nest():
    k = Kit("CoreCyberNest")
    rng = np.random.default_rng(21)
    k("trunk").tube([(0, 0, 0), (0.25, 0.1, 1.0), (-0.1, 0, 2.2)], [0.9, 0.55, 0.7], 9)
    for i in range(5):
        a = i * TAU / 5 + 0.3
        k("trunk").tube([(0.1, 0, 1.4), (1.3 * math.cos(a), 1.3 * math.sin(a), 2.2), (2.6 * math.cos(a), 2.6 * math.sin(a), 3.6),
                         (3.2 * math.cos(a + 0.2), 3.2 * math.sin(a + 0.2), 5.0)], [0.4, 0.3, 0.2, 0.06], 6)
        k("trunk").tube([(0, 0, 0.5), (1.6 * math.cos(a + 0.5), 1.6 * math.sin(a + 0.5), 0.12)], [0.35, 0.08], 5)
    for i in range(34):  # brins tressés
        a0, span = rng.uniform(0, TAU), rng.uniform(1.6, 3.2)
        t = np.linspace(0, 1, 9)
        lvl = rng.uniform(0, 1)
        R = 1.75 + 1.0 * lvl + 0.16 * np.sin(t * 9 + i)
        z = 2.7 + 1.5 * lvl + 0.22 * np.sin(t * 7 + 2 * i)
        a = a0 + span * t
        name = "neon" if i % 7 == 3 else ("wood" if i % 2 else "trunk")
        k(name).tube(np.column_stack([R * np.cos(a), R * np.sin(a), z]), 0.045 if name == "neon" else rng.uniform(0.09, 0.15), 4)
    lathe(k("wood"), [(0.3, 2.3), (1.5, 2.6), (2.0, 3.1)], 20)
    prof = [(0, 0), (0.75, 0.25), (1.2, 0.95), (1.25, 1.6), (0.95, 2.5), (0.5, 3.1), (0, 3.35)]
    lathe(k("pulse_beam"), prof, 22, (0, 0, 2.9), color=(0.85, 0.65, 1))
    for i in range(4):  # veines de circuit sur l'œuf
        a = i * TAU / 4
        path = [((r + 0.03) * math.cos(a + 0.25 * j % 2), (r + 0.03) * math.sin(a + 0.25 * j % 2), z + 2.9) for j, (r, z) in enumerate(prof[1:-1])]
        k("metal").tube(path, 0.035, 4)
    for i in range(30):
        a, z = rng.uniform(0, TAU), rng.uniform(1.6, 5.2)
        r = 2.75 if z > 3.6 else 0.7 + (z - 1.6) * 0.95
        L, b = rng.uniform(0.45, 0.8), Build()
        b.shell(petal_grid(L, L * 0.55, 20, -25, 0.3, 3, 4), 0.03)
        put(k("green"), b, (r * math.cos(a), r * math.sin(a), z), rot(z=math.degrees(a) - 90 + rng.uniform(-40, 40)))
    return k.parts


@core("CorePrismInteractive", view=(0.25, 1.5, 0.35))
def prism():
    k = Kit("CorePrismInteractive")
    lathe(k("white"), [(1.9, 0), (1.7, 0.4), (0.5, 0.8), (0.4, 1.8)], 28)
    c = np.array((0, 0, 5.0))
    tri = np.array([(2.5 * math.cos(math.radians(a)), 2.5 * math.sin(math.radians(a))) for a in (90, 210, 330)])
    # prisme triangulaire couché : ses faces triangulaires regardent l'avant et l'arrière
    for scale, y, name in ((1, 1.0, "clear"), (0.6, 0.6, "crystal")):
        rows = [np.column_stack([tri[:, 0] * scale * e, np.full(3, yy), tri[:, 1] * scale * e]) + c
                for yy, e in ((-y, 0.94), (-y + 0.12, 1), (y - 0.12, 1), (y, 0.94))]
        loft(k(name), rows)
    for i in range(3):
        p, q = tri[i] * 1.03, tri[(i + 1) % 3] * 1.03
        for y in (-0.95, 0.95):
            k("metal").tube([c + (p[0], y, p[1]), c + (q[0], y, q[1])], 0.09, 6)
        k("metal").tube([c + (p[0], -0.95, p[1]), c + (p[0], 0.95, p[1])], 0.09, 6)
    k("metal").tube([(0, 0, 1.7), (0, 0, 3.7)], 0.16, 8)
    k("beam").tube([(-4.0, 0, 3.7), (-0.95, 0, 5.1)], 0.13, 6)
    rainbow = [(1, 0.25, 0.3), (1, 0.6, 0.2), (1, 0.95, 0.3), (0.35, 1, 0.5), (0.3, 0.75, 1), (0.65, 0.4, 1)]
    for i, col in enumerate(rainbow):
        z = 5.7 - i * 0.62
        k("beam").tube([(0.75, 0, 5.2), (4.0, 0, z)], [0.05, 0.2], 6, color=col)
    k("beam").tube([(-0.95, 0, 5.1), (0.75, 0, 5.2)], 0.05, 5)
    for i, col in enumerate(rainbow):
        a = i * TAU / 6
        lathe(k("spin1_crystal"), [(0, 0), (0.26, 0.4), (0, 1.0)], 4, (3.4 * math.cos(a), 3.4 * math.sin(a), 7.6), color=col)
    torus(k("spin1_beam"), 3.4, 0.03, (0, 0, 8.1), 48, 3)
    return k.parts


# ===================================================================== sortie

def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    shots = None
    if "--shots" in args:
        i = args.index("--shots")
        shots = os.path.abspath(args[i + 1])
        del args[i:i + 2]
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    heavy = []
    for name in args or list(KINDS):
        fn, budget, shot = KINDS[name]
        pieces = {n: b for n, b in fn().items() if b.v}
        orient(pieces)
        objs = [b.obj(n, smooth=n.rsplit("_", 1)[-1] not in FLAT, angle=42) for n, b in pieces.items()]
        tris = sum(len(p.vertices) - 2 for ob in objs for p in ob.data.polygons)
        if tris > budget:
            heavy.append(f"{name} : {tris} triangles (> {budget})")
            print("LOURD", heavy[-1], {ob.name: sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob in objs})
            continue
        export_kind(name, objs, OUT)
        if shots:
            for ob in objs:
                paint(ob)
            render(os.path.join(shots, name + ".jpg"), objs, **{"res": (560, 560), **shot})
    if heavy:
        raise RuntimeError("; ".join(heavy))


main()
