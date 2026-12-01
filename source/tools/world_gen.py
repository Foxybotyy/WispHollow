"""Generate Wisp Hollow terrain: heightmap, splat control map, river/path data.

Usage: python world_gen.py <game/data dir> [preview dir]
Coordinates: +X east, +Z south, metres. Grid 1025x1025, 1 m spacing, origin at centre.
"""
import json, os, sys
import numpy as np
from scipy import ndimage
from PIL import Image

OUT = sys.argv[1]
PREV = sys.argv[2] if len(sys.argv) > 2 else None
os.makedirs(OUT, exist_ok=True)
N, HALF = 1025, 512
ax = (np.arange(N) - HALF).astype(np.float32)
X, Z = np.meshgrid(ax, ax)          # X[j, i] = x, Z[j, i] = z  (row = z)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def value_noise(scale, seed):
    n = int(np.ceil(N / scale)) + 4
    g = np.random.default_rng(seed).random((n, n)).astype(np.float32)
    z = ndimage.zoom(g, scale, order=3, mode="grid-wrap")
    return z[:N, :N]


def fbm(scales, seed, gain=0.5):
    s = np.zeros((N, N), np.float32); w = 1.0; tot = 0.0
    for k, sc in enumerate(scales):
        s += value_noise(sc, seed * 31 + k) * w; tot += w; w *= gain
    return s / tot


def polyline_field(pts, heights=None, margin=140.0):
    """Distance to polyline, arc-length param and interpolated height for every grid point.
    Evaluated per segment inside a window (margin metres) for speed."""
    pts = np.asarray(pts, np.float32)
    best = np.full((N, N), 1e9, np.float32)
    s_at = np.zeros((N, N), np.float32)
    h_at = np.zeros((N, N), np.float32)
    seglen = np.linalg.norm(pts[1:] - pts[:-1], axis=1)
    cum = np.concatenate([[0], np.cumsum(seglen)])
    for k in range(len(pts) - 1):
        a, b = pts[k], pts[k + 1]
        x0 = int(max(min(a[0], b[0]) - margin + HALF, 0)); x1 = int(min(max(a[0], b[0]) + margin + HALF, N - 1)) + 1
        z0 = int(max(min(a[1], b[1]) - margin + HALF, 0)); z1 = int(min(max(a[1], b[1]) + margin + HALF, N - 1)) + 1
        if x1 <= x0 or z1 <= z0:
            continue
        Xs, Zs = X[z0:z1, x0:x1], Z[z0:z1, x0:x1]
        d = b - a; L2 = float(d @ d) + 1e-9
        t = np.clip(((Xs - a[0]) * d[0] + (Zs - a[1]) * d[1]) / L2, 0, 1)
        dist = np.hypot(Xs - (a[0] + d[0] * t), Zs - (a[1] + d[1] * t))
        win = best[z0:z1, x0:x1]
        m = dist < win
        best[z0:z1, x0:x1] = np.where(m, dist, win)
        s_at[z0:z1, x0:x1] = np.where(m, cum[k] + t * seglen[k], s_at[z0:z1, x0:x1])
        if heights is not None:
            h_at[z0:z1, x0:x1] = np.where(m, heights[k] + (heights[k + 1] - heights[k]) * t, h_at[z0:z1, x0:x1])
    return best, s_at, h_at, cum


def densify(pts, hs, ws, step=3.0):
    """Catmull-Rom through the control points; heights and widths follow arc length."""
    P = np.asarray(pts, float)
    ext = np.vstack([P[0] * 2 - P[1], P, P[-1] * 2 - P[-2]])
    out = []
    for i in range(len(P) - 1):
        p0, p1, p2, p3 = ext[i], ext[i + 1], ext[i + 2], ext[i + 3]
        seg = np.linalg.norm(p2 - p1)
        n = max(2, int(np.ceil(seg / step)))
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            q = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
            out.append((q, i + t))
    out.append((P[-1], len(P) - 1.0))
    idx = np.arange(len(P), dtype=float)
    pts_d = [(float(q[0]), float(q[1])) for q, _ in out]
    hs_d = [float(np.interp(u, idx, hs)) for _, u in out]
    ws_d = [float(np.interp(u, idx, ws)) for _, u in out]
    return pts_d, hs_d, ws_d


