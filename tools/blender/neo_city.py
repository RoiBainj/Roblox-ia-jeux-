"""
Pièces de la refonte « Lotus » de Neo Developer City (voir docs/superpowers/specs/2026-12-23-…).

    blender -b --factory-startup -P tools/blender/neo_city.py -- [--shots dossier] [kind ...]

Écrit assets/meshes/neo/<kind>.fbx et assets/meshes/neo/neo_manifest.json.
Repère : z = 0 au sol (ou à l'attache), avant du modèle = +Y Blender = -Z Roblox.
"""

import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from neo_kit import (TAU, Build, export_kind, lerp, orient, paint, render, rounded_rect, smooth_curve,  # noqa: E402
                     superellipse)

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.environ.get("NEO_OUT") or os.path.join(ROOT, "assets", "meshes", "neo")  # NEO_OUT : aperçus sans toucher aux FBX du projet
KINDS = {}


def kind(name, **shot):
    def deco(fn):
        KINDS[name] = (fn, shot)
        return fn

    return deco


# ===================================================================== tours

def tower_parts(prefix, outline, floors, *, floor_h, seg, slab_out=0.9, slab_t=0.9, slab_every=1,
                win_p=0.45, seed=1, win_split=0.3, glass_rows=2, cap=True):
    """Tour générique : `outline(z)` -> contour (seg, 2). Renvoie glass, white (dalles), win, win2."""
    rng = np.random.default_rng(seed)
    H = floors * floor_h
    zs = np.linspace(0, H, floors * glass_rows + 1)
    rows = np.array([np.column_stack([outline(z), np.full(seg, z)]) for z in zs])
    glass = Build()
    shade = np.repeat(np.linspace(0.8, 1.1, len(zs)).clip(0, 1)[:, None], seg, 1)
    glass.grid(rows, close_v=True, color=np.repeat(shade[..., None], 3, 2).reshape(-1, 3))
    if cap:
        glass.add(rows[-1], [tuple(range(seg))])
    slabs = Build()
    for k in range(0, floors + 1, slab_every):
        z = k * floor_h
        o = outline(z)
        c = o.mean(0)
        d = o - c
        L = np.linalg.norm(d, axis=1, keepdims=True)
        slabs.band(o - d / L * 0.6, o + d / L * slab_out, z - slab_t / 2, z + slab_t / 2)
    warm, cold = Build(), Build()
    for k in range(floors):
        z0, z1 = k * floor_h + slab_t / 2 + 0.25, (k + 1) * floor_h - slab_t / 2 - 0.25
        a, b = outline(z0), outline(z1)
        ca, cb = a.mean(0), b.mean(0)

        def push(o, c):
            d = o - c
            return o + d / np.linalg.norm(d, axis=1, keepdims=True) * 0.22

        a, b = push(a, ca), push(b, cb)
        i = 0
        while i < seg:
            run = int(rng.integers(1, 5))
            if rng.random() < win_p:
                target = cold if rng.random() < win_split else warm
                tone = rng.uniform(0.6, 1.0)
                for s in range(i, min(i + run, seg)):
                    t = (s + 1) % seg
                    p = [(*a[s], z0), (*a[t], z0), (*b[t], z1), (*b[s], z1)]
                    # montant vertical : la baie s'arrête un peu avant le voisin
                    p[1] = lerp(p[0], p[1], 0.9)
                    p[2] = lerp(p[3], p[2], 0.9)
                    target.add(p, [(0, 1, 2, 3)], (tone, tone, tone))
            i += run
    return {prefix + "_glass": glass, prefix + "_white": slabs, prefix + "_win": warm, prefix + "_win2": cold}


@kind("NeoTower", view=(1, 1.4, 0.18), res=(700, 1100), fill=1.05)
def neo_tower():
    H, FL, SEG = 240.0, 32, 60
    prof = ([0, 0.04, 0.1, 0.2, 0.4, 0.6, 0.78, 0.92, 1], [45, 37, 31.5, 28.5, 28, 25.5, 20.5, 14.5, 9.5])
    twist = math.radians(165)

    def radius(z):
        return float(smooth_curve(*prof, z / H))

    def outline(z, off=0.0):
        t = np.arange(SEG) * TAU / SEG
        ph = twist * (z / H)
        r = radius(z) * (1 + 0.13 * np.cos(3 * (t - ph)) + 0.02 * np.cos(6 * (t - ph))) + off
        return np.stack([r * np.cos(t), r * np.sin(t)], 1)

    parts = tower_parts("neotower", outline, FL, floor_h=H / FL, seg=SEG, slab_out=1.1, slab_t=1.0, seed=7,
                        win_p=0.5)
    white, glow = parts["neotower_white"], Build()
    crown, zs = Build(), np.linspace(-1, H, 70)
    for k in range(6):
        lobe = k % 2 == 0
        a0 = k * TAU / 6
        path, tip = [], []
        for z in zs:
            a = a0 + twist * (max(z, 0) / H)
            r = radius(max(z, 0)) * (1 + (0.15 if lobe else -0.11)) + (0.9 if lobe else 1.4)
            path.append((r * math.cos(a), r * math.sin(a), z))
            tip.append(((r + 1.7) * math.cos(a), (r + 1.7) * math.sin(a), z))
        w = np.linspace(2.6, 1.3, len(zs)) if lobe else np.linspace(1.2, 0.7, len(zs))
        crown.tube(path, w, sides=6)
        if lobe:
            glow.tube(np.array(path) + (np.array(tip) - np.array(path)) * (w / 1.7)[:, None], 0.42, sides=4)
    # bouton de lotus au sommet : trois lames qui se rejoignent autour de la flèche
    for k in range(3):
        a0 = k * TAU / 3 + twist
        s = np.linspace(0, 1, 26)
        path = [((11.5 * math.cos(0.5 * math.pi * u) ** 0.8 + 0.6) * math.cos(a0 + u * 1.5),
                 (11.5 * math.cos(0.5 * math.pi * u) ** 0.8 + 0.6) * math.sin(a0 + u * 1.5), H - 2 + 46 * u) for u in s]
        crown.tube(path, np.linspace(1.5, 0.35, 26), sides=6)
        glow.tube([(p[0] * 1.09, p[1] * 1.09, p[2]) for p in path], 0.28, sides=4)
    crown.tube([(0, 0, H), (0, 0, H + 30), (0, 0, H + 62)], [1.6, 0.9, 0.15], sides=8)
    ring = [(13.5 * math.cos(a), 13.5 * math.sin(a), H + 14) for a in np.arange(48) * TAU / 48]
    glow.tube(ring, 0.5, sides=5, closed=True, up=(0, 0, 1))
    ring = [(7.5 * math.cos(a), 7.5 * math.sin(a), H + 30) for a in np.arange(36) * TAU / 36]
    glow.tube(ring, 0.35, sides=5, closed=True, up=(0, 0, 1))
    glow.ico((0, 0, H + 62), 1.6, 2)
    parts["neotower_frame_white"] = crown
    parts["neotower_glow"] = glow
    del white
    return parts


def petal(prefix, L, W, lift0, lift1, cup, tip_curl=0.0, nu=17, nv=22, thick=0.9):
    """Pétale : base à l'origine, s'étend vers +Y puis se redresse. Teinte rosée à la pointe."""
    v = np.linspace(0, 1, nv)
    ang = np.radians(lift0 + (lift1 - lift0) * v**1.3 + tip_curl * np.maximum(0, v - 0.75) * 4)
    ds = L / (nv - 1)
    y = np.concatenate([[0], np.cumsum(np.cos((ang[:-1] + ang[1:]) / 2) * ds)])
    z = np.concatenate([[0], np.cumsum(np.sin((ang[:-1] + ang[1:]) / 2) * ds)])
    width = W * (0.42 * (1 - v) ** 0.5 + np.sin(math.pi * np.clip(v, 0, 1) ** 0.82) ** 0.75 * 0.8)
    width = np.maximum(width * (1 - v**7), 0.05)
    u = np.linspace(-1, 1, nu)
    P = np.zeros((nu, nv, 3))
    col = np.zeros((nu, nv, 3))
    for i, uu in enumerate(u):
        c = cup * uu * uu * width * (0.35 + 0.65 * v)
        P[i, :, 0] = uu * width
        P[i, :, 1] = y - np.sin(ang) * c
        P[i, :, 2] = z + np.cos(ang) * c
        for j in range(nv):
            k = min(1.0, max(0.0, (v[j] - 0.35) / 0.65)) ** 1.6
            col[i, j] = lerp((1, 1, 1), (1.0, 0.66, 0.82), k * (0.75 + 0.25 * abs(uu)))
    body = Build()
    body.shell(P, thick, color=col.reshape(-1, 3))
    glow = Build()
    # liseré lumineux sur tout le bord, nervures sous le pétale
    edge = np.concatenate([P[0, 1:], P[-1, 1:][::-1][1:]])
    glow.tube(edge, 0.32, sides=5)
    from neo_kit import grid_normals

    N = grid_normals(P)
    for i in np.linspace(2, nu - 3, 5).round().astype(int) if nv > 8 else ():
        for side in (-1, 1):
            path = (P[i] + N[i] * side * (thick / 2 + 0.05))[1:-3]
            glow.tube(path, np.linspace(0.3, 0.1, len(path)), sides=4, squash=0.5)
    return {prefix + "_white": body, prefix + "_glow": glow}


@kind("PetalOuter", view=(1.2, 0.6, 0.6))
def petal_outer():
    return petal("petalouter", 82, 21, 2, 62, 0.34, tip_curl=16)


@kind("PetalInner", view=(1.2, 0.6, 0.4))
def petal_inner():
    return petal("petalinner", 66, 13, 34, 88, 0.42, tip_curl=-14)


# ===================================================================== couronnes des studios (toit)

