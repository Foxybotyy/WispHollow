extends Node3D
## Builds the pond, rivers, plunge pool and waterfall from world.json + the water map.

var terrain: Node3D
var data: Dictionary
var water_mat_still: ShaderMaterial
var water_mat_river: ShaderMaterial
var fall_mat: ShaderMaterial
var materials: Array[ShaderMaterial] = []
var probes: Array = []
var _refresh_i := 0
var _refresh_t := 0.0
var refresh_enabled := false
## Water surfaces live on their own render layer: the reflection probes capture everything else and
## reflect only onto the water. (Rough stone, grass and pebbles inside a probe box used to pick up
## the probe's captured sun glint and turn frosty white.)
const WATER_LAYER := 2
var _last_tod := -1.0
var _last_weather := ""
var _weather_refresh := 0.0


func build(t: Node3D, d: Dictionary) -> void:
	terrain = t
	data = d
	var shader: Shader = load("res://shaders/water.gdshader")
	var wave_a := _normal_noise(512, 0.012, 5, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 3, 9.0)
	var wave_b := _normal_noise(512, 0.03, 3, FastNoiseLite.TYPE_CELLULAR, 4, 5.0)
	var foam := _gray_noise(256, 0.05, 3, 5)
	water_mat_still = ShaderMaterial.new()
	water_mat_still.shader = shader
	water_mat_river = ShaderMaterial.new()
	water_mat_river.shader = shader
	for m in [water_mat_still, water_mat_river]:
		m.set_shader_parameter("wave_a", wave_a)
		m.set_shader_parameter("wave_b", wave_b)
		m.set_shader_parameter("foam_noise", foam)
		materials.append(m)
	water_mat_river.set_shader_parameter("is_river", 1.0)
	water_mat_river.set_shader_parameter("flow_speed", 0.9)
	water_mat_river.set_shader_parameter("turbulence_base", 0.12)    # a little life on every stream
	water_mat_river.set_shader_parameter("absorb", Vector3(0.5, 0.13, 0.1))
	# the mill pond is deeper and peatier than the streams
	water_mat_still.set_shader_parameter("absorb", Vector3(0.3, 0.12, 0.22))
	water_mat_still.set_shader_parameter("turbidity", 0.45)
	water_mat_still.set_shader_parameter("scatter_color", Color(0.06, 0.085, 0.05))
	water_mat_still.set_shader_parameter("body_tint", Color(0.8, 0.86, 0.62))

	_build_pond()
	for key in ["river", "river_top", "outflow", "tailrace"]:
		var r: Dictionary = data[key]
		var pts: Array = r["points"]
		var hs: Array = (r["heights"] as Array).duplicate()
		var ws: Array = r["widths"]
		if key == "river":
			# start at the plunge pool's outlet, just under the pool surface (the pool mesh covers the rest)
			var k := 0
			while k < pts.size() - 3 and terrain.water_height(pts[k][0], pts[k][1]) > 9.99:
				k += 1
			var s0 := maxi(k - 1, 0)
			pts = pts.slice(s0)
			hs = hs.slice(s0)
			ws = ws.slice(s0)
			for i in hs.size():
				var pr := Vector2((float(pts[i][0]) + 20.0) / 13.0, (float(pts[i][1]) + 164.0) / 10.0).length()
				hs[i] = 9.97 if pr < 1.1 else minf(float(hs[i]), 9.97)
		var rmat := water_mat_river
		if key == "tailrace":
			# the mill race runs fast and lively, so it reads as water rather than a clear-glass trench
			rmat = water_mat_river.duplicate() as ShaderMaterial
			rmat.set_shader_parameter("turbulence_base", 1.05)
			rmat.set_shader_parameter("flow_speed", 1.7)
			rmat.set_shader_parameter("absorb", Vector3(0.75, 0.24, 0.2))
			rmat.set_shader_parameter("wave_scale", 1.35)
			rmat.set_shader_parameter("foam_glow", 0.55)
			materials.append(rmat)
		_build_ribbon(key, pts, hs, ws, rmat)
	_build_pool()
	_build_falls()
	_build_probes()


func _normal_noise(size: int, freq: float, oct: int, nt: FastNoiseLite.NoiseType, seed_: int, bump: float) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = nt
	n.frequency = freq
	n.fractal_octaves = oct
	n.seed = seed_
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = bump
	t.noise = n
	t.generate_mipmaps = true
	return t


