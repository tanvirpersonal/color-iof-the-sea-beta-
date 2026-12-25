"""
High-detail realistic 3D Pirate Captain Mesh Builder for Blender 5.3.
Faithfully matches the user's uploaded AAA turnaround sheet (media_1798202650315_a20fb0e7.jpg):
- 1.84m total height (1.74m skull crown), realistic athletic heroic ~7.8-head proportions
- Relaxed natural A-pose (~20 deg arms out, hands at mid-thigh, facing -Y in Blender)
- Sculpted realistic male head + BOTH hazel eyes + nose + lips + cheek scar + teeth + 4 Expression Shape Keys (Neutral, Angry, Smirk, Blink)!
- Wavy shoulder-length dark hair, neatly trimmed rugged short beard & moustache, crimson forehead bandana
- Distressed midnight-navy leather-felt tricorn hat w/ antique gold corded piping + lush crimson feather plume
- Long flared midnight-navy captain's greatcoat (down to mid-calf Z=0.34m) w/ draped shoulder capelet yoke,
  high stand-up collar, center-back vent split, turned-back gauntlet cuffs, and UV-mapped ornate antique gold baroque filigree borders!
- Unbuttoned cream linen shirt over visible tanned chest/collarbone + pleated linen wrist cuffs
- Layered wrapped crimson waist sash + twin flowing draped crimson sash tails on left hip
- Distressed brown leather waist belt + brass buckle + diagonal cross-chest baldric + left-hip scabbard
- Piratical curved Naval Cutlass with ribbed grip, pommel & sweeping brass D-guard (matching SWORD inset)
- Dark charcoal trousers + distressed brown pirate boots w/ wide notched folded cuffs & buckled ankle straps (matching BOOT inset)
"""
import bpy
import bmesh
import math
from mathutils import Vector, Matrix, Euler


def get_mat(name):
    return bpy.data.materials[name]


def rot_mat(deg):
    return Euler(tuple(math.radians(a) for a in deg), 'XYZ').to_matrix()


def add_loft(bm, rings, mat_idx=0, cap_start=True, cap_end=True, closed_ring=True, uv_layer=None, u_tile=1.0, v_tile=1.0):
    vert_rings = [[bm.verts.new(Vector(p)) for p in ring] for ring in rings]
    n_rings = len(vert_rings)
    for r in range(n_rings - 1):
        r0, r1 = vert_rings[r], vert_rings[r + 1]
        m = len(r0)
        limit = m if closed_ring else m - 1
        v0 = (r / max(1, n_rings - 1)) * v_tile
        v1 = ((r + 1) / max(1, n_rings - 1)) * v_tile
        for i in range(limit):
            j = (i + 1) % m
            try:
                f = bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
                f.material_index = mat_idx
                f.smooth = True
                if uv_layer is not None:
                    u0 = (i / max(1, limit)) * u_tile
                    u1 = ((i + 1) / max(1, limit)) * u_tile
                    uvs = ((u0, v0), (u1, v0), (u1, v1), (u0, v1))
                    for loop, uv in zip(f.loops, uvs):
                        loop[uv_layer].uv = uv
            except ValueError:
                pass

    if closed_ring and cap_start and len(vert_rings[0]) >= 3:
        r0 = vert_rings[0]
        c0 = sum((v.co for v in r0), Vector()) / len(r0)
        vc = bm.verts.new(c0)
        m = len(r0)
        for i in range(m):
            j = (i + 1) % m
            try:
                f = bm.faces.new((vc, r0[j], r0[i]))
                f.material_index = mat_idx
                f.smooth = True
            except ValueError:
                pass

    if closed_ring and cap_end and len(vert_rings[-1]) >= 3:
        rN = vert_rings[-1]
        cN = sum((v.co for v in rN), Vector()) / len(rN)
        vc = bm.verts.new(cN)
        m = len(rN)
        for i in range(m):
            j = (i + 1) % m
            try:
                f = bm.faces.new((vc, rN[i], rN[j]))
                f.material_index = mat_idx
                f.smooth = True
            except ValueError:
                pass
    return vert_rings


def make_tube(bm, pts, radii_xy, segs=14, mat_idx=0, cap_start=True, cap_end=True,
              up_hint=Vector((0, 0, 1)), uv_layer=None, u_tile=1.0, v_tile=1.0):
    pts = [Vector(p) for p in pts]
    rings = []
    prev_n = None
    for i, p in enumerate(pts):
        if i == 0:
            t = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            t = (pts[-1] - pts[-2]).normalized()
        else:
            t = (pts[i + 1] - pts[i - 1]).normalized()
        if prev_n is None:
            ref = up_hint if abs(t.dot(up_hint)) < 0.92 else Vector((0, 1, 0))
            b = t.cross(ref).normalized()
            n = b.cross(t).normalized()
        else:
            n = prev_n - t * prev_n.dot(t)
            n = t.orthogonal().normalized() if n.length < 1e-5 else n.normalized()
            b = t.cross(n).normalized()
        prev_n = n
        rx, ry = radii_xy[i] if isinstance(radii_xy[i], (tuple, list)) else (radii_xy[i], radii_xy[i])
        ring = [p + b * (math.cos(math.tau * s / segs) * rx) + n * (math.sin(math.tau * s / segs) * ry) for s in range(segs)]
        rings.append(ring)
    return add_loft(bm, rings, mat_idx=mat_idx, cap_start=cap_start, cap_end=cap_end,
                    closed_ring=True, uv_layer=uv_layer, u_tile=u_tile, v_tile=v_tile)


def add_sphere(bm, center, radii, u_segs=16, v_segs=10, mat_idx=0, rot_deg=(0, 0, 0)):
    rm = rot_mat(rot_deg)
    c = Vector(center)
    sx, sy, sz = radii if isinstance(radii, (tuple, list)) else (radii, radii, radii)
    rings = []
    for iv in range(1, v_segs):
        phi = -math.pi / 2 + math.pi * iv / v_segs
        cp, sp = math.cos(phi), math.sin(phi)
        rings.append([c + rm @ Vector((cp * math.cos(math.tau * iu / u_segs) * sx,
                                       cp * math.sin(math.tau * iu / u_segs) * sy,
                                       sp * sz)) for iu in range(u_segs)])
    vr = add_loft(bm, rings, mat_idx=mat_idx, cap_start=False, cap_end=False)
    bot = bm.verts.new(c + rm @ Vector((0, 0, -sz)))
    top = bm.verts.new(c + rm @ Vector((0, 0, sz)))
    for i in range(u_segs):
        j = (i + 1) % u_segs
        f1 = bm.faces.new((bot, vr[0][j], vr[0][i])); f1.material_index = mat_idx; f1.smooth = True
        f2 = bm.faces.new((top, vr[-1][i], vr[-1][j])); f2.material_index = mat_idx; f2.smooth = True


def add_rounded_box(bm, center, size, rot_deg=(0, 0, 0), bevel_w=0.004, mat_idx=0, smooth=True):
    rm = rot_mat(rot_deg)
    c = Vector(center)
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    for v in verts:
        v.co = c + rm @ Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    faces = [f for f in bm.faces if all(v in verts for v in f.verts)]
    edges = list({e for f in faces for e in f.edges})
    for f in faces:
        f.material_index = mat_idx
        f.smooth = smooth
    if bevel_w > 0:
        br = bmesh.ops.bevel(bm, geom=edges, offset=bevel_w, offset_type='OFFSET', segments=1, profile=0.5, affect='EDGES')
        for f in br.get("faces", []):
            f.material_index = mat_idx
            f.smooth = smooth


def add_torus(bm, center, major_r, minor_r, rot_deg=(0, 0, 0), maj_segs=18, min_segs=8, mat_idx=0, arc=math.tau):
    rm = rot_mat(rot_deg)
    c = Vector(center)
    closed = abs(arc - math.tau) < 1e-4
    steps = maj_segs if closed else maj_segs + 1
    vr = []
    for i in range(steps):
        u = arc * i / maj_segs
        cu, su = math.cos(u), math.sin(u)
        ring = []
        for j in range(min_segs):
            v = math.tau * j / min_segs
            r = major_r + minor_r * math.cos(v)
            ring.append(bm.verts.new(c + rm @ Vector((r * cu, r * su, minor_r * math.sin(v)))))
        vr.append(ring)
    limit = len(vr) if closed else len(vr) - 1
    for r in range(limit):
        r0, r1 = vr[r], vr[(r + 1) % len(vr)]
        for i in range(min_segs):
            j = (i + 1) % min_segs
            f = bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
            f.material_index = mat_idx
            f.smooth = True


def add_filigree_ribbon(bm, center_pts, normals, width, thickness, mat_idx, uv_layer, u_repeats=3.0):
    """Creates a thick beveled cloth/filigree ribbon strip with clean V=0..1 across width & U tiling along length."""
    n = len(center_pts)
    cum_len = [0.0]
    for i in range(1, n):
        cum_len.append(cum_len[-1] + (center_pts[i] - center_pts[i - 1]).length)
    tot_len = max(cum_len[-1], 1e-5)

    front_L, front_R, back_L, back_R = [], [], [], []
    for i in range(n):
        p = Vector(center_pts[i])
        nrm = Vector(normals[i]).normalized()
        t = (Vector(center_pts[min(i + 1, n - 1)]) - Vector(center_pts[max(i - 1, 0)])).normalized()
        side = nrm.cross(t)
        if side.length < 1e-5:
            side = Vector((1, 0, 0))
        else:
            side.normalize()
        hw = width * 0.5
        ht = thickness * 0.5
        front_L.append(bm.verts.new(p + nrm * ht - side * hw))
        front_R.append(bm.verts.new(p + nrm * ht + side * hw))
        back_L.append(bm.verts.new(p - nrm * ht - side * hw))
        back_R.append(bm.verts.new(p - nrm * ht + side * hw))

    for i in range(n - 1):
        u0 = (cum_len[i] / tot_len) * u_repeats
        u1 = (cum_len[i + 1] / tot_len) * u_repeats
        # Front face (ornate gold filigree mapped cleanly V: 0.0 -> 1.0!)
        ff = bm.faces.new((front_L[i], front_R[i], front_R[i + 1], front_L[i + 1]))
        ff.material_index = mat_idx; ff.smooth = True
        for lp, uv in zip(ff.loops, ((u0, 0.0), (u0, 1.0), (u1, 1.0), (u1, 0.0))):
            lp[uv_layer].uv = uv
        # Back face
        fb = bm.faces.new((back_R[i], back_L[i], back_L[i + 1], back_R[i + 1]))
        fb.material_index = mat_idx; fb.smooth = True
        for lp, uv in zip(fb.loops, ((u0, 1.0), (u0, 0.0), (u1, 0.0), (u1, 1.0))):
            lp[uv_layer].uv = uv
        # Side edges (gold border trim V=0.05 / 0.95)
        fs1 = bm.faces.new((back_L[i], front_L[i], front_L[i + 1], back_L[i + 1]))
        fs1.material_index = mat_idx; fs1.smooth = True
        for lp in fs1.loops:
            lp[uv_layer].uv = (u0, 0.05)
        fs2 = bm.faces.new((front_R[i], back_R[i], back_R[i + 1], front_R[i + 1]))
        fs2.material_index = mat_idx; fs2.smooth = True
        for lp in fs2.loops:
            lp[uv_layer].uv = (u0, 0.95)


