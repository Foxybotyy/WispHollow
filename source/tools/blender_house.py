"""The Wisp Hollow mill cottage, built in Blender with Poly Haven PBR textures.

Blender Z-up, metres. House origin = centre of the ground floor at floor level.
-Y is the front (south, facing the pond); +X east (water wheel); -X west (chimney).
Exports game/assets/house/mill.glb. Nodes ending in "-colonly" become collision in Godot.
Markers (empties): door hinge, lights, seats, bed, stove, kettle, lamp, wheel axle.
"""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

ROOT = r"C:\Users\badfo\Documents\WispHollow"
TEX = ROOT + r"\source\dl\tex"
OUT = ROOT + r"\game\assets\house"

W, D = 10.0, 7.6          # outer footprint
T = 0.45                  # wall thickness
EAVE = 4.2                # wall top
LOFT = 3.05               # loft floor top
PITCH = math.radians(45)
OVER = 0.55               # roof overhang


# ------------------------------------------------------------------ materials
def tex_node(nt, path, noncolor=False):
    n = nt.nodes.new("ShaderNodeTexImage")
    n.image = bpy.data.images.load(path, check_existing=True)
    if noncolor:
        n.image.colorspace_settings.name = "Non-Color"
    return n


def pbr(name, folder, tint=None, rough_mul=1.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bs.outputs[0], out.inputs[0])
    d = os.path.join(TEX, folder)
    alb = tex_node(nt, os.path.join(d, "Diffuse.jpg"))
    if tint:
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = 'RGBA'
        mix.blend_type = 'MULTIPLY'
        mix.inputs["Factor"].default_value = 1.0
        nt.links.new(alb.outputs[0], mix.inputs["A"])
        mix.inputs["B"].default_value = (*tint, 1.0)
        nt.links.new(mix.outputs["Result"], bs.inputs["Base Color"])
    else:
        nt.links.new(alb.outputs[0], bs.inputs["Base Color"])
    arm = os.path.join(d, "arm.jpg")
    if os.path.exists(arm):
        a = tex_node(nt, arm, True)
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(a.outputs[0], sep.inputs[0])
        nt.links.new(sep.outputs[1], bs.inputs["Roughness"])
        nt.links.new(sep.outputs[2], bs.inputs["Metallic"])
    nor = os.path.join(d, "nor_gl.jpg")
    if os.path.exists(nor):
        nn = tex_node(nt, nor, True)
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(nn.outputs[0], nm.inputs["Color"])
        nt.links.new(nm.outputs[0], bs.inputs["Normal"])
    return m


