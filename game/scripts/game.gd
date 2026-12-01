extends Node
## Global state: controls, settings, time of day, weather, journal and debug capture.

signal weather_changed(weather: String)
signal journal_found(id: String, title: String)
signal toast(text: String)

const JOURNAL := [
	["falls", "The falls", "Follow the river north to where it drops off the cliff."],
	["crystal", "The floating crystal", "Climb the hill west of the pond."],
	["wisp", "A wisp comes home", "Catch a drifting cyan wisp."],
	["awake", "The grove wakes", "Return all seven wisps to the crystal."],
	["toad", "Toadstool song", "Tap five different toadstools in the redwood grove."],
	["door", "Welcome home", "Open the door of the old mill."],
	["stove", "Warm hearth", "Light the stove inside the mill."],
	["tea", "A pot of tea", "Make tea at the table."],
	["rock", "Rocking chair", "Sit in the rocking chair by the window."],
	["sleep", "A good night's sleep", "Sleep in the bed."],
	["boat", "Out on the pond", "Take the rowboat out."],
	["fish", "Supper for the fish", "Throw crumbs to the fish from the dock."],
	["campfire", "Campfire", "Light the campfire by the pond."],
	["swing", "The old swing", "Find the swing in the eastern meadow."],
	["rain", "Rain on the roof", "Be inside the mill while it rains."],
	["stars", "Starlight", "Stay up until the stars come out."],
]

var time_of_day := 17.4
var day_length_minutes := 36.0
var time_scale := 1.0
var weather := "clear"
var found := {}
var settings := {"mouse_sensitivity": 0.11, "fov": 74.0, "invert_y": false, "quality": 3}

var world: Node = null          # set by world.gd
var player: Node = null

var _shot_path := ""
var _shot_frames := 0
var _cam_override := ""
var _shots: Array = []
var _shot_idx := -1
var _shot_wait := 0
var _auto_weather := true
var touring := false             # recording the gameplay tour: no menus, no stray input
var _weather_t := 0.0
var _weather_next := 600.0      # seconds until the sky changes its mind


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# a gentle ceiling on the master bus so a door slam right by your ear never clips
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, lim)
	_setup_input()
	_load_progress()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
			_shot_frames = 240
		elif a.begins_with("--frames="):
			_shot_frames = int(a.substr(9))
		elif a.begins_with("--time="):
			time_of_day = float(a.substr(7))
		elif a.begins_with("--weather="):
			weather = a.substr(10)
		elif a.begins_with("--cam="):
			_cam_override = a.substr(6)
		elif a.begins_with("--timescale="):
			time_scale = float(a.substr(12))
		elif a == "--perf":
			_auto_weather = false
			var pf: Node = load("res://scripts/perf.gd").new()
			add_child.call_deferred(pf)
		elif a == "--maptour2":
			_auto_weather = false
			touring = true
			seed(20261013)
			add_child.call_deferred(load("res://scripts/map_tour2.gd").new())
		elif a == "--maptour":
			_auto_weather = false
			touring = true
			seed(20261013)
			add_child.call_deferred(load("res://scripts/map_tour.gd").new())
		elif a == "--tour":
			_auto_weather = false
			touring = true
			seed(20261012)          # same wisps, fish and butterflies on every take
			var tour_script: GDScript = load("res://scripts/tour.gd")
			if tour_script == null or not tour_script.can_instantiate():
				push_error("tour.gd failed to load")
				get_tree().quit.call_deferred(1)
			else:
				add_child.call_deferred(tour_script.new())
		elif a == "--smoketest":
			_auto_weather = false
			var st: Node = load("res://scripts/smoketest.gd").new()
			add_child.call_deferred(st)
		elif a.begins_with("--shotlist="):
			_shots = JSON.parse_string(FileAccess.get_file_as_string(a.substr(11)))
			_shot_path = "list"


func camera_override() -> String:
	return _cam_override


func is_capturing() -> bool:
	return _shot_path != "" or touring


func _process(delta: float) -> void:
	if not get_tree().paused:
		time_of_day = fposmod(time_of_day + delta * 24.0 / (day_length_minutes * 60.0) * time_scale, 24.0)
		_update_weather(delta)
	if _shot_path == "list":
		_run_shotlist()
	elif _shot_path != "":
		_shot_frames -= 1
		if _shot_frames == 0:
			var img := get_viewport().get_texture().get_image()
			img.save_png(_shot_path)
			print("saved ", _shot_path)
			get_tree().quit()


