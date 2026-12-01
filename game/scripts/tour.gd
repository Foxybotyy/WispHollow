extends Node
## Gameplay recording (run with -- --tour, under --write-movie for the video).
## Plays the real game through the player controller at golden hour: the redwood path, catching a wisp,
## the mill and its water wheel, lighting the stove, the rocking chair and a pot of tea, feeding the fish
## from the dock, then rowing out on the pond to look back at the mill.
## Options: --tour-res=2560x1440 (size of the rendered frames), --tour-window=1280x720 (window on screen).

const START_TIME := 17.15
const TIME_SCALE := 0.7
const WISP := 2                         # the wisp that lives beside the forest path
const SETTLE := 5.0                     # seconds for GI, exposure and fog to settle before the take
const LENGTH := 91.0                    # seconds of tour; the video is cut to 90

var res := Vector2i(2560, 1440)
var win_size := Vector2i(1280, 720)
var world: Node
var player: CharacterBody3D
var props: Node
var life: Node
var t := 0.0
var _t0 := 0.0
var lines: PackedStringArray = []

# walking
var _path := PackedVector2Array()
var _cum: Array[float] = []
var _path_len := 0.0
var _progress := 0.0
var _speed := 1.0
var _walking := false
var _stuck_t := 0.0
var _arrive := 0.45                    # how close counts as arrived
# looking
var _look_mode := "free"                # "path" follows the way ahead, "point" watches _look_point
var _look_point := Vector3.ZERO
var _look_rate := 2.4
var _path_pitch := -0.06
var _yaw := 0.0
var _pitch := 0.0
var _want_yaw := 0.0
var _want_pitch := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tour-res="):
			var p := a.substr(11).split("x")
			res = Vector2i(int(p[0]), int(p[1]))
		elif a.begins_with("--tour-window="):
			var q := a.substr(14).split("x")
			win_size = Vector2i(int(q[0]), int(q[1]))
	# frames render at exactly `res` whatever the window size (the window just shows them scaled)
	var win := get_window()
	win.mode = Window.MODE_WINDOWED
	win.size = win_size
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	win.content_scale_size = res
	while Game.world == null or not Game.world.get("ready_done") or Game.player == null:
		await get_tree().process_frame
	world = Game.world
	player = Game.player
	props = world.get_node("Props")
	life = world.get_node("Life")
	world.hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().scaling_3d_scale = 1.0
	Game.time_of_day = START_TIME
	Game.time_scale = TIME_SCALE
	# a breath of haze so the low sun draws shafts through the redwoods
	world.envc._target_mist = 0.12
	world.envc.mist = 0.12
	# the wisp drifts close to the path instead of roaming the whole wood
	life.wisps[WISP]["anchor"] = Vector3(-7.6, world.terrain.height(-7.6, -44.0), -44.0)
	life.wisps[WISP]["wander"] = 0.22
	player.autopilot = true
	player.controls_enabled = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tour-debug="):     # experiments: novis, nolight
			var flags := a.substr(13).split(",")
			var wn: Node3D = life.wisps[WISP]["node"]
			if "novis" in flags:
				for c in wn.get_children():
					if c is GPUParticles3D:
						c.visible = false
			if "nolight" in flags:
				(life.wisps[WISP]["light"] as Light3D).visible = false
	var start := Vector3(-18.0, 0.0, -65.5)
	start.y = world.terrain.height(start.x, start.z) + 0.05
	player.global_position = start
	player.velocity = Vector3.ZERO
	_yaw = deg_to_rad(-152.0)
	_want_yaw = _yaw
	_pitch = deg_to_rad(15.0)
	_want_pitch = _pitch
	player.set_look(_yaw, _pitch)
	await _wait(SETTLE)
	_t0 = t
	_note("TOUR_START frame=%d time=%.2f" % [Engine.get_frames_drawn(), Game.time_of_day])
	await _run()
	_note("choreography done")
	while t - _t0 < LENGTH:
		await get_tree().physics_frame
	_note("TOUR_END frame=%d time=%.2f" % [Engine.get_frames_drawn(), Game.time_of_day])
	for a in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(a)
	var f := FileAccess.open("user://tour.log", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	get_tree().quit()


func _process(_delta: float) -> void:
	# a minimised window stops rendering (and the recording with it)
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func _note(s: String) -> void:
	var line := "[tour %6.2f] %s" % [t - _t0, s]
	lines.append(line)
	print(line)


# ---------------------------------------------------------------- the take
func _run() -> void:
	var house: Node3D = props.house
	# --- under the redwoods: gaze up the sunlit trunks, then down the path
	_look_mode = "free"
	_look_rate = 0.9
	_want_pitch = deg_to_rad(8.0)
	_want_yaw = _yaw + 0.1
	await _wait(1.5)
	_look_rate = 1.2
	_want_pitch = _path_pitch
	_want_yaw = _yaw - 0.06
	await _wait(0.8)
	# --- down the path to the wisp
	_glance(Vector3(4.0, 7.0, -62.0), 2.4, 2.0)           # sunlit trunks towards the river
	await _walk([Vector2(-14.0, -58.0), Vector2(-11.2, -51.8)], 0.9)
	_note("near the wisp %s" % _pos())
	await _catch_wisp()
	_note("wisp caught")
	# --- on through the wood and out to the mill, round its west side to the yard
	_glance(Vector3(18.0, 5.0, -24.0), 4.5, 2.2)          # the river through the trees
	_glance(Vector3(12.0, 6.5, 14.0), 11.0, 3.0)          # the mill appears between the trunks
	_glance(Vector3(12.0, 2.6, 31.0), 25.4, 1.6)          # the dock and the pond from the yard
	await _walk([Vector2(-2.0, -32.0), Vector2(8.0, -8.0), Vector2(6.0, 1.5), Vector2(3.6, 7.0),
		Vector2(3.4, 12.5), Vector2(2.9, 16.5), Vector2(4.2, 19.9), Vector2(7.5, 20.5), Vector2(11.0, 20.8),
		Vector2(14.8, 20.9), Vector2(17.3, 20.45)], 0.92)
	_note("at the bridge %s" % _pos())
	# --- over the plank bridge to the far bank of the race, for the water wheel
	var wheel_pt: Vector3 = props.wheel.global_position + Vector3(0, -0.5, 0) if props.wheel else house.to_global(Vector3(6.2, 1.6, 0))
	_glance(wheel_pt, 0.4, 1.4)
	await _walk([Vector2(20.9, 20.45), Vector2(22.6, 17.3)], 0.85)
	_look_at(wheel_pt, 1.6)
	await _wait(3.2)
	_note("wheel seen %s" % _pos())
	# --- back over the bridge to the front door, eyes on the wheel and the house (west is into the sun)
	_look_at(wheel_pt + Vector3(0, 0.6, 0), 1.6)
	await _walk([Vector2(20.9, 20.45), Vector2(17.6, 20.45)], 0.8, false)
	_look_at(house.to_global(Vector3(-0.6, 1.4, 3.8)), 1.8)
	await _walk([Vector2(14.2, 20.7), Vector2(12.3, 19.7)], 0.85, false)
	_look_at(house.to_global(Vector3(0.0, 1.05, 3.8)), 3.0)
	await _wait(0.7)
	props._toggle_door(player)
	await _wait(1.0)
	_note("door open %s" % _pos())
	await _walk([Vector2(12.25, 17.3), Vector2(11.7, 16.3)], 0.7)
	# --- light the stove
	var stove_pt := house.to_global(Vector3(-3.5, 0.62, -0.19))
	_look_at(stove_pt, 2.4)
	await _walk([Vector2(10.1, 15.9)], 0.6, false)
	await _wait(0.5)
	props._toggle_stove(player)
	_note("stove lit")
	await _wait(1.3)
	# --- a moment in the rocking chair by the fire
	var chair: Node = null
	for c in house.get_children():
		if c.has_method("seat_transform") and String(c.sit_prompt).contains("rocking"):
			chair = c
	if chair:
		chair.interact(player)
		_look_at(stove_pt + Vector3(0, 0.2, 0), 1.5)
		await _wait(2.4)
		_look_at(house.to_global(Vector3(-4.7, 1.55, -1.65)), 1.0)     # the west window, the woods outside
		await _wait(1.9)
		_look_at(stove_pt + Vector3(0, 0.3, 0), 1.2)
		await _wait(1.3)
		chair.stand_up(player)
		_note("left the chair %s" % _pos())
	# --- a pot of tea on the way out
	var teapot := house.to_global(Vector3(2.2, 0.95, 2.0))
	_look_at(teapot, 2.2)
	await _walk([Vector2(12.25, 16.2)], 0.7, false, 0.12)
	await _wait(0.35)
	props._make_tea(player)
	await _wait(1.5)
	# --- out through the middle of the doorway into the evening light, and along the dock
	_look_at(Vector3(12.0, 2.9, 34.0), 2.4)
	await _walk([Vector2(12.0, 17.0), Vector2(12.0, 18.9), Vector2(12.0, 21.0)], 0.85, false)
	await _walk([Vector2(12.0, 24.0), Vector2(12.0, 30.2)], 0.88)
	_note("dock end %s" % _pos())
	# --- crumbs for the fish
	var food := house.to_global(Vector3(0.0, -0.33, 19.25))
	_look_at(food, 2.2)
	await _wait(0.8)
	life.feed_fish(food)
	Game.discover("fish")
	await _wait(2.7)
	# --- into the rowing boat, out on to the pond
	_look_at(props.boat.global_position + Vector3(0, 0.3, 0), 2.6)
	await _wait(0.7)
	props.boat_seat.interact(player)
	_note("in the boat")
	_look_at(Vector3(18.0, 3.0, 60.0), 1.4)                  # down the pond towards the far shore
	await _wait(0.5)
	Input.action_press("move_forward")
	await _wait(2.4)
	Input.action_release("move_forward")
	# --- bring her round to face the mill
	_look_at(Vector3(46.0, 3.5, 40.0), 1.0)                  # the east shore swings past
	Input.action_press("move_left")
	await _wait(3.5)
	Input.action_release("move_left")
	_look_at(house.to_global(Vector3(0.0, 3.0, 0.0)), 0.75)  # the mill in the last of the sun
	_note("facing the mill %s" % _pos())


# ---------------------------------------------------------------- moves
func _pos() -> String:
	return str(player.global_position.snapped(Vector3.ONE * 0.1))


func _wait(s: float) -> void:
	var t1 := t
	while t - t1 < s:
		await get_tree().physics_frame


func _look_at(p: Vector3, rate := 2.4) -> void:
	_look_mode = "point"
	_look_point = p
	_look_rate = rate


## A look at something while walking on; back to the way ahead afterwards.
func _glance(p: Vector3, after: float, hold: float) -> void:
	await _wait(after)
	if not _walking:
		return
	_look_at(p, 2.0)
	await _wait(hold)
	if _look_mode == "point" and _look_point == p:
		_look_mode = "path"
		_look_rate = 2.0


func _walk(points: Array, speed := 1.0, follow_look := true, arrive := 0.45) -> void:
	_arrive = arrive
	var pts := PackedVector2Array([Vector2(player.global_position.x, player.global_position.z)])
	for p in points:
		pts.append(p)
	_path = pts
	_cum = [0.0]
	for i in range(1, _path.size()):
		_cum.append(_cum[i - 1] + _path[i - 1].distance_to(_path[i]))
	_path_len = _cum[_cum.size() - 1]
	_progress = 0.0
	_speed = speed
	if follow_look:
		_look_mode = "path"
		_look_rate = 2.0
	_walking = true
	_stuck_t = 0.0
	var t1 := t
	while _walking:
		await get_tree().physics_frame
		if t - t1 > 60.0:
			_note("walk timeout at %s" % _pos())
			_walking = false
	player.auto_wish = Vector2.ZERO


func _catch_wisp() -> void:
	var w: Dictionary = life.wisps[WISP]
	var n: Node3D = w["node"]
	_look_mode = "point"
	_look_rate = 2.6
	var t1 := t
	while t - t1 < 9.0:
		_look_point = n.global_position
		var d := Vector2(n.global_position.x - player.global_position.x, n.global_position.z - player.global_position.z)
		if d.length() > 2.0:
			var dd := d.normalized()
			var local := player.global_transform.basis.inverse() * Vector3(dd.x, 0.0, dd.y)
			player.auto_wish = Vector2(local.x, local.z).normalized() * clampf(d.length() / 3.0, 0.3, 0.75)
		else:
			player.auto_wish = Vector2.ZERO
			if absf(angle_difference(_yaw, _want_yaw)) < 0.07 and t - t1 > 0.8:
				break
		await get_tree().physics_frame
	player.auto_wish = Vector2.ZERO
	await _wait(0.3)
	if player.focus != null and player.focus == w["hit"]:
		player.focus.interact(player)
	else:
		life._catch(WISP)
	# it lifts away over the trees (it flies west, into the low sun, so only the eyes follow it up)
	_look_mode = "free"
	_look_rate = 2.2
	_want_pitch = 0.5
	await _wait(1.3)
	_look_mode = "path"


# ---------------------------------------------------------------- per tick: steer and look
func _physics_process(delta: float) -> void:
	if player == null:
		return
	t += delta
	var pos := player.global_position
	var p2 := Vector2(pos.x, pos.z)
	if _walking:
		_progress = maxf(_progress, _project(p2))
		var end := _path[_path.size() - 1]
		var left := p2.distance_to(end)
		if left < _arrive:
			_walking = false
			player.auto_wish = Vector2.ZERO
		else:
			var carrot := _point_at(_progress + 1.6)
			var d := (carrot - p2).normalized()
			var local := player.global_transform.basis.inverse() * Vector3(d.x, 0.0, d.y)
			var ease := clampf(left / 1.4, 0.3, 1.0)        # slow down on arrival
			player.auto_wish = Vector2(local.x, local.z).normalized() * _speed * ease
			if _look_mode == "path":
				var ahead := _point_at(_progress + 6.5) - p2
				if ahead.length() > 0.5:
					_want_yaw = atan2(-ahead.x, -ahead.y)
				_want_pitch = _path_pitch
			var hs := Vector2(player.velocity.x, player.velocity.z).length()
			_stuck_t = _stuck_t + delta if hs < 0.25 else 0.0
			if _stuck_t > 1.5:
				_note("stuck at %s" % _pos())
				_stuck_t = -10.0
	if _look_mode == "point":
		var eye: Vector3 = player.camera.global_position
		var to: Vector3 = _look_point - eye
		_want_yaw = atan2(-to.x, -to.z)
		_want_pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.1, 0.95)
	var k := 1.0 - exp(-_look_rate * delta)
	_yaw += angle_difference(_yaw, _want_yaw) * k
	_pitch = lerpf(_pitch, _want_pitch, k)
	# a hand on a mouse is never perfectly still
	var sway := Vector2(sin(t * 0.73) * 0.6 + sin(t * 1.91 + 0.4) * 0.25, sin(t * 0.57 + 1.0) * 0.4 + sin(t * 1.37) * 0.2) * 0.0045
	player.set_look(_yaw + sway.x, clampf(_pitch + sway.y, -1.3, 1.3))


func _project(p: Vector2) -> float:
	var best := INF
	var best_s := 0.0
	for i in _path.size() - 1:
		var a := _path[i]
		var ab := _path[i + 1] - a
		var tt := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var dist := p.distance_squared_to(a + ab * tt)
		if dist < best:
			best = dist
			best_s = _cum[i] + ab.length() * tt
	return best_s


func _point_at(s: float) -> Vector2:
	s = clampf(s, 0.0, _path_len)
	for i in _path.size() - 1:
		if s <= _cum[i + 1] or i == _path.size() - 2:
			var seg: float = _cum[i + 1] - _cum[i]
			var tt := 0.0 if seg < 1e-6 else (s - _cum[i]) / seg
			return _path[i].lerp(_path[i + 1], clampf(tt, 0.0, 1.0))
	return _path[_path.size() - 1]
