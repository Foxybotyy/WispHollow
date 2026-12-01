"""Fix round A: house ground, mountains, dense grass buffers, greener meadows, interior fog,
wood colour, forest haze, crystal beam, waterfall, river body colour, rain, path tint."""
import os

ROOT = r"C:\Users\badfo\Documents\WispHollow"


def patch(rel, pairs):
    p = os.path.join(ROOT, rel)
    s = open(p, encoding="utf-8").read()
    for a, b in pairs:
        assert a in s, (rel, a[:80])
        s = s.replace(a, b)
    open(p, "w", encoding="utf-8", newline="\n").write(s)


patch("source/tools/world_gen.py", [
    ("rim = smooth(0.60, 1.12, r_basin) ** 1.3\nfar = smooth(1.12, 1.95, r_basin) ** 1.6\n",
     "rim = smooth(0.60, 1.12, r_basin) ** 1.3\nfar = smooth(1.02, 2.6, r_basin) ** 1.3\n"),
    ("h = floor_h + rim * (26 + 64 * mount) + far * (95 + 170 * mount)",
     "h = floor_h + rim * (26 + 64 * mount) + far * (110 + 165 * mount)"),
    ("h = h.astype(np.float32)\n\n",
     "hx = np.abs(X - HOUSE[\"x\"]); hz = np.abs(Z - HOUSE[\"z\"])\n"
     "h = np.where((hx < HOUSE[\"w\"] / 2 + 0.6) & (hz < HOUSE[\"d\"] / 2 + 0.6), np.minimum(h, HOUSE[\"y\"] - 0.12), h)\n"
     "h = h.astype(np.float32)\n\n"),
])

patch("source/tools/place_gen.py", [
    ("dens = (R * 1.9 + G * 0.35)", "dens = (R * 4.6 + G * 0.6)"),
    ("data = np.stack([rows[:, 0], ys - 0.03, rows[:, 1], rot, sc, var, shade], 1)\n"
     "cx = np.floor((data[:, 0] + HALF) / CH).astype(int); cz = np.floor((data[:, 2] + HALF) / CH).astype(int)\n"
     "order = np.lexsort((cx, cz))\n"
     "data = data[order]; cx = cx[order]; cz = cz[order]\n",
     "cx = np.floor((rows[:, 0] + HALF) / CH).astype(int); cz = np.floor((rows[:, 1] + HALF) / CH).astype(int)\n"
     "order = np.lexsort((cx, cz))\n"
     "rows = rows[order]; ys = ys[order]; rot = rot[order]; sc = sc[order]; var = var[order]; shade = shade[order]; cx = cx[order]; cz = cz[order]\n"
     "regions = [(0.20, 0.745, 0.49, 0.89), (0.59, 0.745, 0.82, 0.86), (0.02, 0.87, 0.20, 1.0), (0.24, 0.885, 0.49, 1.0), (0.575, 0.865, 0.80, 1.0)]\n"
     "aspect = np.array([(r[2] - r[0]) / (r[3] - r[1]) for r in regions], np.float32)\n"
     "hgt = 0.62 * sc * rng.uniform(0.85, 1.25, n).astype(np.float32)\n"
     "wid = hgt * aspect[var.astype(int)] * 0.62\n"
     "ccx = (cx + 0.5) * CH - HALF; ccz = (cz + 0.5) * CH - HALF\n"
     "ccy = ndimage.map_coordinates(h, [ccz + HALF, ccx + HALF], order=1).astype(np.float32)\n"
     "c, s_ = np.cos(rot), np.sin(rot)\n"
     "buf = np.zeros((n, 16), np.float32)\n"
     "# basis = rotY(rot) * scale(wid, hgt, wid), stored as the rows of a 3x4 matrix\n"
     "buf[:, 0] = c * wid; buf[:, 1] = 0; buf[:, 2] = s_ * wid; buf[:, 3] = rows[:, 0] - ccx\n"
     "buf[:, 4] = 0; buf[:, 5] = hgt; buf[:, 6] = 0; buf[:, 7] = (ys - 0.03) - ccy\n"
     "buf[:, 8] = -s_ * wid; buf[:, 9] = 0; buf[:, 10] = c * wid; buf[:, 11] = rows[:, 1] - ccz\n"
     "buf[:, 12] = rng.random(n); buf[:, 13] = var; buf[:, 14] = shade; buf[:, 15] = 0\n"
     "data = buf\n"),
    ("        index.append([int(cx[start]), int(cz[start]), start, k - start])",
     "        index.append([int(cx[start]), int(cz[start]), start, k - start, float(ccy[start])])"),
    ('json.dump({"chunk": CH, "stride": 7, "chunks": index}, open(os.path.join(D, "grass.json"), "w"))',
     'json.dump({"chunk": CH, "stride": 16, "chunks": index}, open(os.path.join(D, "grass.json"), "w"))'),
])

