extends Node3D
## The mill cottage (inside and out), the dock and rowboat, bridges, campfire and the meadow swing.

const InteractScript := preload("res://scripts/interactable.gd")
const SeatScript := preload("res://scripts/seat.gd")

var world: Node3D
var house: Node3D
var mill: Node3D
var door_node: Node3D
var door_open := false
var door_busy := false
var door_shape: CollisionShape3D
var wheel: Node3D
var stove_lit := false
var stove_light: OmniLight3D
var stove_glow: StandardMaterial3D
var stove_fire: GPUParticles3D
var stove_audio: AudioStreamPlayer3D
var smoke: GPUParticles3D
var lamps := {}
var porch_light: OmniLight3D
var camp_lit := false
var camp_fire: GPUParticles3D
var camp_light: OmniLight3D
var camp_audio: AudioStreamPlayer3D
var camp_smoke: GPUParticles3D
var boat: Node3D
var boat_seat: StaticBody3D
var boat_vel := Vector2.ZERO
var boat_yaw_vel := 0.0
var boat_home := Transform3D()
var oars: Array = []
var row_phase := 0.0
var swing_pivot: Node3D
var swing_t := 0.0
var swing_amp := 0.0
var rock_chair: Node3D
var rock_t := 0.0
var clock_audio: AudioStreamPlayer3D
var clock_t := 0.0
var t := 0.0
var water_y := 2.0
var tea_steam: GPUParticles3D
var indoor_amount := 0.0
var glass_mat: StandardMaterial3D
var fills: Array = []


func build(w: Node3D) -> void:
	world = w
	var H: Dictionary = world.data["house"]
	water_y = world.data["pond"]["y"]
	house = Node3D.new()
	house.name = "House"
	house.position = Vector3(H["x"], H["y"], H["z"])
	add_child(house)
	_build_mill()
	_furnish()
	_yard()
	_dock_and_boat()
	_bridges()
	_campfire()
	_swing()
	await get_tree().process_frame


# ---------------------------------------------------------------- helpers
func _find(root: Node, name_: String) -> Node:
	return root.find_child(name_, true, false)


func _prop(name_: String, parent: Node3D, pos: Vector3, rot_deg := 0.0, s := 1.0) -> Node3D:
	var path := "res://assets/props/%s/%s_1k.gltf" % [name_, name_]
	if not ResourceLoader.exists(path):
		push_warning("missing prop " + path)
		return Node3D.new()
	var n: Node3D = load(path).instantiate()
	n.position = pos
	n.rotation.y = deg_to_rad(rot_deg)
	n.scale = Vector3.ONE * s
	parent.add_child(n)
	return n


func _custom(file: String, node_name: String = "") -> Node3D:
	var scene: Node3D = load("res://assets/props_custom/%s.glb" % file).instantiate()
	if node_name == "":
		return scene
	var n: Node3D = _find(scene, node_name)
	return n


func _aabb(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (mi as MeshInstance3D).get_aabb()
		var xf: Transform3D = (n as Node3D).global_transform.affine_inverse() * (mi as Node3D).global_transform
		a = xf * a
		box = a if first else box.merge(a)
		first = false
	return box


func _solid(parent: Node3D, pos: Vector3, size: Vector3, surface := "wood") -> StaticBody3D:
	var b := StaticBody3D.new()
	b.set_meta("surface", surface)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	b.position = pos
	parent.add_child(b)
	return b


func _interact(parent: Node3D, pos: Vector3, size: Vector3, prompt: Variant, action: Callable) -> StaticBody3D:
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


func _seat(parent: Node3D, pos: Vector3, size: Vector3, seat_local: Vector3, exit_local: Vector3, yaw: float, prompt: String, eye := 1.12) -> StaticBody3D:
	var s: StaticBody3D = SeatScript.new()
	s.collision_layer = 4
	s.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	s.add_child(cs)
	s.position = pos
	parent.add_child(s)
	var sn := Node3D.new()
	sn.position = seat_local
	s.add_child(sn)
	var ex := Node3D.new()
	ex.position = exit_local
	s.add_child(ex)
	s.seat_node = sn
	s.exit_node = ex
	s.look_yaw = yaw
	s.sit_prompt = prompt
	s.eye = eye
	return s


func _sfx3d(parent: Node3D, pos: Vector3, stream_path: String, vol := 0.0, size := 3.0, loop := false) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var st: AudioStream = load(stream_path)
	if loop and st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	p.stream = st
	p.volume_db = vol
	p.unit_size = size
	p.max_distance = 60.0
	p.position = pos
	parent.add_child(p)
	return p


func _blob_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 64
	gt.height = 64
	return gt


func _particles(kind: String, amount: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var pm := ParticleProcessMaterial.new()
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _blob_tex()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var quad := QuadMesh.new()
	quad.material = mat
	p.draw_pass_1 = quad
	p.amount = amount
	var ramp := Gradient.new()
	match kind:
		"fire":
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			quad.size = Vector2(0.28, 0.36)
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.12
			pm.gravity = Vector3(0, 1.6, 0)
			pm.initial_velocity_min = 0.05
			pm.initial_velocity_max = 0.25
			pm.scale_min = 0.6
			pm.scale_max = 1.3
			p.lifetime = 0.75
			ramp.set_color(0, Color(1.0, 0.85, 0.45, 1.0) * 3.0)
			ramp.set_color(1, Color(0.9, 0.18, 0.02, 0.0))
			ramp.add_point(0.4, Color(1.0, 0.5, 0.1, 0.9) * 2.0)
		"smoke":
			quad.size = Vector2(0.9, 0.9)
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.2
			pm.gravity = Vector3(0.25, 0.7, 0.1)
			pm.initial_velocity_min = 0.2
			pm.initial_velocity_max = 0.5
			pm.scale_min = 0.8
			pm.scale_max = 2.6
			p.lifetime = 7.0
			ramp.set_color(0, Color(0.55, 0.55, 0.55, 0.0))
			ramp.add_point(0.15, Color(0.6, 0.6, 0.6, 0.35))
			ramp.set_color(ramp.get_point_count() - 1, Color(0.7, 0.7, 0.72, 0.0))
		"steam":
			quad.size = Vector2(0.12, 0.12)
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			pm.gravity = Vector3(0, 0.25, 0)
			pm.initial_velocity_min = 0.05
			pm.initial_velocity_max = 0.12
			pm.scale_min = 0.6
			pm.scale_max = 2.0
			p.lifetime = 2.2
			ramp.set_color(0, Color(1, 1, 1, 0.0))
			ramp.add_point(0.2, Color(1, 1, 1, 0.3))
			ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0.0))
		"spark":
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			quad.size = Vector2(0.03, 0.03)
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.2
			pm.gravity = Vector3(0, 1.2, 0)
			pm.initial_velocity_min = 0.4
			pm.initial_velocity_max = 1.6
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 25.0
			p.lifetime = 1.6
			ramp.set_color(0, Color(1.0, 0.7, 0.3, 1.0) * 4.0)
			ramp.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = ramp
	pm.color_ramp = gt
	p.process_material = pm
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 12, 8))
	return p


