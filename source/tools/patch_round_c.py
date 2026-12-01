"""Fix round C: indoor fog + loft lighting, cosy night windows, bookshelf books, window-box geraniums,
foliage/grass sheen, grass atlas bleed, murkier pond + softer caustics, clear plunge pool joined to the river,
mossy falls gorge, softer clouds, debanding, probe refresh after time jumps, tamer river boulders."""
import os

ROOT = r"C:\Users\badfo\Documents\WispHollow"


def patch(rel, pairs):
    p = os.path.join(ROOT, rel)
    s = open(p, encoding="utf-8").read()
    for a, b in pairs:
        assert a in s, (rel, a[:100])
        s = s.replace(a, b, 1)
    open(p, "w", encoding="utf-8", newline="\n").write(s)


# ---------------------------------------------------------------- environment: no distance fog indoors
patch("game/scripts/environment.gd", [
    ("\tenv.fog_density = lerpf(0.0003, 0.0026, mist) + overcast * 0.0007\n"
     "\tvar indoor := 0.0\n"
     "\tif Game.world and Game.world.has_node(\"Props\"):\n"
     "\t\tindoor = Game.world.get_node(\"Props\").indoor_amount\n",
     "\tvar indoor := 0.0\n"
     "\tif Game.world and Game.world.has_node(\"Props\"):\n"
     "\t\tindoor = Game.world.get_node(\"Props\").indoor_amount\n"
     "\tenv.fog_density = (lerpf(0.0003, 0.0026, mist) + overcast * 0.0007) * (1.0 - indoor)\n"
     "\tenv.fog_height_density = 0.006 * (1.0 - indoor)\n"),
])

# ---------------------------------------------------------------- props: lamps, fills, glowing windows, books, flowers
patch("game/scripts/props.gd", [
    ("var indoor_amount := 0.0", "var indoor_amount := 0.0\nvar glass_mat: StandardMaterial3D\nvar fills: Array = []"),
    ("\t\t\t\t\tmat.cull_mode = BaseMaterial3D.CULL_DISABLED\n",
     "\t\t\t\t\tmat.cull_mode = BaseMaterial3D.CULL_DISABLED\n"
     "\t\t\t\t\tmat.emission_enabled = true\n"
     "\t\t\t\t\tmat.emission = Color(1.0, 0.62, 0.3)\n"
     "\t\t\t\t\tmat.emission_energy_multiplier = 0.0\n"
     "\t\t\t\t\tglass_mat = mat\n"),
    ('"Light_Lamp_Loft": [Color(1.0, 0.7, 0.4), 0.0, 7.0]', '"Light_Lamp_Loft": [Color(1.0, 0.7, 0.4), 1.2, 7.0]'),
    ("\tporch_light = lamps.get(\"Light_Porch\")\n",
     "\tporch_light = lamps.get(\"Light_Porch\")\n"
     "\t# soft daylight bounce inside: SDFGI alone leaves the small rooms (the loft above all) nearly black\n"
     "\tfor f in [[Vector3(0, 3.05 + 1.5, 0.2), 6.2, 1.0], [Vector3(0, 1.7, 0.0), 4.8, 0.55]]:\n"
     "\t\tvar fl := OmniLight3D.new()\n"
     "\t\tfl.light_color = Color(1.0, 0.9, 0.78)\n"
     "\t\tfl.omni_range = f[1]\n"
     "\t\tfl.omni_attenuation = 0.8\n"
     "\t\tfl.shadow_enabled = false\n"
     "\t\tfl.light_specular = 0.0\n"
     "\t\tfl.light_volumetric_fog_energy = 0.0\n"
     "\t\tfl.position = f[0]\n"
     "\t\tfl.set_meta(\"k\", f[2])\n"
     "\t\thouse.add_child(fl)\n"
     "\t\tfills.append(fl)\n"),
    ("\twheel = _find(mill, \"WaterWheel\")\n", "\twheel = _find(mill, \"WaterWheel\")\n\t_flower_boxes()\n"),
    ("\t_prop(\"wooden_bookshelf_worn\", house, Vector3(4.2, 0.0, -2.3), -90.0)",
     "\t_fill_bookshelf(_prop(\"wooden_bookshelf_worn\", house, Vector3(4.2, 0.0, -2.3), -90.0), 11)"),
    ("\t_prop(\"wooden_bookshelf_worn\", house, Vector3(-3.9, L, -1.2), 90.0, 0.85)",
     "\t_fill_bookshelf(_prop(\"wooden_bookshelf_worn\", house, Vector3(-3.9, L, -1.2), 90.0, 0.85), 23)"),
    ("\tindoor_amount = move_toward(indoor_amount, 1.0 if inside else 0.0, delta * 1.5)",
     "\tindoor_amount = move_toward(indoor_amount, 1.0 if inside else 0.0, delta * 1.5)\n"
     "\tvar dayf: float = world.envc.day if world.envc else 1.0\n"
     "\tvar ovc: float = world.envc.overcast if world.envc else 0.0\n"
     "\tfor fl in fills:\n"
     "\t\t(fl as OmniLight3D).light_energy = (0.05 + 0.5 * dayf * (1.0 - ovc * 0.35)) * float(fl.get_meta(\"k\"))\n"
     "\t# lamp-lit windows glow warm from outside after dusk\n"
     "\tif glass_mat:\n"
     "\t\tvar lit := 0.6 if stove_lit else 0.0\n"
     "\t\tfor k in [\"Light_Lamp_Table\", \"Light_Lamp_Loft\"]:\n"
     "\t\t\tif lamps.has(k) and (lamps[k] as OmniLight3D).light_energy > 0.1:\n"
     "\t\t\t\tlit += 0.4\n"
     "\t\tglass_mat.emission_energy_multiplier = minf(lit, 1.0) * (1.0 - dayf) * 2.4 * (1.0 - indoor_amount * 0.85)"),
])

