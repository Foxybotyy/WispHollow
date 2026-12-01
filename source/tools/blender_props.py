"""Hand-built props for Wisp Hollow: rowboat, footbridges, dock, crystal, toadstools, fish, logs.
Run inside Blender. Each make_* function exports one GLB into game/assets/props_custom/.
"""
import bpy, bmesh, math, os, random
from mathutils import Vector, Matrix

exec(compile(open(r"C:\Users\badfo\Documents\WispHollow\source\tools\blender_house.py", encoding="utf-8").read(), "house", "exec"), globals())
ROOT = r"C:\Users\badfo\Documents\WispHollow"
TEX = ROOT + r"\source\dl\tex"
OUT = ROOT + r"\game\assets\props_custom"


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)


def export(name, objs=None):
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for o in (objs or bpy.data.objects):
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format='GLB', use_selection=True,
                              export_image_format='AUTO', export_yup=True, export_apply=True)


def grid_obj(name, rows, mat, closed_u=False, smooth=True, uv_scale=(1.0, 1.0)):
    """rows: list of lists of Vector (same length). Builds a quad grid surface."""
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    vs = [[bm.verts.new(p) for p in r] for r in rows]
    nu = len(rows[0])
    for i in range(len(rows) - 1):
        for j in range(nu - 1 + (1 if closed_u else 0)):
            j2 = (j + 1) % nu
            f = bm.faces.new((vs[i][j], vs[i][j2], vs[i + 1][j2], vs[i + 1][j]))
            for k, (a, b) in enumerate([(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]):
                f.loops[k][uvl].uv = (b / (nu - 1) * uv_scale[0], a / (len(rows) - 1) * uv_scale[1])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = smooth
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ------------------------------------------------------------------ rowboat
def make_boat():
    clear()
    paint = pbr("boat_paint", "distressed_painted_planks", tint=(0.92, 0.9, 0.84))
    inner = pbr("boat_inner", "old_planks_02")
    trim = pbr("boat_trim", "distressed_painted_planks", tint=(0.25, 0.48, 0.5))
    L, Wd, Dp = 4.2, 0.72, 0.5
    rows_o, rows_i = [], []
    nx, nt = 28, 16
    for i in range(nx + 1):
        x = -L / 2 + L * i / nx
        u = x / (L / 2)
        w = Wd * max(0.0, 1 - (abs(u) ** (2.6 if u > 0 else 3.6))) ** 0.55
        if u > 0.96:
            w *= 0.4
        sheer = 0.42 + 0.16 * u * u + (0.08 * u if u > 0 else 0)
        depth = Dp * (1 - 0.35 * abs(u) ** 3)
        ro, ri = [], []
        for j in range(nt + 1):
            t = -1 + 2 * j / nt
            y = w * math.sin(t * math.pi / 2)
            z = sheer - (depth + sheer * 0.0) * (math.cos(t * math.pi / 2) ** 0.75) - 0.0
            ro.append(Vector((x, y, z)))
            ri.append(Vector((x * 0.985, y * 0.93, z + 0.045 * (1 if abs(t) < 0.999 else 0))))
        rows_o.append(ro)
        rows_i.append(list(reversed(ri)))
    hull = grid_obj("Hull", rows_o, paint, uv_scale=(1.0, 3.0))
    inn = grid_obj("HullInner", rows_i, inner, uv_scale=(1.0, 3.0))
    # gunwale rim
    rim = MB("Gunwale")
    for i in range(nx):
        a0, a1 = rows_o[i][0], rows_o[i + 1][0]
        b0, b1 = rows_o[i][-1], rows_o[i + 1][-1]
        for (p0, p1, s) in ((a0, a1, -1), (b0, b1, 1)):
            q0 = p0 + Vector((0, -s * 0.06, 0)); q1 = p1 + Vector((0, -s * 0.06, 0))
            rim.poly([tuple(p0 + Vector((0, 0, 0.04))), tuple(p1 + Vector((0, 0, 0.04))), tuple(q1 + Vector((0, 0, 0.04))), tuple(q0 + Vector((0, 0, 0.04)))][::-s], trim, 0.8)
            rim.poly([tuple(p0 - Vector((0, 0, 0.06))), tuple(p1 - Vector((0, 0, 0.06))), tuple(p1 + Vector((0, 0, 0.04))), tuple(p0 + Vector((0, 0, 0.04)))][::s], trim, 0.8)
    rim.build(smooth=True)
    seats = MB("Seats")
    for (x, h, hw) in ((-1.25, 0.17, 0.5), (0.05, 0.13, 0.56), (1.15, 0.17, 0.47)):
        seats.box((x - 0.15, -hw, h), (x + 0.15, hw, h + 0.05), inner, 1.0)
    seats.box((-1.95, -0.26, 0.12), (-1.65, 0.26, 0.17), inner, 1.0)
    seats.build(bevel=0.008)
    # oars hinge at the oarlocks
    for s, nm in ((-1, "Oar_L"), (1, "Oar_R")):
        oar = MB(nm)
        oar.box((-0.02, s * 0.05, -0.02), (0.02, s * 2.0, 0.02), inner, 0.6)
        oar.box((-0.012, s * 1.55, -0.13), (0.012, s * 2.15, 0.13), inner, 0.6)
        o = oar.build(bevel=0.005)
        o.location = (0.25, s * 0.66, 0.5)
        marker(nm + "_Pivot", (0.25, s * 0.66, 0.5))
    marker("Seat_Rower", (0.05, 0.0, 0.2))
    marker("Bow", (L / 2, 0, 0.4))
    export("rowboat")


# ------------------------------------------------------------------ arched footbridge + plank bridge + dock
def make_bridges():
    clear()
    planks = pbr("bridge_planks", "old_planks_02")
    timber = pbr("bridge_timber", "medieval_wood", tint=(0.75, 0.66, 0.55))
    L, Wd, rise = 11.0, 1.7, 1.15
    deck = MB("Bridge")
    n = 26
    def zf(x):
        return rise * (1 - (2 * x / L) ** 2)
    for i in range(n):
        x0 = -L / 2 + L * i / n + 0.02
        x1 = -L / 2 + L * (i + 1) / n - 0.02
        z0, z1 = zf(x0), zf(x1)
        y = Wd / 2
        th = 0.07
        deck.poly([(x0, -y, z0), (x1, -y, z1), (x1, y, z1), (x0, y, z0)][::-1], planks, 1.2)
        deck.poly([(x0, -y, z0 - th), (x1, -y, z1 - th), (x1, y, z1 - th), (x0, y, z0 - th)], planks, 1.2)
        deck.poly([(x0, -y, z0 - th), (x1, -y, z1 - th), (x1, -y, z1), (x0, -y, z0)][::-1], planks, 1.2)
        deck.poly([(x0, y, z0 - th), (x1, y, z1 - th), (x1, y, z1), (x0, y, z0)], planks, 1.2)
    # stringers under the deck
    for y in (-0.6, 0.6):
        for i in range(n):
            x0 = -L / 2 + L * i / n; x1 = x0 + L / n
            deck.poly([(x0, y - 0.08, zf(x0) - 0.07), (x1, y - 0.08, zf(x1) - 0.07), (x1, y - 0.08, zf(x1) - 0.3), (x0, y - 0.08, zf(x0) - 0.3)][::-1], timber, 1.2)
            deck.poly([(x0, y + 0.08, zf(x0) - 0.07), (x1, y + 0.08, zf(x1) - 0.07), (x1, y + 0.08, zf(x1) - 0.3), (x0, y + 0.08, zf(x0) - 0.3)], timber, 1.2)
    # posts and handrails
    for sy in (-1, 1):
        y = sy * (Wd / 2 - 0.05)
        xs = [-L / 2 + 0.3 + k * (L - 0.6) / 6 for k in range(7)]
        for x in xs:
            z = zf(x)
            deck.box((x - 0.06, y - 0.06, z - 0.3), (x + 0.06, y + 0.06, z + 1.0), timber, 1.0)
        for k in range(len(xs) - 1):
            xa, xb = xs[k], xs[k + 1]
            for hh, t in ((1.0, 0.07), (0.55, 0.05)):
                za, zb = zf(xa) + hh, zf(xb) + hh
                deck.poly([(xa, y - t, za - t), (xb, y - t, zb - t), (xb, y - t, zb + t), (xa, y - t, za + t)][::-1], timber, 1.0)
                deck.poly([(xa, y + t, za - t), (xb, y + t, zb - t), (xb, y + t, zb + t), (xa, y + t, za + t)], timber, 1.0)
                deck.poly([(xa, y - t, za + t), (xb, y - t, zb + t), (xb, y + t, zb + t), (xa, y + t, za + t)][::-1], timber, 1.0)
    deck.build()
    # collision: a few tilted boxes following the arch
    segs = 8
    for i in range(segs):
        x0 = -L / 2 + L * i / segs; x1 = x0 + L / segs
        z0, z1 = zf(x0), zf(x1)
        c = collider(f"BridgeDeck{i}", (-(L / segs) / 2 - 0.05, -Wd / 2, -0.06), ((L / segs) / 2 + 0.05, Wd / 2, 0.0))
        c.location = ((x0 + x1) / 2, 0, (z0 + z1) / 2)
        c.rotation_euler = (0, -math.atan2(z1 - z0, x1 - x0), 0)
    for sy in (-1, 1):
        collider(f"BridgeRail{sy}", (-L / 2, sy * (Wd / 2) - 0.08, 0.0), (L / 2, sy * (Wd / 2) + 0.08, 2.1))
    export("footbridge")

    clear()
    planks = pbr("bridge_planks", "old_planks_02")
    timber = pbr("bridge_timber", "medieval_wood", tint=(0.75, 0.66, 0.55))
    sb = MB("PlankBridge")
    for i in range(9):
        x = -1.6 + i * 0.4
        sb.box((x, -0.65 + random.uniform(-0.04, 0.04), 0.0), (x + 0.36, 0.65 + random.uniform(-0.04, 0.04), 0.07), planks, 1.0)
    for y in (-0.5, 0.5):
        sb.box((-1.8, y - 0.07, -0.18), (1.8, y + 0.07, 0.0), timber, 1.0)
    sb.build(bevel=0.008)
    collider("PlankBridgeDeck", (-1.8, -0.65, -0.1), (1.8, 0.65, 0.07))
    export("plank_bridge")

    clear()
    planks = pbr("bridge_planks", "old_planks_02")
    timber = pbr("bridge_timber", "medieval_wood", tint=(0.75, 0.66, 0.55))
    dk = MB("Dock")
    Ld, Wd2 = 13.0, 2.2
    for i in range(int(Ld / 0.28)):
        y0 = i * 0.28 + 0.01
        dk.box((-Wd2 / 2 + random.uniform(-0.03, 0.03), -y0 - 0.26, 0.0), (Wd2 / 2 + random.uniform(-0.03, 0.03), -y0, 0.07), planks, 1.1)
    for x in (-Wd2 / 2 + 0.12, 0.0, Wd2 / 2 - 0.12):
        dk.box((x - 0.07, -Ld, -0.25), (x + 0.07, 0.0, 0.0), timber, 1.2)
    for y in [-0.2, -3.2, -6.4, -9.6, -12.8]:
        for x in (-Wd2 / 2 - 0.05, Wd2 / 2 + 0.05):
            dk.box((x - 0.11, y - 0.11, -3.0), (x + 0.11, y + 0.11, 0.55 if y < -12 else 0.25), timber, 1.4)
    dk.build(bevel=0.01)
    collider("DockDeck", (-Wd2 / 2, -Ld, -0.2), (Wd2 / 2, 0.0, 0.07))
    marker("Dock_End", (0.0, -Ld + 0.4, 0.07))
    marker("Dock_Boat", (Wd2 / 2 + 1.25, -5.5, 0.0))
    export("dock")


# ------------------------------------------------------------------ crystal, toadstools, fish, logs
def make_nature_bits():
    clear()
    glow = flat("crystal_glass", (0.62, 0.95, 0.92), rough=0.1, emit=(0.3, 0.9, 0.85))
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.0, radius2=1.0, depth=1.0)
    bm2 = bmesh.new()
    me = bpy.data.meshes.new("Crystal")
    # elongated faceted bipyramid with a slight twist
    verts_top = []
    for k in range(6):
        a = k / 6 * math.tau
        verts_top.append(Vector((math.cos(a) * 1.0, math.sin(a) * 1.0, 0.0)))
    top = Vector((0, 0, 3.4)); bot = Vector((0, 0, -2.6))
    bmv = [bm2.verts.new(v) for v in verts_top]
    t = bm2.verts.new(top); b = bm2.verts.new(bot)
    for k in range(6):
        bm2.faces.new((bmv[k], bmv[(k + 1) % 6], t))
        bm2.faces.new((bmv[(k + 1) % 6], bmv[k], b))
    bm2.to_mesh(me)
    bm.free(); bm2.free()
    me.materials.append(glow)
    ob = bpy.data.objects.new("Crystal", me)
    bpy.context.scene.collection.objects.link(ob)
    export("crystal")

    # toadstools (fly agaric): three shapes
    clear()
    cap_m = flat("toad_cap", (0.78, 0.07, 0.04), rough=0.32)
    spot_m = flat("toad_spots", (0.95, 0.93, 0.86), rough=0.7)
    stem_m = flat("toad_stem", (0.93, 0.9, 0.82), rough=0.8)
    gill_m = flat("toad_gills", (0.9, 0.85, 0.72), rough=0.9)
    rnd = random.Random(5)
    for name, (H, Rc, flatten, open_) in {"Toad_A": (0.22, 0.13, 0.55, 0.9), "Toad_B": (0.16, 0.09, 0.85, 0.6), "Toad_C": (0.12, 0.11, 0.4, 1.0)}.items():
        # stem (lathe)
        rows = []
        for i in range(9):
            t = i / 8
            z = t * H
            r = 0.022 + 0.008 * math.sin(t * math.pi) + (0.012 if t < 0.12 else 0) + (0.004 if 0.7 < t < 0.78 else 0)
            rows.append([Vector((math.cos(a) * r, math.sin(a) * r, z)) for a in [k / 12 * math.tau for k in range(12)]])
        stem = grid_obj(name + "_stem", rows, stem_m, closed_u=True)
        # skirt ring
        rows = []
        for i in range(3):
            t = i / 2
            rows.append([Vector((math.cos(a) * (0.03 + 0.018 * t), math.sin(a) * (0.03 + 0.018 * t), H * 0.74 - 0.02 * t)) for a in [k / 12 * math.tau for k in range(12)]])
        grid_obj(name + "_skirt", rows, stem_m, closed_u=True)
        # cap (dome)
        rows = []
        nr = 10
        for i in range(nr + 1):
            phi = (i / nr) * (math.pi / 2) * open_ + (math.pi / 2) * (1 - open_) * 0.0
            r = math.sin(i / nr * math.pi / 2 * 1.0) * Rc
            z = H + math.cos(i / nr * math.pi / 2) * Rc * flatten - (0.012 if i == nr else 0)
            rows.append([Vector((math.cos(a) * r, math.sin(a) * r, z)) for a in [k / 18 * math.tau for k in range(18)]])
        cap = grid_obj(name + "_cap", rows, cap_m, closed_u=True)
        # gills (underside disc)
        rows = [[Vector((math.cos(a) * Rc * 0.98, math.sin(a) * Rc * 0.98, H - 0.012)) for a in [k / 18 * math.tau for k in range(18)]],
                [Vector((math.cos(a) * 0.03, math.sin(a) * 0.03, H - 0.002)) for a in [k / 18 * math.tau for k in range(18)]]]
        grid_obj(name + "_gills", rows, gill_m, closed_u=True)
        # white warts
        sp = MB(name + "_spots")
        for k in range(16):
            a = rnd.uniform(0, math.tau); el = rnd.uniform(0.15, 1.2)
            r = math.sin(el) * Rc * 0.97
            z = H + math.cos(el) * Rc * flatten + 0.002
            c = Vector((math.cos(a) * r, math.sin(a) * r, z))
            s = rnd.uniform(0.006, 0.013)
            sp.box(tuple(c - Vector((s, s, s * 0.35))), tuple(c + Vector((s, s, s * 0.6))), spot_m, 0.1)
        sp.build(bevel=0.003)
    export("toadstools")

    # fish: koi and trout
    clear()
    koi_m = flat("fish_koi", (0.95, 0.42, 0.12), rough=0.35)
    trout_m = flat("fish_trout", (0.55, 0.58, 0.5), rough=0.3, metal=0.2)
    fin_m = flat("fish_fin", (0.9, 0.55, 0.35), rough=0.5, alpha=0.75)
    for name, m, L_ in (("Koi", koi_m, 0.42), ("Trout", trout_m, 0.34)):
        rows = []
        for i in range(13):
            t = i / 12
            x = -L_ / 2 + L_ * t
            w = L_ * 0.11 * math.sin(math.pi * min(1.0, t * 1.05) ** 0.7) + 0.003
            hgt = w * 1.35
            rows.append([Vector((x, math.cos(a) * w, math.sin(a) * hgt)) for a in [k / 10 * math.tau for k in range(10)]])
        grid_obj(name + "_body", rows, m, closed_u=True)
        tail = MB(name + "_tail")
        tail.poly([(-L_ / 2 + 0.01, 0, 0.0), (-L_ / 2 - L_ * 0.22, 0, L_ * 0.12), (-L_ / 2 - L_ * 0.18, 0, 0.0), (-L_ / 2 - L_ * 0.22, 0, -L_ * 0.12)], fin_m, 0.3)
        tail.poly([(-L_ / 2 - L_ * 0.22, 0, -L_ * 0.12), (-L_ / 2 - L_ * 0.18, 0, 0.0), (-L_ / 2 - L_ * 0.22, 0, L_ * 0.12), (-L_ / 2 + 0.01, 0, 0.0)], fin_m, 0.3)
        tail.poly([(0.0, 0, L_ * 0.12), (-L_ * 0.18, 0, L_ * 0.2), (-L_ * 0.2, 0, L_ * 0.1)], fin_m, 0.3)
        tail.poly([(-L_ * 0.2, 0, L_ * 0.1), (-L_ * 0.18, 0, L_ * 0.2), (0.0, 0, L_ * 0.12)], fin_m, 0.3)
        tail.build()
    export("fish")

    # logs: a campfire seat log and split firewood
    clear()
    bark = pbr("log_bark", "pine_bark")
    ends = flat("log_end", (0.62, 0.48, 0.32), rough=0.9)
    for name, L_, r in (("LogSeat", 2.4, 0.24), ("Firewood", 0.5, 0.08)):
        rows = []
        for i in range(7):
            t = i / 6
            x = -L_ / 2 + L_ * t
            rr = r * (1 + 0.04 * math.sin(t * 9))
            rows.append([Vector((x, math.cos(a) * rr, math.sin(a) * rr)) for a in [k / 14 * math.tau for k in range(14)]])
        grid_obj(name, rows, bark, closed_u=True, uv_scale=(2.0, L_ / 1.0))
        cap = MB(name + "_ends")
        for sx in (-1, 1):
            pts = [(sx * L_ / 2, math.cos(a) * r, math.sin(a) * r) for a in [k / 14 * math.tau for k in range(14)]]
            cap.poly(pts if sx > 0 else pts[::-1], ends, 0.5)
        cap.build()
    export("logs")
