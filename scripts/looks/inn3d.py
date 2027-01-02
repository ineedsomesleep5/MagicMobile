"""Tavern's small things in real 3D: candlesticks, lantern, mug, hearth. Models them, bakes their textures and writes what the app reads.

  blender -b --factory-startup --python-exit-code 1 -P scripts/looks/inn3d.py -- OUT [name ...] [--res 1024] [--samples 24] [--blend]

One unit is a hundred pixels of the old @3x paintings (33.3 points), z is up, the front looks along -y. Each asset becomes one mesh with one
atlas: NAME-bc.png, NAME-n.png, NAME-orm.png, NAME-e.png (the light in the wax, the embers) and NAME.mesh (see `write_mesh`; Inn3DModel.swift).
"""
import math, os, random, struct, sys, zlib
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector, noise

TAU = math.tau


# ---------------------------------------------------------------- shapes

def mesh_object(name, verts, faces, material, smooth=True, glow=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.update()
    bm = bmesh.new(); bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
    bm.to_mesh(mesh); bm.free()
    if smooth: mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    layer = mesh.attributes.new("glow", "FLOAT", "POINT")
    if glow: layer.data.foreach_set("value", [float(glow(v.co)) for v in mesh.vertices])
    mesh.materials.append(material)
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    return ob


def sharpen(ob, degrees=38):
    """Smooth where the surface bends gently, an edge where it turns."""
    mesh = ob.data
    mesh.set_sharp_from_angle(angle=math.radians(degrees))
    return ob


def spline(points, steps):
    """Catmull-Rom through the points (any length of tuple)."""
    p = [np.array(q, float) for q in points]
    p = [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        for s in range(steps):
            t = s / steps
            a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(p[-2])
    return out


def lathe(name, profile, material, segments=56, oval=1.0, at=(0, 0, 0), wobble=None, **kw):
    """Turns (radius, height) pairs round the z axis; `oval` stretches it along x."""
    verts, faces = [], []
    n = len(profile)
    for r, z in profile:
        for s in range(segments):
            a = TAU * s / segments
            x, y, h = r * math.cos(a) * oval, r * math.sin(a), z
            if wobble: x, y, h = wobble(x, y, h, a)
            verts.append((x + at[0], y + at[1], h + at[2]))
    for i in range(n - 1):
        for s in range(segments):
            t = (s + 1) % segments
            faces.append((i * segments + s, i * segments + t, (i + 1) * segments + t, (i + 1) * segments + s))
    return sharpen(mesh_object(name, verts, faces, material, **kw))


def tube(name, points, radii, material, sides=14, steps=8, flat=1.0, **kw):
    """A bar bent along the points, its thickness following `radii`, its ends rounded."""
    path = spline([tuple(p) + (r,) for p, r in zip(points, radii)], steps)
    pos = [Vector(q[:3]) for q in path]; rad = [max(0.004, q[3]) for q in path]
    tangent = [(pos[min(i + 1, len(pos) - 1)] - pos[max(i - 1, 0)]).normalized() for i in range(len(pos))]
    up = Vector((0, 1, 0))
    if abs(tangent[0].dot(up)) > 0.9: up = Vector((1, 0, 0))
    normal = (up - tangent[0] * up.dot(tangent[0])).normalized()
    rings = []
    for i, p in enumerate(pos):
        if i:
            normal = (normal - tangent[i] * normal.dot(tangent[i])).normalized()
        rings.append((p, tangent[i], normal, rad[i]))
    first, last = rings[0], rings[-1]
    caps = [0.25, 0.62, 0.88]
    start = [(first[0] - first[1] * first[3] * math.cos(math.asin(c)), first[1], first[2], first[3] * c) for c in caps]
    end = [(last[0] + last[1] * last[3] * math.cos(math.asin(c)), last[1], last[2], last[3] * c) for c in reversed(caps)]
    rings = start + rings + end
    verts, faces = [], []
    for p, t, n, r in rings:
        b = t.cross(n)
        for s in range(sides):
            a = TAU * s / sides
            verts.append(p + n * math.cos(a) * r * flat + b * math.sin(a) * r)
    for i in range(len(rings) - 1):
        for s in range(sides):
            t = (s + 1) % sides
            faces.append((i * sides + s, i * sides + t, (i + 1) * sides + t, (i + 1) * sides + s))
    faces.append(tuple(reversed(range(sides)))); faces.append(tuple(range((len(rings) - 1) * sides, len(rings) * sides)))
    return mesh_object(name, verts, faces, material, **kw)


def ball(name, at, r, material, squash=1.0, segments=18):
    return lathe(name, [(r * math.sin(math.pi * i / 10) + 1e-5, -r * math.cos(math.pi * i / 10) * squash) for i in range(11)], material, segments, at=at)


def leaf(name, place, length, width, height, material, bend=0.0, crease=0.35):
    """A chased leaf: pointed, domed, its rib cut in. `place` takes (along, across, out) to the model."""
    verts, faces = [], []
    along, across = 9, 7
    for i in range(along):
        t = i / (along - 1)
        half = width * (math.sin(math.pi * min(1, t ** 0.72)) ** 0.85 if 0 < t < 1 else 0.0) / 2 + 0.002
        for j in range(across):
            s = j / (across - 1) * 2 - 1
            dome = (1 - s * s) ** 0.6 * math.sin(math.pi * min(1, t * 0.92 + 0.06)) ** 0.5
            rib = crease * math.exp(-(s / 0.2) ** 2) * (1 - t)
            verts.append(place(t * length, s * half + bend * math.sin(math.pi * t) * length, height * (dome - rib * dome) - 0.006))
    for i in range(along - 1):
        for j in range(across - 1):
            a = i * across + j
            faces.append((a, a + 1, a + across + 1, a + across))
    return mesh_object(name, verts, faces, material, glow=lambda co: 1.0)


def face_out(ob, centre):
    """Open shells have no inside: turn them away from the thing they lie on."""
    bm = bmesh.new(); bm.from_mesh(ob.data)
    flip = [f for f in bm.faces if f.normal.dot(f.calc_center_median() - centre(f.calc_center_median())) < 0]
    if len(flip) > len(bm.faces) / 2: bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(ob.data); bm.free()
    return ob


# ---------------------------------------------------------------- materials

def nodes(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    bsdf = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    return mat, tree, bsdf


class Graph:
    """Short words for the few nodes used here."""
    def __init__(self, tree): self.t = tree; self.coord = tree.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    def link(self, a, b):
        if hasattr(a, "links"): self.t.links.new(a, b)
        else: b.default_value = a
    def noise(self, scale, detail=4, rough=0.6, stretch=None, distort=0.0):
        n = self.t.nodes.new("ShaderNodeTexNoise"); src = self.coord
        if stretch:
            m = self.t.nodes.new("ShaderNodeMapping"); self.link(self.coord, m.inputs["Vector"]); m.inputs["Scale"].default_value = stretch; src = m.outputs["Vector"]
        self.link(src, n.inputs["Vector"]); n.inputs["Scale"].default_value = scale; n.inputs["Detail"].default_value = detail; n.inputs["Roughness"].default_value = rough; n.inputs["Distortion"].default_value = distort
        return n.outputs["Fac"]
    def voronoi(self, scale, stretch=None, feature="F1", warp=0.0):
        n = self.t.nodes.new("ShaderNodeTexVoronoi"); n.feature = feature; src = self.coord
        if warp:
            w = self.t.nodes.new("ShaderNodeTexNoise"); w.inputs["Scale"].default_value = 2.4; w.inputs["Detail"].default_value = 4; self.link(self.coord, w.inputs["Vector"])
            a = self.t.nodes.new("ShaderNodeVectorMath"); a.operation = "MULTIPLY_ADD"; self.link(w.outputs["Color"], a.inputs[0]); a.inputs[1].default_value = (warp, warp, warp); self.link(self.coord, a.inputs[2]); src = a.outputs["Vector"]
        if stretch:
            m = self.t.nodes.new("ShaderNodeMapping"); self.link(self.coord, m.inputs["Vector"]); m.inputs["Scale"].default_value = stretch; src = m.outputs["Vector"]
        self.link(src, n.inputs["Vector"]); n.inputs["Scale"].default_value = scale
        return n.outputs["Distance"]
    def ramp(self, value, *stops):
        n = self.t.nodes.new("ShaderNodeMapRange"); n.clamp = True
        self.link(value, n.inputs["Value"])
        for key, v in zip(("From Min", "From Max", "To Min", "To Max"), stops): n.inputs[key].default_value = v
        return n.outputs["Result"]
    def mix(self, fac, a, b):
        n = self.t.nodes.new("ShaderNodeMix"); n.data_type = "RGBA"
        colour = [s for s in n.inputs if s.type == "RGBA"]
        self.link(fac, n.inputs[0]); self.link(a, colour[0]); self.link(b, colour[1])
        return next(s for s in n.outputs if s.type == "RGBA")
    def math(self, op, a, b=0.0):
        n = self.t.nodes.new("ShaderNodeMath"); n.operation = op; self.link(a, n.inputs[0]); self.link(b, n.inputs[1]); return n.outputs[0]
    def occlusion(self, distance, inside=False):
        n = self.t.nodes.new("ShaderNodeAmbientOcclusion"); n.inputs["Distance"].default_value = distance; n.samples = 16; n.inside = inside; return n.outputs["AO"]
    def edge(self): return self.t.nodes.new("ShaderNodeNewGeometry").outputs["Pointiness"]
    def attribute(self, name):
        n = self.t.nodes.new("ShaderNodeAttribute"); n.attribute_name = name; return n.outputs["Fac"]
    def bump(self, height, strength, distance, under=None):
        n = self.t.nodes.new("ShaderNodeBump"); n.inputs["Strength"].default_value = strength; n.inputs["Distance"].default_value = distance
        self.link(height, n.inputs["Height"])
        if under is not None: self.link(under, n.inputs["Normal"])
        return n.outputs["Normal"]


def rgb(r, g, b): return (r, g, b, 1.0)


def metal(name, bright, middle, deep, rough=(0.24, 0.42, 0.72), hammer=0.0, grime=0.16):
    """Old metal: polished where hands and cloths reach, dark in every corner, its skin never even."""
    mat, tree, bsdf = nodes(name); g = Graph(tree)
    corner = g.ramp(g.occlusion(grime), 0.35, 0.95, 1.0, 0.0)
    cloud = g.noise(3.2, 5, 0.62, distort=0.6); fine = g.noise(17, 6, 0.7); brush = g.noise(9, 3, 0.55, stretch=(1, 1, 6))
    worn = g.ramp(g.occlusion(0.055, True), 0.62, 0.94, 1.0, 0.0)
    patina = g.ramp(g.math("ADD", g.math("MULTIPLY", cloud, 0.7), g.math("MULTIPLY", fine, 0.3)), 0.36, 0.64, 0.0, 1.0)
    colour = g.mix(patina, middle, bright)
    # What is chased on it is rubbed bright.
    worn = g.math("MAXIMUM", worn, g.math("MULTIPLY", g.attribute("glow"), 0.8))
    colour = g.mix(g.math("MULTIPLY", worn, 0.8), colour, rgb(*[min(1, c * 1.18 + 0.03) for c in bright[:3]]))
    colour = g.mix(g.math("MULTIPLY", corner, 0.92), colour, deep)
    g.link(colour, bsdf.inputs["Base Color"])
    dull = g.math("ADD", g.ramp(patina, 0, 1, rough[1] + 0.06, rough[1] - 0.06), g.ramp(brush, 0.3, 0.7, -0.07, 0.07))
    dull = g.math("SUBTRACT", dull, g.math("MULTIPLY", worn, rough[1] - rough[0]))
    dull = g.math("ADD", dull, g.math("MULTIPLY", corner, rough[2] - rough[1]))
    g.link(dull, bsdf.inputs["Roughness"])
    # The chased leaves keep a little of the flame's gold, wherever it stands.
    g.link(g.mix(g.attribute("glow"), rgb(0, 0, 0), rgb(bright[0] * 0.15, bright[1] * 0.11, bright[2] * 0.04)), bsdf.inputs["Emission Color"]); bsdf.inputs["Emission Strength"].default_value = 1.0
    bsdf.inputs["Metallic"].default_value = 1.0
    normal = g.bump(fine, 0.10, 0.02)
    normal = g.bump(brush, 0.10, 0.02, normal)
    if hammer: normal = g.bump(g.voronoi(7.5), hammer, 0.05, normal)
    g.link(normal, bsdf.inputs["Normal"])
    return mat


def wax(name):
    mat, tree, bsdf = nodes(name); g = Graph(tree)
    glow = g.attribute("glow"); streak = g.noise(6, 4, 0.55, stretch=(1, 1, 0.35)); corner = g.ramp(g.occlusion(0.12), 0.3, 0.95, 1.0, 0.0)
    colour = g.mix(g.ramp(streak, 0.35, 0.65, 0, 1), rgb(0.30, 0.165, 0.055), rgb(0.42, 0.27, 0.105))
    colour = g.mix(g.ramp(glow, 0.05, 0.8, 0, 1), colour, rgb(0.52, 0.37, 0.17))
    colour = g.mix(g.math("MULTIPLY", corner, 0.7), colour, rgb(0.40, 0.20, 0.06))
    g.link(colour, bsdf.inputs["Base Color"])
    g.link(g.ramp(streak, 0.3, 0.7, 0.34, 0.5), bsdf.inputs["Roughness"])
    bsdf.inputs["Metallic"].default_value = 0.0
    # The flame shines through: nearly white at the pool, honey, then red before it dies.
    light = g.mix(g.ramp(glow, 0.0, 0.45, 0, 1), rgb(0.0, 0.0, 0.0), rgb(0.42, 0.13, 0.02))
    light = g.mix(g.ramp(glow, 0.35, 1.0, 0, 1), light, rgb(0.78, 0.42, 0.12))
    light = g.mix(g.math("MULTIPLY", corner, 0.55), light, rgb(0.20, 0.04, 0.0))
    g.link(light, bsdf.inputs["Emission Color"]); bsdf.inputs["Emission Strength"].default_value = 1.0
    g.link(g.bump(streak, 0.12, 0.03), bsdf.inputs["Normal"])
    return mat


def plain(name, colour, rough, metallic=0.0, glow=None):
    mat, tree, bsdf = nodes(name); g = Graph(tree)
    bsdf.inputs["Base Color"].default_value = colour; bsdf.inputs["Roughness"].default_value = rough; bsdf.inputs["Metallic"].default_value = metallic
    if glow:
        g.link(g.mix(g.attribute("glow"), rgb(0, 0, 0), glow), bsdf.inputs["Emission Color"]); bsdf.inputs["Emission Strength"].default_value = 1.0
    return mat


def glass(name):
    """Old amber glass: seeds and waves in it, the light inside showing through."""
    mat, tree, bsdf = nodes(name); g = Graph(tree)
    wave = g.noise(5, 3, 0.5, distort=1.2); seed = g.ramp(g.voronoi(26), 0.0, 0.16, 1.0, 0.0); glow = g.attribute("glow"); corner = g.ramp(g.occlusion(0.14), 0.3, 1.0, 1.0, 0.0)
    g.link(g.mix(wave, rgb(0.07, 0.02, 0.003), rgb(0.12, 0.04, 0.006)), bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.14; bsdf.inputs["Metallic"].default_value = 0.0
    light = g.mix(g.ramp(glow, 0.0, 0.55, 0, 1), rgb(0.075, 0.009, 0.0), rgb(0.44, 0.070, 0.002))
    light = g.mix(g.ramp(glow, 0.45, 1.0, 0, 1), light, rgb(0.98, 0.27, 0.018))
    light = g.mix(g.ramp(wave, 0.3, 0.7, 0.45, 0.0), light, rgb(0.20, 0.03, 0.001))
    light = g.mix(g.math("MULTIPLY", corner, 0.8), light, rgb(0.06, 0.006, 0.0))
    light = g.mix(g.math("MULTIPLY", seed, 0.3), light, rgb(1.0, 0.38, 0.06))
    g.link(light, bsdf.inputs["Emission Color"]); bsdf.inputs["Emission Strength"].default_value = 1.0
    g.link(g.bump(wave, 0.25, 0.05), bsdf.inputs["Normal"])
    return mat


def bark(name):
    """Charred bark, the fire eating along its cracks."""
    mat, tree, bsdf = nodes(name); g = Graph(tree)
    glow = g.attribute("glow"); rough = g.noise(7, 6, 0.7); ash = g.ramp(g.noise(3.1, 5, 0.6), 0.52, 0.74, 0, 1); corner = g.ramp(g.occlusion(0.10), 0.35, 0.95, 1.0, 0.0)
    colour = g.mix(g.ramp(rough, 0.35, 0.66, 0, 1), rgb(0.010, 0.005, 0.003), rgb(0.070, 0.030, 0.013))
    colour = g.mix(g.math("MULTIPLY", ash, 0.4), colour, rgb(0.13, 0.105, 0.09)); colour = g.mix(corner, colour, rgb(0.006, 0.003, 0.002))
    g.link(colour, bsdf.inputs["Base Color"]); bsdf.inputs["Roughness"].default_value = 0.86; bsdf.inputs["Metallic"].default_value = 0.0
    # Cracks run along the grain, wander, and only glow where the wood has burnt through.
    crack = g.ramp(g.voronoi(4.4, feature="DISTANCE_TO_EDGE", warp=0.55), 0.0, 0.055, 1.0, 0.0)
    hot = g.math("MULTIPLY", g.math("MULTIPLY", crack, g.ramp(g.noise(2.6, 4, 0.6), 0.44, 0.60, 0, 1)), g.ramp(glow, 0.15, 0.7, 0, 1))
    hot = g.math("ADD", hot, g.math("MULTIPLY", g.ramp(glow, 0.72, 1.0, 0, 1), g.ramp(rough, 0.45, 0.62, 0, 0.9)))
    light = g.mix(g.ramp(hot, 0.0, 0.5, 0, 1), rgb(0, 0, 0), rgb(0.85, 0.10, 0.003)); light = g.mix(g.ramp(hot, 0.45, 1.0, 0, 1), light, rgb(1.0, 0.50, 0.07))
    g.link(light, bsdf.inputs["Emission Color"]); bsdf.inputs["Emission Strength"].default_value = 1.0
    g.link(g.bump(crack, -0.6, 0.06, g.bump(rough, 0.7, 0.05)), bsdf.inputs["Normal"])
    return mat


def ember(name):
    mat, tree, bsdf = nodes(name); g = Graph(tree)
    glow = g.attribute("glow"); crust = g.ramp(g.noise(8, 5, 0.65), 0.42, 0.62, 0, 1); corner = g.ramp(g.occlusion(0.12), 0.3, 0.95, 1.0, 0.0)
    g.link(g.mix(crust, rgb(0.016, 0.009, 0.006), rgb(0.12, 0.085, 0.07)), bsdf.inputs["Base Color"]); bsdf.inputs["Roughness"].default_value = 0.9; bsdf.inputs["Metallic"].default_value = 0.0
    hot = g.math("MULTIPLY", glow, g.math("ADD", g.math("MULTIPLY", corner, 0.8), g.ramp(crust, 0, 1, 0.55, 0.0)))
    light = g.mix(g.ramp(hot, 0.05, 0.5, 0, 1), rgb(0.02, 0.0, 0.0), rgb(0.90, 0.12, 0.004)); light = g.mix(g.ramp(hot, 0.45, 1.0, 0, 1), light, rgb(1.0, 0.56, 0.10))
    g.link(light, bsdf.inputs["Emission Color"]); bsdf.inputs["Emission Strength"].default_value = 1.0
    return mat


def brass(): return metal("brass", rgb(0.96, 0.585, 0.125), rgb(0.43, 0.205, 0.034), rgb(0.055, 0.018, 0.004), hammer=0.10)


# ---------------------------------------------------------------- candles

def candle(name, at, radius, height, seed, mats, tris=3400):
    """A candle that has burnt a while: a hollow with its wick, a soft lip, wax run down its sides."""
    rnd = random.Random(seed); base = Vector(at); top = height
    runs = []
    count = 11
    for i in range(count):
        long = rnd.random() < 0.42
        runs.append((TAU * (i + rnd.uniform(-0.3, 0.3)) / count, rnd.uniform(0.17, 0.25), (rnd.uniform(0.42, 0.62) if long else rnd.uniform(0.2, 0.34)) * min(1.0, height), rnd.uniform(0.8, 1.15)))
    tilt, turn = rnd.uniform(0.02, 0.05), rnd.uniform(0, TAU)

    def side(a, z):
        coat = 0.0
        d = top - z
        for at_, w, length, thick in runs:
            off = (a - at_ + math.pi) % TAU - math.pi
            narrow = w * (1.25 - 0.55 * min(1, d / length))
            if d < length + 0.05:
                body = math.exp(-(off / narrow) ** 2 * 1.3)
                drop = math.exp(-((d - length + 0.055) / 0.062) ** 2) * 0.55 * math.exp(-(off / (narrow * 1.05)) ** 2 * 1.3)
                end = min(1, max(0, (length + 0.03 - d) / 0.05))
                coat = max(coat, (body * 0.9 * thick + drop) * end * 0.062)
        skirt = min(1, max(0, (0.15 - d) / 0.09)) * 0.045
        return radius * (1 + 0.012 * math.sin(3 * a + seed)) * (1 - 0.02 * d / height) + max(coat, skirt)

    seg, rows = 120, 84
    verts, faces = [], []
    def lip(a): return tilt * math.cos(a - turn) + 0.014 * math.sin(3 * a + seed * 1.7)
    for i in range(rows):
        z = top * i / (rows - 1)
        for s in range(seg):
            a = TAU * s / seg
            r = side(a, z); up = max(0, (z / top - 0.72) / 0.28)
            verts.append((r * math.cos(a), r * math.sin(a), z + lip(a) * up * up))
    # Over the lip and into the pool.
    inner = [(1.0, 0.018), (0.93, 0.030), (0.84, 0.020), (0.74, -0.018), (0.60, -0.050), (0.42, -0.064), (0.2, -0.066), (0.02, -0.062)]
    for share, h in inner:
        for s in range(seg):
            a = TAU * s / seg
            r = side(a, top) * share
            verts.append((r * math.cos(a), r * math.sin(a), top + h + lip(a) * share))
    total = rows + len(inner)
    for i in range(total - 1):
        for s in range(seg):
            t = (s + 1) % seg
            faces.append((i * seg + s, i * seg + t, (i + 1) * seg + t, (i + 1) * seg + s))
    verts = [Vector(v) + base for v in verts]

    def glow(co):
        d = top - (co.z - base.z)
        r = math.hypot(co.x - base.x, co.y - base.y)
        if d < 0.1 and r < radius * 0.9: return 0.62 + 0.38 * r / radius
        return min(1, 0.92 * math.exp(-max(0, d) / 0.34) * (1 + 1.6 * max(0, r - radius)))

    body = mesh_object(name, verts, faces, mats["wax"], glow=glow)
    mod = body.modifiers.new("less", "DECIMATE"); mod.ratio = tris / (len(body.data.polygons) * 2)
    bpy.context.view_layer.update()
    low = bpy.data.meshes.new_from_object(body.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    body.modifiers.clear(); body.data = low
    lean = rnd.uniform(-0.02, 0.02)
    wick = tube(name + "-wick", [(base.x, base.y, base.z + top - 0.08), (base.x + lean * 0.4, base.y, base.z + top + 0.03), (base.x + lean, base.y - 0.008, base.z + top + 0.13)], [0.026, 0.022, 0.017], mats["wick"], sides=8, steps=3,
                glow=lambda co: max(0, (co.z - base.z - top - 0.06) / 0.07))
    return [body, wick], (base.x + lean, base.y, base.z + top + 0.10)


CUP = [(0.0, 0.0), (0.19, 0.0), (0.225, 0.02), (0.235, 0.05), (0.215, 0.085), (0.20, 0.10), (0.25, 0.125), (0.315, 0.18), (0.352, 0.25), (0.365, 0.32), (0.385, 0.375), (0.45, 0.405), (0.53, 0.418),
       (0.555, 0.432), (0.562, 0.455), (0.552, 0.478), (0.525, 0.488), (0.45, 0.478), (0.38, 0.462), (0.34, 0.44), (0.325, 0.39), (0.31, 0.34), (0.0, 0.335)]


def cup(name, at, mat, k=1.0): return lathe(name, [(r * k, z * k) for r, z in CUP], mat, 48, at=at)


def garland(name, mat, radius, z0, slope, oval, reach, front=-math.pi / 2, size=1.0):
    """Laurel from a bud in the middle out to both sides, chased on the rim of a tray."""
    out = []
    def place_at(a, h):
        def surface(s, t):
            ang = a + s / (radius * oval)
            r = radius + slope * (h + t)
            return Vector((r * math.cos(ang) * oval, r * math.sin(ang), z0 + h + t)), Vector((math.cos(ang) / oval, math.sin(ang), -slope)).normalized()
        return surface
    def lay(a, h, length, width, lift, turn, tag):
        surface = place_at(a, h)
        def place(u, v, w):
            p, n = surface(u * math.cos(turn) - v * math.sin(turn), u * math.sin(turn) + v * math.cos(turn))
            return p + n * w
        ob = leaf(f"{name}-{tag}", place, length * size, width * size, lift, mat)
        out.append(face_out(ob, lambda c: Vector((c.x * 0.5, c.y * 0.5, c.z))))
    lay(front, -0.125 * size, 0.27, 0.16, 0.055, math.pi / 2, "bud")
    for side in (1, -1):
        steps = reach
        for i in range(steps):
            a = front + side * (0.16 + i * 0.155) * size / (radius * oval) * 1.0
            fade = 1 - 0.28 * i / steps
            for k, turn in enumerate((0.62, -0.62)):
                lay(a, 0.012 * math.sin(i), 0.2 * fade, 0.082 * fade, 0.034, turn if side > 0 else math.pi - turn, f"{side}-{i}-{k}")
        a = front + side * (0.16 + steps * 0.155) * size / (radius * oval)
        lay(a, 0.0, 0.17, 0.075, 0.03, 0 if side > 0 else math.pi, f"{side}-tip")
        stem = [place_at(front + side * (0.1 + (steps + 0.3) * 0.155 * t) * size / (radius * oval), 0)(0, 0.0) for t in [i / 8 for i in range(9)]]
        out.append(tube(f"{name}-{side}-stem", [p + n * 0.006 for p, n in stem], [0.014] * 8 + [0.006], mat, sides=6, steps=2))
    return out


TRAY = [(0.0, 0.0), (1.02, 0.0), (1.06, 0.012), (1.075, 0.04), (1.06, 0.065), (1.10, 0.09), (1.215, 0.37), (1.25, 0.395), (1.29, 0.41), (1.305, 0.435), (1.295, 0.465), (1.26, 0.478), (1.215, 0.465), (1.185, 0.43),
        (1.13, 0.27), (1.07, 0.155), (0.98, 0.115), (0.7, 0.10), (0.0, 0.095)]


def spiral(centre, r0, r1, start, turns, steps, flip=1):
    """Points of a scroll that winds in, in the xz plane."""
    return [(centre[0] + flip * (r0 + (r1 - r0) * t) * math.cos(start + turns * TAU * t), centre[1], centre[2] + (r0 + (r1 - r0) * t) * math.sin(start + turns * TAU * t)) for t in [i / steps for i in range(steps + 1)]]


def chamberstick(mats):
    b = mats["brass"]
    parts = [lathe("tray", TRAY, b, 84)] + garland("laurel", b, 1.16, 0.225, 0.41, 1.0, 3, size=1.5)
    parts.append(lathe("stem", [(0.0, 0.07), (0.36, 0.07), (0.385, 0.12), (0.37, 0.145), (0.30, 0.19), (0.235, 0.28), (0.195, 0.40), (0.18, 0.52), (0.185, 0.60), (0.215, 0.635), (0.225, 0.665), (0.205, 0.70), (0.17, 0.735), (0.0, 0.735)], b, 48))
    parts.append(cup("cup", (0, 0, 0.72), b))
    # The ring for a finger, its foot riveted to the rim.
    loop = [(1.07, 0.10, 0.34), (0.98, 0.07, 0.47), (1.00, 0.0, 0.72), (1.04, 0, 0.98), (1.17, 0, 1.20), (1.38, 0, 1.27), (1.58, 0, 1.17), (1.68, 0, 0.96), (1.62, 0, 0.74), (1.47, 0, 0.58), (1.37, 0, 0.45), (1.375, 0, 0.33), (1.45, 0, 0.29), (1.50, 0, 0.35)]
    parts.append(tube("ring", loop, [0.030, 0.045, 0.058, 0.064, 0.074, 0.080, 0.076, 0.068, 0.060, 0.054, 0.050, 0.046, 0.040, 0.030], b, sides=16, steps=7))
    parts.append(ball("ring-end", (1.475, 0, 0.345), 0.055, b))
    wax_, flame = candle("candle", (0, 0, 1.06), 0.30, 1.04, 5, mats)
    return parts + wax_, [flame]


def scroll_arm(name, x0, mat, side, thick=0.062):
    """From the middle under the cup and out to a rolled end."""
    path = [(0.10, 0, 0.40), (0.36, 0, 0.27), (0.68, 0, 0.27), (1.02, 0, 0.24), (1.34, 0, 0.34), (1.50, 0, 0.58), (1.42, 0, 0.80), (1.24, 0, 0.84), (1.13, 0, 0.72), (1.19, 0, 0.61), (1.29, 0, 0.64)]
    radii = [0.05, 0.062, 0.072, 0.078, 0.074, 0.066, 0.058, 0.05, 0.044, 0.04, 0.046]
    return tube(name, [(side * x, y, z) for x, y, z in path], radii, mat, sides=12, steps=5)


def pair_stick(mats):
    """Two candles on an oval tray, a lily between them."""
    b = mats["brass"]
    parts = [lathe("tray", [(r * 0.88, z * 0.82) for r, z in TRAY], b, 84, oval=1.36)] + garland("laurel", b, 1.02, 0.185, 0.43, 1.36, 4, size=1.25)
    flames = []
    for side in (1, -1):
        parts.append(scroll_arm(f"arm{side}", 0, b, side))
        parts.append(tube(f"neck{side}", [(side * 0.80, 0, 0.26), (side * 0.845, 0, 0.42), (side * 0.85, 0, 0.60)], [0.085, 0.075, 0.095], b, sides=14, steps=4))
        inner = [(0.70, -0.02, 0.36), (0.58, -0.04, 0.56), (0.42, -0.05, 0.66), (0.27, -0.05, 0.60), (0.21, -0.05, 0.47), (0.29, -0.05, 0.38), (0.37, -0.05, 0.44), (0.32, -0.05, 0.50)]
        parts.append(tube(f"curl{side}", [(side * x, y, z) for x, y, z in inner], [0.03, 0.042, 0.05, 0.048, 0.042, 0.036, 0.034, 0.04], b, sides=10, steps=5))
        parts.append(cup(f"cup{side}", (side * 0.85, 0, 0.56), b, 0.84))
        made, flame = candle(f"candle{side}", (side * 0.85, 0, 0.845), 0.245, 0.86, 11 + side, mats, tris=2400)
        parts += made; flames.append(flame)
    # The lily: three petals over a bead, in front of the scrolls.
    for k, (turn, length, width) in enumerate(((0, 0.56, 0.25), (0.72, 0.38, 0.17), (-0.72, 0.38, 0.17))):
        for back in (False, True):
            def place(u, v, w, turn=turn, back=back):
                y = -0.07 - w if not back else -0.05 + w * 0.6
                return Vector((u * math.sin(turn) + v * math.cos(turn), y, 0.50 + u * math.cos(turn) - v * math.sin(turn)))
            parts.append(face_out(leaf(f"lily{k}{back}", place, length, width, 0.07, b), lambda c: Vector((c.x, -0.06, c.z))))
    parts.append(ball("lily-bead", (0, -0.06, 0.49), 0.062, b))
    parts.append(tube("lily-foot", [(0, -0.05, 0.50), (0, -0.05, 0.34), (0, -0.02, 0.10)], [0.045, 0.05, 0.08], b, sides=10, steps=3))
    return parts, flames


def candelabrum(mats):
    """Three candles on a turned stem."""
    b = mats["brass"]
    foot = [(0.0, 0.0), (0.72, 0.0), (0.755, 0.02), (0.76, 0.055), (0.73, 0.085), (0.70, 0.10), (0.665, 0.16), (0.56, 0.235), (0.40, 0.285), (0.24, 0.325), (0.155, 0.39), (0.125, 0.47), (0.13, 0.52), (0.185, 0.555), (0.195, 0.59), (0.165, 0.625),
            (0.11, 0.66), (0.10, 0.70), (0.145, 0.78), (0.19, 0.89), (0.195, 0.98), (0.155, 1.09), (0.105, 1.17), (0.095, 1.22), (0.15, 1.25), (0.185, 1.285), (0.185, 1.335), (0.15, 1.37), (0.10, 1.40), (0.088, 1.48), (0.095, 1.56), (0.12, 1.60), (0.0, 1.60)]
    parts = [lathe("stem", foot, b, 56)]
    for i in range(8):
        a = TAU * (i + 0.5) / 8
        def place(u, v, w, a=a):
            r = 0.66 - u; z = 0.165 + 0.115 * (u / 0.42) ** 0.8
            out = Vector((math.cos(a), math.sin(a), 0)); side = Vector((-math.sin(a), math.cos(a), 0))
            return out * (r + w * 0.45) + side * v + Vector((0, 0, z + w * 0.9))
        parts.append(face_out(leaf(f"foot-leaf{i}", place, 0.44, 0.27, 0.05, b), lambda c: Vector((c.x * 0.6, c.y * 0.6, 0))))
    flames = []
    parts.append(cup("cup0", (0, 0, 1.56), b, 0.70))
    made, flame = candle("candle0", (0, 0, 1.79), 0.20, 0.66, 21, mats, tris=1700)
    parts += made; flames.append(flame)
    for side in (1, -1):
        arm = [(0.12, 0, 1.31), (0.32, 0, 1.16), (0.58, 0, 0.98), (0.86, 0, 0.94), (1.06, 0, 1.06), (1.10, 0, 1.22)]
        parts.append(tube(f"arm{side}", [(side * x, y, z) for x, y, z in arm], [0.05, 0.062, 0.068, 0.066, 0.06, 0.075], b, sides=12, steps=6))
        curl = [(0.60, 0, 0.97), (0.44, 0, 0.84), (0.33, 0, 0.90), (0.34, 0, 1.02), (0.43, 0, 1.03), (0.44, 0, 0.95)]
        parts.append(tube(f"curl{side}", [(side * x, y, z) for x, y, z in curl], [0.045, 0.046, 0.042, 0.036, 0.032, 0.038], b, sides=10, steps=5))
        top = [(0.24, 0, 1.22), (0.34, 0, 1.38), (0.50, 0, 1.40), (0.56, 0, 1.29), (0.48, 0, 1.23), (0.43, 0, 1.29)]
        parts.append(tube(f"top{side}", [(side * x, y, z) for x, y, z in top], [0.036, 0.04, 0.038, 0.034, 0.03, 0.036], b, sides=10, steps=5))
        parts.append(cup(f"cup{side}", (side * 1.10, 0, 1.18), b, 0.66))
        made, flame = candle(f"candle{side}", (side * 1.10, 0, 1.40), 0.185, 0.60, 30 + side, mats, tris=1500)
        parts += made; flames.append(flame)
    return parts, flames


def prism(name, rings, mat, sides=6, turn=0.0, at=(0, 0, 0), glow=None):
    """A lathe with flat sides, one of them to the front."""
    verts, faces = [], []
    for r, z in rings:
        for s in range(sides):
            a = -math.pi / 2 + math.pi / sides + TAU * s / sides + turn
            verts.append((r * math.cos(a) + at[0], r * math.sin(a) + at[1], z + at[2]))
    for i in range(len(rings) - 1):
        for s in range(sides):
            t = (s + 1) % sides
            faces.append((i * sides + s, i * sides + t, (i + 1) * sides + t, (i + 1) * sides + s))
    ob = mesh_object(name, verts, faces, mat, glow=glow)
    return sharpen(ob, 30)


def bevelled(ob, width, segments=2):
    mod = ob.modifiers.new("edge", "BEVEL"); mod.width = width; mod.segments = segments; mod.limit_method = "ANGLE"; mod.angle_limit = math.radians(35); mod.harden_normals = True
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    ob.modifiers.clear(); ob.data = mesh
    return ob


def bar(name, a, b, width, deep, mat, out):
    """A square bar from a to b, its face turned to `out`."""
    a, b, out = Vector(a), Vector(b), Vector(out).normalized(); along = (b - a).normalized(); side = along.cross(out).normalized(); out = side.cross(along)
    v = [p + side * sx * width / 2 + out * sy * deep / 2 for p in (a, b) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    f = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    ob = mesh_object(name, v, f, mat, smooth=True)
    bm = bmesh.new(); bm.from_mesh(ob.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(ob.data); bm.free()
    return bevelled(ob, min(width, deep) * 0.22)


def link(name, z, turn, mat, long=0.30, wide=0.17, thick=0.034):
    points = []
    for i in range(20):
        a = TAU * i / 20
        x, h = wide / 2 * math.cos(a), (long - wide) / 2 * (1 if math.sin(a) > 0 else -1) * min(1, abs(math.sin(a)) * 3) + wide / 2 * math.sin(a)
        points.append((x * math.cos(turn), x * math.sin(turn), z + h))
    verts, faces, sides = [], [], 8
    n = len(points); P = [Vector(p) for p in points]; flat = Vector((-math.sin(turn), math.cos(turn), 0))
    for i in range(n):
        t = (P[(i + 1) % n] - P[i - 1]).normalized(); o = t.cross(flat)
        for s in range(sides):
            a = TAU * s / sides; verts.append(P[i] + o * math.cos(a) * thick + flat * math.sin(a) * thick)
    for i in range(n):
        j = (i + 1) % n
        for s in range(sides):
            t = (s + 1) % sides; faces.append((i * sides + s, i * sides + t, j * sides + t, j * sides + s))
    ob = mesh_object(name, verts, faces, mat)
    bm = bmesh.new(); bm.from_mesh(ob.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(ob.data); bm.free()
    return ob


def lantern(mats):
    """Hangs from the beam at z 0: a plate, a chain, six panes of old glass under a ribbed hood."""
    i, g = mats["iron"], mats["glass"]
    parts = [lathe("plate", [(0.0, 0.0), (0.46, 0.0), (0.475, -0.02), (0.46, -0.05), (0.40, -0.075), (0.385, -0.13), (0.34, -0.17), (0.16, -0.185), (0.10, -0.21), (0.07, -0.26), (0.0, -0.27)][::-1], i, 40)]
    for k in range(4): parts.append(link(f"link{k}", -0.36 - 0.230 * k, (0.25 if k % 2 == 0 else math.pi / 2 + 0.25), i))
    parts.append(link("ring", -1.243, 0.1, i, 0.22, 0.20, 0.036))
    hood = [(0.0, -1.25), (0.07, -1.26), (0.10, -1.31), (0.085, -1.35), (0.135, -1.38), (0.155, -1.43), (0.14, -1.47), (0.27, -1.51), (0.43, -1.60), (0.53, -1.72), (0.57, -1.85), (0.575, -1.90), (0.0, -1.90)]
    parts.append(lathe("hood", hood[::-1], i, 48))
    for k in range(6):  # ribs down the hood, on the corners
        a = -math.pi / 2 + math.pi / 6 + TAU * k / 6
        pts = [(r * math.cos(a), r * math.sin(a), z) for r, z in ((0.20, -1.475), (0.34, -1.535), (0.47, -1.63), (0.555, -1.74), (0.60, -1.88))]
        parts.append(tube(f"rib{k}", pts, [0.016, 0.022, 0.026, 0.028, 0.03], i, sides=8, steps=4))
    parts.append(bevelled(prism("eaves", [(0.0, -1.86), (0.62, -1.86), (0.75, -1.93), (0.76, -1.985), (0.70, -2.02), (0.0, -2.02)][::-1], i), 0.012))
    high, low, r0, r1 = -2.02, -2.98, 0.655, 0.585
    corner = lambda k, r, z: Vector((r * math.cos(-math.pi / 2 + math.pi / 6 + TAU * k / 6), r * math.sin(-math.pi / 2 + math.pi / 6 + TAU * k / 6), z))
    c6 = math.cos(math.pi / 6)
    for k in range(6):
        a, b = corner(k, r0 - 0.03, high), corner(k, r1 - 0.03, low)
        parts.append(bar(f"post{k}", a, b, 0.085, 0.085, i, Vector((a.x, a.y, 0))))
        for z, r in ((high - 0.045, r0 - 0.035), (low + 0.045, r1 - 0.035)):
            p, q = corner(k, r, z), corner(k + 1, r, z); m = (p + q) / 2
            parts.append(bar(f"rail{k}{z}", p, q, 0.085, 0.07, i, Vector((m.x, m.y, 0))))
        # The pane, set behind its frame, brightest before the flame.
        q = [corner(k, r0 - 0.075, high), corner(k + 1, r0 - 0.075, high), corner(k + 1, r1 - 0.075, low), corner(k, r1 - 0.075, low)]
        verts, faces, n = [], [], 12
        for y in range(n + 1):
            for x in range(n + 1):
                u, v = x / n, y / n
                verts.append((q[0] * (1 - u) + q[1] * u) * (1 - v) + (q[3] * (1 - u) + q[2] * u) * v)
        for y in range(n):
            for x in range(n):
                e = y * (n + 1) + x; faces.append((e, e + n + 1, e + n + 2, e + 1))
        middle = (q[0] + q[1] + q[2] + q[3]) / 4 + Vector((0, 0, -0.10))
        pane = mesh_object(f"pane{k}", verts, faces, g, glow=lambda c, m=middle: math.exp(-((c - m).length / 0.40) ** 2))
        parts.append(face_out(pane, lambda c: Vector((0, 0, c.z))))
        for z in (high - 0.045, low + 0.045): parts.append(ball(f"rivet{k}{z}", tuple(corner(k, (r0 if z > -2.5 else r1) + 0.012, z)), 0.026, i, segments=10))
    parts.append(bevelled(prism("sill", [(0.0, -2.96), (0.60, -2.96), (0.69, -2.99), (0.70, -3.04), (0.62, -3.09), (0.0, -3.09)][::-1], i), 0.012))
    bowl = [(0.0, -3.05), (0.52, -3.07), (0.51, -3.14), (0.44, -3.25), (0.30, -3.34), (0.15, -3.385), (0.10, -3.40), (0.085, -3.44), (0.115, -3.47), (0.145, -3.53), (0.13, -3.60), (0.07, -3.655), (0.045, -3.68), (0.0, -3.69)]
    parts.append(lathe("bowl", bowl[::-1], i, 40))
    return parts, [(0, -(r1 - 0.075) * c6 - 0.02, -2.80)]


def mug(mats):
    """A pewter tankard, two bands round it, its handle to the left."""
    p = mats["pewter"]
    body = [(0.0, 0.0), (0.98, 0.0), (1.03, 0.02), (1.05, 0.06), (1.03, 0.10), (0.985, 0.16), (0.93, 0.30), (0.875, 0.46), (0.86, 0.53), (0.885, 0.545), (0.90, 0.575), (0.885, 0.605), (0.855, 0.62), (0.835, 0.80), (0.815, 1.10), (0.805, 1.40),
            (0.805, 1.55), (0.832, 1.565), (0.848, 1.595), (0.832, 1.625), (0.806, 1.64), (0.81, 1.85), (0.825, 2.10), (0.845, 2.24), (0.868, 2.265), (0.872, 2.295), (0.85, 2.318), (0.815, 2.318), (0.785, 2.295), (0.765, 2.20), (0.745, 1.60), (0.75, 0.90), (0.76, 0.30), (0.70, 0.20), (0.0, 0.19)]
    parts = [lathe("body", body, p, 72)]
    grip = [(-0.78, 0, 1.96), (-0.96, 0, 2.03), (-1.20, 0, 2.00), (-1.42, 0, 1.80), (-1.50, 0, 1.45), (-1.42, 0, 1.08), (-1.24, 0, 0.82), (-1.02, 0, 0.72), (-0.80, 0, 0.74)]
    parts.append(tube("grip", grip, [0.085, 0.078, 0.088, 0.098, 0.096, 0.088, 0.08, 0.074, 0.09], p, sides=16, steps=7, flat=1.25))
    parts.append(ball("thumb", (-0.90, 0, 2.17), 0.075, p)); parts.append(tube("thumb-foot", [(-0.92, 0, 2.02), (-0.90, 0, 2.14)], [0.05, 0.04], p, sides=10, steps=3))
    return parts, []


def log(name, a, b, radius, seed, mats):
    """A split log burnt half through: bark in ridges, sawn ends, its underside alight."""
    a, b = Vector(a), Vector(b); axis = (b - a); long = axis.length; axis.normalize()
    up = Vector((0, 0, 1)); side = axis.cross(up).normalized(); up = side.cross(axis)
    rnd = random.Random(seed); shift = Vector((seed * 3.1, seed * 1.7, 0))
    seg, rows, verts, faces, ends = 40, 34, [], [], []
    def ring(t, k):
        out = []
        for s in range(seg):
            ang = TAU * s / seg
            n = Vector((math.cos(ang) * 2.2, math.sin(ang) * 2.2, t * long * 0.9)) + shift
            ridge = abs(noise.noise(Vector((n.x * 2.6, n.y * 2.6, n.z * 0.7)))) * 0.16
            r = radius * k * (0.90 + 0.13 * noise.noise(n * 0.8) + ridge) * (1 - 0.10 * abs(t * 2 - 1) ** 3)
            bow = 0.05 * math.sin(math.pi * t + seed)
            out.append(a + axis * long * t + side * (math.cos(ang) * r + bow) + up * (math.sin(ang) * r))
        return out
    for i in range(rows): verts += ring(i / (rows - 1), 1)
    for i in range(rows - 1):
        for s in range(seg):
            t = (s + 1) % seg; faces.append((i * seg + s, i * seg + t, (i + 1) * seg + t, (i + 1) * seg + s))
    for first in (True, False):
        base = 0 if first else (rows - 1) * seg; last = base
        for k in (0.9, 0.6, 0.3, 0.02):
            start = len(verts); verts += [v + axis * (-0.02 if first else 0.02) * (1 - k) for v in ring(0 if first else 1, k)]
            for s in range(seg):
                t = (s + 1) % seg; f = (last + s, last + t, start + t, start + s); faces.append(f if not first else tuple(reversed(f)))
            last = start
    def glow(c):
        t = (c - a).dot(axis) / long; under = 0.5 - 0.5 * (c - (a + axis * long * t)).normalized().dot(up)
        return min(1, max(0, under * 1.25 - 0.18 + 0.35 * noise.noise(c * 2.3 + shift)))
    ob = mesh_object(name, verts, faces, mats["bark"], glow=glow)
    bm = bmesh.new(); bm.from_mesh(ob.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(ob.data); bm.free()
    return ob


def hearth(mats):
    """Three logs on a bed of embers."""
    parts = [log("back", (-1.35, 0.42, 0.34), (1.45, 0.34, 0.30), 0.21, 4, mats), log("left", (-1.62, -0.10, 0.20), (-0.18, 0.26, 0.82), 0.23, 1, mats), log("right", (-0.22, -0.02, 0.66), (1.46, -0.22, 0.20), 0.25, 2, mats), log("low", (-0.95, -0.34, 0.12), (0.28, -0.40, 0.14), 0.13, 7, mats)]
    rnd = random.Random(5)
    for k in range(64):
        x = rnd.gauss(0, 0.78); y = rnd.uniform(-0.55, 0.45); r = rnd.uniform(0.045, 0.125)
        if abs(x) > 1.75: continue
        bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
        for v in bm.verts: v.co *= 1 + 0.55 * noise.noise(v.co * 9 + Vector((k, 0, 0))); v.co.z *= 0.72
        heat = max(0.1, 1 - abs(x) / 1.9) * rnd.uniform(0.55, 1)
        ob = mesh_object(f"ember{k}", [v.co + Vector((x, y, r * 0.45)) for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], mats["ember"], glow=lambda c, h=heat: h)
        bm.free(); parts.append(ob)
    return parts, []


def stub(mats):
    """A short candle on a pewter plate: the two on the far table."""
    plate = [(0.0, 0.0), (0.50, 0.0), (0.62, 0.035), (0.70, 0.085), (0.70, 0.11), (0.66, 0.11), (0.55, 0.065), (0.0, 0.06)]
    made, flame = candle("candle", (0, 0, 0.05), 0.46, 0.92, 9, mats, tris=1400)
    return [lathe("plate", plate, mats["brass"], 40)] + made, [flame]


def saucer(mats):
    """The candle on the table while you play, seen from above: a broad dish, a deep cup, a ring to carry it by."""
    b = mats["brass"]
    dish = [(0.0, 0.0), (0.62, 0.0), (0.66, 0.02), (0.66, 0.06), (0.86, 0.11), (1.12, 0.21), (1.27, 0.315), (1.315, 0.345), (1.33, 0.38), (1.31, 0.41), (1.27, 0.41), (1.21, 0.375), (1.06, 0.27), (0.82, 0.175), (0.62, 0.135), (0.0, 0.12)]
    holder = [(0.0, 0.10), (0.50, 0.10), (0.53, 0.13), (0.51, 0.17), (0.43, 0.20), (0.385, 0.25), (0.39, 0.38), (0.42, 0.46), (0.475, 0.51), (0.495, 0.54), (0.485, 0.57), (0.45, 0.58), (0.41, 0.555), (0.37, 0.48), (0.35, 0.40), (0.0, 0.38)]
    parts = [lathe("dish", dish, b, 84), lathe("holder", holder, b, 52)]
    ring = [(-1.58 + 0.27 * math.cos(TAU * k / 16), 0.27 * math.sin(TAU * k / 16), 0.40 + 0.05 * math.cos(TAU * k / 16)) for k in range(17)]
    parts.append(tube("ring", ring, [0.058] * 17, b, sides=12, steps=3))
    parts.append(tube("lug", [(-1.16, 0, 0.30), (-1.28, 0, 0.37), (-1.36, 0, 0.41)], [0.10, 0.085, 0.07], b, sides=10, steps=4))
    made, flame = candle("candle", (0, 0, 0.42), 0.335, 1.85, 15, mats, tris=3200)
    return parts + made, [flame]


BUILD = {"candle1": chamberstick, "candle2": pair_stick, "candle3": candelabrum, "lantern": lantern, "mug": mug, "hearth": hearth, "stub": stub, "board": saucer}


# ---------------------------------------------------------------- bake and write

def join(parts, name):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts: p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    with bpy.context.temp_override(active_object=parts[0], object=parts[0], selected_objects=parts, selected_editable_objects=parts): bpy.ops.object.join()
    ob = parts[0]; ob.name = name; ob.data.name = name
    return ob


def unwrap(ob, margin=0.0035):
    bpy.context.view_layer.objects.active = ob; ob.select_set(True)
    if not ob.data.uv_layers: ob.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=margin, area_weight=0.3, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    mod = ob.modifiers.new("tri", "TRIANGULATE"); mod.keep_custom_normals = True
    bpy.ops.object.modifier_apply(modifier="tri")


def write_mesh(ob, flames, path):
    """Little endian, deflated: u32 vertices, u32 indices, u32 flames, 3 f32 low corner, 3 f32 size, flames as 3 f32; then for each vertex
    u16 x 3 place, i16 x 3 normal, i16 x 4 tangent, u16 x 2 uv; then u16 indices."""
    mesh = ob.data; mesh.calc_loop_triangles(); mesh.calc_tangents(uvmap=mesh.uv_layers.active.name)
    n = len(mesh.loops)
    co = np.empty(len(mesh.vertices) * 3, np.float32); mesh.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    vi = np.empty(n, np.int32); mesh.loops.foreach_get("vertex_index", vi)
    nr = np.empty(n * 3, np.float32); mesh.loops.foreach_get("normal", nr); nr = nr.reshape(-1, 3)
    tg = np.empty(n * 3, np.float32); mesh.loops.foreach_get("tangent", tg); tg = tg.reshape(-1, 3)
    sg = np.empty(n, np.float32); mesh.loops.foreach_get("bitangent_sign", sg)
    uv = np.empty(n * 2, np.float32); mesh.uv_layers.active.data.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
    low = co.min(0); size = co.max(0) - low
    def turn(v): return np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1)  # y up
    pos = np.clip(np.round((co[vi] - low) / size * 65535), 0, 65535).astype(np.uint16)
    pos = np.stack([pos[:, 0], pos[:, 2], 65535 - pos[:, 1]], 1)
    q = lambda v: np.clip(np.round(v * 32767), -32767, 32767).astype(np.int16)
    rows = np.concatenate([pos.view(np.int16), q(turn(nr)), q(turn(tg)), q(sg)[:, None], np.clip(np.round(np.stack([uv[:, 0], 1 - uv[:, 1]], 1) * 65535), 0, 65535).astype(np.uint16).view(np.int16)], 1)
    packed, index = np.unique(rows, axis=0, return_inverse=True)
    tri = np.empty(len(mesh.loop_triangles) * 3, np.int32); mesh.loop_triangles.foreach_get("loops", tri)
    index = index.reshape(-1)[tri]
    assert len(packed) < 65536, len(packed)
    corner = (low[0], low[2], -(low[1] + size[1])); span = (size[0], size[2], size[1])
    data = struct.pack("<3I6f", len(packed), len(index), len(flames), *corner, *span)
    for f in flames: data += struct.pack("<3f", f[0], f[2], -f[1])
    data += packed.astype("<i2").tobytes() + index.astype("<u2").tobytes()
    squeeze = zlib.compressobj(9, zlib.DEFLATED, -15); data = squeeze.compress(data) + squeeze.flush()
    open(path, "wb").write(data)
    return {"vertices": len(packed), "triangles": len(index) // 3, "bytes": len(data), "size": [round(float(s), 3) for s in span]}


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    def option(key, fallback): return int(args[args.index(key) + 1]) if key in args else fallback
    res, samples = option("--res", 1024), option("--samples", 24)
    words = [a for i, a in enumerate(args) if not a.startswith("--") and not (i and args[i - 1] in ("--res", "--samples"))]
    out = os.path.abspath(words[0]); os.makedirs(out, exist_ok=True)
    sys.path.insert(0, os.path.expanduser("~/.claude/skills/blender-texture-baking/scripts")); import bake_maps
    for name in words[1:] or BUILD:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        sc = bpy.context.scene; sc.render.engine = "CYCLES"
        mats = {"brass": brass(), "wax": wax("wax"), "glass": glass("glass"), "bark": bark("bark"), "ember": ember("ember"),
                "iron": metal("iron", rgb(0.30, 0.175, 0.085), rgb(0.085, 0.046, 0.024), rgb(0.012, 0.006, 0.004), rough=(0.34, 0.52, 0.8), hammer=0.16),
                "pewter": metal("pewter", rgb(0.42, 0.385, 0.35), rgb(0.24, 0.215, 0.19), rgb(0.03, 0.022, 0.018), rough=(0.30, 0.47, 0.72), hammer=0.10, grime=0.10),
                "wick": plain("wick", rgb(0.012, 0.006, 0.003), 0.95, glow=rgb(0.55, 0.10, 0.01))}
        parts, flames = BUILD[name](mats)
        ob = join(parts, name); unwrap(ob)
        info = write_mesh(ob, flames, f"{out}/{name}.mesh")
        baked = bake_maps.run(low=name, maps=["basecolor", "roughness", "metallic", "ao", "normal", "emit"], res=res, samples=samples, margin_px=8, out=out, name=name, pack_orm=True)
        if "--blend" in args: bpy.ops.wm.save_as_mainfile(filepath=f"{out}/{name}.blend", compress=True)
        print("@@", name, info, baked.get("device"), sorted(baked["maps"]))


main()
