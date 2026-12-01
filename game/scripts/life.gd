extends Node3D
## Living things and magic: the floating crystal and its stone circle, seven wisps,
## musical toadstools, fish, fireflies, butterflies, rain, waterfall mist and ripples.

const InteractScript := preload("res://scripts/interactable.gd")
const PENTATONIC := [1.0, 1.125, 1.26, 1.5, 1.68, 2.0, 2.25, 2.52, 3.0]

var world: Node3D
var t := 0.0
var crystal: Node3D
var crystal_mat: ShaderMaterial
var crystal_light: OmniLight3D
var beam_mat: ShaderMaterial
var beam_spot: SpotLight3D
var crystal_base := Vector3.ZERO
var crystal_pulse := 0.0
var rune_mats: Array[StandardMaterial3D] = []
var wisps: Array = []
var home := 0
var awake_t := -1.0
var fishes: Array = []
var food := Vector3.ZERO
var food_t := -99.0
var fireflies: Array[GPUParticles3D] = []
var butterflies: Array = []
var rain: GPUParticles3D
var rain_collider: GPUParticlesCollisionHeightField3D
var played_toads := {}
var toad_mats: Array = []
var bell: AudioStream
var ring_tex: GradientTexture2D


func build(w: Node3D) -> void:
	world = w
	bell = load("res://assets/audio/sfx/impactBell.ogg") if ResourceLoader.exists("res://assets/audio/sfx/impactBell.ogg") else null
	ring_tex = _ring_tex()
	_crystal_glade()
	_wisps()
	_toadstools()
	_fish()
	_fireflies()
	_butterflies()
	_rain()
	_falls_mist()
	await get_tree().process_frame


# ---------------------------------------------------------------- helpers
func _blob(add := true, color := Color(1, 1, 1), size := 0.2) -> QuadMesh:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.albedo_texture = gt
	# HDR glow colours are passed scaled (e.g. Color(...) * 6.0), which scales alpha too; with additive
	# blending that alpha multiplies the light again (6 x 6 = 36x), so additive blobs keep alpha at 1
	m.albedo_color = Color(color.r, color.g, color.b, 1.0) if add else color
	m.vertex_color_use_as_albedo = true
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = m
	return q


## Fade a glow quad's material out as the camera gets closer than `far` (gone at `near`).
func _near_fade(q: QuadMesh, near: float, far: float) -> void:
	var m := q.material as StandardMaterial3D
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = near
	m.distance_fade_max_distance = far


func _ring_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.78, 0.88, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	return gt


func ripple(pos: Vector3, size := 1.6) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = ring_tex
	m.albedo_color = Color(0.9, 0.95, 1.0, 0.5)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wh: float = world.terrain.water_height(pos.x, pos.z)
	mi.position = Vector3(pos.x, (wh if wh > -50.0 else pos.y) + 0.03, pos.z)
	mi.scale = Vector3.ONE * 0.2
	add_child(mi)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size, 1.8).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 1.8)
	tw.chain().tween_callback(mi.queue_free)


func _play_at(stream: AudioStream, pos: Vector3, pitch := 1.0, vol := -6.0) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = vol
	p.unit_size = 5.0
	add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)