patch("game/scripts/vegetation.gd", [
    ("\tvar mesh := _grass_mesh()\n\tfor c in meta[\"chunks\"]:\n\t\tvar start: int = c[2]\n\t\tvar count: int = c[3]\n"
     "\t\tvar center := Vector3((c[0] + 0.5) * ch - 512.0, 0, (c[1] + 0.5) * ch - 512.0)\n"
     "\t\tcenter.y = world.terrain.height(center.x, center.z)\n"
     "\t\tvar mm := MultiMesh.new()\n\t\tmm.transform_format = MultiMesh.TRANSFORM_3D\n\t\tmm.use_custom_data = true\n"
     "\t\tmm.mesh = mesh\n\t\tmm.instance_count = count\n\t\tfor i in count:\n\t\t\tvar o := (start + i) * stride\n"
     "\t\t\tvar var_ := int(data[o + 5])\n\t\t\tvar hgt := 0.62 * data[o + 4]\n"
     "\t\t\tvar wid := hgt * float(aspects[var_]) * 0.62\n"
     "\t\t\tvar b := Basis(Vector3.UP, data[o + 3]).scaled(Vector3(wid, hgt, wid))\n"
     "\t\t\tmm.set_instance_transform(i, Transform3D(b, Vector3(data[o], data[o + 1], data[o + 2]) - center))\n"
     "\t\t\tmm.set_instance_custom_data(i, Color(randf(), var_, data[o + 6], 0))\n",
     "\tvar mesh := _grass_mesh()\n\tfor c in meta[\"chunks\"]:\n\t\tvar start: int = c[2]\n\t\tvar count: int = c[3]\n"
     "\t\tvar center := Vector3((c[0] + 0.5) * ch - 512.0, float(c[4]), (c[1] + 0.5) * ch - 512.0)\n"
     "\t\tvar mm := MultiMesh.new()\n\t\tmm.transform_format = MultiMesh.TRANSFORM_3D\n\t\tmm.use_custom_data = true\n"
     "\t\tmm.mesh = mesh\n\t\tmm.instance_count = count\n"
     "\t\tmm.buffer = data.slice(start * stride, (start + count) * stride)\n"),
    ("\t\tmmi.visibility_range_end = 80.0\n", "\t\tmmi.visibility_range_end = 88.0\n"),
    ('"redwood": {"bark": "redwood", "leaf": "fir", "height": 40.0, "trunk": 1.05, "tint": Color(0.80, 0.94, 0.62), "tint_b": Color(0.70, 0.86, 0.55)},',
     '"redwood": {"bark": "redwood", "leaf": "fir", "height": 40.0, "trunk": 1.05, "tint": Color(0.74, 0.93, 0.5), "tint_b": Color(0.66, 0.84, 0.46)},'),
    ('"fir": {"bark": "fir", "leaf": "fir", "height": 16.0, "trunk": 0.38, "tint": Color(0.74, 0.9, 0.66), "tint_b": Color(0.66, 0.82, 0.6)},',
     '"fir": {"bark": "fir", "leaf": "fir", "height": 16.0, "trunk": 0.38, "tint": Color(0.7, 0.88, 0.52), "tint_b": Color(0.62, 0.8, 0.5)},'),
])

patch("game/scripts/world.gd", [
    ('m.set_shader_parameter("grass_tint", Color(0.92, 1.0, 0.86))', 'm.set_shader_parameter("grass_tint", Color(0.66, 0.84, 0.5))'),
])