def finalize_mesh(name, bm, mat_names, collection, fill_missing_uvs=True, subsurf_levels=0):
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    uv_layer = bm.loops.layers.uv.verify()
    if fill_missing_uvs:
        for f in bm.faces:
            # Check if UVs are still default (0,0) on all loops
            if all(lp[uv_layer].uv.length_squared < 1e-10 for lp in f.loops):
                n = f.normal
                ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
                for lp in f.loops:
                    co = lp.vert.co
                    if ay >= ax and ay >= az:
                        lp[uv_layer].uv = (co.x * 1.4 + 0.5, co.z * 1.4)
                    elif ax >= ay and ax >= az:
                        lp[uv_layer].uv = (co.y * 1.4 + 0.5, co.z * 1.4)
                    else:
                        lp[uv_layer].uv = (co.x * 1.4 + 0.5, co.y * 1.4 + 0.5)

    old = bpy.data.objects.get(name)
    if old:
        old_me = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        if old_me and old_me.users == 0:
            bpy.data.meshes.remove(old_me)

    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()

    for mn in mat_names:
        me.materials.append(get_mat(mn))
    me.update()

    ob = bpy.data.objects.new(name, me)
    collection.objects.link(ob)

    if subsurf_levels > 0:
        mod = ob.modifiers.new("Subsurf", 'SUBSURF')
        mod.levels = subsurf_levels
        mod.render_levels = subsurf_levels
        # Apply cleanly via depsgraph so vertex count is real & ready for skinning + shape keys!
        dg = bpy.context.evaluated_depsgraph_get()
        eval_ob = ob.evaluated_get(dg)
        new_me = bpy.data.meshes.new_from_object(eval_ob)
        new_me.name = name + "_Subd"
        old_me = ob.data
        ob.modifiers.remove(mod)
        ob.data = new_me
        bpy.data.meshes.remove(old_me)
        new_me.name = name
    return ob


