extends Node3D
## Builds Wisp Hollow at startup and runs the ambience.

const TerrainScript := preload("res://scripts/terrain.gd")
const WaterScript := preload("res://scripts/water.gd")
const EnvScript := preload("res://scripts/environment.gd")
const PlayerScript := preload("res://scripts/player.gd")
const HudScript := preload("res://scripts/hud.gd")

var data: Dictionary
var terrain: Node3D
var water: Node3D
var envc: Node3D
var player: CharacterBody3D
var hud: CanvasLayer
var control_image: Image
var _sfx := {}
var amb_day: AudioStreamPlayer
var amb_night: AudioStreamPlayer
var amb_rain: AudioStreamPlayer
var indoors := 0.0
var ready_done := false


func _ready() -> void:
	Game.world = self
	hud = HudScript.new()
	add_child(hud)
	await get_tree().process_frame
	await get_tree().process_frame
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var ctrl_tex: Texture2D = load("res://data/control.png")
	control_image = ctrl_tex.get_image()
	if control_image.is_compressed():
		control_image.decompress()

	hud.set_loading("Raising the hills…")
	await get_tree().process_frame
	envc = EnvScript.new()
	envc.name = "Environment"
	add_child(envc)
	terrain = TerrainScript.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.load_data("res://data")
	terrain.build(_terrain_material(ctrl_tex))

	hud.set_loading("Filling the river…")
	await get_tree().process_frame
	water = WaterScript.new()
	water.name = "Water"
	add_child(water)
	water.build(terrain, data)

	hud.set_loading("Planting the forest…")
	await get_tree().process_frame
	var extra := ["res://scripts/vegetation.gd", "res://scripts/props.gd", "res://scripts/life.gd"]
	for path in extra:
		if ResourceLoader.exists(path):
			var n: Node3D = load(path).new()
			n.name = path.get_file().get_basename().capitalize()
			add_child(n)
			if n.has_method("build"):
				await n.build(self)

	_spawn_player()
	_setup_ambience()
	water.refresh_enabled = true
	ready_done = true
	hud.set_loading("")
	await get_tree().create_timer(0.6).timeout
	hud.hide_loading()


func _terrain_material(ctrl_tex: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terrain.gdshader")
	m.set_shader_parameter("control_map", ctrl_tex)
	var layers := {"grass": "leafy_grass", "forest": "forest_leaves_04", "path": "rocky_trail",
		"pebble": "ganges_river_pebbles", "rock": "rock_face_03", "moss": "mossy_rock"}
	for k in layers:
		m.set_shader_parameter(k + "_ah", load("res://assets/terrain/%s_ah.png" % layers[k]))
		m.set_shader_parameter(k + "_nr", load("res://assets/terrain/%s_nr.png" % layers[k]))
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.01
	n.fractal_octaves = 4
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.noise = n
	nt.generate_mipmaps = true
	m.set_shader_parameter("macro_noise", nt)
	m.set_shader_parameter("grass_tint", Color(0.6, 0.78, 0.44))
	return m


func _spawn_player() -> void:
	player = PlayerScript.new()
	player.name = "Player"
	add_child(player)
	Game.player = player
	player.prompt_changed.connect(hud.set_prompt)
	var s: Dictionary = data["start"]
	var pos := Vector3(s["x"], 0, s["z"])
	pos.y = terrain.height(pos.x, pos.z) + 0.05
	player.global_position = pos
	var mill := Vector3(data["house"]["x"], 0, data["house"]["z"])
	var d := mill - pos
	player.set_look(atan2(-d.x, -d.z), -0.04)
	var ov := Game.camera_override()
	if ov != "":
		var p := ov.split(",")
		var x := float(p[0])
		var z := float(p[1])
		var above := float(p[2])
		player.set_physics_process(false)
		player.global_position = Vector3(x, terrain.height(x, z) + above - PlayerScript.EYE, z)
		player.set_look(deg_to_rad(float(p[3])), deg_to_rad(float(p[4])))


## Debug camera placement for screenshot lists: x, z, h (above ground or absolute y), yaw, pitch.
func place_camera(s: Dictionary) -> void:
	player.set_physics_process(false)
	var x := float(s["x"])
	var z := float(s["z"])
	var y: float = float(s["y"]) if s.has("y") else float(terrain.height(x, z)) + float(s.get("h", 1.7))
	player.global_position = Vector3(x, y - PlayerScript.EYE, z)
	player.set_look(deg_to_rad(float(s.get("yaw", 0.0))), deg_to_rad(float(s.get("pitch", 0.0))))
	if s.has("act"):
		for a in s["act"]:
			var n: Node = get_node_or_null("Props")
			if n and n.has_method(a):
				n.call(a, player)


func sfx(name_: String) -> AudioStream:
	if not _sfx.has(name_):
		var p := "res://assets/audio/sfx/%s.ogg" % name_
		_sfx[name_] = load(p) if ResourceLoader.exists(p) else null
	return _sfx[name_]


func _loop_player(path: String, vol: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var st: AudioStreamOggVorbis = load(path)
	st.loop = true
	p.stream = st
	p.volume_db = vol
	p.autoplay = true
	add_child(p)
	return p


func emitter(path: String, pos: Vector3, vol: float, size: float, max_dist: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	var st: AudioStreamOggVorbis = load(path)
	st.loop = true
	p.stream = st
	p.volume_db = vol
	p.unit_size = size
	p.max_distance = max_dist
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.autoplay = true
	p.position = pos
	add_child(p)
	return p


func _setup_ambience() -> void:
	amb_day = _loop_player("res://assets/audio/amb/day_birds.ogg", -12.0)
	amb_night = _loop_player("res://assets/audio/amb/night_crickets.ogg", -80.0)
	amb_rain = _loop_player("res://assets/audio/amb/rain.ogg", -80.0)
	# water voices along the rivers
	for key in ["river", "outflow"]:
		var pts: Array = data[key]["points"]
		for i in range(0, pts.size(), 7):
			var y: float = terrain.height(pts[i][0], pts[i][1]) + 0.5
			emitter("res://assets/audio/amb/stream.ogg" if i % 2 == 0 else "res://assets/audio/amb/stream_soft.ogg",
				Vector3(pts[i][0], y, pts[i][1]), -4.0, 6.0, 60.0)
	var f: Dictionary = data["falls"]
	emitter("res://assets/audio/amb/waterfall.ogg", Vector3(f["x"], 14.0, f["z_top"] + 4.0), 4.0, 22.0, 260.0)
	emitter("res://assets/audio/amb/brook.ogg", Vector3(19.5, 2.4, 20.0), -6.0, 4.0, 35.0)


func _process(delta: float) -> void:
	if amb_day == null:
		return
	var day: float = envc.day
	var rain: float = envc.rain
	var night := 1.0 - day
	amb_day.volume_db = linear_to_db(maxf(day * (1.0 - rain * 0.8) * 0.32, 0.0001))
	amb_night.volume_db = linear_to_db(maxf(night * (1.0 - rain * 0.7) * 0.35, 0.0001))
	amb_rain.volume_db = linear_to_db(maxf(rain * 0.55, 0.0001))
	water.set_conditions(rain, day)
	var tm: ShaderMaterial = terrain.material
	tm.set_shader_parameter("wetness", rain)
	tm.set_shader_parameter("sun_light", day * (1.0 - envc.overcast) * clampf(envc.sun_dir.y * 1.6, 0.0, 1.0))
	if Game.is_night() and envc.overcast < 0.5:
		Game.discover("stars")