# ---------------------------------------------------------------- layout
POND = dict(x=8.0, z=42.0, rx=30.0, rz=20.0, y=2.0)
HOUSE = dict(x=12.0, z=14.0, w=10.0, d=8.0, y=2.7)
CRYSTAL = dict(x=-100.0, z=-10.0, r=13.0)
CAMPFIRE = dict(x=46.0, z=36.0, r=6.0)
LONE_TREE = dict(x=110.0, z=15.0)
START = dict(x=-42.0, z=90.0)

# river from the plateau, over the falls, through the grove, into the pond
RIVER_TOP = [(-14, -330), (-10, -290), (-18, -250), (-16, -214), (-19, -182), (-19, -175.6)]
RIVER_TOP_H = [27.5, 26.8, 25.9, 24.9, 24.35, 24.2]
RIVER = [(-20, -166), (-28, -140), (-24, -112), (-9, -84), (7, -60), (21, -36), (30, -13),
         (33, 6), (31, 22), (26, 31)]
RIVER_H = [10.0, 8.6, 7.4, 6.1, 5.0, 4.0, 3.2, 2.6, 2.2, 2.05]
RIVER_W = [9.0, 6.5, 6.0, 6.5, 6.0, 6.5, 6.0, 6.5, 7.0, 8.0]
OUTFLOW = [(-13, 57), (-30, 70), (-48, 92), (-58, 118), (-55, 146), (-66, 176), (-90, 202), (-122, 236), (-150, 282), (-170, 340)]
OUTFLOW_H = [2.0, 1.85, 1.6, 1.3, 0.95, 0.5, -0.3, -1.4, -2.8, -4.4]
OUTFLOW_W = [7.0, 6.0, 6.0, 6.5, 6.0, 6.5, 6.5, 7.0, 7.5, 8.0]
TAILRACE = [(31.0, -9.0), (26.5, -3.0), (21.5, 3.5), (19.0, 9.0), (18.6, 14.0), (18.9, 19.0), (19.6, 22.5), (19.2, 26.0)]
RIVER_TOP_W = [8, 8, 8, 9, 8, 7]
TAILRACE_H = [3.1, 2.85, 2.6, 2.42, 2.3, 2.18, 2.08, 2.02]
TAILRACE_W = [2.4, 2.3, 2.2, 2.1, 2.1, 2.3, 2.6, 3.0]

RIVER, RIVER_H, RIVER_W = densify(RIVER, RIVER_H, RIVER_W)
RIVER_TOP, RIVER_TOP_H, RIVER_TOP_W = densify(RIVER_TOP, RIVER_TOP_H, RIVER_TOP_W)
OUTFLOW, OUTFLOW_H, OUTFLOW_W = densify(OUTFLOW, OUTFLOW_H, OUTFLOW_W)
TAILRACE, TAILRACE_H, TAILRACE_W = densify(TAILRACE, TAILRACE_H, TAILRACE_W, step=1.0)

PATHS = [
    [(-46, 98), (-40, 84), (-36.5, 71.5)],                                   # start -> bridge (south end)
    [(-28.5, 64.5), (-27, 52), (-22, 36), (-12, 24), (0, 20), (8, 19.5)],    # bridge (north end) -> mill door
    [(12, 9.0), (8, -8), (-2, -32), (-14, -58), (-30, -88), (-40, -118), (-41, -142), (-34, -160)],  # mill -> falls
    [(17, 20), (28, 22), (40, 30), (46, 34)],                                # mill -> campfire
    [(50, 38), (66, 34), (84, 28), (100, 20), (108, 17)],                    # campfire -> meadow tree
    [(-27, 52), (-46, 40), (-66, 24), (-84, 8), (-94, -4)],                  # -> crystal glade
]

