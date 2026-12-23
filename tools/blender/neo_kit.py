"""
Outils des pièces « Neo Developer City » : surfaces paramétriques, couleurs de sommets, export.

1 unité Blender = 1 stud. Blender (x, y, z) -> Roblox (x, z, -y) : l'avant Roblox (-Z) est +Y ici.
Un décor (« kind ») = un seul FBX qui contient toutes ses pièces ; le suffixe du nom de la pièce
donne sa matière côté jeu (NeoMeshes.lua) : _white, _glass, _win, _glow, _green, _trunk...
"""

import hashlib
import json
import math
import os

import bpy
import numpy as np
from mathutils import Vector

TAU = 2 * math.pi


class Build:
    """Accumulateur de géométrie : sommets, faces, couleurs, normales imposées (facultatives)."""

    def __init__(self):
        self.v, self.f, self.c, self.n = [], [], [], []

    def add(self, verts, faces, color=(1, 1, 1), normals=None):
        base = len(self.v)
        self.v.extend(tuple(map(float, p)) for p in verts)
        self.f.extend(tuple(base + i for i in face) for face in faces)
        if len(color) and np.ndim(color) == 1:
            self.c.extend([tuple(color)] * len(verts))
        else:
            self.c.extend(tuple(map(float, c)) for c in color)
        self.n.extend([None] * len(verts) if normals is None else [tuple(map(float, n)) for n in normals])
        return base

    # ---- grille de points P[i][j]
    def grid(self, P, close_u=False, close_v=False, color=(1, 1, 1), flip=False):
        P = np.asarray(P, float)
        nu, nv = P.shape[:2]
        faces = []
        for i in range(nu if close_u else nu - 1):
            for j in range(nv if close_v else nv - 1):
                a, b = i * nv + j, ((i + 1) % nu) * nv + j
                c, d = ((i + 1) % nu) * nv + (j + 1) % nv, i * nv + (j + 1) % nv
                faces.append((a, d, c, b) if flip else (a, b, c, d))
        col = color if np.ndim(color) == 1 else np.asarray(color).reshape(-1, 3)
        return self.add(P.reshape(-1, 3), faces, col)

    # ---- coque fermée : surface P épaissie de t le long de ses normales
    def shell(self, P, t, color=(1, 1, 1), color_back=None):
        P = np.asarray(P, float)
        N = grid_normals(P)
        A, B = P + N * (t / 2), P - N * (t / 2)
        self.grid(A, color=color)
        self.grid(B, color=color if color_back is None else color_back, flip=True)
        for line_a, line_b, fl in (
            (A[0], B[0], True), (A[-1], B[-1], False), (A[:, 0], B[:, 0], False), (A[:, -1], B[:, -1], True),
        ):
            self.grid(np.stack([line_a, line_b]), flip=fl)

    # ---- section polygonale balayée le long d'un chemin (repère à torsion minimale)
    def tube(self, path, radius, sides=6, closed=False, color=(1, 1, 1), squash=1.0, up=None):
        path = np.asarray(path, float)
        r = np.broadcast_to(np.asarray(radius, float), (len(path),))
        keep = sparse(np.column_stack([path, r]), min(0.1, 0.2 * float(r.mean())), closed)
        path, r = path[keep], r[keep]
        n = len(path)
        T = np.gradient(path, axis=0) if not closed else np.roll(path, -1, 0) - np.roll(path, 1, 0)
        T /= np.linalg.norm(T, axis=1, keepdims=True) + 1e-9
        ref = np.array(up if up is not None else ((0, 0, 1) if abs(T[0][2]) < 0.9 else (1, 0, 0)), float)
        rings = []
        for k in range(n):
            s = np.cross(T[k], ref)
            s /= np.linalg.norm(s) + 1e-9
            u = np.cross(s, T[k])
            if up is None:
                ref = u
            a = np.arange(sides) * TAU / sides
            rings.append(path[k] + r[k] * (np.outer(np.cos(a), s) + squash * np.outer(np.sin(a), u)))
        base = self.grid(np.array(rings), close_u=closed, close_v=True, color=color, flip=True)
        if not closed:
            self.f.append(tuple(base + i for i in range(sides)))
            self.f.append(tuple(base + (n - 1) * sides + i for i in reversed(range(sides))))

    # ---- anneau prismatique : contour intérieur, extérieur, entre z0 et z1
    def band(self, inner, outer, z0, z1, color=(1, 1, 1), bevel=0.0):
        inner, outer = np.asarray(inner, float), np.asarray(outer, float)
        rows = [(inner, z0)]
        if bevel:
            d = outer - inner
            L = np.linalg.norm(d, axis=1, keepdims=True) + 1e-9
            soft = outer - d / L * bevel
            rows += [(soft, z0), (outer, z0 + bevel), (outer, z1 - bevel), (soft, z1)]
        else:
            rows += [(outer, z0), (outer, z1)]
        rows += [(inner, z1)]
        P = np.array([[(x, y, z) for x, y in ring] for ring, z in rows])
        self.grid(P, close_u=True, close_v=True, color=color, flip=True)

    def box(self, size, center=(0, 0, 0), rot=None, color=(1, 1, 1)):
        s = np.array(size) / 2
        v = np.array([(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]) * s
        if rot is not None:
            v = v @ np.array(rot).T
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        self.add(v + np.array(center), faces, color)

    def ico(self, center, radius, sub=2, color=(1, 1, 1), scale=(1, 1, 1), noise=0.0, seed=0):
        import bmesh

        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
        v = np.array([p.co[:] for p in bm.verts])
        f = [tuple(q.index for q in face.verts) for face in bm.faces]
        bm.free()
        if noise:
            rng = np.random.default_rng(seed)
            ph = rng.uniform(0, TAU, (4, 3))
            fr = rng.uniform(1.5, 3.2, (4, 3))
            d = sum(np.sin(v @ np.diag(fr[k]) + ph[k]).prod(axis=1) for k in range(4))
            v = v * (1 + noise * d)[:, None]
        self.add(v * np.array(scale) * radius + np.array(center), f, color)

    def obj(self, name, smooth=True, angle=None, recalc=False):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        me.validate(clean_customdata=False)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        if recalc:
            import bmesh

            bm = bmesh.new()
            bm.from_mesh(me)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.to_mesh(me)
            bm.free()
        for p in me.polygons:
            p.use_smooth = smooth
        att = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        cols = np.ones((len(me.loops), 4), np.float32)
        vi = np.empty(len(me.loops), np.int32)
        me.loops.foreach_get("vertex_index", vi)
        cols[:, :3] = np.asarray(self.c, np.float32)[vi]
        att.data.foreach_set("color_srgb", cols.ravel())
        me.color_attributes.active_color = att
        me.uv_layers.new(name="UVMap")
        if any(n is not None for n in self.n):
            me.update()
            auto = [tuple(v.normal) for v in me.vertices]
            me.normals_split_custom_set_from_vertices(
                [Vector(n if n is not None else auto[i]).normalized() for i, n in enumerate(self.n)])
        elif smooth and angle:
            ob.data.set_sharp_from_angle(angle=math.radians(angle))
        return ob


def orient(pieces):
    """Tourne toutes les faces vers l'extérieur : Roblox ne dessine que le recto (un solide retourné montre
    l'intérieur de sa paroi du fond et prend la lumière à l'envers). À appeler sur toutes les pièces d'un décor.

    Solides et coques : volume signé positif. Vitres posées sur une façade : même sens que la façade.
    Feuilles, pétales et surfaces plates ouvertes : sens d'origine conservé."""
    from mathutils.bvhtree import BVHTree

    panes = []
    for name, b in pieces.items():
        if not b.f:
            continue
        V, inv = np.unique(np.round(np.asarray(b.v, float), 4), axis=0, return_inverse=True)
        inv = inv.ravel().tolist()
        F = [[inv[i] for i in f] for f in b.f]
        edges = {}
        for i, f in enumerate(F):
            for u, w in zip(f, f[1:] + f[:1]):
                if u != w:
                    edges.setdefault((min(u, w), max(u, w)), []).append((i, u < w))
        near = [[] for _ in F]
        for users in edges.values():
            if len(users) == 2 and users[0][0] != users[1][0]:
                (i, si), (j, sj) = users
                near[i].append((j, si == sj))  # même sens de parcours : l'une des deux est à retourner
                near[j].append((i, si == sj))
        turn, suffix = [None] * len(F), name.rsplit("_", 1)[-1]
        for start in range(len(F)):
            if turn[start] is not None:
                continue
            turn[start], group = False, [start]
            for i in group:
                for j, opposite in near[i]:
                    if turn[j] is None:
                        turn[j] = turn[i] ^ opposite
                        group.append(j)
            tri = np.array([(f[0], *((f[k + 1], f[k]) if turn[i] else (f[k], f[k + 1])))
                            for i in group for f in (F[i],) for k in range(1, len(f) - 1)])
            T = V[tri] - V[np.unique(tri)].mean(0)
            C = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
            volume, area = (T[:, 0] * C).sum() / 6, np.linalg.norm(C, axis=1).sum() / 2
            closed = all(len(edges[min(u, w), max(u, w)]) == 2
                         for i in group for u, w in zip(F[i], F[i][1:] + F[i][:1]) if u != w)
            if not closed and suffix in ("win", "win2", "dark"):
                panes.append((b, group, turn, tri, V))
            elif not closed and (suffix in ("leaves", "petals") or abs(volume) < 1e-6 * area**1.5):
                for i in group:
                    turn[i] = False
            elif volume < 0:
                for i in group:
                    turn[i] = not turn[i]
        b.turn = turn
    walls = [b for n, b in pieces.items() if n.endswith("_glass")] or [b for n, b in pieces.items() if n.endswith("_white")]
    solid = Build()
    for b in walls:
        solid.add(b.v, [f[::-1] if t else f for f, t in zip(b.f, b.turn)])
    tree = BVHTree.FromPolygons(solid.v, solid.f) if solid.f else None
    for b, group, turn, tri, V in panes:
        T = V[tri]
        n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]).sum(0)
        hit = tree and tree.find_nearest(Vector(T.reshape(-1, 3).mean(0)))
        if hit and hit[1] is not None and hit[1].dot(Vector(n)) < 0:
            for i in group:
                turn[i] = not turn[i]
    for b in pieces.values():
        if b.f:
            b.f = [f[::-1] if t else f for f, t in zip(b.f, b.turn)]