@kind("CrownTwist", view=(1, 1.4, 0.35), res=(700, 900))
def crown_twist():
    SEG, FL, H = 48, 11, 62.0

    def outline(z):
        k = z / H
        o = superellipse(12.6 - 2.6 * k, 10.6 - 1.4 * k, 3.6, SEG)
        a = math.radians(100) * k
        c, s = math.cos(a), math.sin(a)
        return o @ np.array([[c, s], [-s, c]])

    parts = tower_parts("crowntwist", outline, FL, floor_h=H / FL, seg=SEG, slab_out=1.5, slab_t=1.1, seed=3)
    glow = Build()
    for z in (0.9, H + 0.8):
        o = outline(min(z, H))
        glow.tube([(x * 1.13, y * 1.13, z) for x, y in o], 0.25, sides=4, closed=True, up=(0, 0, 1))
    parts["crowntwist_glow"] = glow
    green = Build()
    rng = np.random.default_rng(4)
    for _ in range(16):
        a, r = rng.uniform(0, TAU), rng.uniform(0, 7)
        green.ico((r * math.cos(a), r * math.sin(a), H + 1.2), rng.uniform(1.1, 2.2), 1, noise=0.12, seed=int(a * 99),
                  color=lerp((0.7, 0.8, 0.6), (1, 1, 0.8), rng.random()))
    parts["crowntwist_green"] = green
    return parts


@kind("CrownCocoon", view=(1, 1.4, 0.3), res=(700, 900))
def crown_cocoon():
    SEG, FL, H = 48, 10, 56.0

    def rad(z):
        k = z / H
        return 12.5 * math.sin(math.pi * (0.2 + 0.74 * k)) ** 0.62

    def outline(z):
        t = np.arange(SEG) * TAU / SEG
        r = rad(z)
        return np.stack([r * np.cos(t), r * np.sin(t)], 1)

    parts = tower_parts("crowncocoon", outline, FL, floor_h=H / FL, seg=SEG, slab_out=0.5, slab_t=0.5, seed=5)
    grid = parts["crowncocoon_white"]
    zs = np.linspace(-0.5, H, 30)
    for k in range(12):
        for s in (-1, 1):
            path = []
            for z in zs:
                a = k * TAU / 12 + s * 1.5 * (z / H)
                r = rad(max(0, z)) + 0.7
                path.append((r * math.cos(a), r * math.sin(a), z))
            grid.tube(path, 0.36, sides=4)
    grid.tube([(0, 0, H - 1), (0, 0, H + 9), (0, 0, H + 20)], [1.4, 0.7, 0.12], sides=8)
    glow = Build()
    for z in (H * 0.33, H * 0.66, H + 0.6):
        r = rad(min(z, H)) + 1.15
        glow.tube([(r * math.cos(a), r * math.sin(a), z) for a in np.arange(48) * TAU / 48], 0.24, sides=4, closed=True,
                  up=(0, 0, 1))
    glow.ico((0, 0, H + 20), 0.9, 2)
    parts["crowncocoon_glow"] = glow
    return parts


def leaf_blob(b, center, radius, count, seed, *, leaf=1.0, squash=0.8, shade=0.45, tint=((0.74, 0.77, 0.7), (1, 1, 0.95))):
    """Touffe de feuilles : losanges pliés orientés vers l'extérieur, sombres au cœur et dessous."""
    rng = np.random.default_rng(seed)
    center = np.array(center, float)
    count, leaf = round(count * 0.68), leaf * 1.2  # moins de feuilles, plus larges : même volume
    k = np.arange(count) + 0.5
    phi, th = np.arccos(1 - 2 * k / count), math.pi * (1 + 5**0.5) * k + rng.uniform(0, 6)
    dirs = np.stack([np.cos(th) * np.sin(phi), np.sin(th) * np.sin(phi), np.cos(phi)], 1)
    dirs += rng.normal(0, 0.12, dirs.shape)
    dirs /= np.linalg.norm(dirs, axis=1, keepdims=True)
    for d in dirs:
        r = radius * rng.uniform(0.82, 1.06)
        p = center + d * np.array([r, r, r * squash])
        t = np.cross(d, rng.normal(size=3))
        t /= np.linalg.norm(t) + 1e-9
        s = np.cross(d, t)
        s = s * 0.95 + d * rng.uniform(-0.15, 0.55)
        w, h = leaf * rng.uniform(0.75, 1.2), leaf * rng.uniform(1.2, 1.9)
        v = [p - s * h * 0.5, p + t * w * 0.55 - d * 0.12 * leaf, p + s * h * 0.7, p - t * w * 0.55 - d * 0.12 * leaf]
        up = 0.5 + 0.5 * d[2]
        tone = (shade + (1 - shade) * up) * rng.uniform(0.86, 1.08)
        c = np.clip(np.array(lerp(tint[0], tint[1], rng.random() * 0.6 + 0.4 * up)) * tone, 0, 1)
        n = (d * 0.85 + np.array([0, 0, 0.35]))
        b.add(v, [(0, 1, 2), (0, 2, 3)], c, [n] * 4)
        b.add(v, [(2, 1, 0), (3, 2, 0)], c * 0.8, [n * [1, 1, 0.6]] * 4)


def limb(b, pts, r0, r1, sides=7, color=(1, 1, 1)):
    pts = np.array(pts, float)
    t = np.linspace(0, 1, 9)
    seg = np.linspace(0, 1, len(pts))
    path = np.stack([smooth_curve(seg, pts[:, k], t) for k in range(3)], 1)
    b.tube(path, np.linspace(r0, r1, 9), sides=sides, color=color)


@kind("TreeRound", view=(1, 1.4, 0.35))
def tree_round():
    trunk, leaves, core = Build(), Build(), Build()
    trunk.tube([(0, 0, -0.4), (0.05, 0, 0.5), (0.15, 0.1, 3), (0.1, 0.25, 6), (0, 0.2, 8.5)],
               [1.15, 0.72, 0.52, 0.45, 0.3], sides=8)
    blobs = [((0, 0.2, 11.4), 3.9), ((2.9, 0.6, 9.6), 2.7), ((-2.6, 1.4, 9.9), 2.8), ((0.4, -2.7, 9.5), 2.7),
             ((-0.6, 2.9, 10.6), 2.4), ((1.4, 0.2, 13.8), 2.3)]
    for i, (c, r) in enumerate(blobs):
        limb(trunk, [(0.1, 0.2, 5.6 + i * 0.25), (c[0] * 0.5, c[1] * 0.5, c[2] - 2.3), c], 0.32, 0.1, 5)
        core.ico(c, r * 0.8, 2, color=(0.5, 0.52, 0.47), scale=(1, 1, 0.8), noise=0.08, seed=i)
        leaf_blob(leaves, c, r, int(26 * r * r / 4 + 24), 11 + i, leaf=0.95)
    leaves.add(core.v, core.f, np.array(core.c))
    return {"treeround_trunk": trunk, "treeround_leaves": leaves}


@kind("TreeUmbrella", view=(1, 1.4, 0.25))
def tree_umbrella():
    trunk, leaves, core = Build(), Build(), Build()
    trunk.tube([(0, 0, -0.4), (0.1, 0, 0.6), (0.6, 0.1, 3.4), (0.3, 0.2, 6.4), (0, 0, 8.6)],
               [1.25, 0.75, 0.55, 0.5, 0.36], sides=8)
    for i in range(9):
        a = i * TAU / 8 if i < 8 else 0
        rr = 4.6 + (i % 2) * 0.9 if i < 8 else 0
        c = (rr * math.cos(a), rr * math.sin(a), 11.4 + (i % 3) * 0.55 if i < 8 else 13.0)
        r = 2.5 if i < 8 else 3.2
        limb(trunk, [(0.05, 0.05, 6.8), (c[0] * 0.45, c[1] * 0.45, 9.3), (c[0], c[1], c[2] - 0.4)], 0.34, 0.1, 5)
        core.ico(c, r * 0.8, 2 if i == 8 else 1, color=(0.5, 0.52, 0.47), scale=(1, 1, 0.45), noise=0.08, seed=i)
        leaf_blob(leaves, c, r, 58 if i < 8 else 80, 40 + i, leaf=0.95, squash=0.5)
    leaves.add(core.v, core.f, np.array(core.c))
    return {"treeumbrella_trunk": trunk, "treeumbrella_leaves": leaves}


@kind("TreePalm", view=(1, 1.4, 0.2))
def tree_palm():
    trunk, leaves = Build(), Build()
    n = 16
    z = np.linspace(-0.3, 13, n)
    x = 1.9 * np.maximum(z / 13, 0) ** 1.8
    rad = np.interp(z, [-0.3, 0.6, 2, 13], [1.0, 0.7, 0.5, 0.36]) * (1 + 0.07 * (np.arange(n) % 2))
    trunk.tube(np.stack([x, 0 * z, z], 1), rad, sides=8)
    top = np.array([x[-1], 0, 13.0])
    rng = np.random.default_rng(8)
    for i in range(13):
        a = i * TAU / 13 * 2.6 + rng.uniform(-0.1, 0.1)
        rise, L = (0.9, 6.6) if i < 5 else ((0.45, 7.6) if i < 9 else (0.05, 7))
        d = np.array([math.cos(a), math.sin(a), 0])
        s = np.array([-math.sin(a), math.cos(a), 0])
        t = np.linspace(0, 1, 15)
        spine = np.array([top + d * L * (u * (1 - 0.18 * u)) + np.array([0, 0, rise * L * u * 0.55 - 3.6 * u * u]) for u in t])
        leaves.tube(spine, np.linspace(0.13, 0.03, 15), sides=4, color=(0.7, 0.75, 0.4))
        for k in range(1, 14):
            w = 2.3 * math.sin(math.pi * (0.1 + 0.88 * k / 14)) ** 0.8
            for side in (-1, 1):
                p0, p1 = spine[k], spine[min(k + 1, 14)]
                tip = (p0 + p1) / 2 + s * side * w + d * w * 0.55 + np.array([0, 0, -w * 0.42])
                tone = rng.uniform(0.7, 1.0)
                nrm = [(0, 0, 1)] * 3
                leaves.add([p0, p1, tip], [(0, 1, 2) if side < 0 else (1, 0, 2)], (0.75 * tone, tone, 0.5 * tone), nrm)
                leaves.add([p0, p1, tip], [(1, 0, 2) if side < 0 else (0, 1, 2)], (0.5 * tone, 0.72 * tone, 0.36 * tone), nrm)
    for k in range(4):
        trunk.ico(top + np.array([0.5 * math.cos(k * 1.6), 0.5 * math.sin(k * 1.6), -0.45]), 0.38, 1, color=(0.75, 0.6, 0.4))
    return {"treepalm_trunk": trunk, "treepalm_leaves": leaves}