# ---------------------------------------------------------------- crystal glade
func _crystal_glade() -> void:
	var c: Dictionary = world.data["crystal"]
	var center := Vector3(c["x"], world.terrain.height(c["x"], c["z"]), c["z"])
	var root := Node3D.new()
	root.name = "CrystalGlade"
	root.position = center
	add_child(root)
	# standing stones with rune strips
	var rocks: PackedScene = load("res://assets/nature/rock_moss_set_01.glb")
	var r_inst: Node3D = rocks.instantiate()
	var rock_meshes: Array = []
	for mi in r_inst.find_children("*", "MeshInstance3D", true, false):
		rock_meshes.append((mi as MeshInstance3D).mesh)
	r_inst.queue_free()
	var body := StaticBody3D.new()
	body.set_meta("surface", "rock")
	root.add_child(body)
	for k in 7:
		var a := k * TAU / 7.0
		var p := Vector3(cos(a) * 9.0, 0, sin(a) * 9.0)
		p.y = world.terrain.height(center.x + p.x, center.z + p.z) - center.y - 0.3
		var stone := MeshInstance3D.new()
		stone.mesh = rock_meshes[k % rock_meshes.size()]
		stone.position = p
		stone.rotation = Vector3(deg_to_rad(90.0), -a, deg_to_rad(randf_range(-6, 6)))
		stone.scale = Vector3(0.7, 0.55, 1.15)
		root.add_child(stone)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.75
		cyl.height = 3.2
		cs.shape = cyl
		cs.position = p + Vector3(0, 1.6, 0)
		body.add_child(cs)
		# glowing rune strip facing the centre
		var rune := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.18, 1.1)
		rune.mesh = q
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.albedo_texture = _rune_texture(k)
		rm.albedo_color = Color(0.45, 1.0, 0.9, 0.12)
		rm.emission_enabled = true
		rune.material_override = rm
		rune_mats.append(rm)
		var inward := -p.normalized()
		rune.position = p + inward * 0.62 + Vector3(0, 1.55, 0)
		rune.look_at_from_position(rune.position, rune.position - inward, Vector3.UP)
		root.add_child(rune)
	# the crystal
	var cr_scene: Node3D = load("res://assets/props_custom/crystal.glb").instantiate()
	crystal = Node3D.new()
	crystal.name = "Crystal"
	crystal_base = Vector3(0, 13.5, 0)
	crystal.position = crystal_base
	root.add_child(crystal)
	crystal_mat = ShaderMaterial.new()
	crystal_mat.shader = load("res://shaders/crystal.gdshader")
	for mi in cr_scene.find_children("*", "MeshInstance3D", true, false):
		var m := MeshInstance3D.new()
		m.mesh = (mi as MeshInstance3D).mesh
		m.material_override = crystal_mat
		m.scale = Vector3.ONE * 0.9
		crystal.add_child(m)
		for k in 5:
			var shard := MeshInstance3D.new()
			shard.mesh = m.mesh
			shard.material_override = crystal_mat
			shard.scale = Vector3.ONE * randf_range(0.12, 0.22)
			shard.set_meta("orbit", [randf() * TAU, randf_range(2.6, 4.2), randf_range(-1.5, 1.5), randf_range(0.2, 0.5)])
			crystal.add_child(shard)
	cr_scene.queue_free()
	crystal_light = OmniLight3D.new()
	crystal_light.light_color = Color(0.5, 1.0, 0.92)
	crystal_light.light_energy = 2.0
	crystal_light.omni_range = 28.0
	crystal_light.light_volumetric_fog_energy = 2.5
	crystal.add_child(crystal_light)
	_interact_at(crystal, Vector3.ZERO, Vector3(2.4, 6.0, 2.4), func(): return "The crystal hums. %d of 7 wisps are home" % home, func(_p): crystal_pulse = 1.0)
	# light beam down to the altar (volumetric spotlight)
	var spot := SpotLight3D.new()
	spot.light_color = Color(0.5, 1.0, 0.92)
	spot.light_energy = 3.0
	spot.spot_range = 18.0
	spot.spot_angle = 11.0
	spot.spot_attenuation = 0.6
	spot.light_volumetric_fog_energy = 14.0
	spot.shadow_enabled = false
	spot.rotation_degrees = Vector3(-90, 0, 0)
	spot.position = Vector3(0, 11.0, 0)
	root.add_child(spot)
	beam_spot = spot
	var fogcol := FogVolume.new()
	fogcol.size = Vector3(5.0, 13.0, 5.0)
	fogcol.shape = RenderingServer.FOG_VOLUME_SHAPE_CYLINDER
	var fmat := FogMaterial.new()
	fmat.density = 0.05
	fmat.albedo = Color(0.85, 1.0, 0.97)
	fogcol.material = fmat
	fogcol.position = Vector3(0, 6.5, 0)
	root.add_child(fogcol)
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.6
	cm.bottom_radius = 2.4
	cm.height = 11.0
	cm.cap_top = false
	cm.cap_bottom = false
	beam.mesh = cm
	beam.visible = false
	beam_mat = ShaderMaterial.new()
	beam_mat.shader = load("res://shaders/beam.gdshader")
	beam.material_override = beam_mat
	beam.position = Vector3(0, 6.5, 0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	# altar stone
	var altar := MeshInstance3D.new()
	altar.mesh = rock_meshes[2 % rock_meshes.size()]
	altar.scale = Vector3(0.9, 0.35, 0.9)
	altar.position = Vector3(0, -0.15, 0)
	root.add_child(altar)


func _rune_texture(seed_: int) -> ImageTexture:
	var img := Image.create(32, 192, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ * 31 + 7
	for g in 5:
		var y0 := 12 + g * 36
		var x := 16
		for s in 3:
			var x1 := clampi(x + rng.randi_range(-10, 10), 4, 28)
			var y1 := y0 + rng.randi_range(6, 26)
			for k in 24:
				var f := k / 23.0
				var px := int(lerpf(x, x1, f))
				var py := int(lerpf(y0, y1, f))
				for dx in [-1, 0, 1]:
					img.set_pixel(clampi(px + dx, 0, 31), clampi(py, 0, 191), Color(1, 1, 1, 1))
			x = x1
	return ImageTexture.create_from_image(img)


func _interact_at(parent: Node3D, pos: Vector3, size: Vector3, prompt: Variant, action: Callable) -> StaticBody3D:
	var b: StaticBody3D = InteractScript.new()
	b.collision_layer = 4
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	b.position = pos
	b.prompt = prompt
	b.action = action
	parent.add_child(b)
	return b


# ---------------------------------------------------------------- wisps
func _wisp_spots() -> Array:
	var f: Dictionary = world.data["falls"]
	return [Vector3(-8, 0, -150), Vector3(-26, 0, -112), Vector3(14, 0, -48), Vector3(60, 0, 18),
		Vector3(96, 0, 40), Vector3(-58, 0, 30), Vector3(-30, 0, 88)]


func _wisps() -> void:
	var spots := _wisp_spots()
	for i in spots.size():
		var wisp := Node3D.new()
		wisp.name = "Wisp%d" % i
		add_child(wisp)
		var core := GPUParticles3D.new()
		core.amount = 1
		core.lifetime = 1.0
		core.draw_pass_1 = _blob(true, Color(0.75, 1.0, 0.96) * 8.0, 0.45)
		# up close the glow would fill the screen and drag the auto exposure down, so it fades as you near it
		_near_fade(core.draw_pass_1, 0.9, 6.5)
		var pm := ParticleProcessMaterial.new()
		pm.gravity = Vector3.ZERO
		core.process_material = pm
		wisp.add_child(core)
		var halo := GPUParticles3D.new()
		halo.amount = 1
		halo.lifetime = 1.0
		halo.draw_pass_1 = _blob(true, Color(0.3, 0.95, 0.85) * 1.35, 1.8)
		_near_fade(halo.draw_pass_1, 1.6, 7.5)
		halo.process_material = pm
		wisp.add_child(halo)
		var trail := GPUParticles3D.new()
		trail.amount = 360
		trail.amount_ratio = 0.17          # ~60 while drifting, all 360 in flight
		trail.lifetime = 1.6
		trail.local_coords = false
		trail.draw_pass_1 = _blob(true, Color(0.5, 1.0, 0.9) * 2.6, 0.12)
		_near_fade(trail.draw_pass_1, 0.8, 5.0)
		var tpm := ParticleProcessMaterial.new()
		tpm.gravity = Vector3(0, 0.15, 0)
		tpm.initial_velocity_max = 0.15
		tpm.scale_min = 0.4
		tpm.scale_max = 1.0
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 1))
		ramp.set_color(1, Color(1, 1, 1, 0))
		var rt := GradientTexture1D.new()
		rt.gradient = ramp
		tpm.color_ramp = rt
		trail.process_material = tpm
		wisp.add_child(trail)
		var light := OmniLight3D.new()
		light.light_color = Color(0.5, 1.0, 0.92)
		light.light_energy = 1.4
		light.omni_range = 7.0
		light.light_volumetric_fog_energy = 3.0
		light.light_specular = 0.15
		wisp.add_child(light)
		var it := _interact_at(wisp, Vector3.ZERO, Vector3(1.4, 1.4, 1.4), "E  Catch the wisp", func(_p): _catch(i))
		var anchor: Vector3 = spots[i]
		anchor.y = world.terrain.height(anchor.x, anchor.z)
		wisps.append({"node": wisp, "anchor": anchor, "seed": randf() * 100.0, "state": "wander", "t0": 0.0, "from": Vector3.ZERO, "light": light, "hit": it, "trail": trail})