# ---------------------------------------------------------------------------
# 1. REALISTIC SCULPTED HEAD, MUSCULAR NECK/CHEST, HOODED HAZEL EYES & 4 EXPRESSION SHAPE KEYS
# ---------------------------------------------------------------------------
def build_head_and_hands(col):
    mats = [
        "M_CaptainSkin", "M_CaptainLips", "M_EyeWhite", "M_EyeHazel",
        "M_EyePupil", "M_SkinScar", "M_DarkWavyHair", "M_TeethIvory"
    ]
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    # A) Muscular Upper Chest (strictly recessed inside linen shirt except center V-neck!), Neck & Chiseled Head
    head_levels = [
        # (z, y_off, rx, ry_front, ry_back, jaw_square)
        (1.240,  0.008, 0.095, 0.104, 0.090, 0.0),   # Recessed chest strictly behind open V-neck (ZERO shirt clipping!)
        (1.335,  0.006, 0.102, 0.103, 0.092, 0.0),   # Collarbone / clavicle shelf inside collar
        (1.402,  0.006, 0.072, 0.068, 0.068, 0.0),   # Strong muscular neck base
        (1.456,  0.005, 0.064, 0.062, 0.066, 0.0),   # Mid neck (athletic, never thin/stretched!)
        (1.498,  0.003, 0.061, 0.063, 0.066, 0.0),   # Upper neck / under-jaw transition
        (1.518, -0.014, 0.052, 0.090, 0.066, 0.30),  # Strong squared chin bottom
        (1.542, -0.010, 0.069, 0.101, 0.078, 0.42),  # Chiseled masculine jaw corners
        (1.564, -0.007, 0.076, 0.103, 0.085, 0.32),  # Lower lip line
        (1.576, -0.006, 0.077, 0.101, 0.089, 0.24),  # Mouth parting line
        (1.589, -0.006, 0.079, 0.104, 0.092, 0.18),  # Upper lip / philtrum
        (1.612, -0.004, 0.084, 0.103, 0.096, 0.16),  # Angular sculpted cheekbones
        (1.634, -0.002, 0.083, 0.096, 0.098, 0.08),  # Deep-set orbital eye line
        (1.656, -0.003, 0.085, 0.107, 0.100, 0.12),  # Strong overhanging masculine brow ridge
        (1.686,  0.002, 0.083, 0.100, 0.101, 0.05),  # Forehead under crimson bandana
        (1.718,  0.006, 0.075, 0.086, 0.092, 0.00),  # Upper cranium
        (1.742,  0.010, 0.046, 0.052, 0.056, 0.00),  # Crown
    ]
    segs = 32
    rings = []
    for z, yc, rx, ry_f, ry_b, jsq in head_levels:
        ring = []
        for s in range(segs):
            th = math.tau * s / segs
            ct, st = math.cos(th), math.sin(th)
            ry = ry_f if st < 0 else ry_b
            sq = 1.0 + jsq * 0.15 * (abs(ct * st) ** 0.65) if st < 0 else 1.0
            x = ct * rx * sq
            y = yc + st * ry * sq

            # Subtle sternal notch / clavicle sculpting on upper chest
            if 1.320 <= z <= 1.390 and st < -0.60 and abs(ct) < 0.35:
                notch = math.exp(-((abs(ct)) / 0.18) ** 2) * math.exp(-((z - 1.355) / 0.022) ** 2)
                y += 0.008 * notch
            # Deep masculine eye sockets beneath heavy brow ridge (Z=1.634, X=±0.032)
            if 1.616 <= z <= 1.652 and st < -0.48 and 0.14 < abs(ct) < 0.72:
                orbit_d = math.exp(-((abs(ct) - 0.40) / 0.18) ** 2) * math.exp(-((z - 1.634) / 0.014) ** 2)
                y += 0.024 * orbit_d
            # Subtle hollow below sculpted cheekbones (lean rugged pirate cheeks!)
            if 1.568 <= z <= 1.602 and st < -0.25 and 0.48 < abs(ct) < 0.90:
                hollow = math.exp(-((abs(ct) - 0.70) / 0.18) ** 2) * math.exp(-((z - 1.584) / 0.016) ** 2)
                y += 0.0055 * hollow
            # Defined zygomatic cheekbones
            if 1.602 <= z <= 1.626 and st < -0.35 and 0.46 < abs(ct) < 0.88:
                y -= 0.0065 * math.exp(-((z - 1.613) / 0.012) ** 2)
            # Subtle philtrum & integrated mouth contour (flush around Y=-0.106, leaving clean room for sculpted lips!)
            if 1.556 <= z <= 1.582 and st < -0.80 and abs(ct) < 0.34:
                lip_w = math.cos((abs(ct) / 0.34) * (math.pi * 0.5))
                if abs(z - 1.571) < 0.003:
                    y += 0.006 * lip_w
                else:
                    y += 0.001 * lip_w
            ring.append(Vector((x, y, z)))
        rings.append(ring)

    add_loft(bm, rings, mat_idx=0, cap_start=True, cap_end=True, uv_layer=uv_layer, u_tile=2.0, v_tile=2.0)

    # Natural Sculpted Masculine Lips (refined proportions, neatly closed in Neutral, dark muted tone!)
    make_tube(bm,
              [(-0.023, -0.101, 1.5715), (-0.010, -0.1118, 1.5742), (0.0, -0.1135, 1.5732), (0.010, -0.1118, 1.5742), (0.023, -0.101, 1.5715)],
              [(0.0016, 0.0016), (0.0029, 0.0026), (0.0026, 0.0024), (0.0029, 0.0026), (0.0016, 0.0016)], segs=8, mat_idx=1)
    make_tube(bm,
              [(-0.021, -0.101, 1.5692), (-0.009, -0.1122, 1.5668), (0.0, -0.1138, 1.5662), (0.009, -0.1122, 1.5668), (0.021, -0.101, 1.5692)],
              [(0.0016, 0.0016), (0.0035, 0.0031), (0.0038, 0.0034), (0.0035, 0.0031), (0.0016, 0.0016)], segs=8, mat_idx=1)
    # Subtle dark mouth parting crease cleanly between closed lips
    make_tube(bm,
              [(-0.022, -0.101, 1.5706), (0.0, -0.1115, 1.5706), (0.022, -0.101, 1.5706)],
              [0.0009, 0.0014, 0.0009], segs=6, mat_idx=4)

    # Refined Chiseled Mediterranean Nose (crisp straight bridge, angular tip, subtle sculpted alae nostrils)
    nose_rings = [
        (-0.103, 1.646, 0.0076, 0.013),  # Glabella bridge root
        (-0.111, 1.630, 0.0070, 0.016),  # Straight bony bridge
        (-0.120, 1.612, 0.0082, 0.020),  # Subtle aquiline dorsum
        (-0.122, 1.604, 0.0094, 0.019),  # Chiseled nasal tip
        (-0.115, 1.598, 0.0082, 0.015),  # Columella underside
        (-0.102, 1.597, 0.0065, 0.009),  # Philtrum base
    ]
    n_lofts = []
    for yt, z, hw, db in nose_rings:
        n_lofts.append([
            Vector((-hw, yt + db, z)),
            Vector((-hw * 0.72, yt + db * 0.25, z)),
            Vector((0.0, yt, z)),
            Vector((hw * 0.72, yt + db * 0.25, z)),
            Vector((hw, yt + db, z)),
            Vector((hw * 0.65, yt + db * 1.15, z)),
            Vector((-hw * 0.65, yt + db * 1.15, z)),
        ])
    add_loft(bm, n_lofts, mat_idx=0, cap_start=True, cap_end=True, uv_layer=uv_layer)
    for sx in (-1, 1):
        # Sculpted nostril wing + subtle dark nostril tucked strictly UNDERNEATH (never poking out front!)
        add_sphere(bm, (sx * 0.0110, -0.108, 1.6022), (0.0068, 0.0072, 0.0052), u_segs=10, v_segs=6, mat_idx=0, rot_deg=(0, 0, sx * 14))
        add_sphere(bm, (sx * 0.0075, -0.1060, 1.5976), (0.0028, 0.0032, 0.0012), u_segs=8, v_segs=4, mat_idx=4)

    # Realistic Sculpted Ears (tucked nicely behind framing hair waves)
    for sx in (-1, 1):
        add_sphere(bm, (sx * 0.083, 0.004, 1.624), (0.011, 0.018, 0.027), u_segs=10, v_segs=8, mat_idx=0, rot_deg=(0, 0, -sx * 14))

    # Fierce Intense Hooded Hazel-Amber Eyes (full sculpted upper eyelid hood -> ZERO white sclera peeking above!)
    for sx in (-1, 1):
        ex, ey, ez = sx * 0.0315, -0.0865, 1.6335
        # Slightly smaller, deeply seated eyeball so upper/lower lids wrap seamlessly over it!
        add_sphere(bm, (ex, ey, ez), (0.0124, 0.0118, 0.0108), u_segs=16, v_segs=10, mat_idx=2)
        # Dark limbal ring + warm hazel-olive iris + crisp dark pupil
        add_sphere(bm, (ex, ey - 0.0086, ez), (0.0068, 0.0036, 0.0068), u_segs=14, v_segs=8, mat_idx=4)
        add_sphere(bm, (ex, ey - 0.0092, ez), (0.0060, 0.0034, 0.0060), u_segs=14, v_segs=8, mat_idx=3)
        add_sphere(bm, (ex, ey - 0.0112, ez), (0.0031, 0.0018, 0.0031), u_segs=10, v_segs=6, mat_idx=4)
        # Sculpted FULL Upper Eyelid Hood Shell (wraps completely from crease Z=ez+0.012 down to lash rim Z=ez+0.0048!)
        lid_rows = []
        for z_lid, y_lid in [(ez + 0.0125, ey - 0.0075), (ez + 0.0092, ey - 0.0118), (ez + 0.0052, ey - 0.0132), (ez + 0.0042, ey - 0.0098)]:
            row = []
            for k in range(9):
                u = (k / 8.0) * 2.0 - 1.0  # -1..+1 across eye width
                arch = (1.0 - u * u) * 0.0032
                lx = ex + sx * u * 0.0155
                ly = y_lid + (u * u) * 0.0085
                lz = z_lid + arch - (0.0012 if u < 0 else 0.0) * abs(u)
                row.append(Vector((lx, ly, lz)))
            lid_rows.append(row)
        add_loft(bm, lid_rows, mat_idx=0, cap_start=False, cap_end=False, closed_ring=False, uv_layer=uv_layer)
        # Crisp dark upper lash rim right along bottom edge of upper eyelid hood
        make_tube(bm,
                  [(ex - sx * 0.0145, ey - 0.0055, ez + 0.0018),
                   (ex, ey - 0.0136, ez + 0.0068),
                   (ex + sx * 0.0145, ey - 0.0055, ez + 0.0030)],
                  [0.0014, 0.0021, 0.0014], segs=6, mat_idx=6)
        # Sculpted FULL Lower Eyelid Cup (covers bottom sclera completely -> ZERO white pixel rim below eye!)
        low_rows = []
        for z_lid, y_lid in [(ez - 0.0038, ey - 0.0098), (ez - 0.0050, ey - 0.0132), (ez - 0.0088, ey - 0.0118), (ez - 0.0124, ey - 0.0075)]:
            row = []
            for k in range(9):
                u = (k / 8.0) * 2.0 - 1.0
                dip = (1.0 - u * u) * 0.0022
                lx = ex + sx * u * 0.0155
                ly = y_lid + (u * u) * 0.0082
                lz = z_lid - dip
                row.append(Vector((lx, ly, lz)))
            low_rows.append(row)
        add_loft(bm, low_rows, mat_idx=0, cap_start=False, cap_end=False, closed_ring=False, uv_layer=uv_layer)
        # Rugged tapered furrowed masculine eyebrows
        make_tube(bm,
                  [(sx * 0.010, -0.1055, 1.6468),
                   (sx * 0.025, -0.1072, 1.6522),
                   (sx * 0.042, -0.1025, 1.6540),
                   (sx * 0.056, -0.0925, 1.6488)],
                  [(0.0048, 0.0038), (0.0058, 0.0046), (0.0048, 0.0038), (0.0022, 0.0018)], segs=8, mat_idx=6, uv_layer=uv_layer)

    # Flush Subtle Diagonal Battle Scar across Left Cheekbone (+X, flush on cheekbone — never sticking out!)
    make_tube(bm,
              [(0.044, -0.0912, 1.616), (0.053, -0.0862, 1.603), (0.060, -0.0798, 1.592)],
              [0.0007, 0.0010, 0.0006], segs=6, mat_idx=5)

    # Hidden Upper & Lower Teeth Row tucked safely behind closed lips (revealed ONLY in 'Angry' snarl!)
    make_tube(bm,
              [(-0.018, -0.098, 1.5705), (0.0, -0.1082, 1.5705), (0.018, -0.098, 1.5705)],
              [(0.0022, 0.0028), (0.0022, 0.0028), (0.0022, 0.0028)], segs=8, mat_idx=7)

    # B) Realistic Muscular Hands & Relaxed A-Pose Fingers (Natural 20-deg arms-down A-pose!)
    for sx in (-1, 1):
        wrist = Vector((sx * 0.358, -0.012, 0.892))
        arm_dir = Vector((sx * 0.28, -0.06, -0.958)).normalized()
        palm_in = Vector((-sx * 0.92, -0.32, -0.22)).normalized()
        palm_in = (palm_in - arm_dir * palm_in.dot(arm_dir)).normalized()
        thumb_fwd = arm_dir.cross(palm_in).normalized() * sx
        if thumb_fwd.y > 0:
            thumb_fwd = -thumb_fwd

        p_rings = []
        for dist, rw, rt in [(-0.010, 0.031, 0.020), (0.025, 0.039, 0.021), (0.064, 0.042, 0.019), (0.078, 0.037, 0.015)]:
            c = wrist + arm_dir * dist
            ring = [c + thumb_fwd * (math.cos(math.tau * s / 12) * rw) + palm_in * (math.sin(math.tau * s / 12) * rt) for s in range(12)]
            p_rings.append(ring)
        add_loft(bm, p_rings, mat_idx=0, cap_start=True, cap_end=True, uv_layer=uv_layer)

        knuckle = wrist + arm_dir * 0.074
        for f_off, flen, frad in [(0.026, 0.072, 0.0102), (0.008, 0.078, 0.0108), (-0.010, 0.073, 0.0100), (-0.026, 0.058, 0.0088)]:
            f0 = knuckle + thumb_fwd * f_off
            d1 = (arm_dir * 0.92 + palm_in * 0.38).normalized()
            d2 = (arm_dir * 0.72 + palm_in * 0.69).normalized()
            f1 = f0 + arm_dir * (flen * 0.42)
            f2 = f1 + d1 * (flen * 0.34)
            f3 = f2 + d2 * (flen * 0.24)
            make_tube(bm, [f0, f1, f2, f3], [frad, frad * 0.90, frad * 0.78, frad * 0.62], segs=8, mat_idx=0, uv_layer=uv_layer)

        t0 = wrist + arm_dir * 0.026 + thumb_fwd * 0.032 + palm_in * 0.006
        td1 = (arm_dir * 0.76 + thumb_fwd * 0.56 + palm_in * 0.32).normalized()
        td2 = (arm_dir * 0.82 + thumb_fwd * 0.22 + palm_in * 0.52).normalized()
        t1 = t0 + td1 * 0.035
        t2 = t1 + td2 * 0.029
        make_tube(bm, [t0, t1, t2], [0.0132, 0.0112, 0.0088], segs=8, mat_idx=0, uv_layer=uv_layer)

    ob = finalize_mesh("SM_PirateCaptain_Body", bm, mats, col, subsurf_levels=1)

    # Real Facial Expression Shape Keys matching the Reference's 3 Portraits (NEUTRAL, ANGRY, SMIRK + BLINK)!
    ob.shape_key_add(name="Basis", from_mix=False)

    # 1. ANGRY: furrowed lowered inner brows, fierce snarl baring teeth!
    sk_angry = ob.shape_key_add(name="Angry", from_mix=False)
    for v in ob.data.vertices:
        co = v.co.copy()
        if co.z > 1.50 and co.y < -0.05:
            if 1.644 <= co.z <= 1.664 and abs(co.x) < 0.058:
                w = math.exp(-((abs(co.x) - 0.014) / 0.026) ** 2)
                co.z -= 0.0072 * w
                co.x *= (1.0 - 0.06 * w)
            if 1.571 <= co.z <= 1.582 and abs(co.x) < 0.029 and co.y < -0.098:
                w = math.cos((abs(co.x) / 0.029) * math.pi * 0.5)
                co.z += 0.0052 * w
            if 1.520 <= co.z <= 1.570 and abs(co.x) < 0.036 and co.y < -0.082:
                w = math.cos((abs(co.x) / 0.036) * math.pi * 0.5)
                co.z -= 0.0090 * w
        sk_angry.data[v.index].co = co

    # 2. SMIRK: charismatic roguish raised mouth corner (+X) & cocked eyebrow!
    sk_smirk = ob.shape_key_add(name="Smirk", from_mix=False)
    for v in ob.data.vertices:
        co = v.co.copy()
        if co.z > 1.50 and co.y < -0.05:
            if 1.560 <= co.z <= 1.582 and 0.002 < co.x < 0.038 and co.y < -0.093:
                w = math.exp(-((co.x - 0.021) / 0.014) ** 2) * math.exp(-((co.z - 1.571) / 0.012) ** 2)
                co.z += 0.0062 * w
                co.x += 0.0032 * w
            if 1.644 <= co.z <= 1.664 and 0.014 < co.x < 0.058:
                w = math.exp(-((co.x - 0.036) / 0.018) ** 2)
                co.z += 0.0052 * w
        sk_smirk.data[v.index].co = co

    # 3. BLINK: clean eyelid closure
    sk_blink = ob.shape_key_add(name="Blink", from_mix=False)
    for v in ob.data.vertices:
        co = v.co.copy()
        if 1.633 <= co.z <= 1.644 and co.y < -0.090 and 0.016 < abs(co.x) < 0.048:
            w = math.exp(-((abs(co.x) - 0.0315) / 0.014) ** 2)
            co.z -= 0.0072 * w
        sk_blink.data[v.index].co = co

    return ob