# ---------------------------------------------------------------- the mill
func _build_mill() -> void:
	mill = load("res://assets/house/mill.glb").instantiate()
	mill.name = "Mill"
	house.add_child(mill)
	for mi in mill.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		m3.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		var mesh := m3.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null:
				continue
			match mat.resource_name:
				"mill_stone_wall":
					mat.albedo_color = Color(1.0, 0.95, 0.88)
				"mill_plaster":
					mat.albedo_color = Color(1.08, 1.03, 0.96)
				"mill_shutters":
					mat.albedo_color = Color(0.92, 0.36, 0.28)
				"mill_timber":
					mat.albedo_color = Color(0.82, 0.74, 0.64)
				"mill_glass":
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mat.albedo_color = Color(0.72, 0.8, 0.8, 0.14)
					mat.roughness = 0.03
					mat.metallic = 0.0
					mat.metallic_specular = 0.75
					mat.cull_mode = BaseMaterial3D.CULL_DISABLED
					mat.emission_enabled = true
					mat.emission = Color(1.0, 0.62, 0.3)
					mat.emission_energy_multiplier = 0.0
					glass_mat = mat
				"mill_roof_tiles":
					mat.albedo_color = Color(0.9, 0.84, 0.8)
				"mill_dark_wood":
					mat.albedo_color = Color(0.5, 0.4, 0.33)
					mat.roughness = 0.75
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for body in mill.find_children("*", "StaticBody3D", true, false):
		body.set_meta("surface", "wood" if String(body.name).begins_with("Floor") or String(body.name).begins_with("Loft") or String(body.name).begins_with("Stair") else "stone")
	# door
	door_node = _find(mill, "Door")
	if door_node:
		var ab := AnimatableBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.08, 2.12, 0.08)
		cs.shape = bs
		cs.position = Vector3(0.54, 1.06, 0)
		ab.add_child(cs)
		door_node.add_child(ab)
		door_shape = cs
		_interact(door_node, Vector3(0.54, 1.06, 0), Vector3(1.1, 2.1, 0.3),
			func(): return "E  Close the door" if door_open else "E  Open the door", _toggle_door)
	var fv := FogVolume.new()
	fv.size = Vector3(10.2, 9.0, 7.8)
	fv.position = Vector3(0, 4.3, 0)
	var fm := FogMaterial.new()
	fm.density = -1.0
	fv.material = fm
	house.add_child(fv)
	wheel = _find(mill, "WaterWheel")
	_flower_boxes()
	_wheel_splash.call_deferred()
	# lights
	var markers := {"Light_Hearth": [Color(1.0, 0.55, 0.22), 0.0, 9.0], "Light_Lamp_Table": [Color(1.0, 0.72, 0.42), 1.6, 8.0],
		"Light_Lamp_Loft": [Color(1.0, 0.7, 0.4), 1.2, 7.0], "Light_Porch": [Color(1.0, 0.68, 0.38), 0.0, 10.0]}
	for k in markers:
		var mk: Node3D = _find(mill, k)
		if mk == null:
			continue
		var l := OmniLight3D.new()
		l.light_color = markers[k][0]
		l.light_energy = markers[k][1]
		l.omni_range = markers[k][2]
		l.omni_attenuation = 1.2
		l.shadow_enabled = true
		l.shadow_bias = 0.05
		l.light_volumetric_fog_energy = 0.6
		mk.add_child(l)
		lamps[k] = l
	stove_light = lamps.get("Light_Hearth")
	porch_light = lamps.get("Light_Porch")
	# soft daylight bounce inside: SDFGI alone leaves the small rooms (the loft above all) nearly black
	for f in [[Vector3(0, 3.05 + 1.5, 0.2), 6.2, 1.0], [Vector3(0, 1.7, 0.0), 4.8, 0.55]]:
		var fill_l := OmniLight3D.new()
		fill_l.light_color = Color(1.0, 0.9, 0.78)
		fill_l.omni_range = f[1]
		fill_l.omni_attenuation = 0.8
		fill_l.shadow_enabled = false
		fill_l.light_specular = 0.0
		fill_l.light_volumetric_fog_energy = 0.0
		fill_l.position = f[0]
		fill_l.set_meta("k", f[2])
		house.add_child(fill_l)
		fills.append(fill_l)
	var ch: Node3D = _find(mill, "ChimneyTop")
	if ch:
		smoke = _particles("smoke", 40)
		ch.add_child(smoke)