@kind("TreeSpire", view=(1, 1.4, 0.2))
def tree_spire():
    trunk, leaves, core = Build(), Build(), Build()
    trunk.tube([(0, 0, -0.4), (0, 0, 0.6), (0, 0, 4)], [0.8, 0.5, 0.4], sides=7)
    for i in range(7):
        k = i / 6
        r = 2.5 * math.sin(math.pi * (0.24 + 0.7 * k)) ** 0.9 + 0.3
        z = 3.2 + 12.2 * k
        core.ico((0, 0, z), r * 0.82, 1, color=(0.46, 0.5, 0.44), scale=(1, 1, 1.15), noise=0.06, seed=i)
        leaf_blob(leaves, (0, 0, z), r, int(14 * r * r / 2 + 22), 70 + i, leaf=0.72, squash=1.15,
                  tint=((0.5, 0.72, 0.42), (0.85, 1, 0.62)))
    leaves.add(core.v, core.f, np.array(core.c))
    return {"treespire_trunk": trunk, "treespire_leaves": leaves}


@kind("Flowers", view=(1, 1.4, 0.8))
def flowers():
    green, pet = Build(), Build()
    rng = np.random.default_rng(12)
    for i in range(30):
        a, r = rng.uniform(0, TAU), 3.0 * math.sqrt(rng.random())
        x, y, h = r * math.cos(a), r * math.sin(a), rng.uniform(0.7, 1.4)
        for _ in range(3):
            b = rng.uniform(0, TAU)
            d = np.array([math.cos(b), math.sin(b), 0])
            s = np.array([-d[1], d[0], 0]) * 0.11
            p = np.array([x, y, 0])
            tip = p + d * rng.uniform(0.35, 0.8) + np.array([0, 0, h * rng.uniform(0.6, 0.95)])
            t = rng.uniform(0.7, 1)
            for f in ((0, 1, 2), (1, 0, 2)):
                green.add([p - s, p + s, tip], [f], (0.8 * t, t, 0.55 * t), [(0, 0, 1)] * 3)
        lean = rng.normal(0, 0.12, 2)
        head = np.array([x + lean[0], y + lean[1], h])
        green.tube([(x, y, 0), tuple(head)], 0.035, sides=3, color=(0.7, 0.9, 0.5))
        hue = [(1, 0.55, 0.75), (1, 0.9, 0.55), (0.8, 0.65, 1), (1, 1, 1)][i % 4]
        for k in range(5):
            b = k * TAU / 5 + a
            d = np.array([math.cos(b), math.sin(b), 0])
            s = np.array([-d[1], d[0], 0])
            tip = head + d * 0.36 + np.array([0, 0, 0.13])
            m1, m2 = head + d * 0.2 + s * 0.13 + [0, 0, 0.05], head + d * 0.2 - s * 0.13 + [0, 0, 0.05]
            pet.add([head, m1, tip, m2], [(3, 2, 1, 0)], hue, [(0, 0, 1)] * 4)
            under = [q - np.array([0, 0, 0.01]) for q in (head, m1, tip, m2)]
            pet.add(under, [(0, 1, 2, 3)], np.array(hue) * 0.75, [(0, 0, 1)] * 4)
        c = head + [0, 0, 0.07]
        pet.add([c + [0.09, 0, 0], c + [0, 0.09, 0], c - [0.09, 0, 0], c - [0, 0.09, 0]], [(0, 1, 2, 3)], (1, 0.85, 0.3), [(0, 0, 1)] * 4)
    return {"flowers_green": green, "flowers_petals": pet}


@kind("CrownDiscs", view=(1, 1.4, 0.4), res=(800, 900))
def crown_discs():
    """Plateaux galets décalés, jardins suspendus sur les débords."""
    SEG = 44
    glass, white, warm, cold, glow, green = (Build() for _ in range(6))
    rng = np.random.default_rng(21)
    z = 0.0
    for k in range(7):
        a = k * 1.9
        r = 13.6 - k * 1.15
        off = np.array([math.cos(a), math.sin(a)]) * (2.6 if 0 < k < 6 else 0)
        o = superellipse(r, r * 0.8, 2.6, SEG) + off
        white.band(superellipse(2, 2, 2, SEG) + off * 0.4, o, z, z + 1.5, bevel=0.55)
        ring = superellipse(r - 0.1, r * 0.8 - 0.1, 2.6, SEG) + off
        glow.tube([(x, y, z + 0.02) for x, y in ring], 0.14, sides=4, closed=True, up=(0, 0, 1))
        if k == 6:
            break
        core = superellipse(r * 0.66, r * 0.54, 2.6, SEG) + off * 0.5
        glass.grid(np.array([np.column_stack([core, np.full(SEG, zz)]) for zz in (z + 1.4, z + 7.6)]), close_v=True)
        for i in range(0, SEG, 2):
            if rng.random() < 0.62:
                c = off * 0.5
                p = [c + (core[j % SEG] - c) * 1.012 for j in (i, i + 1, i + 2)]
                tone = rng.uniform(0.6, 1)
                tgt = cold if rng.random() < 0.25 else warm
                for q0, q1 in ((p[0], p[1]), (p[1], p[2])):
                    tgt.add([(*q0, z + 2), (*q1, z + 2), (*q1, z + 7), (*q0, z + 7)], [(0, 1, 2, 3)], (tone,) * 3)
        for i in range(0, SEG, 2):
            d = (o[i] - off) / np.linalg.norm(o[i] - off)
            p = o[i] - d * 1.5
            if np.linalg.norm(p - off * 0.5) > r * 0.72:
                green.ico((p[0], p[1], z + 1.75), rng.uniform(0.6, 1.25), 1, noise=0.15, seed=i + k * 50,
                          scale=(1, 1, 0.8), color=lerp((0.62, 0.78, 0.5), (1, 1, 0.72), rng.random()))
        z += 7.4
    for i in range(3):
        b = i * 2.1
        c = (3.6 * math.cos(b) + 0, 2.8 * math.sin(b), z + 4.4)
        limb(white, [(c[0] * 0.8, c[1] * 0.8, z + 1), c], 0.22, 0.14, 5, (0.5, 0.36, 0.26))
        leaf_blob(green, c, 2.1, 60, 500 + i, leaf=0.8)
        green.ico(c, 1.7, 1, color=(0.42, 0.55, 0.34), scale=(1, 1, 0.8))
    return {"crowndiscs_glass": glass, "crowndiscs_white": white, "crowndiscs_win": warm, "crowndiscs_win2": cold,
            "crowndiscs_glow": glow, "crowndiscs_green": green}


@kind("CrownSail", view=(1, 1.4, 0.3), res=(800, 1000))
def crown_sail():
    """Deux voiles nervurées autour d'un fût de verre."""
    SEG, FL, H = 40, 9, 46.0
    parts = tower_parts("crownsail", lambda z: superellipse(11 - 3.4 * z / H, 7.4 - 2.2 * z / H, 2.4, SEG), FL,
                        floor_h=H / FL, seg=SEG, slab_out=0.55, slab_t=0.55, seed=9, win_p=0.55)
    white, glow = parts["crownsail_white"], Build()
    for side, top in ((1, 72.0), (-1, 58.0)):
        nu, nv = 20, 26
        P = np.zeros((nu, nv, 3))
        for i, u in enumerate(np.linspace(0, 1, nu)):
            for j, v in enumerate(np.linspace(0, 1, nv)):
                a = math.radians(-58 + 112 * u) * (1 - 0.62 * v**1.5) + math.radians(26 - 34 * v)
                r = 1 + 0.16 * math.sin(math.pi * v)
                P[i, j] = (13.6 * r * math.sin(a) + 5.0 * v * v * side, side * 9.6 * r * math.cos(a) * (1 - 0.35 * v),
                           top * v ** 0.92)
        if side < 0:
            P = P[::-1]
        white.shell(P, 0.6)
        glow.tube(P[0], 0.26, sides=4)
        glow.tube(P[-1], 0.26, sides=4)
        for i in range(2, nu - 1, 3):
            white.tube(P[i] + np.array([0, side * 0.55, 0]), np.linspace(0.36, 0.14, nv), sides=4)
    parts["crownsail_glow"] = glow
    return parts


