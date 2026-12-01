"""Scatter trees, rocks, plants and grass for Wisp Hollow.

Usage: python place_gen.py <game/data dir>
Writes placements.json (instances per asset) and grass.bin + grass.json (chunked grass clumps).
"""
import json, os, sys, math
import numpy as np
from scipy import ndimage
from PIL import Image

D = sys.argv[1]
rng = np.random.default_rng(1234)
N, HALF = 1025, 512
h = np.fromfile(os.path.join(D, "heights.r32"), np.float32).reshape(N, N)
water = np.fromfile(os.path.join(D, "water.r32"), np.float32).reshape(1024, 1024)
ctrl = np.asarray(Image.open(os.path.join(D, "control.png")).convert("RGBA")).astype(np.float32) / 255.0
forest = np.load(os.path.join(os.path.dirname(__file__), "..", "cache", "forest_mask.npy"))
W = json.load(open(os.path.join(D, "world.json")))

gy, gx = np.gradient(h)
slope = np.degrees(np.arctan(np.hypot(gx, gy)))
dry = water <= -50
wdist = ndimage.distance_transform_edt(dry)                    # metres to the nearest water cell (1024 grid)


def hb(x, z):
    return float(ndimage.map_coordinates(h, [[z + HALF], [x + HALF]], order=1)[0])


def g1024(arr, x, z):
    return arr[int(np.clip(z + HALF, 0, 1023)), int(np.clip(x + HALF, 0, 1023))]


def g1025(arr, x, z):
    return arr[int(np.clip(round(z + HALF), 0, 1024)), int(np.clip(round(x + HALF), 0, 1024))]


def r_basin(x, z):
    return math.hypot(x / 235.0, (z + 20) / 262.0)


def pond_e(x, z):
    p = W["pond"]
    return math.hypot((x - p["x"]) / p["rx"], (z - p["z"]) / p["rz"])


# exclusion zones (x, z, radius)
H_ = W["house"]
EXCL = [(H_["x"], H_["z"] + 2, 15.0), (W["campfire"]["x"], W["campfire"]["z"], 8.0),
        (W["crystal"]["x"], W["crystal"]["z"], 19.0), (W["start"]["x"], W["start"]["z"], 6.0),
        (-32.0, 72.0, 8.0), (W["lone_tree"]["x"], W["lone_tree"]["z"], 12.0),
        (W["falls"]["x"], W["falls"]["z_top"] + 6, 14.0)]


def excluded(x, z, extra=0.0):
    for ex, ez, r in EXCL:
        if (x - ex) ** 2 + (z - ez) ** 2 < (r + extra) ** 2:
            return True
    return False


def path_at(x, z):
    return g1024(ctrl[..., 2], x, z)


class Poisson:
    """Dart throwing with a shared spatial hash so different species keep their distance."""

    def __init__(self, cell=4.0):
        self.cell = cell
        self.grid = {}

    def ok(self, x, z, r):
        c = self.cell
        ix, iz = int(math.floor(x / c)), int(math.floor(z / c))
        rr = int(math.ceil(r / c)) + 1
        for i in range(ix - rr, ix + rr + 1):
            for k in range(iz - rr, iz + rr + 1):
                for (px, pz, pr) in self.grid.get((i, k), ()):
                    if (px - x) ** 2 + (pz - z) ** 2 < min(r, pr) ** 2:
                        return False
        return True

    def add(self, x, z, r):
        key = (int(math.floor(x / self.cell)), int(math.floor(z / self.cell)))
        self.grid.setdefault(key, []).append((x, z, r))


trees = Poisson(4.0)
out = {"trees": {}, "rocks": {}, "plants": {}, "props": {}}


def put(cat, name, x, z, rot=None, scale=1.0, sink=0.0, y=None):
    yy = hb(x, z) - sink if y is None else y
    out[cat].setdefault(name, []).append([round(x, 2), round(yy, 3), round(z, 2), round(rng.uniform(0, math.tau) if rot is None else rot, 3), round(scale, 3)])


