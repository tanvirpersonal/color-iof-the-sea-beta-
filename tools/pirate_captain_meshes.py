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
# 1. REALISTIC HEAD, CHEST V-NECK SKIN, BOTH EYES, TEETH & 4 EXPRESSION SHAPE KEYS!
# ---------------------------------------------------------------------------
def build_head_and_hands(col):
    mats = [
        "M_CaptainSkin", "M_CaptainLips", "M_EyeWhite", "M_EyeHazel",
        "M_EyePupil", "M_SkinScar", "M_DarkWavyHair", "M_TeethIvory"
    ]
    bm = bmesh.new()

    # A) Exposed Upper Chest & Neck + Sculpted Realistic Male Head (Z=1.22m to 1.745m)
    # High-density sculpted 28-segment facial loft with realistic brow, cheekbones, orbital recesses, lips & strong jaw!
    head_levels = [
        # (z, y_off, rx, ry_front, ry_back, jaw_square)
        (1.250,  0.004, 0.135, 0.108, 0.105, 0.0),  # Upper chest (visible inside open V-neck shirt!)
        (1.345,  0.006, 0.125, 0.102, 0.100, 0.0),  # Collarbone / clavicle chest
        (1.415,  0.008, 0.068, 0.064, 0.066, 0.0),  # Base of neck
        (1.465,  0.006, 0.056, 0.055, 0.060, 0.0),  # Mid neck (sternocleidomastoid taper)
        (1.500,  0.004, 0.054, 0.058, 0.062, 0.0),  # Upper neck / under-chin
        (1.518, -0.014, 0.048, 0.088, 0.064, 0.25), # Chiseled chin bottom
        (1.542, -0.010, 0.066, 0.100, 0.076, 0.35), # Strong masculine jawline & lower lip base
        (1.564, -0.007, 0.074, 0.103, 0.084, 0.28), # Lower lip line
        (1.576, -0.006, 0.076, 0.101, 0.088, 0.22), # Mouth parting line
        (1.589, -0.006, 0.078, 0.104, 0.091, 0.18), # Upper lip / philtrum
        (1.612, -0.004, 0.082, 0.103, 0.095, 0.12), # High cheekbones / nose base
        (1.635, -0.002, 0.082, 0.097, 0.098, 0.06), # Eye line (recessed orbits)
        (1.658, -0.002, 0.083, 0.104, 0.100, 0.08), # Prominent masculine brow ridge
        (1.688,  0.002, 0.082, 0.099, 0.101, 0.04), # Forehead (bandana sits here)
        (1.720,  0.006, 0.074, 0.086, 0.092, 0.00), # Upper cranium
        (1.744,  0.010, 0.046, 0.052, 0.056, 0.00), # Crown
    ]
    segs = 28
    rings = []
    for z, yc, rx, ry_f, ry_b, jsq in head_levels:
        ring = []
        for s in range(segs):
            th = math.tau * s / segs
            ct, st = math.cos(th), math.sin(th)
            ry = ry_f if st < 0 else ry_b
            # Squaring jawline slightly for masculine superhero/pirate cheek planes
            sq = 1.0 + jsq * 0.14 * (abs(ct * st) ** 0.7) if st < 0 else 1.0
            x = ct * rx * sq
            y = yc + st * ry * sq

            # Deep realistic orbital sockets around Z=1.635, X=±0.032
            if 1.618 <= z <= 1.652 and st < -0.50 and 0.16 < abs(ct) < 0.72:
                orbit_d = math.exp(-((abs(ct) - 0.41) / 0.18) ** 2) * math.exp(-((z - 1.635) / 0.014) ** 2)
                y += 0.020 * orbit_d
            # Subtle cheekbone fullness below outer orbits
            if 1.595 <= z <= 1.622 and st < -0.35 and 0.45 < abs(ct) < 0.88:
                y -= 0.005 * math.exp(-((z - 1.610) / 0.012) ** 2)
            # Sculpted lip bow protrusion centered cleanly at Z=1.564..1.578 (BELOW moustache!)
            if 1.556 <= z <= 1.580 and st < -0.82 and abs(ct) < 0.32:
                lip_w = math.cos((abs(ct) / 0.32) * (math.pi * 0.5))
                if abs(z - 1.568) < 0.003:
                    y += 0.004 * lip_w  # Mouth parting line
                else:
                    y -= 0.006 * lip_w  # Upper & lower lip pillow
            ring.append(Vector((x, y, z)))
        rings.append(ring)

    vr_head = add_loft(bm, rings, mat_idx=0, cap_start=True, cap_end=True)

    # Sculpted 3D Upper & Lower Lips proud of face skin (Y=-0.111) + subtle mouth crease!
    make_tube(bm,
              [(-0.022, -0.100, 1.573), (-0.009, -0.110, 1.5755), (0.0, -0.111, 1.574), (0.009, -0.110, 1.5755), (0.022, -0.100, 1.573)],
              [0.0022, 0.0038, 0.0034, 0.0038, 0.0022], segs=8, mat_idx=1)
    make_tube(bm,
              [(-0.020, -0.100, 1.567), (-0.009, -0.110, 1.5655), (0.0, -0.111, 1.565), (0.009, -0.110, 1.5655), (0.020, -0.100, 1.567)],
              [0.0020, 0.0044, 0.0048, 0.0044, 0.0020], segs=8, mat_idx=1)
    # Dark interior mouth line cleanly recessed at Y=-0.106 between lips
    make_tube(bm,
              [(-0.021, -0.100, 1.5705), (0.0, -0.108, 1.5705), (0.021, -0.100, 1.5705)],
              [0.0014, 0.0022, 0.0014], segs=6, mat_idx=4)

    # Sculpted Straight Masculine Nose (narrower refined bridge, dorsum, tip, nostrils)
    nose_pts = [
        (0.0, -0.096, 1.652),
        (0.0, -0.108, 1.630),
        (0.0, -0.120, 1.608),
        (0.0, -0.116, 1.599),
        (0.0, -0.103, 1.597),
    ]
    make_tube(bm, nose_pts, [(0.0085, 0.008), (0.0092, 0.009), (0.0108, 0.010), (0.0098, 0.0085), (0.007, 0.006)], segs=10, mat_idx=0)
    for sx in (-1, 1):
        add_sphere(bm, (sx * 0.0115, -0.108, 1.601), (0.0078, 0.0078, 0.0060), u_segs=10, v_segs=6, mat_idx=0)

    # Realistic Ears
    for sx in (-1, 1):
        add_sphere(bm, (sx * 0.083, 0.004, 1.626), (0.011, 0.019, 0.028), u_segs=10, v_segs=8, mat_idx=0, rot_deg=(0, 0, -sx * 14))

    # BOTH Piercing Hazel-Olive Realistic Eyes + Clean Non-Clipping Eyelids & Dark Lash Lines!
    for sx in (-1, 1):
        ex, ey, ez = sx * 0.032, -0.089, 1.635
        # Sclera eyeball proud of recessed orbit socket
        add_sphere(bm, (ex, ey, ez), (0.0135, 0.0130, 0.0125), u_segs=16, v_segs=10, mat_idx=2)
        # Hazel-olive iris & crisp pupil cleanly facing -Y (front of eye at Y = -0.102)
        add_sphere(bm, (ex, ey - 0.0096, ez), (0.0072, 0.0040, 0.0072), u_segs=14, v_segs=8, mat_idx=3)
        add_sphere(bm, (ex, ey - 0.0122, ez), (0.0036, 0.0022, 0.0036), u_segs=10, v_segs=6, mat_idx=4)
        # Clean upper eyelid skin fold arching ABOVE the iris (no intersection!)
        make_tube(bm,
                  [(ex - sx * 0.016, ey - 0.003, ez + 0.003), (ex, ey - 0.0120, ez + 0.0092), (ex + sx * 0.016, ey - 0.003, ez + 0.0045)],
                  [0.0028, 0.0042, 0.0028], segs=8, mat_idx=0)
        # Subtle dark upper eyelash rim right under upper lid for fierce realistic eye definition!
        make_tube(bm,
                  [(ex - sx * 0.014, ey - 0.004, ez + 0.002), (ex, ey - 0.0130, ez + 0.0068), (ex + sx * 0.014, ey - 0.004, ez + 0.0032)],
                  [0.0014, 0.0020, 0.0014], segs=6, mat_idx=6)
        # Clean lower eyelid rim tucking below sclera
        make_tube(bm,
                  [(ex - sx * 0.014, ey - 0.003, ez - 0.0045), (ex, ey - 0.0115, ez - 0.0088), (ex + sx * 0.014, ey - 0.002, ez - 0.0045)],
                  [0.0022, 0.0030, 0.0022], segs=8, mat_idx=0)
        # Thick sculpted dark pirate eyebrows (furrowed intense look matching close-up!)
        make_tube(bm,
                  [(sx * 0.011, -0.104, 1.651), (sx * 0.032, -0.105, 1.657), (sx * 0.055, -0.094, 1.654)],
                  [0.0052, 0.0062, 0.0036], segs=8, mat_idx=6)

    # Flush Subtle Diagonal Healed Cheek Scar on Captain's Left Cheek (+X)
    make_tube(bm,
              [(0.044, -0.088, 1.617), (0.054, -0.083, 1.602), (0.062, -0.075, 1.590)],
              [0.0012, 0.0016, 0.0011], segs=6, mat_idx=5)

    # Hidden Upper & Lower Teeth Row tucked right behind lips (revealed cleanly in 'Angry' snarl shape key!)
    make_tube(bm,
              [(-0.019, -0.098, 1.5715), (0.0, -0.1085, 1.5715), (0.019, -0.098, 1.5715)],
              [(0.0028, 0.0038), (0.0028, 0.0038), (0.0028, 0.0038)], segs=8, mat_idx=7)

    # B) Realistic Muscular Hands & Relaxed A-Pose Fingers (Natural 20-deg arms-down A-pose!)
    # Exact wrist positions: (±0.358, -0.012, 0.892) pointing down-outward along arm_dir!
    for sx in (-1, 1):
        wrist = Vector((sx * 0.358, -0.012, 0.892))
        arm_dir = Vector((sx * 0.28, -0.06, -0.958)).normalized()
        # Palms face slightly inward toward thighs (matching front turnaround!)
        palm_in = Vector((-sx * 0.92, -0.32, -0.22)).normalized()
        palm_in = (palm_in - arm_dir * palm_in.dot(arm_dir)).normalized()
        thumb_fwd = arm_dir.cross(palm_in).normalized() * sx
        if thumb_fwd.y > 0:
            thumb_fwd = -thumb_fwd

        # Sculpted palm with metacarpal taper
        p_rings = []
        for dist, rw, rt in [(-0.010, 0.030, 0.019), (0.025, 0.038, 0.020), (0.064, 0.041, 0.018), (0.078, 0.036, 0.015)]:
            c = wrist + arm_dir * dist
            ring = [c + thumb_fwd * (math.cos(math.tau * s / 12) * rw) + palm_in * (math.sin(math.tau * s / 12) * rt) for s in range(12)]
            p_rings.append(ring)
        add_loft(bm, p_rings, mat_idx=0, cap_start=True, cap_end=True)

        # 4 Naturally Relaxed Curved Fingers (Index, Middle, Ring, Pinky)
        knuckle = wrist + arm_dir * 0.074
        for f_off, flen, frad in [(0.026, 0.072, 0.010), (0.008, 0.078, 0.0105), (-0.010, 0.073, 0.0098), (-0.026, 0.058, 0.0086)]:
            f0 = knuckle + thumb_fwd * f_off
            d1 = (arm_dir * 0.92 + palm_in * 0.38).normalized()
            d2 = (arm_dir * 0.72 + palm_in * 0.69).normalized()
            f1 = f0 + arm_dir * (flen * 0.42)
            f2 = f1 + d1 * (flen * 0.34)
            f3 = f2 + d2 * (flen * 0.24)
            make_tube(bm, [f0, f1, f2, f3], [frad, frad * 0.90, frad * 0.78, frad * 0.62], segs=8, mat_idx=0)

        # Opposable Thumb on front (-Y) edge
        t0 = wrist + arm_dir * 0.026 + thumb_fwd * 0.032 + palm_in * 0.006
        td1 = (arm_dir * 0.76 + thumb_fwd * 0.56 + palm_in * 0.32).normalized()
        td2 = (arm_dir * 0.82 + thumb_fwd * 0.22 + palm_in * 0.52).normalized()
        t1 = t0 + td1 * 0.035
        t2 = t1 + td2 * 0.029
        make_tube(bm, [t0, t1, t2], [0.013, 0.011, 0.0088], segs=8, mat_idx=0)

    ob = finalize_mesh("SM_PirateCaptain_Body", bm, mats, col, subsurf_levels=1)

    # Add Real Facial Expression Shape Keys matching the Reference's 3 Portraits (NEUTRAL, ANGRY, SMIRK + BLINK)!
    ob.shape_key_add(name="Basis", from_mix=False)

    # 1. ANGRY: furrowed lowered inner brows, squinted fierce eyes, parted snarling lips revealing ivory teeth!
    sk_angry = ob.shape_key_add(name="Angry", from_mix=False)
    for v in ob.data.vertices:
        co = v.co.copy()
        if co.z > 1.50 and co.y < -0.05:
            # Furrow brows inward & down (strictly Z >= 1.648 so eyelids don't clip)
            if 1.648 <= co.z <= 1.668 and abs(co.x) < 0.058:
                w = math.exp(-((abs(co.x) - 0.014) / 0.026) ** 2)
                co.z -= 0.0075 * w
                co.x *= (1.0 - 0.06 * w)
            # Part upper lip UP cleanly without pushing skin past moustache!
            if 1.571 <= co.z <= 1.582 and abs(co.x) < 0.028 and co.y < -0.102:
                w = math.cos((abs(co.x) / 0.028) * math.pi * 0.5)
                co.z += 0.0055 * w
            # Drop lower lip & jaw DOWN cleanly to bare teeth!
            if 1.520 <= co.z <= 1.570 and abs(co.x) < 0.036 and co.y < -0.082:
                w = math.cos((abs(co.x) / 0.036) * math.pi * 0.5)
                co.z -= 0.0095 * w
        sk_angry.data[v.index].co = co

    # 2. SMIRK: charismatic asymmetric raised mouth corner (+X) & slightly raised brow!
    sk_smirk = ob.shape_key_add(name="Smirk", from_mix=False)
    for v in ob.data.vertices:
        co = v.co.copy()
        if co.z > 1.50 and co.y < -0.05:
            if 1.560 <= co.z <= 1.582 and 0.002 < co.x < 0.036 and co.y < -0.095:
                w = math.exp(-((co.x - 0.020) / 0.014) ** 2) * math.exp(-((co.z - 1.571) / 0.012) ** 2)
                co.z += 0.0065 * w
                co.x += 0.0035 * w
            if 1.649 <= co.z <= 1.668 and 0.014 < co.x < 0.058:
                w = math.exp(-((co.x - 0.036) / 0.018) ** 2)
                co.z += 0.0055 * w
        sk_smirk.data[v.index].co = co

    # 3. BLINK: clean eyelid closure for lively realism!
    sk_blink = ob.shape_key_add(name="Blink", from_mix=False)
    for v in ob.data.vertices:
        co = v.co.copy()
        if 1.635 <= co.z <= 1.646 and co.y < -0.090 and 0.016 < abs(co.x) < 0.048:
            w = math.exp(-((abs(co.x) - 0.032) / 0.014) ** 2)
            co.z -= 0.0085 * w
        sk_blink.data[v.index].co = co

    return ob


