"""Pack Poly Haven texture sets into two RGBA maps per terrain layer.

<name>_ah.png : RGB albedo, A height (displacement)
<name>_nr.png : RG normal (OpenGL, xy), B roughness, A ambient occlusion
"""
import os, sys
from PIL import Image

SRC = sys.argv[1]   # source/dl/tex
DST = sys.argv[2]   # game/assets/terrain
SIZE = int(sys.argv[3]) if len(sys.argv) > 3 else 2048
LAYERS = ["leafy_grass", "forest_leaves_04", "rocky_trail", "ganges_river_pebbles", "rock_face_03", "mossy_rock"]
os.makedirs(DST, exist_ok=True)


def load(path, mode, fallback=None):
    if os.path.exists(path):
        return Image.open(path).convert(mode).resize((SIZE, SIZE), Image.LANCZOS)
    return Image.new(mode, (SIZE, SIZE), fallback)


for name in LAYERS:
    d = os.path.join(SRC, name)
    alb = load(os.path.join(d, "Diffuse.jpg"), "RGB")
    disp = load(os.path.join(d, "Displacement.jpg"), "L", 128)
    nor = load(os.path.join(d, "nor_gl.jpg"), "RGB")
    if os.path.exists(os.path.join(d, "Rough.jpg")):
        rough = load(os.path.join(d, "Rough.jpg"), "L")
    else:
        rough = load(os.path.join(d, "arm.jpg"), "RGB").split()[1]
    if os.path.exists(os.path.join(d, "AO.jpg")):
        ao = load(os.path.join(d, "AO.jpg"), "L")
    else:
        ao = load(os.path.join(d, "arm.jpg"), "RGB").split()[0]
    r, g, b = alb.split()
    Image.merge("RGBA", (r, g, b, disp)).save(os.path.join(DST, f"{name}_ah.png"), optimize=False)
    nr, ng, _ = nor.split()
    Image.merge("RGBA", (nr, ng, rough, ao)).save(os.path.join(DST, f"{name}_nr.png"), optimize=False)
    print("packed", name)