def scatter(count, area, test, r, fn):
    """area: (x0, x1, z0, z1). test(x, z) -> probability 0..1."""
    placed = 0
    tries = 0
    while placed < count and tries < max(count * 40, 6000):
        tries += 1
        x = rng.uniform(area[0], area[1]); z = rng.uniform(area[2], area[3])
        p = test(x, z)
        if p <= 0 or rng.random() > p:
            continue
        rr = r(x, z) if callable(r) else r
        if not trees.ok(x, z, rr):
            continue
        trees.add(x, z, rr)
        fn(x, z)
        placed += 1
    return placed


# ---- hero trees
put("trees", "broad_b", W["lone_tree"]["x"], W["lone_tree"]["z"], rot=0.6, scale=1.55, sink=0.2)
trees.add(W["lone_tree"]["x"], W["lone_tree"]["z"], 10)
for (x, z, s, v) in [(-6.0, 6.0, 1.05, "broad_a"), (28.0, 1.0, 1.15, "broad_c"), (33.0, 50.0, 1.0, "broad_a"), (-22.0, 26.0, 1.1, "broad_c")]:
    put("trees", v, x, z, scale=s, sink=0.2); trees.add(x, z, 7)


def basic_ok(x, z, max_slope, min_wd, path_clear=0.15):
    if abs(x) > 505 or abs(z) > 505:
        return False
    if g1025(slope, x, z) > max_slope:
        return False
    if g1024(wdist, x, z) < min_wd:
        return False
    if path_at(x, z) > path_clear:
        return False
    return not excluded(x, z)


# ---- redwood grove (north, along the river) and scattered giants on the valley sides
def redwood_p(x, z):
    if not basic_ok(x, z, 30, 6.0):
        return 0
    rb = r_basin(x, z)
    if rb > 1.18 or hb(x, z) > 120:
        return 0
    f = g1025(forest, x, z)
    north = np.clip((-z - 10) / 50.0, 0, 1)
    riverside = 1.0 if (g1024(wdist, x, z) < 45 and z < -20) else 0.0
    return float(np.clip(f * 0.6 + north * 0.7 + riverside * 0.4 - 0.35, 0, 1))


n_red = scatter(560, (-260, 260, -330, 120), redwood_p, lambda x, z: 8.5 if z < -30 else 11.0,
                lambda x, z: put("trees", ["redwood_a", "redwood_b", "redwood_c"][rng.integers(3)], x, z, scale=rng.uniform(0.85, 1.12), sink=0.4))


# ---- firs on the hills and up the mountains to the tree line
def fir_p(x, z):
    if not basic_ok(x, z, 38, 4.0):
        return 0
    rb = r_basin(x, z)
    y = hb(x, z)
    line = 225 + 25 * math.sin(x * 0.02) * math.cos(z * 0.017)
    if y > line:
        return 0
    f = g1025(forest, x, z)
    hills = np.clip((rb - 0.5) / 0.35, 0, 1)
    meadow = math.exp(-((x - 95) ** 2 / (2 * 55.0 ** 2) + (z - 30) ** 2 / (2 * 45.0 ** 2)))
    return float(np.clip(f * 0.8 + hills * 0.75 - meadow * 1.5 - 0.25, 0, 1)) * (1.0 - 0.5 * float(y > line - 30))


n_fir = scatter(4200, (-505, 505, -505, 505), fir_p, lambda x, z: 6.5 if r_basin(x, z) < 1.15 else 10.0,
                lambda x, z: put("trees", ["fir_a", "fir_b", "fir_c"][rng.integers(3)], x, z, scale=rng.uniform(0.8, 1.25), sink=0.25))


# ---- broadleaf trees around the pond, along the outflow and at meadow edges
def broad_p(x, z):
    if not basic_ok(x, z, 24, 3.5):
        return 0
    e = pond_e(x, z)
    ring = 1.0 if 1.18 < e < 2.6 else 0.0
    if 1.0 < e < 1.18:
        return 0
    f = g1025(forest, x, z)
    outflow = 1.0 if (z > 40 and g1024(wdist, x, z) < 26 and r_basin(x, z) < 1.0) else 0.0
    meadow = math.exp(-((x - 95) ** 2 / (2 * 55.0 ** 2) + (z - 30) ** 2 / (2 * 45.0 ** 2)))
    edge = 1.0 if 0.35 < meadow < 0.75 else 0.0
    valley = 0.18 if r_basin(x, z) < 0.75 and f < 0.6 else 0.0
    return min(1.0, ring * 0.75 + outflow * 0.6 + edge * 0.5 + valley)