func _toggle_door(_p: Node) -> void:
	if door_busy or door_node == null:
		return
	door_busy = true
	door_open = not door_open
	if door_shape:
		door_shape.set_deferred("disabled", door_open)
	var tw := create_tween()
	tw.tween_property(door_node, "rotation:y", deg_to_rad(98.0) if door_open else 0.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func(): door_busy = false)
	var snd: AudioStream = world.sfx("doorOpen_1" if door_open else "doorClose_1")
	if snd:
		var p := AudioStreamPlayer3D.new()
		p.stream = snd
		p.volume_db = -12.0
		p.unit_size = 3.0
		door_node.add_child(p)
		p.play()
		p.finished.connect(p.queue_free)
	if door_open:
		Game.discover("door")


# ---------------------------------------------------------------- interior
func _furnish() -> void:
	var L := 3.05  # loft floor height
	# hearth: masonry heater against the west wall, facing east
	var heater := _prop("scandinavian_masonry_heater", house, Vector3(-3.95, 0.0, -0.2), 90.0)
	_solid(house, Vector3(-3.95, 1.2, -0.2), Vector3(1.3, 2.4, 1.3), "stone")
	stove_fire = _particles("fire", 26)
	stove_fire.name = "StoveFire"
	stove_fire.visible = false        # a closed cast-iron stove: the fire shows as light round its door
	stove_fire.position = Vector3(-3.25, 0.45, -0.2)
	house.add_child(stove_fire)
	var sparks := _particles("spark", 10)
	sparks.position = Vector3(-3.25, 0.5, -0.2)
	sparks.name = "StoveSparks"
	sparks.visible = false
	_stove_door_glow()
	house.add_child(sparks)
	stove_fire.set_meta("sparks", sparks)
	stove_audio = _sfx3d(house, Vector3(-3.3, 0.6, -0.2), "res://assets/audio/amb/fire.ogg", -80.0, 2.5, true)
	_interact(house, Vector3(-3.25, 0.7, -0.2), Vector3(0.6, 1.0, 1.0),
		func(): return "E  Let the fire burn down" if stove_lit else "E  Light the stove", _toggle_stove)
	# rug, rocking chair, firewood, basket
	var rug := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.4, 1.7)
	rug.mesh = pm
	rug.material_override = _rug_material()
	rug.position = Vector3(-1.9, 0.006, 0.0)
	house.add_child(rug)
	rock_chair = _prop("Rockingchair_01", house, Vector3(-1.75, 0.0, 0.55), -110.0)
	var s := _seat(house, Vector3(-1.75, 0.5, 0.55), Vector3(0.8, 1.0, 0.8), Vector3(0, -0.45, 0), Vector3(0.9, -0.45, 0.4), deg_to_rad(80.0), "Sit in the rocking chair", 1.08)
	s.on_sit = func(_p): Game.discover("rock")
	s.process_fn = func(pl, dt):
		rock_t += dt
		rock_chair.rotation.z = sin(rock_t * 1.6) * 0.07
		pl.head.position.y = 1.08 + sin(rock_t * 1.6) * 0.04
	s.on_stand = func(_p): rock_chair.rotation.z = 0.0
	for i in 12:
		var lg: Node3D = load("res://assets/props_custom/logs.glb").instantiate()
		for c in lg.get_children():
			if not String(c.name).begins_with("Firewood"):
				c.queue_free()
		lg.position = Vector3(-4.2, 0.08 + (i / 4) * 0.15, 1.05 + (i % 4) * 0.17)
		lg.rotation.y = deg_to_rad(randf_range(-6, 6))
		house.add_child(lg)
	_prop("wicker_basket_01", house, Vector3(-3.0, 0.0, 1.5), 20.0, 1.4)
	# table with tea set, oil lamp, stools
	_prop("round_wooden_table_01", house, Vector3(2.35, 0.0, 1.95), 0.0, 0.8)
	_solid(house, Vector3(2.35, 0.4, 1.95), Vector3(1.1, 0.8, 1.1))
	_prop("wooden_stool_01", house, Vector3(1.45, 0.0, 2.45), 30.0)
	_prop("wooden_stool_01", house, Vector3(3.25, 0.0, 1.35), -20.0)
	_prop("tea_set_01", house, Vector3(2.2, 0.81, 2.0), 15.0)
	_prop("wooden_bowl_01", house, Vector3(2.45, 0.81, 1.55), 0.0)
	_prop("vintage_oil_lamp", house, Vector3(2.75, 0.81, 2.3), 0.0, 0.6)
	var lamp: OmniLight3D = lamps.get("Light_Lamp_Table")
	if lamp:
		lamp.get_parent().position = Vector3(2.75, 1.15, 2.3)
	_interact(house, Vector3(2.75, 1.0, 2.3), Vector3(0.3, 0.5, 0.3),
		func(): return "E  Put out the lamp" if lamps["Light_Lamp_Table"].light_energy > 0.1 else "E  Light the lamp",
		func(_p): _toggle_lamp("Light_Lamp_Table"))
	tea_steam = _particles("steam", 14)
	tea_steam.position = Vector3(2.05, 1.0, 2.0)
	house.add_child(tea_steam)
	_interact(house, Vector3(2.2, 0.9, 2.0), Vector3(0.9, 0.3, 0.5), "E  Make a pot of tea", _make_tea)
	# shelves, clock, spinning wheel, plant
	_fill_bookshelf(_prop("wooden_bookshelf_worn", house, Vector3(4.2, 0.0, -2.3), -90.0), 11)
	_solid(house, Vector3(4.2, 1.0, -2.3), Vector3(0.6, 2.0, 1.4))
	var clock := _prop("wall_clock", house, Vector3(3.55, 2.05, -3.33), 0.0, 1.0)
	clock_audio = _sfx3d(house, Vector3(3.55, 2.05, -3.2), "res://assets/audio/sfx/metalLatch.ogg", -22.0, 1.2)
	_prop("spinning_wheel_01", house, Vector3(3.7, 0.0, 0.95), -90.0)
	_prop("potted_plant_02", house, Vector3(1.25, 0.0, 3.05), 0.0, 0.8)
	_prop("planter_pot_clay", house, Vector3(-4.35, 1.0, -1.65), 0.0)
	# loft: day bed under the dormer, lamp on a stool, pillows, basket
	var bed := _prop("vintage_day_bed", house, Vector3(0.0, L, 2.85), 180.0)
	_solid(house, Vector3(0.0, L + 0.25, 2.85), Vector3(2.0, 0.5, 0.85))
	var pil := _prop("throw_pillows_01", house, Vector3(-0.45, L + 0.62, 2.95), 180.0, 0.8)
	var bs := _seat(house, Vector3(0.0, L + 0.45, 2.85), Vector3(2.0, 0.6, 0.9), Vector3(0, 0.1, 0), Vector3(0, -0.4, -1.0), 0.0, "Lie down and sleep", 0.75)
	bs.sit_prompt = "Sleep until " + "morning"
	bs.on_sit = func(pl): _sleep(pl, bs)
	_prop("wooden_stool_01", house, Vector3(-3.4, L, 1.6), 0.0)
	_prop("vintage_oil_lamp", house, Vector3(-3.4, L + 0.44, 1.6), 0.0, 0.55)
	var ll: OmniLight3D = lamps.get("Light_Lamp_Loft")
	if ll:
		ll.get_parent().position = Vector3(-3.4, L + 0.75, 1.6)
	_interact(house, Vector3(-3.4, L + 0.6, 1.6), Vector3(0.3, 0.4, 0.3),
		func(): return "E  Put out the lamp" if lamps["Light_Lamp_Loft"].light_energy > 0.1 else "E  Light the lamp",
		func(_p): _toggle_lamp("Light_Lamp_Loft"))
	_fill_bookshelf(_prop("wooden_bookshelf_worn", house, Vector3(-3.9, L, -1.2), 90.0, 0.85), 23)
	_prop("wicker_basket_01", house, Vector3(1.4, L, 2.9), 0.0, 1.3)


