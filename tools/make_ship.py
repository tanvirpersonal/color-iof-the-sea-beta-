# Builds a realistic 18th-century pirate brigantine/frigate and exports models/pirate_ship.glb.
#   Headless:  blender -b -P tools/make_ship.py
#   Live MCP:  import/run inside Blender; builds live stages + billowing preview sails & PBR shaders.
# Coordinates match scripts/ship_model.gd (Godot Y-up, bow toward -Z) and convert to Blender Z-up.
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

_here = globals().get("__file__") or os.path.join(os.getcwd(), "tools", "make_ship.py")
PROJECT = os.path.dirname(os.path.dirname(os.path.abspath(_here)))
OUT = os.path.join(PROJECT, "models", "pirate_ship.glb")
COLL = "PirateShip"
SAIL_COLL = "PirateShipSails"

# Exact hull envelope shared with scripts/ship_model.gd & scripts/wake.gd
STATIONS = [
    [-9.0, 0.05, 3.1, 1.0], [-7.5, 1.3, 2.75, -0.5], [-5.5, 2.3, 2.35, -1.2], [-2.5, 2.75, 1.95, -1.4],
    [1.0, 2.8, 1.95, -1.4], [4.0, 2.65, 2.5, -1.2], [6.0, 2.4, 3.2, -0.6], [7.0, 2.1, 3.6, 0.2]]
# (z, total height, max yard width) — matches ship_model.gd _build_masts()
MASTS = [(-3.6, 15.5, 7.4), (1.8, 18.0, 8.4), (6.3, 12.5, 4.6)]
TIERS = [(0.55, 1.0, 0.22), (0.77, 0.76, 0.17), (0.96, 0.54, 0.14)]
QDECK = 4.12
WALL = 0.14
GUNS_Z = [-5.2, -1.3, 0.5]

# Physically-plausible PBR palette (sRGB albedo/F0, base roughness, metallic)
PALETTE = {
    "hull":       ((0.29, 0.16, 0.075), 0.72, 0.0),
    "timber":     ((0.22, 0.12, 0.055), 0.76, 0.0),
    "deck":       ((0.48, 0.35, 0.20),  0.78, 0.0),
    "spar":       ((0.35, 0.21, 0.095), 0.68, 0.0),
    "gold":       ((0.86, 0.66, 0.28),  0.30, 1.0),   # aged brass/gilt F0
    "iron":       ((0.24, 0.24, 0.26),  0.52, 1.0),   # forged wrought iron
    "rope":       ((0.42, 0.32, 0.18),  0.92, 0.0),
    "glow":       ((1.00, 0.66, 0.26),  0.35, 0.0),
    "bone":       ((0.82, 0.77, 0.65),  0.72, 0.0),
    "paper":      ((0.78, 0.68, 0.48),  0.88, 0.0),
    "red":        ((0.48, 0.075, 0.05), 0.68, 0.0),   # ochre/crimson gunport & bandana red
    "dark":       ((0.03, 0.025, 0.022), 0.90, 0.0),
    "sail_cloth": ((0.80, 0.73, 0.58),  0.90, 0.0),
    "flag_cloth": ((0.06, 0.06, 0.065), 0.90, 0.0),
}
TEMPLATE_MATS = {
    "iron": "iron", "bore": "dark", "wood": "timber",
    "wood_light": "deck", "gold": "gold", "rope": "rope",
}

C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # Godot (X, Y, Z) -> Blender (X, -Z, Y)
C4 = C.to_4x4()
UP = Vector((0, 1, 0))
I3 = Matrix.Identity(3)


# ---------- hull mathematics ----------
def cubic(b, c, a, d, t):
    return 0.5 * ((b * 2.0) + (-a + c) * t
                  + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t
                  + (-a + 3.0 * b - 3.0 * c + d) * t ** 3)

def smoothstep(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)

def shape(z):
    z_clamped = min(max(z, -9.0), 7.0)
    i = 0
    while i < len(STATIONS) - 2 and z_clamped > STATIONS[i + 1][0]:
        i += 1
    a = STATIONS[max(i - 1, 0)]
    b = STATIONS[i]
    c = STATIONS[i + 1]
    d = STATIONS[min(i + 2, len(STATIONS) - 1)]
    t = min(max((z_clamped - b[0]) / (c[0] - b[0]), 0.0), 1.0)
    return tuple(cubic(b[k], c[k], a[k], d[k], t) for k in (1, 2, 3))

def stern_rake(z, s):
    """Subtle transom rake at the stern counter"""
    if z < 6.4:
        return 0.0
    w = smoothstep(6.4, 7.0, z)
    return w * (0.24 * smoothstep(0.35, 1.0, s) - 0.06 * (1.0 - s))

def side_pt(z, s, side):
    hx, ry, ky = shape(z)
    s = min(max(s, 0.0), 1.0)
    # Realistic fuller bilge + classic 18th-century tumblehome near the sheer
    tumble = 1.0 - 0.13 * smoothstep(0.66, 1.0, s)
    x = hx * (math.sin(s * math.pi / 2.0) ** 0.52) * tumble
    y = ky + (ry - ky) * (s ** 1.33)
    return Vector((side * x, y, z + stern_rake(z, s)))

def deck_y(z, x=0.0):
    hx = max(shape(z)[0], 0.3)
    camber = 0.045 * max(0.0, 1.0 - (x / hx) ** 2)
    return shape(z)[1] - 0.7 + camber

def s_at_y(z, y):
    _, ry, ky = shape(z)
    return min(max((y - ky) / max(ry - ky, 1e-4), 0.0), 1.0) ** (1.0 / 1.33)

def inner_pt(z, s, side):
    p = side_pt(z, s, side)
    return Vector((side * max(0.0, abs(p.x) - WALL), p.y, p.z))

def hull_frame(z, s, side):
    e = 0.015
    z0, z1 = max(-8.98, z - e), min(6.98, z + e)
    s0, s1 = max(0.005, s - e), min(0.995, s + e)
    dz = side_pt(z1, s, side) - side_pt(z0, s, side)
    ds = side_pt(z, s1, side) - side_pt(z, s0, side)
    n = dz.cross(ds).normalized()
    if n.x * side < 0:
        n = -n
    up = (ds - n * ds.dot(n)).normalized()
    return side_pt(z, s, side), Matrix((n, up, n.cross(up))).transposed()

def basis_y(direction):
    y = Vector(direction).normalized()
    ref = Vector((1, 0, 0)) if abs(y.x) < 0.9 else Vector((0, 0, 1))
    x = ref.cross(y).normalized()
    return Matrix((x, y, x.cross(y))).transposed()

def rot(x=0.0, y=0.0, z=0.0):
    return Matrix.Rotation(y, 3, 'Y') @ Matrix.Rotation(x, 3, 'X') @ Matrix.Rotation(z, 3, 'Z')


# ---------- procedural PBR materials (live Blender look-dev + clean glTF fallback) ----------
def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

