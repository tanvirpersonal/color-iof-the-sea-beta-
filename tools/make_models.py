# Builds the detailed props. Run from the repo root:  blender -b -P tools/make_models.py
import bpy, math, random, os
from mathutils import Vector, Matrix

random.seed(7)
OUT = os.path.join(os.getcwd(), "models")
mats = {}

def mat(name, rgb, rough=0.85, metal=0.0):
    if name not in mats:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        m.use_backface_culling = False
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*rgb, 1)
        b.inputs["Roughness"].default_value = rough
        b.inputs["Metallic"].default_value = metal
        mats[name] = m
    return mats[name]

WOOD = lambda: mat("wood", (0.22, 0.11, 0.04))
WOOD2 = lambda: mat("wood_light", (0.34, 0.19, 0.08))
IRON = lambda: mat("iron", (0.035, 0.035, 0.04), 0.45, 0.7)
GOLD = lambda: mat("gold", (0.95, 0.65, 0.12), 0.35, 0.2)
ROPE = lambda: mat("rope", (0.45, 0.33, 0.17))

def obj(name, verts, faces, m, smooth=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = smooth
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o

def box(size, pos, m, rot=(0, 0, 0), bevel=0.02):
    x, y, z = (s / 2 for s in size)
    v = [(i, j, k) for i in (-x, x) for j in (-y, y) for k in (-z, z)]
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    o = obj("box", v, f, m)
    o.location, o.rotation_euler = pos, rot
    if bevel:
        mod = o.modifiers.new("bevel", "BEVEL")
        mod.width, mod.segments = bevel, 1
    return o

def tube(points, radii, m, sides=10, caps=True, smooth=True):
    pts = [Vector(p) for p in points]
    verts, faces = [], []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = d.orthogonal().normalized() if abs(d.x) > 0.99 else d.cross(Vector((1, 0, 0))).normalized()
        b = d.cross(a)
        for s in range(sides):
            t = math.tau * s / sides
            verts.append(p + (a * math.cos(t) + b * math.sin(t)) * radii[i])
    for i in range(len(pts) - 1):
        for s in range(sides):
            k, n = i * sides, (s + 1) % sides
            faces.append((k + s, k + n, k + sides + n, k + sides + s))
    if caps:
        faces.append(tuple(range(sides))[::-1])
        faces.append(tuple(range(len(verts) - sides, len(verts))))
    return obj("tube", verts, faces, m, smooth)

def save(name):
    dg = bpy.context.evaluated_depsgraph_get()
    objs = list(bpy.context.scene.objects)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.convert(target="MESH")  # applies bevels
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.data.calc_loop_triangles()
    print("MODEL", name, len(o.data.loop_triangles), "triangles")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True)
    bpy.ops.object.delete()

def palm():
    bark = mat("bark", (0.2, 0.12, 0.05))
    pts, radii = [], []
    for i in range(19):  # curved trunk with a ridge at every ring
        t = i / 18
        pts.append((0.7 * t * t, 0, 6 * t))
        radii.append((0.3 - 0.13 * t) * (1.14 if i % 2 else 0.92))
    tube(pts, radii, bark, 7, smooth=False)
    top = Vector(pts[-1])
    greens = [mat("leaf", (0.06, 0.24, 0.05), 0.7), mat("leaf_light", (0.13, 0.34, 0.06), 0.7)]
    for k in range(8):
        a = math.tau * k / 8 + random.uniform(-0.2, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-d.y, d.x, 0))
        lift = random.uniform(0.9, 1.6)
        spine = [top + d * (3.6 * t) + Vector((0, 0, lift * math.sin(math.pi * t) - 1.3 * t * t)) for t in (j / 9 for j in range(10))]
        tube(spine, [0.045 * (1 - j / 11) for j in range(10)], greens[1], 3, caps=False)
        verts, faces = [], []
        for j in range(1, 9):  # separate leaflets on both sides of the spine
            w = 0.95 * math.sin(math.pi * j / 10) + 0.15
            for s in (-1, 1):
                for half in (0.0, 0.5):  # two narrow leaflets per step
                    n = len(verts)
                    base = spine[j].lerp(spine[j + 1], half)
                    tip = base + side * s * w + d * 0.45 + Vector((0, 0, -0.4 * w))
                    verts += [base, spine[j].lerp(spine[j + 1], half + 0.4), tip]
                    faces.append((n, n + 1, n + 2))
        obj("frond", verts, faces, greens[k % 2])
    for k in range(3):
        a = math.tau * k / 3
        c = top + Vector((math.cos(a) * 0.22, math.sin(a) * 0.22, -0.22))
        tube([c + Vector((0, 0, z)) for z in (-0.17, -0.1, 0.1, 0.17)], [0.06, 0.16, 0.16, 0.06], mat("coconut", (0.12, 0.07, 0.02)), 7)
    save("palm")

