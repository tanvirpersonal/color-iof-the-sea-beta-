"""
Complete 24-Clip Game Animation Suite for Color of the Sea (Blender 5.3, 30 FPS, Slotted Actions + NLA Tracks).
Covers 100% of every gameplay mechanic in scripts/player.gd, main.gd, combat_ground.gd, combat_naval.gd, & adventure.gd:

  LOCOMOTION (4):
    1.  Idle                 (90f loop)  - Confident deck/island breathing, sway, eye blink, coat/sash/plume ripple
    2.  Walk                 (32f loop)  - Grounded IK swagger stride, hip contrapposto, coat & sash follow-through
    3.  Run                  (22f loop)  - Shift island sprint, athletic forward lean, pumping fists, streaming coat
    4.  Jump                 (36f)       - Crouch anticipation -> airborne boarding leap -> landing recovery

  SHIP & EXPLORATION STATIONS (6):
    5.  HelmSteer            (80f loop)  - Quarterdeck sea-legs stance gripping & turning the ship's helm wheel
    6.  CannonAim            (48f loop)  - Braced broadside gunner stance sighting along cannon barrel
    7.  SpyglassScan         (72f loop)  - Right hand raised to right eye holding brass spyglass & scanning horizon
    8.  LanternIdle          (72f loop)  - Night watch stance holding warm brass hand-lantern aloft in left hand
    9.  LanternWalk          (32f loop)  - Grounded walk carrying lit brass hand-lantern steady ahead in left hand
    10. Interact             (32f)       - Ringing bell, hauling flotsam, patching breach, opening chest, setting sails

  CUTLASS MELEE COMBAT (5):
    11. CutlassDrawIdle      (72f loop)  - Drawn brass-guard cutlass in right fist, low duelist guard stance
    12. CutlassWalk          (32f loop)  - Armed combat walk with drawn cutlass poised
    13. CutlassSlash         (24f)       - Snappy forehand diagonal cutlass slash (Combo 1, Angry snarl!)
    14. CutlassSlashBackhand (24f)       - Snappy backhand reverse cutlass slash (Combo 2, Angry snarl!)
    15. CutlassParry         (36f loop)  - Raised diagonal guard blade block/parry stance

  FLINTLOCK RIFLE COMBAT (5):
    16. RifleIdle            (72f loop)  - Two-handed hip-ready flintlock rifle carry
    17. RifleWalk            (32f loop)  - Two-handed armed flintlock rifle walk
    18. RifleAim             (48f loop)  - Shouldered iron-sights ADS stance
    19. RifleFire            (18f)       - Crisp black-powder recoil kickback & shoulder recovery
    20. RifleReload          (64f)       - 2.13s flintlock reload (lower, pour powder, ram ball, re-shoulder)

  SURVIVAL, DAMAGE & EMOTES (4):
    21. HealBandage          (42f)       - Wrapping bandage around forearm & recovery breath
    22. HitReact             (18f)       - Sharp combat damage stagger flinch
    23. Knockdown            (38f)       - Dramatic knee-drop collapse when HP hits 0
    24. CaptainSalute        (60f)       - Roguish Smirk + right-hand tricorn hat-tip victory salute
"""
import bpy
import math
from mathutils import Vector, Matrix, Euler, Quaternion


def w_quat(arm, bname, deg_xyz):
    rm = arm.data.bones[bname].matrix_local.to_3x3()
    rw = Euler(tuple(math.radians(a) for a in deg_xyz), 'XYZ').to_matrix()
    return (rm.transposed() @ rw @ rm).to_quaternion()


def w_loc(arm, bname, world_delta_xyz):
    rm = arm.data.bones[bname].matrix_local.to_3x3()
    return rm.transposed() @ Vector(world_delta_xyz)


def reset_pose(arm):
    for pb in arm.pose.bones:
        pb.location = Vector((0.0, 0.0, 0.0))
        pb.rotation_quaternion = Quaternion((1.0, 0.0, 0.0, 0.0))
        pb.scale = Vector((1.0, 1.0, 1.0))
    arm["ik_legs"] = 1.0
    arm["ik_arm_L"] = 0.0
    arm["ik_arm_R"] = 0.0
    arm["expr_angry"] = 0.0
    arm["expr_smirk"] = 0.0
    arm["expr_blink"] = 0.0
    bpy.context.view_layer.update()


def set_hand_grip(arm, side, amount):
    sx = 1.0 if side == "L" else -1.0
    a1, a2 = amount * 58.0 * sx, amount * 68.0 * sx
    t1, t2 = amount * 35.0 * sx, amount * 42.0 * sx
    pb = arm.pose.bones
    pb[f"{side}_index_01"].rotation_quaternion   = w_quat(arm, f"{side}_index_01",   (0, a1, 0))
    pb[f"{side}_index_02"].rotation_quaternion   = w_quat(arm, f"{side}_index_02",   (0, a2, 0))
    pb[f"{side}_fingers_01"].rotation_quaternion = w_quat(arm, f"{side}_fingers_01", (0, a1 * 1.08, 0))
    pb[f"{side}_fingers_02"].rotation_quaternion = w_quat(arm, f"{side}_fingers_02", (0, a2 * 1.12, 0))
    pb[f"{side}_thumb_01"].rotation_quaternion   = w_quat(arm, f"{side}_thumb_01",   (amount * 15, t1, -amount * 18 * sx))
    pb[f"{side}_thumb_02"].rotation_quaternion   = w_quat(arm, f"{side}_thumb_02",   (0, t2, 0))


def snap_cutlass_to_right_hand(arm, blade_pitch_deg=0.0, blade_roll_deg=0.0, blend=1.0):
    bpy.context.view_layer.update()
    pb_hand = arm.pose.bones["R_hand"]
    pb_cut  = arm.pose.bones["prop_cutlass"]
    pb_pelv = arm.pose.bones["pelvis"]

    hand_mid = pb_hand.matrix @ Vector((0.0, 0.048, 0.0))
    h_mat = pb_hand.matrix.to_3x3()
    rest_hand = arm.data.bones["R_hand"].matrix_local.to_3x3()
    hand_world_rot = h_mat @ rest_hand.inverted()

    base_blade_dir = Vector((0.0, -0.94, 0.34)).normalized()
    base_edge_dir  = Vector((0.0, -0.34, -0.94)).normalized()
    extra = Euler((math.radians(blade_pitch_deg), math.radians(blade_roll_deg), 0.0), 'XYZ').to_matrix()
    target_y = (hand_world_rot @ extra @ base_blade_dir).normalized()
    target_z = (hand_world_rot @ extra @ base_edge_dir).normalized()
    target_x = target_y.cross(target_z).normalized()
    target_z = target_x.cross(target_y).normalized()

    target_rot = Matrix((target_x, target_y, target_z)).transposed()
    target_head = hand_mid + target_y * 0.075
    target_mat = Matrix.Translation(target_head) @ target_rot.to_4x4()

    if blend < 0.999:
        stowed_mat = pb_pelv.matrix @ (arm.data.bones["pelvis"].matrix_local.inverted() @ arm.data.bones["prop_cutlass"].matrix_local)
        t_pos = stowed_mat.translation.lerp(target_mat.translation, blend)
        t_q   = stowed_mat.to_quaternion().slerp(target_mat.to_quaternion(), blend)
        target_mat = Matrix.Translation(t_pos) @ t_q.to_matrix().to_4x4()

    pb_cut.matrix = target_mat
    bpy.context.view_layer.update()