with open(os.path.join(ROOT, "game/scripts/props.gd"), "a", encoding="utf-8", newline="\n") as f:
    f.write('''

# ---------------------------------------------------------------- cosy details
## Rows of books on a bookshelf (shelf board heights measured from the model, front is +z).
func _fill_bookshelf(shelf: Node3D, seed_: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var palette := [Color(0.42, 0.09, 0.07), Color(0.13, 0.24, 0.16), Color(0.12, 0.15, 0.3), Color(0.45, 0.3, 0.14),
		Color(0.62, 0.48, 0.25), Color(0.78, 0.72, 0.6), Color(0.3, 0.12, 0.2), Color(0.2, 0.17, 0.13), Color(0.55, 0.2, 0.1)]
	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []
	for s in [[0.065, 0.29], [0.385, 0.25], [0.655, 0.27], [0.955, 0.28], [1.265, 0.36], [1.655, 0.36]]:
		if r.randf() < 0.15:
			continue
		var x := -0.6 + r.randf_range(0.0, 0.08)
		var run := 0
		while x < 0.58:
			if run > 3 and r.randf() < 0.1:
				x += r.randf_range(0.08, 0.2)
				run = 0
				continue
			var w := r.randf_range(0.022, 0.058)
			var h := minf(r.randf_range(0.15, 0.27), float(s[1]) - 0.025)
			var d := r.randf_range(0.13, 0.2)
			if x + w > 0.6:
				break
			var c: Color = palette[r.randi() % palette.size()] * r.randf_range(0.8, 1.15)
			c.a = 1.0
			xfs.append(Transform3D(Basis().scaled(Vector3(w, h, d)), Vector3(x + w * 0.5, float(s[0]) + h * 0.5, 0.235 - d * 0.5)))
			cols.append(c)
			x += w + 0.003
			run += 1
	var box := BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.78
	box.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	shelf.add_child(mmi)


## Geraniums in the window boxes: small leafy clumps from the shrub model and clusters of blooms.
func _flower_boxes() -> void:
	var veg: Node = world.get_node_or_null("Vegetation")
	var leaves: Array = []
	if veg and veg.has_method("_glb_meshes"):
		leaves = (veg._glb_meshes("res://assets/nature/shrub_03.glb", "plant:shrub_03") as Dictionary).values()
	var leaf_mat: Material = null
	if not leaves.is_empty() and (leaves[0] as Mesh).get_surface_count() > 0:
		var lm0: Material = (leaves[0] as Mesh).surface_get_material(0)
		if lm0 is ShaderMaterial:
			leaf_mat = lm0.duplicate()
			leaf_mat.set_shader_parameter("bend", 0.04)
			leaf_mat.set_shader_parameter("flutter", 0.25)
	var petal := SphereMesh.new()
	petal.radius = 0.022
	petal.height = 0.034
	petal.radial_segments = 8
	petal.rings = 4
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var bloom_cols := [Color(0.86, 0.07, 0.1), Color(0.95, 0.32, 0.48), Color(0.97, 0.94, 0.9)]
	for i in 2:
		var mk: Node3D = _find(mill, "FlowerBox_%d" % i)
		if mk == null:
			continue
		for k in 4:
			if leaves.is_empty():
				break
			var lm := MeshInstance3D.new()
			lm.mesh = leaves[(i * 4 + k) % leaves.size()]
			if leaf_mat:
				lm.material_override = leaf_mat
			var s := r.randf_range(0.16, 0.22)
			lm.scale = Vector3(s, s * 0.8, s)
			lm.position = Vector3(-0.48 + k * 0.32 + r.randf_range(-0.05, 0.05), -0.02, r.randf_range(-0.04, 0.04))
			lm.rotation.y = r.randf() * TAU
			lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mk.add_child(lm)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = bloom_cols[i % 2]
		mat.roughness = 0.65
		var matw := StandardMaterial3D.new()
		matw.albedo_color = bloom_cols[2]
		matw.roughness = 0.65
		for b in 9:
			var c := Vector3(r.randf_range(-0.55, 0.55), r.randf_range(0.14, 0.26), r.randf_range(-0.08, 0.08))
			var m: StandardMaterial3D = matw if r.randf() < 0.2 else mat
			for p in 6:
				var pm := MeshInstance3D.new()
				pm.mesh = petal
				pm.material_override = m
				pm.position = c + Vector3(r.randf_range(-0.035, 0.035), r.randf_range(-0.02, 0.025), r.randf_range(-0.035, 0.035))
				pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mk.add_child(pm)
''')

