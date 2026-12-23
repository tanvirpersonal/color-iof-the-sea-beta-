# Builds the world landmarks, captain, marine life, and nautical props for Color of the Sea.
# Run from repo root:
#   blender -b --factory-startup --python-exit-code 1 -P tools/make_world_models.py
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix, Euler

assert bpy.app.version >= (5, 0, 0), f"Expected Blender 5.x, got {bpy.app.version_string}"

PROJECT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(PROJECT, "models")
os.makedirs(OUT, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for col in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for item in list(col):
            if item.users == 0:
                col.remove(item)


def make_mat(name, rgba, rough=0.82, metal=0.0, emission=None, emission_strength=0.0, alpha=1.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_backface_culling = False
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (rgba[0], rgba[1], rgba[2], 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    if alpha < 0.99:
        bsdf.inputs["Alpha"].default_value = alpha
        if hasattr(m, "blend_method"):
            m.blend_method = "BLEND"
    return m


def link_bm(name, bm, mat, smooth=False, parent=None, location=(0, 0, 0), rotation=(0, 0, 0)):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if mat is not None:
        me.materials.append(mat)
    if smooth:
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    ob = bpy.data.objects.new(name, me)
    ob.location = location
    ob.rotation_euler = rotation
    bpy.context.scene.collection.objects.link(ob)
    if parent is not None:
        ob.parent = parent
    return ob


def add_box(bm, size, center=(0, 0, 0), rot=(0, 0, 0), bevel=0.0):
    mat = Matrix.Translation(center) @ Euler(rot, "XYZ").to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1.0))
    ret = bmesh.ops.create_cube(bm, size=1.0, matrix=mat)
    verts = ret["verts"]
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    return verts


def add_cyl(bm, r1, r2, h, segs=12, center=(0, 0, 0), rot=(0, 0, 0), cap=True):
    mat = Matrix.Translation(center) @ Euler(rot, "XYZ").to_matrix().to_4x4()
    ret = bmesh.ops.create_cone(
        bm, cap_ends=cap, cap_tris=False, segments=segs,
        radius1=r1, radius2=r2, depth=h, matrix=mat,
    )
    return ret["verts"]


def add_uv_sphere(bm, radius, segs=12, rings=8, center=(0, 0, 0), scale=(1, 1, 1)):
    mat = Matrix.Translation(center) @ Matrix.Diagonal((*scale, 1.0))
    ret = bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius, matrix=mat)
    return ret["verts"]


def add_tube(bm, points, radii, sides=10, caps=True):
    pts = [Vector(p) for p in points]
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if d.length < 1e-6:
            d = Vector((0, 0, 1))
        ref = Vector((1, 0, 0)) if abs(d.x) < 0.9 else Vector((0, 1, 0))
        a = d.cross(ref).normalized()
        b = d.cross(a).normalized()
        ring = []
        r = radii[i]
        rx, ry = r if isinstance(r, (tuple, list)) else (r, r)
        for s in range(sides):
            t = math.tau * s / sides
            ring.append(bm.verts.new(p + a * (math.cos(t) * rx) + b * (math.sin(t) * ry)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(sides):
            sn = (s + 1) % sides
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    if caps and len(rings) >= 2:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])


def add_loft(bm, profiles, closed=True):
    """profiles: list of list of Vector, each same length."""
    rings = [[bm.verts.new(Vector(p)) for p in prof] for prof in profiles]
    n = len(rings[0])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(n):
            sn = (s + 1) % n
            if s == n - 1 and not closed:
                continue
            bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
    if closed and len(rings) >= 2:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])


def export_glb(filename, objects=None):
    filepath = os.path.join(OUT, filename + ".glb")
    bpy.context.view_layer.update()
    if objects is None:
        objects = list(bpy.context.scene.objects)
    tris = 0
    for o in objects:
        if o.type == "MESH":
            o.data.calc_loop_triangles()
            tris += len(o.data.loop_triangles)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
    )
    size_kb = os.path.getsize(filepath) / 1024.0
    print(f"EXPORTED {filename}.glb | objs={len(objects)} | tris={tris} | {size_kb:.1f} KB")


def make_empty(name, location=(0, 0, 0), parent=None):
    e = bpy.data.objects.new(name, None)
    e.location = location
    bpy.context.scene.collection.objects.link(e)
    if parent is not None:
        e.parent = parent
    return e


def join_parts_by_mat(name, parts, parent=None, location=(0, 0, 0), smooth_mats=()):
    """parts: list of (bmesh, material). Merges into one multi-material mesh."""
    objs = []
    for idx, (bm, mat) in enumerate(parts):
        ob = link_bm(f"{name}_p{idx}", bm, mat, smooth=(mat.name in smooth_mats))
        objs.append(ob)
    if not objs:
        return None
    base = objs[0]
    if len(objs) > 1:
        with bpy.context.temp_override(
            active_object=base,
            object=base,
            selected_objects=objs,
            selected_editable_objects=objs,
        ):
            bpy.ops.object.join()
    base.name = base.data.name = name
    base.location = location
    if parent is not None:
        base.parent = parent
    return base