def apply_walk_lower_body(arm, ph, stride=0.35, lift=0.115, bob_amp=0.030, sway_amp=0.025, stance_frac=0.50):
    """Grounded biomechanical IK stride with linear constant-speed ground stance (ZERO foot-sliding!)
    for Walk, Run, LanternWalk, CutlassWalk, and RifleWalk!"""
    pb = arm.pose.bones
    for side, offset in (("L", 0.0), ("R", math.pi)):
        u = ((ph + offset) / math.tau) % 1.0
        if u < stance_frac:
            # Grounded stance: linear constant-speed sweep from -stride (front heel) to +stride (back toe)
            s = u / stance_frac
            fy = -stride + 2.0 * stride * s
            fz = 0.0
            if s < 0.18:
                fpitch = 15.0 * (1.0 - s / 0.18)          # heel strike roll-down
            elif s > 0.78:
                fpitch = -24.0 * ((s - 0.78) / 0.22)      # crisp toe-off push
            else:
                fpitch = 0.0                               # flat planted boot
        else:
            # Swing phase: smooth ease-in-out forward leg swing clearing sand/grass/stairs
            w = (u - stance_frac) / (1.0 - stance_frac)
            ew = w * w * (3.0 - 2.0 * w)
            fy = stride - 2.0 * stride * ew
            fz = lift * (math.sin(math.pi * w) ** 1.15)
            if w < 0.35:
                fpitch = -18.0 * (1.0 - w / 0.35) - 6.0 * (w / 0.35)
            else:
                fpitch = -6.0 + 21.0 * ((w - 0.35) / 0.65)
        pb[f"CTRL_IK_Foot_{side}"].location = w_loc(arm, f"CTRL_IK_Foot_{side}", (0.0, fy, fz))
        pb[f"CTRL_IK_Foot_{side}"].rotation_quaternion = w_quat(arm, f"CTRL_IK_Foot_{side}", (fpitch, 0, 0))
        pb[f"CTRL_Pole_Knee_{side}"].location = w_loc(arm, f"CTRL_Pole_Knee_{side}", (0.0, fy * 0.48 - 0.05, fz * 0.55))

    # Real human double-frequency vertical bob: lowest on heel contact (u~0.05/0.55), highest on passing (u~0.28/0.78)
    bob = -0.050 - bob_amp * math.cos(2.0 * ph - 0.35)
    sway = sway_amp * math.sin(ph)
    pb["pelvis"].location = w_loc(arm, "pelvis", (sway, 0.0, bob))
    pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (5.5, -4.2 * math.sin(ph), 9.5 * math.cos(ph)))

    # Dynamic coat tails, crimson sash & scabbard stride swing
    pb["L_coat_tail_01"].rotation_quaternion = w_quat(arm, "L_coat_tail_01", (12.0 - 17.0 * math.cos(ph - 0.35), -4.5, 0))
    pb["L_coat_tail_02"].rotation_quaternion = w_quat(arm, "L_coat_tail_02", (14.0 - 20.0 * math.cos(ph - 0.85), -5.5, 0))
    pb["R_coat_tail_01"].rotation_quaternion = w_quat(arm, "R_coat_tail_01", (12.0 + 17.0 * math.cos(ph - 0.35), 4.5, 0))
    pb["R_coat_tail_02"].rotation_quaternion = w_quat(arm, "R_coat_tail_02", (14.0 + 20.0 * math.cos(ph - 0.85), 5.5, 0))
    pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (14.0 + 7.0 * math.cos(2.0 * ph - 0.5), 0, 0))
    pb["B_coat_tail_02"].rotation_quaternion = w_quat(arm, "B_coat_tail_02", (18.0 + 9.0 * math.cos(2.0 * ph - 1.0), 0, 0))
    pb["sash_tail_01"].rotation_quaternion   = w_quat(arm, "sash_tail_01",   (14.0 - 15.0 * math.cos(ph - 0.45), -6.5 * math.sin(ph), 0))
    pb["sash_tail_02"].rotation_quaternion   = w_quat(arm, "sash_tail_02",   (18.0 - 20.0 * math.cos(ph - 1.05), -8.5 * math.sin(ph), 0))
    pb["prop_scabbard"].rotation_quaternion  = w_quat(arm, "prop_scabbard",  (4.5 - 8.5 * math.cos(ph - 0.3), -3.5 * math.sin(ph), 0))
    pb["plume_01"].rotation_quaternion       = w_quat(arm, "plume_01",       (7.0 * math.cos(2.0 * ph - 0.5), 4.5 * math.sin(ph), 0))
    pb["plume_02"].rotation_quaternion       = w_quat(arm, "plume_02",       (10.0 * math.cos(2.0 * ph - 1.0), 6.5 * math.sin(ph), 0))


def apply_breeze_cloth(arm, ph, amp=1.0):
    pb = arm.pose.bones
    lag = math.sin(ph - 0.8) * amp
    lag2 = math.sin(2.0 * ph - 1.1) * amp
    pb["L_coat_tail_01"].rotation_quaternion = w_quat(arm, "L_coat_tail_01", (4.0 + 3.5 * lag, -2.0 * lag, 0))
    pb["L_coat_tail_02"].rotation_quaternion = w_quat(arm, "L_coat_tail_02", (5.5 + 5.0 * lag2, -3.0 * lag, 0))
    pb["R_coat_tail_01"].rotation_quaternion = w_quat(arm, "R_coat_tail_01", (3.5 - 3.0 * lag, 2.0 * lag, 0))
    pb["R_coat_tail_02"].rotation_quaternion = w_quat(arm, "R_coat_tail_02", (5.0 + 4.5 * lag2, 3.0 * lag, 0))
    pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (5.0 + 4.0 * lag, 0, 0))
    pb["B_coat_tail_02"].rotation_quaternion = w_quat(arm, "B_coat_tail_02", (7.0 + 5.5 * lag2, 0, 0))
    pb["sash_tail_01"].rotation_quaternion   = w_quat(arm, "sash_tail_01",   (4.5 + 5.0 * lag, -3.5 * lag, 0))
    pb["sash_tail_02"].rotation_quaternion   = w_quat(arm, "sash_tail_02",   (7.0 + 7.0 * lag2, -4.5 * lag, 0))
    pb["plume_01"].rotation_quaternion       = w_quat(arm, "plume_01",       (3.5 * lag2, 4.5 * lag, 0))
    pb["plume_02"].rotation_quaternion       = w_quat(arm, "plume_02",       (5.5 * lag2, 6.5 * lag, 0))


ANIM_BONES = [
    "root", "pelvis", "spine_01", "spine_02", "spine_03", "neck", "head", "jaw",
    "plume_01", "plume_02", "hair_back",
    "L_coat_tail_01", "L_coat_tail_02", "R_coat_tail_01", "R_coat_tail_02",
    "B_coat_tail_01", "B_coat_tail_02", "sash_tail_01", "sash_tail_02",
    "prop_scabbard", "prop_cutlass",
    "L_clavicle", "L_upper_arm", "L_forearm", "L_hand",
    "L_thumb_01", "L_thumb_02", "L_index_01", "L_index_02", "L_fingers_01", "L_fingers_02",
    "R_clavicle", "R_upper_arm", "R_forearm", "R_hand",
    "R_thumb_01", "R_thumb_02", "R_index_01", "R_index_02", "R_fingers_01", "R_fingers_02",
    "CTRL_IK_Foot_L", "CTRL_IK_Foot_R", "CTRL_Pole_Knee_L", "CTRL_Pole_Knee_R",
    "L_foot", "R_foot", "L_toe", "R_toe",
]
LOC_BONES = ("root", "pelvis", "CTRL_IK_Foot_L", "CTRL_IK_Foot_R", "CTRL_Pole_Knee_L", "CTRL_Pole_Knee_R", "prop_cutlass")


def key_all_bones(arm, frame):
    pb = arm.pose.bones
    loc_set = set(LOC_BONES)
    for bn in ANIM_BONES:
        b = pb[bn]
        b.keyframe_insert(data_path="rotation_quaternion", frame=frame)
        if bn in loc_set:
            b.keyframe_insert(data_path="location", frame=frame)
    for prop in ("expr_angry", "expr_smirk", "expr_blink"):
        arm.keyframe_insert(data_path=f'["{prop}"]', frame=frame)


def begin_action(arm, name):
    old = bpy.data.actions.get(name)
    if old:
        bpy.data.actions.remove(old)
    act = bpy.data.actions.new(name=name)
    act.use_fake_user = True
    ad = arm.animation_data or arm.animation_data_create()
    ad.action = act
    slot = act.slots.new(id_type='OBJECT', name=arm.name)
    ad.action_slot = slot
    reset_pose(arm)
    return act, slot


def finalize_action_and_nla(arm, act, slot, start_f, end_f):
    try:
        from bpy_extras import anim_utils
        cb = anim_utils.action_get_channelbag_for_slot(act, slot)
        if cb:
            for fc in cb.fcurves:
                for kp in fc.keyframe_points:
                    kp.interpolation = 'BEZIER'
                    kp.handle_left_type = 'AUTO_CLAMPED'
                    kp.handle_right_type = 'AUTO_CLAMPED'
    except Exception:
        pass

    ad = arm.animation_data
    tr_name = act.name  # Clean animation name directly inside glTF / Godot AnimationPlayer!
    for tr in list(ad.nla_tracks):
        if tr.name == tr_name:
            ad.nla_tracks.remove(tr)
    tr = ad.nla_tracks.new()
    tr.name = tr_name
    strip = tr.strips.new(act.name, start_f, act)
    if hasattr(strip, "action_slot"):
        strip.action_slot = slot
    strip.frame_end = end_f
    tr.mute = True


# ==================== LOCOMOTION ====================

def build_idle(arm):
    act, slot = begin_action(arm, "Idle")
    sc = bpy.context.scene
    for f in [1, 16, 31, 39, 42, 45, 61, 76, 91]:
        sc.frame_set(f)
        ph = math.tau * ((f - 1) / 90.0)
        s1, c1, s2 = math.sin(ph), math.cos(ph), math.sin(2.0 * ph)
        reset_pose(arm); pb = arm.pose.bones
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.016 * s1, 0.0, -0.012 + 0.008 * c1))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (1.2 * c1, -1.8 * s1, 3.0 * s1))
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", (0.025, -0.020, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.025, 0.020, 0.0))
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (1.5 - 1.5 * s2, 1.0 * s1, -2.0 * s1))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (-2.0 - 2.2 * s2, 0.8 * s1, -2.5 * s1))
        pb["spine_03"].rotation_quaternion = w_quat(arm, "spine_03", (-1.0 - 1.4 * s2, 0.0, -1.5 * s1))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (1.5 * s2, 0.0, 2.5 * s1))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-1.5 + 2.2 * c1, 1.5 * s1, 7.5 * s1))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-4.0 + 2.5 * s1, 5.0, 4.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-16.0 - 3.0 * c1, 0.0, 0.0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-5.0 - 2.5 * s1, -5.0, -4.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-18.0 + 3.0 * c1, 0.0, 0.0))
        set_hand_grip(arm, "L", 0.22); set_hand_grip(arm, "R", 0.25)
        apply_breeze_cloth(arm, ph, 1.0)
        arm["expr_blink"] = 1.0 if f == 42 else 0.0
        arm["expr_smirk"] = 0.20 + 0.12 * max(0.0, s1)
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 91)