# ---------------------------------------------------------------------------
# 2. SCULPTED RUGGED BEARD SHELL, WINDBLOWN LAYERED WAVY HAIR & FOLDED BANDANA
# ---------------------------------------------------------------------------
def build_hair_beard_bandana(col):
    mats = ["M_DarkWavyHair", "M_CrimsonSash"]
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    # A) Close-Cropped Tailored Rugged Short Beard + Full Pirate Moustache & Soul-Patch (matching reference close-up!)
    # Tightly hugs the jawline, chin & lower cheeks (thickness 0.004..0.006m, crisp high masculine cheek trim — NO puffy strap!)
    beard_levels = [
        # (z_center, cheek_rise, rx, ry_front, thick, mouth_dip)
        (1.511, 0.018, 0.054, 0.090, 0.0055, 0.000),  # Under-chin beard taper
        (1.524, 0.026, 0.066, 0.102, 0.0065, 0.000),  # Squared chiseled chin beard
        (1.540, 0.036, 0.074, 0.107, 0.0058, 0.000),  # Full chin goatee base (reaches Z=1.546 under soul-patch!)
        (1.555, 0.036, 0.078, 0.106, 0.0045, 0.008),  # Wraps neatly below lower lip & mouth corners
        (1.572, 0.032, 0.080, 0.100, 0.0035, 0.016),  # Cheek beard line curving softly up to sideburns
        (1.590, 0.024, 0.082, 0.090, 0.0020, 0.022),  # Subtle tapered sideburn blend into hair!
    ]
    n_b = 28
    b_outer, b_inner = [], []
    for k, (zc, rise, rx, ryf, thk, mdip) in enumerate(beard_levels):
        orng, irng = [], []
        for s in range(n_b):
            u = s / (n_b - 1)
            th = -math.pi + math.pi * u
            ct, st = math.cos(th), math.sin(th)
            sq = 1.0 + 0.08 * (abs(ct * st) ** 0.65)
            tuft = thk * (0.85 + 0.24 * math.sin(u * 29.0 + k * 1.7) * math.cos(u * 17.0 - k * 1.1))
            z_pt = zc + rise * (abs(ct) ** 1.45)
            # Carve a natural compact mouth opening around lips ONLY (|ct| < 0.36) so cheeks & chin stay full!
            if mdip > 0.0 and abs(ct) < 0.38:
                w_m = math.cos((abs(ct) / 0.38) * math.pi * 0.5)
                z_pt -= mdip * w_m
                tuft *= (1.0 - 0.72 * w_m)
            x_in = ct * rx * sq
            y_in = -0.007 + st * ryf * sq
            nrm = Vector((ct, st, -0.12 if k == 0 else 0.0)).normalized()
            p_in = Vector((x_in, y_in, z_pt))
            p_out = p_in + nrm * tuft
            irng.append(p_in)
            orng.append(p_out)
        b_outer.append(orng)
        b_inner.append(irng)

    add_loft(bm, b_outer, mat_idx=0, cap_start=False, cap_end=False, closed_ring=False, uv_layer=uv_layer, u_tile=2.5, v_tile=1.2)
    add_loft(bm, list(reversed(b_inner)), mat_idx=0, cap_start=False, cap_end=False, closed_ring=False, uv_layer=uv_layer, u_tile=2.5, v_tile=1.2)
    add_loft(bm, [b_inner[0], b_outer[0]], mat_idx=0, cap_start=False, cap_end=False, closed_ring=False, uv_layer=uv_layer)
    add_loft(bm, [b_outer[-1], b_inner[-1]], mat_idx=0, cap_start=False, cap_end=False, closed_ring=False, uv_layer=uv_layer)

    # Full Charismatic Pirate Moustache proudly seated ON upper lip (Y=-0.1145 -> clearly visible & connects cleanly into beard!)
    for sx in (-1, 1):
        m_pts = [
            (sx * 0.0025, -0.1145, 1.5848),
            (sx * 0.0145, -0.1135, 1.5838),
            (sx * 0.0265, -0.1070, 1.5765),
            (sx * 0.0325, -0.1025, 1.5645),
            (sx * 0.0285, -0.1045, 1.5475),
        ]
        make_tube(bm, m_pts, [(0.0042, 0.0036), (0.0062, 0.0048), (0.0060, 0.0046), (0.0056, 0.0042), (0.0046, 0.0036)], segs=8, mat_idx=0, uv_layer=uv_layer)
    # Sculpted Soul-Patch proudly tucked directly beneath lower lip bridging cleanly into chin beard!
    make_tube(bm,
              [(0.0, -0.1135, 1.5600), (0.0, -0.1140, 1.5510), (0.0, -0.1110, 1.5400)],
              [(0.0095, 0.0040), (0.0085, 0.0046), (0.0070, 0.0038)], segs=8, mat_idx=0, uv_layer=uv_layer)

    # B) Lush Windblown Multi-Layered Wavy Shoulder-Length Pirate Hair!
    add_sphere(bm, (0.0, 0.018, 1.664), (0.088, 0.098, 0.088), u_segs=18, v_segs=10, mat_idx=0)
    # Continuous solid-backed wavy back/side hair under-cloak (ZERO bright gaps peeking through back hair!)
    h_cloak_rings = []
    for k, (z, rad_s, y_push, flare) in enumerate([
        (1.672, 1.00, 0.006, 0.000),
        (1.618, 1.10, 0.015, 0.010),
        (1.560, 1.20, 0.024, 0.022),
        (1.502, 1.28, 0.024, 0.032),
        (1.448, 1.22, 0.016, 0.024),
    ]):
        ring = []
        for s in range(25):
            ang = math.radians(-120 + s * (240.0 / 24.0))
            wave = 0.007 * math.sin(s * 2.1 + k * 1.6)
            x = math.sin(ang) * (0.086 * rad_s + flare + wave)
            y = 0.012 + math.cos(ang) * (0.098 * rad_s + y_push + wave)
            ring.append(Vector((x, y, z)))
        h_cloak_rings.append(ring)
    # Double-sided cloak thickness so back-face culling never opens holes between hair locks!
    h_cloak_in = [[Vector((p.x * 0.90, p.y - 0.010, p.z)) for p in r] for r in reversed(h_cloak_rings)]
    add_loft(bm, h_cloak_rings + h_cloak_in, mat_idx=0, cap_start=False, cap_end=False, closed_ring=False, uv_layer=uv_layer, u_tile=3.0, v_tile=1.5)

    # 24 Dynamic Layered S-Curved Hair Locks (varied widths, windblown curled ends framing temples, neck & back!)
    for i in range(24):
        u = i / 23.0
        ang = math.radians(-118 + u * 236.0)
        sa, ca = math.sin(ang), math.cos(ang)
        is_side = abs(ang) > 1.25
        layer = (i % 3)
        curl = (1.0 if i % 2 == 0 else -1.0) * (0.022 if is_side else 0.016)
        length = (0.205 if is_side else 0.235) - layer * 0.018
        r_out = 0.004 * layer
        w_base = 0.019 - layer * 0.003
        p0 = Vector((sa * (0.086 + r_out), 0.009 + ca * (0.098 + r_out), 1.662 - layer * 0.008))
        p1 = Vector((sa * (0.105 + r_out) + curl * 0.40, 0.018 + ca * (0.114 + r_out), p0.z - length * 0.32))
        p2 = Vector((sa * (0.128 + r_out) - curl * 0.60, 0.028 + ca * (0.128 + r_out), p0.z - length * 0.68))
        p3 = Vector((sa * (0.148 + r_out) + curl * 0.75, 0.026 + ca * (0.126 + r_out), p0.z - length))
        make_tube(bm, [p0, p1, p2, p3],
                  [(w_base, 0.009), (w_base * 1.15, 0.011), (w_base * 0.82, 0.008), (0.0035, 0.003)],
                  segs=8, mat_idx=0, uv_layer=uv_layer, u_tile=1.0, v_tile=2.0)

    # C) Folded Crimson Cloth Head-Bandana wrapped snugly across forehead right under Tricorne Hat!
    band_rings = []
    for k, (z_base, r_mul) in enumerate([(1.661, 1.00), (1.672, 1.038), (1.684, 1.018), (1.696, 1.042), (1.708, 1.022), (1.716, 0.99)]):
        ring = []
        for s in range(30):
            th = math.tau * s / 30
            ct, st = math.cos(th), math.sin(th)
            z = z_base - 0.013 * max(0.0, st) + 0.0045 * math.sin(th * 3.0 + k * 1.3)
            rx = 0.088 * r_mul
            ry = (0.103 if st < 0 else 0.106) * r_mul
            ring.append(Vector((ct * rx, 0.004 + st * ry, z)))
        band_rings.append(ring)
    add_loft(bm, band_rings, mat_idx=1, cap_start=False, cap_end=False, uv_layer=uv_layer, u_tile=2.5, v_tile=0.7)
    # Bandana knot + twin short draped crimson cloth ties tucked neatly at back-left (+X, +Y)!
    add_sphere(bm, (0.056, 0.098, 1.650), (0.022, 0.018, 0.018), u_segs=10, v_segs=6, mat_idx=1)
    make_tube(bm, [(0.056, 0.098, 1.648), (0.078, 0.118, 1.595), (0.092, 0.128, 1.540)], [(0.013, 0.005), (0.016, 0.005), (0.009, 0.003)], segs=8, mat_idx=1, uv_layer=uv_layer)
    make_tube(bm, [(0.050, 0.102, 1.644), (0.058, 0.126, 1.585), (0.062, 0.138, 1.525)], [(0.012, 0.005), (0.015, 0.005), (0.008, 0.003)], segs=8, mat_idx=1, uv_layer=uv_layer)

    return finalize_mesh("SM_PirateCaptain_HairBandana", bm, mats, col, subsurf_levels=1)


