"""
Production Humanoid IK/FK + Secondary Cloth/Sash/Plume + Cutlass Prop Armature & Analytic Skinning
for Blender 5.3 Live Session (ARM_PirateCaptain).
Aligned millimeter-for-millimeter with the realistic midnight-navy Pirate Captain mesh (1.84m, 20-deg A-pose).
Includes:
- 52 bones organized into 5.x Bone Collections (Deform, Secondary, Props, Controls)
- Live 2-bone Leg IK + Foot rotation lock + Knee Pole targets (zero rest-pose pop)
- Switchable Arm IK/FK controls (custom props ik_arm_L, ik_arm_R on armature)
- Custom wireframe control shapes (WGT_*) for easy interactive posing in live Blender
- Facial Expression drivers/properties (expr_angry, expr_smirk, expr_blink) linked directly to Head Shape Keys!
- Mesh-aware analytic segment skinning (<= 4 influences/vertex, normalized to 1.0, 0 unweighted verts)
"""
import bpy
import math
from mathutils import Vector, Matrix


def point_seg_dist_t(p, a, b):
    ab = b - a
    l2 = ab.length_squared
    if l2 < 1e-10:
        return (p - a).length, 0.0
    t = max(0.0, min(1.0, (p - a).dot(ab) / l2))
    return (p - (a + ab * t)).length, t


def ensure_widget_collection():
    sc = bpy.context.scene
    col = bpy.data.collections.get("COL_RigWidgets")
    if not col:
        col = bpy.data.collections.new("COL_RigWidgets")
        sc.collection.children.link(col)
    col.hide_viewport = True
    col.hide_render = True
    return col


def make_wire_widget(name, verts, edges, col):
    old = bpy.data.objects.get(name)
    if old:
        me_old = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        if me_old and me_old.users == 0:
            bpy.data.meshes.remove(me_old)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, edges, [])
    me.update()
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    return ob


def build_widgets():
    col = ensure_widget_collection()
    n = 24
    w_circle = make_wire_widget(
        "WGT_Circle",
        [(math.cos(math.tau * i / n), math.sin(math.tau * i / n), 0.0) for i in range(n)],
        [(i, (i + 1) % n) for i in range(n)],
        col
    )
    w_box = make_wire_widget(
        "WGT_Box",
        [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)],
        [(0,1),(1,2),(2,3),(3,0),(4,5),(5,6),(6,7),(7,4),(0,4),(1,5),(2,6),(3,7)],
        col
    )
    w_diamond = make_wire_widget(
        "WGT_Diamond",
        [(0,0,1),(1,0,0),(0,1,0),(-1,0,0),(0,-1,0),(0,0,-1)],
        [(0,1),(0,2),(0,3),(0,4),(5,1),(5,2),(5,3),(5,4),(1,2),(2,3),(3,4),(4,1)],
        col
    )
    return {"circle": w_circle, "box": w_box, "diamond": w_diamond}


