"""
Generates seamlessly tileable 1024x1024 PBR texture maps strictly matching the user's
uploaded Pirate Captain reference palette (media_1798202650315_a20fb0e7.jpg):
- Deep Midnight Navy / Charcoal Distressed Wool (#0D121B)
- Ornate Antique Tarnished Gold Baroque Filigree Trim (#B69054 on #0D121B)
- Deep Wine-Crimson Woven Cloth Sash & Bandana (#65181C)
- Weathered Off-White Cream Linen Shirt (#C4B39D)
- Distressed Espresso-Brown Saddle Leather (#3B2519 with tan wear #5B3C29)
"""
import os
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = "/home/tanvir/Downloads/color-iof-the-sea-beta--main/tools/captain_textures"
os.makedirs(OUT_DIR, exist_ok=True)


def seamless_fbm(size=1024, octaves=5, base_freq=4, seed=42):
    """100% seamlessly tileable periodic fBM using FFT / toroidal periodic grids (zero visible tiling!)."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    amp = 0.5
    tot = 0.0
    for o in range(octaves):
        f = base_freq * (2 ** o)
        # Periodic bilinear/bicubic wrap via padded grid
        g = rng.random((f, f), dtype=np.float32)
        # Tile 3x3 and crop center after smooth resize for perfect wrap continuity!
        g3 = np.tile(g, (3, 3))
        im = Image.fromarray((g3 * 255).astype(np.uint8), mode="L").resize((size * 3, size * 3), Image.Resampling.BICUBIC)
        arr = np.asarray(im, dtype=np.float32)[size:size * 2, size:size * 2] / 255.0
        acc += arr * amp
        tot += amp
        amp *= 0.5
    return np.clip(acc / max(tot, 1e-6), 0.0, 1.0)


def save_rgb(arr, name):
    Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), mode="RGB").save(os.path.join(OUT_DIR, name))


def save_gray(arr, name):
    Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), mode="L").save(os.path.join(OUT_DIR, name))


def make_navy_wool(size=1024):
    n_macro = seamless_fbm(size, 4, 3, seed=101)
    n_micro = seamless_fbm(size, 3, 24, seed=102)
    y, x = np.mgrid[0:size, 0:size]
    weave = 0.5 + 0.5 * np.sin((x + y) * (math.tau / 4.0)) * np.sin((x - y) * (math.tau / 8.0))
    dust = np.clip((n_macro - 0.58) * 2.0, 0.0, 1.0) * 0.08

    # True deep midnight charcoal-navy matching reference Color Palette swatch #1 (#0E131D)
    base = np.zeros((size, size, 3), dtype=np.float32)
    base[..., 0] = 0.042 + 0.024 * n_macro + 0.008 * weave + dust * 0.70
    base[..., 1] = 0.052 + 0.028 * n_macro + 0.008 * weave + dust * 0.65
    base[..., 2] = 0.074 + 0.036 * n_macro + 0.010 * weave + dust * 0.55
    rough = np.clip(0.76 + 0.16 * n_macro - 0.04 * weave + 0.06 * n_micro, 0.58, 0.96)
    bump = np.clip(0.45 + 0.25 * weave + 0.20 * n_micro + 0.10 * n_macro, 0.0, 1.0)
    save_rgb(base, "T_NavyWool_BaseColor.png")
    save_gray(rough, "T_NavyWool_Roughness.png")
    save_gray(bump, "T_NavyWool_Bump.png")
    return base, rough, bump


def make_gold_filigree_trim(wool_base, wool_rough, wool_bump, size=1024):
    mask_im = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask_im)

    # Outer & inner gold braided piping rails
    draw.rectangle([0, 22, size, 90], fill=245)
    draw.rectangle([0, 114, size, 140], fill=215)
    draw.rectangle([0, size - 90, size, size - 22], fill=245)
    draw.rectangle([0, size - 140, size, size - 114], fill=215)

    # Ornate Baroque Acanthus Scroll Filigree (4 repeats per tile)
    reps = 4
    step = size // reps
    cy = size // 2
    for i in range(reps + 1):
        cx = i * step
        for sx in (-1, 1):
            for sy in (-1, 1):
                pts = []
                for k in range(36):
                    t = k / 35.0
                    px = cx + sx * (t * step * 0.46)
                    py = cy + sy * (math.sin(t * math.pi * 1.65) * 205 + (1.0 - t) * 38)
                    pts.append((px, py))
                draw.line(pts, fill=238, width=20, joint="curve")
                ex, ey = pts[-1]
                draw.arc([ex - 36, ey - 36, ex + 36, ey + 36], 0, 300, fill=232, width=14)
                mx, my = pts[16]
                draw.ellipse([mx - 32, my - 16, mx + 32, my + 16], fill=228)
                lx, ly = pts[24]
                draw.ellipse([lx - 22, ly - 30, lx + 22, ly + 30], fill=222)
        med = [(cx, cy - 105), (cx + 48, cy), (cx, cy + 105), (cx - 48, cy)]
        draw.polygon(med, fill=242)
        draw.ellipse([cx - 22, cy - 22, cx + 22, cy + 22], fill=60)
        draw.ellipse([cx - 10, cy - 10, cx + 10, cy + 10], fill=255)
        hx = cx + step // 2
        draw.ellipse([hx - 18, cy - 18, hx + 18, cy + 18], fill=242)
        draw.ellipse([hx - 12, cy - 170, hx + 12, cy - 146], fill=225)
        draw.ellipse([hx - 12, cy + 146, hx + 12, cy + 170], fill=225)

    mask = np.asarray(mask_im.filter(ImageFilter.GaussianBlur(radius=2.0)), dtype=np.float32) / 255.0
    tarnish = seamless_fbm(size, 4, 6, seed=205)
    # Antique weathered gold (muted bronze-gold matching reference #A9834D, not bright toy yellow)
    gold_col = np.zeros((size, size, 3), dtype=np.float32)
    gold_col[..., 0] = 0.54 + 0.24 * tarnish
    gold_col[..., 1] = 0.40 + 0.19 * tarnish
    gold_col[..., 2] = 0.18 + 0.10 * tarnish

    m3 = mask[..., None]
    col = wool_base * (1.0 - m3) + gold_col * m3
    metal = np.clip(mask * (0.76 + 0.16 * tarnish), 0.0, 1.0)
    rough = np.clip(wool_rough * (1.0 - mask) + (0.36 + 0.18 * (1.0 - tarnish)) * mask, 0.24, 0.95)
    bump = np.clip(wool_bump * 0.42 + mask * 0.58, 0.0, 1.0)

    save_rgb(col, "T_CoatFiligree_BaseColor.png")
    save_gray(metal, "T_CoatFiligree_Metallic.png")
    save_gray(rough, "T_CoatFiligree_Roughness.png")
    save_gray(bump, "T_CoatFiligree_Bump.png")


def make_worn_leather(size=1024):
    n1 = seamless_fbm(size, 5, 4, seed=301)
    n2 = seamless_fbm(size, 4, 24, seed=302)
    y, _ = np.mgrid[0:size, 0:size]
    # Subtle soft leather creases (much gentler & more organic than harsh ribs!)
    creases = 0.5 + 0.5 * np.sin(y * (math.tau / 256.0) + n1 * 5.0)
    scuff = np.clip((n1 - 0.50) * 2.2, 0.0, 1.0)

    col = np.zeros((size, size, 3), dtype=np.float32)
    col[..., 0] = 0.15 + 0.13 * scuff + 0.04 * n2 - 0.025 * (1.0 - creases)
    col[..., 1] = 0.095 + 0.085 * scuff + 0.025 * n2 - 0.018 * (1.0 - creases)
    col[..., 2] = 0.065 + 0.055 * scuff + 0.018 * n2 - 0.012 * (1.0 - creases)
    rough = np.clip(0.45 + 0.25 * scuff + 0.10 * (1.0 - creases) + 0.08 * n2, 0.30, 0.88)
    bump = np.clip(0.42 + 0.18 * creases + 0.38 * n2, 0.0, 1.0)

    save_rgb(col, "T_LeatherWorn_BaseColor.png")
    save_gray(rough, "T_LeatherWorn_Roughness.png")
    save_gray(bump, "T_LeatherWorn_Bump.png")


def make_crimson_cloth(size=1024):
    n1 = seamless_fbm(size, 4, 4, seed=401)
    n2 = seamless_fbm(size, 3, 28, seed=402)
    y, x = np.mgrid[0:size, 0:size]
    weave = 0.5 + 0.25 * np.sin(x * math.tau / 4.0) + 0.25 * np.sin(y * math.tau / 4.0)

    # Rich deep wine-burgundy matching reference swatch #2 (#6B1D20)
    col = np.zeros((size, size, 3), dtype=np.float32)
    col[..., 0] = 0.26 + 0.12 * n1 + 0.025 * weave
    col[..., 1] = 0.042 + 0.028 * n1 + 0.010 * weave
    col[..., 2] = 0.048 + 0.026 * n1 + 0.010 * weave
    rough = np.clip(0.76 + 0.16 * n1 + 0.06 * n2, 0.64, 0.96)
    bump = np.clip(0.38 + 0.32 * weave + 0.30 * n2, 0.0, 1.0)

    save_rgb(col, "T_CrimsonCloth_BaseColor.png")
    save_gray(rough, "T_CrimsonCloth_Roughness.png")
    save_gray(bump, "T_CrimsonCloth_Bump.png")


def make_linen_shirt(size=1024):
    n1 = seamless_fbm(size, 4, 4, seed=501)
    n2 = seamless_fbm(size, 3, 32, seed=502)
    y, x = np.mgrid[0:size, 0:size]
    weave = 0.5 + 0.25 * np.sin(x * math.tau / 5.0) + 0.25 * np.sin(y * math.tau / 5.0)

    col = np.zeros((size, size, 3), dtype=np.float32)
    col[..., 0] = 0.66 + 0.13 * n1 + 0.03 * weave
    col[..., 1] = 0.59 + 0.12 * n1 + 0.03 * weave
    col[..., 2] = 0.49 + 0.10 * n1 + 0.02 * weave
    rough = np.clip(0.80 + 0.14 * n1 + 0.05 * n2, 0.68, 0.96)
    bump = np.clip(0.38 + 0.32 * weave + 0.30 * n2, 0.0, 1.0)

    save_rgb(col, "T_LinenShirt_BaseColor.png")
    save_gray(rough, "T_LinenShirt_Roughness.png")
    save_gray(bump, "T_LinenShirt_Bump.png")


if __name__ == "__main__":
    wb, wr, wbu = make_navy_wool(1024)
    make_gold_filigree_trim(wb, wr, wbu, 1024)
    make_worn_leather(1024)
    make_crimson_cloth(1024)
    make_linen_shirt(1024)
    print("Regenerated seamless PBR textures in:", OUT_DIR)