func _rug_material() -> StandardMaterial3D:
	var img := Image.create(256, 192, false, Image.FORMAT_RGBA8)
	var base := Color(0.55, 0.16, 0.12)
	for y in 192:
		for x in 256:
			var bx: int = mini(mini(x, 255 - x), mini(y, 191 - y))
			var c := base
			if bx < 10:
				c = Color(0.22, 0.12, 0.1)
			elif bx < 16:
				c = Color(0.85, 0.7, 0.42)
			elif bx < 28:
				c = Color(0.18, 0.28, 0.36)
			else:
				var dx := absf(x - 128.0) / 100.0
				var dy := absf(y - 96.0) / 68.0
				var d := dx + dy
				if fmod(d * 6.0, 1.0) < 0.18:
					c = Color(0.88, 0.72, 0.45)
				elif fmod(d * 6.0, 1.0) < 0.35:
					c = Color(0.2, 0.3, 0.38)
			var n := (sin(x * 1.7) * sin(y * 2.3)) * 0.04
			img.set_pixel(x, y, Color(c.r + n, c.g + n, c.b + n))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.95
	return m


func _toggle_stove(_p: Node) -> void:
	stove_lit = not stove_lit
	stove_fire.emitting = stove_lit
	(stove_fire.get_meta("sparks") as GPUParticles3D).emitting = stove_lit
	smoke.emitting = stove_lit
	if stove_lit:
		stove_audio.volume_db = -6.0
		stove_audio.play()
		Game.discover("stove")
		Game.say("The fire catches and the room warms up")
	else:
		stove_audio.stop()


func _toggle_lamp(key: String) -> void:
	var l: OmniLight3D = lamps[key]
	l.light_energy = 0.0 if l.light_energy > 0.1 else 1.6
	var snd: AudioStream = world.sfx("metalLatch")
	if snd:
		var p := AudioStreamPlayer3D.new()
		p.stream = snd
		p.volume_db = -12.0
		l.add_child(p)
		p.play()
		p.finished.connect(p.queue_free)


