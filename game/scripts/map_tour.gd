extends "res://scripts/tour.gd"
## Scenery recording of the rest of the map (run with -- --maptour under --write-movie).
## A string of short first-person shots; each one logs SEG_START / SEG_END frames for the editor script.

const SETTLE_SEG := 2.5      # after a jump: GI, probes, exposure and fog settle before the shot counts


func _seg_start(name: String, at: Vector2, yaw_deg: float, pitch_deg: float, tod: float, settle := SETTLE_SEG) -> void:
	if player.seat and player.seat.has_method("stand_up"):
		player.seat.stand_up(player)
	Game.time_of_day = tod
	var y: float = world.terrain.height(at.x, at.y) + 0.05
	player.global_position = Vector3(at.x, y, at.y)
	player.velocity = Vector3.ZERO
	player.auto_wish = Vector2.ZERO
	_look_mode = "free"
	_yaw = deg_to_rad(yaw_deg)
	_want_yaw = _yaw
	_pitch = deg_to_rad(pitch_deg)
	_want_pitch = _pitch
	player.set_look(_yaw, _pitch)
	await _wait(settle)
	_note("SEG_START %s frame=%d" % [name, Engine.get_frames_drawn()])


func _seg_end(name: String) -> void:
	_note("SEG_END %s frame=%d" % [name, Engine.get_frames_drawn()])


func _gp(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, world.terrain.height(x, z) + up, z)


func _run() -> void:
	world.envc._target_mist = 0.1
	world.envc.mist = 0.1
	# 1 --- the start meadow: over the footbridge, the stream below
	await _seg_start("bridge", Vector2(-42.0, 88.5), -25.0, -4.0, 17.0)
	_look_at(_gp(-30.0, 62.0, 1.2), 1.2)
	await _walk([Vector2(-40.0, 84.0), Vector2(-36.5, 71.5), Vector2(-31.5, 67.0)], 0.75, false)
	_seg_end("bridge")
	# 2 --- the redwood river, the path running beside it
	await _seg_start("river", Vector2(-27.5, -84.0), 200.0, 2.0, 16.9)
	_look_at(_gp(-20.0, -104.0, 1.0), 1.0)
	_glance_free(_gp(-36.0, -112.0, 14.0), 4.5, 2.5)
	await _walk([Vector2(-30.0, -88.0), Vector2(-35.0, -103.0)], 0.75, false)
	_seg_end("river")
	# 3 --- up to the waterfall
	await _seg_start("falls", Vector2(-40.5, -138.0), 165.0, 6.0, 16.4)
	_look_at(Vector3(-19.0, 19.0, -174.0), 0.9)
	await _walk([Vector2(-41.0, -142.0), Vector2(-37.5, -152.0)], 0.7, false)
	_seg_end("falls")
	# 4 --- down to the plunge pool, mist and spray
	await _seg_start("pool", Vector2(-31.0, -151.5), 135.0, 8.0, 16.4)
	_look_at(Vector3(-19.5, 14.0, -172.5), 0.9)
	await _walk([Vector2(-27.0, -156.5)], 0.55, false)
	await _wait(1.5)
	_seg_end("pool")
	# 5 --- the crystal glade at dusk
	var cy: float = world.terrain.height(-100.0, -10.0)
	await _seg_start("crystal", Vector2(-72.0, 18.0), 50.0, 4.0, 18.55, 3.5)
	_look_at(Vector3(-100.0, cy + 9.0, -10.0), 0.9)
	await _walk([Vector2(-84.0, 8.0), Vector2(-89.0, 3.0)], 0.7, false)
	_look_at(Vector3(-100.0, cy + 14.0, -10.0), 0.7)
	await _wait(2.0)
	_seg_end("crystal")
	# 6 --- the lone tree in the meadow, and a go on the swing
	await _seg_start("swing", Vector2(100.0, 20.5), 75.0, 2.0, 17.7)
	var swing: Node = null
	if props.swing_pivot:
		for c in props.swing_pivot.get_children():
			if c.has_method("seat_transform"):
				swing = c
	_look_at(_gp(112.0, 15.0, 2.0), 1.6)
	await _walk([Vector2(110.0, 17.5), Vector2(112.0, 16.6)], 0.8, false)
	if swing:
		swing.interact(player)
		_look_mode = "free"
		_look_rate = 1.0
		_want_yaw = deg_to_rad(20.0)
		_want_pitch = deg_to_rad(3.0)
		Input.action_press("move_forward")
		await _wait(5.5)
		Input.action_release("move_forward")
		await _wait(1.5)
	_seg_end("swing")
	# 7 --- the campfire by the pond as the sun goes down
	await _seg_start("campfire", Vector2(40.5, 31.0), -60.0, -6.0, 19.45)
	if not props.camp_lit:
		props._toggle_campfire(player)
	var camp := Vector3(46.0, world.terrain.height(46.0, 36.0) + 0.5, 36.0)
	_look_at(camp, 1.4)
	await _walk([Vector2(43.6, 33.6)], 0.6, false)
	_look_at(Vector3(10.0, 3.0, 40.0), 0.6)                # over the water to the mill
	await _wait(3.0)
	_look_at(camp, 0.9)
	await _wait(2.0)
	_seg_end("campfire")
	# 8 --- night: fireflies over the pond, the mill's windows lit
	props.stove_lit = false
	props._toggle_stove(player)
	await _seg_start("night", Vector2(36.0, 31.5), -105.0, 1.0, 22.4, 5.0)
	_look_at(Vector3(12.0, 4.5, 15.0), 0.6)
	await _walk([Vector2(29.0, 25.5)], 0.45, false)
	await _wait(1.5)
	_seg_end("night")


func _glance_free(p: Vector3, after: float, hold: float) -> void:
	await _wait(after)
	if not _walking:
		return
	var prev := _look_point
	_look_at(p, 1.2)
	await _wait(hold)
	_look_at(prev, 1.0)