def barrel():
    zs = [-0.45 + 0.9 * i / 8 for i in range(9)]
    r = lambda z: 0.33 - 0.28 * z * z
    for s in range(14):  # staves with narrow gaps
        a0, a1 = math.tau * s / 14 + 0.012, math.tau * (s + 1) / 14 - 0.012
        verts = [(r(z) * math.cos(a), r(z) * math.sin(a), z) for z in zs for a in (a0, a1)]
        obj("stave", verts, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(8)], WOOD2() if s % 3 == 0 else WOOD())
    for z in (-0.4, -0.22, 0.22, 0.4):
        tube([(0, 0, z - 0.028), (0, 0, z + 0.028)], [r(z) + 0.012] * 2, IRON(), 20, caps=False)
    for z in (-0.41, 0.41):
        tube([(0, 0, z - 0.01), (0, 0, z + 0.01)], [r(z) - 0.02] * 2, WOOD2(), 20)
    save("barrel")

def cannon():
    # The barrel points along +X; the origin is at the middle of the barrel
    prof = [(-0.55, 0.07), (-0.5, 0.1), (-0.45, 0.06), (-0.4, 0.22), (-0.34, 0.24), (-0.3, 0.2), (0.05, 0.18),
            (0.09, 0.2), (0.13, 0.17), (0.72, 0.13), (0.76, 0.17), (0.84, 0.17), (0.86, 0.12)]
    tube([(x, 0, 0) for x, _ in prof], [r for _, r in prof], IRON(), 16)
    tube([(0.855, 0, 0), (0.865, 0, 0)], [0.075, 0.075], mat("bore", (0, 0, 0), 1), 16)
    tube([(-0.05, -0.27, -0.02), (-0.05, 0.27, -0.02)], [0.05, 0.05], IRON(), 8)
    for y in (-0.23, 0.23):
        box((0.75, 0.08, 0.16), (-0.12, y, -0.2), WOOD(), bevel=0.02)
        box((0.45, 0.08, 0.14), (-0.22, y, -0.07), WOOD(), bevel=0.02)
        for x in (-0.38, 0.18):
            side = 1 if y > 0 else -1
            tube([(x, y + side * 0.05, -0.3), (x, y + side * 0.13, -0.3)], [0.14, 0.14], WOOD2(), 14)
            tube([(x, y + side * 0.13, -0.3), (x, y + side * 0.15, -0.3)], [0.045, 0.045], IRON(), 8)
    for x in (-0.38, 0.18):
        tube([(x, -0.3, -0.3), (x, 0.3, -0.3)], [0.035, 0.035], IRON(), 6)
    save("cannon")