func _make_tea(_p: Node) -> void:
	tea_steam.emitting = true
	get_tree().create_timer(40.0).timeout.connect(func(): tea_steam.emitting = false)
	var snd: AudioStream = world.sfx("metalPot1")
	if snd:
		var p := AudioStreamPlayer3D.new()
		p.stream = snd
		p.volume_db = -15.0
		p.unit_size = 3.0
		p.position = Vector3(2.2, 1.0, 2.0)
		house.add_child(p)
		p.play()
		p.finished.connect(p.queue_free)
	Game.discover("tea")
	Game.say("You pour a cup of tea. It smells of honey and pine")


func _sleep(pl: Node, bed_seat: StaticBody3D) -> void:
	var hud: CanvasLayer = world.hud
	var fade := ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(fade)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 1.4)
	tw.tween_callback(func():
		Game.time_of_day = 7.0 if (Game.time_of_day > 16.0 or Game.time_of_day < 5.0) else 20.5
		Game.discover("sleep"))
	tw.tween_interval(1.2)
	tw.tween_property(fade, "color:a", 0.0, 1.6)
	tw.tween_callback(func():
		fade.queue_free()
		bed_seat.stand_up(pl))


# ---------------------------------------------------------------- yard
func _yard() -> void:
	var ground := func(p: Vector3) -> Vector3:
		var g: Vector3 = house.to_global(p)
		g.y = world.terrain.height(g.x, g.z)
		return house.to_local(g)
	var bench := _prop("painted_wooden_bench", house, ground.call(Vector3(-2.2, 0, 4.55)), 180.0)
	var bseat := _seat(house, ground.call(Vector3(-2.2, 0, 4.55)) + Vector3(0, 0.5, 0), Vector3(1.2, 0.9, 0.6), Vector3(0, -0.45, 0.05), Vector3(0, -0.45, 0.9), 0.0, "Sit on the bench", 1.1)
	_prop("watering_can_metal_01", house, ground.call(Vector3(-1.2, 0, 4.4)), 40.0)
	_prop("planter_pot_clay", house, ground.call(Vector3(1.25, 0, 4.4)), 0.0, 1.4)
	_prop("planter_pot_clay", house, ground.call(Vector3(1.6, 0, 4.6)), 0.0, 1.0)
	_prop("wooden_barrels_01", house, ground.call(Vector3(-7.6, 0, 3.6)), 70.0, 0.85)
	_prop("wooden_crate_01", house, ground.call(Vector3(2.4, 0, 5.4)), 15.0, 1.3)
	_prop("wooden_crate_01", house, ground.call(Vector3(2.5, 0, 5.4)) + Vector3(0, 0.45, 0), -10.0, 1.1)
	var lan := _prop("wooden_lantern_01", house, Vector3(0.95, 2.05, 4.75), 0.0, 1.2)
	if porch_light:
		porch_light.get_parent().position = Vector3(0.95, 2.25, 4.75)
	# firewood pile outside the west wall, chopping block and axe
	for i in 24:
		var lg: Node3D = load("res://assets/props_custom/logs.glb").instantiate()
		for c in lg.get_children():
			if not String(c.name).begins_with("Firewood"):
				c.queue_free()
		var row := i % 8
		var layer := i / 8
		var base: Vector3 = ground.call(Vector3(-5.75, 0, -3.0 + row * 0.18))
		lg.position = base + Vector3(randf_range(-0.03, 0.03), 0.08 + layer * 0.15, 0)
		lg.rotation.y = PI * 0.5 + randf_range(-0.08, 0.08)
		house.add_child(lg)
	var stump := load("res://assets/nature/tree_stump_01.glb").instantiate() as Node3D
	stump.position = ground.call(Vector3(-7.4, 0, -1.6))
	stump.scale = Vector3.ONE * 0.45
	house.add_child(stump)
	var axe := _prop("wooden_axe", house, ground.call(Vector3(-7.4, 0, -1.6)) + Vector3(0, 0.38, 0), 30.0)
	axe.rotation.z = 0.35


# ---------------------------------------------------------------- dock, boat, fish feeding spot
func _dock_and_boat() -> void:
	var dock: Node3D = load("res://assets/props_custom/dock.glb").instantiate()
	dock.position = Vector3(0.0, -0.2, 5.05)
	house.add_child(dock)
	for body in dock.find_children("*", "StaticBody3D", true, false):
		body.set_meta("surface", "wood")
	# smooth ramp from the dock up the porch steps to the door
	var ramp := StaticBody3D.new()
	ramp.set_meta("surface", "stone")
	var rcs := CollisionShape3D.new()
	var rbox := BoxShape3D.new()
	rbox.size = Vector3(2.0, 0.1, 2.3)
	rcs.shape = rbox
	ramp.add_child(rcs)
	ramp.position = Vector3(0.0, -0.12, 4.85)
	ramp.rotation.x = atan2(0.14, 2.3)
	house.add_child(ramp)
	var dock_end := Vector3(0.0, -0.13, 5.05 + 12.6)
	_interact(house, dock_end + Vector3(0, 0.5, 0.2), Vector3(1.6, 1.0, 0.6), "E  Throw crumbs to the fish", func(_p):
		if world.has_node("Life"):
			world.get_node("Life").feed_fish(house.to_global(dock_end + Vector3(0, -0.2, 1.6)))
		Game.discover("fish"))
	var dl := _prop("wooden_lantern_01", dock, Vector3(1.15, 0.55, 12.8), 0.0, 1.1)
	var dlight := OmniLight3D.new()
	dlight.light_color = Color(1.0, 0.68, 0.38)
	dlight.omni_range = 8.0
	dlight.light_energy = 0.0
	dlight.position = Vector3(1.15, 0.85, 12.8)
	dock.add_child(dlight)
	lamps["Dock"] = dlight
	_prop("wooden_bucket_01", dock, Vector3(-0.6, 0.07, 3.2), 0.0)
	# rowboat moored beside the dock
	boat = load("res://assets/props_custom/rowboat.glb").instantiate()
	boat.name = "Rowboat"
	add_child(boat)
	var moor: Vector3 = house.to_global(Vector3(2.65, 0, 15.6))
	moor.y = water_y - 0.12
	boat.global_position = moor
	boat.rotation.y = -PI * 0.5
	boat_home = boat.global_transform
	for n in ["Oar_L", "Oar_R"]:
		var o := _find(boat, n)
		if o:
			oars.append(o)
	boat_seat = _seat(boat, Vector3(0.05, 0.45, 0.0), Vector3(1.0, 0.8, 1.2), Vector3(0.05, -0.27, 0.0), Vector3(0, 0, 0), 0.0, "Take the rowboat out", 0.95)
	boat_seat.stand_text = "E  Get out"
	boat_seat.on_sit = func(_p):
		Game.discover("boat")
		Game.say("W / S to row, A / D to turn. Come back to the dock to get out")
	boat_seat.process_fn = _row
	boat_seat.can_stand = func(): return _near_dock()
	boat_seat.on_stand = func(_p): boat_vel = Vector2.ZERO
	boat_seat.exit_node.top_level = true