func _catch(i: int) -> void:
	var w: Dictionary = wisps[i]
	if w["state"] != "wander":
		return
	w["state"] = "flying"
	w["t0"] = t
	w["from"] = (w["node"] as Node3D).global_position
	(w["trail"] as GPUParticles3D).amount_ratio = 1.0
	(w["hit"] as Node).process_mode = Node.PROCESS_MODE_DISABLED
	_play_at(bell, w["from"], 2.0, -8.0)
	Game.discover("wisp")


func _wisp_arrived(i: int) -> void:
	home += 1
	crystal_pulse = 1.0
	_play_at(bell, crystal.global_position, PENTATONIC[home % PENTATONIC.size()], -4.0)
	Game.say("A wisp returns to the crystal (%d of 7)" % home)
	if home >= 7:
		awake_t = t
		Game.discover("awake")
		Game.say("The grove wakes")


func _update_wisps(delta: float) -> void:
	var crystal_pos := crystal.global_position
	for i in wisps.size():
		var w: Dictionary = wisps[i]
		var n: Node3D = w["node"]
		var s: float = w["seed"]
		match w["state"]:
			"wander":
				var a: Vector3 = w["anchor"]
				var p := a + Vector3(sin(t * 0.21 + s) * 7.0 + sin(t * 0.6 + s * 2.0) * 1.5, 0, cos(t * 0.17 + s * 1.3) * 7.0 + cos(t * 0.7 + s) * 1.5) * float(w.get("wander", 1.0))
				p.y = world.terrain.height(p.x, p.z) + 1.4 + sin(t * 0.9 + s * 3.0) * 0.5
				n.global_position = n.global_position.lerp(p, 1.0 - exp(-2.0 * delta)) if n.global_position != Vector3.ZERO else p
			"flying":
				var k := clampf((t - float(w["t0"])) / 3.2, 0.0, 1.0)
				var e := k * k * (3.0 - 2.0 * k)
				var from: Vector3 = w["from"]
				var mid := from.lerp(crystal_pos, 0.5) + Vector3(0, 14.0, 0)
				var p := from.lerp(mid, e).lerp(mid.lerp(crystal_pos, e), e)
				var r := sin(e * PI) * 2.5
				p += Vector3(cos(t * 8.0) * r, 0, sin(t * 8.0) * r)
				n.global_position = p
				if k >= 1.0:
					w["state"] = "home"
					n.visible = false
					_wisp_arrived(i)
			"home":
				pass
		var wl := w["light"] as OmniLight3D
		wl.light_energy = 1.4 + sin(t * 3.0 + s) * 0.3
		if Game.player:
			# its glow in the mist thins out when you stand inside it
			var dcam: float = (w["node"] as Node3D).global_position.distance_to(Game.player.camera.global_position)
			wl.light_volumetric_fog_energy = 3.0 * smoothstep(1.5, 8.0, dcam)


