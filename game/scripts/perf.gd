extends Node
## Performance probe (run with -- --perf): measures FPS at a busy view while toggling features.

var world: Node
var env: Environment
var lines: PackedStringArray = []


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	while Game.world == null or not Game.world.get("ready_done"):
		await get_tree().process_frame
	world = Game.world
	env = world.envc.env
	world.water.refresh_enabled = false
	world.place_camera({"x": 10, "z": 66, "h": 2.2, "yaw": -2, "pitch": 3})
	await _settle()
	await _measure("baseline")
	await _toggle("sdfgi off", func(on): env.sdfgi_enabled = not on)
	await _toggle("volumetric fog off", func(on): env.volumetric_fog_enabled = not on)
	await _toggle("ssr off", func(on): env.ssr_enabled = not on)
	await _toggle("ssil off", func(on): env.ssil_enabled = not on)
	await _toggle("ssao off", func(on): env.ssao_enabled = not on)
	await _toggle("glow off", func(on): env.glow_enabled = not on)
	var sun: DirectionalLight3D = world.envc.sun
	await _toggle("sun shadows off", func(on): sun.shadow_enabled = not on)
	await _toggle("sun shadow 120m 2 splits", func(on):
		sun.directional_shadow_max_distance = 120.0 if on else 260.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if on else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	var veg: Node3D = world.get_node("Vegetation")
	await _toggle("all vegetation hidden", func(on): veg.visible = not on)
	await _toggle("grass hidden", func(on): _set_grass(veg, not on))
	await _toggle("water hidden", func(on): world.water.visible = not on)
	await _toggle("terrain hidden", func(on): world.terrain.visible = not on)
	await _toggle("taa off", func(on): get_viewport().use_taa = not on)
	var f := FileAccess.open("user://perf.log", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	print("PERF DONE\n" + "\n".join(lines))
	get_tree().quit()


func _set_grass(veg: Node3D, vis: bool) -> void:
	for c in veg.get_children():
		if c is MultiMeshInstance3D and (c as MultiMeshInstance3D).material_override is ShaderMaterial:
			c.visible = vis


func _settle() -> void:
	for i in 120:
		await get_tree().process_frame


func _measure(label: String) -> void:
	await get_tree().create_timer(1.5).timeout
	var acc := 0.0
	var n := 8
	for i in n:
		await get_tree().create_timer(0.25).timeout
		acc += Engine.get_frames_per_second()
	var fps := acc / n
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	var line := "%-28s %6.1f fps   gpu %.2f ms" % [label, fps, gpu]
	lines.append(line)
	print("[perf] ", line)


func _toggle(label: String, fn: Callable) -> void:
	fn.call(true)
	await _measure(label)
	fn.call(false)
	await get_tree().create_timer(0.5).timeout
