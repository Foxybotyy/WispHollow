"""Procedural trees for Wisp Hollow, built in Blender from Poly Haven photo atlases.

Run inside Blender (exec). Produces GLBs with three LOD meshes per tree:
  <name>_LOD0 / _LOD1 / _LOD2. Materials are named so Godot can bind textures:
  bark_redwood, bark_fir, bark_branch, leaf_fir, bark_birch, leaf_broad.
Vertex colour: R = wind flex (0 trunk .. 1 tips), G = per-tree phase, B = crown AO.
"""
import bpy, math, random
from mathutils import Vector, Matrix, Quaternion

ROOT = r"C:\Users\badfo\Documents\WispHollow"
OUT = ROOT + r"\game\assets\trees"

FIR_SPRIGS = [  # u0, v0, u1, v1 (v down), stem base at v1
    (0.302, 0.397, 0.647, 0.778), (0.631, 0.449, 0.960, 0.833), (0.649, 0.037, 0.941, 0.372),
    (0.212, 0.043, 0.432, 0.314), (0.490, 0.257, 0.634, 0.403)]
FIR_BARK_STRIP = (0.0, 0.0, 0.2, 1.0)
LEAF_SPRAYS = [(0.545, 0.035, 0.855, 0.685)]
LEAF_TWIG = (0.40, 0.07, 0.55, 0.72)


class Builder:
    def __init__(self):
        self.mats = []
        self.v = []; self.f = []; self.uv = []; self.col = []; self.nrm = []; self.fm = []

    def mat(self, name):
        if name not in self.mats:
            self.mats.append(name)
        return self.mats.index(name)

    def add_vert(self, p, color, normal=None):
        self.v.append(tuple(p)); self.col.append(color); self.nrm.append(normal)
        return len(self.v) - 1

    def face(self, idx, uvs, mat, normals=None):
        self.f.append(tuple(idx)); self.uv.append(uvs); self.fm.append(mat)

    def build(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        me.update()
        uvl = me.uv_layers.new(name="UVMap")
        li = 0
        for poly, uvs in zip(me.polygons, self.uv):
            for k, loop in enumerate(poly.loop_indices):
                uvl.data[loop].uv = uvs[k]
        ca = me.color_attributes.new(name="Col", type='FLOAT_COLOR', domain='POINT')
        for i, c in enumerate(self.col):
            ca.data[i].color = (c[0], c[1], c[2], 1.0)
        me.color_attributes.active_color = ca
        for poly, m in zip(me.polygons, self.fm):
            poly.material_index = m
            poly.use_smooth = True
        for mn in self.mats:
            mat = bpy.data.materials.get(mn) or bpy.data.materials.new(mn)
            me.materials.append(mat)
        # custom normals: per vertex where given, else computed
        me.update()
        base = [v.normal.copy() for v in me.vertices]
        cn = [Vector(n).normalized() if n is not None else base[i] for i, n in enumerate(self.nrm)]
        me.normals_split_custom_set_from_vertices(cn)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def frame_from_dir(d):
    d = d.normalized()
    up = Vector((0, 0, 1)) if abs(d.z) < 0.95 else Vector((1, 0, 0))
    x = d.cross(up).normalized()
    y = x.cross(d).normalized()
    return x, y


def tube(b, pts, radii, segs, mat, uv_rect, u_rep, v_len, color_fn, cap=False):
    """Generalised cylinder along pts (Vector list). uv_rect maps the bark region."""
    u0, v0, u1, v1 = uv_rect
    rings = []
    acc = 0.0
    for i, p in enumerate(pts):
        if i > 0:
            acc += (p - pts[i - 1]).length
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])
        x, y = frame_from_dir(d)
        ring = []
        for j in range(segs + 1):
            a = j / segs * math.tau
            nrm = (x * math.cos(a) + y * math.sin(a))
            r = radii[i](a) if callable(radii[i]) else radii[i]
            ring.append((b.add_vert(p + nrm * r, color_fn(i / max(len(pts) - 1, 1), p)), j / segs, acc))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for j in range(segs):
            a, bb = rings[i][j], rings[i][j + 1]
            c, d = rings[i + 1][j + 1], rings[i + 1][j]
            def uvp(t):
                return (u0 + (u1 - u0) * t[1] * u_rep, -(t[2] / v_len))
            b.face([a[0], bb[0], c[0], d[0]], [uvp(a), uvp(bb), uvp(c), uvp(d)], mat)
    return rings