# ---------------------------------------------------------------------------
# 3. WEATHERED MATTE LEATHER TRICORNE HAT + GOLD CORD + BRASS COCKADE + BARBED PLUME
# ---------------------------------------------------------------------------
def build_tricorn_hat(col):
    mats = ["M_TricornLeather", "M_AntiqueGoldTrim", "M_CrimsonPlume"]
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    # Rakish lower pirate seat framing brows & bandana dramatically like reference close-up!
    tilt = Matrix.Translation((0.0, 0.004, 1.692)) @ rot_mat((-4.0, 2.2, 0.0)).to_4x4() @ Matrix.Translation((0.0, -0.004, -1.692))

    # Crown (planar UV mapped after creation -> ZERO stretched radial shine!)
    c_rings = []
    for z, rx, ry in [(1.682, 0.096, 0.109), (1.718, 0.098, 0.112), (1.756, 0.092, 0.105), (1.775, 0.068, 0.078)]:
        c_rings.append([tilt @ Vector((math.cos(math.tau * s / 30) * rx, 0.005 + math.sin(math.tau * s / 30) * ry, z)) for s in range(30)])
    add_loft(bm, c_rings, mat_idx=0, cap_start=True, cap_end=True)

    # Sculpted 3-Cornered Gull-Wing Tricorne Brim with organic battered wave wear!
    n_brim = 64
    brim_levels = []
    outer_pts = []
    for frac in (0.0, 0.34, 0.70, 1.0):
        ring = []
        for s in range(n_brim):
            th = math.tau * s / n_brim
            c3 = math.cos(3.0 * (th + math.pi / 2.0))
            upturn = 0.5 * (1.0 - c3)
            brow_arch = max(0.0, -math.sin(th)) ** 1.35
            wear = 0.0035 * math.sin(th * 7.0 + 0.8) * frac
            reach = (0.146 * (1.0 - 0.43 * upturn) + 0.025 * abs(math.cos(th))) * frac
            lift = (0.108 * upturn + 0.038 * brow_arch * (1.0 - upturn)) * (frac ** 1.15) + wear
            x = math.cos(th) * (0.093 + reach)
            y = 0.005 + math.sin(th) * (0.105 + reach * 0.94)
            z = 1.680 + lift
            p = tilt @ Vector((x, y, z))
            ring.append(p)
            if frac == 1.0:
                outer_pts.append(p)
        brim_levels.append(ring)

    thick_rings = [[p + Vector((0, 0, 0.005)) for p in r] for r in brim_levels] + \
                  [[p - Vector((0, 0, 0.005)) for p in r] for r in reversed(brim_levels)]
    add_loft(bm, thick_rings, mat_idx=0, cap_start=False, cap_end=False)

    # Clean box/planar UVs on all leather-felt hat faces (prevents radial stretching!)
    for f in bm.faces:
        if f.material_index == 0:
            for lp in f.loops:
                co = lp.vert.co
                lp[uv_layer].uv = (co.x * 2.8 + 0.5, co.y * 2.8 + co.z * 0.6)

    # Refined Antique Gold Braided Piping along entire 3-cornered Tricorne rim!
    g_rings = []
    for i in range(n_brim):
        p = outer_pts[i]
        t = (outer_pts[(i + 1) % n_brim] - outer_pts[(i - 1) % n_brim]).normalized()
        up = Vector((0, 0, 1))
        b = t.cross(up).normalized()
        n = b.cross(t).normalized()
        g_rings.append([p + (b * math.cos(math.tau * k / 8) + n * math.sin(math.tau * k / 8)) * 0.0058 for k in range(8)])
    g_rings.append(g_rings[0])
    add_loft(bm, g_rings, mat_idx=1, cap_start=False, cap_end=False, uv_layer=uv_layer, u_tile=16.0, v_tile=1.0)

    # Flush Antique Brass Hat Cockade Pin nested neatly onto the outer upturned left brim (NOT a floating ball!)
    clasp_p = tilt @ Vector((0.150, -0.056, 1.726))
    add_sphere(bm, clasp_p, (0.005, 0.011, 0.011), u_segs=10, v_segs=6, mat_idx=1, rot_deg=(0, 18, 30))

    # Cohesive Sweeping Crimson Ostrich Plume (flat tapered feathery ribbon fronds curving harmoniously together — NO finger-like tubes!)
    plume_fronds = [
        # (path_pts, width_profile) — thin ribbon cross-section (thick=0.003..0.005, wide=0.018..0.044 -> tapered needle tip!)
        ([(-0.072,  0.006, 1.744), (-0.145, 0.042, 1.825), (-0.228, 0.098, 1.842), (-0.305, 0.152, 1.782)], [(0.004, 0.016), (0.006, 0.044), (0.005, 0.036), (0.001, 0.003)]),
        ([(-0.068,  0.020, 1.742), (-0.135, 0.068, 1.816), (-0.212, 0.130, 1.828), (-0.282, 0.188, 1.766)], [(0.004, 0.015), (0.006, 0.040), (0.004, 0.032), (0.001, 0.003)]),
        ([(-0.078, -0.008, 1.740), (-0.158, 0.020, 1.808), (-0.242, 0.068, 1.815), (-0.312, 0.118, 1.752)], [(0.004, 0.014), (0.005, 0.036), (0.004, 0.028), (0.001, 0.003)]),
        ([(-0.064,  0.028, 1.748), (-0.126, 0.080, 1.834), (-0.196, 0.144, 1.848), (-0.260, 0.200, 1.792)], [(0.003, 0.013), (0.005, 0.034), (0.004, 0.026), (0.001, 0.002)]),
        ([(-0.074,  0.012, 1.746), (-0.142, 0.054, 1.828), (-0.218, 0.115, 1.840), (-0.288, 0.172, 1.778)], [(0.003, 0.012), (0.005, 0.032), (0.004, 0.024), (0.001, 0.002)]),
    ]
    for pts, rads in plume_fronds:
        make_tube(bm, [tilt @ Vector(p) for p in pts], rads, segs=8, mat_idx=2, uv_layer=uv_layer, u_tile=1.0, v_tile=2.0)

    return finalize_mesh("SM_PirateCaptain_TricornHat", bm, mats, col, subsurf_levels=0)