# ---------------------------------------------------------------------------
# 1. CAPTAIN (Articulated 3D Pirate Captain with Tricorn Hat, Coat, Lantern)
#    Godot forward = -Z -> Blender forward = +Y, up = +Z
# ---------------------------------------------------------------------------
def build_captain():
    clear_scene()
    m_coat = make_mat("captain_coat", (0.42, 0.055, 0.05), 0.78)
    m_coat_dark = make_mat("captain_coat_dark", (0.24, 0.025, 0.025), 0.82)
    m_shirt = make_mat("captain_shirt", (0.86, 0.80, 0.68), 0.86)
    m_pants = make_mat("captain_pants", (0.09, 0.085, 0.08), 0.85)
    m_boot = make_mat("captain_boot", (0.07, 0.045, 0.028), 0.58)
    m_leather = make_mat("captain_leather", (0.16, 0.09, 0.04), 0.65)
    m_skin = make_mat("captain_skin", (0.64, 0.44, 0.30), 0.72)
    m_beard = make_mat("captain_beard", (0.09, 0.06, 0.04), 0.88)
    m_hat = make_mat("captain_hat", (0.045, 0.04, 0.042), 0.75)
    m_gold = make_mat("captain_gold", (0.88, 0.68, 0.24), 0.28, 0.92)
    m_plume = make_mat("captain_plume", (0.94, 0.88, 0.74), 0.72)
    m_lantern_glow = make_mat("lantern_glow", (1.0, 0.76, 0.34), 0.25, 0.0, emission=(1.0, 0.66, 0.22), emission_strength=2.4)

    root = make_empty("CaptainRoot")

    # Torso (pelvis at z=0.82, shoulders at z=1.42)
    bm_coat = bmesh.new()
    # Flared captain's coat body
    add_cyl(bm_coat, 0.24, 0.26, 0.56, 12, center=(0, 0, 1.14))
    # Flared coat tails (open slightly in front)
    add_cyl(bm_coat, 0.32, 0.25, 0.32, 12, center=(0, -0.02, 0.74))
    # Wide turned-up collar
    add_cyl(bm_coat, 0.17, 0.20, 0.10, 10, center=(0, -0.01, 1.43))

    bm_shirt = bmesh.new()
    add_box(bm_shirt, (0.14, 0.10, 0.42), center=(0, 0.18, 1.18), bevel=0.02)
    # Cravat / scarf knot
    add_uv_sphere(bm_shirt, 0.075, 8, 6, center=(0, 0.21, 1.37), scale=(1.1, 0.7, 1.2))

    bm_belt = bmesh.new()
    add_cyl(bm_belt, 0.255, 0.255, 0.09, 14, center=(0, 0, 0.90))
    # Diagonal baldric sash across chest
    add_box(bm_belt, (0.08, 0.48, 0.03), center=(0, 0.01, 1.16), rot=(0.0, 0.72, 0.0), bevel=0.008)

    bm_gold = bmesh.new()
    # Belt buckle
    add_box(bm_gold, (0.11, 0.05, 0.11), center=(0, 0.255, 0.90), bevel=0.012)
    # Coat buttons & epaulettes
    for side in (-1, 1):
        add_box(bm_gold, (0.15, 0.12, 0.04), center=(side * 0.25, 0.0, 1.43), rot=(0, -side * 0.22, 0), bevel=0.01)
        for bz in (1.02, 1.14, 1.26, 1.35):
            add_uv_sphere(bm_gold, 0.022, 6, 5, center=(side * 0.095, 0.235, bz))

    join_parts_by_mat(
        "Torso",
        [(bm_coat, m_coat), (bm_shirt, m_shirt), (bm_belt, m_leather), (bm_gold, m_gold)],
        parent=root,
        smooth_mats=("captain_coat", "captain_shirt", "captain_gold"),
    )

    # Head & Tricorn Hat (pivot at neck z=1.45)
    head_pivot = make_empty("Head", location=(0, 0, 1.46), parent=root)
    bm_skin = bmesh.new()
    add_cyl(bm_skin, 0.075, 0.075, 0.10, 10, center=(0, 0, 0.04))
    add_uv_sphere(bm_skin, 0.145, 14, 10, center=(0, 0.01, 0.18), scale=(0.92, 1.0, 1.08))
    # Nose
    add_box(bm_skin, (0.035, 0.06, 0.055), center=(0, 0.155, 0.175), rot=(0.25, 0, 0), bevel=0.008)

    bm_beard = bmesh.new()
    # Full captain's beard + mustache + hair back
    add_uv_sphere(bm_beard, 0.125, 10, 8, center=(0, 0.045, 0.105), scale=(0.95, 0.85, 0.9))
    add_box(bm_beard, (0.12, 0.045, 0.035), center=(0, 0.145, 0.14), bevel=0.01)
    add_uv_sphere(bm_beard, 0.14, 10, 8, center=(0, -0.045, 0.17), scale=(1.02, 0.85, 1.0))
    # Eye patch + strap
    add_cyl(bm_beard, 0.032, 0.032, 0.02, 8, center=(0.052, 0.135, 0.205), rot=(math.pi / 2, 0, -0.25))

    bm_hat = bmesh.new()
    # Hat crown
    add_cyl(bm_hat, 0.16, 0.145, 0.15, 14, center=(0, 0.0, 0.35))
    # Sculpted Tricorn brim: 3 upturned corners (front point +Y, back-left, back-right)
    pts_in, pts_out = [], []
    segs = 24
    for i in range(segs):
        ang = math.tau * i / segs + math.pi / 2.0  # i=0 points +Y (front)
        tri = math.cos(3.0 * (ang - math.pi / 2.0))
        r_out = 0.28 + 0.085 * max(tri, -0.2)
        z_lift = 0.075 * (1.0 - max(tri, 0.0)) + 0.02 * max(tri, 0.0)
        pts_in.append(Vector((math.cos(ang) * 0.14, math.sin(ang) * 0.14, 0.29)))
        pts_out.append(Vector((math.cos(ang) * r_out, math.sin(ang) * r_out, 0.29 + z_lift)))
    add_loft(bm_hat, [pts_in, pts_out], closed=True)
    # Thickness beneath brim
    pts_out_low = [p - Vector((0, 0, 0.026)) for p in pts_out]
    pts_in_low = [p - Vector((0, 0, 0.022)) for p in pts_in]
    add_loft(bm_hat, [pts_out, pts_out_low, pts_in_low], closed=True)

    bm_hat_gold = bmesh.new()
    add_cyl(bm_hat_gold, 0.162, 0.162, 0.03, 14, center=(0, 0, 0.305))
    # Gold emblem at front of tricorn
    add_uv_sphere(bm_hat_gold, 0.035, 8, 6, center=(0, 0.165, 0.35), scale=(1.0, 0.5, 1.0))

    bm_plume = bmesh.new()
    add_tube(
        bm_plume,
        [(-0.14, 0.02, 0.34), (-0.21, -0.05, 0.43), (-0.25, -0.15, 0.47), (-0.24, -0.25, 0.44)],
        [(0.015, 0.015), (0.045, 0.02), (0.055, 0.02), (0.012, 0.01)],
        sides=8,
    )

    join_parts_by_mat(
        "HeadMesh",
        [
            (bm_skin, m_skin),
            (bm_beard, m_beard),
            (bm_hat, m_hat),
            (bm_hat_gold, m_gold),
            (bm_plume, m_plume),
        ],
        parent=head_pivot,
        smooth_mats=("captain_skin", "captain_hat", "captain_plume", "captain_gold"),
    )

    # Legs (hip pivots at z=0.80, feet at z=0)
    for side, lname in ((-1, "LegL"), (1, "LegR")):
        hip = make_empty(lname, location=(side * 0.135, 0, 0.80), parent=root)
        bm_p = bmesh.new()
        add_cyl(bm_p, 0.088, 0.098, 0.38, 10, center=(0, 0, -0.19))
        bm_b = bmesh.new()
        # Boot cuff & shaft & foot
        add_cyl(bm_b, 0.075, 0.098, 0.36, 10, center=(0, 0, -0.54))
        add_cyl(bm_b, 0.105, 0.112, 0.08, 10, center=(0, 0, -0.38))
        add_box(bm_b, (0.125, 0.26, 0.11), center=(0, 0.055, -0.745), bevel=0.02)
        join_parts_by_mat(
            f"{lname}Mesh",
            [(bm_p, m_pants), (bm_b, m_boot)],
            parent=hip,
            smooth_mats=("captain_pants", "captain_boot"),
        )

    # Arms (shoulder pivots at z=1.36)
    for side, aname in ((-1, "ArmL"), (1, "ArmR")):
        sh = make_empty(aname, location=(side * 0.275, 0, 1.36), parent=root)
        bm_sl = bmesh.new()
        add_uv_sphere(bm_sl, 0.095, 10, 8, center=(0, 0, -0.02))
        add_cyl(bm_sl, 0.072, 0.088, 0.44, 10, center=(0, 0, -0.24))
        bm_cuff = bmesh.new()
        add_cyl(bm_cuff, 0.092, 0.085, 0.11, 10, center=(0, 0, -0.45))
        bm_hand = bmesh.new()
        add_uv_sphere(bm_hand, 0.062, 8, 6, center=(0, 0.02, -0.54), scale=(0.9, 1.0, 1.15))
        join_parts_by_mat(
            f"{aname}Mesh",
            [(bm_sl, m_coat), (bm_cuff, m_coat_dark), (bm_hand, m_skin)],
            parent=sh,
            smooth_mats=("captain_coat", "captain_skin"),
        )
        if aname == "ArmL":
            # Brass hand lantern hung from left hand!
            l_root = make_empty("HandLantern", location=(0, 0.06, -0.56), parent=sh)
            bm_lg = bmesh.new()
            add_cyl(bm_lg, 0.08, 0.065, 0.04, 8, center=(0, 0, -0.05))
            add_cyl(bm_lg, 0.06, 0.09, 0.07, 8, center=(0, 0, -0.25))
            for k in range(4):
                ang = k * math.pi / 2.0 + math.pi / 4.0
                add_cyl(bm_lg, 0.008, 0.008, 0.18, 6, center=(math.cos(ang) * 0.065, math.sin(ang) * 0.065, -0.15))
            bm_gl = bmesh.new()
            add_cyl(bm_gl, 0.055, 0.055, 0.16, 8, center=(0, 0, -0.15))
            join_parts_by_mat("LanternMesh", [(bm_lg, m_gold), (bm_gl, m_lantern_glow)], parent=l_root)

    export_glb("captain")