def build_walk(arm):
    act, slot = begin_action(arm, "Walk")
    sc = bpy.context.scene
    for i in range(16):
        f = 1 + i * 2
        sc.frame_set(f)
        ph = math.tau * (i / 15.0)
        reset_pose(arm); pb = arm.pose.bones
        apply_walk_lower_body(arm, ph, stride=0.35, lift=0.115, bob_amp=0.030, sway_amp=0.024)
        pb["prop_cutlass"].rotation_quaternion = pb["prop_scabbard"].rotation_quaternion.copy()
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (3.5, 2.2 * math.sin(ph), -6.0 * math.cos(ph)))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (2.5, 2.6 * math.sin(ph), -8.5 * math.cos(ph)))
        pb["spine_03"].rotation_quaternion = w_quat(arm, "spine_03", (-1.5, 1.5 * math.sin(ph), -5.0 * math.cos(ph)))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (-2.5, 0, 3.5 * math.cos(ph)))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-3.5 - 1.5 * math.cos(2.0 * ph), -1.5 * math.sin(ph), 5.5 * math.cos(ph)))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", ( 32.0 * math.cos(ph) - 2.0,  6.0,  5.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-28.0 + 18.0 * math.cos(ph - 0.55), 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-32.0 * math.cos(ph) - 2.0, -6.0, -5.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-28.0 - 18.0 * math.cos(ph - 0.55), 0, 0))
        set_hand_grip(arm, "L", 0.35); set_hand_grip(arm, "R", 0.35)
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 31)


def build_run(arm):
    act, slot = begin_action(arm, "Run")
    sc = bpy.context.scene
    for i in range(11):
        f = 1 + i * 2
        sc.frame_set(f)
        ph = math.tau * (i / 10.0)
        reset_pose(arm); pb = arm.pose.bones
        apply_walk_lower_body(arm, ph, stride=0.46, lift=0.205, bob_amp=0.056, sway_amp=0.020, stance_frac=0.42)
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.020 * math.sin(ph), -0.025, -0.088 - 0.058 * math.cos(2.0 * ph - 0.45)))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (13.0, -5.5 * math.sin(ph), 14.0 * math.cos(ph)))
        pb["prop_cutlass"].rotation_quaternion = pb["prop_scabbard"].rotation_quaternion.copy()
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (8.5, 2.2 * math.sin(ph), -8.0 * math.cos(ph)))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (6.5, 3.0 * math.sin(ph), -12.0 * math.cos(ph)))
        pb["spine_03"].rotation_quaternion = w_quat(arm, "spine_03", (-3.5, 1.5 * math.sin(ph), -6.5 * math.cos(ph)))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (-9.0, 0, 4.5 * math.cos(ph)))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-14.0, 0, 7.5 * math.cos(ph)))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", ( 54.0 * math.cos(ph) - 10.0,  9.0,  7.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-84.0 + 20.0 * math.cos(ph - 0.45), 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-54.0 * math.cos(ph) - 10.0, -9.0, -7.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-84.0 - 20.0 * math.cos(ph - 0.45), 0, 0))
        set_hand_grip(arm, "L", 0.88); set_hand_grip(arm, "R", 0.88)
        pb["L_coat_tail_01"].rotation_quaternion = w_quat(arm, "L_coat_tail_01", (24.0 - 20.0 * math.cos(ph - 0.4), -8.0, 0))
        pb["R_coat_tail_01"].rotation_quaternion = w_quat(arm, "R_coat_tail_01", (24.0 + 20.0 * math.cos(ph - 0.4),  8.0, 0))
        pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (36.0 + 11.0 * math.cos(2.0 * ph - 0.5), 0, 0))
        pb["B_coat_tail_02"].rotation_quaternion = w_quat(arm, "B_coat_tail_02", (42.0 + 15.0 * math.cos(2.0 * ph - 1.0), 0, 0))
        pb["plume_01"].rotation_quaternion       = w_quat(arm, "plume_01",       (18.0 + 8.0 * math.cos(2.0 * ph - 0.5), 4.0 * math.sin(ph), 0))
        pb["plume_02"].rotation_quaternion       = w_quat(arm, "plume_02",       (24.0 + 10.0 * math.cos(2.0 * ph - 1.0), 6.0 * math.sin(ph), 0))
        arm["expr_angry"] = 0.25
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 21)


def build_jump_start(arm):
    """Physics-driven snappy jump launch (0.40s): quick crouch spring -> athletic airborne tuck!"""
    act, slot = begin_action(arm, "JumpStart")
    sc = bpy.context.scene
    # (frame, pelv_z, pelv_pitch, (ly, lz), (ry, rz), l_arm_x, r_arm_x, elbow_x, coat_p)
    keys = [
        ( 1, -0.14, 16.0, (-0.06, 0.00), ( 0.08, 0.00),  30.0,  26.0, -48.0, 14.0),
        ( 4,  0.04, -5.0, (-0.10, 0.14), ( 0.16, 0.06), -54.0, -44.0, -34.0, 26.0),
        ( 8,  0.09,  6.0, (-0.22, 0.34), ( 0.24, 0.18), -66.0, -34.0, -56.0, 38.0),
        (13,  0.06,  9.0, (-0.18, 0.30), ( 0.22, 0.26), -42.0, -28.0, -52.0, 44.0),
    ]
    for (f, pz, pp, (ly, lz), (ry, rz), lax, rax, ep, cp) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, 0.0, pz))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (pp, 0, -6.0))
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.05, ly, lz))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.05, ry, rz))
        pb["CTRL_Pole_Knee_L"].location = w_loc(arm, "CTRL_Pole_Knee_L", (0.04, ly - 0.14, lz * 0.6))
        pb["CTRL_Pole_Knee_R"].location = w_loc(arm, "CTRL_Pole_Knee_R", (-0.04, ry - 0.10, rz * 0.5))
        pb["CTRL_IK_Foot_L"].rotation_quaternion = w_quat(arm, "CTRL_IK_Foot_L", (-18.0 if lz > 0.08 else 0.0, 0, 0))
        pb["CTRL_IK_Foot_R"].rotation_quaternion = w_quat(arm, "CTRL_IK_Foot_R", (-26.0 if rz > 0.08 else -12.0, 0, 0))
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (pp * 0.45, 0, 4.0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (pp * 0.35, 0, 4.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head", (-pp * 0.65, 0, 0))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (lax, -22.0, 14.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (ep, 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (rax,  22.0, -14.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (ep, 0, 0))
        set_hand_grip(arm, "L", 0.70); set_hand_grip(arm, "R", 0.70)
        pb["L_coat_tail_01"].rotation_quaternion = w_quat(arm, "L_coat_tail_01", (cp, -cp * 0.4, 0))
        pb["R_coat_tail_01"].rotation_quaternion = w_quat(arm, "R_coat_tail_01", (cp,  cp * 0.4, 0))
        pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (cp * 1.1, 0, 0))
        pb["B_coat_tail_02"].rotation_quaternion = w_quat(arm, "B_coat_tail_02", (cp * 1.25, 0, 0))
        pb["sash_tail_01"].rotation_quaternion   = w_quat(arm, "sash_tail_01",   (cp * 1.05, -cp * 0.35, 0))
        pb["plume_01"].rotation_quaternion       = w_quat(arm, "plume_01",       (cp * 0.55, 0, 0))
        arm["expr_angry"] = 0.35
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 13)


def build_fall_loop(arm):
    """Mid-air falling loop (0.80s): balanced pirate air stance, coat & plume streaming upward!"""
    act, slot = begin_action(arm, "FallLoop")
    sc = bpy.context.scene
    for i in range(9):
        f = 1 + i * 3  # 1..25
        sc.frame_set(f)
        ph = math.tau * (i / 8.0)
        s = math.sin(ph)
        c = math.cos(ph)
        reset_pose(arm); pb = arm.pose.bones
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.015 * s, 0.0, 0.02 + 0.018 * c))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (10.0 + 2.5 * c, 3.0 * s, -6.0))
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.07, -0.17 + 0.03 * s, 0.24 + 0.04 * c))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.07,  0.20 - 0.03 * s, 0.31 - 0.04 * c))
        pb["CTRL_Pole_Knee_L"].location = w_loc(arm, "CTRL_Pole_Knee_L", ( 0.06, -0.26, 0.20))
        pb["CTRL_Pole_Knee_R"].location = w_loc(arm, "CTRL_Pole_Knee_R", (-0.06,  0.04, 0.22))
        pb["CTRL_IK_Foot_L"].rotation_quaternion = w_quat(arm, "CTRL_IK_Foot_L", (-14.0 + 4.0 * s, 0, 0))
        pb["CTRL_IK_Foot_R"].rotation_quaternion = w_quat(arm, "CTRL_IK_Foot_R", (-24.0 - 4.0 * s, 0, 0))
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (6.0, 2.0 * s, 3.0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (5.0, 2.5 * s, 3.0))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (4.0, 0, 0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (8.0 + 2.0 * c, -2.0 * s, 0))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-44.0 + 10.0 * s, -36.0 - 6.0 * c, 18.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-36.0 + 8.0 * c, 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-38.0 - 10.0 * s,  36.0 + 6.0 * c, -18.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-40.0 - 8.0 * c, 0, 0))
        set_hand_grip(arm, "L", 0.35); set_hand_grip(arm, "R", 0.35)
        pb["L_coat_tail_01"].rotation_quaternion = w_quat(arm, "L_coat_tail_01", (46.0 + 9.0 * s, -22.0, 0))
        pb["L_coat_tail_02"].rotation_quaternion = w_quat(arm, "L_coat_tail_02", (54.0 + 12.0 * c, -26.0, 0))
        pb["R_coat_tail_01"].rotation_quaternion = w_quat(arm, "R_coat_tail_01", (46.0 - 9.0 * s,  22.0, 0))
        pb["R_coat_tail_02"].rotation_quaternion = w_quat(arm, "R_coat_tail_02", (54.0 - 12.0 * c,  26.0, 0))
        pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (52.0 + 10.0 * c, 0, 0))
        pb["B_coat_tail_02"].rotation_quaternion = w_quat(arm, "B_coat_tail_02", (60.0 + 14.0 * s, 0, 0))
        pb["sash_tail_01"].rotation_quaternion   = w_quat(arm, "sash_tail_01",   (48.0 + 10.0 * s, -16.0, 0))
        pb["sash_tail_02"].rotation_quaternion   = w_quat(arm, "sash_tail_02",   (56.0 + 14.0 * c, -20.0, 0))
        pb["plume_01"].rotation_quaternion       = w_quat(arm, "plume_01",       (26.0 + 8.0 * s, 6.0 * c, 0))
        pb["plume_02"].rotation_quaternion       = w_quat(arm, "plume_02",       (34.0 + 10.0 * c, 8.0 * s, 0))
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 25)


