"""
AAA PBR Material Builder for Pirate Captain V2 (Blender 5.3 + glTF 2.0 + Godot 4.8 GL Compatibility).
Every textured material uses true OpenGL Tangent-Space Normal Maps (ShaderNodeNormalMap, Non-Color)
for full 3D relief under both Cycles/EEVEE and Godot 4.8!
"""
import os
import bpy

TEX_DIR = "/home/tanvir/Downloads/color-iof-the-sea-beta--main/tools/captain_textures"


def load_img(filename, colorspace="sRGB"):
    path = os.path.join(TEX_DIR, filename)
    img = bpy.data.images.get(filename)
    if img:
        img.filepath = path
        img.reload()
    else:
        img = bpy.data.images.load(path, check_existing=True)
        img.name = filename
    try:
        img.colorspace_settings.name = colorspace
    except Exception:
        pass
    return img


def make_pbr_mat(name, base_col=None, base_tex=None, rough_val=0.7, rough_tex=None,
                 metal_val=0.0, metal_tex=None, normal_tex=None, normal_str=0.85,
                 coat_val=0.0, coat_rough=0.15, spec_val=0.5, uv_scale=(1.0, 1.0),
                 tint=None):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (520, 0)

    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (180, 0)
    bsdf.inputs["Roughness"].default_value = rough_val
    bsdf.inputs["Metallic"].default_value = metal_val
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = spec_val
    if "Coat Weight" in bsdf.inputs and coat_val > 0.0:
        bsdf.inputs["Coat Weight"].default_value = coat_val
        bsdf.inputs["Coat Roughness"].default_value = coat_rough
    if base_col is not None:
        bsdf.inputs["Base Color"].default_value = (*base_col, 1.0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    vec_out = None
    if uv_scale != (1.0, 1.0):
        tc = nt.nodes.new("ShaderNodeTexCoord")
        tc.location = (-680, 0)
        mp = nt.nodes.new("ShaderNodeMapping")
        mp.location = (-480, 0)
        mp.inputs["Scale"].default_value = (uv_scale[0], uv_scale[1], 1.0)
        nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])
        vec_out = mp.outputs["Vector"]

    def add_tex(fname, cs, y_pos):
        node = nt.nodes.new("ShaderNodeTexImage")
        node.location = (-260, y_pos)
        node.image = load_img(fname, cs)
        if vec_out is not None:
            nt.links.new(vec_out, node.inputs["Vector"])
        return node

    if base_tex:
        t_col = add_tex(base_tex, "sRGB", 240)
        if tint is not None:
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = 'RGBA'
            mix.blend_type = 'MULTIPLY'
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs[7].default_value = (*tint, 1.0)
            mix.location = (-10, 240)
            nt.links.new(t_col.outputs["Color"], mix.inputs[6])
            nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        else:
            nt.links.new(t_col.outputs["Color"], bsdf.inputs["Base Color"])

    if metal_tex:
        t_met = add_tex(metal_tex, "Non-Color", 20)
        nt.links.new(t_met.outputs["Color"], bsdf.inputs["Metallic"])

    if rough_tex:
        t_rgh = add_tex(rough_tex, "Non-Color", -190)
        nt.links.new(t_rgh.outputs["Color"], bsdf.inputs["Roughness"])

    if normal_tex:
        t_nrm = add_tex(normal_tex, "Non-Color", -410)
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.location = (-10, -410)
        nm.space = 'TANGENT'
        nm.inputs["Strength"].default_value = normal_str
        nt.links.new(t_nrm.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])

    return mat