# ---------------------------------------------------------------- heights
base = fbm([300, 150, 80, 40, 20, 10], 1)
detail = fbm([12, 6, 3], 2)
mount = fbm([220, 110, 55, 27, 13], 3)

r_basin = np.hypot((X - 0) / 235.0, (Z + 20) / 262.0)
floor_h = 7.2 + (base - 0.5) * 12.0 + (detail - 0.5) * 0.9
# gentle bowl toward the pond
floor_h -= 3.4 * np.exp(-((X - 8) ** 2 + (Z - 42) ** 2) / (2 * 60.0 ** 2))
# meadow to the east: softer rolling
meadow = np.exp(-((X - 95) ** 2 / (2 * 55.0 ** 2) + (Z - 30) ** 2 / (2 * 45.0 ** 2)))
floor_h = floor_h * (1 - 0.55 * meadow) + (7.0 + (base - 0.5) * 5) * 0.55 * meadow
# crystal hill
hill = np.exp(-((X - CRYSTAL["x"]) ** 2 + (Z - CRYSTAL["z"]) ** 2) / (2 * 34.0 ** 2))
floor_h += 15.0 * hill
# north plateau: gentle rise, but a sheer rock step where the river falls
cliff_x = smooth(48, 30, np.abs(X + 19))                    # sheer wall ~60 m wide around the falls
cliff_line = -172.5 + 3.0 * np.sin(X * 0.11) + 1.5 * np.sin(X * 0.37 + 1)
plateau_top = 24.6 + (mount - 0.5) * 5 + (detail - 0.5) * 0.8
gentle = smooth(-140, -205, Z)
sheer = smooth(cliff_line + 2.2, cliff_line - 2.2, Z)
floor_h = np.where(Z < -120, floor_h * (1 - (gentle * (1 - cliff_x) + sheer * cliff_x))
                   + plateau_top * (gentle * (1 - cliff_x) + sheer * cliff_x), floor_h)
# mountains around the rim
rim = smooth(0.60, 1.12, r_basin) ** 1.3
far = smooth(1.02, 2.6, r_basin) ** 1.3
h = floor_h + rim * (26 + 64 * mount) + far * (110 + 165 * mount)
# valley of the river above the falls, cut through the northern mountains
d_top, s_top, wsurf_top, _ = polyline_field(RIVER_TOP, RIVER_TOP_H)
vtop = np.exp(-(d_top ** 2) / (2 * 34.0 ** 2)) * smooth(-185, -235, Z)
h = h * (1 - vtop) + (wsurf_top + 2.5 + d_top * 0.22 + (detail - 0.5)) * vtop
# south-west gorge where the outflow leaves the valley
d_out, s_out, wsurf_out, _ = polyline_field(OUTFLOW, OUTFLOW_H)
gorge = np.exp(-(d_out ** 2) / (2 * 20.0 ** 2)) * smooth(120, 220, s_out)
h = h * (1 - gorge) + (wsurf_out + 2.0 + d_out * 0.2 + (detail - 0.5)) * gorge


def flatten(cx, cz, rx, rz, y, fall):
    global h
    e = np.hypot((X - cx) / rx, (Z - cz) / rz)
    w = 1 - smooth(1.0, 1.0 + fall, e)
    h = h * (1 - w) + y * w


flatten(HOUSE["x"], HOUSE["z"] - 1, 9.5, 8.5, HOUSE["y"] - 0.05, 0.9)
flatten(CAMPFIRE["x"], CAMPFIRE["z"], 7, 7, float(np.interp(0, [0], [3.2])), 1.2)
crest = float(ndimage.gaussian_filter(h, 4)[int(CRYSTAL["z"]) + HALF, int(CRYSTAL["x"]) + HALF])
flatten(CRYSTAL["x"], CRYSTAL["z"], 8.0, 8.0, crest, 1.8)
flatten(START["x"], START["z"], 6, 6, float(h[int(START["z"]) + HALF, int(START["x"]) + HALF]), 1.5)