# ---------------------------------------------------------------------------
# 2. PORT HAVEN (Tavern/Shipyard, Wooden Pier, Coastal Striped Lighthouse)
# ---------------------------------------------------------------------------
def build_port_haven():
    clear_scene()
    m_stucco = make_mat("port_stucco", (0.86, 0.80, 0.67), 0.88)
    m_stone = make_mat("port_stone", (0.48, 0.46, 0.42), 0.92)
    m_timber = make_mat("port_timber", (0.24, 0.14, 0.065), 0.82)
    m_plank = make_mat("port_plank", (0.38, 0.26, 0.14), 0.84)
    m_roof = make_mat("port_roof", (0.52, 0.16, 0.09), 0.76)
    m_red_stripe = make_mat("port_red", (0.64, 0.11, 0.08), 0.78)
    m_white_stripe = make_mat("port_white", (0.92, 0.89, 0.83), 0.82)
    m_iron = make_mat("port_iron", (0.14, 0.14, 0.16), 0.48, 0.85)
    m_gold = make_mat("port_gold", (0.88, 0.68, 0.25), 0.30, 0.88)
    m_glow = make_mat("port_glow", (1.0, 0.78, 0.36), 0.22, 0.0, emission=(1.0, 0.72, 0.28), emission_strength=2.2)

    root = make_empty("PortHaven")

    # -- Building: Harbour Master's Tavern & Shipyard Office at (0, 5.5, 0) (Godot z=-5.5) --
    bx, by = 0.0, 5.2
    bm_stucco = bmesh.new()
    bm_stone = bmesh.new()
    bm_timber = bmesh.new()
    bm_plank = bmesh.new()
    bm_roof = bmesh.new()
    bm_glow = bmesh.new()
    bm_iron = bmesh.new()
    bm_gold = bmesh.new()

    # Stone foundation plinth (extends slightly below z=0 so it never floats on slopes!)
    add_box(bm_stone, (7.6, 5.8, 2.2), center=(bx, by, -0.55), bevel=0.06)
    # Main stucco walls (2 stories)
    add_box(bm_stucco, (7.0, 5.2, 4.4), center=(bx, by, 2.75), bevel=0.03)
    # Chimney
    add_box(bm_stone, (0.95, 0.95, 6.8), center=(bx + 2.8, by + 1.6, 3.6), bevel=0.04)

    # Half-timber beams framing walls
    for x in (bx - 3.48, bx - 1.2, bx + 1.2, bx + 3.48):
        add_box(bm_timber, (0.24, 5.36, 4.5), center=(x, by, 2.75), bevel=0.02)
    for z in (0.65, 2.85, 4.92):
        add_box(bm_timber, (7.22, 5.42, 0.24), center=(bx, by, z), bevel=0.02)

    # Pitched terracotta gable roof
    # Build two sloped roof slabs + gable infill triangles
    ridge_z = 6.9
    eave_z = 4.9
    half_span = 3.1
    roof_len = 8.1
    slope_len = math.hypot(half_span, ridge_z - eave_z)
    angle = math.atan2(ridge_z - eave_z, half_span)
    for side in (-1, 1):
        add_box(
            bm_roof,
            (roof_len, slope_len, 0.22),
            center=(bx, by + side * half_span * 0.5, (ridge_z + eave_z) * 0.5 + 0.08),
            rot=(-side * angle, 0, 0),
            bevel=0.03,
        )
    # Ridge cap beam
    add_box(bm_roof, (roof_len + 0.15, 0.36, 0.28), center=(bx, by, ridge_z + 0.15), bevel=0.03)
    # Gable triangular wall ends
    for gx in (bx - 3.45, bx + 3.45):
        for step in range(4):
            w = 5.0 * (1.0 - step / 4.2)
            add_box(bm_stucco, (0.16, w, 0.52), center=(gx, by, 5.15 + step * 0.45))

    # Front timber porch/veranda (facing -Y -> Godot +Z toward harbour)
    add_box(bm_plank, (7.2, 2.2, 0.22), center=(bx, by - 3.5, 0.58), bevel=0.02)
    add_box(bm_stone, (7.2, 2.2, 1.3), center=(bx, by - 3.5, -0.15), bevel=0.04)
    # Porch roof awning
    add_box(bm_roof, (7.4, 2.4, 0.16), center=(bx, by - 3.5, 3.05), rot=(0.24, 0, 0), bevel=0.02)
    # Porch posts
    for px in (bx - 3.3, bx - 1.3, bx + 1.3, bx + 3.3):
        add_box(bm_timber, (0.22, 0.22, 2.4), center=(px, by - 4.45, 1.75), bevel=0.02)
    # Porch railing
    for rx in (bx - 2.3, bx + 2.3):
        add_box(bm_timber, (2.0, 0.12, 0.10), center=(rx, by - 4.45, 1.45), bevel=0.01)
        for bx_i in range(4):
            add_box(bm_timber, (0.08, 0.08, 0.8), center=(rx - 0.75 + bx_i * 0.5, by - 4.45, 1.05))

    # Front doorway + warm glowing windows
    add_box(bm_timber, (1.35, 0.26, 2.25), center=(bx, by - 2.58, 1.72), bevel=0.03)
    add_box(bm_iron, (0.14, 0.08, 0.14), center=(bx + 0.42, by - 2.74, 1.65))
    for wx, wz in ((bx - 2.2, 1.95), (bx + 2.2, 1.95), (bx - 2.1, 3.95), (bx, 3.95), (bx + 2.1, 3.95)):
        add_box(bm_timber, (1.15, 0.24, 1.15), center=(wx, by - 2.58, wz), bevel=0.02)
        add_box(bm_glow, (0.88, 0.28, 0.88), center=(wx, by - 2.58, wz))
        # Window mullions
        add_box(bm_timber, (0.08, 0.30, 0.96), center=(wx, by - 2.58, wz))
        add_box(bm_timber, (0.96, 0.30, 0.08), center=(wx, by - 2.58, wz))

    # Hanging Tavern Sign + Counter Desk where the Harbour Master stands at (0, 0, 0)
    add_box(bm_timber, (0.14, 1.3, 0.14), center=(bx + 1.9, by - 4.95, 2.65), bevel=0.01)
    add_box(bm_plank, (0.10, 1.1, 0.75), center=(bx + 1.9, by - 5.15, 2.15), bevel=0.02)
    add_box(bm_gold, (0.14, 0.55, 0.45), center=(bx + 1.9, by - 5.15, 2.15), bevel=0.01)

    # Harbour Master trading stall/counter near origin (0, 0, 0)
    add_box(bm_plank, (2.6, 0.95, 1.05), center=(0.0, 0.4, 0.52), bevel=0.025)
    add_box(bm_timber, (2.8, 1.12, 0.12), center=(0.0, 0.4, 1.08), bevel=0.02)
    # Cargo crates & barrels beside stall
    add_box(bm_plank, (0.85, 0.85, 0.85), center=(-2.1, 0.9, 0.42), rot=(0, 0, 0.25), bevel=0.03)
    add_box(bm_plank, (0.68, 0.68, 0.68), center=(-2.0, 0.9, 1.18), rot=(0, 0, -0.35), bevel=0.03)
    add_cyl(bm_timber, 0.34, 0.34, 0.92, 10, center=(1.95, 0.6, 0.46))
    add_cyl(bm_iron, 0.36, 0.36, 0.06, 10, center=(1.95, 0.6, 0.25))
    add_cyl(bm_iron, 0.36, 0.36, 0.06, 10, center=(1.95, 0.6, 0.68))

    # Flagpole with golden harbour pennant
    add_cyl(bm_timber, 0.11, 0.16, 11.0, 10, center=(-4.8, 1.0, 5.0))
    add_uv_sphere(bm_gold, 0.22, 8, 6, center=(-4.8, 1.0, 10.6))
    add_box(bm_gold, (2.6, 0.08, 1.3), center=(-3.5, 1.0, 9.7), bevel=0.01)

    # -- Coastal Striped Stone Lighthouse at (6.5, 2.5, 0) --
    lx, ly = 6.5, 2.5
    bm_red = bmesh.new()
    bm_white = bmesh.new()
    # Heavy stone foundation base
    add_cyl(bm_stone, 2.55, 2.25, 3.0, 14, center=(lx, ly, 0.4))
    # 5 alternating red & white tower bands (z = 1.9 .. 12.9)
    bands = 5
    for bi in range(bands):
        z0 = 1.9 + bi * 2.2
        r0 = 2.15 - bi * 0.18
        r1 = 2.15 - (bi + 1) * 0.18
        target_bm = bm_white if bi % 2 == 0 else bm_red
        add_cyl(target_bm, r0, r1, 2.22, 14, center=(lx, ly, z0 + 1.1))
    # Gallery platform + railing
    add_cyl(bm_stone, 1.65, 1.78, 0.45, 14, center=(lx, ly, 13.1))
    add_cyl(bm_iron, 1.72, 1.72, 0.08, 14, center=(lx, ly, 14.0), cap=False)
    for k in range(10):
        ang = math.tau * k / 10.0
        add_cyl(bm_iron, 0.04, 0.04, 0.72, 6, center=(lx + math.cos(ang) * 1.68, ly + math.sin(ang) * 1.68, 13.65))
    # Octagonal lantern glass room + copper dome roof
    add_cyl(bm_glow, 1.05, 1.05, 1.65, 8, center=(lx, ly, 14.15))
    for k in range(8):
        ang = math.tau * k / 8.0
        add_cyl(bm_iron, 0.06, 0.06, 1.75, 6, center=(lx + math.cos(ang) * 1.08, ly + math.sin(ang) * 1.08, 14.15))
    add_cyl(bm_red, 1.32, 0.18, 1.45, 8, center=(lx, ly, 15.65))
    add_uv_sphere(bm_gold, 0.24, 8, 6, center=(lx, ly, 16.45))

    join_parts_by_mat(
        "PortHavenMesh",
        [
            (bm_stucco, m_stucco),
            (bm_stone, m_stone),
            (bm_timber, m_timber),
            (bm_plank, m_plank),
            (bm_roof, m_roof),
            (bm_red, m_red_stripe),
            (bm_white, m_white_stripe),
            (bm_iron, m_iron),
            (bm_gold, m_gold),
            (bm_glow, m_glow),
        ],
        parent=root,
        smooth_mats=("port_red", "port_white", "port_gold"),
    )

    # Named marker for Godot to attach rotating lighthouse beam & point light!
    make_empty("LighthouseBeacon", location=(lx, ly, 14.2), parent=root)

    export_glb("port_haven")