n_broad = scatter(380, (-200, 220, -120, 230), broad_p, 9.5,
                  lambda x, z: put("trees", ["broad_a", "broad_b", "broad_c"][rng.integers(3)], x, z, scale=rng.uniform(0.85, 1.2), sink=0.2))


# ---- bushes: forest edges, river and pond banks
def bush_p(x, z):
    if not basic_ok(x, z, 32, 2.2, 0.2):
        return 0
    f = g1025(forest, x, z)
    wd = g1024(wdist, x, z)
    bank = 1.0 if wd < 12 else 0.0
    edge = 1.0 if 0.2 < f < 0.7 else 0.0
    return min(1.0, bank * 0.5 + edge * 0.45) * (1.0 if r_basin(x, z) < 1.05 else 0.25)


n_bush = scatter(1400, (-250, 250, -260, 250), bush_p, 3.6,
                 lambda x, z: put("trees", ["bush_a", "bush_b"][rng.integers(2)], x, z, scale=rng.uniform(0.75, 1.35), sink=0.1))

# ---- rocks in and along the rivers
rocks_small = ["rock07", "rock08", "rock09", "rock10", "rock11", "rock12", "rock13"]
rocks_big = ["rock01", "rock02", "rock03", "rock04", "rock05", "rock06"]
rp = Poisson(2.0)
cnt = 0
for key in ("river", "outflow", "river_top"):
    pts = W[key]["points"]; wsurf = W[key]["heights"]; wid = W[key]["widths"]
    for i in range(0, len(pts) - 1):
        for _ in range(2):
            if rng.random() > 0.55:
                continue
            x0, z0 = pts[i]; x1, z1 = pts[i + 1]
            t = rng.random(); x = x0 + (x1 - x0) * t; z = z0 + (z1 - z0) * t
            dx, dz = z1 - z0, -(x1 - x0); L = math.hypot(dx, dz) + 1e-6
            side = rng.uniform(-1.0, 1.0) * (wid[i] * 0.5 + 2.0)
            x += dx / L * side; z += dz / L * side
            if abs(x) > 500 or abs(z) > 500 or excluded(x, z, -6) or not rp.ok(x, z, 2.2):
                continue
            rp.add(x, z, 2.2)
            s = rng.uniform(0.45, 1.25)
            v = rocks_small[rng.integers(len(rocks_small))]
            if v in ("rock11", "rock13"):
                s = min(s, 0.8)
            put("rocks", "moss_" + v, x, z, scale=s, sink=0.38 * s)
            cnt += 1
# around the plunge pool and under the cliff
f = W["falls"]
for k in range(26):
    a = rng.uniform(0, math.tau); rr = rng.uniform(11, 19)
    x = f["x"] + math.cos(a) * rr; z = -164 + math.sin(a) * rr * 0.8
    if z < -171:
        continue
    s = rng.uniform(0.7, 1.8)
    put("rocks", "moss_" + (rocks_big if s > 1.2 else rocks_small)[rng.integers(6)], x, z, scale=s, sink=0.3 * s)
# bushes along the top of the falls cliff (hide its jagged lip) and boulders at its foot; own RNG so the
# rest of the layout stays put
crng = np.random.default_rng(4242)
def cliff_line(x):
    return -172.5 + 3.0 * math.sin(x * 0.11) + 1.5 * math.sin(x * 0.37 + 1)
for x in np.arange(-47.0, 9.0, 2.3):
    if abs(x + 19) < 5.5:
        continue
    xx = float(x + crng.uniform(-0.6, 0.6))
    zz = cliff_line(xx) - crng.uniform(2.9, 4.2)
    put("trees", ["bush_a", "bush_b"][int(crng.integers(2))], xx, zz, rot=float(crng.uniform(0, math.tau)),
        scale=float(crng.uniform(0.8, 1.35)), sink=0.1)