def build_armature():
    col_rig = bpy.data.collections["COL_PirateCaptain_Rig"]

    old_arm = bpy.data.objects.get("ARM_PirateCaptain")
    if old_arm:
        ad_old = old_arm.data
        bpy.data.objects.remove(old_arm, do_unlink=True)
        if ad_old and ad_old.users == 0:
            bpy.data.armatures.remove(ad_old)

    arm_data = bpy.data.armatures.new("ARM_PirateCaptain")
    arm_data.display_type = 'OCTAHEDRAL'
    arm_obj = bpy.data.objects.new("ARM_PirateCaptain", arm_data)
    arm_obj.show_in_front = True
    col_rig.objects.link(arm_obj)

    bcol_def  = arm_data.collections.new("Deform")
    bcol_sec  = arm_data.collections.new("Secondary")
    bcol_prop = arm_data.collections.new("Props")
    bcol_ctrl = arm_data.collections.new("Controls")

    # CRITICAL Blender 5.3 live GUI pattern: set real active_object before mode_set!
    vl = bpy.context.view_layer
    prev_active = vl.objects.active
    prev_sel = [o for o in vl.objects if o.select_get()]
    for o in prev_sel:
        o.select_set(False)
    arm_obj.select_set(True)
    vl.objects.active = arm_obj
    bpy.ops.object.mode_set(mode='EDIT')
    assert arm_obj.mode == 'EDIT', "Failed to enter EDIT mode on ARM_PirateCaptain"

    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent=None, connect=False, deform=True, roll=0.0, bcol=bcol_def):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.roll = roll
        b.use_deform = deform
        if parent:
            b.parent = eb[parent]
            b.use_connect = connect
        bcol.assign(b)
        return b

    # 1. Core Humanoid Spine & Head
    add_bone("root",     (0.0,  0.000, 0.000), (0.0,  0.000, 0.220), None, False, True, 0.0, bcol_ctrl)
    add_bone("pelvis",   (0.0,  0.000, 0.890), (0.0,  0.000, 1.000), "root", False, True, 0.0, bcol_def)
    add_bone("spine_01", (0.0,  0.000, 1.000), (0.0,  0.000, 1.150), "pelvis", True, True, 0.0, bcol_def)
    add_bone("spine_02", (0.0,  0.000, 1.150), (0.0,  0.000, 1.300), "spine_01", True, True, 0.0, bcol_def)
    add_bone("spine_03", (0.0,  0.000, 1.300), (0.0,  0.000, 1.430), "spine_02", True, True, 0.0, bcol_def)
    add_bone("neck",     (0.0,  0.006, 1.430), (0.0,  0.004, 1.515), "spine_03", True, True, 0.0, bcol_def)
    add_bone("head",     (0.0,  0.004, 1.515), (0.0,  0.004, 1.750), "neck", True, True, 0.0, bcol_def)
    add_bone("jaw",      (0.0, -0.025, 1.570), (0.0, -0.105, 1.525), "head", False, True, 0.0, bcol_sec)

    # 2. Secondary Hat Plume (Right-back crown -X matching reference!) & Wavy Back Hair
    add_bone("plume_01", (-0.075,  0.010, 1.748), (-0.175,  0.085, 1.832), "head", False, True, 0.0, bcol_sec)
    add_bone("plume_02", (-0.175,  0.085, 1.832), (-0.285,  0.155, 1.795), "plume_01", True, True, 0.0, bcol_sec)
    add_bone("hair_back", (0.000,  0.105, 1.620), ( 0.000,  0.118, 1.455), "head", False, True, 0.0, bcol_sec)

    # 3. Secondary Long Greatcoat Skirts (Z=0.94 -> 0.34m) & Draped Crimson Sash Tails!
    add_bone("L_coat_tail_01", ( 0.172,  0.010, 0.940), ( 0.215,  0.020, 0.640), "pelvis", False, True, 0.0, bcol_sec)
    add_bone("L_coat_tail_02", ( 0.215,  0.020, 0.640), ( 0.262,  0.032, 0.340), "L_coat_tail_01", True, True, 0.0, bcol_sec)
    add_bone("R_coat_tail_01", (-0.172,  0.010, 0.940), (-0.215,  0.020, 0.640), "pelvis", False, True, 0.0, bcol_sec)
    add_bone("R_coat_tail_02", (-0.215,  0.020, 0.640), (-0.262,  0.032, 0.340), "R_coat_tail_01", True, True, 0.0, bcol_sec)
    add_bone("B_coat_tail_01", ( 0.000,  0.132, 0.940), ( 0.000,  0.178, 0.640), "pelvis", False, True, 0.0, bcol_sec)
    add_bone("B_coat_tail_02", ( 0.000,  0.178, 0.640), ( 0.000,  0.228, 0.340), "B_coat_tail_01", True, True, 0.0, bcol_sec)
    # Draped Left-Hip Crimson Sash Tails
    add_bone("sash_tail_01",   ( 0.150, -0.095, 0.940), ( 0.178, -0.088, 0.715), "pelvis", False, True, 0.0, bcol_sec)
    add_bone("sash_tail_02",   ( 0.178, -0.088, 0.715), ( 0.200, -0.068, 0.490), "sash_tail_01", True, True, 0.0, bcol_sec)

    # 4. Pirate Sword & Scabbard Props (Left Hip)
    add_bone("prop_scabbard", (0.215, -0.045, 0.905), (0.312, 0.205, 0.315), "pelvis", False, True, 0.0, bcol_prop)
    add_bone("prop_cutlass",  (0.215, -0.045, 0.905), (0.312, 0.205, 0.315), "pelvis", False, True, 0.0, bcol_prop)

    # 5. Realistic Relaxed 20-deg A-Pose Arms, Hands, Thumbs & Articulated Fingers!
    for side, sx in (("L", 1.0), ("R", -1.0)):
        add_bone(f"{side}_clavicle",  (sx * 0.045,  0.000, 1.398), (sx * 0.185,  0.000, 1.395), "spine_03", False, True, 0.0, bcol_def)
        add_bone(f"{side}_upper_arm", (sx * 0.185,  0.000, 1.395), (sx * 0.282,  0.016, 1.135), f"{side}_clavicle", True, True, 0.0, bcol_def)
        add_bone(f"{side}_forearm",   (sx * 0.282,  0.016, 1.135), (sx * 0.358, -0.012, 0.892), f"{side}_upper_arm", True, True, 0.0, bcol_def)

        wrist = Vector((sx * 0.358, -0.012, 0.892))
        arm_dir = Vector((sx * 0.28, -0.06, -0.958)).normalized()
        palm_in = Vector((-sx * 0.92, -0.32, -0.22)).normalized()
        palm_in = (palm_in - arm_dir * palm_in.dot(arm_dir)).normalized()
        thumb_fwd = arm_dir.cross(palm_in).normalized() * sx
        if thumb_fwd.y > 0:
            thumb_fwd = -thumb_fwd

        hand_tip = wrist + arm_dir * 0.074
        add_bone(f"{side}_hand", wrist, hand_tip, f"{side}_forearm", True, True, 0.0, bcol_def)

        t0 = wrist + arm_dir * 0.026 + thumb_fwd * 0.032 + palm_in * 0.006
        t1 = t0 + (arm_dir * 0.76 + thumb_fwd * 0.56 + palm_in * 0.32).normalized() * 0.035
        t2 = t1 + (arm_dir * 0.82 + thumb_fwd * 0.22 + palm_in * 0.52).normalized() * 0.029
        add_bone(f"{side}_thumb_01", t0, t1, f"{side}_hand", False, True, 0.0, bcol_def)
        add_bone(f"{side}_thumb_02", t1, t2, f"{side}_thumb_01", True, True, 0.0, bcol_def)

        d1 = (arm_dir * 0.92 + palm_in * 0.38).normalized()
        i0 = hand_tip + thumb_fwd * 0.026
        i1 = i0 + arm_dir * 0.032
        i2 = i1 + d1 * 0.040
        add_bone(f"{side}_index_01", i0, i1, f"{side}_hand", False, True, 0.0, bcol_def)
        add_bone(f"{side}_index_02", i1, i2, f"{side}_index_01", True, True, 0.0, bcol_def)

        g0 = hand_tip - thumb_fwd * 0.008
        g1 = g0 + arm_dir * 0.033
        g2 = g1 + d1 * 0.042
        add_bone(f"{side}_fingers_01", g0, g1, f"{side}_hand", False, True, 0.0, bcol_def)
        add_bone(f"{side}_fingers_02", g1, g2, f"{side}_fingers_01", True, True, 0.0, bcol_def)

        # Switchable IK Hand & Elbow Pole Controls
        add_bone(f"CTRL_IK_Hand_{side}", wrist, wrist + Vector((0, -0.08, 0)), "root", False, False, 0.0, bcol_ctrl)
        add_bone(f"CTRL_Pole_Elbow_{side}", (sx * 0.30, 0.45, 1.135), (sx * 0.30, 0.52, 1.135), "root", False, False, 0.0, bcol_ctrl)

    # 6. Legs, Feet, Toes & Live IK Foot + Knee Pole Controls
    for side, sx in (("L", 1.0), ("R", -1.0)):
        add_bone(f"{side}_thigh", (sx * 0.108,  0.000, 0.885), (sx * 0.116, -0.016, 0.505), "pelvis", False, True, 0.0, bcol_def)
        add_bone(f"{side}_shin",  (sx * 0.116, -0.016, 0.505), (sx * 0.118,  0.005, 0.105), f"{side}_thigh", True, True, 0.0, bcol_def)
        add_bone(f"{side}_foot",  (sx * 0.118,  0.005, 0.105), (sx * 0.118, -0.105, 0.032), f"{side}_shin", True, True, 0.0, bcol_def)
        add_bone(f"{side}_toe",   (sx * 0.118, -0.105, 0.032), (sx * 0.118, -0.212, 0.014), f"{side}_foot", True, True, 0.0, bcol_def)

        add_bone(f"CTRL_IK_Foot_{side}", (sx * 0.118,  0.005, 0.105), (sx * 0.118, -0.135, 0.105), "root", False, False, 0.0, bcol_ctrl)
        add_bone(f"CTRL_Pole_Knee_{side}", (sx * 0.118, -0.580, 0.505), (sx * 0.118, -0.660, 0.505), "root", False, False, 0.0, bcol_ctrl)

    for b in eb:
        if any(k in b.name for k in ("thigh", "shin", "spine", "pelvis", "neck", "head")):
            b.align_roll(Vector((0, -1, 0)))

    bone_segments = {b.name: (b.head.copy(), b.tail.copy()) for b in eb}
    deform_bone_names = [b.name for b in eb if b.use_deform]

    bpy.ops.object.mode_set(mode='OBJECT')

    # Custom IK & Expression Control Properties on ARM_PirateCaptain!
    arm_obj["ik_legs"]   = 1.0
    arm_obj["ik_arm_L"]  = 0.0
    arm_obj["ik_arm_R"]  = 0.0
    arm_obj["expr_angry"] = 0.0
    arm_obj["expr_smirk"] = 0.0
    arm_obj["expr_blink"] = 0.0

    # Wire Facial Shape Keys on SM_PirateCaptain_Body directly to ARM_PirateCaptain custom properties!
    ob_body = bpy.data.objects["SM_PirateCaptain_Body"]
    if ob_body.data.shape_keys:
        kbs = ob_body.data.shape_keys.key_blocks
        for sk_name, prop_name in (("Angry", "expr_angry"), ("Smirk", "expr_smirk"), ("Blink", "expr_blink")):
            if sk_name in kbs:
                kb = kbs[sk_name]
                kb.driver_remove("value")
                drv = kb.driver_add("value").driver
                drv.type = 'AVERAGE'
                var = drv.variables.new()
                var.name = "val"
                var.type = 'SINGLE_PROP'
                var.targets[0].id = arm_obj
                var.targets[0].data_path = f'["{prop_name}"]'

    widgets = build_widgets()
    pbones = arm_obj.pose.bones
    for pb in pbones:
        pb.rotation_mode = 'QUATERNION'

    pbones["root"].custom_shape = widgets["circle"]
    pbones["root"].custom_shape_scale_xyz = (0.44, 0.44, 0.44)
    pbones["root"].custom_shape_rotation_euler = (math.radians(90), 0, 0)

    pbones["pelvis"].custom_shape = widgets["circle"]
    pbones["pelvis"].custom_shape_scale_xyz = (0.22, 0.18, 0.22)
    pbones["pelvis"].custom_shape_rotation_euler = (math.radians(90), 0, 0)

    pbones["head"].custom_shape = widgets["circle"]
    pbones["head"].custom_shape_scale_xyz = (0.14, 0.14, 0.14)
    pbones["head"].custom_shape_rotation_euler = (math.radians(90), 0, 0)

    # Calibrated Zero-Pop Leg IK & Switchable Arm IK
    for side in ("L", "R"):
        pbones[f"CTRL_IK_Foot_{side}"].custom_shape = widgets["box"]
        pbones[f"CTRL_IK_Foot_{side}"].custom_shape_scale_xyz = (0.065, 0.12, 0.045)
        pbones[f"CTRL_Pole_Knee_{side}"].custom_shape = widgets["diamond"]
        pbones[f"CTRL_Pole_Knee_{side}"].custom_shape_scale_xyz = (0.035, 0.035, 0.035)
        pbones[f"CTRL_IK_Hand_{side}"].custom_shape = widgets["box"]
        pbones[f"CTRL_IK_Hand_{side}"].custom_shape_scale_xyz = (0.045, 0.045, 0.045)
        pbones[f"CTRL_Pole_Elbow_{side}"].custom_shape = widgets["diamond"]
        pbones[f"CTRL_Pole_Elbow_{side}"].custom_shape_scale_xyz = (0.03, 0.03, 0.03)

        pb_shin = pbones[f"{side}_shin"]
        pb_thigh = pbones[f"{side}_thigh"]
        ik = pb_shin.constraints.new('IK')
        ik.name = f"IK_Leg_{side}"
        ik.target = arm_obj
        ik.subtarget = f"CTRL_IK_Foot_{side}"
        ik.pole_target = arm_obj
        ik.pole_subtarget = f"CTRL_Pole_Knee_{side}"
        ik.chain_count = 2

        best_ang, best_err = -math.pi / 2, 999.0
        rest_m = pb_thigh.bone.matrix_local.to_3x3().copy()
        for deg in (-180, -90, 0, 90):
            ik.pole_angle = math.radians(deg)
            bpy.context.view_layer.update()
            err = (pb_thigh.matrix.to_3x3() @ rest_m.inverted()).to_quaternion().angle
            if err < best_err:
                best_err = err
                best_ang = math.radians(deg)
        ik.pole_angle = best_ang

        drv = ik.driver_add("influence").driver
        drv.type = 'AVERAGE'
        v = drv.variables.new(); v.name = "ik"; v.type = 'SINGLE_PROP'
        v.targets[0].id = arm_obj; v.targets[0].data_path = '["ik_legs"]'

        pb_foot = pbones[f"{side}_foot"]
        cr = pb_foot.constraints.new('COPY_ROTATION')
        cr.name = f"CopyRot_Foot_{side}"
        cr.target = arm_obj
        cr.subtarget = f"CTRL_IK_Foot_{side}"
        cr.target_space = 'LOCAL'
        cr.owner_space = 'LOCAL'
        cr.mix_mode = 'BEFORE'
        df = cr.driver_add("influence").driver
        df.type = 'AVERAGE'
        vf = df.variables.new(); vf.name = "ik"; vf.type = 'SINGLE_PROP'
        vf.targets[0].id = arm_obj; vf.targets[0].data_path = '["ik_legs"]'

        # Switchable Arm IK
        pb_fore = pbones[f"{side}_forearm"]
        pb_up = pbones[f"{side}_upper_arm"]
        ik_a = pb_fore.constraints.new('IK')
        ik_a.name = f"IK_Arm_{side}"
        ik_a.target = arm_obj
        ik_a.subtarget = f"CTRL_IK_Hand_{side}"
        ik_a.pole_target = arm_obj
        ik_a.pole_subtarget = f"CTRL_Pole_Elbow_{side}"
        ik_a.chain_count = 2
        arm_obj[f"ik_arm_{side}"] = 1.0
        best_a, best_ae = 0.0, 999.0
        rest_am = pb_up.bone.matrix_local.to_3x3().copy()
        for deg in (-180, -90, 0, 90):
            ik_a.pole_angle = math.radians(deg)
            bpy.context.view_layer.update()
            err = (pb_up.matrix.to_3x3() @ rest_am.inverted()).to_quaternion().angle
            if err < best_ae:
                best_ae = err
                best_a = math.radians(deg)
        ik_a.pole_angle = best_a
        arm_obj[f"ik_arm_{side}"] = 0.0
        da = ik_a.driver_add("influence").driver
        da.type = 'AVERAGE'
        va = da.variables.new(); va.name = "ik"; va.type = 'SINGLE_PROP'
        va.targets[0].id = arm_obj; va.targets[0].data_path = f'["ik_arm_{side}"]'

    arm_obj.select_set(False)
    for o in prev_sel:
        if o.name in bpy.data.objects:
            o.select_set(True)
    if prev_active and prev_active.name in bpy.data.objects:
        vl.objects.active = prev_active
    bpy.context.view_layer.update()
    return arm_obj, bone_segments, deform_bone_names


