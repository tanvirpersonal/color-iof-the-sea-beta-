"""
Generates AAA seamlessly tileable PBR texture maps + true OpenGL Tangent-Space Normal Maps
for Pirate Captain V2 (matching media_1798202650315_a20fb0e7.jpg):
  - T_NavyWool_*       (512x512): Distressed midnight-navy heavy twill wool coat + subtle sea-salt dust
  - T_CoatFiligree_*   (1024x1024): Crisp tarnished antique gold baroque acanthus embroidery w/ shadowed outline
  - T_TricornFelt_*    (512x512): Rugged matte weathered leather-felt for tricorne hat (zero plastic shine)
  - T_CrimsonCloth_*   (512x512): Deep wine-burgundy woven sash & forehead bandana with cloth slub folds
  - T_LinenShirt_*     (512x512): Weathered off-white open-weave pirate linen shirt
  - T_LeatherWorn_*    (512x512): Distressed espresso saddle leather w/ worn tan scuffs & fine pores
  - T_CaptainSkin_*    (512x512): Sun-weathered warm pirate skin w/ micro-pores, olive-tan breakup & fine grain
  - T_DarkHair_*       (512x512): Directional wavy dark espresso-chestnut hair & beard strands
  - T_AntiqueBrass_*   (512x512): Hammered aged nautical brass/bronze with dark patina recesses
  - T_WeatheredSteel_* (512x512): Brushed sea-forged cutlass steel with subtle battle scratches
  - T_FeatherPlume_*   (512x512): Deep crimson ostrich plume barb filaments
"""
import os
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = "/home/tanvir/Downloads/color-iof-the-sea-beta--main/tools/captain_textures"
os.makedirs(OUT_DIR, exist_ok=True)