for x in list(np.arange(-46.0, -33.0, 3.4)) + list(np.arange(-5.0, 8.0, 3.4)):
    xx = float(x + crng.uniform(-0.8, 0.8))
    zz = cliff_line(xx) + crng.uniform(2.6, 4.0)
    s = float(crng.uniform(0.9, 1.6))
    put("rocks", "moss_" + rocks_big[int(crng.integers(6))], xx, zz, rot=float(crng.uniform(0, math.tau)), scale=s, sink=0.35 * s)
for side in (-1, 1):
    for k in range(9):
        xx = -19.0 + side * float(crng.uniform(6.5, 30.0))
        yy = float(crng.uniform(10.8, 21.0))
        zz = cliff_line(xx) + 2.2 - 4.4 * (yy - 10.0) / 14.0 + 0.4
        put("rocks", "moss_" + rocks_big[int(crng.integers(6))], xx, zz, rot=float(crng.uniform(0, math.tau)),
            scale=float(crng.uniform(1.1, 2.0)), y=yy)
# boulders through the forest and on the hills
def boulder_p(x, z):
    if not basic_ok(x, z, 42, 3.0):
        return 0
    f = g1025(forest, x, z)
    return 0.15 + f * 0.6 if r_basin(x, z) < 1.25 else 0.0


scatter(170, (-300, 300, -300, 280), boulder_p, 14.0,
        lambda x, z: put("rocks", ["moss_" + rocks_big[rng.integers(6)], "boulder_01", "stone_01"][rng.choice(3, p=[0.6, 0.25, 0.15])], x, z,
                         scale=rng.uniform(0.6, 1.4), sink=0.35))
# logs, stumps, roots in the forest
scatter(26, (-220, 220, -260, 160), lambda x, z: g1025(forest, x, z) * float(basic_ok(x, z, 18, 5.0)), 12.0,
        lambda x, z: put("props", "dead_tree_trunk", x, z, scale=rng.uniform(0.8, 1.2), sink=0.15))
scatter(40, (-220, 220, -260, 160), lambda x, z: g1025(forest, x, z) * float(basic_ok(x, z, 25, 3.0)), 8.0,
        lambda x, z: put("props", "tree_stump_01", x, z, scale=rng.uniform(0.9, 1.4), sink=0.1))
scatter(60, (-220, 220, -260, 160), lambda x, z: g1025(forest, x, z) * float(basic_ok(x, z, 25, 3.0)), 6.0,
        lambda x, z: put("props", "dry_branches_medium_01", x, z, scale=rng.uniform(0.9, 1.6), sink=0.0))
# roots at the foot of some redwoods near the paths
for v in ("redwood_a", "redwood_b", "redwood_c"):
    for t in out["trees"].get(v, []):
        if math.hypot(t[0], t[2] + 60) < 150 and rng.random() < 0.35:
            put("props", "root_cluster_01", t[0], t[2], scale=t[4] * rng.uniform(0.75, 0.95), sink=0.35)

# ---- ground plants (instanced): ferns, shrubs, nettles, flowers
plants = Poisson(1.0)


def plant_scatter(name, count, area, test, r, smin, smax):
    n = 0; tries = 0
    while n < count and tries < count * 30:
        tries += 1
        x = rng.uniform(area[0], area[1]); z = rng.uniform(area[2], area[3])
        p = test(x, z)
        if p <= 0 or rng.random() > p or not plants.ok(x, z, r) or not trees.ok(x, z, 2.2):
            continue
        plants.add(x, z, r)
        put("plants", name, x, z, scale=rng.uniform(smin, smax), sink=0.02)
        n += 1
    return n


def fern_p(x, z):
    if not basic_ok(x, z, 32, 1.2, 0.25):
        return 0
    f = g1025(forest, x, z)
    north = 1.0 if z < -15 else 0.4
    near_w = 1.0 if g1024(wdist, x, z) < 22 else 0.6
    return f * north * near_w if r_basin(x, z) < 1.1 else 0.0