def card(b, base, grow, normal, length, aspect, region, mat, color, crown_n, flip=False):
    """Quad with the sprig stem at `base`, growing along `grow`, facing roughly `normal`."""
    grow = grow.normalized()
    side = grow.cross(normal).normalized()
    w = length * aspect
    p0 = base - side * w * 0.5 - grow * length * 0.06
    p1 = base + side * w * 0.5 - grow * length * 0.06
    p2 = p1 + grow * length
    p3 = p0 + grow * length
    u0, v0, u1, v1 = region
    if flip:
        u0, u1 = u1, u0
    uvs = [(u0, 1 - v1), (u1, 1 - v1), (u1, 1 - v0), (u0, 1 - v0)]
    ids = []
    for p in (p0, p1, p2, p3):
        n = (crown_n(p) * 0.7 + normal.normalized() * 0.3).normalized()
        ids.append(b.add_vert(p, color(p), n))
    b.face(ids, uvs, mat)


def conifer(seed, kind="redwood", lod=0):
    rnd = random.Random(seed)
    b = Builder()
    if kind == "redwood":
        H = rnd.uniform(34, 46); R0 = H * rnd.uniform(0.02, 0.025); crown0 = rnd.uniform(0.32, 0.45)
        bark = "bark_redwood"; crown_r = H * 0.165
    else:
        H = rnd.uniform(13, 22); R0 = H * rnd.uniform(0.016, 0.02); crown0 = rnd.uniform(0.08, 0.2)
        bark = "bark_fir"; crown_r = H * 0.24
    phase = rnd.random()
    lean = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) * 0.012
    segs = [16, 9, 6][lod]
    nring = [26, 14, 8][lod]
    pts = [Vector((0, 0, -0.6)) + Vector((lean.x * (t * H) ** 1.3, lean.y * (t * H) ** 1.3, t * (H + 0.6))) for t in [i / (nring - 1) for i in range(nring)]]
    lobes = rnd.randint(4, 7); lp = rnd.random() * 6

    def rad(i):
        t = i / (nring - 1)
        z = t * H
        base = R0 * (1 - t) ** 0.85 + 0.03
        flare = 1 + 0.9 * max(0.0, 1 - z / (2.4 if kind == "redwood" else 1.2)) ** 2
        return lambda a, base=base, flare=flare, z=z: base * flare * (1 + 0.22 * max(0.0, 1 - z / 3.0) * (0.5 + 0.5 * math.sin(lobes * a + lp)) + 0.03 * math.sin(a * 3 + z))

    def tcol(t, p):
        return (min(1, (p.z / H) ** 2 * 0.35), phase, 0.55 + 0.45 * (p.z / H))
    m_bark = b.mat(bark)
    tube(b, pts, [rad(i) for i in range(nring)], segs, m_bark, (0, 0, 1, 1), max(1, round(math.tau * R0 / 1.4)), 2.2, tcol)

    def axis_at(z):
        t = min(max(z / H, 0), 1)
        return Vector((lean.x * (t * H) ** 1.3, lean.y * (t * H) ** 1.3, z))

    def crown_profile(t):  # t: 0 crown base .. 1 top
        if kind == "redwood":
            return crown_r * (0.55 + 0.45 * math.sin(min(t * 1.4, 1) * math.pi * 0.5)) * (1 - t) ** 0.75
        return crown_r * (1 - t) ** 1.05

    def crown_n(p):
        a = axis_at(p.z)
        o = p - a
        o.z = 0
        return (o.normalized() * 0.85 + Vector((0, 0, 0.55))).normalized() if o.length > 1e-3 else Vector((0, 0, 1))

    def ao(p):
        a = axis_at(p.z)
        o = (p - a); o.z = 0
        t = (p.z / H - crown0) / (1 - crown0)
        cr = max(crown_profile(min(max(t, 0), 1)), 0.3)
        return min(1.0, 0.25 + 0.75 * (o.length / cr) ** 1.2) * (0.75 + 0.25 * min(max(t, 0), 1))

    m_br = b.mat("bark_branch")
    m_lf = b.mat("leaf_fir")
    card_keep = [1.0, 0.42, 0.2][lod]
    card_scale = [1.0, 1.4, 2.2][lod]
    whorl_gap = [0.34, 0.5, 0.9][lod] if kind == "redwood" else [0.3, 0.45, 0.8][lod]
    z = H * crown0
    while z < H - 0.6:
        t = (z - H * crown0) / (H * (1 - crown0))
        L = crown_profile(t) * rnd.uniform(0.85, 1.15)
        nb = rnd.randint(4, 6)
        a0 = rnd.random() * math.tau
        for k in range(nb):
            az = a0 + k / nb * math.tau + rnd.uniform(-0.3, 0.3)
            droop = (-0.35 + 0.45 * t) + rnd.uniform(-0.12, 0.12)
            d = Vector((math.cos(az), math.sin(az), droop)).normalized()
            start = axis_at(z)
            bpts = []
            nseg = 4
            for s in range(nseg + 1):
                u = s / nseg
                p = start + d * (L * u)
                p.z -= (u * u) * L * (0.18 if kind == "redwood" else 0.1)
                bpts.append(p)
            if lod < 2 and L > 0.6:
                br = max(0.02, R0 * 0.18 * (1 - t))
                tube(b, bpts, [br * (1 - s / nseg * 0.85) for s in range(nseg + 1)], 4 if lod == 0 else 3, m_br,
                     FIR_BARK_STRIP, 1, 1.5, lambda tt, p: (0.4 + 0.6 * tt, phase, 0.6))
            # foliage cards along the outer part of the branch
            ncards = int(max(3, L * (8.0 if kind == "redwood" else 8.5)))
            for c in range(ncards):
                if rnd.random() > card_keep:
                    continue
                u = rnd.uniform(0.18, 1.0)
                si = min(int(u * nseg), nseg - 1)
                fr = u * nseg - si
                p = bpts[si].lerp(bpts[si + 1], fr)
                g = (bpts[si + 1] - bpts[si]).normalized()
                g = (g + Vector((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), rnd.uniform(-0.2, 0.25)))).normalized()
                roll = rnd.uniform(-1.0, 1.0)
                up = Vector((0, 0, 1))
                sidev = g.cross(up).normalized()
                nrm = (up * math.cos(roll) + sidev * math.sin(roll)).normalized()
                reg = rnd.choice(FIR_SPRIGS)
                asp = (reg[2] - reg[0]) / (reg[3] - reg[1])
                size = rnd.uniform(0.85, 1.35) * (1.5 if kind == "redwood" else 1.15) * card_scale * (0.75 + 0.35 * (1 - t))
                flex = 0.5 + 0.5 * u
                card(b, p, g, nrm, size, asp, reg, m_lf, lambda q, flex=flex: (flex, phase, ao(q)), crown_n, flip=rnd.random() < 0.5)
            for c in range(int([5, 3, 1][lod])):
                g = (d + Vector((rnd.uniform(-0.9, 0.9), rnd.uniform(-0.9, 0.9), rnd.uniform(-0.3, 0.7)))).normalized()
                nrm = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(0.2, 1.0))).normalized()
                if abs(nrm.dot(g)) > 0.92: nrm = Vector((0, 0, 1))
                reg = rnd.choice(FIR_SPRIGS)
                card(b, bpts[-1] + Vector((rnd.uniform(-.3, .3), rnd.uniform(-.3, .3), rnd.uniform(-.2, .2))), g, nrm, rnd.uniform(1.0, 1.5) * card_scale * (1.4 if kind == 'redwood' else 1.0),
                     (reg[2] - reg[0]) / (reg[3] - reg[1]), reg, m_lf, lambda q: (1.0, phase, ao(q)), crown_n, flip=rnd.random() < 0.5)
        z += whorl_gap * rnd.uniform(0.75, 1.25)
    # leader spire
    for c in range(int([10, 5, 3][lod])):
        p = axis_at(H - rnd.uniform(0.0, 1.6))
        g = Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), 1)).normalized()
        reg = rnd.choice(FIR_SPRIGS)
        card(b, p, g, Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0.2)).normalized(), 0.9 * card_scale, (reg[2] - reg[0]) / (reg[3] - reg[1]), reg, m_lf,
             lambda q: (0.9, phase, 1.0), crown_n)
    return b, H