# ---------------------------------------------------------------------------
# 2. WAVY DARK HAIR, TRIMMED SHORT RUGGED BEARD & CRIMSON FOREHEAD BANDANA
# ---------------------------------------------------------------------------
def build_hair_beard_bandana(col):
    mats = ["M_DarkWavyHair", "M_CrimsonSash"]
    bm = bmesh.new()

    # A) Fuller Sculpted Rugged Short Beard & Moustache (hugging jaw, cheeks & chin naturally like close-up portrait!)
    for sx in (-1, 1):
        # Moustache cleanly above upper lip curving down into chin goatee!
        m_pts = [
            (0.0, -0.108, 1.585),
            (sx * 0.016, -0.107, 1.584),
            (sx * 0.028, -0.098, 1.574),
            (sx * 0.032, -0.094, 1.556),
            (sx * 0.020, -0.099, 1.536),
        ]
        make_tube(bm, m_pts, [0.0056, 0.0064, 0.0062, 0.0066, 0.0075], segs=8, mat_idx=0)
        # Tightly overlapping trimmed cheek-to-chin beard layers (higher cheek coverage + seamless chin blend!)
        for z_off, y_in, r_sc in [(0.022, 0.003, 0.65), (0.010, 0.001, 0.88), (-0.002, 0.0, 1.0), (-0.014, 0.002, 0.90)]:
            j_pts = [
                (sx * 0.080, -0.022, 1.608 + z_off * 0.65),
                (sx * 0.076, -0.048, 1.572 + z_off * 0.85),
                (sx * 0.056, -0.080, 1.545 + z_off * 0.80),
                (sx * 0.026, -0.098, 1.530 + z_off * 0.65),
                (0.0,        -0.102, 1.526 + z_off * 0.55),
            ]
            make_tube(bm, j_pts, [0.0065 * r_sc, 0.0088 * r_sc, 0.0098 * r_sc, 0.0102 * r_sc, 0.0096 * r_sc], segs=8, mat_idx=0)
    # Sculpted trimmed chin & soul-patch cleanly bridging lower lip to goatee!
    add_sphere(bm, (0.0, -0.099, 1.530), (0.034, 0.016, 0.022), u_segs=14, v_segs=8, mat_idx=0)
    add_sphere(bm, (0.0, -0.102, 1.553), (0.013, 0.007, 0.011), u_segs=10, v_segs=6, mat_idx=0)

    # B) Lush Layered Wavy Dark Shoulder-Length Hair (sculpted continuous inner hair mass + flowing wavy outer curls!)
    add_sphere(bm, (0.0, 0.018, 1.665), (0.088, 0.098, 0.088), u_segs=18, v_segs=10, mat_idx=0)
    # Continuous flowing wavy back/side hair cloak so there are zero pipe-gaps in Back View!
    h_cloak_rings = []
    for k, (z, rad_s, y_push, flare) in enumerate([
        (1.665, 1.00, 0.006, 0.000),
        (1.615, 1.08, 0.012, 0.006),
        (1.560, 1.15, 0.018, 0.014),
        (1.505, 1.22, 0.016, 0.022),
        (1.460, 1.16, 0.010, 0.016),
    ]):
        ring = []
        for s in range(21):
            ang = math.radians(-118 + s * (236.0 / 20.0))
            wave = 0.007 * math.sin(s * 1.9 + k * 1.5)
            x = math.sin(ang) * (0.084 * rad_s + flare + wave)
            y = 0.010 + math.cos(ang) * (0.096 * rad_s + y_push + wave)
            ring.append(Vector((x, y, z)))
        h_cloak_rings.append(ring)
    add_loft(bm, h_cloak_rings, mat_idx=0, cap_start=False, cap_end=False, closed_ring=False)

    # Flowing layered S-curved outer hair waves flaring around ears, temples & nape!
    for i in range(18):
        ang = math.radians(-116 + i * (232.0 / 17.0))
        sa, ca = math.sin(ang), math.cos(ang)
        curl = (1 if i % 2 == 0 else -1) * 0.018
        length = 0.215 if abs(ang) < 1.35 else 0.185
        p0 = Vector((sa * 0.086, 0.010 + ca * 0.098, 1.662))
        p1 = Vector((sa * 0.100 + curl * 0.4, 0.018 + ca * 0.110, 1.662 - length * 0.35))
        p2 = Vector((sa * 0.114 - curl * 0.7, 0.024 + ca * 0.120, 1.662 - length * 0.72))
        p3 = Vector((sa * 0.128 + curl * 0.9, 0.016 + ca * 0.115, 1.662 - length))
        make_tube(bm, [p0, p1, p2, p3], [(0.018, 0.011), (0.021, 0.013), (0.016, 0.010), (0.005, 0.004)], segs=8, mat_idx=0)

    # C) Folded Crimson Cloth Head-Bandana wrapped snugly across forehead right under Tricorn Hat!
    uv_layer = bm.loops.layers.uv.verify()
    band_rings = []
    for k, (z_base, r_mul) in enumerate([(1.664, 1.00), (1.676, 1.035), (1.690, 1.02), (1.704, 1.03), (1.714, 0.99)]):
        ring = []
        for s in range(28):
            th = math.tau * s / 28
            ct, st = math.cos(th), math.sin(th)
            # Slight downward angle across brow & back of head matching reference close-up!
            z = z_base - 0.012 * max(0.0, st) + 0.004 * math.sin(th * 3.0 + k)
            rx = 0.087 * r_mul
            ry = (0.102 if st < 0 else 0.105) * r_mul
            ring.append(Vector((ct * rx, 0.004 + st * ry, z)))
        band_rings.append(ring)
    add_loft(bm, band_rings, mat_idx=1, cap_start=False, cap_end=False, uv_layer=uv_layer, u_tile=2.0, v_tile=0.5)
    # Bandana knot tucked neatly at back-left (+X, +Y) under hat brim
    add_sphere(bm, (0.055, 0.098, 1.652), (0.020, 0.018, 0.018), u_segs=10, v_segs=6, mat_idx=1)

    return finalize_mesh("SM_PirateCaptain_HairBandana", bm, mats, col, subsurf_levels=1)