# ---------------------------------------------------------------- toadstools
func _toadstools() -> void:
	var scene: Node3D = load("res://assets/props_custom/toadstools.glb").instantiate()
	var variants := {}
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		var key := nm.substr(0, 6)        # Toad_A / Toad_B / Toad_C
		if not variants.has(key):
			variants[key] = []
		variants[key].append(mi)
	# merge the parts of each toadstool into one mesh
	var merged := {}
	for key in variants:
		var am := ArrayMesh.new()
		for mi in variants[key]:
			var m: Mesh = (mi as MeshInstance3D).mesh
			for s in m.get_surface_count():
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(s))
				var mat := m.surface_get_material(s)
				if mat is StandardMaterial3D and String(mat.resource_name) == "toad_cap":
					mat = mat.duplicate()
					(mat as StandardMaterial3D).emission_enabled = true
					(mat as StandardMaterial3D).emission = Color(1.0, 0.25, 0.1)
					(mat as StandardMaterial3D).emission_energy_multiplier = 0.0
					(mat as StandardMaterial3D).backlight_enabled = true
					(mat as StandardMaterial3D).backlight = Color(0.6, 0.1, 0.05)
					toad_mats.append(mat)
				am.surface_set_material(am.get_surface_count() - 1, mat)
		merged[key] = am
	scene.queue_free()
	var keys := merged.keys()
	var spots: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/placements.json"))["mushrooms"]
	var falls_path: Array = world.data["paths"][2]
	var musical := 0
	for si in spots.size():
		var sp: Array = spots[si]
		var count: int = sp[4]
		var center := Vector3(sp[0], sp[1], sp[2])
		var near_path := false
		for q in falls_path:
			if Vector2(q[0] - center.x, q[1] - center.z).length() < 18.0:
				near_path = true
		for k in count:
			var a := randf() * TAU
			var r := randf_range(0.0, 0.55)
			var p := center + Vector3(cos(a) * r, 0, sin(a) * r)
			p.y = world.terrain.height(p.x, p.z) - 0.01
			var mi := MeshInstance3D.new()
			mi.mesh = merged[keys[randi() % keys.size()]]
			mi.position = p
			mi.rotation = Vector3(randf_range(-0.12, 0.12), randf() * TAU, randf_range(-0.12, 0.12))
			mi.scale = Vector3.ONE * randf_range(1.6, 3.2)
			mi.visibility_range_end = 90.0
			add_child(mi)
			if near_path and k == 0 and musical < 14:
				var note: float = PENTATONIC[musical % PENTATONIC.size()]
				var id := musical
				musical += 1
				_interact_at(mi, Vector3(0, 0.2, 0), Vector3(0.4, 0.5, 0.4), "E  Tap the toadstool", func(_pl):
					_play_at(bell, mi.global_position, note * 0.9, -6.0)
					var tw := create_tween()
					var sc := mi.scale
					tw.tween_property(mi, "scale", sc * Vector3(1.15, 0.8, 1.15), 0.08)
					tw.tween_property(mi, "scale", sc, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
					var spore := GPUParticles3D.new()
					spore.amount = 24
					spore.one_shot = true
					spore.explosiveness = 0.9
					spore.lifetime = 2.5
					spore.draw_pass_1 = _blob(true, Color(0.95, 1.0, 0.6) * 3.0, 0.05)
					var pm := ParticleProcessMaterial.new()
					pm.gravity = Vector3(0, 0.05, 0)
					pm.initial_velocity_min = 0.2
					pm.initial_velocity_max = 0.6
					pm.direction = Vector3(0, 1, 0)
					pm.spread = 70.0
					spore.process_material = pm
					spore.position = mi.global_position + Vector3(0, 0.4, 0)
					add_child(spore)
					spore.emitting = true
					get_tree().create_timer(3.0).timeout.connect(spore.queue_free)
					played_toads[id] = true
					if played_toads.size() >= 5:
						Game.discover("toad"))


# ---------------------------------------------------------------- fish
func _fish() -> void:
	var scene: Node3D = load("res://assets/props_custom/fish.glb").instantiate()
	var parts := {}
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		parts[String(mi.name)] = (mi as MeshInstance3D).mesh
	scene.queue_free()
	var pond: Dictionary = world.data["pond"]
	for i in 18:
		var koi := i < 7
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/fish.gdshader")
		if koi:
			mat.set_shader_parameter("color_a", Color(0.95, 0.38, 0.1) if i % 2 == 0 else Color(0.98, 0.95, 0.9))
			mat.set_shader_parameter("color_b", Color(0.98, 0.95, 0.9) if i % 2 == 0 else Color(0.9, 0.25, 0.08))
			mat.set_shader_parameter("length_m", 0.42)
		else:
			mat.set_shader_parameter("color_a", Color(0.42, 0.45, 0.38))
			mat.set_shader_parameter("color_b", Color(0.75, 0.74, 0.66))
			mat.set_shader_parameter("patches", 0.35)
			mat.set_shader_parameter("length_m", 0.34)
		mat.set_shader_parameter("phase", randf() * TAU)
		var f := Node3D.new()
		for part in (["Koi_body", "Koi_tail"] if koi else ["Trout_body", "Trout_tail"]):
			var mi := MeshInstance3D.new()
			mi.mesh = parts.get(part)
			mi.material_override = mat
			f.add_child(mi)
		var p := Vector3(pond["x"] + randf_range(-15, 15), pond["y"] - 0.5, pond["z"] + randf_range(-9, 9))
		f.position = p
		f.scale = Vector3.ONE * randf_range(0.9, 1.4)
		add_child(f)
		fishes.append({"node": f, "vel": Vector3.ZERO, "target": p, "next": 0.0, "mat": mat})


func feed_fish(pos: Vector3) -> void:
	food = pos
	food_t = t
	for k in 6:
		ripple(pos + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8)), 0.8)
	_play_at(world.sfx("splash_step"), pos, 1.4, -10.0)


