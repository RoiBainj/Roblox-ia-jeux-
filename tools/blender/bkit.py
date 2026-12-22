"""Outils partagés des scripts de décors Blender (1 mètre = 1 stud, Blender Z-haut)."""

import json
import math
import os

import bmesh
import bpy
from mathutils import Vector


def srgb(r, g, b):
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return (lin(r), lin(g), lin(b))


def material(name, color, rough=0.5, metal=0.0, emit=0.0, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if alpha < 1:
        bsdf.inputs["Alpha"].default_value = alpha
        bsdf.inputs["Transmission Weight"].default_value = 0.6
    if emit > 0:
        bsdf.inputs["Emission Color"].default_value = (*color, 1)
        bsdf.inputs["Emission Strength"].default_value = emit
    return m


def new_obj(name, bm, mat, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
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


def bevel(ob, width=0.06, segments=2, angle=35):
    m = ob.modifiers.new("Bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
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


def lathe(name, profile, segs, mat, smooth=True, cap_top=True, cap_bottom=True):
    """Solide de révolution autour de Z. profile = [(rayon, z), ...] de bas en haut."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        if r <= 1e-4:
            rings.append([bm.verts.new((0, 0, z))])
        else:
            rings.append([bm.verts.new((math.cos(a) * r, math.sin(a) * r, z))
                          for a in (2 * math.pi * k / segs for k in range(segs))])
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 and len(b) == 1:
            continue
        if len(a) == 1:
            for k in range(segs):
                bm.faces.new((a[0], b[k], b[(k + 1) % segs]))
        elif len(b) == 1:
            for k in range(segs):
                bm.faces.new((a[k], a[(k + 1) % segs], b[0]))
        else:
            for k in range(segs):
                bm.faces.new((a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]))
    if cap_bottom and len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if cap_top and len(rings[-1]) > 1:
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_obj(name, bm, mat, smooth)


def cylinder(name, r, h, segs, mat, z0=0.0, r_top=None):
    return lathe(name, [(r, z0), (r if r_top is None else r_top, z0 + h)], segs, mat)


def export_groups(groups, mesh_dir):
    """Exporte chaque pièce en FBX et fusionne leurs tailles / centres dans manifest.json."""
    path = os.path.join(mesh_dir, "manifest.json")
    manifest = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {}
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
            pts = [ob.matrix_world @ v.co - Vector((gx, 0, 0)) for v in ob.data.vertices]
            lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
            hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
            size, ctr = hi - lo, (hi + lo) / 2
            manifest[ob.name] = {
                "group": group,
                # Blender (x, y, z) -> Roblox (x, z, -y)
                "size": [round(size.x, 3), round(size.z, 3), round(size.y, 3)],
                "center": [round(ctr.x, 3), round(ctr.z, 3), round(-ctr.y, 3)],
                "tris": sum(len(p.vertices) - 2 for p in ob.data.polygons),
            }
            saved = ob.location.copy()
            ob.location = (saved.x - gx, saved.y, saved.z)
            bpy.ops.export_scene.fbx(
                filepath=os.path.join(mesh_dir, ob.name + ".fbx"),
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
    with open(path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, ensure_ascii=False)
    return manifest


def preview(shots, shot_dir, ground_color=(70, 150, 85), lights=()):
    scene = bpy.context.scene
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
    for kind, loc, color, energy in lights:
        d = bpy.data.lights.new("l", kind)
        d.energy = energy
        d.color = color
        o = bpy.data.objects.new("l", d)
        o.location = loc
        scene.collection.objects.link(o)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=60)
    new_obj("ground", bm, material("ground", srgb(*ground_color), 0.9))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 40
    scene.collection.objects.link(cam)
    scene.camera = cam
    engines = [i.identifier for i in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "CYCLES"):
        if eng in engines:
            try:
                scene.render.engine = eng
                break
            except TypeError:
                pass
    vts = [i.identifier for i in bpy.types.ColorManagedViewSettings.bl_rna.properties["view_transform"].enum_items]
    if "AgX" in vts:
        scene.view_settings.view_transform = "AgX"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 800
    scene.render.image_settings.file_format = "PNG"
    for name, (loc, tgt) in shots.items():
        cam.location = loc
        cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(shot_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