def seamless_fbm(size=512, octaves=5, base_freq=4, seed=42):
    """100% seamlessly tileable periodic fBM using 3x3 periodic grid wrap (zero visible tiling)."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    amp = 0.5
    tot = 0.0
    for o in range(octaves):
        f = base_freq * (2 ** o)
        g = rng.random((f, f), dtype=np.float32)
        g3 = np.tile(g, (3, 3))
        im = Image.fromarray((g3 * 255).astype(np.uint8), mode="L").resize(
            (size * 3, size * 3), Image.Resampling.BICUBIC
        )
        arr = np.asarray(im, dtype=np.float32)[size:size * 2, size:size * 2] / 255.0
        acc += arr * amp
        tot += amp
        amp *= 0.5
    return np.clip(acc / max(tot, 1e-6), 0.0, 1.0)


def height_to_normal(h, strength=2.6):
    """Converts a tileable [0..1] height array into a clean OpenGL (+Y up) tangent-space RGB normal map."""
    h = np.asarray(h, dtype=np.float32)
    # Periodic Sobel gradients (zero seam artifacts!)
    dx = (
        (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 2.0
        + (np.roll(np.roll(h, -1, axis=1), -1, axis=0) - np.roll(np.roll(h, 1, axis=1), -1, axis=0))
        + (np.roll(np.roll(h, -1, axis=1), 1, axis=0) - np.roll(np.roll(h, 1, axis=1), 1, axis=0))
    ) * (strength / 8.0)
    dy = (
        (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 2.0
        + (np.roll(np.roll(h, -1, axis=0), -1, axis=1) - np.roll(np.roll(h, 1, axis=0), -1, axis=1))
        + (np.roll(np.roll(h, -1, axis=0), 1, axis=1) - np.roll(np.roll(h, 1, axis=0), 1, axis=1))
    ) * (strength / 8.0)
    # OpenGL convention: +X right, +Y up (invert image-row dy), +Z out
    nx = -dx
    ny = dy
    nz = np.ones_like(h, dtype=np.float32)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nrm = np.stack([nx * inv_len * 0.5 + 0.5, ny * inv_len * 0.5 + 0.5, nz * inv_len * 0.5 + 0.5], axis=-1)
    return np.clip(nrm, 0.0, 1.0)


def save_rgb(arr, name):
    Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), mode="RGB").save(os.path.join(OUT_DIR, name))


def save_gray(arr, name):
    Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), mode="L").save(os.path.join(OUT_DIR, name))


def make_navy_wool(size=512):
    n_macro = seamless_fbm(size, 4, 3, seed=101)
    n_mid = seamless_fbm(size, 4, 10, seed=103)
    n_micro = seamless_fbm(size, 3, 28, seed=102)
    y, x = np.mgrid[0:size, 0:size]
    # Heavy diagonal naval wool twill weave
    twill = 0.5 + 0.5 * np.sin((x + y) * (math.tau / 4.0)) * (0.65 + 0.35 * np.sin((x - y) * (math.tau / 10.0)))
    dust = np.clip((n_macro - 0.56) * 2.2, 0.0, 1.0) * 0.075

    base = np.zeros((size, size, 3), dtype=np.float32)
    base[..., 0] = 0.036 + 0.022 * n_macro + 0.012 * n_mid + 0.008 * twill + dust * 0.72
    base[..., 1] = 0.048 + 0.026 * n_macro + 0.014 * n_mid + 0.009 * twill + dust * 0.68
    base[..., 2] = 0.070 + 0.035 * n_macro + 0.018 * n_mid + 0.011 * twill + dust * 0.58
    rough = np.clip(0.76 + 0.14 * n_macro - 0.05 * twill + 0.07 * n_micro, 0.62, 0.96)
    height = np.clip(0.35 * twill + 0.35 * n_micro + 0.30 * n_mid, 0.0, 1.0)
    save_rgb(base, "T_NavyWool_BaseColor.png")
    save_gray(rough, "T_NavyWool_Roughness.png")
    save_gray(height, "T_NavyWool_Bump.png")
    save_rgb(height_to_normal(height, 2.2), "T_NavyWool_Normal.png")
    return base, rough, height


def make_gold_filigree_trim(size=1024):
    # High-res wool backing at 1024 for razor-sharp baroque gold scroll borders
    n_macro = seamless_fbm(size, 4, 3, seed=101)
    n_micro = seamless_fbm(size, 3, 28, seed=102)
    y, x = np.mgrid[0:size, 0:size]
    twill = 0.5 + 0.5 * np.sin((x + y) * (math.tau / 5.0))
    wool_base = np.zeros((size, size, 3), dtype=np.float32)
    wool_base[..., 0] = 0.034 + 0.020 * n_macro + 0.008 * twill
    wool_base[..., 1] = 0.045 + 0.024 * n_macro + 0.009 * twill
    wool_base[..., 2] = 0.068 + 0.032 * n_macro + 0.010 * twill
    wool_rough = np.clip(0.80 + 0.12 * n_macro + 0.06 * n_micro, 0.66, 0.96)
    wool_h = np.clip(0.40 * twill + 0.35 * n_micro + 0.25 * n_macro, 0.0, 1.0)

    mask_im = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask_im)

    # Braided outer & inner corded gold trim rails
    draw.rectangle([0, 18, size, 86], fill=248)
    draw.rectangle([0, 108, size, 136], fill=222)
    draw.rectangle([0, size - 86, size, size - 18], fill=248)
    draw.rectangle([0, size - 136, size, size - 108], fill=222)
    # Braided cord notch marks along outer rails
    for bx in range(0, size, 36):
        draw.line([(bx, 18), (bx + 22, 86)], fill=150, width=5)
        draw.line([(bx, size - 86), (bx + 22, size - 18)], fill=150, width=5)

    # Ornate Baroque Acanthus Scroll Filigree (4 seamless repeats)
    reps = 4
    step = size // reps
    cy = size // 2
    for i in range(reps + 1):
        cx = i * step
        for sx in (-1, 1):
            for sy in (-1, 1):
                pts = []
                for k in range(40):
                    t = k / 39.0
                    px = cx + sx * (t * step * 0.47)
                    py = cy + sy * (math.sin(t * math.pi * 1.68) * 215 + (1.0 - t) * 42)
                    pts.append((px, py))
                draw.line(pts, fill=244, width=22, joint="curve")
                ex, ey = pts[-1]
                draw.arc([ex - 38, ey - 38, ex + 38, ey + 38], 0, 310, fill=236, width=15)
                mx, my = pts[17]
                draw.ellipse([mx - 34, my - 17, mx + 34, my + 17], fill=234)
                lx, ly = pts[26]
                draw.ellipse([lx - 24, ly - 32, lx + 24, ly + 32], fill=226)
        # Central fleur-de-lis / diamond medallion
        med = [(cx, cy - 118), (cx + 52, cy), (cx, cy + 118), (cx - 52, cy)]
        draw.polygon(med, fill=248)
        draw.ellipse([cx - 24, cy - 24, cx + 24, cy + 24], fill=55)
        draw.ellipse([cx - 11, cy - 11, cx + 11, cy + 11], fill=255)
        hx = cx + step // 2
        draw.ellipse([hx - 20, cy - 20, hx + 20, cy + 20], fill=246)
        draw.ellipse([hx - 13, cy - 178, hx + 13, cy - 152], fill=232)
        draw.ellipse([hx - 13, cy + 152, hx + 13, cy + 178], fill=232)

    # Dark ambient-occlusion halo right around gold stitching so embroidery pops dramatically!
    ao_halo = np.asarray(mask_im.filter(ImageFilter.GaussianBlur(radius=9.0)), dtype=np.float32) / 255.0
    mask = np.asarray(mask_im.filter(ImageFilter.GaussianBlur(radius=1.8)), dtype=np.float32) / 255.0
    tarnish = seamless_fbm(size, 4, 6, seed=205)
    stitch = 0.5 + 0.5 * np.sin(x * (math.tau / 6.0) + y * (math.tau / 12.0))

    # Rich antique weathered gold (authentic maritime tarnished gold, never neon yellow)
    gold_col = np.zeros((size, size, 3), dtype=np.float32)
    gold_col[..., 0] = 0.52 + 0.28 * tarnish + 0.05 * stitch
    gold_col[..., 1] = 0.38 + 0.21 * tarnish + 0.04 * stitch
    gold_col[..., 2] = 0.16 + 0.10 * tarnish + 0.02 * stitch

    wool_shaded = wool_base * (1.0 - 0.55 * np.clip(ao_halo - mask * 0.7, 0.0, 1.0))[..., None]
    m3 = mask[..., None]
    col = wool_shaded * (1.0 - m3) + gold_col * m3
    metal = np.clip(mask * (0.78 + 0.16 * tarnish), 0.0, 1.0)
    rough = np.clip(wool_rough * (1.0 - mask) + (0.34 + 0.20 * (1.0 - tarnish)) * mask, 0.22, 0.96)
    height = np.clip(wool_h * 0.25 + mask * (0.65 + 0.10 * stitch), 0.0, 1.0)

    save_rgb(col, "T_CoatFiligree_BaseColor.png")
    save_gray(metal, "T_CoatFiligree_Metallic.png")
    save_gray(rough, "T_CoatFiligree_Roughness.png")
    save_gray(height, "T_CoatFiligree_Bump.png")
    save_rgb(height_to_normal(height, 4.2), "T_CoatFiligree_Normal.png")


def make_tricorn_felt(size=512):
    """Rugged matte battered midnight-charcoal leather-felt for Tricorne Hat (zero glossy streaks!)."""
    n1 = seamless_fbm(size, 5, 4, seed=601)
    n2 = seamless_fbm(size, 4, 18, seed=602)
    n3 = seamless_fbm(size, 3, 44, seed=603)
    scuff = np.clip((n1 - 0.48) * 2.1, 0.0, 1.0)

    col = np.zeros((size, size, 3), dtype=np.float32)
    col[..., 0] = 0.042 + 0.055 * scuff + 0.018 * n2
    col[..., 1] = 0.046 + 0.052 * scuff + 0.018 * n2
    col[..., 2] = 0.058 + 0.048 * scuff + 0.020 * n2
    # Matte distressed felt/suede roughness (0.72..0.94 -> eliminates harsh shiny hat reflections!)
    rough = np.clip(0.74 + 0.16 * n1 + 0.08 * n3 - 0.06 * scuff, 0.66, 0.96)
    height = np.clip(0.30 * n1 + 0.40 * n2 + 0.30 * n3, 0.0, 1.0)

    save_rgb(col, "T_TricornFelt_BaseColor.png")
    save_gray(rough, "T_TricornFelt_Roughness.png")
    save_rgb(height_to_normal(height, 2.8), "T_TricornFelt_Normal.png")


def make_worn_leather(size=512):
    n1 = seamless_fbm(size, 5, 4, seed=301)
    n2 = seamless_fbm(size, 4, 20, seed=302)
    n3 = seamless_fbm(size, 3, 48, seed=303)
    y, _ = np.mgrid[0:size, 0:size]
    creases = 0.5 + 0.5 * np.sin(y * (math.tau / 128.0) + n1 * 5.2)
    scuff = np.clip((n1 - 0.46) * 2.3, 0.0, 1.0)

    col = np.zeros((size, size, 3), dtype=np.float32)
    col[..., 0] = 0.14 + 0.16 * scuff + 0.04 * n2 - 0.025 * (1.0 - creases)
    col[..., 1] = 0.088 + 0.105 * scuff + 0.026 * n2 - 0.018 * (1.0 - creases)
    col[..., 2] = 0.058 + 0.065 * scuff + 0.018 * n2 - 0.012 * (1.0 - creases)
    rough = np.clip(0.46 + 0.26 * scuff + 0.10 * (1.0 - creases) + 0.08 * n3, 0.32, 0.88)
    height = np.clip(0.24 * creases + 0.44 * n2 + 0.32 * n3, 0.0, 1.0)

    save_rgb(col, "T_LeatherWorn_BaseColor.png")
    save_gray(rough, "T_LeatherWorn_Roughness.png")
    save_gray(height, "T_LeatherWorn_Bump.png")
    save_rgb(height_to_normal(height, 3.0), "T_LeatherWorn_Normal.png")


def make_crimson_cloth(size=512):
    n1 = seamless_fbm(size, 4, 4, seed=401)
    n2 = seamless_fbm(size, 3, 24, seed=402)
    y, x = np.mgrid[0:size, 0:size]
    weave = 0.5 + 0.25 * np.sin(x * math.tau / 4.0) + 0.25 * np.sin(y * math.tau / 4.0)
    drape = 0.5 + 0.5 * np.sin(y * (math.tau / 64.0) + n1 * 4.0)

    col = np.zeros((size, size, 3), dtype=np.float32)
    col[..., 0] = 0.24 + 0.14 * n1 + 0.04 * drape + 0.02 * weave
    col[..., 1] = 0.036 + 0.026 * n1 + 0.012 * drape + 0.008 * weave
    col[..., 2] = 0.042 + 0.024 * n1 + 0.012 * drape + 0.008 * weave
    rough = np.clip(0.76 + 0.14 * n1 + 0.06 * n2, 0.64, 0.96)
    height = np.clip(0.32 * weave + 0.38 * drape + 0.30 * n2, 0.0, 1.0)

    save_rgb(col, "T_CrimsonCloth_BaseColor.png")
    save_gray(rough, "T_CrimsonCloth_Roughness.png")
    save_gray(height, "T_CrimsonCloth_Bump.png")
    save_rgb(height_to_normal(height, 2.5), "T_CrimsonCloth_Normal.png")


def make_linen_shirt(size=512):
    n1 = seamless_fbm(size, 4, 4, seed=501)
    n2 = seamless_fbm(size, 3, 28, seed=502)
    y, x = np.mgrid[0:size, 0:size]
    weave = 0.5 + 0.25 * np.sin(x * math.tau / 4.0) + 0.25 * np.sin(y * math.tau / 4.0)
    crease = 0.5 + 0.5 * np.sin(x * (math.tau / 85.0) + n1 * 3.5)

    col = np.zeros((size, size, 3), dtype=np.float32)
    col[..., 0] = 0.62 + 0.14 * n1 + 0.04 * crease + 0.025 * weave
    col[..., 1] = 0.55 + 0.13 * n1 + 0.035 * crease + 0.022 * weave
    col[..., 2] = 0.45 + 0.11 * n1 + 0.030 * crease + 0.018 * weave
    rough = np.clip(0.80 + 0.12 * n1 + 0.06 * n2, 0.68, 0.96)
    height = np.clip(0.36 * weave + 0.34 * crease + 0.30 * n2, 0.0, 1.0)

    save_rgb(col, "T_LinenShirt_BaseColor.png")
    save_gray(rough, "T_LinenShirt_Roughness.png")
    save_gray(height, "T_LinenShirt_Bump.png")
    save_rgb(height_to_normal(height, 2.3), "T_LinenShirt_Normal.png")


def make_captain_skin(size=512):
    """Weathered warm tanned pirate skin with realistic micro-pores & organic color variation (zero plastic!)."""
    n_macro = seamless_fbm(size, 4, 3, seed=701)
    n_mid = seamless_fbm(size, 4, 14, seed=702)
    n_pores = seamless_fbm(size, 3, 52, seed=703)
    warmth = np.clip((n_macro - 0.35) * 1.4, 0.0, 1.0)

    col = np.zeros((size, size, 3), dtype=np.float32)
    col[..., 0] = 0.58 + 0.13 * warmth + 0.03 * n_mid - 0.025 * (1.0 - n_pores)
    col[..., 1] = 0.39 + 0.10 * warmth + 0.022 * n_mid - 0.020 * (1.0 - n_pores)
    col[..., 2] = 0.28 + 0.07 * warmth + 0.018 * n_mid - 0.015 * (1.0 - n_pores)
    rough = np.clip(0.56 + 0.14 * n_mid + 0.08 * (1.0 - n_pores), 0.48, 0.80)
    height = np.clip(0.35 * n_mid + 0.65 * n_pores, 0.0, 1.0)

    save_rgb(col, "T_CaptainSkin_BaseColor.png")
    save_gray(rough, "T_CaptainSkin_Roughness.png")
    save_rgb(height_to_normal(height, 1.4), "T_CaptainSkin_Normal.png")


def make_dark_hair(size=512):
    """Directional dark chestnut-espresso wavy hair & beard strands (replaces flat rubber gray!)."""
    n_macro = seamless_fbm(size, 4, 4, seed=801)
    n_fine = seamless_fbm(size, 3, 32, seed=802)
    y, x = np.mgrid[0:size, 0:size]
    wave = np.sin(y * (math.tau / 170.0) + n_macro * 3.0) * 6.0
    strands = 0.5 + 0.32 * np.sin((x + wave) * (math.tau / 7.0)) + 0.18 * np.sin((x + wave * 1.3) * (math.tau / 3.2))
    clump = 0.5 + 0.5 * np.sin((x + wave * 0.6) * (math.tau / 32.0))

    col = np.zeros((size, size, 3), dtype=np.float32)
    # Rich dark espresso-brown with warm highlights (natural dark hair, never chalky gray!)
    col[..., 0] = 0.036 + 0.048 * strands * clump + 0.018 * n_macro
    col[..., 1] = 0.026 + 0.034 * strands * clump + 0.013 * n_macro
    col[..., 2] = 0.022 + 0.026 * strands * clump + 0.010 * n_macro
    rough = np.clip(0.46 + 0.24 * (1.0 - strands) + 0.10 * n_fine, 0.36, 0.84)
    height = np.clip(0.55 * strands + 0.30 * clump + 0.15 * n_fine, 0.0, 1.0)

    save_rgb(col, "T_DarkHair_BaseColor.png")
    save_gray(rough, "T_DarkHair_Roughness.png")
    save_rgb(height_to_normal(height, 3.2), "T_DarkHair_Normal.png")


def make_antique_brass(size=512):
    """Hammered weathered antique bronze-brass for buckles, buttons, piping & sword guard."""
    n1 = seamless_fbm(size, 5, 4, seed=901)
    n2 = seamless_fbm(size, 4, 18, seed=902)
    patina = np.clip((n1 - 0.52) * 2.4, 0.0, 1.0)

    col = np.zeros((size, size, 3), dtype=np.float32)
    col[..., 0] = 0.66 - 0.30 * patina + 0.08 * n2
    col[..., 1] = 0.49 - 0.24 * patina + 0.06 * n2
    col[..., 2] = 0.22 - 0.11 * patina + 0.03 * n2
    rough = np.clip(0.28 + 0.32 * patina + 0.10 * n2, 0.22, 0.72)
    height = np.clip(0.45 * n1 + 0.55 * n2, 0.0, 1.0)

    save_rgb(col, "T_AntiqueBrass_BaseColor.png")
    save_gray(rough, "T_AntiqueBrass_Roughness.png")
    save_rgb(height_to_normal(height, 2.0), "T_AntiqueBrass_Normal.png")


def make_weathered_steel(size=512):
    """Brushed sea-forged cutlass steel with fine longitudinal grain & edge patina."""
    n1 = seamless_fbm(size, 4, 5, seed=951)
    n2 = seamless_fbm(size, 3, 28, seed=952)
    y, x = np.mgrid[0:size, 0:size]
    brush = 0.5 + 0.5 * np.sin(x * (math.tau / 4.5) + n2 * 2.5)

    col = np.zeros((size, size, 3), dtype=np.float32)
    col[..., 0] = 0.58 + 0.18 * n1 + 0.06 * brush
    col[..., 1] = 0.60 + 0.18 * n1 + 0.06 * brush
    col[..., 2] = 0.64 + 0.17 * n1 + 0.06 * brush
    rough = np.clip(0.22 + 0.22 * (1.0 - n1) + 0.08 * (1.0 - brush), 0.16, 0.56)
    height = np.clip(0.45 * brush + 0.35 * n2 + 0.20 * n1, 0.0, 1.0)

    save_rgb(col, "T_WeatheredSteel_BaseColor.png")
    save_gray(rough, "T_WeatheredSteel_Roughness.png")
    save_rgb(height_to_normal(height, 1.8), "T_WeatheredSteel_Normal.png")


def make_feather_plume(size=512):
    """Detailed deep crimson ostrich feather barbs for tricorne plume."""
    n1 = seamless_fbm(size, 4, 4, seed=981)
    y, x = np.mgrid[0:size, 0:size]
    # Diagonal V-shaped feather barbs radiating out from central quill
    dx = np.abs(x - size * 0.5)
    barbs = 0.5 + 0.5 * np.sin((y * 1.15 - dx * 0.72) * (math.tau / 8.0) + n1 * 2.5)
    fine = 0.5 + 0.5 * np.sin((y * 1.15 - dx * 0.72) * (math.tau / 3.2))

    col = np.zeros((size, size, 3), dtype=np.float32)
    col[..., 0] = 0.30 + 0.26 * barbs + 0.08 * n1
    col[..., 1] = 0.038 + 0.042 * barbs + 0.015 * n1
    col[..., 2] = 0.046 + 0.040 * barbs + 0.015 * n1
    height = np.clip(0.55 * barbs + 0.30 * fine + 0.15 * n1, 0.0, 1.0)

    save_rgb(col, "T_FeatherPlume_BaseColor.png")
    save_rgb(height_to_normal(height, 3.6), "T_FeatherPlume_Normal.png")


if __name__ == "__main__":
    make_navy_wool(384)
    make_gold_filigree_trim(1024)
    make_tricorn_felt(384)
    make_worn_leather(384)
    make_crimson_cloth(384)
    make_linen_shirt(384)
    make_captain_skin(384)
    make_dark_hair(384)
    make_antique_brass(256)
    make_weathered_steel(256)
    make_feather_plume(384)
    print("Generated all 11 Pirate Captain V2 PBR + Tangent-Space Normal texture sets in:", OUT_DIR)