# ---------------------------------------------------------------------------
# 3. RUINS TEMPLE (Ancient Overgrown Sea Temple + Golden Sun Idol)
# ---------------------------------------------------------------------------
def build_ruins_temple():
    clear_scene()
    m_stone = make_mat("ruin_stone", (0.37, 0.36, 0.32), 0.94)
    m_moss = make_mat("ruin_moss", (0.18, 0.31, 0.14), 0.92)
    m_gold = make_mat("ruin_gold", (0.94, 0.72, 0.18), 0.22, 0.95, emission=(0.85, 0.56, 0.10), emission_strength=0.45)

    root = make_empty("RuinsTemple")
    bm_stone = bmesh.new()
    bm_moss = bmesh.new()

    # 3 stepped temple plinths (bottom extends below z=0 to sit flush on uneven slopes)
    add_cyl(bm_stone, 6.2, 5.9, 1.6, 8, center=(0, 0, -0.45))
    add_cyl(bm_stone, 5.1, 4.9, 0.45, 8, center=(0, 0, 0.52))
    add_cyl(bm_moss, 5.15, 4.95, 0.10, 8, center=(0, 0, 0.74))

    # 8 weathered temple columns around the circle, varying intact/broken heights + architraves
    heights = [4.6, 4.6, 2.2, 3.6, 4.6, 4.6, 1.7, 3.1]
    col_r = 4.25
    for i, h in enumerate(heights):
        ang = i * math.tau / 8.0
        cx, cy = math.cos(ang) * col_r, math.sin(ang) * col_r
        # Base block
        add_box(bm_stone, (1.05, 1.05, 0.38), center=(cx, cy, 0.88), rot=(0, 0, ang), bevel=0.04)
        # Fluted/faceted shaft
        add_cyl(bm_stone, 0.40, 0.34, h, 8, center=(cx, cy, 1.02 + h * 0.5))
        if h >= 4.5:
            # Capital block
            add_box(bm_stone, (1.12, 1.12, 0.34), center=(cx, cy, 1.02 + h + 0.14), rot=(0, 0, ang), bevel=0.04)
            add_box(bm_moss, (1.0, 1.0, 0.08), center=(cx, cy, 1.02 + h + 0.33), rot=(0, 0, ang))
    # Stone lintel architraves bridging intact pairs (0-1) and (4-5)
    for a_i, b_i in ((0, 1), (4, 5)):
        a0, a1 = a_i * math.tau / 8.0, b_i * math.tau / 8.0
        p0 = Vector((math.cos(a0) * col_r, math.sin(a0) * col_r, 5.98))
        p1 = Vector((math.cos(a1) * col_r, math.sin(a1) * col_r, 5.98))
        mid = (p0 + p1) * 0.5
        span = (p1 - p0).length + 1.0
        yaw = math.atan2(p1.y - p0.y, p1.x - p0.x)
        add_box(bm_stone, (span, 0.92, 0.56), center=mid, rot=(0, 0, yaw), bevel=0.05)
        add_box(bm_moss, (span * 0.92, 0.82, 0.10), center=mid + Vector((0, 0, 0.30)), rot=(0, 0, yaw))

    # Fallen broken column drum resting beside the temple
    add_cyl(bm_stone, 0.38, 0.36, 2.2, 8, center=(2.4, -3.5, 0.65), rot=(1.35, 0.25, 0.5))

    # Central stepped stone altar
    add_box(bm_stone, (2.0, 2.0, 0.42), center=(0, 0, 0.95), bevel=0.05)
    add_box(bm_stone, (1.35, 1.35, 0.92), center=(0, 0, 1.55), bevel=0.05)
    add_box(bm_moss, (1.42, 1.42, 0.08), center=(0, 0, 2.02))

    join_parts_by_mat("TempleStone", [(bm_stone, m_stone), (bm_moss, m_moss)], parent=root)

    # Golden Sun Idol as its own child object so Godot can bob/rotate/hide it after looting!
    bm_idol = bmesh.new()
    add_cyl(bm_idol, 0.24, 0.18, 0.30, 8, center=(0, 0, 0.15))
    add_uv_sphere(bm_idol, 0.24, 10, 8, center=(0, 0, 0.52), scale=(0.85, 0.72, 1.15))
    # Sunburst crown rays
    for k in range(7):
        ang = -math.pi * 0.45 + k * math.pi * 0.9 / 6.0
        add_cyl(bm_idol, 0.045, 0.01, 0.30, 6, center=(math.sin(ang) * 0.26, 0, 0.70 + math.cos(ang) * 0.22), rot=(0, ang, 0))
    link_bm("GoldenIdol", bm_idol, m_gold, smooth=True, parent=root, location=(0, 0, 2.15))

    export_glb("ruins_temple")