@kind("CrownHalo", view=(0.5, 1.5, 0.2), res=(900, 900))
def crown_halo():
    """Immeuble anneau posé sur la tranche, passerelle au centre."""
    glass, white, warm, cold, glow = (Build() for _ in range(5))
    rng = np.random.default_rng(31)
    NU, C, R = 72, 24.0, 18.5
    sec = superellipse(6.0, 7.4, 3.4, 20)  # (rayon, épaisseur)
    P = np.zeros((NU, 20, 3))
    for i in range(NU):
        a = i * TAU / NU
        k = 1 + 0.14 * math.sin(a)  # plus épais en haut
        for j, (dr, dy) in enumerate(sec):
            r = R + dr * k * 0.98
            P[i, j] = (r * math.cos(a), dy * (1 + 0.1 * math.cos(2 * a)), C + r * math.sin(a))
    glass.grid(P, close_u=True, close_v=True, flip=True)
    ctr = P.mean(1, keepdims=True)
    for i in range(0, NU, 3):  # nervures
        ring = ctr[i] + (P[i] - ctr[i]) * 1.075
        white.tube(ring, 0.42, sides=4, closed=True)
    for j in (3, 7, 13, 17):
        ring = ctr[:, 0] + (P[:, j] - ctr[:, 0]) * 1.08
        white.tube(ring, 0.5, sides=5, closed=True)
    for i in range(NU):
        for j in (4, 5, 14, 15, 9, 10, 19, 0):
            if i % 3 != 2 and rng.random() < 0.42:
                q = [P[i, j], P[(i + 1) % NU, j], P[(i + 1) % NU, (j + 1) % 20], P[i, (j + 1) % 20]]
                q = [c + (p - c) * 1.012 for p, c in zip(q, (ctr[i, 0], ctr[(i + 1) % NU, 0], ctr[(i + 1) % NU, 0], ctr[i, 0]))]
                tone = rng.uniform(0.6, 1)
                (cold if rng.random() < 0.3 else warm).add(q, [(3, 2, 1, 0)], (tone,) * 3)
    a = np.arange(64) * TAU / 64
    for y in (-3.4, 3.4):
        glow.tube(np.stack([11.6 * np.cos(a), np.full(64, y), C + 11.6 * np.sin(a)], 1), 0.28, sides=4, closed=True, up=(0, 1, 0))
    white.tube([(-12.6, 0, C - 1), (0, 0, C - 0.2), (12.6, 0, C - 1)], 1.5, sides=8, squash=0.35)
    glow.ico((0, 0, C + 3.4), 2.4, 2)
    for s in (-1, 1):  # appuis
        white.tube([(s * 15, 0, -0.5), (s * 14, 0, 3), (s * 12.5, 0, 7)], [3.4, 2.4, 1.8], sides=10)
    white.tube([(0, 0, -0.5), (0, 0, 1.6)], [9, 7], sides=24)
    return {"crownhalo_glass": glass, "crownhalo_white": white, "crownhalo_win": warm, "crownhalo_win2": cold,
            "crownhalo_glow": glow}


@kind("CrownHelix", view=(1, 1.4, 0.3), res=(700, 1000))
def crown_helix():
    SEG, FL, H = 32, 12, 62.0
    parts = tower_parts("crownhelix", lambda z: superellipse(7.6 - 2.2 * z / H, 7.6 - 2.2 * z / H, 2, SEG), FL,
                        floor_h=H / FL, seg=SEG, slab_out=0.4, slab_t=0.45, seed=13, win_p=0.6)
    white, glow, green = parts["crownhelix_white"], Build(), Build()
    rng = np.random.default_rng(6)
    n = 110
    for s in range(2):  # deux rampes jardin en double hélice
        t = np.linspace(0, 1, n)
        a = s * math.pi + t * TAU * 2.1
        ro, ri = 12.8 - 4.6 * t, 8.2 - 2.9 * t
        z = 0.6 + (H - 2) * t
        P = np.stack([np.stack([ri * np.cos(a), ri * np.sin(a), z + 0.2], 1),
                      np.stack([ro * np.cos(a), ro * np.sin(a), z - 0.3], 1),
                      np.stack([(ro + 0.3) * np.cos(a), (ro + 0.3) * np.sin(a), z + 1.5], 1)])
        white.shell(P.transpose(1, 0, 2), 0.5)
        glow.tube(np.stack([(ro + 0.35) * np.cos(a), (ro + 0.35) * np.sin(a), z + 1.6], 1), 0.2, sides=4)
        for i in range(2, n - 2, 2):
            r = (ro[i] * 0.72 + ri[i] * 0.28)
            green.ico((r * math.cos(a[i]), r * math.sin(a[i]), z[i] + 0.8), rng.uniform(0.7, 1.25), 1, noise=0.14,
                      seed=i + s * 200, scale=(1, 1, 0.8), color=lerp((0.62, 0.78, 0.5), (1, 1, 0.72), rng.random()))
    white.tube([(0, 0, H), (0, 0, H + 6), (0, 0, H + 16)], [2.4, 0.8, 0.12], sides=8)
    glow.ico((0, 0, H + 16), 0.8, 2)
    parts["crownhelix_glow"] = glow
    parts["crownhelix_green"] = green
    return parts


# ===================================================================== enveloppe des studios
# Bâtiment Roblox : x ±32, z -10 (façade) .. 34, H = 28. Ici : y de +10 (façade) à -34.

WRAP = (-37.0, -38.0, 37.0, 14.5, 15.0)  # contour extérieur : x0, y0, x1, y1, rayon


def wrap_base(prefix):
    x0, y0, x1, y1, r = WRAP
    outer = rounded_rect(x0, y0, x1, y1, r, 9, 8)
    # bord intérieur : le bâtiment lui-même, coins à peine arrondis, même nombre de points
    inner = np.stack([np.clip(outer[:, 0], -31.9, 31.9), np.clip(outer[:, 1], -33.9, 9.9)], 1)
    white, glow = Build(), Build()
    for z0, z1 in ((0.0, 0.9), (13.4, 14.6), (27.6, 29.2)):
        white.band(inner, outer, z0, z1, bevel=0.42)
    for z in (13.36, 27.56):
        ring = np.array([(x * 0.982, y * 0.982 - 0.2, z) for x, y in outer])
        glow.tube(ring, 0.16, sides=4, closed=True, up=(0, 0, 1))
    return outer, white, glow


def along(outer, n):
    """n points régulièrement espacés le long du contour, avec normales sortantes."""
    seg = np.roll(outer, -1, 0) - outer
    L = np.linalg.norm(seg, axis=1)
    s = np.concatenate([[0], np.cumsum(L)])
    out = []
    for k in range(n):
        d = (k + 0.5) * s[-1] / n
        i = min(len(outer) - 1, int(np.searchsorted(s, d) - 1))
        t = (d - s[i]) / L[i]
        tan = seg[i] / L[i]
        out.append((outer[i] + seg[i] * t, np.array([tan[1], -tan[0]]), d / s[-1]))
    return out


def door_free(p):
    return not (abs(p[0]) < 13 and p[1] > 5)


@kind("WrapWave", view=(1, 1.4, 0.45), res=(1100, 800))
def wrap_wave():
    """Lames verticales dont la profondeur ondule : la façade semble bouger quand on marche."""
    outer, white, glow = wrap_base("wrapwave")
    for p, nrm, u in along(outer, 104):
        if not door_free(p):
            continue
        for fl, (z0, z1) in enumerate(((0.9, 13.4), (14.6, 27.6))):
            zs = np.linspace(z0, z1, 5)
            tan = np.array([-nrm[1], nrm[0]])
            A, B = [], []
            for z in zs:
                d = 1.35 + 1.15 * math.sin(u * TAU * 7 + z * 0.21)
                q0 = p - nrm * (0.35 + d)
                q1 = p - nrm * 0.35
                A.append((*q0, z))
                B.append((*q1, z))
            A, B = np.array(A), np.array(B)
            t = np.array([*tan, 0]) * 0.17
            white.grid(np.array([A - t, B - t, B + t, A + t]), close_u=True, flip=True)
    return {"wrapwave_white": white, "wrapwave_glow": glow}


@kind("WrapFlow", view=(1, 1.4, 0.45), res=(1100, 800))
def wrap_flow():
    """Rubans horizontaux qui s'écartent et se resserrent, comme des courbes de niveau."""
    outer, white, glow = wrap_base("wrapflow")
    pts = along(outer, 120)
    for fl, (z0, z1) in enumerate(((0.9, 13.4), (14.6, 27.6))):
        for k in range(5):
            run = []
            for p, nrm, u in pts + pts[:1]:
                if door_free(p):
                    f = (k + 1) / 6 + 0.055 * math.sin(u * TAU * 3 + k * 0.7 + fl * 1.6)
                    d = 0.75 + 0.75 * math.sin(u * TAU * 4 + k * 0.9 + fl)
                    run.append((*(p - nrm * d), z0 + (z1 - z0) * f))
                elif len(run) > 2:
                    white.tube(run, 0.62, sides=6, squash=0.36, up=(0, 0, 1))
                    run = []
            if len(run) > 2:
                white.tube(run, 0.62, sides=6, squash=0.36, up=(0, 0, 1))
    for p, nrm, u in along(outer, 26):
        if door_free(p):
            q = p - nrm * 2.6
            white.tube([(*q, 0.5), (*q, 28)], 0.3, sides=6)
    return {"wrapflow_white": white, "wrapflow_glow": glow}


@kind("WrapArch", view=(1, 1.4, 0.45), res=(1100, 800))
def wrap_arch():
    """Arcades élancées qui montent d'un seul jet jusqu'à la corniche."""
    outer, white, glow = wrap_base("wraparch")
    pts = along(outer, 34)
    n = len(pts)
    for i in range(n):
        p0, n0, _ = pts[i]
        p1, n1, _ = pts[(i + 1) % n]
        if not (door_free(p0) and door_free(p1)):
            continue
        mid, nm = (p0 + p1) / 2, (n0 + n1) / 2
        path = []
        for t in np.linspace(0, 1, 23):
            x = 2 * t - 1
            h = 0.9 + 26.4 * (1 - abs(x) ** 3.2) ** 0.62
            q = mid + (p1 - p0) / 2 * x - nm * (0.8 + 1.6 * (1 - h / 28))
            path.append((*q, h))
        white.tube(path, 0.42, sides=5)
        glow.tube([(*(np.array(q[:2]) - nm * 0.25), q[2] - 0.5) for q in path[7:16]], 0.13, sides=4)
    return {"wraparch_white": white, "wraparch_glow": glow}


# ===================================================================== mobilier et abris

