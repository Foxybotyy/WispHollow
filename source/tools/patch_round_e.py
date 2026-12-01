"""Fix round E: reflection probes reflect onto water only (no more white 'frost' on grass, walls and
pebbles), clear walking lines on paths, ember glow at the stove door instead of a floating fireball,
denser wisp trail in flight."""
import os

ROOT = r"C:\Users\badfo\Documents\WispHollow"


def patch(rel, pairs):
    p = os.path.join(ROOT, rel)
    s = open(p, encoding="utf-8").read()
    for a, b in pairs:
        assert a in s, (rel, a[:100])
        s = s.replace(a, b, 1)
    open(p, "w", encoding="utf-8", newline="\n").write(s)


# ---------------------------------------------------------------- water: own render layer; probes only light it
WATER_LAYER = 2
patch("game/scripts/water.gd", [
    ("\tmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED\n\tadd_child(mi)\n\treturn mi\n",
     "\tmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED\n"
     "\tif name_ != \"Waterfall\":\n"
     "\t\tmi.layers = WATER_LAYER\n"
     "\tadd_child(mi)\n\treturn mi\n"),
    ("var refresh_enabled := false",
     "var refresh_enabled := false\n"
     "## Water surfaces live on their own render layer: the reflection probes capture everything else and\n"
     "## reflect only onto the water. (Rough stone, grass and pebbles inside a probe box used to pick up\n"
     "## the probe's captured sun glint and turn frosty white.)\n"
     "const WATER_LAYER := 2"),
    ("\tprobe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED\n",
     "\tprobe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED\n\t_water_only(probe)\n"),
    ("\tprobe2.ambient_mode = ReflectionProbe.AMBIENT_DISABLED\n",
     "\tprobe2.ambient_mode = ReflectionProbe.AMBIENT_DISABLED\n\t_water_only(probe2)\n"),
    ("\t\t\trp.ambient_mode = ReflectionProbe.AMBIENT_DISABLED\n",
     "\t\t\trp.ambient_mode = ReflectionProbe.AMBIENT_DISABLED\n\t\t\t_water_only(rp)\n"),
    ("## Re-render the reflection probes one at a time",
     "func _water_only(p: ReflectionProbe) -> void:\n"
     "\tp.cull_mask = 0xFFFFF & ~WATER_LAYER\n"
     "\tp.reflection_mask = WATER_LAYER\n"
     "\n"
     "\n"
     "## Re-render the reflection probes one at a time"),
])

# ---------------------------------------------------------------- stove: glowing door seams, no particle fireball
patch("game/scripts/props.gd", [
    ("var stove_light: OmniLight3D\n", "var stove_light: OmniLight3D\nvar stove_glow: StandardMaterial3D\n"),
    ("\tstove_fire.name = \"StoveFire\"\n",
     "\tstove_fire.name = \"StoveFire\"\n"
     "\tstove_fire.visible = false        # a closed cast-iron stove: the fire shows as light round its door\n"),
    ("\tsparks.name = \"StoveSparks\"\n",
     "\tsparks.name = \"StoveSparks\"\n\tsparks.visible = false\n\t_stove_door_glow()\n"),
    ("\t\tstove_light.light_energy = (2.4 * fl) if stove_lit else 0.0\n",
     "\t\tstove_light.light_energy = (2.4 * fl) if stove_lit else 0.0\n"
     "\tif stove_glow:\n"
     "\t\tstove_glow.albedo_color = Color(1.0, 0.42, 0.12) * (2.6 * fl * fl) if stove_lit else Color(0, 0, 0)\n"),
])
with open(os.path.join(ROOT, "game/scripts/props.gd"), "a", encoding="utf-8", newline="\n") as f:
    f.write('''

## Firelight leaking round the stove's little double door (its seams and frame), additive and flickering.
func _stove_door_glow() -> void:
	var w := 48
	var h := 54
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := (x + 0.5) / w
			var v := (y + 0.5) / h
			var edge := minf(minf(u, 1.0 - u) * w, minf(v, 1.0 - v) * h)      # px from the frame
			var seam := absf(u - 0.5) * w                                        # px from the centre gap
			var g := exp(-edge / 1.6) * 0.9 + exp(-seam / 1.1) * 0.75
			g += exp(-pow((1.0 - v) * h / 4.0, 2.0)) * 0.5                        # brighter under the door
			g = clampf(g, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.85 + 0.15 * g, 0.7, g))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.albedo_color = Color(0, 0, 0)
	mat.disable_receive_shadows = true
	stove_glow = mat
	var q := QuadMesh.new()
	q.size = Vector2(0.28, 0.31)
	var mi := MeshInstance3D.new()
	mi.name = "StoveDoorGlow"
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(-3.075, 0.71, -0.2)
	mi.rotation.y = PI * 0.5
	house.add_child(mi)
''')