def build_land(arm):
    """Crisp impact-absorbing landing recovery (0.53s) syncing directly with touchdown!"""
    act, slot = begin_action(arm, "Land")
    sc = bpy.context.scene
    keys = [
        ( 1, -0.07, 10.0, (-0.09, 0.00), ( 0.09, 0.00), -14.0, -10.0, -40.0, 34.0),
        ( 5, -0.25, 22.0, (-0.11, 0.00), ( 0.11, 0.00),  20.0,  24.0, -58.0, 26.0),
        (11, -0.09,  9.0, (-0.06, 0.00), ( 0.06, 0.00),   4.0,   4.0, -30.0, 12.0),
        (17, -0.01,  0.0, (-0.02, 0.00), ( 0.02, 0.00),  -4.0,  -5.0, -17.0,  5.0),
    ]
    for (f, pz, pp, (ly, lz), (ry, rz), lax, rax, ep, cp) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, 0.0, pz))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (pp, 0, -4.0))
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.06, ly, lz))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.06, ry, rz))
        pb["CTRL_Pole_Knee_L"].location = w_loc(arm, "CTRL_Pole_Knee_L", ( 0.06, ly - 0.16, 0.0))
        pb["CTRL_Pole_Knee_R"].location = w_loc(arm, "CTRL_Pole_Knee_R", (-0.06, ry - 0.14, 0.0))
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (pp * 0.45, 0, 2.0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (pp * 0.35, 0, 2.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head", (-pp * 0.70, 0, 0))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (lax, -16.0, 10.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (ep, 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (rax,  16.0, -10.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (ep, 0, 0))
        set_hand_grip(arm, "L", 0.55 if pz < -0.10 else 0.25)
        set_hand_grip(arm, "R", 0.55 if pz < -0.10 else 0.25)
        pb["L_coat_tail_01"].rotation_quaternion = w_quat(arm, "L_coat_tail_01", (cp, -cp * 0.35, 0))
        pb["R_coat_tail_01"].rotation_quaternion = w_quat(arm, "R_coat_tail_01", (cp,  cp * 0.35, 0))
        pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (cp * 1.1, 0, 0))
        pb["sash_tail_01"].rotation_quaternion   = w_quat(arm, "sash_tail_01",   (cp, -cp * 0.3, 0))
        pb["plume_01"].rotation_quaternion       = w_quat(arm, "plume_01",       (cp * 0.5, 0, 0))
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 17)


def build_climb_up(arm):
    """Athletic uphill scramble, steep slope climbing, ship stairs & ledge vault (0.80s loop)!"""
    act, slot = begin_action(arm, "ClimbUp")
    sc = bpy.context.scene
    for i in range(13):
        f = 1 + i * 2  # 1..25
        sc.frame_set(f)
        ph = math.tau * (i / 12.0)
        reset_pose(arm); pb = arm.pose.bones
        for side, offset in (("L", 0.0), ("R", math.pi)):
            u = ((ph + offset) / math.tau) % 1.0
            if u < 0.50:
                s = u / 0.50
                fy = -0.32 + 0.64 * s
                # Front foot lands higher up the slope (+0.16) and drives smoothly down as body rises!
                fz = 0.16 * (1.0 - s)
                fpitch = 16.0 * (1.0 - s) - 18.0 * s
            else:
                w = (u - 0.50) / 0.50
                ew = w * w * (3.0 - 2.0 * w)
                fy = 0.32 - 0.64 * ew
                fz = 0.16 * ew + 0.22 * (math.sin(math.pi * w) ** 1.1)
                fpitch = -12.0 + 28.0 * ew
            pb[f"CTRL_IK_Foot_{side}"].location = w_loc(arm, f"CTRL_IK_Foot_{side}", (0.04 if side == "L" else -0.04, fy, fz))
            pb[f"CTRL_IK_Foot_{side}"].rotation_quaternion = w_quat(arm, f"CTRL_IK_Foot_{side}", (fpitch, 0, 0))
            pb[f"CTRL_Pole_Knee_{side}"].location = w_loc(arm, f"CTRL_Pole_Knee_{side}", (0.05 if side == "L" else -0.05, fy * 0.5 - 0.14, fz * 0.7 + 0.06))

        bob = -0.095 - 0.045 * math.cos(2.0 * ph - 0.3)
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.025 * math.sin(ph), -0.04, bob))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (22.0, -5.0 * math.sin(ph), 11.0 * math.cos(ph)))
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (11.0, 2.5 * math.sin(ph), -7.0 * math.cos(ph)))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (8.0, 3.0 * math.sin(ph), -9.0 * math.cos(ph)))
        pb["spine_03"].rotation_quaternion = w_quat(arm, "spine_03", (-3.0, 1.5 * math.sin(ph), -5.0 * math.cos(ph)))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (-14.0, 0, 4.0 * math.cos(ph)))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-18.0, 0, 6.0 * math.cos(ph)))
        # Arms reach forward & pump powerfully for steep-terrain / rock-ledge balance
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-44.0 + 36.0 * math.cos(ph), -12.0, 10.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-66.0 + 18.0 * math.cos(ph - 0.5), 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-44.0 - 36.0 * math.cos(ph),  12.0, -10.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-66.0 - 18.0 * math.cos(ph - 0.5), 0, 0))
        set_hand_grip(arm, "L", 0.78); set_hand_grip(arm, "R", 0.78)
        pb["L_coat_tail_01"].rotation_quaternion = w_quat(arm, "L_coat_tail_01", (28.0 - 14.0 * math.cos(ph), -6.0, 0))
        pb["R_coat_tail_01"].rotation_quaternion = w_quat(arm, "R_coat_tail_01", (28.0 + 14.0 * math.cos(ph),  6.0, 0))
        pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (34.0 + 8.0 * math.cos(2.0 * ph), 0, 0))
        pb["B_coat_tail_02"].rotation_quaternion = w_quat(arm, "B_coat_tail_02", (40.0 + 10.0 * math.cos(2.0 * ph - 0.6), 0, 0))
        pb["sash_tail_01"].rotation_quaternion   = w_quat(arm, "sash_tail_01",   (26.0 - 12.0 * math.cos(ph), -6.0 * math.sin(ph), 0))
        pb["plume_01"].rotation_quaternion       = w_quat(arm, "plume_01",       (16.0 + 7.0 * math.cos(2.0 * ph), 4.0 * math.sin(ph), 0))
        arm["expr_angry"] = 0.28
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 25)


def build_jump(arm):
    act, slot = begin_action(arm, "Jump")
    sc = bpy.context.scene
    keys = [
        (1,  -0.01,  0.0, (-0.02, 0.00), ( 0.02, 0.00),  -5, -16,  4),
        (8,  -0.22, 18.0, (-0.04, 0.00), ( 0.04, 0.00),  34, -46, 18),
        (14,  0.18, -6.0, ( 0.04, 0.18), ( 0.08, 0.14), -58, -32, 26),
        (19,  0.46,  8.0, (-0.12, 0.56), ( 0.14, 0.44), -72, -62, 42),
        (24,  0.16, 12.0, (-0.08, 0.16), ( 0.06, 0.18), -24, -44, 34),
        (29, -0.20, 20.0, (-0.05, 0.00), ( 0.05, 0.00),  18, -56, 28),
        (37, -0.01,  0.0, (-0.02, 0.00), ( 0.02, 0.00),  -5, -16,  4),
    ]
    for (f, pz, pp, (ly, lz), (ry, rz), ap, ep, cp) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, 0.0, pz))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (pp, 0, 0))
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.04, ly, lz))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.04, ry, rz))
        pb["CTRL_IK_Foot_L"].rotation_quaternion = w_quat(arm, "CTRL_IK_Foot_L", (-18 if lz > 0.1 else 0, 0, 0))
        pb["CTRL_IK_Foot_R"].rotation_quaternion = w_quat(arm, "CTRL_IK_Foot_R", (-24 if rz > 0.1 else 0, 0, 0))
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (pp * 0.4, 0, 0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (pp * 0.3, 0, 0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head", (-pp * 0.6, 0, 0))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (ap, -18 if pz > 0.1 else 6, 8))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (ep, 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (ap,  18 if pz > 0.1 else -6, -8))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (ep, 0, 0))
        set_hand_grip(arm, "L", 0.65 if abs(pz) > 0.1 else 0.25)
        set_hand_grip(arm, "R", 0.65 if abs(pz) > 0.1 else 0.25)
        pb["L_coat_tail_01"].rotation_quaternion = w_quat(arm, "L_coat_tail_01", (cp, -cp * 0.45, 0))
        pb["R_coat_tail_01"].rotation_quaternion = w_quat(arm, "R_coat_tail_01", (cp,  cp * 0.45, 0))
        pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (cp * 1.1, 0, 0))
        pb["sash_tail_01"].rotation_quaternion   = w_quat(arm, "sash_tail_01",   (cp * 1.1, -cp * 0.35, 0))
        pb["plume_01"].rotation_quaternion       = w_quat(arm, "plume_01",       (cp * 0.6, 0, 0))
        arm["expr_angry"] = 0.45 if pz > 0.15 else 0.0
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 37)


# ==================== SHIP & EXPLORATION STATIONS ====================