# ---------------------------------------------------------------------------
# 4. SHIPWRECK SHORE (Dramatic Half-Buried Broken Hull + Snapped Mast)
# ---------------------------------------------------------------------------
def build_shipwreck_shore():
    clear_scene()
    m_wood = make_mat("wreck_wood", (0.20, 0.13, 0.075), 0.90)
    m_wood_wet = make_mat("wreck_wood_wet", (0.12, 0.08, 0.048), 0.78)
    m_sail = make_mat("wreck_sail", (0.68, 0.62, 0.50), 0.92)
    m_iron = make_mat("wreck_iron", (0.14, 0.12, 0.11), 0.65, 0.75)

    root = make_empty("ShipwreckShore")
    bm_w = bmesh.new()
    bm_wd = bmesh.new()
    bm_s = bmesh.new()
    bm_i = bmesh.new()

    # Heavy keel beam tilted into the sand
    add_box(bm_wd, (0.55, 11.0, 0.65), center=(0, 0, 0.2), rot=(0.06, 0.28, 0), bevel=0.04)

    # 9 curved exposed ship ribs rising like a whale skeleton
    for idx in range(9):
        y = -4.4 + idx * 1.1
        width = 2.55 * math.sin(math.pi * (0.12 + 0.76 * idx / 8.0)) ** 0.75
        for side in (-1, 1):
            # Vary rib height so it looks dramatically shattered
            top_h = 2.6 - 0.5 * ((idx * 3 + (1 if side > 0 else 0)) % 3)
            pts = [
                (side * 0.22, y, 0.15),
                (side * width * 0.72, y, 0.65),
                (side * width, y, 1.55),
                (side * width * 0.92, y, top_h),
            ]
            add_tube(bm_w, pts, [0.16, 0.15, 0.13, 0.10], sides=6)

    # Broken exterior hull planks clinging to port side
    for pi in range(5):
        z = 0.55 + pi * 0.42
        plank_len = 8.4 - pi * 1.0
        add_box(bm_wd, (0.14, plank_len, 0.34), center=(-2.15 + pi * 0.08, -0.4 + pi * 0.25, z), rot=(0.02, 0.16, 0.05), bevel=0.02)
    # Partial splintered deck section at stern
    add_box(bm_w, (3.6, 3.2, 0.22), center=(0.0, -3.2, 1.35), rot=(0.08, 0.25, 0), bevel=0.03)
    # Snapped leaning mainmast + broken yardarm + tattered rag sail
    add_cyl(bm_w, 0.28, 0.18, 7.6, 10, center=(0.8, 0.2, 2.3), rot=(0.15, 0.85, 0.2))
    add_cyl(bm_w, 0.11, 0.07, 4.4, 8, center=(2.2, 0.8, 3.2), rot=(1.35, 0.3, -0.4))
    add_box(bm_s, (0.06, 3.2, 1.5), center=(2.1, 0.9, 2.45), rot=(0.1, 0.42, -0.35))
    # Iron ship's anchor half-buried in front + cargo barrel
    add_cyl(bm_i, 0.07, 0.07, 1.9, 8, center=(1.9, 3.6, 0.55), rot=(0.85, 0.4, 0.3))
    add_box(bm_wd, (1.1, 0.14, 0.14), center=(1.7, 3.1, 0.95), rot=(0.2, 0.4, 0.6), bevel=0.02)
    add_cyl(bm_w, 0.36, 0.36, 0.92, 10, center=(-1.5, 3.1, 0.36), rot=(1.42, 0.2, 0.7))
    add_cyl(bm_i, 0.38, 0.38, 0.06, 10, center=(-1.5, 3.1, 0.36), rot=(1.42, 0.2, 0.7))

    join_parts_by_mat(
        "ShipwreckMesh",
        [(bm_w, m_wood), (bm_wd, m_wood_wet), (bm_s, m_sail), (bm_i, m_iron)],
        parent=root,
        smooth_mats=("wreck_wood",),
    )
    export_glb("shipwreck_shore")