# keep a raised bank around the pond so water stays inside
th_p = np.arctan2(Z - POND["z"], X - POND["x"])
shore = 1 + 0.09 * np.sin(2 * th_p + 0.5) + 0.07 * np.sin(3 * th_p + 2.1) + 0.045 * np.sin(5 * th_p + 0.3) + 0.03 * np.sin(8 * th_p + 1.7)
e_p = np.hypot((X - POND["x"]) / POND["rx"], (Z - POND["z"]) / POND["rz"]) / shore
ring = np.clip(e_p - 1.0, 0, None) * min(POND["rx"], POND["rz"])          # metres outside the shore
pond_target = POND["y"] + 0.3 + ring * 0.09
pond_w = 1 - smooth(0.0, 26.0, ring)
h = np.where(e_p >= 1.0, h * (1 - pond_w) + np.maximum(pond_target, h * 0 + POND["y"] + 0.3) * pond_w, h)

# rivers: carve channels below the water surface and keep banks above it
def valley(pts, hs, ws, valley_w=26.0, region=None):
    """Ease terrain down toward a river and keep its banks just above the water."""
    global h
    d, s_, wsurf, cum = polyline_field(pts, hs)
    widths = np.interp(s_, cum, ws)
    half = widths * 0.5
    out = np.clip(d - half, 0, None)
    reg = np.ones_like(h) if region is None else region
    target = wsurf + 0.32 + out * 0.11
    vw = (1 - smooth(0.0, valley_w, out)) * reg
    h = h * (1 - vw) + np.maximum(target, np.minimum(h, target + out * 0.35)) * vw
    near = (d > half) & (out < valley_w * 0.6) & (reg > 0.5)
    h = np.where(near, np.maximum(h, wsurf + 0.22), h)
    return dict(d=d, ws=wsurf, w=widths, reg=reg)


def channel(f, bed_depth):
    global h
    q = f["d"] / (f["w"] * 0.5)
    bed = f["ws"] - 0.25 - bed_depth * np.clip(1 - q ** 2, 0, 1)
    edge = smooth(0.7, 1.0, q)
    chan = bed * (1 - edge) + (f["ws"] + 0.12) * edge
    h = np.where((q < 1.0) & (f["reg"] > 0.5), np.minimum(h, chan), h)


f_riv = valley(RIVER, RIVER_H, RIVER_W, region=smooth(-170.5, -166.5, Z))
f_top = valley(RIVER_TOP, RIVER_TOP_H, RIVER_TOP_W, valley_w=18.0, region=smooth(-173.6, -175.8, Z))
f_out = valley(OUTFLOW, OUTFLOW_H, OUTFLOW_W)
f_tail = valley(TAILRACE, TAILRACE_H, TAILRACE_W, valley_w=6.0)

# paths: gently sink and smooth along the line (before channels are cut)
path_mask = np.zeros((N, N), np.float32)
for P in PATHS:
    d, s, _, _ = polyline_field(P)
    path_mask = np.maximum(path_mask, 1 - smooth(1.2, 2.4, d))
hs = ndimage.gaussian_filter(h, 2.0)
h = h * (1 - path_mask * 0.85) + (hs - 0.08) * path_mask * 0.85
hg = ndimage.gaussian_filter(h, 0.6)
h = np.where(np.abs(Z + 172) < 6, h * 0.5 + hg * 0.5, hg)