def build_helm_steer(arm):
    act, slot = begin_action(arm, "HelmSteer")
    sc = bpy.context.scene
    for f in [1, 11, 21, 31, 41, 51, 61, 71, 81]:
        sc.frame_set(f)
        ph = math.tau * ((f - 1) / 80.0)
        turn, swell = math.sin(ph), math.sin(2.0 * ph)
        reset_pose(arm); pb = arm.pose.bones
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.085, -0.035, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.085,  0.035, 0.0))
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.030 * turn, 0.0, -0.038 + 0.010 * swell))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (4.0, -3.5 * turn, 5.0 * turn))
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (4.0, -2.5 * turn, 4.0 * turn))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (3.0, -3.5 * turn, 7.0 * turn))
        pb["spine_03"].rotation_quaternion = w_quat(arm, "spine_03", (-2.0, -2.0 * turn, 5.0 * turn))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (-3.0, 0, -4.0 * turn))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-4.0 + 2.0 * swell, 3.0 * turn, -10.0 * turn))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-46.0 - 18.0 * turn, -8.0, -14.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-48.0 - 10.0 * turn, 0, 12.0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-46.0 + 18.0 * turn,  8.0,  14.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-48.0 + 10.0 * turn, 0, -12.0))
        set_hand_grip(arm, "L", 0.92); set_hand_grip(arm, "R", 0.92)
        apply_breeze_cloth(arm, ph, 1.5)
        arm["expr_smirk"] = 0.25 + 0.15 * max(0.0, swell)
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 81)


def build_cannon_aim(arm):
    """Braced gunner stance leaning behind broadside cannon, right hand on lanyard, left gripping elevation wedge!"""
    act, slot = begin_action(arm, "CannonAim")
    sc = bpy.context.scene
    for i in range(9):
        f = 1 + i * 6  # 1..49
        sc.frame_set(f)
        ph = math.tau * (i / 8.0)
        s = math.sin(ph)
        reset_pose(arm); pb = arm.pose.bones
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.08, -0.14, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.10,  0.16, 0.0))
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, 0.02, -0.14 + 0.012 * s))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (14.0, 0, -12.0))
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (10.0, 0, 4.0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (8.0 + 2.0 * s, 0, 6.0))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (-14.0, 0, 4.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-12.0, 0, 2.0 + 4.0 * s))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-52.0, -8.0, -16.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-34.0, 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-32.0 + 4.0 * s, 18.0, 12.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-58.0, 0, 0))
        set_hand_grip(arm, "L", 0.90); set_hand_grip(arm, "R", 0.85)
        apply_breeze_cloth(arm, ph, 1.3)
        arm["expr_angry"] = 0.40
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 49)


def build_spyglass_scan(arm):
    """Peering through the brass spyglass with right hand raised cleanly to right eye, panning smoothly across the horizon!"""
    act, slot = begin_action(arm, "SpyglassScan")
    sc = bpy.context.scene
    for i in range(13):
        f = 1 + i * 6  # 1..73
        sc.frame_set(f)
        ph = math.tau * (i / 12.0)
        pan = math.sin(ph)  # Sweeps smoothly port (-24 deg) <-> starboard (+24 deg)!
        reset_pose(arm); pb = arm.pose.bones
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.055, -0.05, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.055,  0.05, 0.0))
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.015 * pan, 0.0, -0.022))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (2.0, 0, 5.0 * pan))
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (-2.0, 0, 6.0 * pan))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (-4.0, 0, 10.0 * pan))
        pb["spine_03"].rotation_quaternion = w_quat(arm, "spine_03", (-3.0, 0, 6.0 * pan))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (2.0, 0, 5.0 * pan))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-6.0 + 3.0 * math.cos(ph), 0, 8.0 * pan))
        # Right hand raised snugly to eye holding spyglass tube; left hand resting on hip/pommel!
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-78.0, 20.0, 26.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-108.0, 0, 18.0))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-14.0, -12.0, -14.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-48.0, 0, 0))
        set_hand_grip(arm, "R", 0.85); set_hand_grip(arm, "L", 0.45)
        apply_breeze_cloth(arm, ph, 1.2)
        arm["expr_smirk"] = 0.25
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 73)


def build_lantern_idle(arm):
    """Night watch idle holding warm brass hand-lantern raised forward in Left Hand!"""
    act, slot = begin_action(arm, "LanternIdle")
    sc = bpy.context.scene
    for i in range(13):
        f = 1 + i * 6  # 1..73
        sc.frame_set(f)
        ph = math.tau * (i / 12.0)
        s, c = math.sin(ph), math.cos(ph)
        reset_pose(arm); pb = arm.pose.bones
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.03, -0.03, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.03,  0.03, 0.0))
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.014 * s, 0.0, -0.015 + 0.008 * c))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (-1.5 - 1.8 * math.sin(2.0 * ph), 0, -3.0 * s))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-2.0, 0, 10.0 * s))
        # Left arm raised steadily forward illuminating the dark path!
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-52.0 + 3.0 * s, -6.0, -8.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-44.0 - 3.0 * c, 0, 0))
        pb["L_hand"].rotation_quaternion      = w_quat(arm, "L_hand",      (22.0, 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-6.0 - 2.0 * s, -6.0, -4.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-20.0, 0, 0))
        set_hand_grip(arm, "L", 0.95); set_hand_grip(arm, "R", 0.25)
        apply_breeze_cloth(arm, ph, 1.0)
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 73)


def build_lantern_walk(arm):
    """Grounded night walk carrying the glowing brass hand-lantern steady ahead in Left Hand!"""
    act, slot = begin_action(arm, "LanternWalk")
    sc = bpy.context.scene
    for i in range(17):
        f = 1 + i * 2  # 1..33
        sc.frame_set(f)
        ph = math.tau * (i / 16.0)
        reset_pose(arm); pb = arm.pose.bones
        apply_walk_lower_body(arm, ph)
        pb["prop_cutlass"].rotation_quaternion = pb["prop_scabbard"].rotation_quaternion.copy()
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (2.0, 1.5 * math.sin(ph), -4.0 * math.cos(ph)))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (1.5, 2.0 * math.sin(ph), -5.0 * math.cos(ph)))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-2.0, 0, 4.0 * math.cos(ph)))
        # Left arm held steady forward carrying the lantern with gentle counter-bob!
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-54.0 + 4.0 * math.cos(2.0 * ph), -6.0, -8.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-46.0 - 4.0 * math.cos(2.0 * ph), 0, 0))
        pb["L_hand"].rotation_quaternion      = w_quat(arm, "L_hand",      (22.0, 0, 0))
        # Right arm swings naturally
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-24.0 * math.cos(ph), -5.0, -4.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-22.0 - 12.0 * math.cos(ph - 0.6), 0, 0))
        set_hand_grip(arm, "L", 0.95); set_hand_grip(arm, "R", 0.30)
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 33)


def build_interact(arm):
    """Generic station interaction (ringing ship's bell, hauling flotsam, patching hull breach, opening chest, setting sails)."""
    act, slot = begin_action(arm, "Interact")
    sc = bpy.context.scene
    keys = [
        (1,   0.00,  0,  0, ( -5, -5,  -4), (-16, 0, 0), ( -4,  5,  4), (-16, 0, 0), 0.25),
        (9,  -0.05, 10, 12, (-68,  8,  14), (-34, 0, 0), (-42, -6, -8), (-32, 0, 0), 0.90),
        (17, -0.07, 14, 10, (-56, 10,  10), (-64, 0, 0), (-58, -8,-10), (-48, 0, 0), 0.95),
        (25, -0.03,  6,  4, (-34,  4,   4), (-38, 0, 0), (-26, -2, -2), (-28, 0, 0), 0.55),
        (33,  0.00,  0,  0, ( -5, -5,  -4), (-16, 0, 0), ( -4,  5,  4), (-16, 0, 0), 0.25),
    ]
    for (f, pz, pp, sp, ru, rf, lu, lf, grip) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, 0.0, pz))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (pp * 0.5, 0, 0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (sp, 0, 4.0 if f in (9, 17) else 0))
        pb["head"].rotation_quaternion = w_quat(arm, "head", (-sp * 0.4, 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", ru)
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm", rf)
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", lu)
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm", lf)
        set_hand_grip(arm, "R", grip); set_hand_grip(arm, "L", grip)
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 33)


# ==================== CUTLASS MELEE COMBAT ====================

def build_cutlass_idle(arm):
    act, slot = begin_action(arm, "CutlassDrawIdle")
    sc = bpy.context.scene
    for i in range(13):
        f = 1 + i * 6
        sc.frame_set(f)
        ph = math.tau * (i / 12.0)
        br = math.sin(ph)
        reset_pose(arm); pb = arm.pose.bones
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.06, -0.17, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.09,  0.16, 0.0))
        pb["CTRL_IK_Foot_R"].rotation_quaternion = w_quat(arm, "CTRL_IK_Foot_R", (0, 0, -28))
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, 0.0, -0.072 + 0.012 * br))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (6.0, 0, -24.0))
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (4.0 - 2.0 * br, 0, -4.0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (2.0 - 2.5 * br, 0, -4.0))
        pb["spine_03"].rotation_quaternion = w_quat(arm, "spine_03", (-2.0 - 1.5 * br, 0, 4.0))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (-3.0, 0, 12.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-4.0 + 1.5 * br, 0, 16.0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-44.0 - 4.0 * br, 16.0, 10.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-54.0 + 5.0 * br, 0, 18.0))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-12.0 + 3.0 * br, -18.0, 14.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-36.0 - 4.0 * br, 0, 0))
        set_hand_grip(arm, "R", 1.0); set_hand_grip(arm, "L", 0.45)
        apply_breeze_cloth(arm, ph, 1.1)
        snap_cutlass_to_right_hand(arm, blade_pitch_deg=-15.0, blade_roll_deg=8.0, blend=1.0)
        arm["expr_angry"] = 0.48 + 0.12 * max(0.0, br)
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 73)