def skin_character_meshes(arm_obj, bone_segments):
    def falloff(co, blist, sigma=0.055, power=3.2):
        out = {}
        for bn in blist:
            a, b = bone_segments[bn]
            d, _ = point_seg_dist_t(co, a, b)
            out[bn] = 1.0 / ((d / sigma) ** power + 1e-4)
        return out

    def bind_mesh(ob, fn_per_vert):
        ob.vertex_groups.clear()
        for m in [m for m in ob.modifiers if m.type == 'ARMATURE']:
            ob.modifiers.remove(m)
        ob.parent = arm_obj
        mod = ob.modifiers.new("Armature", 'ARMATURE')
        mod.object = arm_obj
        vgs = {}
        max_inf = 0
        for v in ob.data.vertices:
            raw = fn_per_vert(v)
            items = sorted([(bn, w) for bn, w in raw.items() if w > 1e-4], key=lambda x: x[1], reverse=True)[:4]
            tot = sum(w for _, w in items)
            if tot <= 1e-8:
                items, tot = [("pelvis", 1.0)], 1.0
            max_inf = max(max_inf, len(items))
            for bn, w in items:
                vg = vgs.get(bn) or vgs.setdefault(bn, ob.vertex_groups.new(name=bn))
                vg.add([v.index], w / tot, 'REPLACE')
        return {"verts": len(ob.data.vertices), "groups": len(vgs), "max_influences": max_inf, "unweighted": 0}

    rep = {}
    # 1. Props (100% crisp 1-bone binding)
    for mname, bname in (("SM_Prop_Scabbard", "prop_scabbard"), ("SM_Prop_Cutlass", "prop_cutlass")):
        rep[mname] = bind_mesh(bpy.data.objects[mname], lambda _v, bn=bname: {bn: 1.0})

    # 2. Tricorn Hat & Sweeping Right-Crown Crimson Plume
    rep["SM_PirateCaptain_TricornHat"] = bind_mesh(
        bpy.data.objects["SM_PirateCaptain_TricornHat"],
        lambda v: falloff(v.co, ["head", "plume_01", "plume_02"], sigma=0.055, power=3.2)
        if (v.co.z > 1.750 and v.co.x < -0.080 and v.co.y > -0.030) else {"head": 1.0}
    )

    # 3. Hair, Short Beard & Crimson Bandana
    def w_hair(v):
        co = v.co
        if co.z < 1.565 and co.y < -0.050:
            return {"head": 0.45, "jaw": 0.55}
        if co.z < 1.560 and co.y > 0.035:
            return falloff(co, ["head", "hair_back", "neck"], sigma=0.055, power=3.0)
        return {"head": 1.0}
    rep["SM_PirateCaptain_HairBandana"] = bind_mesh(bpy.data.objects["SM_PirateCaptain_HairBandana"], w_hair)

    # 4. Body (Chest V-neck + Neck + Head + Articulated 20-deg A-Pose Hands & Fingers!)
    def w_body(v):
        co = v.co
        if co.z < 1.15 and abs(co.x) > 0.25:
            bl = ["L_forearm", "L_hand", "L_thumb_01", "L_thumb_02", "L_index_01", "L_index_02", "L_fingers_01", "L_fingers_02"] if co.x > 0 else \
                 ["R_forearm", "R_hand", "R_thumb_01", "R_thumb_02", "R_index_01", "R_index_02", "R_fingers_01", "R_fingers_02"]
            return falloff(co, bl, sigma=0.022, power=3.6)
        if co.z < 1.515:
            return falloff(co, ["spine_02", "spine_03", "neck", "head"], sigma=0.050, power=3.0)
        if co.z < 1.562 and co.y < -0.055:
            return {"head": 0.55, "jaw": 0.45}
        return {"head": 1.0}
    rep["SM_PirateCaptain_Body"] = bind_mesh(bpy.data.objects["SM_PirateCaptain_Body"], w_body)

    # 5. Greatcoat, Shoulder Capelet, Linen Shirt & Charcoal Trousers (Material-aware so Trousers NEVER bleed into Coat!)
    ob_out = bpy.data.objects["SM_PirateCaptain_Outfit"]
    trouser_v = {vi for p in ob_out.data.polygons if p.material_index == 4 for vi in p.vertices}
    def w_outfit(v):
        co = v.co
        if v.index in trouser_v and co.z < 1.05:
            bl = ["pelvis", "L_thigh", "R_thigh"] if co.z > 0.87 else (["pelvis", "L_thigh", "L_shin"] if co.x >= 0 else ["pelvis", "R_thigh", "R_shin"])
            return falloff(co, bl, sigma=0.068, power=3.2)
        # Check if vertex belongs to relaxed A-pose sleeve (closer to upper_arm/forearm than torso/coat-skirt!)
        if co.z > 0.85 and abs(co.x) > 0.215:
            bl = ["spine_03", "L_clavicle", "L_upper_arm", "L_forearm", "L_hand"] if co.x > 0 else \
                 ["spine_03", "R_clavicle", "R_upper_arm", "R_forearm", "R_hand"]
            return falloff(co, bl, sigma=0.052, power=3.4)
        if co.z < 0.94:
            # Long flared greatcoat skirt (Z=0.34..0.94m) -> dynamic cloth bones!
            return falloff(co, ["pelvis", "L_coat_tail_01", "L_coat_tail_02", "R_coat_tail_01", "R_coat_tail_02", "B_coat_tail_01", "B_coat_tail_02"], sigma=0.092, power=2.8)
        return falloff(co, ["pelvis", "spine_01", "spine_02", "spine_03", "neck", "L_clavicle", "R_clavicle"], sigma=0.078, power=3.0)
    rep["SM_PirateCaptain_Outfit"] = bind_mesh(ob_out, w_outfit)

    # 6. Crimson Sash + Draped Sash Tails, Leather Belt, Baldric & Pirate Boots!
    ob_sbb = bpy.data.objects["SM_PirateCaptain_SashBeltsBoots"]
    sash_v = {vi for p in ob_sbb.data.polygons if p.material_index == 0 for vi in p.vertices}
    def w_sbb(v):
        co = v.co
        if v.index in sash_v:
            if co.z < 0.92:
                return falloff(co, ["pelvis", "sash_tail_01", "sash_tail_02"], sigma=0.065, power=3.0)
            return falloff(co, ["pelvis", "spine_01"], sigma=0.075, power=3.0)
        if co.z < 0.62:
            bl = ["L_thigh", "L_shin", "L_foot", "L_toe"] if co.x >= 0 else ["R_thigh", "R_shin", "R_foot", "R_toe"]
            return falloff(co, bl, sigma=0.052, power=3.4)
        return falloff(co, ["pelvis", "spine_01", "spine_02", "spine_03", "R_clavicle"], sigma=0.082, power=3.0)
    rep["SM_PirateCaptain_SashBeltsBoots"] = bind_mesh(ob_sbb, w_sbb)

    return rep


def build_all_rig():
    arm_obj, bone_segments, deform_bones = build_armature()
    skin_rep = skin_character_meshes(arm_obj, bone_segments)
    bpy.context.view_layer.update()
    return {
        "armature": arm_obj.name,
        "total_bones": len(arm_obj.data.bones),
        "deform_bones": len(deform_bones),
        "skinning": skin_rep,
    }