nf = plant_scatter("fern", 6500, (-230, 230, -250, 150), fern_p, 1.6, 2.2, 4.2)
ns = plant_scatter("shrub", 700, (-230, 230, -250, 230), lambda x, z: 0.6 * bush_p(x, z), 2.2, 0.8, 1.3)


def meadow_p(x, z):
    if not basic_ok(x, z, 22, 1.5, 0.2):
        return 0
    g = g1024(ctrl[..., 0], x, z)
    return g * (1.0 if r_basin(x, z) < 0.9 else 0.3)


nd = plant_scatter("dandelion", 3800, (-200, 230, -150, 230), meadow_p, 0.5, 1.4, 2.4)
nc = plant_scatter("celandine", 3200, (-200, 230, -150, 230), meadow_p, 0.45, 1.6, 2.6)
nn = plant_scatter("nettle", 1600, (-230, 230, -250, 230), lambda x, z: 0.5 * fern_p(x, z) + 0.3 * bush_p(x, z), 0.6, 2.5, 4.5)

# ---- mushrooms: little clusters near redwoods and the river in the grove
mush = []
for v in ("redwood_a", "redwood_b", "redwood_c"):
    for t in out["trees"].get(v, []):
        if t[2] < -10 and math.hypot(t[0], t[2]) < 260 and rng.random() < 0.3:
            a = rng.uniform(0, math.tau); rr = rng.uniform(2.0, 4.0)
            x = t[0] + math.cos(a) * rr; z = t[2] + math.sin(a) * rr
            if basic_ok(x, z, 28, 1.5, 0.3):
                mush.append([round(x, 2), round(hb(x, z), 3), round(z, 2), round(rng.uniform(0, math.tau), 3), rng.integers(2, 6).item()])
out["mushrooms"] = mush

# ---- grass clumps, chunked
CH = 32
cells = []
gx_ = []
for z in range(-300, 300):
    for x in range(-300, 300):
        pass
grass = []
area_x = np.arange(-330, 330); area_z = np.arange(-330, 300)
XX, ZZ = np.meshgrid(area_x, area_z)
ii = (XX + HALF).astype(int); jj = (ZZ + HALF).astype(int)
R = ctrl[np.clip(jj, 0, 1023), np.clip(ii, 0, 1023), 0]
G = ctrl[np.clip(jj, 0, 1023), np.clip(ii, 0, 1023), 1]
B = ctrl[np.clip(jj, 0, 1023), np.clip(ii, 0, 1023), 2]
A = ctrl[np.clip(jj, 0, 1023), np.clip(ii, 0, 1023), 3]
SL = slope[jj, ii]
WD = wdist[np.clip(jj, 0, 1023), np.clip(ii, 0, 1023)]
dens = (R * 4.6 + G * 0.6) * (1 - B) ** 3 * (1 - A) ** 2 * np.clip((36 - SL) / 14.0, 0, 1) * (WD > 0.8)
counts = rng.poisson(dens)
rows = []
for (zz, xx) in zip(*np.nonzero(counts)):
    x0 = float(XX[zz, xx]); z0 = float(ZZ[zz, xx])
    for k in range(counts[zz, xx]):
        x = x0 + rng.random(); z = z0 + rng.random()
        if excluded(x, z, -4):
            continue
        rows.append((x, z))