def broadleaf(seed, lod=0, bush=False):
    rnd = random.Random(seed)
    b = Builder()
    H = rnd.uniform(10, 16) if not bush else rnd.uniform(1.6, 2.8)
    R0 = H * (0.022 if not bush else 0.02)
    phase = rnd.random()
    m_bark = b.mat("bark_birch")
    m_lf = b.mat("leaf_broad")
    segs = [12, 7, 5][lod]
    card_keep = [1.0, 0.45, 0.18][lod]
    card_scale = [1.0, 1.35, 2.0][lod]

    def col_fn(flex):
        return lambda t, p: (flex * t, phase, 0.7)
    # trunk with gentle curve
    bend = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)).normalized() * H * 0.04
    n = [16, 9, 6][lod]
    split = rnd.uniform(0.26, 0.38) if not bush else 0.0
    trunk = [Vector((0, 0, -0.4)) + bend * math.sin(i / (n - 1) * math.pi) + Vector((0, 0, i / (n - 1) * (H * (split + 0.25) + 0.4))) for i in range(n)]
    if not bush:
        tube(b, trunk, [R0 * (1 - 0.55 * i / (n - 1)) * (1 + 0.5 * max(0, 1 - i / 2.0)) for i in range(n)], segs, m_bark, (0, 0, 1, 1), 2, 1.8, col_fn(0.1))
    crown_c = Vector((0, 0, H * (0.64 if not bush else 0.5)))
    crown_r = H * (0.32 if not bush else 0.6)

    def crown_n(p):
        o = p - crown_c
        o.z *= 0.8
        return (o.normalized() + Vector((0, 0, 0.35))).normalized()

    def ao(p):
        o = p - crown_c
        return min(1.0, 0.3 + 0.7 * (o.length / crown_r) ** 1.3)
    tips = []

    def limb(start, d, L, r, depth):
        pts = []
        nseg = 4
        curl = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(0.2, 0.6))) * 0.25
        for s in range(nseg + 1):
            u = s / nseg
            pts.append(start + (d + curl * u).normalized() * L * u)
        if lod < 2 and r > 0.012:
            tube(b, pts, [r * (1 - s / nseg * 0.7) for s in range(nseg + 1)], max(3, segs - 3 * depth), m_bark, (0, 0, 1, 1), 1, 1.8, col_fn(0.3 + 0.2 * depth))
        if depth < (2 if not bush else 1):
            for k in range(rnd.randint(3, 5)):
                u = rnd.uniform(0.45, 0.95)
                si = min(int(u * nseg), nseg - 1)
                p = pts[si].lerp(pts[si + 1], u * nseg - si)
                nd = (d + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(0.0, 0.9)))).normalized()
                limb(p, nd, L * rnd.uniform(0.45, 0.7), r * 0.55, depth + 1)
        tips.append((pts[-1], (pts[-1] - pts[0]).normalized()))
        if depth >= 1 or bush:
            for s in range(1, len(pts) - 1):
                tips.append((pts[s], (pts[-1] - pts[0]).normalized()))
    top = trunk[-1]
    nl = rnd.randint(5, 8) if not bush else rnd.randint(8, 12)
    for k in range(nl):
        az = k / nl * math.tau + rnd.uniform(-0.3, 0.3)
        el = rnd.uniform(0.62, 1.2) if not bush else rnd.uniform(0.2, 1.1)
        d = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el))).normalized()
        L = H * rnd.uniform(0.32, 0.45) if not bush else H * rnd.uniform(0.5, 0.7)
        st = top - Vector((0, 0, rnd.uniform(0, H * 0.12)))
        limb(st, d, L, R0 * 0.55, 0)
    # leader
    if not bush:
        limb(top, Vector((rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), 1)).normalized(), H * 0.38, R0 * 0.5, 0)
    reg = LEAF_SPRAYS[0]
    asp = (reg[2] - reg[0]) / (reg[3] - reg[1])
    per_tip = [7, 4, 2][lod] if not bush else [6, 3, 2][lod]
    for (p, d) in tips:
        for c in range(per_tip):
            if rnd.random() > card_keep and lod > 0:
                continue
            g = (d + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.6, 0.8)))).normalized()
            q = p + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.6, 0.6))) * (0.75 if not bush else 0.3)
            nrm = (crown_n(q) + Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), 0.3))).normalized()
            if abs(nrm.dot(g)) > 0.95:
                nrm = Vector((0, 0, 1))
            size = rnd.uniform(0.85, 1.25) * card_scale * (1.0 if not bush else 0.7)
            card(b, q, g, nrm, size, asp, reg, m_lf, lambda qq: (0.8 + rnd.random() * 0.2, phase, ao(qq)), crown_n, flip=rnd.random() < 0.5)
    return b, H


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)


def export(objs, path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_image_format='NONE', export_materials='EXPORT',
                              export_normals=True, export_vertex_color='ACTIVE',
                              export_yup=True, export_apply=False)


def make(name, fn, seed, **kw):
    objs = []
    info = {}
    for lod in range(3):
        b, H = fn(seed, lod=lod, **kw)
        o = b.build(f"{name}_LOD{lod}")
        objs.append(o)
        info[f"lod{lod}_tris"] = sum(len(p.vertices) - 2 for p in o.data.polygons)
        info["height"] = round(H, 1)
    import os
    os.makedirs(OUT, exist_ok=True)
    export(objs, os.path.join(OUT, name + ".glb"))
    return objs, info