func _in_pond(p: Vector3) -> bool:
	var pond: Dictionary = world.data["pond"]
	return absf(world.terrain.water_height(p.x, p.z) - pond["y"]) < 0.05 and world.terrain.height(p.x, p.z) < pond["y"] - 0.7


func _update_fish(delta: float) -> void:
	var pond: Dictionary = world.data["pond"]
	var feeding := t - food_t < 12.0
	for f in fishes:
		var n: Node3D = f["node"]
		var p := n.position
		var target: Vector3 = f["target"]
		if feeding and p.distance_to(food) < 22.0:
			var h := float(n.get_instance_id() % 997) / 997.0
			var r := 0.7 + h * 1.3
			var a := t * (0.5 + h * 0.6) + h * TAU
			target = food + Vector3(sin(a) * r, -0.3 - h * 0.35, cos(a * 1.17) * r)
		elif t > float(f["next"]) or p.distance_to(target) < 0.8:
			for k in 10:
				var c := Vector3(pond["x"] + randf_range(-26, 26), 0, pond["z"] + randf_range(-17, 17))
				if _in_pond(c):
					c.y = pond["y"] - randf_range(0.35, 0.9)
					f["target"] = c
					target = c
					break
			f["next"] = t + randf_range(3.0, 8.0)
		var desired := (target - p)
		desired.y *= 0.5
		var speed := 1.6 if feeding else 0.7
		var vel: Vector3 = f["vel"]
		vel = vel.lerp(desired.normalized() * speed, 1.0 - exp(-1.8 * delta))
		var np := p + vel * delta
		if not _in_pond(np):
			vel = -vel * 0.5
			np = p
		np.y = clampf(np.y, world.terrain.height(np.x, np.z) + 0.15, pond["y"] - 0.2)
		n.position = np
		f["vel"] = vel
		if vel.length() > 0.05:
			n.rotation.y = atan2(-vel.z, vel.x)
		(f["mat"] as ShaderMaterial).set_shader_parameter("speed", 0.6 + vel.length())