var _env_restore := {}
var _hidden: Array = []


func _run_shotlist() -> void:
	if world == null or player == null or not world.get("ready_done"):
		return
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		_shot_wait = maxi(_shot_wait, 90)
		return
	if _shot_idx < 0 or _shot_wait <= 0:
		if _shot_idx >= 0:
			var img := get_viewport().get_texture().get_image()
			img.save_png(_shots[_shot_idx]["out"])
			print("saved ", _shots[_shot_idx]["out"])
			for k in _env_restore:
				world.envc.env.set(k, _env_restore[k])
			_env_restore.clear()
			for n in _hidden:
				if is_instance_valid(n):
					n.visible = true
			_hidden.clear()
		_shot_idx += 1
		if _shot_idx >= _shots.size():
			get_tree().quit()
			return
		var s: Dictionary = _shots[_shot_idx]
		if s.has("time"):
			time_of_day = float(s["time"])
		if s.has("weather"):
			set_weather(s["weather"])
		world.place_camera(s)
		if s.has("hide"):  # debug: hide nodes by name pattern, e.g. ["Plant_fern_*"]
			for pat in s["hide"]:
				for n in world.find_children(pat, "", true, false):
					if n is Node3D and n.visible:
						n.visible = false
						_hidden.append(n)
		if s.has("vp"):  # debug: viewport overrides, e.g. {"scaling_3d_mode": 0}
			for k in s["vp"]:
				get_viewport().set(k, s["vp"][k])
		if s.has("env"):  # debug: temporary Environment overrides, e.g. {"sdfgi_enabled": false}
			for k in s["env"]:
				_env_restore[k] = world.envc.env.get(k)
				world.envc.env.set(k, s["env"][k])
		_shot_wait = int(s.get("frames", 150))
	else:
		_shot_wait -= 1


## Passing weather: mostly clear, with spells of mist and the odd rain shower.
func _update_weather(delta: float) -> void:
	if not _auto_weather or is_capturing():
		return
	_weather_t += delta
	if _weather_t < _weather_next:
		return
	_weather_t = 0.0
	var w := "clear"
	if weather == "clear":
		var r := randf()
		w = "mist" if r < 0.4 else ("rain" if r < 0.75 else "clear")
	_weather_next = randf_range(420.0, 840.0) if w == "clear" else randf_range(200.0, 360.0)
	set_weather(w)


## Weather picked from the pause menu holds for a good while before the sky moves on.
func choose_weather(w: String) -> void:
	_weather_t = 0.0
	_weather_next = 900.0
	set_weather(w)


func set_weather(w: String) -> void:
	if w == weather:
		return
	weather = w
	weather_changed.emit(w)


func is_night() -> bool:
	return time_of_day > 20.2 or time_of_day < 5.2


func discover(id: String) -> void:
	if found.has(id):
		return
	for j in JOURNAL:
		if j[0] == id:
			found[id] = true
			journal_found.emit(id, j[1])
			_save_progress()
			return


func say(text: String) -> void:
	toast.emit(text)


func _save_progress() -> void:
	var f := FileAccess.open("user://progress.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"found": found.keys()}))


func _load_progress() -> void:
	if not FileAccess.file_exists("user://progress.json"):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string("user://progress.json"))
	if typeof(data) == TYPE_DICTIONARY and data.has("found"):
		for id in data["found"]:
			found[id] = true


func _key(action: String, keys: Array, mouse := -1) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
	if mouse >= 0:
		var mb := InputEventMouseButton.new()
		mb.button_index = mouse
		InputMap.action_add_event(action, mb)


func _setup_input() -> void:
	_key("move_forward", [KEY_W, KEY_UP])
	_key("move_back", [KEY_S, KEY_DOWN])
	_key("move_left", [KEY_A, KEY_LEFT])
	_key("move_right", [KEY_D, KEY_RIGHT])
	_key("jump", [KEY_SPACE])
	_key("sprint", [KEY_SHIFT])
	_key("crouch", [KEY_CTRL, KEY_C])
	_key("interact", [KEY_E], MOUSE_BUTTON_LEFT)
	_key("journal", [KEY_J, KEY_TAB])
	_key("pause", [KEY_ESCAPE])
	_key("lantern", [KEY_F])
	_key("fullscreen", [KEY_F11])
	_key("photo", [KEY_F12])