def build_cutlass_walk(arm):
    """Armed pirate walk with gleaming cutlass drawn in right hand at low combat readiness!"""
    act, slot = begin_action(arm, "CutlassWalk")
    sc = bpy.context.scene
    for i in range(17):
        f = 1 + i * 2  # 1..33
        sc.frame_set(f)
        ph = math.tau * (i / 16.0)
        reset_pose(arm); pb = arm.pose.bones
        apply_walk_lower_body(arm, ph, stride=0.27, lift=0.095)
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (5.0, 1.5 * math.sin(ph), -10.0 - 4.0 * math.cos(ph)))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (3.0, 2.0 * math.sin(ph), -6.0 - 5.0 * math.cos(ph)))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (-3.0, 0, 8.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-4.0, 0, 10.0))
        # Right arm holds drawn cutlass poised & bouncing slightly with stride; Left balances
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-42.0 - 8.0 * math.cos(ph), 16.0, 8.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-52.0 - 6.0 * math.cos(ph - 0.5), 0, 14.0))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", ( 22.0 * math.cos(ph) - 8.0, -10.0, 8.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-34.0 + 10.0 * math.cos(ph - 0.5), 0, 0))
        set_hand_grip(arm, "R", 1.0); set_hand_grip(arm, "L", 0.50)
        snap_cutlass_to_right_hand(arm, blade_pitch_deg=-12.0, blade_roll_deg=6.0, blend=1.0)
        arm["expr_angry"] = 0.45
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 33)


def build_cutlass_slash(arm):
    """Snappy 24-frame (0.80s) forehand diagonal combat slash (Combo 1, starts & ends in CutlassDrawIdle!)"""
    act, slot = begin_action(arm, "CutlassSlash")
    sc = bpy.context.scene
    keys = [
        # (f, pl, pr, sr, hr, ru, rf, lu, lf, fL, fR, bp, br, ang, jaw_d, cw)
        (1,  ( 0.00,  0.00, -0.07), ( 6,  0, -24), ( 2,  0,  -4), (-4, 0,  16), ( -44,  16,  10), (-54, 0,  18), (-12, -18,  14), (-36, 0, 0), (0.06, -0.17, 0), (-0.09, 0.16, 0), -15,   8, 0.50,  0.0,   4),
        (6,  (-0.03,  0.04, -0.08), ( 6, -4, -44), (-6, -4, -24), ( 2, 0,  52), (-128,  36, -22), (-46, 0, -15), (-20, -24,  18), (-42, 0, 0), (0.06, -0.14, 0), (-0.10, 0.18, 0), -28,  12, 1.00, 14.0, -22),
        (12, ( 0.04, -0.13, -0.11), (14,  6,  36), (10,  4,  30), (-6, 0, -44), ( -30, -34,  58), (-14, 0,  22), ( 26,  26, -24), (-48, 0, 0), (0.08, -0.26, 0), (-0.08, 0.22, 0),  24, -18, 1.00, 18.0,  36),
        (17, ( 0.03, -0.09, -0.09), ( 9,  3,  24), ( 4,  2,  14), (-4, 0, -26), ( -38, -22,  34), (-34, 0,  14), ( 10,  16, -12), (-36, 0, 0), (0.06, -0.21, 0), (-0.08, 0.18, 0),   8,  -8, 0.70,  6.0,  18),
        (25, ( 0.00,  0.00, -0.07), ( 6,  0, -24), ( 2,  0,  -4), (-4, 0,  16), ( -44,  16,  10), (-54, 0,  18), (-12, -18,  14), (-36, 0, 0), (0.06, -0.17, 0), (-0.09, 0.16, 0), -15,   8, 0.50,  0.0,   4),
    ]
    for (f, pl, pr, sr, hr, ru, rf, lu, lf, fL, fR, bp, br, ang, jd, cw) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["pelvis"].location = w_loc(arm, "pelvis", pl)
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", pr)
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", fL)
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", fR)
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (sr[0] * 0.4, sr[1] * 0.4, sr[2] * 0.4))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (sr[0] * 0.6, sr[1] * 0.6, sr[2] * 0.6))
        pb["head"].rotation_quaternion     = w_quat(arm, "head", hr)
        pb["jaw"].rotation_quaternion      = w_quat(arm, "jaw", (-jd, 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", ru)
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm", rf)
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", lu)
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm", lf)
        set_hand_grip(arm, "R", 1.0); set_hand_grip(arm, "L", 0.55)
        pb["L_coat_tail_01"].rotation_quaternion = w_quat(arm, "L_coat_tail_01", (abs(cw) * 0.6, -cw * 0.5, 0))
        pb["R_coat_tail_01"].rotation_quaternion = w_quat(arm, "R_coat_tail_01", (abs(cw) * 0.6, -cw * 0.5, 0))
        pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (10.0 + abs(cw) * 0.7, -cw * 0.4, 0))
        pb["sash_tail_01"].rotation_quaternion   = w_quat(arm, "sash_tail_01",   (abs(cw) * 0.8, -cw * 0.6, 0))
        pb["plume_01"].rotation_quaternion       = w_quat(arm, "plume_01",       (abs(cw) * 0.4, -cw * 0.4, 0))
        snap_cutlass_to_right_hand(arm, blade_pitch_deg=bp, blade_roll_deg=br, blend=1.0)
        arm["expr_angry"] = ang
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 25)


def build_cutlass_slash_backhand(arm):
    """Snappy 24-frame reverse backhand slash (Combo 2 alternating with CutlassSlash!)."""
    act, slot = begin_action(arm, "CutlassSlashBackhand")
    sc = bpy.context.scene
    keys = [
        (1,  ( 0.00,  0.00, -0.07), ( 6,  0, -24), ( 2,  0,  -4), (-4, 0,  16), (-44,  16,  10), (-54, 0,  18), (-12, -18, 14), (-36, 0, 0), (0.06, -0.17, 0), (-0.09, 0.16, 0), -15,   8, 0.50,  0.0,   4),
        (6,  ( 0.03, -0.04, -0.10), (10,  4,  34), ( 6,  3,  24), (-4, 0, -40), (-36, -34,  52), (-52, 0,  26), ( 18,  20,-18), (-42, 0, 0), (0.08, -0.22, 0), (-0.08, 0.20, 0),  15, -22, 1.00, 12.0,  24),
        (12, (-0.04, -0.10, -0.09), ( 8, -5, -44), (-4, -4, -32), ( 2, 0,  50), (-86,  42, -32), (-14, 0, -18), (-24, -26, 22), (-44, 0, 0), (0.06, -0.24, 0), (-0.11, 0.20, 0), -24,  28, 1.00, 18.0, -34),
        (17, (-0.02, -0.05, -0.08), ( 6, -2, -34), ( 0, -2, -16), (-2, 0,  34), (-64,  28, -12), (-32, 0,  -4), (-16, -20, 16), (-38, 0, 0), (0.06, -0.20, 0), (-0.10, 0.18, 0), -18,  16, 0.70,  6.0, -16),
        (25, ( 0.00,  0.00, -0.07), ( 6,  0, -24), ( 2,  0,  -4), (-4, 0,  16), (-44,  16,  10), (-54, 0,  18), (-12, -18, 14), (-36, 0, 0), (0.06, -0.17, 0), (-0.09, 0.16, 0), -15,   8, 0.50,  0.0,   4),
    ]
    for (f, pl, pr, sr, hr, ru, rf, lu, lf, fL, fR, bp, br, ang, jd, cw) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["pelvis"].location = w_loc(arm, "pelvis", pl)
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", pr)
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", fL)
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", fR)
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (sr[0] * 0.4, sr[1] * 0.4, sr[2] * 0.4))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (sr[0] * 0.6, sr[1] * 0.6, sr[2] * 0.6))
        pb["head"].rotation_quaternion     = w_quat(arm, "head", hr)
        pb["jaw"].rotation_quaternion      = w_quat(arm, "jaw", (-jd, 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", ru)
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm", rf)
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", lu)
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm", lf)
        set_hand_grip(arm, "R", 1.0); set_hand_grip(arm, "L", 0.55)
        pb["L_coat_tail_01"].rotation_quaternion = w_quat(arm, "L_coat_tail_01", (abs(cw) * 0.6, -cw * 0.5, 0))
        pb["R_coat_tail_01"].rotation_quaternion = w_quat(arm, "R_coat_tail_01", (abs(cw) * 0.6, -cw * 0.5, 0))
        pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (10.0 + abs(cw) * 0.7, -cw * 0.4, 0))
        pb["sash_tail_01"].rotation_quaternion   = w_quat(arm, "sash_tail_01",   (abs(cw) * 0.8, -cw * 0.6, 0))
        snap_cutlass_to_right_hand(arm, blade_pitch_deg=bp, blade_roll_deg=br, blend=1.0)
        arm["expr_angry"] = ang
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 25)


def build_cutlass_parry(arm):
    """High defensive blade parry/block guard (Right-Click / G while holding Cutlass!)."""
    act, slot = begin_action(arm, "CutlassParry")
    sc = bpy.context.scene
    for i in range(7):
        f = 1 + i * 6  # 1..37
        sc.frame_set(f)
        ph = math.tau * (i / 6.0)
        br = math.sin(ph)
        reset_pose(arm); pb = arm.pose.bones
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.08, -0.18, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.10,  0.18, 0.0))
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, 0.02, -0.11 + 0.008 * br))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (10.0, 0, -18.0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (6.0, 0, 8.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-8.0, 0, 10.0))
        # Cutlass held diagonally across upper chest & brow in high defensive guard!
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-88.0 + 3.0 * br, -18.0, 34.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-82.0, 0, 26.0))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-46.0, -10.0, -24.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-68.0, 0, 0))
        set_hand_grip(arm, "R", 1.0); set_hand_grip(arm, "L", 0.85)
        apply_breeze_cloth(arm, ph, 1.0)
        snap_cutlass_to_right_hand(arm, blade_pitch_deg=-32.0, blade_roll_deg=48.0, blend=1.0)
        arm["expr_angry"] = 0.75
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 37)