# ---------------------------------------------------------------------------
# 5. COASTAL BOULDER (Sculpted Faceted Volcanic/Coral Rock)
# ---------------------------------------------------------------------------
def build_boulder():
    clear_scene()
    m_rock = make_mat("boulder_rock", (0.34, 0.32, 0.29), 0.94)
    rng = random.Random(42)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    # Flatten bottom slightly and sculpt natural angular facets
    planes = [
        (Vector((0.6, 0.5, 0.7)).normalized(), 0.78),
        (Vector((-0.7, 0.3, 0.6)).normalized(), 0.80),
        (Vector((0.2, -0.8, 0.5)).normalized(), 0.76),
    ]
    for v in bm.verts:
        p = v.co.copy()
        n_val = math.sin(p.x * 3.1 + 0.7) * math.cos(p.y * 2.7 - 0.4) * 0.18 + rng.uniform(-0.08, 0.08)
        p *= (1.0 + n_val)
        p.x *= 1.18
        p.y *= 0.95
        p.z *= 0.78
        if p.z < -0.25:
            p.z = -0.25 + (p.z + 0.25) * 0.25
        for pn, pd in planes:
            d = p.dot(pn)
            if d > pd:
                p -= pn * (d - pd) * 0.65
        v.co = p
    link_bm("Boulder", bm, m_rock, smooth=False)
    export_glb("boulder")