# ---------------------------------------------------------------------------
# 3. WEATHERED NAVY LEATHER TRICORN HAT + ANTIQUE GOLD CORD + CRIMSON PLUME
# ---------------------------------------------------------------------------
def build_tricorn_hat(col):
    mats = ["M_TricornLeather", "M_AntiqueGoldTrim", "M_CrimsonPlume"]
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    # Rakish slight tilt (-4 deg back, +2 deg roll)
    tilt = Matrix.Translation((0.0, 0.004, 1.700)) @ rot_mat((-4.5, 2.0, 0.0)).to_4x4() @ Matrix.Translation((0.0, -0.004, -1.700))

    # Crown
    c_rings = []
    for z, rx, ry in [(1.690, 0.095, 0.108), (1.725, 0.097, 0.111), (1.762, 0.091, 0.104), (1.780, 0.068, 0.078)]:
        c_rings.append([tilt @ Vector((math.cos(math.tau * s / 28) * rx, 0.005 + math.sin(math.tau * s / 28) * ry, z)) for s in range(28)])
    add_loft(bm, c_rings, mat_idx=0, cap_start=True, cap_end=True, uv_layer=uv_layer, u_tile=2.0, v_tile=1.0)

    # Authentic Sculpted 3-Cornered Tricorn Brim matching Reference Front, Side, Back & HAT inset!
    # Classic gull-wing tricorn profile: sharp front center peak dipping smoothly down to two compact folded-up side horns,
    # with the 3 flat sides folded sharply UP tight against the crown (not a wide saucer umbrella!)
    n_brim = 60
    brim_levels = []
    outer_pts = []
    for frac in (0.0, 0.35, 0.72, 1.0):
        ring = []
        for s in range(n_brim):
            th = math.tau * s / n_brim
            # Three corners: Front (-pi/2), Back-Left (+pi/6), Back-Right (+5*pi/6)
            # Notice the reference Front view has a crisp M-shaped/gull-wing crest!
            # Front-center (-pi/2) pinches slightly forward-up; front-left & front-right brims fold UP against crown;
            # left & right outer corners flare cleanly outward (~0.23m total radius, NOT 0.30m saucer!)
            c3 = math.cos(3.0 * (th + math.pi / 2.0))   # +1 at 3 corners, -1 at 3 upturned sides
            upturn = 0.5 * (1.0 - c3)                    # 1 at upturned walls, 0 at pointed corners
            # Extra front brow arch matching close-up portrait!
            brow_arch = max(0.0, -math.sin(th)) ** 1.4
            reach = (0.142 * (1.0 - 0.44 * upturn) + 0.024 * abs(math.cos(th))) * frac
            lift = (0.105 * upturn + 0.036 * brow_arch * (1.0 - upturn)) * (frac ** 1.15)
            x = math.cos(th) * (0.092 + reach)
            y = 0.005 + math.sin(th) * (0.104 + reach * 0.94)
            z = 1.688 + lift
            p = tilt @ Vector((x, y, z))
            ring.append(p)
            if frac == 1.0:
                outer_pts.append(p)
        brim_levels.append(ring)

    thick_rings = [[p + Vector((0, 0, 0.005)) for p in r] for r in brim_levels] + \
                  [[p - Vector((0, 0, 0.005)) for p in r] for r in reversed(brim_levels)]
    add_loft(bm, thick_rings, mat_idx=0, cap_start=False, cap_end=False, uv_layer=uv_layer, u_tile=3.0, v_tile=1.0)

    # Antique Gold Corded Piping along entire 3-cornered Tricorn rim!
    g_rings = []
    for i in range(n_brim):
        p = outer_pts[i]
        t = (outer_pts[(i + 1) % n_brim] - outer_pts[(i - 1) % n_brim]).normalized()
        up = Vector((0, 0, 1))
        b = t.cross(up).normalized()
        n = b.cross(t).normalized()
        g_rings.append([p + (b * math.cos(math.tau * k / 8) + n * math.sin(math.tau * k / 8)) * 0.0075 for k in range(8)])
    g_rings.append(g_rings[0])
    add_loft(bm, g_rings, mat_idx=1, cap_start=False, cap_end=False)

    # Lush Sweeping Crimson Ostrich Plume Feathers curving proudly over right crown (-X, clearly visible in Front, Side & Back!)
    plume_feathers = [
        ([(-0.075, 0.005, 1.750), (-0.145, 0.035, 1.825), (-0.225, 0.085, 1.845), (-0.295, 0.135, 1.795)], [(0.009, 0.018), (0.015, 0.038), (0.013, 0.034), (0.004, 0.010)]),
        ([(-0.068, 0.022, 1.748), (-0.130, 0.068, 1.818), (-0.198, 0.130, 1.835), (-0.260, 0.188, 1.785)], [(0.008, 0.016), (0.013, 0.034), (0.011, 0.030), (0.004, 0.009)]),
        ([(-0.082, -0.012, 1.745), (-0.165, 0.012, 1.805), (-0.245, 0.055, 1.815), (-0.305, 0.095, 1.765)], [(0.008, 0.015), (0.012, 0.030), (0.010, 0.026), (0.004, 0.008)]),
        ([(-0.058, 0.032, 1.755), (-0.115, 0.082, 1.840), (-0.180, 0.142, 1.862), (-0.238, 0.198, 1.822)], [(0.007, 0.014), (0.012, 0.028), (0.010, 0.024), (0.003, 0.007)]),
    ]
    for pts, rads in plume_feathers:
        make_tube(bm, [tilt @ Vector(p) for p in pts], rads, segs=10, mat_idx=2, uv_layer=uv_layer)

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

    # A) Unbuttoned Cream Linen Pirate Shirt (Open deep V-neck revealing chest skin at Z=1.24..1.44m!)
    shirt_levels = [
        (0.89, 0.136, 0.102, 0.00),
        (0.98, 0.138, 0.104, 0.00),
        (1.10, 0.148, 0.112, 0.00),
        (1.22, 0.164, 0.120, 0.02),
        (1.33, 0.174, 0.122, 0.16),  # Open V-neck starts widening
        (1.42, 0.120, 0.102, 0.34),  # Wide open collar around neck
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

    # Open Folded Linen Shirt Collar Flaps along V-neck opening!
    for sx in (-1, 1):
        c_pts = [
            (sx * 0.008, -0.124, 1.225),
            (sx * 0.044, -0.126, 1.320),
            (sx * 0.068, -0.102, 1.405),
            (sx * 0.074, -0.048, 1.448),
        ]
        make_tube(bm, c_pts, [(0.018, 0.007), (0.026, 0.008), (0.028, 0.008), (0.020, 0.007)], segs=8, mat_idx=3)

    # B) Long Flared Midnight-Navy Captain's Greatcoat (Z=0.34m mid-calf hem to Z=1.51m high stand-up collar!)
    # Includes authentic Back Center Split Vent below waist (Z=0.34..0.82m) matching Back View!
    coat_levels = [
        # (z, rx, ry, flare_back, open_gap_rad)
        (0.34, 0.285, 0.220, 0.072, 0.34 * math.pi),  # Sweeping mid-calf hem!
        (0.46, 0.264, 0.202, 0.056, 0.33 * math.pi),
        (0.58, 0.242, 0.184, 0.042, 0.31 * math.pi),
        (0.70, 0.218, 0.165, 0.028, 0.29 * math.pi),
        (0.82, 0.194, 0.146, 0.015, 0.27 * math.pi),
        (0.94, 0.170, 0.128, 0.006, 0.25 * math.pi),  # Fitted waist under crimson sash
        (1.06, 0.168, 0.126, 0.000, 0.23 * math.pi),
        (1.18, 0.184, 0.134, 0.000, 0.22 * math.pi),
        (1.30, 0.204, 0.138, 0.000, 0.23 * math.pi),  # Muscular broad chest
        (1.40, 0.214, 0.130, 0.000, 0.25 * math.pi),  # Broad shoulders
        (1.45, 0.106, 0.098, 0.000, 0.28 * math.pi),  # Collar base
        (1.51, 0.118, 0.110, 0.010, 0.32 * math.pi),  # High flared admiral stand-up collar!
    ]
    n_arc = 26
    thick = 0.012
    outer_c, inner_c = [], []
    for z, rx, ry, fb, gap in coat_levels:
        th0 = -0.5 * math.pi + gap
        th1 =  1.5 * math.pi - gap
        orng, irng = [], []
        for s in range(n_arc):
            u = s / (n_arc - 1)
            th = th0 + (th1 - th0) * u
            ct, st = math.cos(th), math.sin(th)
            # Natural heavy wool cloth drape waves along lower coat skirt!
            drape = 0.012 * math.sin(th * 6.0) * max(0.0, (0.90 - z) / 0.56)
            back_push = fb * max(0.0, st)
            # Crisp center-back vent pleat crease below Z=0.84m!
            vent_crease = -0.018 * (max(0.0, st) ** 14) if z < 0.84 else 0.0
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

    # Collar Top Gold Trim Piping
    make_tube(bm, outer_c[-1], [0.0055] * n_arc, segs=6, mat_idx=2, cap_start=True, cap_end=True)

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

    # E) Relaxed Natural 20-deg A-Pose Greatcoat Sleeves + Sculpted Deltoid Shoulder Caps + Gold-Filigree Cuffs!
    for sx in (-1, 1):
        # Smooth anatomical rounded shoulder deltoid cap bridging coat torso -> sleeve!
        add_sphere(bm, (sx * 0.185, 0.000, 1.392), (0.072, 0.078, 0.062), u_segs=14, v_segs=10, mat_idx=0)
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

        # Wide Flared Turned-Back Gauntlet Cuff (UV mapped to ornate gold baroque filigree M_CoatGoldFiligree!)
        c0 = el.lerp(wr, 0.56)
        c1 = el.lerp(wr, 0.76)
        c2 = el.lerp(wr, 0.94)
        # Note: make_tube maps V=0..1 along cuff height & U=0..2 around wrist -> perfect orientation for T_CoatFiligree!
        make_tube(bm, [c0, c1, c2], [0.078, 0.072, 0.068], segs=18, mat_idx=1, cap_start=True, cap_end=True,
                  uv_layer=uv_layer, u_tile=2.0, v_tile=1.0)
        # Antique gold border trim rings on gauntlet cuff top & bottom
        dir_fa = (wr - el).normalized()
        make_tube(bm, [c0 - dir_fa * 0.006, c0 + dir_fa * 0.006], [0.080, 0.080], segs=18, mat_idx=2)
        make_tube(bm, [c2 - dir_fa * 0.006, c2 + dir_fa * 0.006], [0.070, 0.070], segs=18, mat_idx=2)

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

    # A) Multi-Folded Wrapped Crimson Waist Sash (Z=0.89..1.06m matching Front/Side/Back!)
    sash_rings = []
    for k, (z, rx, ry) in enumerate([
        (0.895, 0.178, 0.138),
        (0.925, 0.190, 0.148),
        (0.955, 0.184, 0.144),
        (0.988, 0.192, 0.150),
        (1.022, 0.186, 0.144),
        (1.052, 0.175, 0.134),
    ]):
        ring = []
        for s in range(28):
            th = math.tau * s / 28
            fold = 0.0055 * math.sin(th * 4.0 + k * 1.4)
            # Slight diagonal wrap tilt down toward left hip (+X)
            z_tilt = z - 0.018 * math.cos(th)
            ring.append(Vector((math.cos(th) * (rx + fold), math.sin(th) * (ry + fold), z_tilt)))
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

    # B) Wide Distressed Dark-Brown Leather Waist Belt + Heavy Antique Brass Buckle (Matches BELT inset!)
    belt_rings = [
        [Vector((math.cos(math.tau * s / 28) * 0.194, math.sin(math.tau * s / 28) * 0.153, z)) for s in range(28)]
        for z in (0.955, 0.985, 1.015)
    ]
    add_loft(bm, belt_rings, mat_idx=1, cap_start=True, cap_end=True, uv_layer=uv_layer, u_tile=4.0, v_tile=0.4)
    # Chunky rectangular antique brass waist buckle + prong + leather keeper
    by, bz = -0.157, 0.985
    add_rounded_box(bm, (0.0, by, bz + 0.034), (0.088, 0.015, 0.013), bevel_w=0.003, mat_idx=3)
    add_rounded_box(bm, (0.0, by, bz - 0.034), (0.088, 0.015, 0.013), bevel_w=0.003, mat_idx=3)
    add_rounded_box(bm, (-0.039, by, bz), (0.013, 0.015, 0.078), bevel_w=0.003, mat_idx=3)
    add_rounded_box(bm, ( 0.039, by, bz), (0.013, 0.015, 0.078), bevel_w=0.003, mat_idx=3)
    add_rounded_box(bm, (0.0, by - 0.004, bz), (0.008, 0.012, 0.068), bevel_w=0.002, mat_idx=3)
    add_rounded_box(bm, (-0.062, by + 0.004, bz), (0.020, 0.018, 0.066), bevel_w=0.003, mat_idx=1)

    # C) Diagonal Cross-Chest Leather Baldric (Right Shoulder -X Z=1.42 -> Left Hip +X Z=0.92!) + Mid-Chest Brass Buckle!
    n_bal = 36
    bal_rings = []
    for i in range(n_bal + 1):
        th = math.tau * i / n_bal
        u, v = math.cos(th), math.sin(th)
        cx = -0.198 * u
        cy = -0.152 * v
        cz = 1.182 + 0.242 * u
        out = Vector((cx / 0.20, cy / 0.15, 0.0)).normalized()
        tan = Vector((0.198 * v, -0.152 * u, -0.242 * v)).normalized()
        side = out.cross(tan).normalized()
        p = Vector((cx, cy, cz))
        bal_rings.append([p - out * 0.005 - side * 0.028, p + out * 0.006 - side * 0.028,
                          p + out * 0.006 + side * 0.028, p - out * 0.005 + side * 0.028])
    add_loft(bm, bal_rings, mat_idx=1, cap_start=False, cap_end=False, uv_layer=uv_layer, u_tile=1.0, v_tile=5.0)
    # Hollow Antique Brass Baldric Chest Buckle (matching Front view!)
    bpos = Vector((-0.012, -0.157, 1.202))
    bm_rot = rot_mat((0, -40, 0))
    for off, sz in [((0, 0, 0.026), (0.068, 0.014, 0.011)), ((0, 0, -0.026), (0.068, 0.014, 0.011)),
                    ((-0.029, 0, 0), (0.011, 0.014, 0.060)), ((0.029, 0, 0), (0.011, 0.014, 0.060)),
                    ((0, -0.003, 0), (0.007, 0.010, 0.052))]:
        add_rounded_box(bm, bpos + bm_rot @ Vector(off), sz, rot_deg=(0, -40, 0), bevel_w=0.002, mat_idx=3)

    # Secondary lower diagonal hip sword-hanger strap (seen in Back view crossing right-hip down to left scabbard!)
    hip_strap = [
        Vector((-0.185, 0.06, 0.96)), Vector((-0.08, 0.152, 0.93)),
        Vector((0.06, 0.155, 0.89)), Vector((0.185, 0.095, 0.86)), Vector((0.220, 0.015, 0.87))
    ]
    make_tube(bm, hip_strap, [(0.006, 0.018)] * len(hip_strap), segs=8, mat_idx=1)

    # D) Distressed Brown Leather Pirate Boots (Matches BOOT inset: wide folded notched cuff, creased shaft, buckled ankle strap, stacked heel!)
    for sx in (-1, 1):
        bx = sx * 0.118
        # Wrinkled leather boot shaft from ankle Z=0.095 to knee Z=0.47
        sh_pts = [(bx, 0.005, 0.095), (bx, 0.004, 0.145), (bx, 0.001, 0.205),
                  (bx, -0.002, 0.275), (bx, -0.007, 0.355), (bx, -0.013, 0.455)]
        sh_rad = [(0.054, 0.060), (0.051, 0.057), (0.057, 0.061), (0.055, 0.059), (0.063, 0.067), (0.069, 0.072)]
        make_tube(bm, sh_pts, sh_rad, segs=16, mat_idx=2, uv_layer=uv_layer, u_tile=1.5, v_tile=2.0)

        # Wide Folded-Over Slouch Boot Cuff with subtle front/outer notch (Z=0.36..0.50m!)
        cuff_rings = []
        for frac, z, rx, ry in [(0.0, 0.368, 0.090, 0.092), (0.35, 0.415, 0.088, 0.090),
                                (0.75, 0.468, 0.086, 0.088), (1.0, 0.504, 0.082, 0.084)]:
            ring = []
            for s in range(20):
                th = math.tau * s / 20
                # Slight organic cuff notch at bottom outer-front!
                notch = 0.022 * (1.0 - frac) * max(0.0, math.cos(th - (0.35 if sx > 0 else math.pi - 0.35))) ** 6
                wrinkle = 1.0 + 0.03 * math.sin(th * 5.0 + frac * 3.0)
                ring.append(Vector((bx + math.cos(th) * rx * wrinkle, -0.010 + math.sin(th) * ry * wrinkle, z + notch)))
            cuff_rings.append(ring)
        # Double-walled cuff lip thickness
        thick_cuff = cuff_rings + [[Vector((bx + (p.x - bx) * 0.84, -0.010 + (p.y + 0.010) * 0.84, p.z)) for p in r] for r in reversed(cuff_rings)]
        add_loft(bm, thick_cuff, mat_idx=1, cap_start=False, cap_end=False, uv_layer=uv_layer, u_tile=2.0, v_tile=0.8)

        # Sculpted Boot Foot, Stacked Heel & Rounded Worn Toe flush on Z = 0.000m!
        foot_slices = [
            ( 0.062, 0.000, 0.092, 0.044),  # Back of heel (grounded Z=0)
            ( 0.012, 0.000, 0.104, 0.052),  # Front of stacked heel
            (-0.036, 0.015, 0.092, 0.049),  # Raised arch waist under sole!
            (-0.098, 0.000, 0.074, 0.055),  # Ball of forefoot (grounded Z=0)
            (-0.172, 0.000, 0.058, 0.051),  # Toe box
            (-0.218, 0.006, 0.042, 0.034),  # Rounded toe tip
        ]
        f_rings = []
        for y, zb, zt, hw in foot_slices:
            zc, hz = 0.5 * (zb + zt), 0.5 * (zt - zb)
            ring = []
            for s in range(14):
                th = math.tau * s / 14
                px = bx + math.cos(th) * hw
                pz = max(zb, zc + math.sin(th) * hz)
                ring.append(Vector((px, y, pz)))
            f_rings.append(ring)
        add_loft(bm, f_rings, mat_idx=2, cap_start=True, cap_end=True, uv_layer=uv_layer)

        # Snug Buckled Leather Ankle Harness Strap (Matching BOOT inset — zero gap around ankle!)
        add_torus(bm, (bx, -0.010, 0.095), 0.049, 0.008, rot_deg=(22, 0, 0), maj_segs=16, min_segs=6, mat_idx=1)
        # Outer ankle brass buckle frame
        add_rounded_box(bm, (bx + sx * 0.049, -0.016, 0.098), (0.009, 0.026, 0.026), rot_deg=(18, 0, 0), bevel_w=0.002, mat_idx=3)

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