# ---------------------------------------------------------------------------
# 4. MIDNIGHT-NAVY GREATCOAT, SHOULDER CAPELET, GOLD FILIGREE, LINEN SHIRT & TROUSERS
# ---------------------------------------------------------------------------
def build_greatcoat_and_garments(col):
    mats = [
        "M_NavyGreatcoat",     # 0
        "M_CoatGoldFiligree",  # 1 (UV-mapped baroque gilded scrolls!)
        "M_AntiqueGoldTrim",   # 2
        "M_LinenShirt",        # 3
        "M_CharcoalTrousers",  # 4
    ]
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    # A) Unbuttoned Cream Linen Pirate Shirt (cleanly clears recessed chest skin AND clears sash at waist!)
    shirt_levels = [
        (0.92, 0.144, 0.110, 0.00),
        (1.01, 0.148, 0.115, 0.00),
        (1.11, 0.156, 0.120, 0.00),
        (1.22, 0.166, 0.124, 0.01),
        (1.33, 0.176, 0.126, 0.10),  # Clean V-neck tucked snugly behind folded collar flaps (ZERO outer skin gap!)
        (1.42, 0.158, 0.114, 0.18),  # Full shoulder-to-neck shirt coverage meeting folded collar cleanly
    ]
    n_sh = 22
    sh_rings = []
    for z, rx, ry, v_gap in shirt_levels:
        th0 = -0.5 * math.pi + v_gap * math.pi
        th1 =  1.5 * math.pi - v_gap * math.pi
        ring = []
        for s in range(n_sh):
            th = th0 + (th1 - th0) * (s / (n_sh - 1))
            # Subtle vertical linen cloth folds on front chest!
            fold = 0.004 * math.sin(s * 2.2 + z * 8.0) if math.sin(th) < 0 else 0.0
            ring.append(Vector((math.cos(th) * (rx + fold), math.sin(th) * (ry + fold), z)))
        sh_rings.append(ring)
    add_loft(bm, sh_rings, mat_idx=3, cap_start=False, cap_end=False, closed_ring=False, uv_layer=uv_layer, u_tile=2.0, v_tile=2.0)

    # Open Folded Linen Shirt Collar Flaps + Criss-Cross Pirate Chest Lacing & Brass Eyelets!
    for sx in (-1, 1):
        c_pts = [
            (sx * 0.008, -0.124, 1.225),
            (sx * 0.044, -0.126, 1.320),
            (sx * 0.068, -0.102, 1.405),
            (sx * 0.074, -0.048, 1.448),
        ]
        make_tube(bm, c_pts, [(0.018, 0.007), (0.026, 0.008), (0.028, 0.008), (0.020, 0.007)], segs=8, mat_idx=3, uv_layer=uv_layer)
        # 3 small tarnished brass shirt lacing eyelets on each side of V-neck
        for ez, ex in ((1.255, 0.021), (1.288, 0.033), (1.320, 0.044)):
            add_torus(bm, (sx * ex, -0.124, ez), 0.0045, 0.0018, rot_deg=(90, 0, sx * 12), maj_segs=8, min_segs=5, mat_idx=2)
    # Crossed dark leather pirate shirt laces bridging the lower V-neck cleanly
    for z0, x0, z1, x1 in ((1.255, 0.021, 1.288, 0.033), (1.288, 0.033, 1.320, 0.044)):
        make_tube(bm, [(-x0, -0.125, z0), (0.0, -0.128, (z0 + z1) * 0.5), (x1, -0.125, z1)], [0.0024, 0.0024, 0.0024], segs=6, mat_idx=4)
        make_tube(bm, [( x0, -0.125, z0), (0.0, -0.128, (z0 + z1) * 0.5), (-x1, -0.125, z1)], [0.0024, 0.0024, 0.0024], segs=6, mat_idx=4)

    # B) Tailored Heroic Midnight-Navy Captain's Greatcoat (broader shoulders, richer heavy pleats, brass buttons!)
    coat_levels = [
        # (z, rx, ry, flare_back, open_gap_rad)
        (0.34, 0.292, 0.224, 0.075, 0.34 * math.pi),
        (0.46, 0.268, 0.205, 0.058, 0.33 * math.pi),
        (0.58, 0.244, 0.186, 0.044, 0.31 * math.pi),
        (0.70, 0.220, 0.166, 0.030, 0.29 * math.pi),
        (0.82, 0.194, 0.146, 0.016, 0.27 * math.pi),
        (0.94, 0.168, 0.128, 0.006, 0.25 * math.pi),  # Tailored athletic waist cinch
        (1.06, 0.170, 0.128, 0.000, 0.23 * math.pi),
        (1.18, 0.188, 0.136, 0.000, 0.22 * math.pi),
        (1.30, 0.212, 0.140, 0.000, 0.23 * math.pi),  # Broad heroic chest
        (1.40, 0.224, 0.134, 0.000, 0.25 * math.pi),  # Commanding naval shoulders!
        (1.45, 0.112, 0.102, 0.000, 0.28 * math.pi),  # Collar base
        (1.515, 0.124, 0.114, 0.012, 0.32 * math.pi), # Dramatic high admiral stand-up collar!
    ]
    n_arc = 28
    thick = 0.013
    outer_c, inner_c = [], []
    for z, rx, ry, fb, gap in coat_levels:
        th0 = -0.5 * math.pi + gap
        th1 =  1.5 * math.pi - gap
        orng, irng = [], []
        for s in range(n_arc):
            u = s / (n_arc - 1)
            th = th0 + (th1 - th0) * u
            ct, st = math.cos(th), math.sin(th)
            # Rich multi-harmonic heavy wool drape waves along lower coat skirt!
            skirt_w = max(0.0, (0.92 - z) / 0.58)
            drape = (0.015 * math.sin(th * 6.0) + 0.006 * math.cos(th * 11.0 + 0.5)) * skirt_w
            back_push = fb * max(0.0, st)
            vent_crease = -0.020 * (max(0.0, st) ** 14) if z < 0.84 else 0.0
            ox = ct * (rx + thick + drape)
            oy = st * (ry + thick + drape) + back_push + vent_crease
            ix = ct * (rx + drape * 0.8)
            iy = st * (ry + drape * 0.8) + back_push + vent_crease
            orng.append(Vector((ox, oy, z)))
            irng.append(Vector((ix, iy, z)))
        outer_c.append(orng)
        inner_c.append(irng)

    ov = [[bm.verts.new(p) for p in r] for r in outer_c]
    iv = [[bm.verts.new(p) for p in r] for r in inner_c]
    nL = len(coat_levels)
    for r in range(nL - 1):
        v0, v1 = r / (nL - 1), (r + 1) / (nL - 1)
        for s in range(n_arc - 1):
            u0, u1 = s / (n_arc - 1), (s + 1) / (n_arc - 1)
            # Outer midnight-navy wool (mat 0)
            fo = bm.faces.new((ov[r][s], ov[r][s + 1], ov[r + 1][s + 1], ov[r + 1][s]))
            fo.material_index = 0; fo.smooth = True
            for lp, uv in zip(fo.loops, ((u0 * 3, v0 * 3), (u1 * 3, v0 * 3), (u1 * 3, v1 * 3), (u0 * 3, v1 * 3))):
                lp[uv_layer].uv = uv
            # Inner navy lining (mat 0)
            fi = bm.faces.new((iv[r][s + 1], iv[r][s], iv[r + 1][s], iv[r + 1][s + 1]))
            fi.material_index = 0; fi.smooth = True
        # Front borders sealed with antique gold edge (mat 2)
        for ss, rev in ((0, False), (n_arc - 1, True)):
            fe = bm.faces.new((iv[r][ss], ov[r][ss], ov[r + 1][ss], iv[r + 1][ss])) if not rev else \
                 bm.faces.new((ov[r][ss], iv[r][ss], iv[r + 1][ss], ov[r + 1][ss]))
            fe.material_index = 2; fe.smooth = True
    # Bottom hem & collar top gold piping caps
    for s in range(n_arc - 1):
        fb = bm.faces.new((iv[0][s], iv[0][s + 1], ov[0][s + 1], ov[0][s])); fb.material_index = 2; fb.smooth = True
        ft = bm.faces.new((ov[-1][s], ov[-1][s + 1], iv[-1][s + 1], iv[-1][s])); ft.material_index = 2; ft.smooth = True

    # C) Ornate Gold Baroque Filigree Embroidered Trim Bands along Front Coat Edges & Lower Hem! (mat 1!)
    # Left & Right front embroidered coat panels running from Z=0.35m hem up to Z=1.40m lapel!
    for side_idx, sign_dir in ((1, 1.0), (n_arc - 2, -1.0)):
        pts_band, nrms_band = [], []
        for r in range(nL - 2):
            p = outer_c[r][side_idx]
            nrm = Vector((p.x, p.y, 0.0)).normalized()
            pts_band.append(p + nrm * 0.004)
            nrms_band.append(nrm)
        add_filigree_ribbon(bm, pts_band, nrms_band, width=0.064, thickness=0.008, mat_idx=1, uv_layer=uv_layer, u_repeats=4.5)

    # Bottom Hem Filigree Border wrapping cleanly all around the flared lower coat skirt (Z=0.375m)!
    hem_pts, hem_nrms = [], []
    for s in range(n_arc):
        p = outer_c[0][s].lerp(outer_c[1][s], 0.28)
        nrm = Vector((p.x, p.y, 0.0)).normalized()
        hem_pts.append(p + nrm * 0.004)
        hem_nrms.append(nrm)
    add_filigree_ribbon(bm, hem_pts, hem_nrms, width=0.056, thickness=0.007, mat_idx=1, uv_layer=uv_layer, u_repeats=5.5)

    # Collar Top Gold Trim Piping + 10 Ornate Tarnished Antique Brass Naval Coat Buttons (strictly down flat front panels!)
    make_tube(bm, outer_c[-1], [0.0055] * n_arc, segs=6, mat_idx=2, cap_start=True, cap_end=True)
    for side_idx in (2, n_arc - 3):
        for r_btn in (3, 4, 6, 7, 8):
            bp = outer_c[r_btn][side_idx]
            bn = Vector((bp.x, bp.y, 0.0)).normalized()
            add_sphere(bm, bp + bn * 0.008, (0.010, 0.006, 0.010), u_segs=10, v_segs=6, mat_idx=2,
                       rot_deg=(0, 0, math.degrees(math.atan2(bn.y, bn.x)) + 90))

    # D) SIGNATURE DRAPED SHOULDER CAPELET / STORM YOKE (Matches Back & Side Views!)
    # Drapes smoothly from collar Z=1.445m over shoulders (±0.235m) down upper back Z=1.23m with gold trim hem!
    cape_levels = []
    n_cap = 28
    for frac in (0.0, 0.35, 0.72, 1.0):
        ring = []
        for s in range(n_cap):
            # Wraps from front-right clavicle (-0.30*pi) around back (+0.5*pi) to front-left clavicle (+1.30*pi)
            th = -0.26 * math.pi + (1.52 * math.pi) * (s / (n_cap - 1))
            ct, st = math.cos(th), math.sin(th)
            # Scalloped capelet drop: deeper across upper back (+Y, st>0) and over outer shoulder caps!
            back_drop = 0.215 * max(0.0, st) + 0.105 * (1.0 - max(0.0, st))
            rx = 0.108 + 0.145 * frac
            ry = 0.102 + (0.072 if st > 0 else 0.048) * frac
            z = 1.452 - back_drop * (frac ** 1.15)
            ring.append(Vector((ct * rx, st * ry, z)))
        cape_levels.append(ring)

    # Build thick double-sided capelet shell + gold border hem piping!
    cv_out = [[bm.verts.new(p + Vector((0, 0, 0.006))) for p in r] for r in cape_levels]
    cv_in  = [[bm.verts.new(p - Vector((0, 0, 0.004))) for p in r] for r in cape_levels]
    for r in range(len(cape_levels) - 1):
        for s in range(n_cap - 1):
            fo = bm.faces.new((cv_out[r][s], cv_out[r][s + 1], cv_out[r + 1][s + 1], cv_out[r + 1][s]))
            fo.material_index = 0; fo.smooth = True
            fi = bm.faces.new((cv_in[r][s + 1], cv_in[r][s], cv_in[r + 1][s], cv_in[r + 1][s + 1]))
            fi.material_index = 0; fi.smooth = True
    # Filigree border & antique gold piping along the bottom edge of the shoulder capelet!
    cape_edge_pts = cape_levels[-1]
    cape_edge_nrms = [Vector((p.x, p.y, 0.25)).normalized() for p in cape_edge_pts]
    add_filigree_ribbon(bm, cape_edge_pts, cape_edge_nrms, width=0.032, thickness=0.007, mat_idx=1, uv_layer=uv_layer, u_repeats=3.0)
    make_tube(bm, [p + Vector((0, 0, -0.003)) for p in cape_edge_pts], [0.006] * n_cap, segs=6, mat_idx=2)

    # E) Relaxed Natural 20-deg A-Pose Greatcoat Sleeves + Smooth Tailored Shoulders (tucked cleanly under capelet!)
    for sx in (-1, 1):
        # Smooth anatomical deltoid bridge tucked flush INSIDE capelet shoulder cap (NO lumpy balls sticking up!)
        add_sphere(bm, (sx * 0.184, 0.000, 1.372), (0.062, 0.066, 0.052), u_segs=14, v_segs=10, mat_idx=0)
        # Exact natural arm chain: shoulder (±0.192, 0, 1.405) -> elbow (±0.282, 0.016, 1.135) -> wrist (±0.358, -0.012, 0.892)
        sh = Vector((sx * 0.185,  0.000, 1.395))
        el = Vector((sx * 0.282,  0.016, 1.135))
        wr = Vector((sx * 0.358, -0.012, 0.892))
        s_pts = [
            sh, sh.lerp(el, 0.25), sh.lerp(el, 0.60),
            sh.lerp(el, 0.86), el, el.lerp(wr, 0.14),  # 3-loop elbow bend zone!
            el.lerp(wr, 0.48), el.lerp(wr, 0.78), el.lerp(wr, 0.94)
        ]
        s_rad = [0.068, 0.064, 0.058, 0.055, 0.054, 0.052, 0.049, 0.052, 0.056]
        make_tube(bm, s_pts, s_rad, segs=16, mat_idx=0, uv_layer=uv_layer, u_tile=1.5, v_tile=2.5)

        # Wide Tailored Turned-Back Gauntlet Cuff (clean tailored flare + 3 brass naval cuff buttons!)
        c0 = el.lerp(wr, 0.54)
        c1 = el.lerp(wr, 0.74)
        c2 = el.lerp(wr, 0.94)
        make_tube(bm, [c0, c1, c2], [0.075, 0.070, 0.064], segs=18, mat_idx=1, cap_start=True, cap_end=True,
                  uv_layer=uv_layer, u_tile=2.0, v_tile=1.0)
        dir_fa = (wr - el).normalized()
        out_fa = Vector((sx, 0.0, 0.0)).normalized()
        make_tube(bm, [c0 - dir_fa * 0.005, c0 + dir_fa * 0.005], [0.077, 0.077], segs=18, mat_idx=2)
        make_tube(bm, [c2 - dir_fa * 0.005, c2 + dir_fa * 0.005], [0.066, 0.066], segs=18, mat_idx=2)
        for bi in (0.18, 0.50, 0.82):
            bc = c0.lerp(c2, bi) + out_fa * 0.071
            add_sphere(bm, bc, (0.006, 0.0085, 0.0085), u_segs=8, v_segs=6, mat_idx=2)

        # Pleated Off-White Linen Shirt Cuff peeking out past coat gauntlet!
        r0 = el.lerp(wr, 0.90)
        r1 = wr + dir_fa * 0.012
        ruf_rings = []
        for frac, rad in ((0.0, 0.044), (0.55, 0.052), (1.0, 0.055)):
            pc = r0.lerp(r1, frac)
            b = dir_fa.cross(Vector((0, 1, 0))).normalized()
            n = b.cross(dir_fa).normalized()
            ring = []
            for k in range(20):
                ang = math.tau * k / 20
                pleat = 1.0 + 0.08 * math.sin(ang * 10.0) * frac
                ring.append(pc + (b * math.cos(ang) + n * math.sin(ang)) * (rad * pleat))
            ruf_rings.append(ring)
        add_loft(bm, ruf_rings, mat_idx=3, cap_start=True, cap_end=True, uv_layer=uv_layer)

    # F) Dark Charcoal Tailored Trousers / Breeches (Bloused slightly above boot cuffs Z=0.44..0.94m!)
    pelvis_r = [
        [Vector((math.cos(math.tau * s / 18) * rx, math.sin(math.tau * s / 18) * ry, z)) for s in range(18)]
        for z, rx, ry in [(0.81, 0.118, 0.098), (0.86, 0.158, 0.118), (0.92, 0.160, 0.120), (0.98, 0.154, 0.114)]
    ]
    add_loft(bm, pelvis_r, mat_idx=4, cap_start=True, cap_end=True, uv_layer=uv_layer)
    for sx in (-1, 1):
        add_sphere(bm, (sx * 0.104, 0.0, 0.875), (0.086, 0.090, 0.076), u_segs=14, v_segs=8, mat_idx=4)
        hip = Vector((sx * 0.108,  0.000, 0.885))
        kne = Vector((sx * 0.116, -0.016, 0.505))
        btm = Vector((sx * 0.116, -0.008, 0.400))
        l_pts = [hip, hip.lerp(kne, 0.30), hip.lerp(kne, 0.65), hip.lerp(kne, 0.88), kne, kne.lerp(btm, 0.45), btm]
        l_rad = [(0.086, 0.088), (0.082, 0.084), (0.074, 0.076), (0.072, 0.074), (0.074, 0.075), (0.068, 0.070), (0.056, 0.058)]
        make_tube(bm, l_pts, l_rad, segs=16, mat_idx=4, uv_layer=uv_layer, u_tile=1.5, v_tile=2.0)

    return finalize_mesh("SM_PirateCaptain_Outfit", bm, mats, col, subsurf_levels=0)