def build_all_materials():
    # 1. Weathered Warm Pirate Skin (textured pores + micro-grain, matte-satin, zero plastic!)
    make_pbr_mat(
        "M_CaptainSkin",
        base_tex="T_CaptainSkin_BaseColor.png",
        rough_tex="T_CaptainSkin_Roughness.png",
        normal_tex="T_CaptainSkin_Normal.png",
        normal_str=0.55,
        spec_val=0.38,
        uv_scale=(2.2, 2.2),
    )
    # 2. Natural Weathered Masculine Lips (rich muted bronze-rose in linear space -> blends organically with tan skin!)
    make_pbr_mat(
        "M_CaptainLips",
        base_col=(0.24, 0.105, 0.085),
        rough_val=0.56,
        spec_val=0.34,
    )
    # 3. Realistic Moist Eyes (warm sclera, deep rich amber-hazel iris matching close-up portrait, glossy pupil)
    make_pbr_mat("M_EyeWhite", base_col=(0.76, 0.72, 0.67), rough_val=0.14, coat_val=0.65, coat_rough=0.05)
    make_pbr_mat("M_EyeHazel", base_col=(0.13, 0.085, 0.032), rough_val=0.10, coat_val=0.90, coat_rough=0.03)
    make_pbr_mat("M_EyePupil", base_col=(0.012, 0.010, 0.010), rough_val=0.06, coat_val=0.95, coat_rough=0.02)
    # 4. Subtle Flush Healed Battle Scar & Ivory Teeth
    make_pbr_mat("M_SkinScar", base_col=(0.26, 0.125, 0.092), rough_val=0.62, spec_val=0.28)
    make_pbr_mat("M_TeethIvory", base_col=(0.82, 0.78, 0.68), rough_val=0.22, coat_val=0.35)

    # 5. Directional Dark Wavy Chestnut-Black Hair & Beard
    make_pbr_mat(
        "M_DarkWavyHair",
        base_tex="T_DarkHair_BaseColor.png",
        rough_tex="T_DarkHair_Roughness.png",
        normal_tex="T_DarkHair_Normal.png",
        normal_str=0.95,
        spec_val=0.36,
        uv_scale=(1.5, 1.5),
    )

    # 6. Matte Battered Midnight-Navy Tricorne Felt/Leather (eliminates glossy plastic streaks!)
    make_pbr_mat(
        "M_TricornLeather",
        base_tex="T_TricornFelt_BaseColor.png",
        rough_tex="T_TricornFelt_Roughness.png",
        normal_tex="T_TricornFelt_Normal.png",
        normal_str=0.85,
        spec_val=0.25,
        uv_scale=(1.8, 1.8),
    )

    # 7. Deep Crimson Barbed Ostrich Plume
    make_pbr_mat(
        "M_CrimsonPlume",
        base_tex="T_FeatherPlume_BaseColor.png",
        rough_val=0.76,
        normal_tex="T_FeatherPlume_Normal.png",
        normal_str=1.05,
        spec_val=0.24,
    )

    # 8. Midnight-Navy Heavy Twill Greatcoat
    make_pbr_mat(
        "M_NavyGreatcoat",
        base_tex="T_NavyWool_BaseColor.png",
        rough_tex="T_NavyWool_Roughness.png",
        normal_tex="T_NavyWool_Normal.png",
        normal_str=0.80,
        spec_val=0.26,
    )

    # 9. Ornate Antique Gold Baroque Filigree Trim (raised metallic scroll embroidery!)
    make_pbr_mat(
        "M_CoatGoldFiligree",
        base_tex="T_CoatFiligree_BaseColor.png",
        metal_tex="T_CoatFiligree_Metallic.png",
        rough_tex="T_CoatFiligree_Roughness.png",
        normal_tex="T_CoatFiligree_Normal.png",
        normal_str=1.15,
        spec_val=0.52,
    )

    # 10. Tarnished Hammered Antique Brass (buckles, buttons, piping, sword guard)
    make_pbr_mat(
        "M_AntiqueGoldTrim",
        base_tex="T_AntiqueBrass_BaseColor.png",
        metal_val=0.86,
        rough_tex="T_AntiqueBrass_Roughness.png",
        normal_tex="T_AntiqueBrass_Normal.png",
        normal_str=0.75,
        uv_scale=(2.0, 2.0),
    )

    # 11. Weathered Off-White Linen Shirt
    make_pbr_mat(
        "M_LinenShirt",
        base_tex="T_LinenShirt_BaseColor.png",
        rough_tex="T_LinenShirt_Roughness.png",
        normal_tex="T_LinenShirt_Normal.png",
        normal_str=0.78,
        spec_val=0.22,
    )

    # 12. Dark Charcoal Tailored Trousers
    make_pbr_mat(
        "M_CharcoalTrousers",
        base_tex="T_NavyWool_BaseColor.png",
        rough_tex="T_NavyWool_Roughness.png",
        normal_tex="T_NavyWool_Normal.png",
        normal_str=0.70,
        spec_val=0.22,
        tint=(0.76, 0.74, 0.72),
    )

    # 13. Deep Wine-Crimson Woven Waist Sash & Forehead Bandana
    make_pbr_mat(
        "M_CrimsonSash",
        base_tex="T_CrimsonCloth_BaseColor.png",
        rough_tex="T_CrimsonCloth_Roughness.png",
        normal_tex="T_CrimsonCloth_Normal.png",
        normal_str=0.85,
        spec_val=0.24,
    )

    # 14. Distressed Espresso Saddle Leather (belts, baldric, boot cuffs, scabbard)
    make_pbr_mat(
        "M_WornLeather",
        base_tex="T_LeatherWorn_BaseColor.png",
        rough_tex="T_LeatherWorn_Roughness.png",
        normal_tex="T_LeatherWorn_Normal.png",
        normal_str=0.92,
        spec_val=0.40,
    )

    # 15. Darker Weather-Stained Pirate Boot Shaft & Foot Leather
    make_pbr_mat(
        "M_DarkBootLeather",
        base_tex="T_LeatherWorn_BaseColor.png",
        rough_tex="T_LeatherWorn_Roughness.png",
        normal_tex="T_LeatherWorn_Normal.png",
        normal_str=0.95,
        spec_val=0.38,
        tint=(0.68, 0.62, 0.58),
    )

    # 16. Brushed Sea-Forged Cutlass Steel
    make_pbr_mat(
        "M_WeatheredSteel",
        base_tex="T_WeatheredSteel_BaseColor.png",
        metal_val=0.92,
        rough_tex="T_WeatheredSteel_Roughness.png",
        normal_tex="T_WeatheredSteel_Normal.png",
        normal_str=0.65,
        uv_scale=(2.0, 4.0),
    )
    return len(bpy.data.materials)