@kind("Canopy", view=(1, 1.3, 0.35), res=(900, 700))
def canopy():
    """Voile légère sur deux mâts : largeur 32, profondeur 17, hauteur 12 à 16 (origine au sol)."""
    nu, nv = 17, 11
    P = np.zeros((nu, nv, 3))
    for i, x in enumerate(np.sin(np.linspace(-1, 1, nu) * math.pi / 2)):
        half = 8.6 * (1 - abs(x) ** 3.4) ** 0.5 + 0.02
        for j, y in enumerate(np.linspace(-1, 1, nv)):
            z = 13.6 + 2.2 * x * x + 1.5 * y * (1 - 0.4 * x * x) - 1.1 * y * y
            P[i, j] = (16 * x, half * y - 0.4, z)
    white, glow, metal = Build(), Build(), Build()
    white.shell(P, 0.34)
    rim = np.concatenate([P[:, -1], P[::-1, 0][1:-1]])
    glow.tube(rim, 0.17, sides=5, closed=True, up=(0, 0, 1))
    for i in (5, 8, 11):
        glow.tube(P[i, 2:-2] - np.array([0, 0, 0.26]), 0.13, sides=4)
    for s in (-1, 1):
        for b in (-1, 1):
            metal.tube([(s * 10.4, -6.2, -0.2), (s * 10.2, -5.8, 6), (s * (10 + b * 3.2), -3.2 + b * 2.4, 13.3 + (b > 0) * 0.5)],
                       [0.42, 0.34, 0.2], sides=8)
    return {"canopy_white": white, "canopy_glow": glow, "canopy_metal": metal}


@kind("Pergola", view=(1, 1.0, 0.5), res=(900, 700))
def pergola():
    """Tunnel d'arceaux qui se vrille : passage de 9 de large, 26 de long, centré à l'origine."""
    white, glow, green, pet = Build(), Build(), Build(), Build()
    rng = np.random.default_rng(3)
    N = 15
    top = []
    for k in range(N):
        y = -13 + 26 * k / (N - 1)
        lean = 1.6 * math.sin(k * 0.45)
        h = 9.6 + 1.3 * math.sin(k * 0.9)
        path = []
        for t in np.linspace(0, 1, 19):
            a = math.pi * t
            x = -math.cos(a) * 5.6 + lean * math.sin(a)
            path.append((x, y + 1.4 * math.sin(a) * math.sin(k * 0.45 + 1), h * math.sin(a) ** 0.72 if 0 < t < 1 else -0.2))
        white.tube(path, 0.24, sides=5)
        top.append(path[9])
    for i in (5, 9, 13):
        line = []
        for k in range(N):
            y = -13 + 26 * k / (N - 1)
            a = math.pi * i / 18
            lean = 1.6 * math.sin(k * 0.45)
            h = 9.6 + 1.3 * math.sin(k * 0.9)
            line.append((-math.cos(a) * 5.6 + lean * math.sin(a), y + 1.4 * math.sin(a) * math.sin(k * 0.45 + 1),
                         h * math.sin(a) ** 0.72 - 0.35))
        (glow if i == 9 else white).tube(line, 0.12 if i == 9 else 0.16, sides=4)
    for k in range(46):
        i = rng.integers(0, N - 1)
        t = rng.random()
        c = np.array(top[i]) * (1 - t) + np.array(top[i + 1]) * t + np.array([rng.uniform(-4.4, 4.4), 0, 0])
        c[2] -= 0.11 * c[0] ** 2 - 0.35
        leaf_blob(green, c, rng.uniform(0.8, 1.35), 20, 900 + k, leaf=0.62, squash=0.55)
        if k % 2 == 0:  # grappe de glycine qui pend
            for q in range(6):
                f = q / 6
                pos = c + np.array([rng.normal(0, 0.2) * (1 - f), rng.normal(0, 0.2) * (1 - f), -0.5 - 1.7 * f])
                pet.ico(pos, 0.29 * (1 - 0.6 * f), 1, color=lerp((0.78, 0.6, 1.0), (1.0, 0.8, 0.95), rng.random()))
    return {"pergola_white": white, "pergola_glow": glow, "pergola_leaves": green, "pergola_petals": pet}


@kind("Gate", view=(0.7, 1.4, 0.3), res=(900, 800))
def gate():
    """Portique d'allée : ruban torsadé de 26 d'ouverture."""
    white, glow = Build(), Build()
    n = 60
    t = np.linspace(0, 1, n)
    a = math.pi * t
    ctr = np.stack([-np.cos(a) * 13.2, 1.8 * np.sin(2 * a), 17.5 * np.sin(a) ** 0.62], 1)
    ctr[0, 2] = ctr[-1, 2] = -0.4
    T = np.gradient(ctr, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    P = np.zeros((n, 3, 3))
    for i in range(n):
        ref = np.array([0, 1.0, 0])
        s = np.cross(T[i], ref)
        s /= np.linalg.norm(s)
        b = np.cross(s, T[i])
        tw = math.pi * t[i]
        d = math.cos(tw) * b + math.sin(tw) * s
        w = 1.7 - 0.7 * math.sin(a[i])
        P[i] = [ctr[i] - d * w, ctr[i] + np.cross(T[i], d) * 0.35, ctr[i] + d * w]
    white.shell(P, 0.7)
    for j in (0, 2):
        glow.tube(P[:, j], 0.2, sides=4)
    return {"gate_white": white, "gate_glow": glow}


@kind("Pylon", view=(1, 1.4, 0.2), res=(500, 900))
def pylon():
    """Obélisque vrillé des zones de jeux : hauteur 18."""
    white, glow = Build(), Build()
    P = []
    for z in np.linspace(-0.2, 18, 22):
        k = max(0, z) / 18
        o = superellipse(1.5 - 1.1 * k**1.4, 1.5 - 1.1 * k**1.4, 4, 24)
        a = k * math.pi * 0.75
        P.append(np.column_stack([o @ np.array([[math.cos(a), math.sin(a)], [-math.sin(a), math.cos(a)]]), np.full(24, z)]))
    P = np.array(P)
    white.grid(P, close_v=True)
    white.add(P[-1], [tuple(range(24))])
    for j in (3, 9, 15, 21):
        glow.tube(P[1:, j] * np.array([1.03, 1.03, 1]), np.linspace(0.16, 0.07, 21), sides=4)
    glow.ico((0, 0, 19.4), 0.75, 2)
    return {"pylon_white": white, "pylon_glow": glow}


@kind("PlazaInlay", view=(0.1, 0.2, 1), res=(1100, 1100), fill=1.0)
def plaza_inlay():
    """Calepinage de l'esplanade (r 93 -> 129) : arcs croisés comme un cœur de tournesol."""
    metal, glow = Build(), Build()

    def strip(b, pts, w, z):
        pts = np.array(pts)
        d = np.gradient(pts, axis=0)
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        nrm = np.stack([-d[:, 1], d[:, 0]], 1)
        P = np.stack([np.column_stack([pts - nrm * w / 2, np.full(len(pts), z)]),
                      np.column_stack([pts + nrm * w / 2, np.full(len(pts), z)])])
        b.grid(P, flip=True)

    t = np.linspace(0, 1, 15)
    for s in (-1, 1):
        for k in range(36):
            a = k * TAU / 36 + s * t * math.radians(38)
            r = 93.5 + 35 * t
            strip(glow if k % 3 == 0 and s > 0 else metal, np.stack([r * np.cos(a), r * np.sin(a)], 1),
                  0.42 if k % 3 == 0 and s > 0 else 0.3, 0.02 if s > 0 else 0.0)
    for r, b, w in ((94, metal, 0.8), (128.6, metal, 0.9), (127.2, glow, 0.35)):
        a = np.linspace(0, TAU, 145)
        strip(b, np.stack([r * np.cos(a), r * np.sin(a)], 1), w, 0.03)
    return {"plazainlay_metal": metal, "plazainlay_glow": glow}


# ===================================================================== petit mobilier

@kind("LampNeo", view=(1.4, 0.6, 0.2), res=(500, 800))
def lamp_neo():
    """Lampadaire en crosse : hauteur 15,6 ; lentille en (0, 4.6, 15) comme l'ancien modèle."""
    white, glow = Build(), Build()
    t = np.linspace(0, 1, 26)
    path = np.stack([0 * t, 5.4 * np.maximum(0, (t - 0.45) / 0.55) ** 1.9, 15.6 * np.sin(np.minimum(t * 1.12, 1) * math.pi / 2) - 0.4 * (t > 0.9) * (t - 0.9) * 10], 1)
    white.tube(path, np.interp(t, [0, 0.05, 0.6, 1], [0.62, 0.42, 0.26, 0.34]), sides=10, squash=0.8)
    white.tube([(0, 0, -0.2), (0, 0, 0.35), (0, 0, 0.6)], [1.0, 0.9, 0.5], sides=14)
    P = path[17:-1] - np.array([0, 0, 0.27])
    glow.tube(P, 0.19, sides=6, squash=0.5)
    ring = [(0.47 * math.cos(a), 0.47 * math.sin(a), 1.5) for a in np.arange(16) * TAU / 16]
    glow.tube(ring, 0.07, sides=4, closed=True, up=(0, 0, 1))
    return {"lampneo_white": white, "lampneo_glow": glow}


@kind("Lily", view=(1, 1.4, 0.8), res=(700, 600))
def lily():
    """Nénuphars et fleur de lotus lumineuse posés sur l'eau, ~11 de large."""
    green, pet, glow = Build(), Build(), Build()
    rng = np.random.default_rng(2)
    for x, y, r in ((0, 0, 2.6), (3.6, 1.6, 1.9), (-3.3, 2.2, 2.1), (-2.0, -3.4, 1.7), (2.6, -3.0, 2.0), (5.2, -1.4, 1.2)):
        a0 = rng.uniform(0, TAU)
        a = a0 + np.linspace(0.16, TAU - 0.16, 26)
        rim = np.stack([x + r * np.cos(a), y + r * np.sin(a), np.full(26, 0.2)], 1)
        mid = np.stack([x + r * 0.86 * np.cos(a), y + r * 0.86 * np.sin(a), np.full(26, 0.07)], 1)
        ctr = np.tile([[x, y, 0.09]], (26, 1))
        c = np.array([[0.62, 0.8, 0.5]] * 26 + [[0.8, 1, 0.6]] * 26 + [[1, 0.75, 0.75]] * 26)
        green.grid(np.array([ctr, mid, rim]), color=c, flip=False)
        green.grid(np.array([ctr, mid, rim]) - [0, 0, 0.06], color=c * 0.7, flip=True)
    for ring, (n, L, up, col) in enumerate(((9, 1.75, 22, (1, 0.62, 0.8)), (8, 1.5, 46, (1, 0.76, 0.88)), (6, 1.2, 68, (1, 0.92, 0.96)))):
        for k in range(n):
            b = Build()
            part = petal("x", L, L * 0.36, up, up + 34, 0.5, nu=5, nv=5, thick=0.06)["x_white"]
            v = np.array(part.v)
            a = k * TAU / n + ring * 0.4
            R = np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1]])
            v = (v + [0, 0.22, 0.14]) @ R.T
            tone = np.clip(v[:, 2:3] / 1.6, 0, 1)
            pet.add(v, part.f, np.clip(np.array(col) * (1 - tone) + np.array([1, 1, 1]) * tone * 0.98, 0, 1))
    glow.ico((0, 0, 0.62), 0.34, 2)
    return {"lily_leaves": green, "lily_petals": pet, "lily_glow": glow}