def flat(name, color, rough=0.5, metal=0.0, emit=None, alpha=None, trans=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bs = m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value = (*color, 1.0)
    bs.inputs["Roughness"].default_value = rough
    bs.inputs["Metallic"].default_value = metal
    if emit:
        bs.inputs["Emission Color"].default_value = (*emit, 1.0)
        bs.inputs["Emission Strength"].default_value = 1.0
    if alpha is not None:
        bs.inputs["Alpha"].default_value = alpha
        m.surface_render_method = 'BLENDED'
    if trans:
        bs.inputs["Transmission Weight"].default_value = trans
    return m


# ------------------------------------------------------------------ mesh building
class MB:
    """Collects quads/polys with box-projected world-scale UVs per material."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.mats = []

    def mat_index(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def poly(self, pts, m, tile=2.0, uv=None, uv_offset=(0.0, 0.0)):
        vs = [self.bm.verts.new(p) for p in pts]
        f = self.bm.faces.new(vs)
        f.material_index = self.mat_index(m)
        f.normal_update()
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for i, loop in enumerate(f.loops):
            co = loop.vert.co
            if uv is not None:
                loop[self.uv].uv = uv[i]
                continue
            if ax == 0:
                u, v = co.y * (1 if n.x > 0 else -1), co.z
            elif ax == 1:
                u, v = co.x * (-1 if n.y > 0 else 1), co.z
            else:
                u, v = co.x, co.y
            loop[self.uv].uv = (u / tile + uv_offset[0], v / tile + uv_offset[1])
        return f

    def box(self, mn, mx, m, tile=2.0, faces=("+x", "-x", "+y", "-y", "+z", "-z"), uv_offset=(0.0, 0.0)):
        x0, y0, z0 = mn
        x1, y1, z1 = mx
        P = {
            "-y": [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
            "+y": [(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)],
            "-x": [(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)],
            "+x": [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
            "+z": [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
            "-z": [(x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0)],
        }
        for k in faces:
            self.poly(P[k], m, tile, uv_offset=uv_offset)

    def build(self, smooth=False, bevel=0.0):
        me = bpy.data.meshes.new(self.name)
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=0.0005)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        if bevel > 0:
            mod = ob.modifiers.new("bevel", 'BEVEL')
            mod.width = bevel
            mod.segments = 2
            mod.limit_method = 'ANGLE'
            mod.harden_normals = True
        for p in me.polygons:
            p.use_smooth = smooth or bevel > 0
        return ob


def collider(name, mn, mx, rot=None):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name + "-colonly", me)
    bpy.context.scene.collection.objects.link(ob)
    c = (Vector(mn) + Vector(mx)) / 2
    s = Vector(mx) - Vector(mn)
    ob.location = c
    ob.scale = s
    if rot:
        ob.rotation_euler = rot
    return ob


def marker(name, loc, rot=(0, 0, 0)):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.3
    e.location = loc
    e.rotation_euler = rot
    bpy.context.scene.collection.objects.link(e)
    return e


# ------------------------------------------------------------------ walls with openings
def wall(mb, axis, fixed, a0, a1, z0, z1, openings, m_out, m_in, side_out, tile=2.4):
    """Straight wall. axis 'x' runs along X at y=fixed (side_out = -1 front/south, +1 north);
    axis 'y' runs along Y at x=fixed (side_out = -1 west, +1 east). openings: (a0, a1, b0, b1)."""
    cuts = sorted(set([a0, a1] + [o[0] for o in openings] + [o[1] for o in openings]))
    for i in range(len(cuts) - 1):
        s0, s1 = cuts[i], cuts[i + 1]
        mid = (s0 + s1) / 2
        spans = [(z0, z1)]
        for o in openings:
            if o[0] <= mid <= o[1]:
                spans = [(z0, o[2]), (o[3], z1)]
        for (b0, b1) in spans:
            if b1 - b0 < 0.001:
                continue
            if axis == 'x':
                yo = fixed + side_out * T / 2
                yi = fixed - side_out * T / 2
                mn = (s0, min(yo, yi), b0)
                mx = (s1, max(yo, yi), b1)
                mb_out = "-y" if side_out < 0 else "+y"
                mb_in = "+y" if side_out < 0 else "-y"
            else:
                xo = fixed + side_out * T / 2
                xi = fixed - side_out * T / 2
                mn = (min(xo, xi), s0, b0)
                mx = (max(xo, xi), s1, b1)
                mb_out = "-x" if side_out < 0 else "+x"
                mb_in = "+x" if side_out < 0 else "-x"
            mb.box(mn, mx, m_out, tile, faces=(mb_out,))
            mb.box(mn, mx, m_in, tile * 1.2, faces=(mb_in,))
            # reveals (jambs, sills, heads) and the top get the outer material
            others = [f for f in ("+x", "-x", "+y", "-y", "+z", "-z") if f not in (mb_out, mb_in)]
            mb.box(mn, mx, m_out, tile, faces=tuple(others))


def window(mb, center, axis, side, w, h, m_frame, m_glass, m_shutter, shutters=True, sill_mat=None):
    """Frame + mullions + glass + open shutters for an opening in a wall."""
    cx, cy, cz = center
    ft = 0.08
    depth = 0.12
    def B(a0, a1, b0, b1, d0, d1, m, tile=1.0):
        if axis == 'x':
            mb.box((cx + a0, cy + d0, cz + b0), (cx + a1, cy + d1, cz + b1), m, tile)
        else:
            mb.box((cx + d0, cy + a0, cz + b0), (cx + d1, cy + a1, cz + b1), m, tile)
    d0, d1 = -depth / 2, depth / 2
    B(-w / 2, -w / 2 + ft, -h / 2, h / 2, d0, d1, m_frame)
    B(w / 2 - ft, w / 2, -h / 2, h / 2, d0, d1, m_frame)
    B(-w / 2, w / 2, -h / 2, -h / 2 + ft, d0, d1, m_frame)
    B(-w / 2, w / 2, h / 2 - ft, h / 2, d0, d1, m_frame)
    B(-0.025, 0.025, -h / 2, h / 2, -0.03, 0.03, m_frame)
    B(-w / 2, w / 2, -0.025, 0.025, -0.03, 0.03, m_frame)
    B(-w / 2, w / 2, -h / 2, h / 2, -0.01, 0.01, m_glass)
    if sill_mat:
        s = side * T * 0.5
        if axis == 'x':
            mb.box((cx - w / 2 - 0.08, cy + min(0, s) - 0.08 * (side < 0), cz - h / 2 - 0.08), (cx + w / 2 + 0.08, cy + max(0, s) + 0.08 * (side > 0), cz - h / 2), sill_mat, 1.0)
        else:
            mb.box((cx + min(0, s) - 0.08 * (side < 0), cy - w / 2 - 0.08, cz - h / 2 - 0.08), (cx + max(0, s) + 0.08 * (side > 0), cy + w / 2 + 0.08, cz - h / 2), sill_mat, 1.0)
    if shutters:
        sw = w / 2 + 0.02
        off = side * (T / 2 + 0.03)
        for sgn in (-1, 1):
            a0 = sgn * (w / 2) if sgn > 0 else -w / 2 - sw
            a1 = a0 + sw
            if axis == 'x':
                mb.box((cx + a0 + sgn * 0.05, cy + off - 0.025, cz - h / 2 - 0.02), (cx + a1 + sgn * 0.05, cy + off + 0.025, cz + h / 2 + 0.02), m_shutter, 0.8)
            else:
                mb.box((cx + off - 0.025, cy + a0 + sgn * 0.05, cz - h / 2 - 0.02), (cx + off + 0.025, cy + a1 + sgn * 0.05, cz + h / 2 + 0.02), m_shutter, 0.8)


def build():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)

    M = {
        "stone": pbr("mill_stone_wall", "plastered_stone_wall"),
        "found": pbr("mill_foundation", "mossy_stone_wall"),
        "plaster": pbr("mill_plaster", "plastered_wall_04", tint=(1.0, 0.96, 0.9)),
        "roof": pbr("mill_roof_tiles", "clay_roof_tiles_02"),
        "timber": pbr("mill_timber", "medieval_wood", tint=(0.8, 0.72, 0.62)),
        "floor": pbr("mill_floor", "old_wooden_floor_01"),
        "planks": pbr("mill_planks", "old_planks_02"),
        "dark": pbr("mill_dark_wood", "dark_wood"),
        "shutter": pbr("mill_shutters", "distressed_painted_planks", tint=(0.95, 0.32, 0.26)),
        "glass": flat("mill_glass", (0.55, 0.62, 0.6), rough=0.05, alpha=0.18),
        "iron": flat("mill_iron", (0.08, 0.08, 0.085), rough=0.45, metal=0.9),
        "soil": flat("mill_soil", (0.18, 0.12, 0.08), rough=0.95),
    }

    hx, hy = W / 2, D / 2
    # ---- foundation plinth (goes down into the ground / pond)
    mb = MB("Foundation")
    mb.box((-hx - 0.15, -hy - 0.15, -1.6), (hx + 0.15, hy + 0.15, 0.0), M["found"], 2.2, faces=("+x", "-x", "+y", "-y"))
    mb.box((-hx - 0.15, -hy - 0.15, -0.05), (hx + 0.15, hy + 0.15, -0.03), M["found"], 2.2, faces=("+z",))
    mb.build(bevel=0.04)

    # ---- exterior walls with openings (door, windows)
    walls = MB("Walls")
    z0, z1 = 0.0, EAVE
    front = [(-0.55, 0.55, 0.0, 2.15), (-3.1, -1.9, 0.95, 2.25), (1.9, 3.1, 0.95, 2.25)]
    walls_out, walls_in = M["stone"], M["plaster"]
    wall(walls, 'x', -hy + T / 2, -hx, hx, z0, z1, front, walls_out, walls_in, -1)
    back = [(1.0, 2.0, 1.0, 2.2), (-2.5, -1.7, 3.35, 4.0)]
    wall(walls, 'x', hy - T / 2, -hx, hx, z0, z1, back, walls_out, walls_in, +1)
    west = [(-1.9, -1.1, 3.4, 4.1), (1.2, 2.1, 1.0, 2.2)]
    wall(walls, 'y', -hx + T / 2, -hy + T, hy - T, z0, z1, west, walls_out, walls_in, -1)
    east = [(-0.6, 0.6, 1.0, 2.2), (1.3, 2.1, 3.4, 4.1)]
    wall(walls, 'y', hx - T / 2, -hy + T, hy - T, z0, z1, east, walls_out, walls_in, +1)
    # gable walls (west and east) up to the ridge
    ridge = EAVE + (D / 2) * math.tan(PITCH)
    for sx in (-1, 1):
        x_o = sx * hx
        x_i = sx * (hx - T)
        pts_o = [(x_o, -hy, EAVE), (x_o, hy, EAVE), (x_o, 0.0, ridge)]
        pts_i = [(x_i, -hy + T, EAVE), (x_i, hy - T, EAVE), (x_i, 0.0, ridge - T)]
        if sx > 0:
            walls.poly([pts_o[0], pts_o[1], pts_o[2]], walls_out, 2.4)
            walls.poly([pts_i[2], pts_i[1], pts_i[0]], walls_in, 2.9)
        else:
            walls.poly([pts_o[2], pts_o[1], pts_o[0]], walls_out, 2.4)
            walls.poly([pts_i[0], pts_i[1], pts_i[2]], walls_in, 2.9)
    walls.build(bevel=0.02)

    # ---- timber: corner posts, lintels, eave beams
    tim = MB("Timber")
    for (x, y) in [(-hx, -hy), (hx, -hy), (-hx, hy), (hx, hy)]:
        tim.box((x - 0.14, y - 0.14, 0.0), (x + 0.14, y + 0.14, EAVE - 0.06), M["timber"], 1.6)
    for (a0, a1, b0, b1) in front:
        tim.box((a0 - 0.12, -hy - 0.06, b1), (a1 + 0.12, -hy + 0.12, b1 + 0.18), M["timber"], 1.2)
    tim.box((-hx - 0.1, -hy - 0.1, EAVE - 0.3), (hx + 0.1, -hy + 0.2, EAVE - 0.08), M["timber"], 2.0)
    tim.box((-hx - 0.1, hy - 0.2, EAVE - 0.3), (hx + 0.1, hy + 0.1, EAVE - 0.08), M["timber"], 2.0)
    tim.build(bevel=0.015)

    # ---- windows, glass, shutters
    win = MB("Windows")
    for (a0, a1, b0, b1) in front[1:]:
        window(win, ((a0 + a1) / 2, -hy + T / 2, (b0 + b1) / 2), 'x', -1, a1 - a0, b1 - b0, M["dark"], M["glass"], M["shutter"], sill_mat=M["timber"])
    window(win, (1.5, hy - T / 2, 1.6), 'x', 1, 1.0, 1.2, M["dark"], M["glass"], M["shutter"], sill_mat=M["timber"])
    window(win, (-2.1, hy - T / 2, 3.675), 'x', 1, 0.8, 0.65, M["dark"], M["glass"], M["shutter"], shutters=False)
    window(win, (-hx + T / 2, 1.65, 1.6), 'y', -1, 0.9, 1.2, M["dark"], M["glass"], M["shutter"], sill_mat=M["timber"])
    window(win, (-hx + T / 2, -1.5, 3.75), 'y', -1, 0.8, 0.7, M["dark"], M["glass"], M["shutter"], shutters=False)
    window(win, (hx - T / 2, 0.0, 1.6), 'y', 1, 1.2, 1.2, M["dark"], M["glass"], M["shutter"], sill_mat=M["timber"])
    window(win, (hx - T / 2, 1.7, 3.75), 'y', 1, 0.8, 0.7, M["dark"], M["glass"], M["shutter"], shutters=False)
    win.build()

    # ---- flower boxes under the front windows
    fb = MB("FlowerBoxes")
    for (a0, a1, b0, b1) in front[1:]:
        fb.box((a0 - 0.05, -hy - 0.42, b0 - 0.36), (a1 + 0.05, -hy - 0.08, b0 - 0.1), M["planks"], 0.8)
        fb.box((a0, -hy - 0.4, b0 - 0.12), (a1, -hy - 0.1, b0 - 0.1), M["soil"], 1.0, faces=("+z",))
    fb.build(bevel=0.01)
    for i, (a0, a1, b0, b1) in enumerate(front[1:]):
        marker(f"FlowerBox_{i}", ((a0 + a1) / 2, -hy - 0.25, b0 - 0.1))

    # ---- door (separate, hinged on its west edge) and frame
    door = MB("Door")
    door.box((0.0, -0.035, 0.0), (1.08, 0.035, 2.12), M["planks"], 1.1)
    for zz in (0.35, 1.75):
        door.box((0.06, -0.07, zz), (1.02, -0.035, zz + 0.12), M["planks"], 1.1)
    door.box((0.85, -0.11, 1.0), (0.95, -0.07, 1.12), M["iron"], 1.0)
    dob = door.build(bevel=0.008)
    dob.location = (-0.54, -hy + T * 0.65, 0.0)
    marker("DoorHinge", (-0.54, -hy + T * 0.65, 0.0))
    frame = MB("DoorFrame")
    frame.box((-0.68, -hy - 0.08, 0.0), (-0.55, -hy + T + 0.02, 2.28), M["timber"], 1.2)
    frame.box((0.55, -hy - 0.08, 0.0), (0.68, -hy + T + 0.02, 2.28), M["timber"], 1.2)
    frame.box((-0.68, -hy - 0.08, 2.15), (0.68, -hy + T + 0.02, 2.32), M["timber"], 1.2)
    frame.build(bevel=0.01)

    # ---- door canopy and stone steps
    can = MB("Canopy")
    can.box((-1.0, -hy - 1.05, 2.55), (1.0, -hy, 2.62), M["planks"], 1.2)
    rt = MB("CanopyRoof")
    rt.poly([(-1.1, -hy - 1.15, 2.6), (1.1, -hy - 1.15, 2.6), (1.1, -hy, 3.05), (-1.1, -hy, 3.05)], M["roof"], 1.6)
    rt.build()
    for sx in (-0.95, 0.95):
        can.box((sx - 0.06, -hy - 1.0, 0.0), (sx + 0.06, -hy - 0.88, 2.58), M["timber"], 1.0)
    can.build(bevel=0.01)
    st = MB("Steps")
    st.box((-1.1, -hy - 1.2, -0.5), (1.1, -hy - 0.0, -0.02), M["found"], 1.5)
    st.box((-0.9, -hy - 1.55, -0.75), (0.9, -hy - 1.2, -0.3), M["found"], 1.5)
    st.build(bevel=0.03)

    # ---- floors, loft, ceiling beams, stairs
    fl = MB("Floors")
    fl.box((-hx + T, -hy + T, -0.12), (hx - T, hy - T, 0.0), M["floor"], 2.0, faces=("+z",))
    # loft floor with a stair opening along the north wall (x from -1.0 to 2.6)
    lz0, lz1 = LOFT - 0.12, LOFT
    xi0, xi1, yi0, yi1 = -hx + T, hx - T, -hy + T, hy - T
    ox0, ox1, oy0 = -1.1, 2.6, yi1 - 1.15
    for (a, b, c, d) in [(xi0, ox0, yi0, yi1), (ox1, xi1, yi0, yi1), (ox0, ox1, yi0, oy0)]:
        fl.box((a, c, lz0), (b, d, lz1), M["floor"], 2.0, faces=("+z",))
        fl.box((a, c, lz0), (b, d, lz1), M["planks"], 2.0, faces=("-z", "-y", "+y", "-x", "+x"))
    fl.build()
    beams = MB("Beams")
    for x in [-3.2, -1.1, 1.0, 3.1]:
        beams.box((x - 0.12, yi0, lz0 - 0.24), (x + 0.12, yi1, lz0), M["dark"], 1.4)
    beams.box((xi0, -0.12, ridge - 0.9), (xi1, 0.12, ridge - 0.66), M["dark"], 1.4)
    for x in [-3.5, -1.2, 1.2, 3.5]:
        beams.box((x - 0.1, -1.3, EAVE + 1.25), (x + 0.1, 1.3, EAVE + 1.45), M["dark"], 1.4)
    beams.build(bevel=0.012)
    stairs = MB("Stairs")
    n_steps = 14
    rise = LOFT / n_steps
    run = (ox1 - ox0) / n_steps
    for i in range(n_steps):
        x_hi = ox1 - i * run
        stairs.box((x_hi - run - 0.02, oy0 + 0.05, i * rise), (x_hi, yi1, (i + 1) * rise), M["planks"], 1.2)
    for yy, flip in ((oy0 - 0.02, False), (oy0 + 0.05, True)):
        tri = [(ox1 + 0.05, yy, 0.0), (ox0 - 0.05, yy, LOFT - 0.25), (ox0 - 0.05, yy, LOFT + 0.05), (ox1 + 0.05, yy, rise + 0.05)]
        stairs.poly(tri[::-1] if flip else tri, M["dark"], 1.2)
    for i in range(0, n_steps, 3):
        x_hi = ox1 - i * run
        stairs.box((x_hi - 0.04, oy0 - 0.06, (i + 1) * rise), (x_hi + 0.04, oy0 + 0.02, (i + 1) * rise + 0.95), M["dark"], 1.0)
    stairs.poly([(ox1, oy0 - 0.07, rise + 0.95), (ox0, oy0 - 0.07, LOFT + 0.95), (ox0, oy0 - 0.07, LOFT + 1.03), (ox1, oy0 - 0.07, rise + 1.03)], M["dark"], 1.0)
    stairs.build(bevel=0.01)
    # railing along the loft opening
    rail = MB("Railing")
    for x in [ox0 + 0.05, ox0 + 0.9, ox0 + 1.75, ox0 + 2.6]:
        rail.box((x - 0.04, oy0 - 0.05, LOFT), (x + 0.04, oy0 + 0.03, LOFT + 0.95), M["dark"], 1.0)
    rail.box((ox0, oy0 - 0.06, LOFT + 0.9), (ox1 - 0.9, oy0 + 0.04, LOFT + 0.98), M["dark"], 1.0)
    rail.build(bevel=0.008)

    # ---- roof
    roof = MB("Roof")
    run_ = D / 2 + OVER
    drop = OVER * math.tan(PITCH) - 0.12
    th = 0.32
    for sy in (-1, 1):
        y_e = sy * run_
        z_e = EAVE - drop
        p = [(-hx - OVER, y_e, z_e), (hx + OVER, y_e, z_e), (hx + OVER, 0.0, ridge), (-hx - OVER, 0.0, ridge)]
        if sy > 0:
            p = [p[1], p[0], p[3], p[2]]
        L = math.hypot(run_, ridge - z_e)
        roof.poly(p, M["roof"], uv=[(0, 0), (W + 2 * OVER, 0), (W + 2 * OVER, L), (0, L)] if sy < 0 else [(W + 2 * OVER, 0), (0, 0), (0, L), (W + 2 * OVER, L)])
        # underside and edge thickness
        q = [(a, b, c - th) for (a, b, c) in p]
        roof.poly(list(reversed(q)), M["planks"], 1.6)
        roof.poly([p[0], q[0], q[1], p[1]], M["timber"], 1.0)
    # rescale roof UVs to tile size
    roof_ob = roof.build()
    for loop_uv in roof_ob.data.uv_layers[0].data:
        loop_uv.uv = (loop_uv.uv[0] / 2.2, loop_uv.uv[1] / 2.2) if loop_uv.uv[0] > 1.01 or loop_uv.uv[1] > 1.01 else loop_uv.uv
    rc = MB("RidgeCap")
    rc.box((-hx - OVER, -0.16, ridge - 0.04), (hx + OVER, 0.16, ridge + 0.12), M["roof"], 1.0)
    rc.build(bevel=0.03)
    # fascia boards along the gables
    fas = MB("Fascia")
    for sx in (-1, 1):
        x = sx * (hx + OVER)
        for sy in (-1, 1):
            a = Vector((x, sy * run_, EAVE - drop))
            b = Vector((x, 0.0, ridge))
            dirv = (b - a).normalized()
            nrm = Vector((0, 0, 1)).cross(dirv) if sy < 0 else dirv.cross(Vector((0, 0, 1)))
            w_ = 0.06
            fas.poly([tuple(a + Vector((sx * w_, 0, -0.22))), tuple(b + Vector((sx * w_, 0, -0.22))), tuple(b + Vector((sx * w_, 0, 0.06))), tuple(a + Vector((sx * w_, 0, 0.06)))] if sx > 0 else
                     [tuple(a + Vector((sx * w_, 0, 0.06))), tuple(b + Vector((sx * w_, 0, 0.06))), tuple(b + Vector((sx * w_, 0, -0.22))), tuple(a + Vector((sx * w_, 0, -0.22)))], M["timber"], 1.2)
    fas.build()

    # ---- dormer over the door (front slope) with a loft window looking over the pond
    dm = MB("Dormer")
    dw, dz0 = 1.8, EAVE + 0.15
    dy_front = -hy + 0.35
    dz1 = dz0 + 1.25
    dpeak = dz1 + 0.75
    back_y = -((ridge - dz1) / math.tan(PITCH)) + 0.6
    dm.box((-dw / 2, dy_front, dz0), (-dw / 2 + 0.16, back_y, dz1), M["stone"], 2.0)
    dm.box((dw / 2 - 0.16, dy_front, dz0), (dw / 2, back_y, dz1), M["stone"], 2.0)
    dm.poly([(-dw / 2, dy_front, dz1), (dw / 2, dy_front, dz1), (0.0, dy_front, dpeak)], M["stone"], 2.0)
    for sx in (-1, 1):
        a = (sx * (dw / 2 + 0.25), dy_front - 0.25, dz1 - 0.05)
        b = (sx * (dw / 2 + 0.25), back_y, dz1 - 0.05)
        c = (0.0, back_y, dpeak + 0.05)
        d = (0.0, dy_front - 0.25, dpeak + 0.05)
        pts = [a, b, c, d] if sx > 0 else [d, c, b, a]
        dm.poly(pts, M["roof"], 1.8)
    dm.box((-dw / 2, dy_front, dz0 - 0.05), (dw / 2, back_y, dz0), M["floor"], 2.0, faces=("+z",))
    dm.build(bevel=0.01)
    dwin = MB("DormerWindow")
    window(dwin, (0.0, dy_front + 0.04, dz0 + 0.65), 'x', -1, 1.1, 0.95, M["dark"], M["glass"], M["shutter"], shutters=True)
    dwin.build()

    # ---- chimney on the west gable
    ch = MB("Chimney")
    cx0, cx1 = -hx - 0.85, -hx + 0.05
    ch.box((cx0, -0.65, -0.3), (cx1, 0.65, ridge + 0.9), M["found"], 2.0)
    ch.box((cx0 - 0.1, -0.75, ridge + 0.9), (cx1 + 0.1, 0.75, ridge + 1.05), M["found"], 1.0)
    ch.build(bevel=0.03)
    marker("ChimneyTop", ((cx0 + cx1) / 2, 0.0, ridge + 1.1))

    # ---- water wheel on the east wall (separate, spins about its axle along X)
    wx = hx + 1.25
    wz = 1.85
    R = 2.25
    wheel = MB("WaterWheel")
    nseg = 28
    for side in (-0.42, 0.42):
        for i in range(nseg):
            a0 = i / nseg * math.tau
            a1 = (i + 1) / nseg * math.tau
            for (r0, r1) in [(R - 0.14, R)]:
                p = [(side - 0.04, math.cos(a0) * r0, math.sin(a0) * r0), (side - 0.04, math.cos(a1) * r0, math.sin(a1) * r0),
                     (side - 0.04, math.cos(a1) * r1, math.sin(a1) * r1), (side - 0.04, math.cos(a0) * r1, math.sin(a0) * r1)]
                q = [(x + 0.08, y, z) for (x, y, z) in p]
                wheel.poly(p[::-1], M["timber"], 1.0)
                wheel.poly(q, M["timber"], 1.0)
                wheel.poly([p[3], p[2], q[2], q[3]], M["timber"], 1.0)
                wheel.poly([q[0], q[1], p[1], p[0]], M["timber"], 1.0)
        for k in range(8):
            a = k / 8 * math.tau
            dvec = Vector((0, math.cos(a), math.sin(a)))
            nvec = Vector((0, -math.sin(a), math.cos(a)))
            p0 = Vector((side - 0.035, 0, 0)) - nvec * 0.05
            corners = [p0, p0 + dvec * (R - 0.1), p0 + dvec * (R - 0.1) + nvec * 0.1, p0 + nvec * 0.1]
            corners2 = [c + Vector((0.07, 0, 0)) for c in corners]
            wheel.poly([tuple(c) for c in corners2], M["timber"], 1.0)
            wheel.poly([tuple(c) for c in corners[::-1]], M["timber"], 1.0)
            wheel.poly([tuple(corners[0]), tuple(corners[1]), tuple(corners2[1]), tuple(corners2[0])], M["timber"], 1.0)
            wheel.poly([tuple(corners2[3]), tuple(corners2[2]), tuple(corners[2]), tuple(corners[3])], M["timber"], 1.0)
    for i in range(20):
        a = i / 20 * math.tau
        dvec = Vector((0, math.cos(a), math.sin(a)))
        tvec = Vector((0, -math.sin(a), math.cos(a)))
        c0 = dvec * (R - 0.62)
        c1 = dvec * (R + 0.02)
        for (x0_, x1_) in [(-0.46, 0.46)]:
            pa = [c0 + Vector((x0_, 0, 0)), c1 + Vector((x0_, 0, 0)), c1 + Vector((x1_, 0, 0)), c0 + Vector((x1_, 0, 0))]
            pb = [p + tvec * 0.05 for p in pa]
            wheel.poly([tuple(p) for p in pa], M["planks"], 0.9)
            wheel.poly([tuple(p) for p in pb[::-1]], M["planks"], 0.9)
    wheel.box((-0.6, -0.18, -0.18), (0.6, 0.18, 0.18), M["dark"], 1.0)
    wob = wheel.build()
    wob.location = (wx, 0.0, wz)
    marker("WheelAxle", (wx, 0.0, wz))
    axle = MB("Axle")
    axle.box((hx, -0.1, wz - 0.1), (wx + 0.6, 0.1, wz + 0.1), M["iron"], 1.0)
    axle.build()

    # (undershot wheel: turned by the mill race flowing beneath it)
    # ---- interaction / light markers (house-local)
    marker("Light_Hearth", (-hx + 1.4, 0.0, 0.7))
    marker("Light_Lamp_Table", (2.6, -2.3, 1.25))
    marker("Light_Lamp_Loft", (-3.4, -1.6, LOFT + 0.9))
    marker("Light_Porch", (0.95, -hy - 0.25, 2.3))
    marker("Spawn_Inside", (0.0, -1.5, 0.05))
    # ---- collision
    for nm, mn, mx in [
        ("WallS_L", (-hx, -hy, 0), (-0.55, -hy + T, EAVE)), ("WallS_R", (0.55, -hy, 0), (hx, -hy + T, EAVE)),
        ("WallS_Top", (-0.55, -hy, 2.15), (0.55, -hy + T, EAVE)),
        ("WallN", (-hx, hy - T, 0), (hx, hy, EAVE)), ("WallW", (-hx, -hy, 0), (-hx + T, hy, EAVE)), ("WallE", (hx - T, -hy, 0), (hx, hy, EAVE)),
        ("Floor", (-hx, -hy, -0.6), (hx, hy, 0.0)),
        ("Loft1", (xi0, yi0, lz0), (ox0, yi1, lz1)), ("Loft2", (ox1, yi0, lz0), (xi1, yi1, lz1)), ("Loft3", (ox0, yi0, lz0), (ox1, oy0, lz1)),
        ("LoftRail", (ox0, oy0 - 0.06, LOFT), (ox1 - 0.9, oy0 + 0.04, LOFT + 1.0)),
        ("RoofS", (-hx, -hy - 0.4, EAVE), (hx, -hy + 0.3, EAVE + 0.5)), ("RoofN", (-hx, hy - 0.3, EAVE), (hx, hy + 0.4, EAVE + 0.5)),
        ("Chimney", (cx0, -0.65, -0.3), (cx1, 0.65, ridge)), ("StepsTop", (-1.1, -hy - 1.2, -0.6), (1.1, -hy, -0.02)),
        ("StepsLow", (-0.9, -hy - 1.55, -0.85), (0.9, -hy - 1.2, -0.3)),
        ("Wheel", (hx, -R, wz - R + 0.6), (wx + 0.55, R, wz + R)),
    ]:
        collider(nm, mn, mx)
    # stairs as a ramp
    ramp_len = math.hypot(ox1 - ox0, LOFT)
    ang = math.atan2(LOFT, ox1 - ox0)
    rmp = collider("StairRamp", (-ramp_len / 2, -(yi1 - oy0) / 2, -0.05), (ramp_len / 2, (yi1 - oy0) / 2, 0.05))
    rmp.location = ((ox0 + ox1) / 2, (oy0 + yi1) / 2, LOFT / 2)
    rmp.rotation_euler = (0, ang, 0)
    # roof slopes (inside the loft) keep you from walking through the roof
    for sy in (-1, 1):
        r = collider(f"RoofSlope{sy}", (-hx, -0.15, -2.7), (hx, 0.15, 2.7))
        r.location = (0, sy * (D / 4), (EAVE + ridge) / 2)
        r.rotation_euler = (sy * (math.pi / 2 - PITCH), 0, 0)
    return ridge


def export():
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "mill.glb"), export_format='GLB', use_selection=True,
                              export_image_format='AUTO', export_yup=True, export_apply=True, export_extras=True)
