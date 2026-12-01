extends Node
## Scripted play-through used for automated testing (run with -- --smoketest).
## Drives the player with real input actions and reports what happened.

var world: Node
var player: CharacterBody3D
var props: Node
var life: Node
var log_lines: PackedStringArray = []


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait_ready()
	world = Game.world
	player = Game.player
	props = world.get_node("Props")
	life = world.get_node("Life")
	await _run()
	var f := FileAccess.open("user://smoketest.log", FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	print("SMOKETEST DONE\n" + "\n".join(log_lines))
	get_tree().quit()


func _wait_ready() -> void:
	while Game.world == null or not Game.world.get("ready_done"):
		await get_tree().process_frame
	await _frames(60)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _secs(s: float) -> void:
	await get_tree().create_timer(s).timeout


func note(s: String) -> void:
	log_lines.append(s)
	print("[test] ", s)


func _place(local_in_house: Vector3, yaw_deg: float) -> void:
	var house: Node3D = props.house
	var p: Vector3 = house.to_global(local_in_house)
	player.velocity = Vector3.ZERO
	player.global_position = p
	player.set_look(deg_to_rad(yaw_deg), 0.0)
	await _frames(3)


func _hold(action: String, s: float) -> void:
	Input.action_press(action)
	await _secs(s)
	Input.action_release(action)
	await _frames(4)


func _fps_probe(label: String) -> void:
	await _secs(1.0)
	var acc := 0.0
	for i in 5:
		await _secs(0.4)
		acc += Engine.get_frames_per_second()
	note("FPS %s: %.0f" % [label, acc / 5.0])


func _run() -> void:
	note("start at %s" % str(player.global_position.snapped(Vector3.ONE * 0.1)))
	await _fps_probe("start view")
	# --- door: walk into it closed, then open it and walk inside
	var house: Node3D = props.house
	await _place(Vector3(-0.0, 0.1, 6.0), 0.0)   # outside the front door, facing north (into the house)
	Input.action_press("move_forward")
	for i in 8:
		await _secs(0.2)
		var c := player.get_last_slide_collision()
		var cn := "none"
		if c:
			var o := c.get_collider() as Node
			cn = (str(o.get_parent().name) + "/" + str(o.name)) if o else "?"
		note("  t=%.1f local=%s vel=%s floor=%s hit=%s" % [i * 0.2, str(house.to_local(player.global_position).snapped(Vector3.ONE * 0.01)), str(player.velocity.snapped(Vector3.ONE * 0.01)), str(player.is_on_floor()), cn])
	Input.action_release("move_forward")
	var lp: Vector3 = house.to_local(player.global_position)
	note("walk into closed door -> stopped at local z=%.2f (door plane ~3.6)" % lp.z)
	props._toggle_door(player)
	await _secs(1.2)
	note("  door rot.y=%.1f deg" % rad_to_deg(props.door_node.rotation.y))
	Input.action_press("move_forward")
	for i in 10:
		await _secs(0.2)
		var c := player.get_last_slide_collision()
		var cn := "none"
		var nrm := Vector3.ZERO
		if c:
			var o := c.get_collider() as Node
			cn = (str(o.get_parent().name) + "/" + str(o.name)) if o else "?"
			nrm = c.get_normal()
		note("  in t=%.1f local=%s vel=%s hit=%s n=%s" % [i * 0.2, str(house.to_local(player.global_position).snapped(Vector3.ONE * 0.01)), str(player.velocity.snapped(Vector3.ONE * 0.01)), cn, str(nrm.snapped(Vector3.ONE * 0.01))])
	Input.action_release("move_forward")
	lp = house.to_local(player.global_position)
	note("after opening door -> local z=%.2f  inside=%s" % [lp.z, str(lp.z < 3.3 and absf(lp.x) < 4.5)])
	await _fps_probe("inside mill")
	# --- stairs to the loft: bottom of the stairs is at local x~2.6, z~-2.8, climbing west
	await _place(Vector3(3.2, 0.1, -2.8), 90.0)
	await _hold("move_forward", 4.5)
	lp = house.to_local(player.global_position)
	note("stairs climb -> local y=%.2f (loft floor 3.05)  x=%.2f" % [lp.y, lp.x])
	# --- rocking chair
	var chair: Node = null
	for c in props.house.get_children():
		if c.has_method("seat_transform") and String(c.sit_prompt).contains("rocking"):
			chair = c
	if chair:
		chair.interact(player)
		await _secs(1.5)
		note("rocking chair seated=%s" % str(player.seat == chair))
		chair.stand_up(player)
		await _frames(5)
		note("stood up, seat=%s" % str(player.seat))
	else:
		note("rocking chair NOT FOUND")
	# --- stove + tea + lamp
	props._toggle_stove(player)
	props._make_tea(player)
	note("stove lit=%s, found stove=%s tea=%s" % [str(props.stove_lit), str(Game.found.has("stove")), str(Game.found.has("tea"))])
	# --- boat
	var b: Node3D = props.boat
	var start: Vector3 = b.global_position
	props.boat_seat.interact(player)
	await _secs(0.5)
	await _hold("move_forward", 4.0)
	note("boat moved %.1f m while rowing (seated=%s)" % [b.global_position.distance_to(start), str(player.seat == props.boat_seat)])
	await _hold("move_back", 4.0)
	props.boat_seat.stand_up(player)
	await _frames(5)
	note("left boat: seat=%s pos=%s" % [str(player.seat), str(player.global_position.snapped(Vector3.ONE * 0.1))])
	# --- wisp
	life._catch(0)
	await _secs(4.0)
	note("wisps home=%d" % life.home)
	# --- campfire and swing
	props._toggle_campfire(player)
	note("campfire lit=%s" % str(props.camp_lit))
	# --- walking on terrain: go somewhere open and walk 6 s
	player.global_position = Vector3(60, world.terrain.height(60, 30) + 0.5, 30)
	player.set_look(0, 0)
	await _frames(5)
	var p0 := player.global_position
	await _hold("move_forward", 3.0)
	note("terrain walk moved %.1f m in 3 s (expected ~9)" % player.global_position.distance_to(p0))
	await _hold("sprint", 0.01)
	await _fps_probe("meadow")
	player.global_position = Vector3(-12, world.terrain.height(-12, -70) + 0.5, -70)
	await _fps_probe("redwood grove")
	# --- sleep
	var t0 := Game.time_of_day
	var bed: Node = null
	for c in props.house.get_children():
		if c.has_method("seat_transform") and String(c.sit_prompt).begins_with("Sleep"):
			bed = c
	if bed:
		bed.interact(player)
		await _secs(5.0)
		note("slept: time %.1f -> %.1f" % [t0, Game.time_of_day])
	note("journal found: %s" % str(Game.found.keys()))