@kind("Parasol", view=(1, 1.4, 0.25), res=(700, 700))
def parasol():
    """Parasol-fleur : 8 pétales, 8 de large, 8,6 de haut."""
    white, glow, metal = Build(), Build(), Build()
    for k in range(8):
        a = k * TAU / 8
        nu, nv = 5, 6
        P = np.zeros((nu, nv, 3))
        for i, u in enumerate(np.linspace(-1, 1, nu)):
            for j, v in enumerate(np.linspace(0.04, 1, nv)):
                w = math.radians(23.5) * (1 - 0.22 * v**6)
                r = 4.2 * v * (1 - 0.09 * u * u * v)
                P[i, j] = (r * math.cos(a + u * w), r * math.sin(a + u * w), 7.9 + 0.75 * v**2.2 - 0.3 * u * u * v - 0.35 * (1 - v) ** 3)
        white.shell(P, 0.12, color=(1, 1, 1) if k % 2 else (0.92, 0.94, 0.98))
        glow.tube(P[nu // 2, 1:] - [0, 0, 0.1], 0.05, sides=4)
    metal.tube([(0, 0, -0.1), (0, 0, 4), (0, 0, 7.7)], [0.2, 0.15, 0.2], sides=10)
    metal.tube([(0, 0, -0.1), (0, 0, 0.18)], [1.1, 1.0], sides=20)
    return {"parasol_white": white, "parasol_glow": glow, "parasol_metal": metal}


@kind("Lounge", view=(0.6, 1.4, 0.7), res=(900, 600))
def lounge():
    """Banquette en croissant qui enserre un massif : rayon 7, assise à 1,9, dossier à l'intérieur."""
    white, glow, wood, green, pet = (Build() for _ in range(5))
    a = np.radians(np.linspace(-105, 105, 43)) + math.pi / 2
    prof = [(7.6, 0.0), (7.9, 0.5), (8.0, 1.5), (7.8, 1.85), (6.4, 1.85), (5.9, 1.95), (5.5, 3.6), (5.15, 3.75), (4.9, 3.5), (5.0, 0)]
    ends = np.clip((np.abs(a - math.pi / 2) - math.radians(96)) / math.radians(9), 0, 1)
    P = np.array([[((6.4 + (r - 6.4) * (1 - 0.35 * e)) * math.cos(t), (6.4 + (r - 6.4) * (1 - 0.35 * e)) * math.sin(t), z * (1 - 0.35 * e))
                   for r, z in prof] for t, e in zip(a, ends)])
    b = white.grid(P, color=(1, 1, 1))
    m = len(prof)
    white.f += [tuple(b + i for i in range(m)), tuple(b + 42 * m + i for i in reversed(range(m)))]
    seat = np.array([[(r * math.cos(t), r * math.sin(t), 1.95) for r in (7.7, 6.0)] for t in a[2:-2]])
    wood.shell(seat, 0.16)
    glow.tube([(7.72 * math.cos(t), 7.72 * math.sin(t), 0.22) for t in a[1:-1]], 0.1, sides=4)
    white.band(np.array([(3.9 * math.cos(t), 3.9 * math.sin(t)) for t in np.arange(40) * TAU / 40]),
               np.array([(4.7 * math.cos(t), 4.7 * math.sin(t)) for t in np.arange(40) * TAU / 40]), 0, 1.7, bevel=0.2)
    rng = np.random.default_rng(14)
    for k in range(13):
        t, r = k * 2.4, 3.3 * math.sqrt((k + 0.5) / 13)
        leaf_blob(green, (r * math.cos(t), r * math.sin(t), 1.7), rng.uniform(1.0, 1.6), 26, 700 + k, leaf=0.6, squash=0.8)
        for _ in range(3):
            c = (r * math.cos(t) + rng.normal(0, 0.6), r * math.sin(t) + rng.normal(0, 0.6), rng.uniform(2.5, 3.1))
            pet.ico(c, 0.25, 1, scale=(1, 1, 0.6), color=[(1, 0.6, 0.78), (1, 0.93, 0.7), (0.82, 0.7, 1)][k % 3])
    return {"lounge_white": white, "lounge_glow": glow, "lounge_wood": wood, "lounge_leaves": green, "lounge_petals": pet}


# ===================================================================== Market et île

def pol(r, deg, z):
    """Même convention que CityLayout.polar : 0° = nord (-Z Roblox), sens horaire."""
    a = np.radians(deg)
    return np.stack([r * np.sin(a), r * np.cos(a), np.broadcast_to(z, np.shape(r * np.sin(a)))], -1)


@kind("MarketShell", view=(1, 1.2, 0.35), res=(1200, 700))
def market_shell():
    """Avant-toit ondulé (12 vagues, interrompu devant les deux grands escaliers), colonnes arborescentes
    et calice qui porte les pétales. Origine : centre de la ville, sol."""
    white, glow, metal = Build(), Build(), Build()
    for a0, a1 in ((14, 136), (194, 316)):
        n = 96
        t = np.linspace(0, 1, n)
        deg = a0 + (a1 - a0) * t
        fade = np.clip(np.minimum(t, 1 - t) / 0.09, 0, 1) ** 0.5
        wave = 0.5 + 0.5 * np.cos(np.radians(deg * 12))  # 1 devant une entrée, 0 devant un pilier
        rows = []
        for k in np.linspace(0, 1, 7):
            r = 92.5 + k * (5.5 + 11.5 * wave) * fade
            z = 33.0 + 1.6 * math.sin(math.pi * k) - 7.5 * k * k * (1 - wave) + 1.8 * k * wave
            rows.append(pol(r, deg, z))
        P = np.array(rows).transpose(1, 0, 2)
        white.shell(P, 0.9)
        glow.tube(P[2:-2, -1] - [0, 0, 0.25], 0.24, sides=5)
        glow.tube(P[4:-4, 3] - [0, 0, 0.62], 0.13, sides=4)
    for k in range(12):
        d = 15 + 30 * k
        if min(abs(d - 165), abs(d - 345)) < 1:
            continue
        for s in (-1, 1):  # deux branches qui s'ouvrent vers les entrées voisines
            pts = np.array([pol(96.4, d, 0), pol(96.6, d, 9), pol(97.4, d + s * 0.8, 17), pol(99.5, d + s * 4.6, 28.6)])
            u = np.linspace(0, 1, 16)
            path = np.stack([smooth_curve([0, 0.3, 0.6, 1], pts[:, i], u) for i in range(3)], 1)
            white.tube(path, np.linspace(1.15, 0.4, 16), sides=8)
        glow.tube([(*pol(97.7, d, 0)[:2], z) for z in (0.8, 4, 8.5)], 0.13, sides=4)
    t = np.linspace(0, 360, 145)[:-1]
    ring = []
    for r, z in ((58.5, 51.6), (62.5, 51.8), (64.4, 53.4), (63.6, 55.2), (60, 55.8), (50, 54.4), (47, 54.2)):
        w = 0.5 + 0.5 * np.cos(np.radians(t * 12))
        ring.append(pol(r + (r > 61) * 1.6 * w, t, z + (r > 61) * 0.7 * w))
    white.grid(np.array(ring).transpose(1, 0, 2), close_u=True)
    w = 0.5 + 0.5 * np.cos(np.radians(t * 12))
    glow.tube(pol(65.0 + 1.6 * w, t, 53.3 + 0.7 * w), 0.22, sides=5, closed=True, up=(0, 0, 1))
    return {"marketshell_white": white, "marketshell_glow": glow}


@kind("IslandDisc", view=(1, 1.2, 0.6), res=(900, 700))
def island_disc():
    """Sol de l'île : couronne de pelouse de r = 130 à la plage. Le trou laisse voir les reflets."""
    lawn = Build()
    t = np.linspace(0, 360, 193)[:-1]
    lawn.grid(np.array([pol(r + 0 * t, t, 0 * t) for r in (129.5, 200, 290, 400, 520, 618)]).transpose(1, 0, 2), close_u=True)
    return {"islanddisc_green": lawn}


@kind("NeoTowerMirror", view=(1, 1.4, -0.2), res=(700, 1100))
def neo_tower_mirror():
    """La tour vue dans le sol poli de l'esplanade : géométrie symétrique par rapport à z = 0."""
    out = {}
    for name, b in neo_tower().items():
        m = Build()
        m.v = [(x, y, -z) for x, y, z in b.v]
        m.f = [tuple(reversed(f)) for f in b.f]
        m.c, m.n = b.c, [None] * len(b.v)
        out[name.replace("neotower", "neotowermirror")] = m
    return out


# ===================================================================== véhicules

def loft(b, secs, color=(1, 1, 1), n=20, power=3.0):
    """secs : (y, demi-largeur, bas, haut) de l'arrière vers l'avant ; sections superelliptiques."""
    P = []
    for y, w, lo, hi in secs:
        o = superellipse(max(w, 0.02), max((hi - lo) / 2, 0.02), power, n)
        P.append(np.stack([o[:, 0], np.full(n, y), o[:, 1] + (hi + lo) / 2], 1))
    P = np.array(P)
    base = b.grid(P, close_v=True, color=color, flip=True)
    m = len(secs)
    b.f.append(tuple(base + i for i in range(n)))
    b.f.append(tuple(base + (m - 1) * n + i for i in reversed(range(n))))
    return P


@kind("HoverCar", view=(1.2, 1.2, 0.7), res=(900, 600))
def hover_car():
    """Voiture volante, 12 de long, avant vers +Y."""
    white, glass, glow, dark = (Build() for _ in range(4))
    loft(white, [(-6, 1.7, 1.5, 2.3), (-5.4, 2.3, 1.1, 2.7), (-3.5, 2.6, 0.85, 2.95), (0, 2.65, 0.8, 2.85),
                 (3, 2.4, 0.85, 2.45), (5.2, 1.9, 1.0, 2.0), (6.1, 1.1, 1.2, 1.65)], n=24)
    loft(glass, [(-4.3, 0.5, 2.6, 2.95), (-3, 1.75, 2.3, 3.8), (-1, 2.0, 2.2, 4.25), (1, 1.9, 2.1, 4.0),
                 (2.8, 1.5, 2.0, 3.1), (4, 0.6, 1.9, 2.35)], n=20, power=2.4)
    for s in (-1, 1):
        for y in (-3.6, 3.2):  # nacelles
            dark.tube([(s * 2.75, y - 1.2, 1.0), (s * 2.95, y, 0.95), (s * 2.75, y + 1.2, 1.0)], [0.4, 0.72, 0.4], sides=10)
            glow.tube([(s * 2.95, y - 0.75, 0.35), (s * 2.95, y + 0.75, 0.35)], 0.3, sides=8, squash=0.4)
        glow.tube([(s * 1.05, 5.95, 1.55), (s * 1.75, 5.35, 1.65), (s * 2.1, 4.4, 1.75)], 0.11, sides=4)
        glow.tube([(s * 2.6, -3, 1.9), (s * 2.68, 0, 1.85), (s * 2.42, 3, 1.75)], 0.06, sides=4)
    red = Build()
    red.tube([(-1.75, -5.92, 2.05), (0, -6.1, 2.1), (1.75, -5.92, 2.05)], 0.1, sides=4)
    return {"hovercar_body": white, "hovercar_glass": glass, "hovercar_glow": glow, "hovercar_dark": dark,
            "hovercar_rear": red}


@kind("TrainCar", view=(1.2, 0.8, 0.4), res=(900, 600))
def train_car():
    """Voiture du tramway suspendu : axe du mouvement = X, 14 de long, z de 2.1 à 9.7."""
    white, win, glow, metal, dark = (Build() for _ in range(5))
    n = 28
    sec = superellipse(3.1, 3.8, 3.2, n)

    def side(z, off=0.0):  # demi-largeur de la caisse à la hauteur z : vitres et portes épousent le galbe
        return 3.1 * (1 - abs((z - 5.9) / 3.8) ** 3.2) ** (1 / 3.2) + off

    P = np.array([np.stack([np.full(n, x), sec[:, 0], sec[:, 1] + 5.9], 1) for x in (-6.9, -6.7, 6.7, 6.9)])
    P[0, :, 1:] = P[0, :, 1:] * 0.96 + np.array([0, 5.9 * 0.04])
    P[-1, :, 1:] = P[-1, :, 1:] * 0.96 + np.array([0, 5.9 * 0.04])
    b = white.grid(P, close_v=True)
    white.f += [tuple(b + i for i in reversed(range(n))), tuple(b + 3 * n + i for i in range(n))]
    for s in (-1, 1):
        zs = np.linspace(5.7, 8.45, 8)[:: s]
        for x0, x1 in ((-6.5, -5.2), (-4.85, -3.72), (-3.48, -2.35), (-2.0, 2.0), (2.35, 3.48), (3.72, 4.85), (5.2, 6.5)):
            # vitre sombre le jour, lumière de cabine par-dessus la nuit
            for part, off in ((dark, 0.03), (win, 0.08)):
                part.grid(np.array([[(x, s * side(z, off), z) for z in zs] for x in (x0, x1)]), close_v=False)
        glow.box((13.4, 0.1, 0.16), (0, s * side(4.95, 0.03), 4.95))
        for x in (-5.02, -3.6, -2.18, 2.18, 3.6, 5.02):  # joints des portes
            metal.tube([(x, s * side(z, 0.01), z) for z in np.linspace(2.9, 8.6, 12)], 0.06, sides=4)
    metal.tube([(-1.2, 0, 9.6), (-0.6, 0, 11.6), (-0.6, 0, 14.2)], [0.7, 0.45, 0.45], sides=8)
    metal.tube([(1.2, 0, 9.6), (0.6, 0, 11.6), (0.6, 0, 14.2)], [0.7, 0.45, 0.45], sides=8)
    return {"traincar_white": white, "traincar_win": win, "traincar_glow": glow, "traincar_metal": metal, "traincar_dark": dark}


@kind("TrainNose", view=(1.2, 0.8, 0.4), res=(900, 600))
def train_nose():
    """Nez du tramway : attache en x = 0, pointe vers +X, 8 de long."""
    white, glass, glow = (Build() for _ in range(3))
    n = 28
    P, G = [], []
    for k in np.linspace(0, 1, 13):
        f = (1 - k**2.6) ** 0.62
        sec = superellipse(3.1 * max(f, 0.1), 3.8 * max(f, 0.08), 3.2 - 0.9 * k, n)
        z = 5.9 - 1.5 * k * k
        P.append(np.stack([np.full(n, 8 * k), sec[:, 0], sec[:, 1] + z], 1))
    P = np.array(P)
    b = white.grid(P, close_v=True)
    white.f += [tuple(b + i for i in reversed(range(n))), tuple(b + 12 * n + i for i in range(n))]
    ctr = P.mean(1, keepdims=True)
    G = ctr + (P - ctr) * 1.012
    glass.grid(G[1:10, 2:13], close_v=False)
    for s in (0, 14):
        glow.tube([P[k, s] * 1.0 + np.array([0.05, 0.05 if s == 0 else -0.05, -0.9]) for k in range(3, 11)], 0.13, sides=4)
    return {"trainnose_white": white, "trainnose_dark": glass, "trainnose_glow": glow}


@kind("Drone", view=(1.2, 1.2, 0.7), res=(700, 500))
def drone():
    white, glow = Build(), Build()
    white.ico((0, 0, 0), 0.95, 2, scale=(1, 1.2, 0.55))
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        c = (1.9 * math.cos(a), 1.9 * math.sin(a), 0.2)
        white.tube([(0.5 * math.cos(a), 0.5 * math.sin(a), 0), c], 0.11, sides=5)
        ring = [(c[0] + 0.72 * math.cos(b), c[1] + 0.72 * math.sin(b), 0.24) for b in np.arange(18) * TAU / 18]
        white.tube(ring, 0.1, sides=5, closed=True, up=(0, 0, 1))
        glow.tube([(p[0], p[1], 0.12) for p in ring], 0.05, sides=4, closed=True, up=(0, 0, 1))
    glow.ico((0, 1.02, -0.05), 0.2, 1)
    white.box((0.95, 0.95, 0.75), (0, 0, -0.95), color=(0.85, 0.62, 0.4))
    return {"drone_white": white, "drone_glow": glow}


# ===================================================================== vie

def whale_section(k):
    """k de 0 (museau) à 1 (attache de la queue) : demi-largeur, demi-hauteur, décalage vertical."""
    w = smooth_curve([0, 0.06, 0.2, 0.4, 0.62, 0.82, 1], [0.6, 3.3, 5.4, 6.0, 4.4, 2.1, 0.75], k)
    h = smooth_curve([0, 0.06, 0.2, 0.4, 0.62, 0.82, 1], [0.6, 2.7, 4.7, 5.5, 4.3, 2.3, 1.0], k)
    z = smooth_curve([0, 0.2, 0.45, 0.7, 1], [-0.6, 0, 0, 0.5, 1.4], k)
    return float(w), float(h), float(z)


@kind("Whale", view=(1.4, 0.5, 0.4), res=(1200, 600))
def whale():
    """Baleine holographique, 60 de long, museau vers +Y, en 4 tronçons articulés + nageoires.
    Origine commune : centre du corps. Articulations y = -8, -19, -28."""
    L = 60.0
    parts = {}
    cuts = [0, 0.53, 0.72, 0.885, 1]
    n = 28
    for s in range(4):
        body, lines = Build(), Build()
        ks = np.linspace(cuts[s], cuts[s + 1], 17 if s == 0 else 7)
        P = []
        for k in ks:
            w, h, z = whale_section(k)
            o = superellipse(w, h, 2.25, n)
            o[:, 1] = np.where(o[:, 1] < 0, o[:, 1] * 0.86, o[:, 1])
            P.append(np.stack([o[:, 0], np.full(n, 24 - L * 0.92 * k), o[:, 1] + z], 1))
        P = np.array(P)
        b = body.grid(P, close_v=True)
        body.f += [tuple(b + i for i in reversed(range(n))), tuple(b + (len(ks) - 1) * n + i for i in range(n))]
        c = P.mean(1, keepdims=True)
        Q = c + (P - c) * 1.012
        for j in (0, n // 2) + tuple(range(n // 2 + 2, n - 1, 2)):  # sillons du ventre et ligne des flancs
            if s == 0 or j in (0, n // 2):
                lines.tube(Q[1 if s == 0 else 0:, j], 0.1 if s == 0 else 0.13, sides=4)
        rng = np.random.default_rng(s)
        for _ in range(26 if s == 0 else 8):  # constellations sur le dos
            i, j = rng.integers(1, len(ks) - 1), rng.integers(2, n // 2 - 1)
            lines.ico(Q[i, j], rng.uniform(0.12, 0.3), 1)
        if s == 0:
            for sd in (-1, 1):
                w, h, z = whale_section(0.13)
                lines.ico((sd * (w + 0.02), 24 - L * 0.92 * 0.13, -0.9), 0.42, 2)
                w = whale_section(0.1)[0]
        if s == 3:
            F = np.zeros((25, 7, 3))
            for i, x in enumerate(np.linspace(-1, 1, 25)):
                lead = -28.5 - 5.2 * abs(x) ** 1.4
                chord = 4.6 * (1 - abs(x) ** 2.2) ** 0.6 + 0.12
                for j, y in enumerate(np.linspace(0, 1, 7)):
                    F[i, j] = (x * 10.5, lead - chord * y + 1.6 * (1 - abs(x)) * y, 1.5 + 0.9 * x * x)
            body.shell(F, 0.45)
            lines.tube(F[:, 0], 0.13, sides=4)
            lines.tube(F[:, -1], 0.13, sides=4)
        parts[f"whale_b{s + 1}_holo"] = body
        parts[f"whale_b{s + 1}_glow"] = lines
    for sd, nm in ((-1, "finl"), (1, "finr")):  # attache x = ±5.2, y = 9, z = -2.4
        fin, lines = Build(), Build()
        F = np.zeros((14, 7, 3))
        for i, t in enumerate(np.linspace(0, 1, 14)):
            chord = 4.4 * (1 - t) ** 0.55 * (0.75 + 0.5 * math.sin(math.pi * t)) + 0.1
            for j, y in enumerate(np.linspace(0, 1, 7)):
                F[i, j] = (sd * (5.2 + 13.5 * t), 11 - 5.5 * t**1.5 - chord * y, -2.4 - 2.6 * t + 0.7 * math.sin(math.pi * t))
        fin.shell(F if sd > 0 else F[::-1], 0.5)
        for j in (0, 6):
            lines.tube(F[:, j], 0.12, sides=4)
        parts[f"whale_{nm}_holo"] = fin
        parts[f"whale_{nm}_glow"] = lines
    return parts


@kind("Bird", view=(0.8, 0.8, 1), res=(600, 500))
def bird():
    """Oiseau stylisé : corps + deux ailes articulées à l'origine (x = 0)."""
    body, wl, wr = Build(), Build(), Build()
    body.tube([(0, 1.2, 0), (0, 0.8, 0.05), (0, 0.1, 0.05), (0, -0.8, 0), (0, -1.5, 0)], [0.03, 0.17, 0.24, 0.12, 0.02], sides=6)
    for f in ((0, 1, 2), (2, 1, 0)):
        body.add([(0, -0.9, 0), (0.42, -1.8, 0), (-0.42, -1.8, 0)], [f])
    for sd, b in ((-1, wl), (1, wr)):
        pts = [(0, 0.55, 0.05), (sd * 1.2, 0.65, 0.1), (sd * 2.7, -0.25, 0.05), (sd * 1.3, -0.15, 0.08), (0, -0.4, 0.05)]
        b.add(pts, [(0, 1, 3, 4), (1, 2, 3)])  # recto et verso ont leurs propres sommets, sinon Blender
        b.add(pts, [(4, 3, 1, 0), (3, 2, 1)])  # retire le verso comme doublon
    return {"bird_body": body, "bird_wingl": wl, "bird_wingr": wr}


# ===================================================================== horizon

@kind("SkyCluster", view=(1, 1.4, 0.35), res=(1100, 800))
def sky_cluster():
    """Île-quartier lointaine : 13 gratte-ciel fuselés sur une colline verte. ~320 de large."""
    glass, white, warm, cold, green, glow = (Build() for _ in range(6))
    rng = np.random.default_rng(77)
    P = []
    for r, z in ((168, -14), (160, -2), (146, 2), (110, 9), (60, 13), (4, 14)):
        a = np.arange(48) * TAU / 48
        k = 1 + 0.07 * np.sin(3 * a + 1) + 0.04 * np.sin(5 * a)
        P.append(np.stack([r * k * np.cos(a), r * k * np.sin(a), np.full(48, z)], 1))
    green.grid(np.array(P), close_v=True, color=(0.8, 0.95, 0.7))
    for i in range(46):
        a, r = rng.uniform(0, TAU), rng.uniform(80, 142)
        green.ico((r * math.cos(a), r * math.sin(a), 8 + rng.uniform(0, 3)), rng.uniform(6, 11), 1, noise=0.12, seed=i,
                  color=lerp((0.5, 0.72, 0.45), (0.9, 1, 0.65), rng.random()))
    spots = [(0, 0, 300)] + [(62 * math.cos(k * TAU / 5), 62 * math.sin(k * TAU / 5), 170 + 50 * (k * 7 % 3)) for k in range(5)] \
        + [(104 * math.cos(k * TAU / 7 + 0.4), 104 * math.sin(k * TAU / 7 + 0.4), 90 + 34 * (k * 5 % 4)) for k in range(7)]
    for i, (x, y, h) in enumerate(spots):
        n, m = 16, 10
        w = 26 if i == 0 else rng.uniform(15, 21)
        pw, tw = rng.choice([2.0, 2.6, 4.0]), rng.uniform(0.2, 1.9)
        prof = [([0, 0.5, 1], [1, 0.86, 0.36]), ([0, 0.35, 1], [0.82, 1.05, 0.4]), ([0, 0.8, 1], [1, 0.9, 0.62])][i % 3]

        def outline(z, i=i, w=w, pw=pw, tw=tw, h=h, prof=prof, x=x, y=y):
            k = z / h
            s = float(smooth_curve(*prof, k)) * w
            o = superellipse(s, s * 0.82, pw, n)
            a = tw * k + i
            return o @ np.array([[math.cos(a), math.sin(a)], [-math.sin(a), math.cos(a)]]) + (x, y)

        zs = np.linspace(0, h, m)
        R = np.array([np.column_stack([outline(z), np.full(n, z + 8)]) for z in zs])
        glass.grid(R, close_v=True)
        glass.add(R[-1], [tuple(range(n))])
        for j in range(0, n, 4):
            white.tube([p + (p - [x, y, p[2]]) * 0.02 for p in R[:, j]], np.linspace(1.3, 0.6, m), sides=4)
        fl = int(h / 13)
        for f in range(fl):
            z0, z1 = (f + 0.2) * h / fl, (f + 0.72) * h / fl
            A, B = outline(z0), outline(z1)
            for j in range(n):
                if rng.random() < 0.34:
                    q = [(*A[j], z0 + 8), (*A[(j + 1) % n], z0 + 8), (*B[(j + 1) % n], z1 + 8), (*B[j], z1 + 8)]
                    q = [((p[0] - x) * 1.025 + x, (p[1] - y) * 1.025 + y, p[2]) for p in q]
                    t = rng.uniform(0.5, 1)
                    (cold if rng.random() < 0.35 else warm).add(q, [(0, 1, 2, 3)], (t, t, t))
        glow.tube([p * [1, 1, 1] + [0, 0, 1] for p in R[-1]], 0.9, sides=4, closed=True, up=(0, 0, 1))
        if i % 2 == 0:
            white.tube([(x, y, h + 6), (x, y, h + 48)], [1.6, 0.2], sides=5)
            glow.ico((x, y, h + 48), 2.0, 1)
    return {"skycluster_glass": glass, "skycluster_white": white, "skycluster_win": warm, "skycluster_win2": cold,
            "skycluster_green": green, "skycluster_glow": glow}


@kind("Ridge", view=(0, 1.5, 0.25), res=(1200, 500), fill=0.8)
def ridge():
    """Chaîne de montagnes : 1000 de large, 260 de haut, neige aux sommets (couleur de sommet)."""
    from mathutils import Vector, noise

    rock = Build()
    nu, nv = 150, 46
    P, C = np.zeros((nu, nv, 3)), np.zeros((nu, nv, 3))
    for i, u in enumerate(np.linspace(-1, 1, nu)):
        for j, v in enumerate(np.linspace(-1, 1, nv)):
            env = max(0, 1 - abs(v) ** 1.5) * max(0, 1 - abs(u) ** 3) ** 0.7
            q = Vector((u * 3.1 + 4.2, v * 1.25, 0.7))
            r = noise.ridged_multi_fractal(q, 0.95, 2.05, 6, 1.0, 2.0)
            big = 0.62 + 0.38 * math.sin(u * 4.4 + 0.6)
            h = 300 * env * big * (0.22 + 0.3 * r) + 6 * env * noise.noise(q * 9)
            P[i, j] = (u * 500 + 8 * noise.noise(q * 4), v * 200 + 10 * noise.noise(q * 4 + Vector((9, 0, 0))), h - 16)
    N = np.zeros_like(P)
    from neo_kit import grid_normals

    N = grid_normals(P)
    for i in range(nu):
        for j in range(nv):
            h, up = P[i, j, 2], abs(N[i, j, 2])
            snow = np.clip((h - 118 - 45 * noise.noise(Vector(P[i, j]) * 0.02)) / 34, 0, 1) * np.clip((up - 0.42) * 4, 0, 1)
            grass = np.clip(1 - (h - 26) / 70, 0, 1) * np.clip((up - 0.45) * 4, 0, 1)
            base = lerp((0.5, 0.5, 0.58), (0.66, 0.64, 0.7), up)
            C[i, j] = lerp(lerp(base, (0.42, 0.6, 0.36), grass), (1, 1, 1), snow)
    rock.grid(P, color=np.clip(C, 0, 1).reshape(-1, 3))
    return {"ridge_rock": rock}


# ===================================================================== programme

def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    shots = None
    if "--shots" in args:
        i = args.index("--shots")
        shots = args[i + 1]
        del args[i:i + 2]
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    for name in args or list(KINDS):
        fn, shot = KINDS[name]
        objs = []
        pieces = fn()
        orient(pieces)
        for piece, b in pieces.items():
            if not b.v:
                continue
            suffix = piece.rsplit("_", 1)[-1]
            smooth = suffix not in ("win", "win2")
            objs.append(b.obj(piece, smooth=smooth, angle=42))
        export_kind(name, objs, OUT)
        if shots:
            for ob in objs:
                paint(ob)
            render(os.path.join(shots, name + ".jpg"), objs, **shot)


main()