func _near_dock() -> bool:
	var dock_line := house.to_global(Vector3(0, 0, 12.0))
	var d := Vector2(boat.global_position.x - dock_line.x, boat.global_position.z - dock_line.z)
	if absf(d.x) < 4.0 and absf(d.y) < 6.0:
		var exit := house.to_global(Vector3(0.0, -0.1, clampf(house.to_local(boat.global_position).z, 6.0, 17.5)))
		exit.y = house.global_position.y - 0.1
		boat_seat.exit_node.global_position = exit
		return true
	Game.say("Row back to the dock to get out")
	return false


func _row(pl: Node, dt: float) -> void:
	var fwd := Input.get_axis("move_back", "move_forward")
	var turn := Input.get_axis("move_right", "move_left")
	var basis := boat.global_transform.basis
	var heading := Vector2(basis.x.x, basis.x.z)      # the boat's bow points along local +X
	boat_vel = boat_vel.lerp(heading * fwd * 2.4, 1.0 - exp(-1.2 * dt))
	boat_yaw_vel = lerpf(boat_yaw_vel, turn * 0.9, 1.0 - exp(-2.0 * dt))
	var p := boat.global_position + Vector3(boat_vel.x, 0, boat_vel.y) * dt
	# keep the boat on the pond
	var wh: float = world.terrain.water_height(p.x, p.z)
	var bed: float = world.terrain.height(p.x, p.z)
	if absf(wh - water_y) < 0.05 and bed < water_y - 0.18:
		boat.global_position = Vector3(p.x, water_y - 0.12 + sin(t * 1.3) * 0.02, p.z)
	else:
		boat_vel *= -0.3
	boat.rotate_y(boat_yaw_vel * dt)
	boat_seat.look_yaw = boat.rotation.y - PI * 0.5
	row_phase += dt * (absf(fwd) * 4.0 + absf(turn) * 2.5)
	for i in oars.size():
		var o: Node3D = oars[i]
		var s := -1.0 if i == 0 else 1.0
		o.rotation = Vector3(0, 0, 0)
		if absf(fwd) + absf(turn) > 0.05:
			o.rotation.z = -s * (sin(row_phase) * 0.55)
			o.rotation.x = s * (0.25 + cos(row_phase) * 0.18)
	if absf(fwd) > 0.1 and fmod(row_phase, TAU) < 0.08 and world.has_node("Life"):
		world.get_node("Life").ripple(boat.global_position)


# ---------------------------------------------------------------- bridges
func _bridges() -> void:
	var br: Node3D = load("res://assets/props_custom/footbridge.glb").instantiate()
	add_child(br)
	var a := Vector3(-28.5, 0, 64.5)
	var b := Vector3(-36.5, 0, 71.5)
	var mid := (a + b) * 0.5
	mid.y = maxf(world.terrain.height(a.x, a.z), world.terrain.height(b.x, b.z)) - 0.15
	br.position = mid
	var d := b - a
	br.rotation.y = atan2(-d.z, d.x)
	for body in br.find_children("*", "StaticBody3D", true, false):
		body.set_meta("surface", "wood")
	# plank bridge over the mill race on the path to the campfire
	var pb: Node3D = load("res://assets/props_custom/plank_bridge.glb").instantiate()
	add_child(pb)
	var pp := Vector3(19.0, 0, 20.4)
	pp.y = maxf(world.terrain.height(17.2, 20.4), world.terrain.height(20.8, 20.4)) - 0.02
	pb.position = pp
	pb.rotation.y = 0.0
	for body in pb.find_children("*", "StaticBody3D", true, false):
		body.set_meta("surface", "wood")