# ---------------------------------------------------------------- wisps: dense trail when they fly home
patch("game/scripts/life.gd", [
    ("\t\ttrail.amount = 60\n", "\t\ttrail.amount = 360\n\t\ttrail.amount_ratio = 0.17          # ~60 while drifting, all 360 in flight\n"),
    ('"light": light, "hit": it})', '"light": light, "hit": it, "trail": trail})'),
    ("\tw[\"from\"] = (w[\"node\"] as Node3D).global_position\n",
     "\tw[\"from\"] = (w[\"node\"] as Node3D).global_position\n"
     "\t(w[\"trail\"] as GPUParticles3D).amount_ratio = 1.0\n"),
])

# ---------------------------------------------------------------- place_gen: keep path walking lines clear
patch("source/tools/place_gen.py", [
    ("json.dump(out, open(os.path.join(D, \"placements.json\"), \"w\"))\n",
     "# keep every path's walking line clear: fir boughs, bushes and big ferns stay off it\n"
     "def path_dist(x, z):\n"
     "    best = 1e9\n"
     "    for P in W[\"paths\"]:\n"
     "        for (ax, az), (bx, bz) in zip(P[:-1], P[1:]):\n"
     "            dx, dz = bx - ax, bz - az\n"
     "            t = max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)))\n"
     "            best = min(best, math.hypot(x - ax - dx * t, z - az - dz * t))\n"
     "    return best\n"
     "TREE_CLEAR = {\"fir\": (1.0, 3.6), \"bush\": (0.9, 1.6), \"redwood\": (1.0, 1.2), \"broad\": (1.0, 0.8)}\n"
     "PLANT_CLEAR = {\"fern\": (0.55, 0.5), \"nettle\": (0.6, 0.3), \"shrub\": (0.8, 0.6), \"dandelion\": (0.6, 0.0), \"celandine\": (0.6, 0.0)}\n"
     "removed = []\n"
     "for v in list(out[\"trees\"]):\n"
     "    a, b = TREE_CLEAR.get(v.split(\"_\")[0], (1.0, 1.0))\n"
     "    keep = [r for r in out[\"trees\"][v] if path_dist(r[0], r[2]) >= a + b * r[4]]\n"
     "    removed += [r for r in out[\"trees\"][v] if path_dist(r[0], r[2]) < a + b * r[4]]\n"
     "    out[\"trees\"][v] = keep\n"
     "for v in list(out[\"plants\"]):\n"
     "    a, b = PLANT_CLEAR.get(v, (0.6, 0.3))\n"
     "    out[\"plants\"][v] = [r for r in out[\"plants\"][v] if path_dist(r[0], r[2]) >= a + b * r[4]]\n"
     "if \"root_cluster_01\" in out[\"props\"]:\n"
     "    out[\"props\"][\"root_cluster_01\"] = [r for r in out[\"props\"][\"root_cluster_01\"]\n"
     "                                       if all(math.hypot(r[0] - t[0], r[2] - t[2]) > 0.6 for t in removed)]\n"
     "print(\"cleared from paths:\", len(removed), \"trees\")\n"
     "json.dump(out, open(os.path.join(D, \"placements.json\"), \"w\"))\n"),
])
print("round E patched")
