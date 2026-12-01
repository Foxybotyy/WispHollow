"""Adjust Godot .import parameters for 3D textures and foliage scenes.

Textures used by code-built materials are not auto-detected as 3D, so force VRAM compression
and mipmaps; flag real normal maps; keep the splat map lossless; disable auto-LOD on cards.
"""
import os, re, sys

GAME = sys.argv[1]
changed = 0


def set_params(path, params):
    global changed
    s = open(path, encoding="utf-8").read()
    if "[params]" not in s:
        return
    head, body = s.split("[params]", 1)
    lines = body.strip("\n").split("\n")
    keys = {l.split("=", 1)[0]: i for i, l in enumerate(lines) if "=" in l}
    for k, v in params.items():
        if k in keys:
            lines[keys[k]] = f"{k}={v}"
        else:
            lines.append(f"{k}={v}")
    new = head + "[params]\n\n" + "\n".join(lines) + "\n"
    if new != s:
        open(path, "w", encoding="utf-8", newline="\n").write(new)
        changed += 1


NO_LOD = ("assets/trees/", "fern_02", "shrub_02", "shrub_03", "celandine_01", "dandelion_01", "nettle_plant", "dry_branches")
for root, _, files in os.walk(GAME):
    if ".godot" in root:
        continue
    for f in files:
        if not f.endswith(".import"):
            continue
        p = os.path.join(root, f)
        rel = os.path.relpath(p, GAME).replace("\\", "/")
        src = rel[:-7]
        ext = os.path.splitext(src)[1].lower()
        if ext in (".png", ".jpg", ".jpeg"):
            if src == "data/control.png":
                set_params(p, {"compress/mode": 0, "mipmaps/generate": "false"})
                continue
            if src.startswith("assets/fonts") or not src.startswith("assets/"):
                continue
            is_normal = "normal" in os.path.basename(src) and not src.endswith("_nr.png")
            set_params(p, {
                "compress/mode": 2,
                "compress/high_quality": "true",
                "compress/normal_map": 1 if is_normal else 2,
                "mipmaps/generate": "true",
                "detect_3d/compress_to": 0,
            })
        elif ext in (".glb", ".gltf"):
            if any(k in src for k in NO_LOD):
                set_params(p, {"meshes/generate_lods": "false"})
print("updated", changed, "import files")