rows = np.array(rows, np.float32)
ys = ndimage.map_coordinates(h, [rows[:, 1] + HALF, rows[:, 0] + HALF], order=1).astype(np.float32)
n = len(rows)
rot = rng.uniform(0, math.tau, n).astype(np.float32)
sc = rng.uniform(0.55, 1.15, n).astype(np.float32)
var = rng.integers(0, 5, n).astype(np.float32)
shade = rng.uniform(0.0, 1.0, n).astype(np.float32)
cx = np.floor((rows[:, 0] + HALF) / CH).astype(int); cz = np.floor((rows[:, 1] + HALF) / CH).astype(int)
order = np.lexsort((cx, cz))
rows = rows[order]; ys = ys[order]; rot = rot[order]; sc = sc[order]; var = var[order]; shade = shade[order]; cx = cx[order]; cz = cz[order]
regions = [(0.20, 0.745, 0.49, 0.89), (0.59, 0.745, 0.82, 0.86), (0.02, 0.87, 0.20, 1.0), (0.24, 0.885, 0.49, 1.0), (0.575, 0.865, 0.80, 1.0)]
aspect = np.array([(r[2] - r[0]) / (r[3] - r[1]) for r in regions], np.float32)
hgt = 0.62 * sc * rng.uniform(0.85, 1.25, n).astype(np.float32)
wid = hgt * aspect[var.astype(int)] * 0.62
ccx = (cx + 0.5) * CH - HALF; ccz = (cz + 0.5) * CH - HALF
ccy = ndimage.map_coordinates(h, [ccz + HALF, ccx + HALF], order=1).astype(np.float32)
c, s_ = np.cos(rot), np.sin(rot)
buf = np.zeros((n, 16), np.float32)
# basis = rotY(rot) * scale(wid, hgt, wid), stored as the rows of a 3x4 matrix
buf[:, 0] = c * wid; buf[:, 1] = 0; buf[:, 2] = s_ * wid; buf[:, 3] = rows[:, 0] - ccx
buf[:, 4] = 0; buf[:, 5] = hgt; buf[:, 6] = 0; buf[:, 7] = (ys - 0.03) - ccy
buf[:, 8] = -s_ * wid; buf[:, 9] = 0; buf[:, 10] = c * wid; buf[:, 11] = rows[:, 1] - ccz
buf[:, 12] = rng.random(n); buf[:, 13] = var; buf[:, 14] = shade; buf[:, 15] = 0
data = buf
index = []
start = 0
keys = cz * 1000 + cx
for k in range(1, len(data) + 1):
    if k == len(data) or keys[k] != keys[start]:
        index.append([int(cx[start]), int(cz[start]), start, k - start, float(ccy[start])])
        start = k
data.astype(np.float32).tofile(os.path.join(D, "grass.bin"))
json.dump({"chunk": CH, "stride": 16, "chunks": index}, open(os.path.join(D, "grass.json"), "w"))
# keep every path's walking line clear: fir boughs, bushes and big ferns stay off it
def path_dist(x, z):
    best = 1e9
    for P in W["paths"]:
        for (ax, az), (bx, bz) in zip(P[:-1], P[1:]):
            dx, dz = bx - ax, bz - az
            t = max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)))
            best = min(best, math.hypot(x - ax - dx * t, z - az - dz * t))
    return best
TREE_CLEAR = {"fir": (1.0, 3.6), "bush": (0.9, 1.6), "redwood": (1.0, 1.2), "broad": (1.0, 0.8)}
PLANT_CLEAR = {"fern": (0.55, 0.5), "nettle": (0.6, 0.3), "shrub": (0.8, 0.6), "dandelion": (0.6, 0.0), "celandine": (0.6, 0.0)}
removed = []
for v in list(out["trees"]):
    a, b = TREE_CLEAR.get(v.split("_")[0], (1.0, 1.0))
    keep = [r for r in out["trees"][v] if path_dist(r[0], r[2]) >= a + b * r[4]]
    removed += [r for r in out["trees"][v] if path_dist(r[0], r[2]) < a + b * r[4]]
    out["trees"][v] = keep
for v in list(out["plants"]):
    a, b = PLANT_CLEAR.get(v, (0.6, 0.3))
    out["plants"][v] = [r for r in out["plants"][v] if path_dist(r[0], r[2]) >= a + b * r[4]]
if "root_cluster_01" in out["props"]:
    out["props"]["root_cluster_01"] = [r for r in out["props"]["root_cluster_01"]
                                       if all(math.hypot(r[0] - t[0], r[2] - t[2]) > 0.6 for t in removed)]
print("cleared from paths:", len(removed), "trees")
json.dump(out, open(os.path.join(D, "placements.json"), "w"))
summary = {c: {k: len(v) for k, v in out[c].items()} for c in ("trees", "rocks", "plants", "props")}
print(json.dumps(summary))
print("mushroom spots", len(mush), "grass clumps", n, "chunks", len(index))