# ---------------------------------------------------------------------------
# 6. DOLPHIN (Sleek Leaping Bottlenose Dolphin, facing +Y -> Godot -Z)
# ---------------------------------------------------------------------------
def build_dolphin():
    clear_scene()
    m_back = make_mat("dolphin_back", (0.22, 0.34, 0.46), 0.32)
    m_belly = make_mat("dolphin_belly", (0.72, 0.78, 0.82), 0.38)
    root = make_empty("Dolphin")
    bm = bmesh.new()

    # Spine profile from nose (+Y) to tail (-Y): (y, z_center, rx, rz)
    sections = [
        (1.45, -0.04, 0.025, 0.022),  # rostrum tip
        (1.12, -0.02, 0.065, 0.055),  # rostrum base
        (0.85,  0.04, 0.17,  0.16),   # melon forehead
        (0.45,  0.07, 0.25,  0.25),   # chest
        (0.00,  0.05, 0.26,  0.27),   # mid-body
        (-0.50, 0.01, 0.19,  0.21),   # rear body
        (-0.95, -0.03, 0.10, 0.12),   # peduncle
        (-1.32, -0.04, 0.045, 0.05),  # fluke base
    ]
    profiles = []
    segs = 12
    for y, zc, rx, rz in sections:
        ring = []
        for s in range(segs):
            ang = math.tau * s / segs
            ring.append(Vector((math.cos(ang) * rx, y, zc + math.sin(ang) * rz)))
        profiles.append(ring)
    add_loft(bm, profiles, closed=True)

    # Dorsal fin
    add_loft(bm, [
        [Vector((-0.035, 0.18, 0.26)), Vector((0.035, 0.18, 0.26)), Vector((0.02, -0.24, 0.22)), Vector((-0.02, -0.24, 0.22))],
        [Vector((-0.018, -0.02, 0.50)), Vector((0.018, -0.02, 0.50)), Vector((0.01, -0.32, 0.44)), Vector((-0.01, -0.32, 0.44))],
        [Vector((-0.006, -0.18, 0.62)), Vector((0.006, -0.18, 0.62)), Vector((0.005, -0.35, 0.57)), Vector((-0.005, -0.35, 0.57))],
    ], closed=True)

    # Pectoral flippers
    for side in (-1, 1):
        add_loft(bm, [
            [Vector((side * 0.20, 0.52, -0.08)), Vector((side * 0.20, 0.20, -0.10)), Vector((side * 0.20, 0.22, -0.15)), Vector((side * 0.20, 0.50, -0.13))],
            [Vector((side * 0.56, 0.16, -0.22)), Vector((side * 0.54, -0.06, -0.24)), Vector((side * 0.54, -0.05, -0.26)), Vector((side * 0.56, 0.15, -0.24))],
        ], closed=True)

    # Tail flukes (horizontal!)
    for side in (-1, 1):
        add_loft(bm, [
            [Vector((0.0, -1.24, -0.02)), Vector((0.0, -1.42, -0.02)), Vector((0.0, -1.42, -0.06)), Vector((0.0, -1.24, -0.06))],
            [Vector((side * 0.46, -1.48, -0.03)), Vector((side * 0.42, -1.62, -0.03)), Vector((side * 0.42, -1.62, -0.05)), Vector((side * 0.46, -1.48, -0.05))],
        ], closed=True)

    # Assign belly material to lower faces
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("DolphinMesh")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m_back)
    me.materials.append(m_belly)
    for poly in me.polygons:
        poly.use_smooth = True
        if poly.center.z < -0.06 and abs(poly.center.x) < 0.24 and poly.center.y > -0.9:
            poly.material_index = 1
    ob = bpy.data.objects.new("DolphinMesh", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = root
    export_glb("dolphin")


# ---------------------------------------------------------------------------
# 7. WHALE (Majestic 14m Humpback Whale, facing +Y -> Godot -Z)
# ---------------------------------------------------------------------------
def build_whale():
    clear_scene()
    m_skin = make_mat("whale_skin", (0.11, 0.16, 0.23), 0.36)
    m_belly = make_mat("whale_belly", (0.58, 0.62, 0.66), 0.48)
    root = make_empty("Whale")
    bm = bmesh.new()

    sections = [
        (7.2,  -0.15, 0.45, 0.35),
        (5.6,   0.00, 1.35, 0.95),
        (3.2,   0.15, 1.95, 1.65),
        (0.4,   0.20, 2.05, 1.85),
        (-2.6,  0.10, 1.45, 1.40),
        (-5.2, -0.05, 0.72, 0.80),
        (-7.4, -0.15, 0.32, 0.36),
    ]
    profiles = []
    segs = 14
    for y, zc, rx, rz in sections:
        ring = []
        for s in range(segs):
            ang = math.tau * s / segs
            ring.append(Vector((math.cos(ang) * rx, y, zc + math.sin(ang) * rz)))
        profiles.append(ring)
    add_loft(bm, profiles, closed=True)

    # Small humpback dorsal ridge
    add_loft(bm, [
        [Vector((-0.22, -1.8, 1.45)), Vector((0.22, -1.8, 1.45)), Vector((0.16, -3.2, 1.25)), Vector((-0.16, -3.2, 1.25))],
        [Vector((-0.08, -2.5, 2.05)), Vector((0.08, -2.5, 2.05)), Vector((0.06, -3.4, 1.85)), Vector((-0.06, -3.4, 1.85))],
    ], closed=True)

    # Long graceful humpback pectoral fins
    for side in (-1, 1):
        add_loft(bm, [
            [Vector((side * 1.65, 2.4, -0.6)), Vector((side * 1.65, 0.8, -0.7)), Vector((side * 1.65, 0.9, -0.95)), Vector((side * 1.65, 2.3, -0.85))],
            [Vector((side * 4.6, 0.6, -1.35)), Vector((side * 4.3, -0.5, -1.45)), Vector((side * 4.3, -0.45, -1.58)), Vector((side * 4.6, 0.55, -1.48))],
            [Vector((side * 5.8, -0.4, -1.55)), Vector((side * 5.5, -1.0, -1.60)), Vector((side * 5.5, -0.98, -1.67)), Vector((side * 5.8, -0.42, -1.62))],
        ], closed=True)

    # Massive sweeping tail flukes
    for side in (-1, 1):
        add_loft(bm, [
            [Vector((0.0, -7.1, -0.02)), Vector((0.0, -7.9, -0.02)), Vector((0.0, -7.9, -0.28)), Vector((0.0, -7.1, -0.28))],
            [Vector((side * 2.8, -8.3, -0.08)), Vector((side * 2.5, -9.1, -0.08)), Vector((side * 2.5, -9.1, -0.20)), Vector((side * 2.8, -8.3, -0.20))],
        ], closed=True)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("WhaleMesh")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m_skin)
    me.materials.append(m_belly)
    for poly in me.polygons:
        poly.use_smooth = True
        if poly.center.z < -0.55 and poly.center.y > -3.0:
            poly.material_index = 1
    ob = bpy.data.objects.new("WhaleMesh", me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = root
    export_glb("whale")


# ---------------------------------------------------------------------------
# 8. SEAGULL (Soaring Seabird with Shader-Flappable Swept Wings)
# ---------------------------------------------------------------------------
def build_seagull():
    clear_scene()
    m_white = make_mat("gull_white", (0.94, 0.93, 0.90), 0.78)
    m_grey = make_mat("gull_grey", (0.52, 0.56, 0.60), 0.78)
    m_tip = make_mat("gull_tip", (0.08, 0.08, 0.10), 0.80)
    m_beak = make_mat("gull_beak", (0.92, 0.68, 0.14), 0.55)

    root = make_empty("Seagull")
    bm_body = bmesh.new()
    # Streamlined bird body facing +Y
    add_tube(bm_body, [(0, 0.34, 0.04), (0, 0.16, 0.03), (0, -0.06, 0.0), (0, -0.34, 0.01)],
             [(0.055, 0.05), (0.095, 0.085), (0.09, 0.075), (0.03, 0.025)], sides=8)
    # Fanned tail
    add_box(bm_body, (0.22, 0.22, 0.02), center=(0, -0.42, 0.01), bevel=0.005)

    bm_beak = bmesh.new()
    add_cyl(bm_beak, 0.024, 0.005, 0.14, 6, center=(0, 0.44, 0.03), rot=(-math.pi / 2, 0, 0))

    bm_wings = bmesh.new()
    bm_tips = bmesh.new()
    for side in (-1, 1):
        # Inner wing (x = 0.06 .. 0.48)
        add_loft(bm_wings, [
            [Vector((side * 0.06, 0.14, 0.04)), Vector((side * 0.06, -0.10, 0.02)), Vector((side * 0.06, -0.10, -0.01)), Vector((side * 0.06, 0.14, 0.01))],
            [Vector((side * 0.48, 0.10, 0.08)), Vector((side * 0.48, -0.10, 0.06)), Vector((side * 0.48, -0.10, 0.04)), Vector((side * 0.48, 0.10, 0.06))],
        ], closed=True)
        # Outer swept dark wingtip (x = 0.48 .. 0.92)
        add_loft(bm_tips, [
            [Vector((side * 0.48, 0.10, 0.08)), Vector((side * 0.48, -0.10, 0.06)), Vector((side * 0.48, -0.10, 0.04)), Vector((side * 0.48, 0.10, 0.06))],
            [Vector((side * 0.92, -0.06, 0.04)), Vector((side * 0.88, -0.15, 0.03)), Vector((side * 0.88, -0.15, 0.02)), Vector((side * 0.92, -0.06, 0.03))],
        ], closed=True)

    join_parts_by_mat(
        "SeagullMesh",
        [(bm_body, m_white), (bm_wings, m_grey), (bm_tips, m_tip), (bm_beak, m_beak)],
        parent=root,
        smooth_mats=("gull_white", "gull_grey"),
    )
    export_glb("seagull")


# ---------------------------------------------------------------------------
# 9. MANTA RAY (Graceful Reef Glider — glows faintly at night!)
# ---------------------------------------------------------------------------
def build_manta():
    clear_scene()
    m_top = make_mat("manta_top", (0.06, 0.20, 0.28), 0.35)
    m_glow = make_mat("manta_glow", (0.18, 0.78, 0.86), 0.30, 0.0, emission=(0.10, 0.65, 0.78), emission_strength=0.65)
    root = make_empty("Manta")
    bm = bmesh.new()

    # Wing-body loft along X (-1.45 .. +1.45)
    xs = [-1.45, -0.95, -0.45, 0.0, 0.45, 0.95, 1.45]
    profiles = []
    for x in xs:
        ax = abs(x) / 1.45
        y_front = 0.72 * (1.0 - ax * 0.85)
        y_back = -0.68 * (1.0 - ax * 0.72)
        thick = 0.14 * (1.0 - ax * 0.86)
        profiles.append([
            Vector((x, y_front, 0.0)),
            Vector((x, (y_front + y_back) * 0.45, thick)),
            Vector((x, y_back, 0.0)),
            Vector((x, (y_front + y_back) * 0.45, -thick * 0.75)),
        ])
    add_loft(bm, profiles, closed=True)
    # Whip tail
    add_tube(bm, [(0, -0.62, 0), (0, -1.25, -0.02), (0, -2.05, 0.0)], [0.06, 0.025, 0.008], sides=6)
    # Cephalic horn lobes at front
    for side in (-1, 1):
        add_tube(bm, [(side * 0.22, 0.68, 0.0), (side * 0.26, 0.95, -0.02), (side * 0.20, 1.08, -0.03)], [0.055, 0.04, 0.02], sides=6)

    bm_spots = bmesh.new()
    for sx, sy in ((-0.32, 0.12), (0.32, 0.12), (-0.56, -0.06), (0.56, -0.06), (0.0, 0.22)):
        add_uv_sphere(bm_spots, 0.075, 8, 6, center=(sx, sy, 0.095), scale=(1.2, 1.5, 0.35))

    join_parts_by_mat("MantaMesh", [(bm, m_top), (bm_spots, m_glow)], parent=root, smooth_mats=("manta_top", "manta_glow"))
    export_glb("manta")


# ---------------------------------------------------------------------------
# 10. FLOTSAM (Drifting Salvage Crate + Glowing Message Bottle + Buoy)
# ---------------------------------------------------------------------------
def build_flotsam():
    clear_scene()
    m_wood = make_mat("flotsam_wood", (0.34, 0.22, 0.11), 0.85)
    m_band = make_mat("flotsam_band", (0.14, 0.14, 0.16), 0.50, 0.82)
    m_glass = make_mat("flotsam_glass", (0.28, 0.72, 0.64), 0.15, 0.0, emission=(0.25, 0.78, 0.68), emission_strength=0.9)
    m_cork = make_mat("flotsam_cork", (0.56, 0.39, 0.20), 0.90)
    m_rope = make_mat("flotsam_rope", (0.55, 0.44, 0.26), 0.92)
    m_gold = make_mat("flotsam_gold", (0.95, 0.78, 0.28), 0.25, 0.9, emission=(0.95, 0.72, 0.20), emission_strength=1.1)

    root = make_empty("Flotsam")
    bm_w = bmesh.new()
    bm_b = bmesh.new()
    bm_g = bmesh.new()
    bm_c = bmesh.new()
    bm_r = bmesh.new()
    bm_au = bmesh.new()

    # Floating wooden salvage crate (tilted gently in water)
    add_box(bm_w, (1.15, 1.15, 0.85), center=(0, 0, 0.18), rot=(0.12, -0.15, 0.2), bevel=0.04)
    # Iron corner straps
    for sx in (-0.54, 0.54):
        add_box(bm_b, (0.10, 1.20, 0.90), center=(sx, 0, 0.18), rot=(0.12, -0.15, 0.2), bevel=0.01)
    # Buoyant floating barrel tied alongside
    add_cyl(bm_w, 0.36, 0.36, 0.96, 10, center=(0.95, -0.35, 0.08), rot=(1.35, 0.15, 0.5))
    add_cyl(bm_b, 0.38, 0.38, 0.07, 10, center=(0.95, -0.35, 0.08), rot=(1.35, 0.15, 0.5))
    # Rope lashings & glowing glass message bottle upright on crate
    add_tube(bm_r, [(0.35, -0.2, 0.45), (0.65, -0.3, 0.35), (0.95, -0.35, 0.42)], [0.045, 0.045, 0.045], sides=6)
    add_cyl(bm_g, 0.18, 0.16, 0.55, 10, center=(-0.15, 0.10, 0.85), rot=(0.15, -0.1, 0.0))
    add_cyl(bm_g, 0.07, 0.07, 0.24, 10, center=(-0.13, 0.06, 1.20), rot=(0.15, -0.1, 0.0))
    add_cyl(bm_c, 0.065, 0.075, 0.10, 8, center=(-0.11, 0.04, 1.34), rot=(0.15, -0.1, 0.0))
    # Little golden glint beacon/ribbon sticking out so it's easy to spot at sea!
    add_cyl(bm_w, 0.035, 0.035, 1.55, 6, center=(0.35, 0.28, 1.05), rot=(0.08, 0.12, 0))
    add_box(bm_au, (0.62, 0.04, 0.36), center=(0.68, 0.28, 1.62), rot=(0.08, 0.12, 0.1))

    join_parts_by_mat(
        "FlotsamMesh",
        [(bm_w, m_wood), (bm_b, m_band), (bm_g, m_glass), (bm_c, m_cork), (bm_r, m_rope), (bm_au, m_gold)],
        parent=root,
        smooth_mats=("flotsam_glass",),
    )
    export_glb("flotsam")


# ---------------------------------------------------------------------------
# 11. ADMIRALTY ANCHOR (Heavy Forged Iron Anchor with Timber Stock)
# ---------------------------------------------------------------------------
def build_anchor():
    clear_scene()
    m_iron = make_mat("anchor_iron", (0.14, 0.15, 0.17), 0.46, 0.88)
    m_wood = make_mat("anchor_wood", (0.24, 0.14, 0.06), 0.84)
    root = make_empty("Anchor")
    bm_i = bmesh.new()
    bm_w = bmesh.new()

    # Main shank (top at z=0 so it hangs cleanly from chain!)
    add_cyl(bm_i, 0.075, 0.095, 1.75, 8, center=(0, 0, -0.95))
    # Top ring (torus approximation via tube)
    ring_pts = [(math.cos(t) * 0.22, 0, 0.04 + math.sin(t) * 0.22) for t in (math.tau * k / 12 for k in range(13))]
    add_tube(bm_i, ring_pts, [0.045] * len(ring_pts), sides=6, caps=False)
    # Wooden cross stock perpendicular to flukes
    add_box(bm_w, (0.18, 1.35, 0.18), center=(0, 0, -0.34), bevel=0.02)
    for sy in (-0.42, 0.42):
        add_box(bm_i, (0.21, 0.07, 0.21), center=(0, sy, -0.34))
    # Curved arms & triangular flukes
    arm_pts = [
        (-0.82, 0, -1.26),
        (-0.62, 0, -1.62),
        (-0.28, 0, -1.82),
        (0.0,   0, -1.88),
        (0.28,  0, -1.82),
        (0.62,  0, -1.62),
        (0.82,  0, -1.26),
    ]
    add_tube(bm_i, arm_pts, [0.055, 0.075, 0.09, 0.105, 0.09, 0.075, 0.055], sides=8)
    for side in (-1, 1):
        add_cyl(bm_i, 0.22, 0.02, 0.38, 4, center=(side * 0.86, 0, -1.16), rot=(0, side * 0.35, 0))

    join_parts_by_mat("AnchorMesh", [(bm_i, m_iron), (bm_w, m_wood)], parent=root)
    export_glb("anchor_prop")


if __name__ == "__main__":
    builders = [
        build_captain,
        build_port_haven,
        build_ruins_temple,
        build_shipwreck_shore,
        build_boulder,
        build_dolphin,
        build_whale,
        build_seagull,
        build_manta,
        build_flotsam,
        build_anchor,
    ]
    for fn in builders:
        fn()
    print("ALL 11 WORLD MODELS BUILT SUCCESSFULLY.")