# ---------------------------------------------------------------- campfire by the pond
func _campfire() -> void:
	var c: Dictionary = world.data["campfire"]
	var root := Node3D.new()
	root.name = "Campfire"
	root.position = Vector3(c["x"], world.terrain.height(c["x"], c["z"]), c["z"])
	add_child(root)
	_prop("stone_fire_pit", root, Vector3(0, 0.12, 0), 0.0)
	camp_fire = _particles("fire", 60)
	camp_fire.scale = Vector3.ONE * 2.0
	camp_fire.position = Vector3(0, 0.2, 0)
	root.add_child(camp_fire)
	var sp := _particles("spark", 24)
	sp.position = Vector3(0, 0.3, 0)
	root.add_child(sp)
	camp_fire.set_meta("sparks", sp)
	camp_smoke = _particles("smoke", 30)
	camp_smoke.position = Vector3(0, 1.0, 0)
	root.add_child(camp_smoke)
	camp_light = OmniLight3D.new()
	camp_light.light_color = Color(1.0, 0.55, 0.22)
	camp_light.omni_range = 14.0
	camp_light.light_energy = 0.0
	camp_light.shadow_enabled = true
	camp_light.position = Vector3(0, 0.9, 0)
	root.add_child(camp_light)
	camp_audio = _sfx3d(root, Vector3(0, 0.4, 0), "res://assets/audio/amb/fire.ogg", -80.0, 4.0, true)
	_interact(root, Vector3(0, 0.4, 0), Vector3(1.4, 0.8, 1.4),
		func(): return "E  Put out the campfire" if camp_lit else "E  Light the campfire", _toggle_campfire)
	for k in 3:
		var ang := k * TAU / 3.0 + 0.4
		var lg: Node3D = load("res://assets/props_custom/logs.glb").instantiate()
		for ch in lg.get_children():
			if not String(ch.name).begins_with("LogSeat"):
				ch.queue_free()
		var pos := Vector3(cos(ang) * 2.4, 0, sin(ang) * 2.4)
		pos.y = world.terrain.height(root.position.x + pos.x, root.position.z + pos.z) - root.position.y + 0.18
		lg.position = pos
		lg.rotation.y = -ang + PI * 0.5
		root.add_child(lg)
		var face := ang + PI          # sit facing the fire
		var s := _seat(root, pos + Vector3(0, 0.35, 0), Vector3(2.2, 0.6, 0.6), Vector3(0, -0.15, 0), Vector3(cos(ang) * 0.9, -0.3, sin(ang) * 0.9), 0.0, "Sit by the fire", 1.0)
		s.look_yaw = atan2(-cos(face), -sin(face))
		_solid(root, pos, Vector3(2.4, 0.4, 0.5)).rotation.y = -ang + PI * 0.5


func _toggle_campfire(_p: Node) -> void:
	camp_lit = not camp_lit
	camp_fire.emitting = camp_lit
	(camp_fire.get_meta("sparks") as GPUParticles3D).emitting = camp_lit
	camp_smoke.emitting = camp_lit
	if camp_lit:
		camp_audio.volume_db = -3.0
		camp_audio.play()
		Game.discover("campfire")
	else:
		camp_audio.stop()


# ---------------------------------------------------------------- swing on the lone meadow tree
func _swing() -> void:
	var lt: Dictionary = world.data["lone_tree"]
	var base := Vector3(lt["x"] + 2.2, 0, lt["z"] + 0.5)
	base.y = world.terrain.height(base.x, base.z)
	swing_pivot = Node3D.new()
	swing_pivot.position = base + Vector3(0, 5.2, 0)
	add_child(swing_pivot)
	var rope_mat := StandardMaterial3D.new()
	rope_mat.albedo_color = Color(0.62, 0.52, 0.36)
	rope_mat.roughness = 0.95
	for sx in [-0.32, 0.32]:
		var r := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.018
		cm.bottom_radius = 0.018
		cm.height = 4.7
		r.mesh = cm
		r.material_override = rope_mat
		r.position = Vector3(sx, -2.35, 0)
		swing_pivot.add_child(r)
	var seat_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.8, 0.05, 0.32)
	seat_mesh.mesh = bm
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = load("res://assets/trees/tex/bark_birch_albedo.jpg")
	wood.albedo_color = Color(0.7, 0.55, 0.4)
	seat_mesh.material_override = wood
	seat_mesh.position = Vector3(0, -4.7, 0)
	swing_pivot.add_child(seat_mesh)
	# a branch to hang from
	var branch := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 0.09
	bc.bottom_radius = 0.14
	bc.height = 3.4
	branch.mesh = bc
	var bark := StandardMaterial3D.new()
	bark.albedo_texture = load("res://assets/trees/tex/bark_birch_albedo.jpg")
	bark.normal_enabled = true
	bark.normal_texture = load("res://assets/trees/tex/bark_birch_normal.jpg")
	branch.material_override = bark
	branch.position = Vector3(lt["x"] + 1.2, base.y + 5.25, lt["z"] + 0.5)
	branch.rotation.z = deg_to_rad(80.0)
	add_child(branch)
	var s := _seat(swing_pivot, Vector3(0, -4.45, 0), Vector3(0.9, 0.6, 0.6), Vector3(0, -0.6, 0), Vector3(0, -0.5, 0.9), 0.0, "Sit on the swing", 1.05)
	s.look_yaw = 0.0
	s.on_sit = func(_p):
		Game.discover("swing")
		swing_amp = 0.12
	s.process_fn = func(_pl, dt):
		if Input.is_action_pressed("move_forward"):
			swing_amp = minf(swing_amp + dt * 0.18, 0.55)
		else:
			swing_amp = maxf(swing_amp - dt * 0.05, 0.05)
	s.on_stand = func(_p): swing_amp = 0.0
	s.stand_text = "E  Hop off   ·   hold W to swing higher"