# ---------------------------------------------------------------- foliage / grass: less sky sheen ("frosty" leaves)
patch("game/shaders/foliage.gdshader", [
    ("uniform float roughness_v = 0.62;", "uniform float roughness_v = 0.72;"),
    ("\tSPECULAR = 0.18;", "\tSPECULAR = 0.08;"),
])
patch("game/shaders/grass.gdshader", [("\tSPECULAR = 0.25;", "\tSPECULAR = 0.12;")])
# grass atlas: keep neighbouring cells' dark leaf scraps out of the clump regions
patch("game/scripts/vegetation.gd", [
    ("var regions := [Vector4(0.20, 0.745, 0.49, 0.89), Vector4(0.59, 0.745, 0.82, 0.86), Vector4(0.02, 0.87, 0.20, 1.0),\n"
     "\t\tVector4(0.24, 0.885, 0.49, 1.0), Vector4(0.575, 0.865, 0.80, 1.0)]",
     "var regions := [Vector4(0.20, 0.756, 0.49, 0.885), Vector4(0.59, 0.752, 0.82, 0.86), Vector4(0.02, 0.87, 0.20, 1.0),\n"
     "\t\tVector4(0.24, 0.893, 0.49, 1.0), Vector4(0.575, 0.869, 0.80, 1.0)]"),
])

# ---------------------------------------------------------------- water
patch("game/scripts/water.gd", [
    ('\twater_mat_river.set_shader_parameter("absorb", Vector3(0.36, 0.085, 0.07))\n',
     '\twater_mat_river.set_shader_parameter("absorb", Vector3(0.5, 0.13, 0.1))\n'
     '\t# the mill pond is deeper and peatier than the streams\n'
     '\twater_mat_still.set_shader_parameter("absorb", Vector3(0.62, 0.24, 0.2))\n'
     '\twater_mat_still.set_shader_parameter("scatter_color", Color(0.035, 0.085, 0.07))\n'),
    ("\t\tvar r: Dictionary = data[key]\n\t\t_build_ribbon(key, r[\"points\"], r[\"heights\"], r[\"widths\"])\n",
     "\t\tvar r: Dictionary = data[key]\n"
     "\t\tvar pts: Array = r[\"points\"]\n"
     "\t\tvar hs: Array = (r[\"heights\"] as Array).duplicate()\n"
     "\t\tvar ws: Array = r[\"widths\"]\n"
     "\t\tif key == \"river\":\n"
     "\t\t\t# start at the plunge pool's outlet, just under the pool surface (the pool mesh covers the rest)\n"
     "\t\t\tvar k := 0\n"
     "\t\t\twhile k < pts.size() - 3 and terrain.water_height(pts[k][0], pts[k][1]) > 9.99:\n"
     "\t\t\t\tk += 1\n"
     "\t\t\tvar s0 := maxi(k - 1, 0)\n"
     "\t\t\tpts = pts.slice(s0)\n"
     "\t\t\ths = hs.slice(s0)\n"
     "\t\t\tws = ws.slice(s0)\n"
     "\t\t\tfor i in hs.size():\n"
     "\t\t\t\ths[i] = minf(float(hs[i]), 9.97)\n"
     "\t\t_build_ribbon(key, pts, hs, ws)\n"),
    ("\tvar mat := water_mat_still.duplicate() as ShaderMaterial\n\tmat.set_shader_parameter(\"turbulence_base\", 0.45)\n",
     "\tvar mat := water_mat_still.duplicate() as ShaderMaterial\n\tmat.set_shader_parameter(\"turbulence_base\", 0.45)\n"
     "\tmat.set_shader_parameter(\"absorb\", Vector3(0.4, 0.1, 0.08))       # clear turquoise, unlike the pond\n"
     "\tmat.set_shader_parameter(\"scatter_color\", Color(0.05, 0.16, 0.14))\n"),
    ("var refresh_enabled := false", "var refresh_enabled := false\nvar _last_tod := -1.0\nvar _last_weather := \"\"\nvar _weather_refresh := 0.0"),
    ("\tif probes.is_empty() or not refresh_enabled:\n\t\treturn\n\t_refresh_t += delta\n",
     "\tif probes.is_empty() or not refresh_enabled:\n\t\treturn\n"
     "\t# a jump in time (sleep, pause menu) or a weather change: quickly re-capture every probe\n"
     "\tif absf(Game.time_of_day - _last_tod) > 0.4:\n"
     "\t\t_refresh_i = 0\n"
     "\tif Game.weather != _last_weather and _last_weather != \"\":\n"
     "\t\t_weather_refresh = 9.0\n"
     "\t_last_tod = Game.time_of_day\n"
     "\t_last_weather = Game.weather\n"
     "\tif _weather_refresh > 0.0:\n"
     "\t\t_weather_refresh -= delta\n"
     "\t\tif _weather_refresh <= 0.0:\n"
     "\t\t\t_refresh_i = 0\n"
     "\t_refresh_t += delta\n"),
])
patch("game/shaders/water.gdshader", [
    ("\t\tvec2 base = vec2(UV.x * 2.2, UV.y * 0.32);", "\t\tvec2 base = vec2(UV.x * 3.0, UV.y * 0.42);"),
])