# ---------------------------------------------------------------------------
# 5. CRIMSON LAYERED SASH + DRAPED LEFT-HIP TAILS, LEATHER BELT, BALDRIC & BOOTS
# ---------------------------------------------------------------------------
def build_sash_belts_boots(col):
    mats = ["M_CrimsonSash", "M_WornLeather", "M_DarkBootLeather", "M_AntiqueGoldTrim"]
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    # A) Multi-Folded Wrapped Crimson Waist Sash (worn UNDER greatcoat at back so ZERO red tears through coat back,
    # while wrapping richly across the open front chest/waist & flowing into twin left-hip sash tails!)
    sash_rings = []
    for k, (z, rx_f, ry_f) in enumerate([
        (0.895, 0.172, 0.138),
        (0.925, 0.184, 0.146),
        (0.955, 0.180, 0.144),
        (0.986, 0.185, 0.148),
        (1.016, 0.178, 0.142),
        (1.042, 0.166, 0.130),
    ]):
        ring = []
        for s in range(28):
            th = math.tau * s / 28
            ct, st = math.cos(th), math.sin(th)
            # In back (st > -0.15), tuck cleanly INSIDE the greatcoat inner lining (ry=0.110) so it NEVER z-fights coat back!
            back_tuck = max(0.0, (st + 0.15) / 1.15)
            rx = rx_f * (1.0 - 0.18 * back_tuck)
            ry = ry_f * (1.0 - 0.25 * back_tuck)
            fold = 0.0045 * math.sin(th * 4.0 + k * 1.4) * (1.0 - back_tuck)
            z_tilt = z - 0.015 * ct
            ring.append(Vector((ct * (rx + fold), st * (ry + fold), z_tilt)))
        sash_rings.append(ring)
    add_loft(bm, sash_rings, mat_idx=0, cap_start=True, cap_end=True, uv_layer=uv_layer, u_tile=2.5, v_tile=1.0)

    # Twin Flowing Draped Crimson Sash Tails hanging off Left Hip (+X, Z=0.94m down to Z=0.46m!)
    # Matches Front & Side turnaround silhouettes!
    sash_tail_specs = [
        # Front-left longer sash tail
        ([(0.135, -0.118, 0.945), (0.155, -0.125, 0.810), (0.172, -0.110, 0.650), (0.188, -0.095, 0.490)], 0.068, 0.036),
        # Side-left layered sash tail
        ([(0.168, -0.065, 0.935), (0.192, -0.055, 0.795), (0.208, -0.035, 0.645), (0.218, -0.015, 0.515)], 0.056, 0.028),
    ]
    for pts, w_top, w_bot in sash_tail_specs:
        n = len(pts)
        tail_rings = []
        for i, p in enumerate(pts):
            t = i / (n - 1)
            w = w_top * (1.0 - t) + w_bot * t
            p = Vector(p)
            nrm = Vector((p.x, p.y, 0.0)).normalized()
            side = Vector((0, 0, 1)).cross(nrm).normalized()
            ring = []
            for k in range(10):
                ang = math.tau * k / 10
                sway = 0.006 * math.sin(t * 4.5 + ang * 2.0)
                ring.append(p + side * (math.cos(ang) * w) + nrm * (math.sin(ang) * 0.011 + sway))
            tail_rings.append(ring)
        add_loft(bm, tail_rings, mat_idx=0, cap_start=True, cap_end=True, uv_layer=uv_layer, u_tile=1.0, v_tile=2.0)

    # B) Wide Distressed Dark-Brown Leather Waist Belt cleanly OUTSIDE greatcoat & sash (ZERO clipping in Back View!)
    belt_rings = [
        [Vector((math.cos(math.tau * s / 28) * 0.198, math.sin(math.tau * s / 28) * 0.158 + (0.008 if math.sin(math.tau * s / 28) > 0 else 0.0), z)) for s in range(28)]
        for z in (0.955, 0.985, 1.015)
    ]
    add_loft(bm, belt_rings, mat_idx=1, cap_start=True, cap_end=True, uv_layer=uv_layer, u_tile=4.0, v_tile=0.4)
    # Chunky rectangular antique brass waist buckle + prong + leather keeper
    by, bz = -0.161, 0.985
    add_rounded_box(bm, (0.0, by, bz + 0.034), (0.088, 0.015, 0.013), bevel_w=0.003, mat_idx=3)
    add_rounded_box(bm, (0.0, by, bz - 0.034), (0.088, 0.015, 0.013), bevel_w=0.003, mat_idx=3)
    add_rounded_box(bm, (-0.039, by, bz), (0.013, 0.015, 0.078), bevel_w=0.003, mat_idx=3)
    add_rounded_box(bm, ( 0.039, by, bz), (0.013, 0.015, 0.078), bevel_w=0.003, mat_idx=3)
    add_rounded_box(bm, (0.0, by - 0.004, bz), (0.008, 0.012, 0.068), bevel_w=0.002, mat_idx=3)
    add_rounded_box(bm, (-0.062, by + 0.004, bz), (0.020, 0.018, 0.066), bevel_w=0.003, mat_idx=1)

    # C) Diagonal Cross-Chest Leather Baldric cleanly hugging shoulder & outside greatcoat (ZERO floating corner or back clipping!)
    n_bal = 36
    bal_rings = []
    for i in range(n_bal + 1):
        th = math.tau * i / n_bal
        u, v = math.cos(th), math.sin(th)
        cx = (-0.174 if u > 0 else -0.208) * u
        cy = -0.154 * v + (0.018 if v < 0 else 0.0)  # Extra back clearance over greatcoat + capelet!
        cz = 1.174 + 0.222 * u
        out = Vector((cx / 0.19, cy / 0.155, 0.0)).normalized()
        tan = Vector((0.19 * v, -0.154 * u, -0.222 * v)).normalized()
        side = out.cross(tan).normalized()
        p = Vector((cx, cy, cz))
        bal_rings.append([p - out * 0.005 - side * 0.026, p + out * 0.007 - side * 0.026,
                          p + out * 0.007 + side * 0.026, p - out * 0.005 + side * 0.026])
    add_loft(bm, bal_rings, mat_idx=1, cap_start=False, cap_end=False, uv_layer=uv_layer, u_tile=1.0, v_tile=5.0)
    # Hollow Antique Brass Baldric Chest Buckle (matching Front view!)
    bpos = Vector((-0.012, -0.159, 1.192))
    bm_rot = rot_mat((0, -40, 0))
    for off, sz in [((0, 0, 0.026), (0.068, 0.014, 0.011)), ((0, 0, -0.026), (0.068, 0.014, 0.011)),
                    ((-0.029, 0, 0), (0.011, 0.014, 0.060)), ((0.029, 0, 0), (0.011, 0.014, 0.060)),
                    ((0, -0.003, 0), (0.007, 0.010, 0.052))]:
        add_rounded_box(bm, bpos + bm_rot @ Vector(off), sz, rot_deg=(0, -40, 0), bevel_w=0.002, mat_idx=3)

    # Secondary lower diagonal hip sword-hanger strap cleanly OUTSIDE back coat!
    hip_strap = [
        Vector((-0.194, 0.065, 0.96)), Vector((-0.085, 0.172, 0.93)),
        Vector((0.065, 0.176, 0.89)), Vector((0.192, 0.105, 0.86)), Vector((0.222, 0.015, 0.87))
    ]
    make_tube(bm, hip_strap, [(0.006, 0.018)] * len(hip_strap), segs=8, mat_idx=1, uv_layer=uv_layer)

    # D) Seamless Rugged Distressed Pirate Boots (ZERO ankle pinch, accordion slouch folds, thick stitched outsole & buckled strap!)
    for sx in (-1, 1):
        bx = sx * 0.118
        # Continuous boot shaft reaching deep into heel/instep (Z=0.042 -> 0.460) with authentic slouch ankle creases!
        sh_pts = [
            (bx,  0.002, 0.042), (bx,  0.004, 0.088), (bx,  0.002, 0.125),
            (bx,  0.004, 0.162), (bx,  0.000, 0.205), (bx, -0.002, 0.275),
            (bx, -0.007, 0.355), (bx, -0.013, 0.460),
        ]
        sh_rad = [
            (0.055, 0.066), (0.056, 0.064), (0.061, 0.067),
            (0.055, 0.061), (0.060, 0.064), (0.058, 0.062),
            (0.065, 0.069), (0.071, 0.074),
        ]
        make_tube(bm, sh_pts, sh_rad, segs=18, mat_idx=2, uv_layer=uv_layer, u_tile=1.6, v_tile=2.2)

        # Wide Folded-Over Slouch Boot Cuff with weathered notch & organic rim (Z=0.365..0.506m!)
        cuff_rings = []
        for frac, z, rx, ry in [(0.0, 0.365, 0.092, 0.094), (0.35, 0.415, 0.090, 0.092),
                                (0.75, 0.468, 0.087, 0.089), (1.0, 0.506, 0.083, 0.085)]:
            ring = []
            for s in range(22):
                th = math.tau * s / 22
                notch = 0.024 * (1.0 - frac) * max(0.0, math.cos(th - (0.35 if sx > 0 else math.pi - 0.35))) ** 6
                wrinkle = 1.0 + 0.032 * math.sin(th * 5.0 + frac * 3.2)
                ring.append(Vector((bx + math.cos(th) * rx * wrinkle, -0.010 + math.sin(th) * ry * wrinkle, z + notch)))
            cuff_rings.append(ring)
        thick_cuff = cuff_rings + [[Vector((bx + (p.x - bx) * 0.84, -0.010 + (p.y + 0.010) * 0.84, p.z)) for p in r] for r in reversed(cuff_rings)]
        add_loft(bm, thick_cuff, mat_idx=1, cap_start=False, cap_end=False, uv_layer=uv_layer, u_tile=2.0, v_tile=0.8)

        # Clean Contoured Boot Foot + Integrated Rounded Sole & Stacked Heel (ZERO protruding boxy blocks!)
        foot_slices = [
            ( 0.064, 0.000, 0.106, 0.048),  # Solid heel cup bridging cleanly into shaft
            ( 0.012, 0.000, 0.114, 0.055),  # Full instep & stacked heel (ZERO ankle gap!)
            (-0.040, 0.016, 0.096, 0.052),  # Sculpted arch waist under sole
            (-0.102, 0.000, 0.076, 0.056),  # Ball of forefoot grounded at Z=0
            (-0.174, 0.000, 0.060, 0.051),  # Worn toe box
            (-0.220, 0.008, 0.044, 0.034),  # Rounded toe tip
        ]
        f_rings = []
        for y, zb, zt, hw in foot_slices:
            zc, hz = 0.5 * (zb + zt), 0.5 * (zt - zb)
            ring = []
            for s in range(16):
                th = math.tau * s / 16
                px = bx + math.cos(th) * hw
                pz = max(zb, zc + math.sin(th) * hz)
                ring.append(Vector((px, y, pz)))
            f_rings.append(ring)
        add_loft(bm, f_rings, mat_idx=2, cap_start=True, cap_end=True, uv_layer=uv_layer)

        # Double Snug Leather Ankle Harness Strap + Antique Brass Outer Roller Buckle!
        add_torus(bm, (bx, -0.010, 0.100), 0.057, 0.0080, rot_deg=(20, 0, 0), maj_segs=18, min_segs=6, mat_idx=1)
        add_rounded_box(bm, (bx + sx * 0.056, -0.018, 0.102), (0.009, 0.026, 0.026), rot_deg=(18, 0, 0), bevel_w=0.0025, mat_idx=3)

    return finalize_mesh("SM_PirateCaptain_SashBeltsBoots", bm, mats, col, subsurf_levels=0)