def _clear_extra_nodes(nt):
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    out = next((n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"), None)
    for n in list(nt.nodes):
        if n not in (bsdf, out):
            nt.nodes.remove(n)
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    if out is None:
        out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return bsdf, out

def material(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    rgb, rough, metal = PALETTE[name]
    lin = tuple(srgb_to_linear(c) for c in rgb)
    if not m.node_tree:
        m.use_nodes = True
    nt = m.node_tree
    bsdf, _ = _clear_extra_nodes(nt)
    bsdf.inputs["Base Color"].default_value = (*lin, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    m.diffuse_color = (*lin, 1.0)
    m.roughness, m.metallic = rough, metal

    if name == "glow":
        bsdf.inputs["Emission Color"].default_value = (*lin, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 4.5
        return m

    # Procedural wood grain + plank seams + bump for realistic Blender viewport rendering
    if name in ("hull", "deck", "timber", "spar"):
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping")
        scale = (2.2, 16.0, 2.2) if name == "deck" else ((1.6, 1.6, 14.0) if name == "spar" else (1.5, 1.5, 10.0))
        mp.inputs["Scale"].default_value = scale
        nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])

        wave = nt.nodes.new("ShaderNodeTexWave")
        wave.wave_type = "BANDS"
        wave.bands_direction = "X" if name == "deck" else "Z"
        wave.inputs["Scale"].default_value = 3.2 if name in ("hull", "deck") else 5.0
        wave.inputs["Distortion"].default_value = 3.5
        wave.inputs["Detail"].default_value = 6.0
        nt.links.new(mp.outputs["Vector"], wave.inputs["Vector"])

        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 18.0
        noise.inputs["Detail"].default_value = 8.0
        noise.inputs["Roughness"].default_value = 0.65
        nt.links.new(mp.outputs["Vector"], noise.inputs["Vector"])

        ramp = nt.nodes.new("ShaderNodeValToRGB")
        dark_lin = tuple(c * 0.52 for c in lin)
        light_lin = tuple(min(1.0, c * 1.28) for c in lin)
        ramp.color_ramp.elements[0].position = 0.18
        ramp.color_ramp.elements[0].color = (*dark_lin, 1.0)
        ramp.color_ramp.elements[1].position = 0.85
        ramp.color_ramp.elements[1].color = (*light_lin, 1.0)
        nt.links.new(wave.outputs["Fac"], ramp.inputs["Fac"])

        col_out = ramp.outputs["Color"]
        if name == "hull":
            # Black gun-strake (UV.y 0.72..0.89) and dark tarred lower hull below waterline (UV.y < 0.34)
            sep = nt.nodes.new("ShaderNodeSeparateXYZ")
            nt.links.new(tc.outputs["UV"], sep.inputs["Vector"])

            tar_ramp = nt.nodes.new("ShaderNodeValToRGB")
            tar_ramp.color_ramp.elements[0].position = 0.24
            tar_ramp.color_ramp.elements[0].color = (1, 1, 1, 1)
            tar_ramp.color_ramp.elements[1].position = 0.40
            tar_ramp.color_ramp.elements[1].color = (0, 0, 0, 1)
            nt.links.new(sep.outputs["Y"], tar_ramp.inputs["Fac"])

            mix_tar = nt.nodes.new("ShaderNodeMix")
            mix_tar.data_type = "RGBA"
            mix_tar.inputs[6].default_value = (*lin, 1.0)
            nt.links.new(tar_ramp.outputs["Color"], mix_tar.inputs["Factor"])
            nt.links.new(col_out, mix_tar.inputs[6])
            mix_tar.inputs[7].default_value = (0.014, 0.016, 0.014, 1.0)

            band_ramp = nt.nodes.new("ShaderNodeValToRGB")
            e0 = band_ramp.color_ramp.elements[0]
            e1 = band_ramp.color_ramp.elements[1]
            e0.position, e0.color = 0.72, (0, 0, 0, 1)
            e1.position, e1.color = 0.74, (1, 1, 1, 1)
            e2 = band_ramp.color_ramp.elements.new(0.87)
            e2.color = (1, 1, 1, 1)
            e3 = band_ramp.color_ramp.elements.new(0.89)
            e3.color = (0, 0, 0, 1)
            nt.links.new(sep.outputs["Y"], band_ramp.inputs["Fac"])

            mix_band = nt.nodes.new("ShaderNodeMix")
            mix_band.data_type = "RGBA"
            nt.links.new(band_ramp.outputs["Color"], mix_band.inputs["Factor"])
            nt.links.new(mix_tar.outputs[2], mix_band.inputs[6])
            mix_band.inputs[7].default_value = (0.012, 0.011, 0.011, 1.0)
            col_out = mix_band.outputs[2]

        nt.links.new(col_out, bsdf.inputs["Base Color"])

        r_map = nt.nodes.new("ShaderNodeMapRange")
        r_map.inputs["To Min"].default_value = max(0.35, rough - 0.14)
        r_map.inputs["To Max"].default_value = min(0.95, rough + 0.12)
        nt.links.new(noise.outputs["Fac"], r_map.inputs["Value"])
        nt.links.new(r_map.outputs["Result"], bsdf.inputs["Roughness"])

        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.22
        bump.inputs["Distance"].default_value = 0.04
        nt.links.new(wave.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    elif name in ("iron", "gold"):
        tc = nt.nodes.new("ShaderNodeTexCoord")
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 14.0
        noise.inputs["Detail"].default_value = 6.0
        nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
        r_map = nt.nodes.new("ShaderNodeMapRange")
        r_map.inputs["To Min"].default_value = max(0.18, rough - 0.12)
        r_map.inputs["To Max"].default_value = min(0.78, rough + 0.16)
        nt.links.new(noise.outputs["Fac"], r_map.inputs["Value"])
        nt.links.new(r_map.outputs["Result"], bsdf.inputs["Roughness"])
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.08 if name == "gold" else 0.16
        bump.inputs["Distance"].default_value = 0.02
        nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    elif name in ("sail_cloth", "rope"):
        if "Sheen Weight" in bsdf.inputs:
            bsdf.inputs["Sheen Weight"].default_value = 0.45
        tc = nt.nodes.new("ShaderNodeTexCoord")
        wave = nt.nodes.new("ShaderNodeTexWave")
        wave.bands_direction = "X"
        wave.inputs["Scale"].default_value = 9.0 if name == "sail_cloth" else 35.0
        wave.inputs["Distortion"].default_value = 0.12 if name == "sail_cloth" else 1.1
        nt.links.new(tc.outputs["UV"], wave.inputs["Vector"])

        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 7.5
        noise.inputs["Detail"].default_value = 6.0
        noise.inputs["Roughness"].default_value = 0.65
        nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])

        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.04
        ramp.color_ramp.elements[0].color = (*(c * 0.72 for c in lin), 1.0)
        ramp.color_ramp.elements[1].position = 0.22
        ramp.color_ramp.elements[1].color = (*lin, 1.0)
        nt.links.new(wave.outputs["Fac"], ramp.inputs["Fac"])

        stain = nt.nodes.new("ShaderNodeValToRGB")
        stain.color_ramp.elements[0].position = 0.25
        stain.color_ramp.elements[0].color = (*(c * 0.80 for c in lin), 1.0)
        stain.color_ramp.elements[1].position = 0.78
        stain.color_ramp.elements[1].color = (*(min(1.0, c * 1.06) for c in lin), 1.0)
        nt.links.new(noise.outputs["Fac"], stain.inputs["Fac"])

        mix_c = nt.nodes.new("ShaderNodeMix")
        mix_c.data_type = "RGBA"
        mix_c.blend_type = "MULTIPLY"
        mix_c.inputs["Factor"].default_value = 0.45
        nt.links.new(ramp.outputs["Color"], mix_c.inputs[6])
        nt.links.new(stain.outputs["Color"], mix_c.inputs[7])
        nt.links.new(mix_c.outputs[2], bsdf.inputs["Base Color"])

        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.12
        bump.inputs["Distance"].default_value = 0.015
        nt.links.new(wave.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    return m


# ---------- clean manifold-friendly mesh builder ----------
class Part:
    def __init__(self, name, origin=(0, 0, 0), coll=COLL):
        self.name, self.origin, self.coll = name, Vector(origin), coll
        self.verts, self.faces, self.fmat, self.fuv, self.fsmooth, self.mats = [], [], [], [], [], []

    def vert(self, p):
        self.verts.append(C @ (Vector(p) - self.origin))
        return len(self.verts) - 1

    def face(self, idx, mat, smooth=False, uv=None):
        # Drop consecutive duplicate indices to prevent degenerate zero-length edges
        clean = []
        for k in idx:
            if not clean or clean[-1] != k:
                clean.append(k)
        if len(clean) > 1 and clean[0] == clean[-1]:
            clean.pop()
        if len(clean) < 3 or len(set(clean)) < 3:
            return
        if mat not in self.mats:
            self.mats.append(mat)
        self.faces.append(tuple(clean))
        self.fmat.append(self.mats.index(mat))
        self.fsmooth.append(smooth)
        self.fuv.append(uv if (uv and len(uv) == len(clean)) else None)

    def poly(self, pts, mat, smooth=False, uv=None):
        self.face([self.vert(p) for p in pts], mat, smooth, uv)

    def cap_ring(self, ring_ids, mat, reverse=False, smooth=False):
        """Triangle-fan cap so cylinder/lathe ends have zero n-gons"""
        ids = list(reversed(ring_ids)) if reverse else list(ring_ids)
        if len(ids) == 3:
            self.face(ids, mat, smooth)
        elif len(ids) == 4:
            self.face(ids, mat, smooth)
        elif len(ids) > 4:
            center = sum((self.verts[i] for i in ids), Vector()) / len(ids)
            self.verts.append(center)
            cid = len(self.verts) - 1
            for k in range(len(ids)):
                self.face([ids[k], ids[(k + 1) % len(ids)], cid], mat, smooth)

    def grid(self, rows, mat, smooth=True, uvs=None, close=False, close_rows=False):
        ids = [[self.vert(p) for p in row] for row in rows]
        nr = len(rows)
        nc = len(rows[0])
        rmax = nr if close_rows else nr - 1
        cmax = nc if close else nc - 1
        for i in range(rmax):
            i2 = (i + 1) % nr
            for j in range(cmax):
                j2 = (j + 1) % nc
                q = [ids[i][j], ids[i][j2], ids[i2][j2], ids[i2][j]]
                uv = [uvs[i][j], uvs[i][j2], uvs[i2][j2], uvs[i2][j]] if uvs else None
                self.face(q, mat, smooth, uv)
        return ids

    def box(self, size, center, mat, basis=I3):
        c, b = Vector(center), Matrix(basis)
        hx, hy, hz = (v / 2.0 for v in size)
        v = [self.vert(c + b @ Vector((x, y, z))) for x in (-hx, hx) for y in (-hy, hy) for z in (-hz, hz)]
        for f in [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]:
            self.face([v[i] for i in f], mat)

    def tube(self, pts, radius, mat, sides=8, caps=True, smooth=True, rect=None):
        pts = [Vector(p) for p in pts]
        radii = radius if isinstance(radius, (list, tuple)) else [radius] * len(pts)
        rings, a = [], None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if a is not None:
                a = a - d * a.dot(d)
            if a is None or a.length < 1e-4:
                a = d.cross(UP if abs(d.y) < 0.95 else Vector((1, 0, 0)))
            a = a.normalized()
            b = a.cross(d).normalized()
            if rect:
                w, h = rect
                ring = [p + a * (w / 2 * sx) + b * (h / 2 * sy) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            else:
                r = radii[min(i, len(radii) - 1)]
                ring = [p + (a * math.cos(math.tau * k / sides) + b * math.sin(math.tau * k / sides)) * r
                        for k in range(sides)]
            rings.append(ring)
        ids = self.grid(rings, mat, smooth and not rect, close=True)
        if caps:
            self.cap_ring(ids[0], mat, reverse=True)
            self.cap_ring(ids[-1], mat, reverse=False)

    def beam(self, a, b, r, mat, r2=None, sides=8, caps=True):
        self.tube([a, b], [r, r if r2 is None else r2], mat, sides, caps)

    def rope_sag(self, a, b, r, mat, sag=0.18, segs=8, sides=5):
        """Realistic catenary rope curve between two points"""
        a, b = Vector(a), Vector(b)
        pts = [a.lerp(b, i / segs) - Vector((0, sag * math.sin(math.pi * i / segs), 0)) for i in range(segs + 1)]
        self.tube(pts, r, mat, sides=sides, caps=True)

    def lathe(self, profile, base, mat, segs=12, basis=I3, smooth=True):
        base, b = Vector(base), Matrix(basis)
        ring_ids = []
        for r, h in profile:
            if r < 1e-5:
                ring_ids.append([self.vert(base + b @ Vector((0, h, 0)))])
            else:
                ring_ids.append([self.vert(base + b @ Vector((
                    r * math.cos(math.tau * k / segs), h, -r * math.sin(math.tau * k / segs))))
                    for k in range(segs)])
        for i in range(len(ring_ids) - 1):
            lo, hi = ring_ids[i], ring_ids[i + 1]
            if len(lo) == 1 and len(hi) == 1:
                continue
            for k in range(segs):
                n = (k + 1) % segs
                if len(lo) == 1:
                    self.face([lo[0], hi[k], hi[n]], mat, smooth)
                elif len(hi) == 1:
                    self.face([lo[k], lo[n], hi[0]], mat, smooth)
                else:
                    self.face([lo[k], lo[n], hi[n], hi[k]], mat, smooth)
        if len(ring_ids[0]) > 1:
            self.cap_ring(ring_ids[0], mat, reverse=True)
        if len(ring_ids[-1]) > 1:
            self.cap_ring(ring_ids[-1], mat, reverse=False)

    def sphere(self, center, radius, mat, segs=12, rings=8, basis=I3):
        prof = [(radius * math.sin(math.pi * i / rings), -radius * math.cos(math.pi * i / rings))
                for i in range(rings + 1)]
        self.lathe(prof, center, mat, segs, basis)

    def torus(self, center, R, r, mat, segs=24, sides=6, basis=I3):
        """Closed watertight manifold torus with zero duplicate seam rings"""
        c, b = Vector(center), Matrix(basis)
        rows = []
        for i in range(segs):
            t = math.tau * i / segs
            out = Vector((math.cos(t), 0, math.sin(t)))
            rows.append([c + b @ (out * (R + r * math.cos(math.tau * k / sides))
                                  + UP * r * math.sin(math.tau * k / sides))
                         for k in range(sides)])
        self.grid(rows, mat, True, close=True, close_rows=True)

    def add_template(self, mesh_name, matrix):
        me = bpy.data.meshes[mesh_name]
        mb = C4 @ matrix @ C4.inverted()
        base = len(self.verts)
        for v in me.vertices:
            self.verts.append(mb @ v.co - C @ self.origin)
        for p in me.polygons:
            raw = me.materials[p.material_index].name.split(".")[0] if me.materials else "iron"
            mat = TEMPLATE_MATS.get(raw, "timber")
            self.face([base + i for i in p.vertices], mat, p.use_smooth)

    def build(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        for m in self.mats:
            me.materials.append(material(m))
        if self.faces:
            me.polygons.foreach_set("material_index", self.fmat)
            me.polygons.foreach_set("use_smooth", self.fsmooth)
        uvl = me.uv_layers.new(name="UVMap")
        # Box-project realistic meter-scale UVs onto every face lacking custom UVs
        for poly, uv in zip(me.polygons, self.fuv):
            if uv:
                for li, t in zip(poly.loop_indices, uv):
                    uvl.data[li].uv = t
            else:
                n = poly.normal
                ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
                for li in poly.loop_indices:
                    co = me.vertices[me.loops[li].vertex_index].co
                    if az >= ax and az >= ay:
                        uvl.data[li].uv = (co.x, co.y)
                    elif ax >= ay:
                        uvl.data[li].uv = (co.y, co.z)
                    else:
                        uvl.data[li].uv = (co.x, co.z)
        me.validate(clean_customdata=False)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(self.name, me)
        ob.location = C @ self.origin
        collection(self.coll).objects.link(ob)
        return ob


def collection(name=COLL):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col

def replace(name):
    ob = bpy.data.objects.get(name)
    if ob is not None:
        me = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
        if me and me.users == 0 and isinstance(me, bpy.types.Mesh):
            bpy.data.meshes.remove(me)

def clear_collection(name):
    col = bpy.data.collections.get(name)
    if col is not None:
        for ob in list(col.objects):
            replace(ob.name)

def template(name):
    key = "TPL_" + name
    if key in bpy.data.meshes:
        return key
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(PROJECT, "models", name + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    bm = bmesh.new()
    mats = []
    for o in new:
        if o.type != "MESH":
            continue
        tmp = o.data.copy()
        tmp.transform(o.matrix_world)
        for m in tmp.materials:
            if m not in mats:
                mats.append(m)
        remap = [mats.index(m) for m in tmp.materials] if tmp.materials else [0]
        for p in tmp.polygons:
            p.material_index = remap[p.material_index] if tmp.materials else 0
        bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
    me = bpy.data.meshes.new(key)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    me.use_fake_user = True
    for o in new:
        data = o.data
        bpy.data.objects.remove(o, do_unlink=True)
        if data is not None and getattr(data, "users", 1) == 0 and isinstance(data, bpy.types.Mesh):
            bpy.data.meshes.remove(data)
    return key


# ---------- stage 1: carvel hull, cutwater beakhead, raked transom, ribs & rudder ----------
def stage_hull():
    replace("Hull")
    p = Part("Hull")
    L, H = 80, 20
    zs = [-9.0 + 16.0 * i / L for i in range(L + 1)]
    rows, uvs = [], []
    for z in zs:
        rows.append([side_pt(z, abs(j) / H, 1 if j >= 0 else -1) for j in range(-H, H + 1)])
        uvs.append([(z, abs(j) / H) for j in range(-H, H + 1)])
    ids = p.grid(rows, "hull", True, uvs)

    # Raked transom & bow stem closure with proper 2D UVs (UV.y preserves hull stripe shader!)
    for j in range(H):
        # Connect (-j-1, -j, +j, +j+1) horizontally across the transom so no zero-area n-gon exists
        a, b = H - j - 1, H - j
        c, d = H + j, H + j + 1
        s0, s1 = (j + 1) / H, j / H
        p.face([ids[-1][a], ids[-1][b], ids[-1][c], ids[-1][d]], "hull", False,
               [(-s0 * 2.1, s0), (-s1 * 2.1, s1), (s1 * 2.1, s1), (s0 * 2.1, s0)])
        p.face([ids[0][d], ids[0][c], ids[0][b], ids[0][a]], "hull", False,
               [(s0 * 0.1, s0), (s1 * 0.1, s1), (-s1 * 0.1, s1), (-s0 * 0.1, s0)])

    # Inner bulwarks, waterway timber, oak framing ribs, and moulded cap rails
    for side in (-1, 1):
        wall = []
        for z in zs[1:]:
            s0 = s_at_y(z, deck_y(z) - 0.08)
            wall.append([inner_pt(z, s0 + (1.0 - s0) * k / 4.0, side) for k in range(5)])
        p.grid(wall, "timber", True)
        cap = [[side_pt(z, 1.0, side), inner_pt(z, 1.0, side)] for z in zs[1:]]
        p.grid(cap, "spar", False)

        # Heavy oak cap-rail moulding + gilded sheer rail + thick tarred main & channel wales
        p.tube([side_pt(z, 1.0, side).lerp(inner_pt(z, 1.0, side), 0.5) + Vector((0, 0.035, 0))
                for z in zs[1:]], 0, "spar", rect=(WALL + 0.09, 0.07))
        p.tube([side_pt(z, 0.965, side) + Vector((side * 0.025, 0, 0)) for z in zs[1:]], 0.048, "gold", 6)
        p.tube([side_pt(z, 0.73, side) + Vector((side * 0.03, 0, 0)) for z in zs[2:-1]], 0.055, "gold", 6)
        for s_wale, h_wale in ((0.64, 0.18), (0.52, 0.15), (0.34, 0.16)):
            pts = []
            for z in zs[2:-1]:
                q, b = hull_frame(z, s_wale, side)
                pts.append(q + b.col[0] * 0.035)
            p.tube(pts, 0, "timber", rect=(0.08, h_wale))

        # Thick inner waterway beam along deck edge
        ww = [inner_pt(z, s_at_y(z, deck_y(z) + 0.03), side) - Vector((side * 0.04, 0, 0)) for z in zs[3:-1]]
        p.tube(ww, 0, "timber", rect=(0.14, 0.09))

        # Vertical oak bulwark ribs (frames/stanchions) every 0.85m along the main deck
        rib_z = -7.2
        while rib_z <= 3.45:
            # Leave clean openings for gunports and starboard gangway
            if not any(abs(rib_z - gz) < 0.42 for gz in GUNS_Z) and not (side == 1 and abs(rib_z + 2.6) < 0.42):
                y0 = deck_y(rib_z) - 0.02
                s0 = s_at_y(rib_z, y0)
                bot = inner_pt(rib_z, s0, side) - Vector((side * 0.025, 0, 0))
                top = inner_pt(rib_z, 0.99, side) - Vector((side * 0.025, 0.02, 0))
                p.tube([bot, top], 0, "timber", rect=(0.085, 0.085))
            rib_z += 0.82

        # Lower gun-deck row: closed gunport lids with wrought-iron hinge straps & ringbolts
        for lz in (-4.2, -2.3, -0.4, 1.5, 3.3):
            q, b = hull_frame(lz, 0.44, side)
            p.box((0.06, 0.42, 0.48), q + b.col[0] * 0.025, "timber", b)
            p.box((0.03, 0.48, 0.54), q + b.col[0] * 0.008, "dark", b)
            for dz in (-0.15, 0.15):
                p.box((0.025, 0.36, 0.045), q + b.col[0] * 0.055 + b.col[2] * dz, "iron", b)
            p.torus(q + b.col[0] * 0.07 - b.col[1] * 0.1, 0.045, 0.012, "iron", 8, 4, b @ rot(z=math.pi / 2))

    # Stern transom cap rail
    p_st_l, p_st_r = side_pt(7.0, 1.0, -1), side_pt(7.0, 1.0, 1)
    p.tube([p_st_l + Vector((0, 0.04, 0)), p_st_r + Vector((0, 0.04, 0))], 0, "spar", rect=(0.24, 0.09))
    p.tube([p_st_l + Vector((0, 0.02, 0.06)), p_st_r + Vector((0, 0.02, 0.06))], 0.055, "gold", 6)

    # Cambered planked main deck
    deck_rows = []
    for z in zs:
        row = []
        x_max = inner_pt(z, s_at_y(z, shape(z)[1] - 0.7), 1).x + 0.03
        for k in range(9):
            u = (k / 4.0) - 1.0
            xk = x_max * u
            row.append(Vector((xk, deck_y(z, xk), z)))
        deck_rows.append(row)
    p.grid(deck_rows, "deck", False)

    # Heavy keel, sweeping cutwater knee of the head, sternpost, and iron-strapped rudder
    keel = [Vector((0, shape(z)[2] - 0.12, z)) for z in [-7.5 + i * 0.5 for i in range(30)] + [7.12]]
    p.tube(keel, 0, "timber", rect=(0.28, 0.28))

    # Cutwater & beakhead knee sweeping forward under the figurehead
    stem = [Vector((0, shape(z)[2] - 0.12, z)) for z in (-7.5, -8.0, -8.5, -8.9)]
    stem += [Vector((0, 0.9, -9.25)), Vector((0, 1.75, -9.58)), Vector((0, 2.55, -9.82)), Vector((0, 3.1, -9.7))]
    p.tube(stem, 0, "timber", rect=(0.26, 0.34))
    trail = [Vector((0, 0.95, -9.1)), Vector((0, 1.8, -9.45)), Vector((0, 2.55, -9.68))]
    p.tube(trail, 0.055, "gold", 6)

    # Sternpost & tapered rudder with 4 pintle-and-gudgeon iron hinge straps
    p.tube([(0, -0.05, 7.06), (0, 2.25, 7.16)], 0, "timber", rect=(0.20, 0.24))
    rud = [(0, -0.05, 7.20), (0, -0.05, 8.08), (0, 1.45, 7.96), (0, 2.25, 7.56), (0, 2.55, 7.30), (0, 2.25, 7.18)]
    ra = [p.vert(Vector(v) + Vector((-0.095, 0, 0))) for v in rud]
    rb = [p.vert(Vector(v) + Vector((0.095, 0, 0))) for v in rud]
    p.cap_ring(ra, "timber", reverse=False)
    p.cap_ring(rb, "timber", reverse=True)
    for i in range(len(rud)):
        k = (i + 1) % len(rud)
        p.face([ra[i], ra[k], rb[k], rb[i]], "timber")
    for y_g in (0.35, 0.85, 1.35, 1.85):
        p.box((0.24, 0.075, 0.86 - y_g * 0.14), (0, y_g, 7.46), "iron")
        p.beam((0, y_g - 0.06, 7.18), (0, y_g + 0.06, 7.18), 0.045, "iron", sides=6)
    p.build()


# ---------- stage 2: stern castle, quarter galleries, balustrade & realistic deck fittings ----------
def baluster(p, base, height, mat="spar", r=0.05):
    p.lathe([
        (0.0, 0.0), (r * 1.15, 0.0), (r * 1.15, 0.05), (r * 0.58, 0.11),
        (r * 1.28, height * 0.42), (r * 0.55, height * 0.78),
        (r * 1.12, height - 0.04), (r * 1.12, height), (0.0, height)
    ], base, mat, 8)

def rail_run(p, a, b, n, low, high, mat="spar"):
    a, b = Vector(a), Vector(b)
    p.tube([a + Vector((0, high, 0)), b + Vector((0, high, 0))], 0, mat, rect=(0.13, 0.09))
    p.tube([a + Vector((0, low + 0.035, 0)), b + Vector((0, low + 0.035, 0))], 0, mat, rect=(0.11, 0.065))
    for i in range(n + 1):
        baluster(p, a.lerp(b, i / n) + Vector((0, low, 0)), high - low - 0.03, mat, 0.042)

def poop_lantern(p, pos, scale=1.0):
    """Hexagonal wrought-iron & brass stern poop lantern with crown finial"""
    x = Vector(pos)
    s = scale
    p.lathe([(0.0, -0.08 * s), (0.06 * s, -0.04 * s), (0.17 * s, 0.02 * s), (0.17 * s, 0.07 * s)], x, "gold", 6)
    p.lathe([(0.125 * s, 0.07 * s), (0.155 * s, 0.44 * s)], x, "glow", 6)
    for k in range(6):
        t = math.tau * k / 6
        o0 = Vector((math.cos(t), 0, -math.sin(t))) * 0.135 * s
        o1 = Vector((math.cos(t), 0, -math.sin(t))) * 0.168 * s
        p.beam(x + o0 + Vector((0, 0.06 * s, 0)), x + o1 + Vector((0, 0.45 * s, 0)), 0.018 * s, "iron", sides=5)
    p.lathe([
        (0.21 * s, 0.44 * s), (0.17 * s, 0.51 * s), (0.12 * s, 0.56 * s),
        (0.05 * s, 0.66 * s), (0.08 * s, 0.70 * s), (0.0, 0.77 * s)
    ], x, "gold", 6)

def flemish_coil(p, center, max_r=0.25):
    """Flat spiral rope coil resting flush on the deck (no floating rings)"""
    c = Vector(center)
    pts = []
    turns = 3.5
    steps = 44
    for i in range(steps + 1):
        u = i / steps
        ang = u * turns * math.tau
        rad = 0.04 + (max_r - 0.04) * u
        pts.append(c + Vector((math.cos(ang) * rad, 0.022, math.sin(ang) * rad)))
    p.tube(pts, 0.024, "rope", sides=5)

def stage_decks():
    replace("Decks")
    p = Part("Decks")

    # Great Cabin under the quarterdeck with paneled bulkhead & planked quarterdeck roof
    p.box((3.92, 1.84, 3.28), (0, 3.10, 5.32), "timber")
    p.box((4.34, 0.15, 3.66), (0, 4.05, 5.32), "deck")
    # Planked camber strip & carved gilt fascia beam across the quarterdeck break
    p.box((4.44, 0.13, 0.11), (0, 3.95, 3.47), "gold")
    p.box((4.38, 0.07, 0.08), (0, 3.85, 3.51), "spar")
    for x in (-2.19, 2.19):
        p.box((0.08, 0.13, 3.66), (x, 3.95, 5.32), "gold")

    # Paneled double cabin doors, brass handles, and mullioned front windows
    p.box((1.08, 1.52, 0.08), (0, 2.96, 3.66), "spar")
    for sx in (-0.23, 0.23):
        p.box((0.42, 1.38, 0.09), (sx, 2.92, 3.64), "timber")
        p.box((0.30, 0.50, 0.11), (sx, 3.25, 3.63), "dark")
        p.box((0.30, 0.52, 0.11), (sx, 2.58, 3.63), "dark")
        p.sphere((sx * 0.35, 2.90, 3.57), 0.035, "gold", 8, 5)
    p.box((1.16, 0.11, 0.14), (0, 3.74, 3.63), "gold")

    for x in (-1.28, 1.28):
        p.box((0.74, 0.66, 0.08), (x, 3.22, 3.66), "gold")
        p.box((0.58, 0.52, 0.09), (x, 3.22, 3.64), "glow")
        for dx in (-0.1, 0.1):
            p.box((0.03, 0.54, 0.11), (x + dx, 3.22, 3.62), "iron")
        p.box((0.60, 0.03, 0.11), (x, 3.22, 3.62), "iron")
        p.box((0.80, 0.08, 0.14), (x, 2.87, 3.62), "spar")

    for x in (-1.88, -0.66, 0.66, 1.88):
        p.box((0.13, 1.78, 0.10), (x, 3.10, 3.64), "spar")
        p.box((0.17, 0.10, 0.13), (x, 3.86, 3.63), "gold")

    for x in (-1.97, 1.97):
        for z in (4.55, 5.85):
            p.box((0.08, 0.58, 0.64), (x, 3.24, z), "gold")
            p.box((0.10, 0.44, 0.50), (x, 3.24, z), "glow")
            p.box((0.12, 0.46, 0.03), (x, 3.24, z), "iron")
            p.box((0.12, 0.03, 0.52), (x, 3.24, z), "iron")

    # Turned quarterdeck support pillars
    for x in (-2.08, 2.08):
        for z in (3.60, 5.25):
            y0 = deck_y(z, x) - 0.02
            baluster(p, (x, y0, z), 4.00 - y0, "spar", 0.075)

    # Quarterdeck balustrade (stair opening on port side x = -2.05..-0.98)
    rail_run(p, (-2.05, QDECK, 3.62), (-2.05, QDECK, 7.05), 10, 0.0, 0.72)
    rail_run(p, (2.05, QDECK, 3.62), (2.05, QDECK, 7.05), 10, 0.0, 0.72)
    rail_run(p, (-2.05, QDECK, 7.05), (2.05, QDECK, 7.05), 11, 0.0, 0.72)
    rail_run(p, (-0.98, QDECK, 3.62), (2.05, QDECK, 3.62), 8, 0.0, 0.72)
    for x, z in ((-2.05, 3.62), (2.05, 3.62), (-2.05, 7.05), (2.05, 7.05), (-0.98, 3.62)):
        p.box((0.17, 0.86, 0.17), (x, QDECK + 0.41, z), "spar")
        p.sphere((x, QDECK + 0.90, z), 0.09, "gold", 10, 6)

    # Three ornate hexagonal stern poop lanterns on wrought-iron scroll brackets
    for x, sc, z_off in ((-1.68, 0.92, 7.22), (0.0, 1.22, 7.42), (1.68, 0.92, 7.22)):
        p.tube([
            (x, QDECK + 0.65, 7.04),
            (x, QDECK + 0.92, 7.12),
            (x, QDECK + 0.98, z_off)
        ], 0.036, "iron", 6)
        p.torus((x, QDECK + 0.76, 7.13), 0.09, 0.02, "iron", 10, 4, rot(y=math.pi / 2))
        poop_lantern(p, (x, QDECK + 0.98, z_off), sc)

    # Companionway stairs to the quarterdeck with carved handrails on BOTH sides
    for i in range(9):
        t = (i + 1) / 9.0
        y = 1.30 + (QDECK - 1.30) * t
        p.box((1.08, 0.075, 0.28), (-1.60, y - 0.04, 1.90 + t * 1.76 - 0.12), "deck")
    for x in (-2.17, -1.03):
        p.tube([(x, 1.16, 1.76), (x, QDECK - 0.03, 3.62)], 0, "timber", rect=(0.075, 0.28))
        p.tube([(x, 2.02, 1.82), (x, QDECK + 0.72, 3.62)], 0.038, "spar", 6)
        p.beam((x, 1.24, 1.82), (x, 2.05, 1.82), 0.055, "spar")
        p.sphere((x, 2.10, 1.82), 0.065, "gold", 8, 5)

    # Ship's wheel double-stanchion helm stand, steering drum & rope tackles + octagonal brass binnacle
    for dz in (4.46, 4.74):
        p.box((0.24, 0.78, 0.12), (0, QDECK + 0.39, dz), "timber")
    p.beam((0, QDECK + 0.78, 4.42), (0, QDECK + 0.78, 4.78), 0.14, "spar", sides=12)
    for k in range(5):
        p.torus((0, QDECK + 0.78, 4.50 + k * 0.05), 0.155, 0.022, "rope", 12, 4, rot(x=math.pi / 2))
    for sx in (-1, 1):
        p.beam((sx * 0.15, QDECK + 0.76, 4.60), (sx * 0.55, QDECK + 0.04, 4.60), 0.02, "rope", sides=5)
    p.box((0.46, 0.08, 0.54), (0, QDECK + 0.04, 4.60), "spar")

    # Octagonal brass-domed compass binnacle ahead of the wheel (captain stands clear at z=5.2)
    p.lathe([(0.0, 0.0), (0.24, 0.0), (0.22, 0.08), (0.19, 0.50), (0.23, 0.56), (0.0, 0.56)],
            (0, QDECK, 3.96), "timber", 8, smooth=False)
    p.lathe([(0.17, 0.56), (0.17, 0.66), (0.13, 0.74), (0.05, 0.80), (0.0, 0.82)],
            (0, QDECK, 3.96), "gold", 12)
    for sx in (-0.21, 0.21):
        p.sphere((sx, QDECK + 0.62, 3.96), 0.055, "gold", 8, 5)

    # Arched wooden belfry canopy & gleaming brass ship's bell
    for sx in (1.26, 1.74):
        baluster(p, (sx, QDECK + 0.70, 3.62), 0.58, "spar", 0.042)
    p.box((0.64, 0.08, 0.22), (1.50, QDECK + 1.30, 3.62), "timber")
    p.box((0.70, 0.05, 0.26), (1.50, QDECK + 1.36, 3.62), "gold")
    p.lathe([(0.0, 0.0), (0.04, 0.0), (0.06, -0.05), (0.09, -0.19), (0.145, -0.31), (0.0, -0.31)],
            (1.50, QDECK + 1.26, 3.62), "gold", 14)

    # Main cargo hatch with coamings, iron ringbolts, lattice grating, and lashed spare spars beside it
    hy = deck_y(0.9)
    p.box((1.68, 0.24, 1.88), (0, hy + 0.10, 0.90), "timber")
    p.box((1.44, 0.04, 1.64), (0, hy + 0.21, 0.90), "dark")
    for i in range(8):
        p.box((0.045, 0.045, 1.62), (-0.63 + i * 0.18, hy + 0.23, 0.90), "spar")
        p.box((1.42, 0.04, 0.045), (0, hy + 0.225, 0.16 + i * 0.21), "spar")
    # Spare topmast spars chocked along the port side of the hatch coaming (out of walkways)
    for dz in (0.25, 1.55):
        p.box((0.26, 0.10, 0.10), (-0.98, hy + 0.04, dz), "timber")
    p.beam((-0.95, hy + 0.14, -0.25), (-0.95, hy + 0.14, 2.05), 0.065, "spar", 0.05, sides=8)
    p.beam((-1.06, hy + 0.12, -0.10), (-1.06, hy + 0.12, 1.90), 0.048, "spar", 0.04, sides=8)

    # Anchor capstan at the bow with whelps, iron bands, base pawls, and 6 removable capstan bars
    cap_y = deck_y(-6.2) - 0.02
    p.lathe([
        (0.0, 0.0), (0.50, 0.0), (0.50, 0.08), (0.31, 0.14), (0.26, 0.56),
        (0.36, 0.63), (0.40, 0.77), (0.32, 0.84), (0.0, 0.86)
    ], (0, cap_y, -6.2), "timber", 14)
    for k in range(8):
        t = math.tau * k / 8
        o = Vector((math.cos(t), 0, math.sin(t)))
        p.box((0.055, 0.44, 0.075), Vector((0, cap_y + 0.35, -6.2)) + o * 0.29, "spar", rot(y=-t))
    for k in range(3):
        d = Vector((math.cos(k * math.pi / 3), 0, math.sin(k * math.pi / 3))) * 0.78
        p.beam(Vector((0, cap_y + 0.70, -6.2)) - d, Vector((0, cap_y + 0.70, -6.2)) + d, 0.038, "spar", sides=6)
    for k in range(3):
        p.torus((0, cap_y + 0.22 + k * 0.08, -6.2), 0.32, 0.035, "rope", 14, 5)

    # Sail halyard winch (captain stands clear at x=1.2, z=1.8)
    wy = deck_y(1.8, 0.6) - 0.02
    for wx in (0.34, 0.86):
        p.box((0.13, 0.94, 0.58), (wx, wy + 0.46, 1.80), "timber")
    p.beam((0.28, wy + 0.74, 1.80), (0.92, wy + 0.74, 1.80), 0.15, "timber", sides=12)
    p.lathe([(0.0, 0.0), (0.21, 0.0), (0.21, 0.04), (0.0, 0.04)], (0.39, wy + 0.74, 1.80),
            "iron", 14, rot(z=math.pi / 2), smooth=False)
    for k in range(4):
        p.torus((0.46 + k * 0.095, wy + 0.74, 1.80), 0.175, 0.034, "rope", 12, 4, rot(z=math.pi / 2))
    p.beam((0.22, wy + 0.74, 1.80), (0.98, wy + 0.74, 1.80), 0.036, "iron", sides=6)
    p.beam((0.98, wy + 0.74, 1.80), (0.98, wy + 0.46, 1.80), 0.028, "iron", sides=6)
    p.beam((0.98, wy + 0.46, 1.80), (1.10, wy + 0.46, 1.80), 0.035, "spar", sides=6)

    # Navigator's chart table (captain stands at x=-1.3, z=-0.4)
    cy = deck_y(-0.4, -1.9) - 0.02
    p.box((0.94, 0.075, 0.76), (-1.90, cy + 0.80, -0.40), "spar")
    p.box((0.84, 0.16, 0.66), (-1.90, cy + 0.69, -0.40), "timber")
    for dx in (-0.40, 0.40):
        for dz in (-0.31, 0.31):
            baluster(p, (-1.90 + dx, cy, -0.40 + dz), 0.77, "timber", 0.038)
    p.box((0.72, 0.015, 0.54), (-1.88, cy + 0.845, -0.40), "paper", rot(y=0.07))
    p.box((0.16, 0.012, 0.014), (-1.75, cy + 0.86, -0.50), "red", rot(y=0.4))
    p.lathe([(0.0, 0.0), (0.045, 0.0), (0.035, 0.05), (0.0, 0.05)], (-2.18, cy + 0.84, -0.60), "gold", 8)
    p.beam((-2.18, cy + 0.88, -0.60), (-2.18, cy + 1.00, -0.60), 0.022, "bone", sides=6)
    p.sphere((-2.18, cy + 1.02, -0.60), 0.022, "glow", 6, 4)

    # Foremast bitts & fife rail with belaying pins, plus iron-banded mast partners on all 3 masts
    fbase = deck_y(-3.6) - 0.02
    for dx in (-0.60, 0.60):
        for dz in (-0.48, 0.48):
            p.box((0.11, 0.66, 0.11), (dx, fbase + 0.33, -3.6 + dz), "timber")
    for dz in (-0.48, 0.48):
        p.box((1.34, 0.08, 0.15), (0, fbase + 0.66, -3.6 + dz), "spar")
        for k in range(5):
            px = -0.38 + k * 0.19
            p.beam((px, fbase + 0.56, -3.6 + dz), (px, fbase + 0.81, -3.6 + dz), 0.020, "iron", sides=5)
    for dx in (-0.60, 0.60):
        p.box((0.15, 0.08, 1.10), (dx, fbase + 0.66, -3.6), "spar")

    for mz, _, _ in MASTS:
        mbase = QDECK if mz > 3.7 else deck_y(mz) - 0.02
        p.lathe([(0.0, 0.0), (0.45, 0.0), (0.45, 0.11), (0.34, 0.24), (0.0, 0.24)], (0, mbase, mz), "timber", 14)
        p.lathe([(0.39, 0.09), (0.46, 0.09), (0.46, 0.15), (0.39, 0.15)], (0, mbase, mz), "iron", 14)

    # Bulwark pin-rails with belaying pins and hanging rope hanks
    for side in (-1, 1):
        for z0, z1 in ((-4.65, -3.95), (-2.35, -1.75), (2.45, 3.15)):
            a, b = inner_pt(z0, 0.88, side), inner_pt(z1, 0.88, side)
            a.x -= side * 0.08
            b.x -= side * 0.08
            p.tube([a, b], 0, "spar", rect=(0.15, 0.07))
            for k in range(4):
                q = a.lerp(b, (k + 0.5) / 4)
                p.beam(q - Vector((0, 0.08, 0)), q + Vector((0, 0.14, 0)), 0.018, "iron", sides=5)
                p.torus(q - Vector((0, 0.19, 0)), 0.10, 0.020, "rope", 10, 4, rot(z=math.pi / 2))

    # Grounded Flemish spiral rope coils on deck
    for x, z in ((0.92, -3.05), (-0.95, -4.35), (0.86, 2.65), (-0.65, 5.55)):
        ry = QDECK if z > 3.7 else deck_y(z, x)
        flemish_coil(p, (x, ry, z), 0.23)

    # Starboard gangway boarding steps (deeply mortised into the hull planking) & brass stanchions
    for k in range(6):
        q, b = hull_frame(-2.6, 0.54 + k * 0.082, 1)
        p.box((0.15, 0.06, 0.52), q + b.col[0] * 0.02, "spar", b)
    for dz in (-0.34, 0.34):
        top_g = side_pt(-2.6 + dz, 1.0, 1) + Vector((0.02, 0.0, 0))
        p.tube([top_g, top_g + Vector((0.05, 0.68, 0))], 0.032, "gold", 6)
    p.rope_sag(side_pt(-2.94, 1.0, 1) + Vector((0.07, 0.66, 0)),
               side_pt(-2.26, 1.0, 1) + Vector((0.07, 0.66, 0)), 0.022, "rope", sag=0.10, segs=6)
    p.build()


# ---------- stage 3: anatomical skull figurehead, rigged naval guns, casks & ornate stern gallery ----------
def build_figurehead(p):
    """Sculpted anatomical pirate skull with crimson bandana & crossed curved cutlasses"""
    head = Vector((0, 2.46, -9.62))
    # Sculpted cranium (lathed organic skull silhouette, wider at parietal, tapering to temples)
    skull_prof = [
        (0.0, -0.22), (0.24, -0.18), (0.35, -0.06), (0.44, 0.10),
        (0.46, 0.26), (0.41, 0.40), (0.26, 0.50), (0.0, 0.54)
    ]
    p.lathe(skull_prof, head, "bone", 16, Matrix.Diagonal((0.94, 1.0, 1.08)))
    # Prominent brow ridge, zygomatic cheekbones, nasal bridge, maxilla & separate mandible jaw
    p.box((0.58, 0.11, 0.24), head + Vector((0, 0.13, -0.37)), "bone", rot(x=0.15))
    for sx in (-1, 1):
        p.sphere(head + Vector((sx * 0.26, -0.04, -0.33)), 0.14, "bone", 10, 6)
        p.sphere(head + Vector((sx * 0.17, 0.03, -0.40)), 0.135, "dark", 10, 6)   # deep eye socket
    # Piriform nasal cavity
    p.box((0.11, 0.15, 0.14), head + Vector((0, -0.10, -0.44)), "dark", rot(x=-0.15))
    # Upper jaw (maxilla) & sculpted tapered lower jaw (mandible) + individual teeth
    p.box((0.36, 0.15, 0.32), head + Vector((0, -0.24, -0.28)), "bone")
    p.box((0.32, 0.16, 0.34), head + Vector((0, -0.45, -0.24)), "bone", rot(x=0.18))
    for sx in (-0.17, 0.17):
        p.beam(head + Vector((sx, -0.44, -0.10)), head + Vector((sx * 1.15, -0.14, -0.16)), 0.055, "bone", sides=6)
    for k in range(6):
        tx = -0.125 + k * 0.05
        p.box((0.038, 0.075, 0.045), head + Vector((tx, -0.33, -0.42)), "bone")
        p.box((0.035, 0.065, 0.042), head + Vector((tx, -0.39, -0.40)), "bone")

    # Crimson pirate bandana wrapped across the skull forehead with knot & trailing tails
    band_pts = []
    for i in range(17):
        t = math.tau * i / 16
        band_pts.append(head + Vector((math.sin(t) * 0.45, 0.23 + 0.04 * math.cos(t), math.cos(t) * 0.49)))
    p.tube(band_pts, 0.068, "red", sides=6)
    p.sphere(head + Vector((0.40, 0.20, 0.12)), 0.095, "red", 8, 6)
    p.tube([head + Vector((0.42, 0.18, 0.14)), head + Vector((0.55, -0.05, 0.42)),
            head + Vector((0.50, -0.32, 0.72))], [0.06, 0.045, 0.02], "red", 5)

    # Crossed curved pirate cutlasses mounted behind the skull on the cutwater
    for sgn in (-1, 1):
        hilt = head + Vector((-sgn * 0.56, -0.58, 0.16))
        tip = head + Vector((sgn * 0.92, 0.70, 0.06))
        mid = hilt.lerp(tip, 0.55) + Vector((sgn * 0.14, 0.08, -0.04))
        blade_pts = [hilt.lerp(mid, u) if u < 0.5 else mid.lerp(tip, (u - 0.5) * 2)
                     for u in [i / 8.0 for i in range(9)]]
        # Grip, brass basket guard & pommel, and curved iron cutlass blade
        d = (tip - hilt).normalized()
        grip_a = hilt - d * 0.26
        p.beam(grip_a, hilt, 0.045, "timber", sides=6)
        p.sphere(grip_a, 0.065, "gold", 8, 5)
        p.box((0.24, 0.05, 0.12), hilt, "gold", basis_y(d))
        p.tube([hilt - Vector((sgn * 0.10, 0.0, 0)), grip_a + Vector((-sgn * 0.06, 0.06, 0))], 0.025, "gold", 5)
        p.tube(blade_pts, [0.055, 0.062, 0.068, 0.072, 0.072, 0.066, 0.055, 0.035, 0.008], "iron", sides=4)

def stage_details():
    replace("Details")
    p = Part("Details")
    cannon, barrel = template("cannon"), template("barrel")

    # Open lattice Beakhead: double sweeping headrails, curved head timbers (ribs), and gammoning lashing
    for side in (-1, 1):
        upper = [
            side_pt(-7.3, 0.96, side) + Vector((side * 0.05, 0, 0)),
            side_pt(-8.2, 0.92, side) + Vector((side * 0.09, -0.08, 0)),
            Vector((side * 0.42, 2.55, -9.05)),
            Vector((side * 0.16, 2.66, -9.52))
        ]
        lower = [
            side_pt(-7.4, 0.74, side) + Vector((side * 0.05, 0, 0)),
            side_pt(-8.3, 0.72, side) + Vector((side * 0.08, -0.10, 0)),
            Vector((side * 0.32, 2.12, -9.12)),
            Vector((side * 0.14, 2.28, -9.52))
        ]
        p.tube(upper, 0.052, "gold", 6)
        p.tube(lower, 0.044, "gold", 6)
        for k in range(1, 4):
            u = k / 4.0
            a = upper[1].lerp(upper[2], u) if u < 0.5 else upper[2].lerp(upper[3], (u - 0.5) * 2)
            b = lower[1].lerp(lower[2], u) if u < 0.5 else lower[2].lerp(lower[3], (u - 0.5) * 2)
            p.tube([b - Vector((0, 0.18, 0)), b, a], 0.032, "timber", 5)

    # Multi-turn gammoning rope binding bowsprit down to the cutwater knee
    for k in range(5):
        gz = -8.72 - k * 0.055
        p.tube([
            (0.14, 3.05 + k * 0.02, gz), (0.18, 2.45, gz - 0.12),
            (0.0, 2.05, gz - 0.16), (-0.18, 2.45, gz - 0.12), (-0.14, 3.05 + k * 0.02, gz)
        ], 0.028, "rope", 5)

    build_figurehead(p)

    # Six rigged naval cannon stations: red port liners, hinged lids + lanyards, breeching ropes & shot racks
    for z in GUNS_Z:
        for side in (-1, 1):
            y = deck_y(z) + 0.42
            s = s_at_y(z, y)
            q, b = hull_frame(z, s, side)
            mid = q - b.col[0] * (WALL / 2)
            p.box((WALL + 0.09, 0.44, 0.52), mid, "dark", b)
            # Red-painted inner gunport sill framing
            for dy in (-0.24, 0.24):
                p.box((WALL + 0.11, 0.055, 0.62), mid + b.col[1] * dy, "red", b)
            for dz in (-0.28, 0.28):
                p.box((WALL + 0.11, 0.43, 0.055), mid + b.col[2] * dz, "red", b)

            # Heavy hinged gunport lid + iron strap hinges + lifting lanyard ropes
            hinge = q + b.col[1] * 0.28 + b.col[0] * 0.06
            lid_b = b @ Matrix.Rotation(1.12 * side, 3, 'Z')
            p.box((0.065, 0.50, 0.56), hinge + lid_b @ Vector((0, -0.25, 0)), "timber", lid_b)
            p.box((0.02, 0.44, 0.48), hinge + lid_b @ Vector((-0.032 * side, -0.25, 0)), "red", lid_b)
            for dz in (-0.17, 0.17):
                strap_end = hinge + lid_b @ Vector((0.035 * side, -0.38, dz))
                p.box((0.025, 0.42, 0.048), hinge + lid_b @ Vector((0.036 * side, -0.21, dz)), "iron", lid_b)
                p.beam(strap_end, q + b.col[1] * 0.44 + b.col[2] * dz + b.col[0] * 0.04, 0.013, "rope", sides=4)

            out_x = side_pt(z, s, side).x
            cpos = Vector((out_x + side * (0.24 - 0.87), deck_y(z) + 0.44, z))
            p.add_template(cannon, Matrix.Translation(cpos) @ Matrix.Rotation(0.0 if side > 0 else math.pi, 4, 'Y'))

            # Thick breeching hawser looping around the cannon cascabel to bulwark iron ringbolts
            cascabel = cpos - Vector((side * 0.56, -0.06, 0))
            for dz in (-0.42, 0.42):
                ring = inner_pt(z + dz * 1.25, s_at_y(z, deck_y(z) + 0.30), side) - Vector((side * 0.03, 0, 0))
                p.torus(ring, 0.045, 0.012, "iron", 8, 4, rot(z=math.pi / 2))
                p.rope_sag(ring, cascabel, 0.024, "rope", sag=0.14, segs=6)
                p.beam(ring + Vector((0, 0.06, 0)), cpos + Vector((side * 0.08, -0.16, dz * 0.65)),
                       0.015, "rope", sides=4)

            # Bulwark shot garland (wooden rack holding 4 black iron cannonballs beside each gun)
            rack_z = z + 0.64
            ry = deck_y(rack_z) + 0.04
            rx = inner_pt(rack_z, s_at_y(rack_z, ry + 0.06), side).x - side * 0.14
            p.box((0.18, 0.08, 0.52), (rx, ry + 0.03, rack_z), "timber")
            for b_idx in range(4):
                p.sphere((rx, ry + 0.10, rack_z - 0.18 + b_idx * 0.12), 0.055, "iron", 8, 6)

    # Casks/barrels seated on wooden chocks with rope lashings
    for x, z, t in ((1.65, 3.05, 0.4), (1.90, 2.40, 1.1), (-1.75, -2.30, 0.2), (-1.00, -4.45, 2.0), (1.25, -4.15, 1.3)):
        by = deck_y(z, x)
        p.box((0.52, 0.08, 0.52), (x, by + 0.03, z), "timber", rot(y=t))
        p.add_template(barrel, Matrix.Translation((x, by + 0.46, z)) @ Matrix.Rotation(t, 4, 'Y'))

    # Projecting bow catheads with sheaves, Admiralty stocked anchors with palms, and hawse pipes
    for side in (-1, 1):
        root = side_pt(-6.85, 1.0, side)
        tip = root + Vector((side * 0.92, 0.14, -0.36))
        p.tube([root - Vector((side * 0.48, 0.04, 0)), tip], 0, "timber", rect=(0.22, 0.22))
        p.box((0.10, 0.25, 0.25), tip, "gold", rot(y=0.35 * side))
        # Supporting knee under cathead
        p.tube([side_pt(-6.85, 0.84, side), tip - Vector((side * 0.18, 0.10, 0))], 0.065, "timber", 6)

        top = side_pt(-6.05, 0.86, side) + Vector((side * 0.22, 0, 0))
        low = top + Vector((0, -1.58, 0))
        p.beam(top + Vector((0, 0.14, 0)), low, 0.062, "iron", 0.085, sides=8)
        p.torus(top + Vector((0, 0.26, 0)), 0.13, 0.028, "iron", 12, 5, rot(x=math.pi / 2, y=math.pi / 2))
        # Tapered wooden anchor stock with 4 iron bands
        stock_a, stock_b = top + Vector((0, 0.02, -0.82)), top + Vector((0, 0.02, 0.82))
        p.tube([stock_a, top + Vector((0, 0.02, 0)), stock_b], [0.065, 0.115, 0.065], "timber", 8)
        for sz in (-0.52, -0.22, 0.22, 0.52):
            p.box((0.19, 0.19, 0.045), top + Vector((0, 0.02, sz)), "iron")
        # Curved crown arms & broad triangular anchor flukes/palms
        arm = [low + Vector((0, 0.60 * (1 - math.cos(a)), 0.66 * math.sin(a)))
               for a in [-1.32 + 2.64 * i / 12 for i in range(13)]]
        p.tube(arm, 0.058, "iron", 8)
        for end, sgn in ((arm[0], -1), (arm[-1], 1)):
            fb = basis_y((0, 0.78, sgn * 0.62))
            p.poly([
                end + fb @ Vector((-0.03, -0.26, -0.20)),
                end + fb @ Vector((-0.03, -0.26, 0.20)),
                end + fb @ Vector((-0.03, 0.14, 0.0)),
            ], "iron")
            p.box((0.05, 0.34, 0.28), end + fb.col[1] * -0.06, "iron", fb)
        # Cathead tackle & heavy anchor hawser curving into the moulded iron hawse pipe
        p.beam(tip - Vector((side * 0.1, 0.1, 0)), top + Vector((0, 0.26, 0)), 0.022, "rope", sides=5)
        hawse = side_pt(-7.62, 0.80, side)
        p.torus(hawse + Vector((side * 0.03, 0, 0)), 0.12, 0.035, "iron", 12, 5, rot(z=math.pi / 2, y=-0.3 * side))
        p.rope_sag(hawse + Vector((side * 0.04, 0, 0)), top + Vector((0, 0.26, 0)), 0.042, "rope", sag=0.26, segs=8)

    # Ornate 5-window raked Stern Transom Gallery, carved taffrail crest & wrap-around Quarter Galleries
    st_z = 7.18
    # Curved lower & upper stern counter mouldings
    for y_m, z_m, w_m in ((3.60, 7.24, 4.15), (2.56, 7.16, 3.85), (2.06, 7.10, 3.35)):
        p.box((w_m, 0.09, 0.16), (0, y_m, z_m), "gold")

    # Angled 5-window Captain's Stern Gallery
    win_xs = (-1.44, -0.72, 0.0, 0.72, 1.44)
    for wx in win_xs:
        wz = st_z + 0.08 * (1.0 - (wx / 1.6) ** 2)
        tilt = rot(x=-0.12, y=wx * 0.05)
        p.box((0.62, 0.88, 0.10), (wx, 3.08, wz), "gold", tilt)
        p.box((0.50, 0.74, 0.11), (wx, 3.08, wz + 0.02), "glow", tilt)
        for dx in (-0.11, 0.11):
            p.box((0.028, 0.76, 0.13), (wx + dx, 3.08, wz + 0.03), "iron", tilt)
        for dy in (-0.16, 0.16):
            p.box((0.52, 0.028, 0.13), (wx, 3.08 + dy, wz + 0.03), "iron", tilt)
    # Fluted gilded pilasters between every stern window
    for px in (-1.80, -1.08, -0.36, 0.36, 1.08, 1.80):
        pz = st_z + 0.08 * max(0.0, 1.0 - (px / 1.7) ** 2)
        baluster(p, (px, 2.60, pz + 0.02), 0.96, "gold", 0.048)

    # Carved wooden name-board & gilded Baroque relief crest (crossed sabres, wreath & gilt skull relief)
    p.box((2.50, 0.34, 0.10), (0, 2.31, 7.14), "timber")
    p.box((2.62, 0.42, 0.07), (0, 2.31, 7.12), "gold")
    crest = Vector((0, 3.92, 7.25))
    p.box((0.92, 0.46, 0.08), crest + Vector((0, -0.02, -0.03)), "timber")
    p.torus(crest, 0.28, 0.042, "gold", 18, 6, rot(x=math.pi / 2))
    for k in range(8):
        ang = math.pi * k / 7
        ray = Vector((math.cos(ang) * 0.42, math.sin(ang) * 0.30, 0))
        p.beam(crest + ray * 0.55, crest + ray, 0.022, "gold", 0.008, sides=5)
    for sgn in (-1, 1):
        p.beam(crest + Vector((-sgn * 0.36, -0.22, 0.02)), crest + Vector((sgn * 0.36, 0.22, 0.02)), 0.024, "gold", sides=5)
    p.lathe([(0.0, -0.10), (0.11, -0.08), (0.14, 0.04), (0.12, 0.13), (0.0, 0.16)],
            crest + Vector((0, 0.0, 0.03)), "gold", 12, Matrix.Diagonal((0.95, 1.0, 0.5)))
    p.box((0.12, 0.08, 0.06), crest + Vector((0, -0.11, 0.05)), "gold")
    for sx in (-0.055, 0.055):
        p.sphere(crest + Vector((sx, 0.03, 0.08)), 0.034, "dark", 6, 4)

    # Wrap-around Quarter Galleries faired into both stern quarters
    for side in (-1, 1):
        qx = side_pt(6.35, 0.86, side).x + side * 0.14
        qc = Vector((qx, 3.06, 6.28))
        p.box((0.40, 0.92, 1.38), qc, "timber", rot(y=-side * 0.08))
        for dz in (-0.42, 0.0, 0.42):
            wc = qc + Vector((side * 0.18, 0.04, dz))
            p.box((0.08, 0.56, 0.34), wc, "gold")
            p.box((0.10, 0.44, 0.24), wc, "glow")
            p.box((0.12, 0.025, 0.26), wc, "iron")
        # Shingled ogee quarter-gallery roof & lower gilded drop-finial
        p.lathe([(0.34, 0.0), (0.28, 0.14), (0.14, 0.32), (0.0, 0.42)],
                qc + Vector((-side * 0.04, 0.46, 0)), "timber", 8)
        p.box((0.46, 0.08, 1.46), qc + Vector((0, 0.46, 0)), "gold", rot(y=-side * 0.08))
        p.box((0.46, 0.08, 1.46), qc + Vector((0, -0.46, 0)), "gold", rot(y=-side * 0.08))
        p.lathe([(0.26, 0.0), (0.18, -0.26), (0.08, -0.46), (0.0, -0.58)],
                qc + Vector((-side * 0.03, -0.48, 0.05)), "gold", 8)
    p.build()


# ---------- stage 4: stepped 3-section masts, deadeyes, dolphin striker & standing rigging ----------
def deadeye_pair(p, chain_top, shroud_dir, side):
    """Upper & lower wooden deadeyes linked by triple hemp lanyards"""
    lo = chain_top
    hi = lo + shroud_dir * 0.36
    out = Vector((side, 0, 0))
    for c in (lo, hi):
        p.tube([c - out * 0.035, c + out * 0.035], 0.095, "timber", 10)
        p.torus(c, 0.095, 0.016, "iron", 10, 4, rot(z=math.pi / 2))
    for dz in (-0.045, 0.0, 0.045):
        p.beam(lo + Vector((0, 0, dz)), hi + Vector((0, 0, dz)), 0.013, "rope", sides=4)
    return hi

def stage_rigging():
    replace("Rigging")
    p = Part("Rigging")
    dzs = (-0.52, -0.04, 0.44, 0.92)

    for z, top, _ in MASTS:
        base = QDECK if z > 3.7 else deck_y(z) - 0.05
        y_top = top * 0.64          # lower mast fighting top
        y_tgal = top * 0.86         # topmast crosstrees

        # 1) Lower mast with iron woolding bands, oak cheeks/bibbs, and trestletrees
        p.tube([(0, base, z), (0, y_top + 0.85, z)], [0.30, 0.22], "spar", 14)
        for wy in [base + 0.9 + 1.25 * i for i in range(int((y_top - base - 0.9) / 1.25))]:
            r_w = 0.305 - 0.08 * (wy - base) / (y_top - base)
            p.beam((0, wy, z), (0, wy + 0.08, z), r_w, "iron", sides=14)
            p.beam((0, wy + 0.10, z), (0, wy + 0.22, z), r_w + 0.006, "rope", sides=12)
        for sx in (-0.21, 0.21):
            p.box((0.08, 0.95, 0.26), (sx, y_top - 0.48, z), "timber")
            p.box((0.10, 0.14, 1.35), (sx, y_top - 0.10, z - 0.08), "timber")

        # Ribbed fighting top platform with gold rim & iron stanchion railing
        p.lathe([(0.0, -0.08), (1.02, -0.08), (1.06, 0.05), (0.0, 0.05)],
                (0, y_top, z - 0.06), "timber", 16, smooth=False)
        p.torus((0, y_top + 0.01, z - 0.06), 1.05, 0.042, "gold", 24, 5)
        for k in range(8):
            t = math.tau * k / 8
            d = Vector((math.cos(t), 0, math.sin(t)))
            p.beam(Vector((0, y_top + 0.055, z - 0.06)) + d * 0.28,
                   Vector((0, y_top + 0.055, z - 0.06)) + d * 1.00, 0.025, "spar", sides=4)
        for k in range(7):
            t = -0.75 + 1.50 * k / 6 + math.pi / 2   # aft railing arc
            o = Vector((math.cos(t) * 0.96, 0, math.sin(t) * 0.96))
            p.beam(Vector((0, y_top + 0.05, z - 0.06)) + o,
                   Vector((0, y_top + 0.62, z - 0.06)) + o, 0.022, "iron", sides=5)

        # Lower mast cap + stepped Topmast (offset 0.28m forward just like real square-riggers!)
        zt = z - 0.28
        p.box((0.46, 0.20, 0.72), (0, y_top + 0.84, z - 0.14), "timber")
        p.box((0.50, 0.06, 0.76), (0, y_top + 0.84, z - 0.14), "iron")
        p.tube([(0, y_top + 0.02, zt), (0, y_tgal + 0.55, zt)], [0.18, 0.115], "spar", 12)

        # Topmast crosstrees + cap + stepped Topgallant mast & gilded truck
        for sx in (-0.14, 0.14):
            p.box((0.07, 0.09, 0.78), (sx, y_tgal, zt - 0.06), "timber")
        for dz_c in (-0.22, 0.18):
            p.box((1.15, 0.07, 0.08), (0, y_tgal + 0.05, zt + dz_c), "timber")
        p.box((0.32, 0.14, 0.52), (0, y_tgal + 0.52, zt - 0.10), "timber")
        zg = zt - 0.18
        p.tube([(0, y_tgal + 0.04, zg), (0, top + 0.35, zg)], [0.11, 0.055], "spar", 10)
        p.lathe([(0.0, 0.0), (0.16, 0.02), (0.16, 0.08), (0.0, 0.11)], (0, top + 0.34, zg), "gold", 12)

        # Channel wales, iron chainplates, paired deadeyes with lanyards, shrouds & ratlines
        for side in (-1, 1):
            q, b = hull_frame(z + 0.18, 0.96, side)
            p.box((0.56, 0.09, 1.92), q + b.col[0] * 0.25, "timber", b)
            p.box((0.06, 0.11, 1.96), q + b.col[0] * 0.52, "iron", b)

            head = Vector((side * 0.20, y_top - 0.12, z))
            feet = []
            for dz in dzs:
                fq, fb = hull_frame(z + dz, 0.96, side)
                c_top = fq + fb.col[0] * 0.44 + Vector((0, 0.14, 0))
                w_anc = side_pt(z + dz, 0.64, side) + fb.col[0] * 0.06
                p.tube([c_top - Vector((0, 0.08, 0)), w_anc], 0, "iron", rect=(0.045, 0.028))
                p.sphere(w_anc, 0.038, "iron", 6, 4)
                s_dir = (head - c_top).normalized()
                hi = deadeye_pair(p, c_top, s_dir, side)
                feet.append(hi)
                p.beam(hi, head, 0.028, "rope", sides=5)

            for i in range(1, 17):
                u = i / 18.0
                p.beam(feet[0].lerp(head, u), feet[-1].lerp(head, u), 0.014, "rope", sides=4, caps=False)

            # Futtock stave & futtock shrouds + topmast shrouds with ratlines + topgallant shrouds
            stave_a = feet[0].lerp(head, 0.80)
            stave_b = feet[-1].lerp(head, 0.80)
            p.beam(stave_a, stave_b, 0.024, "spar", sides=5)
            t_head = Vector((side * 0.13, y_tgal - 0.08, zt))
            rim_pts = []
            for rdz in (-0.34, 0.0, 0.34):
                rim = Vector((side * 0.98, y_top + 0.05, z - 0.06 + rdz))
                rim_pts.append(rim)
                p.beam(rim, stave_a.lerp(stave_b, (rdz + 0.34) / 0.68), 0.022, "rope", sides=4)
                p.beam(rim, t_head, 0.022, "rope", sides=4)
            for i in range(1, 11):
                u = i / 12.0
                p.beam(rim_pts[0].lerp(t_head, u), rim_pts[-1].lerp(t_head, u), 0.012, "rope", sides=3, caps=False)

            g_head = Vector((side * 0.07, top + 0.15, zg))
            for rdz in (-0.18, 0.14):
                ct = Vector((side * 0.54, y_tgal + 0.06, zt + rdz))
                p.beam(ct, g_head, 0.016, "rope", sides=4)

            # Standing backstays aft to the channel rail
            aft_z = min(z + 2.8, 6.75)
            for mh, off_z in ((t_head, aft_z - 0.35), (g_head, aft_z)):
                foot = side_pt(off_z, 0.98, side) + Vector((side * 0.12, 0.08, 0))
                p.beam(mh, foot, 0.020, "rope", sides=4)

    # Stepped Bowsprit, Bowsprit Cap, Jibboom, Flying Jibboom & Dolphin Striker (Martingale)!
    bs_a, bs_b = Vector((0, 2.55, -7.45)), Vector((0, 4.72, -13.05))
    jb_a, jb_b = Vector((0, 4.58, -12.35)), Vector((0, 5.55, -15.35))
    p.tube([bs_a, bs_b], [0.26, 0.15], "spar", 12)
    for u in (0.22, 0.48, 0.74):
        c = bs_a.lerp(bs_b, u)
        p.lathe([(0.25 - u * 0.09, -0.05), (0.25 - u * 0.09, 0.05)], c, "iron", 12, basis_y(bs_b - bs_a))
    # Bowsprit cap + jibboom + downward Dolphin Striker spar
    cap_b = basis_y((0, 1, 0.38))
    p.box((0.28, 0.48, 0.18), (0, 4.76, -12.88), "timber", cap_b)
    p.box((0.31, 0.51, 0.06), (0, 4.76, -12.88), "iron", cap_b)
    p.tube([jb_a, jb_b], [0.11, 0.055], "spar", 10)
    p.sphere(jb_b + Vector((0, 0.02, -0.05)), 0.075, "gold", 8, 5)

    # Dolphin striker (martingale boom) & martingale stays + double bobstays + bowsprit shrouds
    ds_top = Vector((0, 4.58, -12.88))
    ds_tip = Vector((0, 2.85, -12.45))
    p.tube([ds_top, ds_tip], [0.065, 0.038], "spar", 8)
    p.sphere(ds_tip, 0.05, "iron", 6, 4)
    p.beam(jb_b, ds_tip, 0.018, "rope", sides=4)
    p.beam(jb_a.lerp(jb_b, 0.55), ds_tip, 0.018, "rope", sides=4)
    for side in (-1, 1):
        whisker = side_pt(-7.35, 0.88, side) + Vector((side * 0.08, 0, 0))
        p.beam(ds_tip, whisker, 0.020, "rope", sides=4)
        p.beam(bs_b, side_pt(-7.55, 0.92, side) + Vector((side * 0.06, 0, 0)), 0.022, "rope", sides=4)
    p.beam(bs_a.lerp(bs_b, 0.62), (0, 1.30, -9.28), 0.030, "rope", sides=5)
    p.beam(bs_a.lerp(bs_b, 0.88), (0, 1.78, -9.55), 0.028, "rope", sides=5)

    # Heavy Standing Stays with braided Stay-Mouse Collars
    stays = [
        ((0, 15.5 * 0.64 - 0.1, -3.6), (0, 4.35, -12.10), 0.036),   # fore stay
        ((0, 15.5 * 0.86, -3.88),      (0, 4.72, -13.05), 0.028),   # fore topmast stay
        ((0, 10.75, -4.82),            (0, 4.95, -13.65), 0.024),   # inner jib stay
        ((0, 15.5 * 1.01, -4.06),      jb_b,              0.020),   # flying jib stay
        ((0, 18.0 * 0.64 - 0.1, 1.8),  (0, deck_y(-3.2) + 0.35, -3.25), 0.038),  # heavy main stay
        ((0, 18.0 * 0.86, 1.52),       (0, 15.5 * 0.64 + 0.2, -3.6),    0.026),  # main topmast stay
        ((0, 18.0 * 1.01, 1.34),       (0, 15.5 * 0.86 + 0.1, -3.88),   0.020),  # main topgallant stay
        ((0, 12.5 * 0.64 - 0.1, 6.3),  (0, deck_y(2.1) + 0.55, 2.05),   0.030),  # mizzen stay
        ((0, 12.5 * 0.86, 6.02),       (0, 18.0 * 0.64 + 0.15, 1.8),    0.022),  # mizzen topmast stay
    ]
    for sa, sb, sr in stays:
        sa, sb = Vector(sa), Vector(sb)
        p.beam(sa, sb, sr, "rope", sides=5)
        if sr >= 0.030:
            mc = sb.lerp(sa, 0.22)
            p.lathe([(sr, -0.12), (sr * 2.1, -0.04), (sr * 2.1, 0.03), (sr, 0.14)], mc, "rope", 8, basis_y(sa - sb))

    # Mainmast flagpole (Jolly Roger waves from here at y = 18.9)
    p.beam((0, 18.1, 1.34), (0, 20.1, 1.34), 0.055, "spar", 0.035)
    p.sphere((0, 20.14, 1.34), 0.085, "gold", 8, 5)

    # Mizzen Spanker Boom & Angled Gaff Spar (classic aft fore-and-aft rig)
    boom_a, boom_b = Vector((0, QDECK + 1.15, 6.42)), Vector((0, QDECK + 1.32, 9.35))
    gaff_a, gaff_b = Vector((0, 7.35, 6.42)), Vector((0, 9.15, 8.95))
    p.tube([boom_a, boom_b], [0.085, 0.055], "spar", 10)
    p.tube([gaff_a, gaff_b], [0.075, 0.045], "spar", 10)
    # Wooden jaws hugging the mizzen mast + topping lift & peak/throat halyards
    for ja in (boom_a, gaff_a):
        p.torus(ja - Vector((0, 0, 0.12)), 0.24, 0.035, "timber", 12, 5)
    miz_cap = Vector((0, 12.5 * 0.64 + 0.75, 6.3))
    miz_top = Vector((0, 12.5 * 0.86, 6.02))
    p.beam(boom_b - Vector((0, 0, 0.15)), miz_cap, 0.016, "rope", sides=4)
    p.beam(gaff_b - Vector((0, 0, 0.12)), miz_top, 0.016, "rope", sides=4)
    p.beam(gaff_a.lerp(gaff_b, 0.52), miz_top, 0.015, "rope", sides=4)
    p.rope_sag(boom_b - Vector((0, 0.05, 0.6)), (0, QDECK + 0.68, 7.05), 0.016, "rope", sag=0.14, segs=6)
    p.build()


# ---------- stage 5: turned brass-inlaid mahogany ship's wheel ----------
def stage_wheel():
    replace("Wheel")
    c = Vector((0, 4.9, 4.4))
    p = Part("Wheel", c)
    face = rot(x=math.pi / 2)
    p.torus(c, 0.43, 0.046, "spar", 32, 8, face)
    p.torus(c + Vector((0, 0, -0.038)), 0.43, 0.014, "gold", 32, 5, face)
    p.torus(c, 0.23, 0.028, "gold", 24, 6, face)
    p.lathe([(0.0, -0.11), (0.115, -0.11), (0.115, 0.11), (0.0, 0.11)], c, "gold", 14, face)
    p.lathe([(0.0, -0.15), (0.055, -0.15), (0.055, 0.0), (0.0, 0.0)], c, "iron", 10, face)
    for k in range(8):
        t = math.tau * k / 8
        d = Vector((math.cos(t), math.sin(t), 0))
        b = basis_y(d)
        p.lathe([
            (0.030, 0.09), (0.022, 0.16), (0.036, 0.26), (0.022, 0.36), (0.032, 0.42),
            (0.024, 0.47), (0.042, 0.54), (0.024, 0.61), (0.038, 0.66), (0.0, 0.70)
        ], c, "spar", 8, b)
        p.lathe([(0.028, 0.46), (0.032, 0.48)], c, "gold", 8, b)
    p.build()


# ---------- stage 6: sculpted tapered yardarms (exported!) + live billowing sails & Jolly Roger ----------
def yard_specs():
    """Exact 9 yard pivots matching scripts/ship_model.gd _build_masts()"""
    specs = []
    for mz, top, mw in MASTS:
        # Step forward with lower/topmast/topgallant
        offsets = (-0.42, -0.68, -0.84)
        for idx, ((ty, tw, th), z_off) in enumerate(zip(TIERS, offsets)):
            y = top * ty - 0.1
            w = mw * tw
            specs.append((len(specs), Vector((0, y, mz + z_off)), w, top * th, w * 0.9, idx))
    return specs

def stage_yards_and_sails():
    for i in range(9):
        replace(f"Yard_{i}")
    clear_collection(SAIL_COLL)

    # 1) Exportable sculpted yardarms (tapered spars, iron bands, mast parrel beads, footropes & blocks)
    for idx, pos, w, h, fw, tier_i in yard_specs():
        yp = Part(f"Yard_{idx}", pos)
        hw = w / 2.0 + 0.42
        pts = [pos + Vector((hw * (k / 6.0 - 1.0) if k <= 6 else hw * ((k - 6) / 6.0), 0.10, 0)) for k in range(13)]
        r_mid = 0.115 - tier_i * 0.022
        rads = [r_mid * (0.42 + 0.58 * math.cos((k - 6) / 6.0 * math.pi / 2.2)) for k in range(13)]
        yp.tube(pts, rads, "spar", sides=10)
        # Iron yard bands + yardarm cleats + pulley blocks
        for frac in (-0.88, -0.45, -0.14, 0.14, 0.45, 0.88):
            bx = hw * frac
            rb = r_mid * (0.46 + 0.54 * math.cos(abs(frac) * math.pi / 2.2))
            yp.beam(pos + Vector((bx - 0.035, 0.10, 0)), pos + Vector((bx + 0.035, 0.10, 0)), rb, "iron", sides=10)
        for sx in (-1, 1):
            # Hanging sailor footropes & stirrups under the yard!
            fr_a = pos + Vector((sx * 0.18, 0.06, 0.03))
            fr_b = pos + Vector((sx * (hw - 0.22), 0.08, 0.03))
            yp.rope_sag(fr_a, fr_b, 0.014, "rope", sag=0.34, segs=8, sides=4)
            for st_u in (0.35, 0.68):
                top_s = fr_a.lerp(fr_b, st_u)
                drop = 0.34 * math.sin(math.pi * st_u)
                yp.beam(top_s + Vector((0, 0.02, -0.02)), top_s - Vector((0, drop, 0)), 0.011, "rope", sides=4)
            # Brace/sheet blocks at yard tips + diagonal yard lifts up to the mast collar
            blk = pos + Vector((sx * (hw - 0.12), -0.04, 0))
            yp.sphere(blk, 0.075, "timber", 8, 6, Matrix.Diagonal((0.7, 1.1, 0.9)))
            lift_head = pos + Vector((sx * 0.14, h * 0.72 + 0.65, 0.18))
            yp.beam(pos + Vector((sx * (hw - 0.16), 0.12, 0)), lift_head, 0.014, "rope", sides=4)
        # Parrel collar beads wrapping behind the mast
        for k in range(7):
            ang = -0.3 + (math.pi + 0.6) * k / 6
            bp = pos + Vector((math.cos(ang) * 0.24, 0.10, math.sin(ang) * 0.24 + 0.24))
            yp.sphere(bp, 0.045, "timber", 6, 5)
        yp.build()

        # 2) Live Blender preview billowing square sails (in PirateShipSails collection so Blender shows full canvas!)
        sp = Part(f"PreviewSail_{idx}", (0, 0, 0), coll=SAIL_COLL)
        N = 14
        rows, uvs = [], []
        depth = w * 0.19
        for j in range(N + 1):
            v = j / N
            r_row, u_row = [], []
            w_row = w + (fw - w) * v
            for i in range(N + 1):
                u = i / N
                belly = math.sin(u * math.pi) * math.sin(v * math.pi * 0.85 + 0.15) * depth
                roach = math.sin(u * math.pi) * 0.36 * v * v
                pt = pos + Vector(((u - 0.5) * w_row, -v * h + roach + 0.04, -belly))
                r_row.append(pt)
                u_row.append((u, 1.0 - v))
            rows.append(r_row)
            uvs.append(u_row)
        sp.grid(rows, "sail_cloth", True, uvs)
        # Bolt-rope border & reef points across the upper reef band
        sp.tube([rows[0][0]] + [rows[j][0] for j in range(1, N + 1)]
                + [rows[N][i] for i in range(1, N + 1)]
                + [rows[j][N] for j in range(N - 1, -1, -1)], 0.018, "rope", sides=4, caps=False)
        reef_j = 4
        for i in range(2, N - 1, 2):
            rp = rows[reef_j][i]
            sp.beam(rp + Vector((0, 0, -0.02)), rp + Vector((0, -0.22, -0.08)), 0.010, "rope", sides=3)
        sp.build()

    # Live Blender preview Triangular Headsails (3 parallel staysails/jibs), Mizzen Spanker & Jolly Roger
    jp = Part("PreviewHeadsails", (0, 0, 0), coll=SAIL_COLL)
    for tri in (
        [(0, 9.55, -3.72),  (0, 4.25, -11.85), (0, 3.85, -5.15)],   # Fore Staysail
        [(0, 13.05, -3.92), (0, 4.72, -13.05), (0, 4.35, -8.15)],   # Inner Jib
        [(0, 15.35, -4.06), (0, 5.52, -15.25), (0, 4.85, -10.55)],  # Flying Jib
    ):
        a, b, c = (Vector(v) for v in tri)
        N = 10
        for j in range(N):
            v0, v1 = j / N, (j + 1) / N
            for i in range(j + 1):
                u00 = i / max(j, 1) if j > 0 else 0.0
                u10 = i / (j + 1)
                u11 = (i + 1) / (j + 1)
                def tri_pt(vv, uu):
                    edge_l = a.lerp(b, vv)
                    edge_r = a.lerp(c, vv)
                    p0 = edge_l.lerp(edge_r, uu)
                    bulge = 0.45 * math.sin(vv * math.pi) * math.sin(uu * math.pi * 0.9 + 0.1)
                    return p0 + Vector((bulge, 0, -bulge * 0.22))
                if j == 0:
                    jp.poly([a, tri_pt(v1, u10), tri_pt(v1, u11)], "sail_cloth", True,
                            [(0.5, 1.0), (0.0, 1.0 - v1), (1.0, 1.0 - v1)])
                else:
                    u01 = (i + 1) / j if i < j else None
                    jp.poly([tri_pt(v0, u00), tri_pt(v1, u10), tri_pt(v1, u11)], "sail_cloth", True,
                            [(u00, 1.0 - v0), (u10, 1.0 - v1), (u11, 1.0 - v1)])
                    if u01 is not None:
                        jp.poly([tri_pt(v0, u00), tri_pt(v1, u11), tri_pt(v0, u01)], "sail_cloth", True,
                                [(u00, 1.0 - v0), (u11, 1.0 - v1), (u01, 1.0 - v0)])

    # Mizzen Spanker (fore-and-aft gaff sail billowing softly to starboard)
    boom_a, boom_b = Vector((0, QDECK + 1.19, 6.45)), Vector((0, QDECK + 1.36, 9.25))
    gaff_a, gaff_b = Vector((0, 7.30, 6.45)), Vector((0, 9.08, 8.88))
    sn = 10
    srows, suvs = [], []
    for j in range(sn + 1):
        v = j / sn
        la = gaff_a.lerp(boom_a, v)
        lb = gaff_b.lerp(boom_b, v)
        row, urow = [], []
        for i in range(sn + 1):
            u = i / sn
            pt = la.lerp(lb, u)
            belly = 0.34 * math.sin(u * math.pi) * math.sin(v * math.pi * 0.9 + 0.1)
            roach = 0.16 * math.sin(v * math.pi) * u
            row.append(pt + Vector((belly, 0, roach)))
            urow.append((u, 1.0 - v))
        srows.append(row)
        suvs.append(urow)
    jp.grid(srows, "sail_cloth", True, suvs)
    jp.build()

    fp = Part("PreviewJollyRoger", (0, 0, 0), coll=SAIL_COLL)
    fn = 16
    frows = []
    for j in range(5):
        v = j / 4.0
        row = []
        for i in range(fn + 1):
            u = i / fn
            wave = math.sin(u * 5.2) * 0.22 * u
            row.append(Vector((wave, 19.95 - v * 1.45 + math.sin(u * 3.5) * 0.05 * u, 1.38 + u * 2.55)))
        frows.append(row)
    fp.grid(frows, "flag_cloth", True)
    # Crisp skull & crossbones emblem stitched onto both sides of the preview Jolly Roger
    fc = Vector((math.sin(0.48 * 5.2) * 0.22 * 0.48, 19.30, 1.38 + 0.48 * 2.55))
    fp.sphere(fc, 0.22, "bone", 10, 6, Matrix.Diagonal((0.28, 1.0, 1.0)))
    for sz in (-0.08, 0.08):
        fp.sphere(fc + Vector((0.06, 0.03, sz)), 0.05, "dark", 6, 4)
        fp.sphere(fc + Vector((-0.06, 0.03, sz)), 0.05, "dark", 6, 4)
    for sgn in (-1, 1):
        fp.beam(fc + Vector((0, -0.34, -sgn * 0.44)), fc + Vector((0, 0.26, sgn * 0.44)), 0.04, "bone", sides=6)
    fp.build()


# ---------- live look-dev lighting & glTF export ----------
def setup_live_lookdev():
    """Golden-hour sun + sky fill lighting & AgX/PBR Neutral look-dev in live Blender"""
    if bpy.app.background:
        return
    sc = bpy.context.scene
    try:
        sc.view_settings.view_transform = "Khronos PBR Neutral"
    except Exception:
        pass
    sun_ob = bpy.data.objects.get("ShipSun")
    if sun_ob is None:
        ldata = bpy.data.lights.new("ShipSun", type="SUN")
        sun_ob = bpy.data.objects.new("ShipSun", ldata)
        sc.collection.objects.link(sun_ob)
    sun_ob.data.energy = 3.8
    sun_ob.data.color = (1.0, 0.94, 0.84)
    sun_ob.rotation_euler = (0.85, 0.25, 2.15)

    fill_ob = bpy.data.objects.get("ShipSkyFill")
    if fill_ob is None:
        fdata = bpy.data.lights.new("ShipSkyFill", type="SUN")
        fill_ob = bpy.data.objects.new("ShipSkyFill", fdata)
        sc.collection.objects.link(fill_ob)
    fill_ob.data.energy = 1.15
    fill_ob.data.color = (0.68, 0.82, 1.0)
    fill_ob.rotation_euler = (1.25, -0.3, -0.95)

    for o in bpy.data.objects:
        if o.name in ("Cube", "Light"):
            o.hide_set(True)
            o.hide_render = True

    for area in bpy.context.window_manager.windows[0].screen.areas:
        if area.type == "VIEW_3D":
            sp = area.spaces[0]
            sp.shading.type = "MATERIAL"
            sp.shading.use_scene_lights = True
            sp.shading.use_scene_world = False
            sp.shading.studio_light = "forest.exr"
            sp.shading.studiolight_intensity = 0.75


STAGES = [stage_hull, stage_decks, stage_details, stage_rigging, stage_wheel, stage_yards_and_sails]
PARTS = ["Hull", "Decks", "Details", "Rigging"]

def join_for_export():
    replace("PirateShip")
    names = []
    bm = bmesh.new()
    for pname in PARTS:
        src = bpy.data.objects[pname]
        tmp = src.data.copy()
        tmp.transform(src.matrix_world)
        local = [m.name for m in tmp.materials]
        for m in local:
            if m not in names:
                names.append(m)
        remap = [names.index(m) for m in local]
        for poly in tmp.polygons:
            poly.material_index = remap[poly.material_index]
        bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
    me = bpy.data.meshes.new("PirateShip")
    bm.to_mesh(me)
    bm.free()
    for n in names:
        me.materials.append(bpy.data.materials[n])
    ob = bpy.data.objects.new("PirateShip", me)
    collection().objects.link(ob)
    return ob

def export(path=OUT):
    ship = join_for_export()
    wheel = bpy.data.objects["Wheel"]
    yards = [bpy.data.objects[f"Yard_{i}"] for i in range(9)]
    export_objs = [ship, wheel] + yards
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in export_objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = ship
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True,
        export_apply=True, export_texcoords=True, export_normals=True,
        export_materials="EXPORT", export_cameras=False, export_lights=False,
        export_animations=False, export_extras=False
    )
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in export_objs)
    info = {
        "file": path,
        "bytes": os.path.getsize(path),
        "triangles": tris,
        "objects_exported": [o.name for o in export_objs],
        "materials": [m.name for m in ship.data.materials],
        "size": tuple(round(v, 2) for v in ship.dimensions),
    }
    replace("PirateShip")
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    return info

def main():
    for stage in STAGES:
        stage()
    setup_live_lookdev()
    return export()

if __name__ == "__main__" and bpy.app.background:
    print("SHIP", main())