# ---------------------------------------------------------------- fireflies and butterflies
func _fireflies() -> void:
	var areas := [Vector3(8, 0, 42), Vector3(46, 0, 36), Vector3(95, 0, 30), Vector3(-10, 0, -80), Vector3(-30, 0, 70), Vector3(12, 0, 6)]
	for a in areas:
		var p := GPUParticles3D.new()
		p.amount = 140
		p.lifetime = 9.0
		p.draw_pass_1 = _blob(true, Color(1.0, 0.85, 0.35) * 7.0, 0.07)
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(26, 1.4, 22)
		pm.gravity = Vector3.ZERO
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.0
		pm.turbulence_noise_scale = 4.0
		pm.turbulence_influence_min = 0.05
		pm.turbulence_influence_max = 0.15
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.35, 0.5, 0.65, 0.8, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.1), Color(1, 1, 1, 1), Color(1, 1, 1, 0.2), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var rt := GradientTexture1D.new()
		rt.gradient = ramp
		pm.color_ramp = rt
		p.process_material = pm
		var pos: Vector3 = a
		pos.y = world.terrain.height(a.x, a.z) + 1.4
		p.position = pos
		p.visibility_aabb = AABB(Vector3(-30, -4, -30), Vector3(60, 10, 60))
		p.emitting = false
		add_child(p)
		fireflies.append(p)