# cut the channels, plunge pool and pond basin last so nothing refills them
channel(f_riv, 1.1); channel(f_top, 1.0); channel(f_out, 1.0); channel(f_tail, 0.6)
d_riv, ws_riv, w_riv = f_riv["d"], f_riv["ws"], f_riv["w"]
d_top2, ws_top, w_top = f_top["d"], f_top["ws"], f_top["w"]
d_out2, ws_out, w_out = f_out["d"], f_out["ws"], f_out["w"]
d_tail, ws_tail, w_tail = f_tail["d"], f_tail["ws"], f_tail["w"]
pool = np.hypot((X + 20) / 13.0, (Z + 164) / 10.0)
h = np.where(pool < 1, np.minimum(h, 10.0 - 2.4 * (1 - pool ** 2) - 0.2), h)
rim_zone = (pool >= 0.98) & (pool < 1.45) & (d_riv > w_riv * 0.5 + 0.3) & (Z > -171)
h = np.where(rim_zone, np.maximum(h, 10.12 - (pool - 0.98) * 1.6), h)
inside_p = e_p < 1.0
pond_bed = POND["y"] - 0.35 - 2.6 * np.clip(1 - e_p ** 2, 0, 1) + (detail - 0.5) * 0.25
h = np.where(inside_p, np.minimum(h, pond_bed), h)
# front yard: graded from the porch down toward the pond, never above the porch
yard = (np.abs(X - (HOUSE["x"] + 0.5)) < 5.5) & (Z > HOUSE["z"] + 3.5) & (Z < HOUSE["z"] + 10.0)
h = np.where(yard, np.minimum(h, HOUSE["y"] - 0.1 - np.clip(Z - (HOUSE["z"] + 3.8), 0, None) * 0.05), h)
hx = np.abs(X - HOUSE["x"]); hz = np.abs(Z - HOUSE["z"])
h = np.where((hx < HOUSE["w"] / 2 + 0.6) & (hz < HOUSE["d"] / 2 + 0.6), np.minimum(h, HOUSE["y"] - 0.12), h)
h = h.astype(np.float32)

# ---------------------------------------------------------------- splat control
slope = np.hypot(*np.gradient(h))                       # rise per metre
forest_n = fbm([90, 45, 20], 5)
north_grove = smooth(-20, -70, Z)
open_meadow = meadow
forest = np.clip((forest_n - 0.45) * 2.4 + north_grove * 0.8 + rim * 0.6 - open_meadow * 1.2
                 - np.exp(-((X - 8) ** 2 / (2 * 45.0 ** 2) + (Z - 30) ** 2 / (2 * 38.0 ** 2))) * 0.9, 0, 1)
wet = np.zeros((N, N), np.float32)
for d, wsurf, wd in [(d_riv, ws_riv, w_riv), (d_top2, ws_top, w_top), (d_out2, ws_out, w_out), (d_tail, ws_tail, w_tail)]:
    wet = np.maximum(wet, 1 - smooth(0.55, 0.9, d / (wd * 0.5 + 1.2)))
wet = np.maximum(wet, 1 - smooth(1.0, 1.12, e_p))
wet = np.maximum(wet, (pool < 1.25).astype(np.float32))

R = np.clip(1 - forest, 0, 1)                           # meadow grass
G = forest                                              # forest floor (needles, leaves)
B = path_mask * (0.75 + 0.25 * fbm([6, 3], 9))          # dirt path
A = wet                                                 # pebbles
# camp and crystal clearings get some dirt
camp = 1 - smooth(3.0, 6.5, np.hypot(X - CAMPFIRE["x"], Z - CAMPFIRE["z"]))
B = np.maximum(B, camp * 0.8)
circle = 1 - smooth(9.5, 12.5, np.hypot(X - CRYSTAL["x"], Z - CRYSTAL["z"]))
B = np.maximum(B, circle * 0.35)
house_dirt = 1 - smooth(0.9, 1.25, np.hypot((X - HOUSE["x"]) / 7.5, (Z - HOUSE["z"]) / 6.5))
B = np.maximum(B, house_dirt * 0.7)
stack = np.stack([R, G, B, A], -1)
stack[..., 0] *= (1 - stack[..., 2]) * (1 - stack[..., 3])
stack[..., 1] *= (1 - stack[..., 2]) * (1 - stack[..., 3])
stack[..., 2] *= (1 - stack[..., 3] * 0.8)
ssum = stack.sum(-1, keepdims=True) + 1e-5
stack = stack / ssum
ctrl = (stack[:-1, :-1] * 255).round().astype(np.uint8)
Image.fromarray(ctrl, "RGBA").save(os.path.join(OUT, "control.png"))