# ---------------------------------------------------------------- per-frame
func _process(delta: float) -> void:
	t += delta
	if wheel:
		var rain: float = world.envc.rain if world.envc else 0.0
		wheel.rotate_object_local(Vector3.RIGHT, -delta * (0.55 + rain * 0.35))
	var fl := 0.82 + 0.1 * sin(t * 11.0) + 0.08 * sin(t * 23.0 + 1.3)
	if stove_light:
		stove_light.light_energy = (2.4 * fl) if stove_lit else 0.0
	if stove_glow:
		stove_glow.albedo_color = Color(1.0, 0.45, 0.14) * (1.15 * fl) if stove_lit else Color(0, 0, 0)
	if camp_light:
		camp_light.light_energy = (3.2 * fl) if camp_lit else 0.0
	var night := Game.is_night() or Game.time_of_day > 19.3 or Game.time_of_day < 6.3
	if porch_light:
		porch_light.light_energy = lerpf(porch_light.light_energy, 1.4 if night else 0.0, delta)
	if lamps.has("Dock"):
		lamps["Dock"].light_energy = lerpf(lamps["Dock"].light_energy, 1.2 if night else 0.0, delta)
	if swing_pivot:
		swing_t += delta
		swing_pivot.rotation.x = sin(swing_t * 1.45) * swing_amp
	# grandfather clock tick
	clock_t += delta
	if clock_t > 1.0 and clock_audio:
		clock_t = 0.0
		if Game.player and Game.player.global_position.distance_to(clock_audio.global_position) < 14.0:
			clock_audio.pitch_scale = 1.6 if int(t) % 2 == 0 else 1.45
			clock_audio.play()
	# indoors?  (fog off inside, rain-on-the-roof discovery)
	var inside := false
	if Game.player:
		var lp: Vector3 = house.to_local(Game.player.global_position)
		inside = absf(lp.x) < 4.6 and absf(lp.z) < 3.45 and lp.y > -0.5 and lp.y < 8.0
		if inside and Game.weather == "rain":
			Game.discover("rain")
	indoor_amount = move_toward(indoor_amount, 1.0 if inside else 0.0, delta * 1.5)
	var dayf: float = world.envc.day if world.envc else 1.0
	var ovc: float = world.envc.overcast if world.envc else 0.0
	for fill in fills:
		(fill as OmniLight3D).light_energy = (0.05 + 0.5 * dayf * (1.0 - ovc * 0.35)) * float(fill.get_meta("k"))
	# lamp-lit windows glow warm from outside after dusk
	if glass_mat:
		var lit := 0.6 if stove_lit else 0.0
		for k in ["Light_Lamp_Table", "Light_Lamp_Loft"]:
			if lamps.has(k) and (lamps[k] as OmniLight3D).light_energy > 0.1:
				lit += 0.4
		glass_mat.emission_energy_multiplier = minf(lit, 1.0) * (1.0 - dayf) * 2.4 * (1.0 - indoor_amount * 0.85)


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
	mat.vertex_color_is_srgb = true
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
			var wob := 0.75 + 0.25 * sin(u * 23.0 + v * 7.0) * sin(v * 17.0 + 1.3)  # uneven gaps
			var g := (exp(-edge / 2.4) * 0.55 + exp(-seam / 1.8) * 0.38) * wob
			g += exp(-pow((1.0 - v) * h / 5.0, 2.0)) * 0.35                       # warmer under the door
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
	q.size = Vector2(0.31, 0.36)
	var mi := MeshInstance3D.new()
	mi.name = "StoveDoorGlow"
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(-3.497, 0.594, -0.184)       # 7 mm proud of the door plate (measured from the mesh)
	mi.rotation.y = PI * 0.5
	house.add_child(mi)


## Spray and drips where the wheel's paddles slap into the race.
func _wheel_splash() -> void:
	if wheel == null:
		return
	var base: Vector3 = wheel.global_position
	var wy: float = world.terrain.water_height(base.x, base.z)
	if wy < -50.0:
		wy = base.y - 2.2
	for k in 2:
		var p := GPUParticles3D.new()
		p.name = "WheelSplash%d" % k
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(0.32, 0.04, 0.9) if k == 0 else Vector3(0.4, 0.05, 1.1)
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 38.0 if k == 0 else 70.0
		pm.initial_velocity_min = 1.2 if k == 0 else 0.15
		pm.initial_velocity_max = 2.6 if k == 0 else 0.45
		pm.gravity = Vector3(0, -9.0, 0) if k == 0 else Vector3(0, 0.25, 0)
		pm.scale_min = 0.5
		pm.scale_max = 1.2
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 0.75) if k == 0 else Color(1, 1, 1, 0.22))
		ramp.set_color(1, Color(1, 1, 1, 0.0))
		var rt := GradientTexture1D.new()
		rt.gradient = ramp
		pm.color_ramp = rt
		p.process_material = pm
		var mat := StandardMaterial3D.new()
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = _blob_tex()
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.92, 0.95, 0.95)
		var q := QuadMesh.new()
		q.size = Vector2(0.07, 0.07) if k == 0 else Vector2(0.55, 0.45)
		q.material = mat
		p.draw_pass_1 = q
		p.amount = 90 if k == 0 else 26
		p.lifetime = 0.55 if k == 0 else 1.6
		p.local_coords = false
		p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 4, 6))
		add_child(p)
		p.global_position = Vector3(base.x, wy + 0.04, base.z)
		p.emitting = true