func _wing_tex(col: Color) -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 64:
		for x in 64:
			var u := x / 63.0
			var v := y / 63.0 * 2.0 - 1.0
			var r := sqrt(u * u * 0.8 + v * v * (0.6 + u))
			if r < 0.95 and u > 0.04:
				var edge := smoothstep(0.75, 0.95, r)
				var c := col.lerp(Color(0.12, 0.1, 0.08), edge * 0.8)
				if absf(r - 0.5) < 0.05:
					c = c.lerp(Color(1, 1, 1), 0.3)
				img.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	return ImageTexture.create_from_image(img)


func _butterflies() -> void:
	var cols := [Color(1.0, 0.95, 0.85), Color(1.0, 0.82, 0.25), Color(0.95, 0.55, 0.2), Color(0.6, 0.75, 1.0)]
	for i in 14:
		var b := Node3D.new()
		b.name = "Butterfly_%d" % i
		var col: Color = cols[i % cols.size()]
		var m := StandardMaterial3D.new()
		m.albedo_texture = _wing_tex(col)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.8
		var wings := []
		for s in [-1.0, 1.0]:
			var piv := Node3D.new()
			var w := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(0.09, 0.09)
			q.orientation = PlaneMesh.FACE_Y
			w.mesh = q
			w.material_override = m
			w.position = Vector3(s * 0.045, 0, 0)
			w.scale = Vector3(s, 1, 1)
			piv.add_child(w)
			b.add_child(piv)
			wings.append(piv)
		var anchors := [Vector3(95, 0, 30), Vector3(60, 0, 15), Vector3(-20, 0, 40), Vector3(110, 0, 50), Vector3(20, 0, 60)]
		var an: Vector3 = anchors[i % anchors.size()] + Vector3(randf_range(-15, 15), 0, randf_range(-15, 15))
		add_child(b)
		butterflies.append({"node": b, "wings": wings, "anchor": an, "seed": randf() * 50.0})


# ---------------------------------------------------------------- rain and mist
func _rain() -> void:
	rain = GPUParticles3D.new()
	rain.amount = 16000
	rain.lifetime = 1.4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7, 0.75, 0.8, 0.18)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	var q := QuadMesh.new()
	q.size = Vector2(0.008, 0.42)
	q.material = mat
	rain.draw_pass_1 = q
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(22, 0.5, 22)
	pm.direction = Vector3(0.15, -1, 0.08)
	pm.spread = 3.0
	pm.initial_velocity_min = 14.0
	pm.initial_velocity_max = 16.0
	pm.gravity = Vector3(0, -6, 0)
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	pm.particle_flag_align_y = true
	rain.process_material = pm
	rain.visibility_aabb = AABB(Vector3(-25, -30, -25), Vector3(50, 34, 50))
	rain.emitting = false
	add_child(rain)
	rain_collider = GPUParticlesCollisionHeightField3D.new()
	rain_collider.size = Vector3(50, 40, 50)
	rain_collider.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	rain_collider.follow_camera_enabled = true
	rain_collider.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_ALWAYS
	add_child(rain_collider)


func _falls_mist() -> void:
	var f: Dictionary = world.data["falls"]
	var p := GPUParticles3D.new()
	p.amount = 160
	p.lifetime = 4.0
	p.draw_pass_1 = _blob(false, Color(0.92, 0.95, 0.97, 0.22), 2.6)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(4.5, 0.6, 1.5)
	pm.gravity = Vector3(0, 0.35, 0.3)
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 2.2
	pm.direction = Vector3(0, 0.6, 1)
	pm.spread = 60.0
	pm.scale_min = 0.6
	pm.scale_max = 2.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.25, Color(1, 1, 1, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	p.process_material = pm
	p.position = Vector3(f["x"], f["bottom"] + 0.4, float(f["z_top"]) + 3.5)
	p.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 14, 20))
	add_child(p)
	var fog := FogVolume.new()
	fog.size = Vector3(26, 10, 18)
	fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	var fm := FogMaterial.new()
	fm.density = 0.06
	fm.albedo = Color(0.9, 0.93, 0.95)
	fog.material = fm
	fog.position = Vector3(f["x"], f["bottom"] + 2.0, float(f["z_top"]) + 6.0)
	add_child(fog)