patch("game/shaders/grass.gdshader", [
    ("uniform vec3 tint : source_color = vec3(0.92, 1.0, 0.82);\nuniform vec3 dry_tint : source_color = vec3(1.08, 0.98, 0.72);",
     "uniform vec3 tint : source_color = vec3(0.78, 0.95, 0.62);\nuniform vec3 dry_tint : source_color = vec3(1.05, 0.98, 0.78);"),
    ("uniform float fade_start = 52.0;\nuniform float fade_end = 74.0;", "uniform float fade_start = 60.0;\nuniform float fade_end = 82.0;"),
])

patch("game/scripts/props.gd", [
    ("\twheel = _find(mill, \"WaterWheel\")",
     "\tvar fv := FogVolume.new()\n\tfv.size = Vector3(10.2, 9.0, 7.8)\n\tfv.position = Vector3(0, 4.3, 0)\n"
     "\tvar fm := FogMaterial.new()\n\tfm.density = -1.0\n\tfv.material = fm\n\thouse.add_child(fv)\n"
     "\twheel = _find(mill, \"WaterWheel\")"),
    ("\t\t\t\t\"mill_roof_tiles\":\n\t\t\t\t\tmat.albedo_color = Color(0.9, 0.84, 0.8)",
     "\t\t\t\t\"mill_roof_tiles\":\n\t\t\t\t\tmat.albedo_color = Color(0.9, 0.84, 0.8)\n"
     "\t\t\t\t\"mill_dark_wood\":\n\t\t\t\t\tmat.albedo_color = Color(0.5, 0.4, 0.33)\n\t\t\t\t\tmat.roughness = 0.75"),
])

patch("game/scripts/environment.gd", [
    ("\tenv.volumetric_fog_gi_inject = 0.7\n\tenv.volumetric_fog_ambient_inject = 0.12",
     "\tenv.volumetric_fog_gi_inject = 0.35\n\tenv.volumetric_fog_ambient_inject = 0.05"),
    ("\tenv.volumetric_fog_ambient_inject = lerpf(0.35, 0.1, day)", "\tenv.volumetric_fog_ambient_inject = lerpf(0.25, 0.03, day)"),
])

patch("game/shaders/foliage.gdshader", [("\tSPECULAR = 0.3;", "\tSPECULAR = 0.18;")])

patch("game/scripts/life.gd", [
    ('\tbeam_mat.set_shader_parameter("strength", 0.12 + home * 0.04 + aw * 0.25 + crystal_pulse * 0.3)',
     '\tbeam_mat.set_shader_parameter("strength", 0.03 + home * 0.012 + aw * 0.06 + crystal_pulse * 0.08)'),
    ("\train.amount = 9000", "\train.amount = 16000"),
    ('\tmat.albedo_color = Color(0.75, 0.8, 0.85, 0.32)', '\tmat.albedo_color = Color(0.7, 0.75, 0.8, 0.18)'),
    ("\tq.size = Vector2(0.012, 0.55)", "\tq.size = Vector2(0.008, 0.42)"),
])

patch("game/shaders/waterfall.gdshader", [
    ("\tALPHA = clamp((0.55 + white * 0.45) * edge, 0.0, 1.0);\n\tEMISSION = vec3(0.03, 0.04, 0.045) * white;",
     "\tALPHA = clamp((0.32 + white * 0.55) * edge, 0.0, 1.0);\n\tEMISSION = vec3(0.0);"),
    ("\tALBEDO = mix(water_color * 0.7, vec3(0.95, 0.97, 0.98), white);", "\tALBEDO = mix(water_color * 0.55, vec3(0.86, 0.9, 0.92), white);"),
])

patch("game/shaders/water.gdshader", [
    ("\tvec3 water_body = behind * trans;",
     "\tvec3 water_body = behind * trans * mix(vec3(1.0), vec3(0.7, 0.85, 0.82), clamp(depth_v * 1.5, 0.0, 0.6));"),
])

patch("game/shaders/terrain.gdshader", [
    ("uniform vec3 path_tint : source_color = vec3(0.78, 0.74, 0.68);", "uniform vec3 path_tint : source_color = vec3(0.7, 0.66, 0.6);"),
])
print("round A patched")