def sparse(P, tol, closed=False):
    """Indices des points utiles d'une courbe : on retire ceux qui s'écartent de moins de `tol` (Douglas-Peucker)."""
    n = len(P)
    if n < 4:
        return np.arange(n)
    Q = np.vstack([P, P[:1]]) if closed else P
    last = len(Q) - 1
    keep = {0, last, *((last // 3, 2 * last // 3) if closed else ())}
    stack = list(zip(sorted(keep)[:-1], sorted(keep)[1:]))
    while stack:
        a, b = stack.pop()
        if b - a < 2:
            continue
        d = Q[b] - Q[a]
        t = np.clip((Q[a + 1:b] - Q[a]) @ d / (d @ d + 1e-12), 0, 1)
        gap = np.linalg.norm(Q[a + 1:b] - Q[a] - t[:, None] * d, axis=1)
        k = int(gap.argmax())
        if gap[k] > tol:
            m = a + 1 + k
            keep.add(m)
            stack += [(a, m), (m, b)]
    return np.array(sorted(keep - ({last} if closed else set())))


def grid_normals(P):
    du = np.gradient(P, axis=0)
    dv = np.gradient(P, axis=1)
    N = np.cross(du, dv)
    L = np.linalg.norm(N, axis=2, keepdims=True)
    good = L[..., 0] > 1e-6
    N = N / np.maximum(L, 1e-9)
    if not good.all():  # pôles et pointes : normale du voisin le plus proche
        idx = np.argwhere(good)
        for i, j in np.argwhere(~good):
            k = idx[np.argmin(((idx - (i, j)) ** 2).sum(1))]
            N[i, j] = N[k[0], k[1]]
    return N


def smooth_curve(xs, ys, x):
    """Interpolation cubique monotone (sans dépendance à scipy)."""
    xs, ys, x = map(lambda a: np.asarray(a, float), (xs, ys, x))
    h = np.diff(xs)
    d = np.diff(ys) / h
    m = np.concatenate([[d[0]], (d[:-1] + d[1:]) / 2, [d[-1]]])
    for k in range(len(d)):
        if d[k] == 0:
            m[k] = m[k + 1] = 0
        else:
            a, b = m[k] / d[k], m[k + 1] / d[k]
            s = a * a + b * b
            if s > 9:
                t = 3 / math.sqrt(s)
                m[k], m[k + 1] = t * a * d[k], t * b * d[k]
    i = np.clip(np.searchsorted(xs, x) - 1, 0, len(h) - 1)
    t = np.clip((x - xs[i]) / h[i], 0, 1)
    return ((2 * t**3 - 3 * t**2 + 1) * ys[i] + (t**3 - 2 * t**2 + t) * h[i] * m[i]
            + (-2 * t**3 + 3 * t**2) * ys[i + 1] + (t**3 - t**2) * h[i] * m[i + 1])


def superellipse(a, b, n, segs, phase=0.0):
    t = np.arange(segs) * TAU / segs + phase
    c, s = np.cos(t), np.sin(t)
    return np.stack([a * np.sign(c) * np.abs(c) ** (2 / n), b * np.sign(s) * np.abs(s) ** (2 / n)], 1)


def rounded_rect(x0, y0, x1, y1, r, segs_corner=10, segs_side=8):
    """Contour (sens direct) d'un rectangle arrondi."""
    pts = []
    for cx, cy, a0, nx, ny in (
        (x1 - r, y0 + r, -90, x1, y1 - r), (x1 - r, y1 - r, 0, x0 + r, y1),
        (x0 + r, y1 - r, 90, x0, y0 + r), (x0 + r, y0 + r, 180, x1 - r, y0),
    ):
        for k in range(segs_corner + 1):
            a = math.radians(a0 + 90 * k / segs_corner)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
        px, py = pts[-1]
        for k in range(1, segs_side):
            pts.append((px + (nx - px) * k / segs_side, py + (ny - py) * k / segs_side))
    return np.array(pts)


def lerp(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


# --------------------------------------------------------------------- export

def shape_hash(mesh):
    """Empreinte de la géométrie et des couleurs (le FBX, lui, contient une date et des identifiants aléatoires)."""
    h = hashlib.sha1()
    for data, attr, width in (
        (mesh.vertices, "co", 3),
        (mesh.loops, "vertex_index", 1),
        *((layer.data, "color", 4) for layer in mesh.color_attributes),
    ):
        buf = np.empty(len(data) * width)
        data.foreach_get(attr, buf)
        h.update((np.round(buf, 3) + 0.0).tobytes())
    return h.hexdigest()[:12]


def export_kind(kind, objs, mesh_dir):
    """Un FBX pour le décor ; tailles et centres (repère Roblox) dans neo_manifest.json."""
    os.makedirs(mesh_dir, exist_ok=True)
    path = os.path.join(mesh_dir, "neo_manifest.json")
    manifest = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {}
    entry = {}
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs:
        co = np.empty(len(ob.data.vertices) * 3)
        ob.data.vertices.foreach_get("co", co)
        co = co.reshape(-1, 3)
        lo, hi = co.min(0), co.max(0)
        s, c = hi - lo, (hi + lo) / 2
        entry[ob.name] = {
            "size": [round(float(x), 4) for x in (s[0], s[2], s[1])],
            "center": [round(float(x), 4) for x in (c[0], c[2], -c[1])],
            "tris": sum(len(p.vertices) - 2 for p in ob.data.polygons),
            "hash": shape_hash(ob.data),
        }
        if entry[ob.name]["tris"] > 20000:
            raise RuntimeError(f"{ob.name} : {entry[ob.name]['tris']} triangles (> 20 000)")
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(mesh_dir, kind + ".fbx"), use_selection=True, object_types={"MESH"},
        axis_forward="-Z", axis_up="Y", apply_scale_options="FBX_SCALE_UNITS", mesh_smooth_type="OFF",
        colors_type="SRGB", prioritize_active_color=True, use_mesh_modifiers=False, bake_space_transform=True,
    )
    manifest[kind] = entry
    with open(path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=1, ensure_ascii=False)
    print("[neo]", kind, {k: v["tris"] for k, v in entry.items()})


# --------------------------------------------------------------------- aperçu

LOOK = {
    "white": ((0.82, 0.84, 0.88), 0.35, 0.0, 0),
    "glass": ((0.06, 0.13, 0.2), 0.08, 0.6, 0),
    "win": ((1.0, 0.72, 0.4), 0.5, 0.0, 3),
    "win2": ((0.6, 0.85, 1.0), 0.5, 0.0, 3),
    "glow": ((0.1, 0.75, 1.0), 0.5, 0.0, 5),
    "green": ((0.16, 0.42, 0.12), 0.8, 0.0, 0),
    "leaves": ((0.2, 0.5, 0.14), 0.8, 0.0, 0),
    "trunk": ((0.22, 0.13, 0.07), 0.9, 0.0, 0),
    "metal": ((0.3, 0.33, 0.38), 0.3, 0.9, 0),
    "dark": ((0.03, 0.035, 0.05), 0.3, 0.2, 0),
    "petals": ((1.0, 0.45, 0.7), 0.6, 0.0, 0),
    "holo": ((0.15, 0.6, 1.0), 0.5, 0.0, 1.5),
    "rock": ((0.6, 0.6, 0.62), 0.9, 0.0, 0),
    "wood": ((0.45, 0.25, 0.12), 0.5, 0.0, 0),
    # intérieur des studios (studio_interior.py)
    "copper": ((0.75, 0.36, 0.2), 0.3, 0.9, 0),
    "clear": ((0.75, 0.88, 1.0), 0.05, 0.0, 0),
    "screen": ((0.02, 0.03, 0.06), 0.15, 0.3, 0),
    "crystal": ((0.45, 0.75, 1.0), 0.05, 0.1, 0.6),
    "fabric": ((0.2, 0.22, 0.3), 0.9, 0.0, 0),
    "neon": ((0.1, 0.75, 1.0), 0.5, 0.0, 4),
    "beam": ((1.0, 1.0, 1.0), 0.5, 0.0, 1.2),
}


def paint(ob):
    suffix = ob.name.rsplit("_", 1)[-1]
    color, rough, metal, emit = LOOK.get(suffix, LOOK["white"])
    m = bpy.data.materials.new(ob.name)
    m.use_nodes = True
    m.use_backface_culling = suffix in ("leaves", "petals", "green")
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    mul = nt.nodes.new("ShaderNodeVectorMath")
    mul.operation = "MULTIPLY"
    mul.inputs[1].default_value = color
    nt.links.new(vc.outputs["Color"], mul.inputs[0])
    nt.links.new(mul.outputs[0], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        nt.links.new(mul.outputs[0], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emit
    if suffix == "clear":
        bsdf.inputs["Alpha"].default_value = 0.22
        m.surface_render_method = "BLENDED"
    ob.data.materials.clear()
    ob.data.materials.append(m)


def render(path, objs, view=(1, 1.6, 0.7), res=(900, 900), fill=1.25):
    """Rend une image des objets donnés (les autres sont masqués)."""
    scene = bpy.context.scene
    if scene.world is None or "neo" not in scene.world.name:
        w = bpy.data.worlds.new("neo")
        scene.world = w
        w.use_nodes = True
        bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
        bg.inputs["Color"].default_value = (0.35, 0.5, 0.8, 1)
        bg.inputs["Strength"].default_value = 0.7
        d = bpy.data.lights.new("neo_sun", "SUN")
        d.energy, d.color, d.angle = 4, (1, 0.86, 0.7), 0.05
        o = bpy.data.objects.new("neo_sun", d)
        o.rotation_euler = (math.radians(52), 0, math.radians(120))
        scene.collection.objects.link(o)
        cam = bpy.data.objects.new("neo_cam", bpy.data.cameras.new("neo_cam"))
        cam.data.clip_end = 20000
        scene.collection.objects.link(cam)
        scene.camera = cam
        for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
            try:
                scene.render.engine = eng
                break
            except TypeError:
                pass
        scene.render.image_settings.file_format = "JPEG"
    shown = set(objs)
    lo, hi = np.full(3, 1e9), np.full(3, -1e9)
    for ob in scene.objects:
        if ob.type == "MESH":
            ob.hide_render = ob not in shown
            if ob in shown:
                for b in ob.bound_box:
                    p = np.array(ob.matrix_world @ Vector(b))
                    lo, hi = np.minimum(lo, p), np.maximum(hi, p)
    ctr = (lo + hi) / 2
    rad = np.linalg.norm(hi - lo) / 2
    cam = scene.camera
    d = np.array(view, float)
    d /= np.linalg.norm(d)
    scene.render.resolution_x, scene.render.resolution_y = res
    dist = rad * fill / math.tan(cam.data.angle / 2)
    cam.location = ctr + d * dist
    cam.data.clip_start = max(0.1, dist * 0.01)
    cam.rotation_euler = Vector(-d).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