# ---------------------------------------------------------------- per frame
func _process(delta: float) -> void:
	t += delta
	if crystal == null:
		return
	var aw := clampf((t - awake_t) / 4.0, 0.0, 1.0) if awake_t >= 0.0 else 0.0
	crystal_pulse = maxf(crystal_pulse - delta * 0.8, 0.0)
	crystal.position = crystal_base + Vector3(0, sin(t * 0.5) * 0.4, 0)
	crystal.rotation.y += delta * (0.15 + aw * 0.3)
	for c in crystal.get_children():
		if c.has_meta("orbit"):
			var o: Array = c.get_meta("orbit")
			var a: float = o[0] + t * float(o[3])
			c.position = Vector3(cos(a) * float(o[1]), float(o[2]) + sin(t + a) * 0.4, sin(a) * float(o[1]))
			c.rotation.y += delta
	var g := 0.6 + home * 0.12 + aw * 0.8
	crystal_mat.set_shader_parameter("glow", g)
	crystal_mat.set_shader_parameter("pulse", crystal_pulse)
	crystal_light.light_energy = 1.6 + home * 0.4 + crystal_pulse * 4.0 + aw * 3.0
	beam_mat.set_shader_parameter("strength", 0.0)
	if beam_spot:
		beam_spot.light_energy = 2.0 + home * 0.6 + aw * 3.0 + crystal_pulse * 4.0
	for k in rune_mats.size():
		rune_mats[k].albedo_color.a = lerpf(rune_mats[k].albedo_color.a, 0.85 if k < home else 0.1, delta * 2.0)
	for m in toad_mats:
		(m as StandardMaterial3D).emission_energy_multiplier = aw * 0.8 + (0.25 if Game.is_night() else 0.0)
	_update_wisps(delta)
	_update_fish(delta)
	var night := Game.is_night() or Game.time_of_day > 19.6 or Game.time_of_day < 5.6
	for ff in fireflies:
		ff.emitting = night and world.envc.rain < 0.5
	var bday: bool = not night and world.envc.rain < 0.3
	for b in butterflies:
		var n: Node3D = b["node"]
		n.visible = bday
		if not bday:
			continue
		var s: float = b["seed"]
		var an: Vector3 = b["anchor"]
		var p := an + Vector3(sin(t * 0.23 + s) * 6.0 + sin(t * 1.1 + s) * 0.8, 0, cos(t * 0.19 + s * 2.0) * 6.0)
		p.y = world.terrain.height(p.x, p.z) + 0.5 + absf(sin(t * 0.7 + s)) * 1.0
		var d := p - n.position
		n.position = p
		if d.length() > 0.001:
			n.rotation.y = atan2(-d.x, -d.z)
		var flap := sin(t * 18.0 + s) * 1.1
		(b["wings"][0] as Node3D).rotation.z = flap
		(b["wings"][1] as Node3D).rotation.z = -flap
	# rain follows the camera
	if rain and Game.player:
		var cam: Camera3D = Game.player.camera
		rain.global_position = cam.global_position + Vector3(0, 14, 0)
		var r: float = world.envc.rain
		rain.emitting = r > 0.25
		rain.amount_ratio = clampf(r, 0.05, 1.0)
	# discoveries by proximity
	if Game.player:
		var pp: Vector3 = Game.player.global_position
		var f: Dictionary = world.data["falls"]
		if Vector2(pp.x - float(f["x"]), pp.z - float(f["z_top"])).length() < 30.0:
			Game.discover("falls")
		if pp.distance_to(crystal.global_position) < 26.0:
			Game.discover("crystal")
	# global wind follows the weather
	var wind: float = 0.45 + world.envc.rain * 0.7 + world.envc.mist * -0.2
	RenderingServer.global_shader_parameter_set("wind_strength", wind)