# ==================== FLINTLOCK RIFLE COMBAT ====================

def build_rifle_idle(arm):
    """Two-handed hip-ready flintlock rifle stance (cutlass stays safely sheathed on hip!)."""
    act, slot = begin_action(arm, "RifleIdle")
    sc = bpy.context.scene
    for i in range(13):
        f = 1 + i * 6  # 1..73
        sc.frame_set(f)
        ph = math.tau * (i / 12.0)
        br = math.sin(ph)
        reset_pose(arm); pb = arm.pose.bones
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.06, -0.14, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.08,  0.14, 0.0))
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, 0.0, -0.055 + 0.010 * br))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (4.0, 0, -26.0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (2.0 - 2.0 * br, 0, -4.0))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (-2.0, 0, 12.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-2.0, 0, 18.0))
        # Right hand on rifle trigger stock; Left hand supporting barrel forestock forward!
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-28.0 - 2.0 * br, 12.0, 12.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-74.0 + 3.0 * br, 0, 14.0))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-52.0 - 2.0 * br, -10.0, -22.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-64.0 + 3.0 * br, 0, -16.0))
        set_hand_grip(arm, "R", 0.95); set_hand_grip(arm, "L", 0.85)
        apply_breeze_cloth(arm, ph, 1.0)
        arm["expr_angry"] = 0.25
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 73)


def build_rifle_walk(arm):
    """Two-handed armed flintlock rifle walk!"""
    act, slot = begin_action(arm, "RifleWalk")
    sc = bpy.context.scene
    for i in range(17):
        f = 1 + i * 2  # 1..33
        sc.frame_set(f)
        ph = math.tau * (i / 16.0)
        reset_pose(arm); pb = arm.pose.bones
        apply_walk_lower_body(arm, ph, stride=0.25, lift=0.085)
        pb["prop_cutlass"].rotation_quaternion = pb["prop_scabbard"].rotation_quaternion.copy()
        pb["spine_01"].rotation_quaternion = w_quat(arm, "spine_01", (4.0, 1.5 * math.sin(ph), -16.0 - 3.0 * math.cos(ph)))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (2.0, 1.5 * math.sin(ph), -8.0))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (-2.0, 0, 10.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (-2.0, 0, 14.0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-30.0 + 4.0 * math.cos(2.0 * ph), 12.0, 12.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-74.0, 0, 14.0))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-52.0 + 4.0 * math.cos(2.0 * ph), -10.0, -22.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-64.0, 0, -16.0))
        set_hand_grip(arm, "R", 0.95); set_hand_grip(arm, "L", 0.85)
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 33)


def build_rifle_aim(arm):
    """Shouldered flintlock rifle iron-sights ADS stance (Right-Click / G while holding Rifle!)."""
    act, slot = begin_action(arm, "RifleAim")
    sc = bpy.context.scene
    for i in range(9):
        f = 1 + i * 6  # 1..49
        sc.frame_set(f)
        ph = math.tau * (i / 8.0)
        br = math.sin(ph)
        reset_pose(arm); pb = arm.pose.bones
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.07, -0.18, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.09,  0.18, 0.0))
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, 0.0, -0.085 + 0.004 * br))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (6.0, 0, -38.0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (5.0 - 1.0 * br, 0, -6.0))
        pb["neck"].rotation_quaternion     = w_quat(arm, "neck",     (4.0, -6.0, 18.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (6.0, -8.0, 26.0))  # Cheek weld on rifle stock!
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", (-66.0, 32.0, 18.0))
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm",   (-108.0, 0, 22.0))
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", (-78.0, -8.0, -28.0))
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm",   (-68.0, 0, -22.0))
        set_hand_grip(arm, "R", 0.98); set_hand_grip(arm, "L", 0.90)
        apply_breeze_cloth(arm, ph, 0.8)
        arm["expr_angry"] = 0.55
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 49)


def build_rifle_fire(arm):
    """Crisp black-powder rifle shot recoil kickback & fast recovery (18 frames / 0.6s)."""
    act, slot = begin_action(arm, "RifleFire")
    sc = bpy.context.scene
    keys = [
        (1,  0.00,  0, (-66, 32, 18), (-108, 0, 22), (-78, -8, -28), (-68, 0, -22), 0.55),
        (4,  0.04,-14, (-84, 34, 16), (-118, 0, 22), (-96, -8, -26), (-74, 0, -20), 1.00),  # Sharp muzzle kick!
        (10, 0.01, -4, (-70, 32, 18), (-110, 0, 22), (-82, -8, -28), (-69, 0, -22), 0.65),
        (19, 0.00,  0, (-66, 32, 18), (-108, 0, 22), (-78, -8, -28), (-68, 0, -22), 0.55),
    ]
    for (f, py, kick, ru, rf, lu, lf, ang) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.07, -0.18, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.09,  0.18, 0.0))
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, py, -0.085))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (6.0 + kick * 0.4, 0, -38.0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (5.0 + kick * 0.8, 0, -6.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (6.0 + kick * 0.5, -8.0, 26.0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", ru)
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm", rf)
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", lu)
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm", lf)
        set_hand_grip(arm, "R", 1.0); set_hand_grip(arm, "L", 0.90)
        pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (8.0 - kick * 0.8, 0, 0))
        pb["plume_01"].rotation_quaternion       = w_quat(arm, "plume_01",       (-kick * 0.9, 0, 0))
        arm["expr_angry"] = ang
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 19)


def build_rifle_reload(arm):
    """2.13s (64f) black-powder flintlock reload matching RIFLE_RELOAD_TIME := 2.15s!"""
    act, slot = begin_action(arm, "RifleReload")
    sc = bpy.context.scene
    keys = [
        # (f, torso_p, head_p, ru, rf, lu, lf)
        (1,   2, -2, (-28, 12,  12), (-74, 0, 14), (-52, -10, -22), (-64, 0, -16)),  # Ready
        (14, 12, 16, (-18,  8,  18), (-56, 0, 20), (-38, -14, -14), (-78, 0, -12)),  # Lower rifle & reach powder pouch
        (26, 14, 18, (-76, 16,  24), (-84, 0, 24), (-44, -12, -18), (-82, 0, -14)),  # Pour powder & drop lead ball into muzzle
        (38, 10, 14, (-88, 18,  20), (-58, 0, 16), (-44, -12, -18), (-82, 0, -14)),  # Pull ramrod up
        (48, 14, 18, (-52, 12,  22), (-88, 0, 22), (-44, -12, -18), (-82, 0, -14)),  # Ram ball home!
        (56,  6,  4, (-46, 14,  16), (-80, 0, 16), (-50, -10, -20), (-68, 0, -16)),  # Prime pan & lift rifle
        (65,  2, -2, (-28, 12,  12), (-74, 0, 14), (-52, -10, -22), (-64, 0, -16)),  # Ready!
    ]
    for (f, tp, hp, ru, rf, lu, lf) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.06, -0.14, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.08,  0.14, 0.0))
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, 0.0, -0.055))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (4.0, 0, -22.0))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (tp, 0, -4.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (hp, 0, 16.0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", ru)
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm", rf)
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", lu)
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm", lf)
        set_hand_grip(arm, "R", 0.90); set_hand_grip(arm, "L", 0.90)
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 65)


# ==================== SURVIVAL, DAMAGE & EMOTES ====================

def build_heal_bandage(arm):
    """Bandaging left forearm with a quick recovery breath (use_bandage() in combat_ground.gd!)."""
    act, slot = begin_action(arm, "HealBandage")
    sc = bpy.context.scene
    keys = [
        (1,   0,  0, ( -5, -5, -4), (-16, 0,  0), ( -4,   5,   4), (-16, 0,  0)),
        (10, 12, 18, (-46, -8, 28), (-82, 0, 18), (-44,   8, -28), (-78, 0, -14)),
        (18, 14, 20, (-54,-14, 34), (-96, 0, 22), (-46,   8, -26), (-84, 0, -16)),  # Wrap loop 1
        (26, 12, 18, (-42, -6, 26), (-76, 0, 16), (-46,   8, -26), (-82, 0, -14)),  # Wrap loop 2
        (34,  8, 12, (-52,-12, 32), (-92, 0, 20), (-42,   6, -24), (-76, 0, -12)),  # Tie off knot!
        (43,  0,  0, ( -5, -5, -4), (-16, 0,  0), ( -4,   5,   4), (-16, 0,  0)),
    ]
    for (f, tp, hp, ru, rf, lu, lf) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, 0.0, -0.03 if f in (10, 18, 26, 34) else -0.01))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (tp, 0, 0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (hp, 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", ru)
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm", rf)
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", lu)
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm", lf)
        set_hand_grip(arm, "R", 0.85 if tp > 0 else 0.25)
        set_hand_grip(arm, "L", 0.55 if tp > 0 else 0.25)
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 43)


def build_hit_react(arm):
    """Crisp combat stagger reaction when hit by raider blade or musket shot."""
    act, slot = begin_action(arm, "HitReact")
    sc = bpy.context.scene
    keys = [
        (1,  0.00,  0,  0,  0, ( -5, -5, -4), (-16, 0, 0), ( -4,  5,  4), (-16, 0, 0), 0.0),
        (5,  0.09,-18, 16,-14, (-22, 28,-22), (-48, 0, 0), (-18,-26, 18), (-42, 0, 0), 1.0),  # Sharp knockback!
        (11, 0.04, -8,  8, -6, (-14, 14,-10), (-32, 0, 0), (-10,-12, 10), (-28, 0, 0), 0.6),
        (19, 0.00,  0,  0,  0, ( -5, -5, -4), (-16, 0, 0), ( -4,  5,  4), (-16, 0, 0), 0.0),
    ]
    for (f, py, tp, ty, hp, ru, rf, lu, lf, ang) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["pelvis"].location = w_loc(arm, "pelvis", (0.0, py, -0.04 if py > 0.02 else -0.01))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (tp * 0.4, 0, ty * 0.5))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (tp * 0.8, 0, ty * 0.7))
        pb["head"].rotation_quaternion     = w_quat(arm, "head",     (hp, 0, -ty * 0.4))
        pb["jaw"].rotation_quaternion      = w_quat(arm, "jaw",      (-12.0 * ang, 0, 0))
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", ru)
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm", rf)
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", lu)
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm", lf)
        pb["B_coat_tail_01"].rotation_quaternion = w_quat(arm, "B_coat_tail_01", (10.0 - tp * 1.2, 0, 0))
        pb["plume_01"].rotation_quaternion       = w_quat(arm, "plume_01",       (-tp * 1.1, 0, 0))
        arm["expr_angry"] = ang
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 19)