# ---------------------------------------------------------------------------
# 6. PIRATE CUTLASS & LEATHER SCABBARD (Matching SWORD Callout Inset!)
# ---------------------------------------------------------------------------
def build_sword_and_scabbard(col):
    # Hanging naturally at Captain's Left Hip (+X = 0.215), angled down & backward (+Y)
    s0 = Vector((0.215, -0.045, 0.905))  # Scabbard throat near left hip
    s1 = Vector((0.268,  0.075, 0.610))
    s2 = Vector((0.312,  0.205, 0.315))  # Scabbard chape tip below coat hem!
    axis = (s2 - s0).normalized()

    # A) Leather & Brass Cutlass Scabbard
    bm_s = bmesh.new()
    uv_s = bm_s.loops.layers.uv.verify()
    make_tube(bm_s, [s0, s1, s2], [(0.013, 0.027), (0.012, 0.024), (0.008, 0.015)], segs=12, mat_idx=0, uv_layer=uv_s)
    # Antique Brass Throat Locket & Long Pointed Chape Tip (visible poking below coat in Front view!)
    make_tube(bm_s, [s0 - axis * 0.005, s0.lerp(s1, 0.22)], [(0.015, 0.030), (0.014, 0.028)], segs=12, mat_idx=1)
    make_tube(bm_s, [s1.lerp(s2, 0.65), s2 + axis * 0.025], [(0.011, 0.021), (0.005, 0.008)], segs=12, mat_idx=1)
    ob_scab = finalize_mesh("SM_Prop_Scabbard", bm_s, ["M_WornLeather", "M_AntiqueGoldTrim"], col)

    # B) Pirate Cutlass (Matches SWORD inset: ribbed dark grip, round brass pommel, curved D-guard & shell guard, curved steel blade!)
    bm_c = bmesh.new()
    hilt_top = s0 - axis * 0.148
    guard_pt = s0 - axis * 0.010

    # Ribbed dark leather sword grip (7 subtle ribbed leather rings!)
    grip_pts = [hilt_top.lerp(guard_pt, i / 12.0) for i in range(13)]
    grip_rad = [(0.0155 if i % 2 == 0 else 0.0125, 0.0195 if i % 2 == 0 else 0.0160) for i in range(13)]
    make_tube(bm_c, grip_pts, grip_rad, segs=12, mat_idx=2)

    # Ornate Rounded Antique Brass Pommel + Cap Stud
    add_sphere(bm_c, hilt_top - axis * 0.014, (0.021, 0.022, 0.021), u_segs=12, v_segs=8, mat_idx=1)
    add_sphere(bm_c, hilt_top - axis * 0.032, (0.010, 0.010, 0.010), u_segs=8, v_segs=6, mat_idx=1)

    # Curved Cupped Crossguard & Graceful Sweeping Brass D-Guard Knuckle Bow (SWORD inset!)
    # Forward-knuckle normal pointing toward -Y/+X
    fwd = Vector((0.15, -0.95, -0.25))
    fwd = (fwd - axis * fwd.dot(axis)).normalized()
    side = axis.cross(fwd).normalized()

    # Oval scalloped brass cup guard at blade base
    cup_rings = []
    for f_i, (off, r1, r2) in enumerate([(-0.010, 0.020, 0.028), (0.0, 0.034, 0.056), (0.010, 0.028, 0.048)]):
        c = guard_pt + axis * off
        cup_rings.append([c + side * (math.cos(math.tau * k / 16) * r1) + fwd * (math.sin(math.tau * k / 16) * r2) for k in range(16)])
    add_loft(bm_c, cup_rings, mat_idx=1, cap_start=True, cap_end=True)

    # Sweeping curved D-guard bow from pommel around front knuckles into cup guard + curled quillon tip!
    bow_pts = [
        hilt_top + fwd * 0.016,
        hilt_top.lerp(guard_pt, 0.25) + fwd * 0.054,
        hilt_top.lerp(guard_pt, 0.58) + fwd * 0.064,
        hilt_top.lerp(guard_pt, 0.88) + fwd * 0.052,
        guard_pt + fwd * 0.028,
        guard_pt - fwd * 0.048,
        guard_pt - fwd * 0.068 + axis * 0.018,  # Curled rear quillon finial!
    ]
    make_tube(bm_c, bow_pts, [0.006, 0.009, 0.011, 0.010, 0.008, 0.008, 0.006], segs=10, mat_idx=1)

    # Curved Weathered Steel Cutlass Blade (nested cleanly inside scabbard at rest, ready to draw in CutlassSlash!)
    b_pts = [
        guard_pt + axis * 0.006,
        s0.lerp(s2, 0.30) - fwd * 0.004,
        s0.lerp(s2, 0.62) - fwd * 0.014,
        s0.lerp(s2, 0.86) - fwd * 0.012,
        s2 - axis * 0.018,
    ]
    # Sharp diamond-section sabre blade!
    blade_rings = []
    b_widths = [(0.0045, 0.022), (0.0042, 0.021), (0.0038, 0.022), (0.0030, 0.018), (0.0015, 0.004)]
    for p, (tw, bw) in zip(b_pts, b_widths):
        # 6-point sharp-edge sabre cross-section (spine back, bevel mid, razor cutting edge front!)
        ring = [
            p + fwd * bw,                       # Razor cutting edge
            p + fwd * (bw * 0.3) + side * tw,
            p - fwd * bw + side * (tw * 0.7),   # Flat spine edge
            p - fwd * bw - side * (tw * 0.7),
            p + fwd * (bw * 0.3) - side * tw,
        ]
        blade_rings.append(ring)
    add_loft(bm_c, blade_rings, mat_idx=0, cap_start=True, cap_end=True)
    ob_cut = finalize_mesh("SM_Prop_Cutlass", bm_c, ["M_WeatheredSteel", "M_AntiqueGoldTrim", "M_WornLeather"], col)

    return [ob_scab, ob_cut]


def build_all():
    col = bpy.data.collections["COL_PirateCaptain_Meshes"]
    body = build_head_and_hands(col)
    hair = build_hair_beard_bandana(col)
    hat  = build_tricorn_hat(col)
    outf = build_greatcoat_and_garments(col)
    sash = build_sash_belts_boots(col)
    props = build_sword_and_scabbard(col)
    objs = [body, hair, hat, outf, sash] + props

    stats = {}
    tot = 0
    for o in objs:
        o.data.calc_loop_triangles()
        t = len(o.data.loop_triangles)
        tot += t
        stats[o.name] = {"tris": t, "verts": len(o.data.vertices), "dims": [round(x, 3) for x in o.dimensions]}
    return {"total_tris": tot, "meshes": stats}
