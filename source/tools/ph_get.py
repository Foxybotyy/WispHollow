# Download Poly Haven CC0 assets: models as glTF (+ textures), textures as JPG maps.
import json, os, sys, urllib.request, concurrent.futures as cf
OUT = sys.argv[1]
UA = {"User-Agent": "WispHollow/1.0 (personal project)"}
def get(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=300) as r: return r.read()
def save(url, path):
    if os.path.exists(path) and os.path.getsize(path) > 0: return 0
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = get(url); tmp = path + ".part"; open(tmp, "wb").write(data); os.replace(tmp, path); return len(data)
jobs, skipped = [], []
def model(aid, res):
    f = json.loads(get(f"https://api.polyhaven.com/files/{aid}"))
    if "gltf" not in f: skipped.append(f"{aid} (no gltf: {list(f)})"); return
    if res not in f["gltf"]: res = sorted(f["gltf"])[0]
    g = f["gltf"][res]["gltf"]
    base = os.path.join(OUT, "models", aid)
    jobs.append((g["url"], os.path.join(base, os.path.basename(g["url"]))))
    for rel, inc in g.get("include", {}).items():
        jobs.append((inc["url"], os.path.join(base, rel)))
def texture(aid, res, maps=("Diffuse", "nor_gl", "Rough", "AO", "arm", "Displacement")):
    f = json.loads(get(f"https://api.polyhaven.com/files/{aid}"))
    base = os.path.join(OUT, "tex", aid)
    for m in maps:
        if m in f and res in f[m]:
            e = f[m][res].get("jpg") or f[m][res].get("png")
            if e: jobs.append((e["url"], os.path.join(base, f"{m}.jpg")))
cfg = json.load(open(sys.argv[2]))
for aid, res in cfg.get("models", {}).items(): model(aid, res)
for aid, res in cfg.get("textures", {}).items(): texture(aid, res)
tot, fails = 0, []
def run(j):
    try: return save(*j)
    except Exception as e: fails.append(f"{j[1]}: {e}"); return 0
with cf.ThreadPoolExecutor(8) as ex:
    for n in ex.map(run, jobs): tot += n
print(f"{len(jobs)} files, {tot/1e6:.1f} MB downloaded")
print("skipped:", skipped)
print("failed:", fails[:20])