def chest():
    # Open lid and a heap of coins; the base sits on the ground
    for i in range(3):
        z = 0.11 + i * 0.19
        box((1.2, 0.08, 0.18), (0, -0.36, z), WOOD() if i % 2 else WOOD2())
        box((1.2, 0.08, 0.18), (0, 0.36, z), WOOD() if i % 2 else WOOD2())
        for x in (-0.57, 0.57):
            box((0.07, 0.66, 0.18), (x, 0, z), WOOD())
    for x in (-0.5, 0, 0.5):
        for y in (-0.41, 0.41):
            box((0.09, 0.03, 0.6), (x, y, 0.3), IRON())
            for z in (0.08, 0.3, 0.52):
                tube([(x, y, z), (x, y * 1.07, z)], [0.022, 0.012], GOLD(), 6)
    box((0.18, 0.05, 0.2), (0, -0.43, 0.5), GOLD())
    lid = []
    for i in range(9):  # curved lid, hinged at the back
        t = math.pi * i / 8
        y, z = -0.38 * math.cos(t), 0.3 * math.sin(t)
        lid.append((y, z))
    hinge = Matrix.Translation((0, 0.4, 0.58)) @ Matrix.Rotation(math.radians(-105), 4, "X") @ Matrix.Translation((0, -0.38, 0))
    for x0, x1, m in [(-0.6, 0.6, WOOD()), (-0.56, -0.46, IRON()), (-0.05, 0.05, IRON()), (0.46, 0.56, IRON())]:
        k = 1.0 if x1 - x0 > 1 else 1.03
        v = [hinge @ Vector((x, y * k, z * k)) for y, z in lid for x in (x0, x1)]
        obj("lid", v, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(8)], m)
    box((1.08, 0.62, 0.1), (0, 0, 0.44), GOLD())
    for i in range(70):
        x, y = random.uniform(-0.48, 0.48), random.uniform(-0.27, 0.27)
        z = 0.5 + 0.12 * (1 - abs(x) * 1.6) * (1 - abs(y) * 2.5) + random.uniform(0, 0.03)
        if i > 55:  # some spilled on the ground
            x, y, z = random.uniform(-0.8, 0.8), random.uniform(-0.8, -0.52), 0.02
        o = tube([(0, 0, -0.012), (0, 0, 0.012)], [0.065, 0.065], GOLD(), 8, smooth=False)
        o.location, o.rotation_euler = (x, y, z), (random.uniform(-0.5, 0.5), random.uniform(-0.5, 0.5), 0)
    save("chest")

def rowboat():
    # Length along Y, keel near z = 0
    def ring(t, inset):
        y = -1.6 + 3.2 * t
        w = max(0.78 * math.sin(math.pi * (0.1 + 0.8 * t)) ** 0.8 - 0.2 * (t > 0.95) - inset, 0.03)
        rail = 0.55 + 0.18 * (2 * t - 1) ** 4
        return [(w * math.sin(a), y, inset + rail - (rail - inset) * math.cos(a) ** 0.7) if abs(a) < 1.57 else (w * (1 if a > 0 else -1), y, rail)
                for a in (-math.pi / 2 + math.pi * j / 10 for j in range(11))]
    for inset, m in [(0.0, WOOD()), (0.07, WOOD2())]:
        v = [p for i in range(17) for p in ring(i / 16, inset)]
        f = [(i * 11 + j, i * 11 + j + 1, i * 11 + j + 12, i * 11 + j + 11) for i in range(16) for j in range(10)]
        f += [tuple(range(11)), tuple(range(16 * 11, 17 * 11))]
        obj("hull", v, f, m)
    for side in (0, 10):
        tube([ring(i / 16, 0.035)[side] for i in range(17)], [0.055] * 17, ROPE(), 6)
    for t in (0.25, 0.5, 0.75):
        w = abs(ring(t, 0.07)[0][0])
        box((w * 2, 0.24, 0.05), (0, -1.6 + 3.2 * t, 0.4), WOOD())
    for s in (-1, 1):  # oars resting inside
        tube([(s * 0.32, -1.1, 0.47), (s * 0.45, 0.9, 0.6)], [0.035, 0.035], WOOD2(), 8)
        box((0.18, 0.5, 0.03), (s * 0.47, 1.12, 0.62), WOOD2(), (0.06, 0, -0.06 * s))
    save("rowboat")

bpy.ops.wm.read_factory_settings(use_empty=True)
os.makedirs(OUT, exist_ok=True)
for make in (palm, barrel, cannon, chest, rowboat):
    make()