# ---------------------------------------------------------------- terrain: softer caustics, mossy damp gorge, greyer rock
patch("game/shaders/terrain.gdshader", [
    ("uniform float sun_light = 1.0;", "uniform float sun_light = 1.0;\nuniform vec2 falls_xz = vec2(-19.0, -172.0);    // plunge pool gorge"),
    ("\tvec4 w4 = ctrl * (1.0 - rockw);",
     "\t// the falls gorge: damp, dark, mossy rock instead of bare sandstone\n"
     "\tfloat gorge = 1.0 - smoothstep(16.0, 42.0, length(p.xz - falls_xz));\n"
     "\tmossf = max(mossf, gorge * (0.55 + 0.35 * macro2));\n"
     "\tvec4 w4 = ctrl * (1.0 - rockw);"),
    ("\talb += ah[4].rgb * rock_tint * k4 + ah[5].rgb * k5;",
     "\tvec3 rock_alb = mix(vec3(dot(ah[4].rgb, vec3(0.333))), ah[4].rgb, 0.55) * rock_tint * mix(1.0, 0.7, gorge);\n"
     "\talb += rock_alb * k4 + ah[5].rgb * mix(1.0, 0.85, gorge) * k5;"),
    ("\t\tfloat fade = exp(-under * 0.9);", "\t\tfloat fade = exp(-under * 1.3);"),
    ("\t\talb += vec3(0.95, 1.0, 0.92) * c * fade * 0.35 * sun_light;", "\t\talb += vec3(0.95, 1.0, 0.92) * c * fade * 0.22 * sun_light;"),
])

# ---------------------------------------------------------------- sky: soft-edged clouds with shaded cores
patch("game/shaders/sky.gdshader", [
    ("\t\tfloat dens = smoothstep(1.0 - cover, 1.0 - cover + 0.16, n);\n",
     "\t\tfloat lo = 1.0 - cover;\n"
     "\t\tfloat dens = smoothstep(lo - 0.05, lo + 0.3, n);\n"
     "\t\tdens *= dens * (3.0 - 2.0 * dens);\n"
     "\t\tfloat core = smoothstep(lo + 0.12, lo + 0.45, n);\n"),
    ("\t\tfloat edge = smoothstep(0.0, 0.25, dens)",
     "\t\tccol *= mix(1.0, 0.78, core * (1.0 - 0.6 * pow(max(mu, 0.0), 4.0)));\n"
     "\t\tfloat edge = smoothstep(0.0, 0.25, dens)"),
])
patch("game/project.godot", [
    ("anti_aliasing/quality/use_taa=false", "anti_aliasing/quality/use_taa=false\nanti_aliasing/quality/use_debanding=true"),
])

# ---------------------------------------------------------------- river boulders: the tall blocky pieces small and half buried
patch("source/tools/place_gen.py", [
    ("            s = rng.uniform(0.45, 1.25)\n"
     "            put(\"rocks\", \"moss_\" + rocks_small[rng.integers(len(rocks_small))], x, z, scale=s, sink=0.25 * s)\n",
     "            s = rng.uniform(0.45, 1.25)\n"
     "            v = rocks_small[rng.integers(len(rocks_small))]\n"
     "            if v in (\"rock11\", \"rock13\"):\n"
     "                s = min(s, 0.8)\n"
     "            put(\"rocks\", \"moss_\" + v, x, z, scale=s, sink=0.38 * s)\n"),
])
print("round C patched")