func _gray_noise(size: int, freq: float, oct: int, seed_: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = freq
	n.fractal_octaves = oct
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	n.seed = seed_
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	t.generate_mipmaps = true
	return t


func _mesh_instance(name_: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if name_ != "Waterfall":
		mi.layers = WATER_LAYER
	add_child(mi)
	return mi


func _build_pond() -> void:
	var pond: Dictionary = data["pond"]
	var y: float = pond["y"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := int(pond["x"] - pond["rx"] * 1.5)
	var x1 := int(pond["x"] + pond["rx"] * 1.5)
	var z0 := int(pond["z"] - pond["rz"] * 1.6)
	var z1 := int(pond["z"] + pond["rz"] * 1.6)
	for z in range(z0, z1):
		for x in range(x0, x1):
			var wet := false
			for o in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(2, 0), Vector2(0, 2)]:
				var wh: float = terrain.water_height(x + o.x, z + o.y)
				if absf(wh - y) < 0.05 and terrain.height(x + o.x, z + o.y) < y + 0.6:
					wet = true
					break
			if not wet:
				continue
			var a := Vector3(x, y, z)
			var b := Vector3(x + 1, y, z)
			var c := Vector3(x, y, z + 1)
			var d := Vector3(x + 1, y, z + 1)
			for v in [a, b, c, b, d, c]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(v.x, v.z))
				st.add_vertex(v)
	st.index()
	_mesh_instance("Pond", st.commit(), water_mat_still)


func _build_ribbon(name_: String, pts: Array, hs: Array, ws: Array, mat: ShaderMaterial) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across := 6
	var dist := 0.0
	var rows := []
	for i in pts.size():
		var p := Vector2(pts[i][0], pts[i][1])
		var prev := Vector2(pts[maxi(i - 1, 0)][0], pts[maxi(i - 1, 0)][1])
		var next := Vector2(pts[mini(i + 1, pts.size() - 1)][0], pts[mini(i + 1, pts.size() - 1)][1])
		var dir := (next - prev).normalized()
		var side := Vector2(-dir.y, dir.x)
		if i > 0:
			dist += p.distance_to(Vector2(pts[i - 1][0], pts[i - 1][1]))
		var half: float = ws[i] * 0.5 + 1.6
		var slope := 0.0
		if i > 0:
			slope = absf(float(hs[i]) - float(hs[i - 1])) / maxf(p.distance_to(prev), 0.1)
		var row := []
		for k in across + 1:
			var u := float(k) / across
			var q := p + side * lerpf(-half, half, u)
			row.append([Vector3(q.x, hs[i], q.y), Vector2(u, dist), clampf(slope * 9.0, 0.0, 1.0)])
		rows.append(row)
	for i in rows.size() - 1:
		for k in across:
			var quad := [rows[i][k], rows[i][k + 1], rows[i + 1][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]]
			for v in quad:
				st.set_normal(Vector3.UP)
				st.set_uv(v[1])
				st.set_color(Color(v[2], 0, 0))
				st.add_vertex(v[0])
	st.index()
	st.generate_tangents()
	_mesh_instance(name_.capitalize(), st.commit(), mat)


func _build_pool() -> void:
	# a smooth ellipse over world_gen's basin (centre -20,-164, radii 13 x 10), a touch larger so the rim hides its edge
	var y := 10.0
	var c := Vector2(-20.0, -164.0)
	var rad := Vector2(13.0, 10.0) * 1.04
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 72
	var rings := 8
	for ri in rings:
		var r0 := float(ri) / rings
		var r1 := float(ri + 1) / rings
		for si in seg:
			var a0 := TAU * si / seg
			var a1 := TAU * (si + 1) / seg
			var d0 := Vector2(cos(a0) * rad.x, sin(a0) * rad.y)
			var d1 := Vector2(cos(a1) * rad.x, sin(a1) * rad.y)
			for q in [c + d0 * r0, c + d0 * r1, c + d1 * r1, c + d0 * r0, c + d1 * r1, c + d1 * r0]:
				st.set_normal(Vector3.UP)
				st.set_uv(q)
				st.add_vertex(Vector3(q.x, y, q.y))
	st.index()
	var mat := water_mat_still.duplicate() as ShaderMaterial
	mat.set_shader_parameter("turbulence_base", 0.45)
	mat.set_shader_parameter("absorb", Vector3(0.4, 0.1, 0.08))       # clear turquoise, unlike the pond
	mat.set_shader_parameter("turbidity", 0.0)
	mat.set_shader_parameter("scatter_color", Color(0.05, 0.16, 0.14))
	mat.set_shader_parameter("body_tint", Color(0.7, 0.85, 0.82))
	materials.append(mat)
	_mesh_instance("PlungePool", st.commit(), mat)


func _build_falls() -> void:
	var f: Dictionary = data["falls"]
	var sh := ShaderMaterial.new()
	sh.shader = load("res://shaders/waterfall.gdshader")
	sh.set_shader_parameter("foam_noise", _gray_noise(256, 0.04, 4, 9))
	fall_mat = sh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width: float = f["width"]
	var top: float = f["top"]
	var bottom: float = f["bottom"]
	var z_top: float = f["z_top"]
	var cols := 10
	var rows := 30
	var v0 := 2.6
	var g := 9.8
	var t_end := sqrt(2.0 * (top - bottom + 0.6) / g)
	for r in rows:
		for c in cols:
			var quad := []
			for o in [[0, 0], [1, 0], [0, 1], [1, 0], [1, 1], [0, 1]]:
				var cr: int = r + o[1]
				var cc: int = c + o[0]
				var tt := t_end * float(cr) / rows
				var x: float = f["x"] + lerpf(-width * 0.5, width * 0.5, float(cc) / cols) * (1.0 + tt * 0.25)
				var y := top + 0.04 - 0.5 * g * tt * tt
				var z := z_top + 0.4 + v0 * tt
				quad.append([Vector3(x, y, z), Vector2(float(cc) / cols, float(cr) / rows)])
			for q in quad:
				st.set_normal(Vector3(0, 0.3, 1).normalized())
				st.set_uv(q[1])
				st.add_vertex(q[0])
	var mi := _mesh_instance("Waterfall", st.commit(), sh)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_probes() -> void:
	var pond: Dictionary = data["pond"]
	var probe := ReflectionProbe.new()
	probe.name = "PondProbe"
	probe.position = Vector3(pond["x"], 7.0, pond["z"] - 6.0)
	probe.size = Vector3(110, 30, 90)
	probe.box_projection = true
	probe.enable_shadows = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.max_distance = 220.0
	probe.intensity = 1.0
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	_water_only(probe)
	add_child(probe)
	var probe2 := ReflectionProbe.new()
	probe2.name = "FallsProbe"
	probe2.position = Vector3(-20, 16, -160)
	probe2.size = Vector3(60, 40, 60)
	probe2.box_projection = true
	probe2.update_mode = ReflectionProbe.UPDATE_ONCE
	probe2.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	_water_only(probe2)
	add_child(probe2)
	probes = [probe, probe2]
	for key in ["river", "outflow"]:
		var pts: Array = data[key]["points"]
		var hs: Array = data[key]["heights"]
		for i in range(6, pts.size(), 14):
			if absf(pts[i][0]) > 300 or absf(pts[i][1]) > 300:
				continue
			var rp := ReflectionProbe.new()
			rp.position = Vector3(pts[i][0], float(hs[i]) + 5.0, pts[i][1])
			rp.size = Vector3(56, 26, 56)
			rp.box_projection = true
			rp.update_mode = ReflectionProbe.UPDATE_ONCE
			rp.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
			_water_only(rp)
			rp.max_distance = 160.0
			add_child(rp)
			probes.append(rp)


func _water_only(p: ReflectionProbe) -> void:
	p.cull_mask = 0xFFFFF & ~WATER_LAYER
	p.reflection_mask = WATER_LAYER


## Re-render the reflection probes one at a time so reflections follow the time of day.
func _process(delta: float) -> void:
	if probes.is_empty() or not refresh_enabled:
		return
	# a jump in time (sleep, pause menu) or a weather change: quickly re-capture every probe
	if absf(Game.time_of_day - _last_tod) > 0.4:
		_refresh_i = 0
	if Game.weather != _last_weather and _last_weather != "":
		_weather_refresh = 9.0
	_last_tod = Game.time_of_day
	_last_weather = Game.weather
	if _weather_refresh > 0.0:
		_weather_refresh -= delta
		if _weather_refresh <= 0.0:
			_refresh_i = 0
	_refresh_t += delta
	if _refresh_t > (0.12 if _refresh_i < probes.size() else 2.0):
		_refresh_t = 0.0
		var p: ReflectionProbe = probes[_refresh_i % probes.size()]
		p.update_mode = ReflectionProbe.UPDATE_ALWAYS
		get_tree().create_timer(0.15).timeout.connect(func(): p.update_mode = ReflectionProbe.UPDATE_ONCE)
		_refresh_i += 1


func set_conditions(rain: float, day: float) -> void:
	for m in materials:
		m.set_shader_parameter("rain", rain)
		m.set_shader_parameter("day", day)