h.tofile(os.path.join(OUT, "heights.r32"))
os.makedirs(os.path.join(os.path.dirname(__file__), "..", "cache"), exist_ok=True)
np.save(os.path.join(os.path.dirname(__file__), "..", "cache", "forest_mask.npy"), forest)  # for placement (not imported by Godot)

# water surface map for the terrain shader and gameplay (1024 x 1024, -100 = dry)
wmap = np.full((N, N), -100.0, np.float32)
wmap = np.where(e_p < 1.12, np.maximum(wmap, POND["y"]), wmap)
for f, extra in [(f_riv, 3.0), (f_top, 3.0), (f_out, 3.0), (f_tail, 2.0)]:
    m = (f["d"] < f["w"] * 0.5 + extra) & (f["reg"] > 0.5)
    wmap = np.where(m, np.maximum(wmap, f["ws"]), wmap)
wmap = np.where(pool < 1.0, np.maximum(wmap, 10.0), wmap)
wmap[:-1, :-1].astype(np.float32).tofile(os.path.join(OUT, "water.r32"))

world = dict(
    size=N, half=HALF, pond=POND, house=HOUSE, crystal=dict(CRYSTAL, y=crest), campfire=CAMPFIRE,
    lone_tree=LONE_TREE, start=dict(START, y=float(h[int(START["z"]) + HALF, int(START["x"]) + HALF])),
    river=dict(points=RIVER, heights=RIVER_H, widths=RIVER_W),
    river_top=dict(points=RIVER_TOP, heights=RIVER_TOP_H, widths=RIVER_TOP_W),
    outflow=dict(points=OUTFLOW, heights=OUTFLOW_H, widths=OUTFLOW_W),
    tailrace=dict(points=TAILRACE, heights=TAILRACE_H, widths=TAILRACE_W),
    falls=dict(x=-19.0, z_top=-175.6, top=24.2, bottom=10.0, width=7.0),
    paths=PATHS,
)
json.dump(world, open(os.path.join(OUT, "world.json"), "w"), indent=1)
print("height range", float(h.min()), float(h.max()), "crest", crest, "start", world["start"])

if PREV:
    os.makedirs(PREV, exist_ok=True)
    # hillshade preview
    gy, gx = np.gradient(h)
    nx, nz = -gx, -gy
    light = np.clip((nx * -0.6 + nz * -0.6 + 1.0) / np.sqrt(nx ** 2 + nz ** 2 + 1.0), 0, 1)
    hn = np.clip((h + 5) / 60.0, 0, 1)
    col = np.stack([hn * 0.6 + 0.2, hn * 0.5 + 0.35, hn * 0.3 + 0.2], -1) * light[..., None]
    col[..., 2] = np.where(h < np.maximum(ws_riv, 0) * 0 + -99, 1, col[..., 2])
    water = (inside_p & (h < POND["y"])) | ((d_riv < w_riv * 0.5) & (h < ws_riv)) | ((d_out2 < w_out * 0.5) & (h < ws_out))
    col[water] = [0.15, 0.35, 0.55]
    col = col * 0.7 + stack[..., :3] * 0.3 * np.array([0.3, 0.6, 1.0])
    Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8)).resize((1024, 1024)).save(os.path.join(PREV, "terrain_preview.png"))
    Image.fromarray(ctrl[..., :3]).save(os.path.join(PREV, "control_preview.png"))