def build_knockdown(arm):
    """Dramatic knee-drop collapse when Captain HP drops to 0 before crew haul-back!"""
    act, slot = begin_action(arm, "Knockdown")
    sc = bpy.context.scene
    keys = [
        # (f, pelv_loc, pelv_rot, sp_rot, hd_rot, ru, rf, lu, lf, fL_loc, fR_loc)
        (1,  (0.0,  0.00, -0.01), (  0, 0,  0), (  0, 0,  0), (  0, 0,  0), ( -5, -5, -4), (-16, 0, 0), ( -4,  5,  4), (-16, 0, 0), (0.02, -0.02, 0), (-0.02,  0.02, 0)),
        (10, (0.0,  0.08, -0.34), ( 14, 0, -8), ( 18, 0, 10), ( 16, 0,  0), (-26, 18,-10), (-64, 0, 0), (-22,-18, 12), (-58, 0, 0), (0.06, -0.10, 0), (-0.06,  0.14, 0)),  # Drop to one knee
        (22, (0.0,  0.24, -0.62), ( 48, 0,-12), ( 24, 0, 12), ( 22, 0, -8), (-54, 14, 12), (-42, 0, 0), (-48,-16,-14), (-38, 0, 0), (0.08, -0.08, 0), (-0.08,  0.22, 0)),  # Hands catch ground
        (38, (0.0,  0.40, -0.74), ( 78, 0,-14), ( 12, 0,  8), ( 14, 0,-18), (-78, 22,  8), (-22, 0, 0), (-70,-24,-12), (-24, 0, 0), (0.08,  0.02, 0), (-0.08,  0.26, 0)),  # Collapsed prone on deck
    ]
    for (f, pl, pr, sr, hr, ru, rf, lu, lf, fL, fR) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["pelvis"].location = w_loc(arm, "pelvis", pl)
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", pr)
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", fL)
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", fR)
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", sr)
        pb["head"].rotation_quaternion     = w_quat(arm, "head", hr)
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", ru)
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm", rf)
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", lu)
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm", lf)
        arm["expr_angry"] = 0.85 if f < 25 else 0.0
        arm["expr_blink"] = 1.0 if f >= 28 else 0.0
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 39)


def build_captain_salute(arm):
    act, slot = begin_action(arm, "CaptainSalute")
    sc = bpy.context.scene
    keys = [
        (1,  0.00,  0.0, ( 0, 0,  0), (  -5, -5, -4), ( -16, 0,  0), ( -4,   5,   4), (-16, 0, 0), 0.15),
        (14, 0.02, -3.0, (-4, 4, -6), ( -82, 18, 20), ( -78, 0, 12), (-14, -10, -14), (-44, 0, 0), 0.75),
        (24, 0.03, -5.0, ( 5, 6, -8), (-118, 22, 26), (-102, 0, 18), (-18, -12, -18), (-56, 0, 0), 1.00),
        (36, 0.03, -4.5, ( 8, 7, -6), (-114, 24, 22), ( -98, 0, 14), (-18, -12, -18), (-56, 0, 0), 1.00),
        (47, 0.01, -2.0, (-2, 3, -3), ( -65, 16, 10), ( -52, 0,  6), (-10,  -6,  -8), (-32, 0, 0), 0.65),
        (61, 0.00,  0.0, ( 0, 0,  0), (  -5, -5, -4), ( -16, 0,  0), ( -4,   5,   4), (-16, 0, 0), 0.15),
    ]
    for (f, sx, tp, hr, ru, rf, lu, lf, smk) in keys:
        sc.frame_set(f); reset_pose(arm); pb = arm.pose.bones
        pb["CTRL_IK_Foot_L"].location = w_loc(arm, "CTRL_IK_Foot_L", ( 0.035, -0.04, 0.0))
        pb["CTRL_IK_Foot_R"].location = w_loc(arm, "CTRL_IK_Foot_R", (-0.035,  0.04, 0.0))
        pb["pelvis"].location = w_loc(arm, "pelvis", (sx, 0.0, -0.018))
        pb["pelvis"].rotation_quaternion = w_quat(arm, "pelvis", (0, -3.0 * (sx / 0.03 if sx else 0), 6.0 * (sx / 0.03 if sx else 0)))
        pb["spine_02"].rotation_quaternion = w_quat(arm, "spine_02", (tp, 2.0, -4.0))
        pb["head"].rotation_quaternion     = w_quat(arm, "head", hr)
        pb["R_upper_arm"].rotation_quaternion = w_quat(arm, "R_upper_arm", ru)
        pb["R_forearm"].rotation_quaternion   = w_quat(arm, "R_forearm", rf)
        pb["L_upper_arm"].rotation_quaternion = w_quat(arm, "L_upper_arm", lu)
        pb["L_forearm"].rotation_quaternion   = w_quat(arm, "L_forearm", lf)
        set_hand_grip(arm, "L", 0.65 if smk > 0.5 else 0.25)
        set_hand_grip(arm, "R", 0.15)
        pb["sash_tail_01"].rotation_quaternion = w_quat(arm, "sash_tail_01", (4.0 + 4.0 * smk, -4.0 * smk, 0))
        pb["plume_01"].rotation_quaternion     = w_quat(arm, "plume_01",     (8.0 * smk, 4.0 * smk, 0))
        arm["expr_smirk"] = smk
        key_all_bones(arm, f)
    finalize_action_and_nla(arm, act, slot, 1, 61)


def build_all_animations():
    arm = bpy.data.objects["ARM_PirateCaptain"]
    sc = bpy.context.scene
    sc.render.fps = 30

    # Clear old actions & NLA tracks cleanly
    if arm.animation_data:
        for tr in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(tr)
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)

    clips = [
        ("Idle",                 build_idle,                   (1, 91), True),
        ("Walk",                 build_walk,                   (1, 31), True),
        ("Run",                  build_run,                    (1, 21), True),
        ("Jump",                 build_jump,                   (1, 37), False),
        ("JumpStart",            build_jump_start,             (1, 13), False),
        ("FallLoop",             build_fall_loop,              (1, 25), True),
        ("Land",                 build_land,                   (1, 17), False),
        ("ClimbUp",              build_climb_up,               (1, 25), True),
        ("HelmSteer",            build_helm_steer,             (1, 81), True),
        ("CannonAim",            build_cannon_aim,             (1, 49), True),
        ("SpyglassScan",         build_spyglass_scan,          (1, 73), True),
        ("LanternIdle",          build_lantern_idle,           (1, 73), True),
        ("LanternWalk",          build_lantern_walk,           (1, 33), True),
        ("Interact",             build_interact,               (1, 33), False),
        ("CutlassDrawIdle",      build_cutlass_idle,           (1, 73), True),
        ("CutlassWalk",          build_cutlass_walk,           (1, 33), True),
        ("CutlassSlash",         build_cutlass_slash,          (1, 25), False),
        ("CutlassSlashBackhand", build_cutlass_slash_backhand, (1, 25), False),
        ("CutlassParry",         build_cutlass_parry,          (1, 37), True),
        ("RifleIdle",            build_rifle_idle,             (1, 73), True),
        ("RifleWalk",            build_rifle_walk,             (1, 33), True),
        ("RifleAim",             build_rifle_aim,              (1, 49), True),
        ("RifleFire",            build_rifle_fire,             (1, 19), False),
        ("RifleReload",          build_rifle_reload,           (1, 65), False),
        ("HealBandage",          build_heal_bandage,           (1, 43), False),
        ("HitReact",             build_hit_react,              (1, 19), False),
        ("Knockdown",            build_knockdown,              (1, 39), False),
        ("CaptainSalute",        build_captain_salute,         (1, 61), False),
    ]

    summary = {}
    for name, fn, (s, e), is_loop in clips:
        fn(arm)
        summary[name] = {"frames": f"{s}..{e}", "loop": is_loop, "duration_s": round((e - s) / 30.0, 2)}

    # Leave Walk active for live Blender playback
    walk_act = bpy.data.actions["Walk"]
    arm.animation_data.action = walk_act
    arm.animation_data.action_slot = walk_act.slots[0]
    sc.frame_start = 1
    sc.frame_end = 32
    sc.frame_set(9)
    bpy.context.view_layer.update()
    return summary
