extends CharacterBody3D
## First-person explorer: walk, sprint, crouch, jump, wade/swim, step-up, footsteps,
## look-to-interact, hand lantern, and "seated" mode for chairs and the boat.

signal prompt_changed(text: String)

const WALK := 3.3
const SPRINT := 6.4
const CROUCH := 1.6
const JUMP := 4.4
const GRAVITY := 13.5
const STEP_HEIGHT := 0.42
const EYE := 1.62

var camera: Camera3D
var head: Node3D
var ray: RayCast3D
var lantern: OmniLight3D
var lantern_mesh: Node3D
var steps_player: AudioStreamPlayer3D
var splash_player: AudioStreamPlayer3D

var yaw := 0.0
var pitch := 0.0
var bob_t := 0.0
var step_dist := 0.0
var crouch_k := 0.0
var eye_smooth := 0.0
var in_water := 0.0          # depth of feet below the water surface
var seat: Node = null        # object we are sitting on (chair, boat)
var seat_look_limit := 1.2
var focus: Node = null
var controls_enabled := true
var footstep_sets := {}
var autopilot := false          # driven by the recording tour instead of the keyboard
var auto_wish := Vector2.ZERO
var auto_sprint := false
var _last_prompt := ""


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.45
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.76
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position.y = 0.88
	cs.name = "Body"
	add_child(cs)
	head = Node3D.new()
	head.position.y = EYE
	add_child(head)
	camera = Camera3D.new()
	camera.fov = Game.settings["fov"]
	camera.near = 0.04
	camera.far = 4000.0
	camera.current = true
	head.add_child(camera)
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -2.8)
	ray.collision_mask = 1 | 4
	ray.collide_with_areas = true
	ray.add_exception(self)
	camera.add_child(ray)
	lantern = OmniLight3D.new()
	lantern.light_color = Color(1.0, 0.72, 0.42)
	lantern.light_energy = 0.0
	lantern.omni_range = 11.0
	lantern.omni_attenuation = 1.4
	lantern.shadow_enabled = true
	lantern.light_volumetric_fog_energy = 1.2
	lantern.position = Vector3(0.32, -0.42, -0.45)
	camera.add_child(lantern)
	steps_player = AudioStreamPlayer3D.new()
	steps_player.unit_size = 4.0
	steps_player.volume_db = -6.0
	steps_player.bus = "Master"
	add_child(steps_player)
	splash_player = AudioStreamPlayer3D.new()
	splash_player.volume_db = -4.0
	add_child(splash_player)
	_load_footsteps()
	if not Game.is_capturing():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _load_footsteps() -> void:
	var base := "res://assets/audio/footsteps/"
	for set_name in ["grass", "wood", "concrete", "snow", "carpet"]:
		var arr := []
		for i in 5:
			var p := base + "footstep_%s_%03d.ogg" % [set_name, i]
			if ResourceLoader.exists(p):
				arr.append(load(p))
		footstep_sets[set_name] = arr


func set_look(y: float, p: float) -> void:
	yaw = y
	pitch = p
	rotation.y = yaw
	head.rotation.x = pitch


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and controls_enabled:
		var s: float = Game.settings["mouse_sensitivity"] * 0.01
		var inv := -1.0 if Game.settings["invert_y"] else 1.0
		yaw -= event.relative.x * s
		pitch = clampf(pitch - event.relative.y * s * inv, -1.45, 1.45)
		if seat:
			var base_yaw: float = seat.seat_yaw() if seat.has_method("seat_yaw") else yaw
			yaw = base_yaw + clampf(wrapf(yaw - base_yaw, -PI, PI), -seat_look_limit * 1.6, seat_look_limit * 1.6)
	elif event.is_action_pressed("interact") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and controls_enabled:
		if seat and (focus == null or focus == seat):
			if seat.has_method("stand_up"):
				seat.stand_up(self)
			return
		if focus and focus.has_method("interact"):
			focus.interact(self)
	elif event.is_action_pressed("lantern") and controls_enabled:
		lantern.light_energy = 0.0 if lantern.light_energy > 0.0 else 2.4
		_play(splash_player, null)


func _physics_process(delta: float) -> void:
	if seat:
		_seated(delta)
		_update_focus()
		return
	var wish := Vector2.ZERO
	if autopilot:
		wish = auto_wish
	elif controls_enabled and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		wish = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var crouching := Input.is_action_pressed("crouch") and controls_enabled
	crouch_k = move_toward(crouch_k, 1.0 if crouching else 0.0, delta * 5.0)
	var speed := WALK
	if ((Input.is_action_pressed("sprint") and controls_enabled) or (autopilot and auto_sprint)) and not crouching:
		speed = SPRINT
	if crouching:
		speed = CROUCH
	# water
	var wh := -100.0
	if Game.world and Game.world.terrain:
		wh = Game.world.terrain.water_height(global_position.x, global_position.z)
	in_water = maxf(wh - global_position.y, 0.0)
	var swimming := in_water > 1.25
	if in_water > 0.25:
		speed *= lerpf(1.0, 0.45, clampf(in_water / 1.2, 0.0, 1.0))

	rotation.y = yaw
	head.rotation.x = pitch
	var dir := transform.basis * Vector3(wish.x, 0, wish.y)
	dir = dir.normalized() * minf(dir.length(), 1.0)      # a half-pushed stick walks slower
	var accel := 11.0 if is_on_floor() else 2.5
	if swimming:
		accel = 3.0
	velocity.x = lerpf(velocity.x, dir.x * speed, 1.0 - exp(-accel * delta))
	velocity.z = lerpf(velocity.z, dir.z * speed, 1.0 - exp(-accel * delta))
	if swimming:
		# float with the head just above the surface
		var target_y := wh - 1.35
		velocity.y = lerpf(velocity.y, (target_y - global_position.y) * 3.0, 1.0 - exp(-4.0 * delta))
	elif not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump") and controls_enabled:
		velocity.y = JUMP

	RenderingServer.global_shader_parameter_set("player_pos", global_position)
	var was_on_floor := is_on_floor()
	var pre_y := global_position.y
	_step_up(delta, dir)
	move_and_slide()
	# smooth the eye over step-ups
	eye_smooth = lerpf(eye_smooth + (pre_y - global_position.y) * 0.0, 0.0, 1.0 - exp(-12.0 * delta))

	# head bob + footsteps
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() or swimming:
		bob_t += delta * hspeed * 2.1
		step_dist += hspeed * delta
		var stride := 1.55 if speed > WALK else 1.2
		if step_dist > stride:
			step_dist = 0.0
			_footstep(in_water, swimming)
	var bob := sin(bob_t) * 0.035 * clampf(hspeed / WALK, 0.0, 1.4)
	head.position.y = lerpf(EYE, 0.95, crouch_k) + bob + eye_smooth
	head.position.x = cos(bob_t * 0.5) * 0.02 * clampf(hspeed / WALK, 0.0, 1.0)
	if not was_on_floor and is_on_floor() and velocity.y < -3.0:
		_footstep(in_water, false)
	_update_focus()


func _step_up(delta: float, dir: Vector3) -> void:
	if not is_on_floor() or dir == Vector3.ZERO:
		return
	var motion := Vector3(velocity.x, 0, velocity.z) * delta
	if motion.length() < 0.001:
		return
	if not test_move(global_transform, motion):
		return
	var up := Transform3D(global_transform.basis, global_position + Vector3(0, STEP_HEIGHT, 0))
	if test_move(global_transform, Vector3(0, STEP_HEIGHT, 0)):
		return
	if test_move(up, motion * 1.5):
		return
	var col := KinematicCollision3D.new()
	var probe := Transform3D(global_transform.basis, up.origin + motion * 1.5)
	if test_move(probe, Vector3(0, -STEP_HEIGHT - 0.05, 0), col):
		var n := col.get_normal()
		if n.y > 0.7:
			var rise := STEP_HEIGHT - col.get_travel().length() + 0.02
			if rise > 0.02:
				global_position.y += rise
				eye_smooth -= rise


func _seated(delta: float) -> void:
	velocity = Vector3.ZERO
	var tr: Transform3D = seat.seat_transform()
	global_transform = global_transform.interpolate_with(Transform3D(Basis(), tr.origin), 1.0 - exp(-10.0 * delta))
	rotation.y = yaw
	head.rotation.x = pitch
	head.position.y = lerpf(head.position.y, seat.seat_eye() if seat.has_method("seat_eye") else 1.15, 1.0 - exp(-8.0 * delta))
	if seat.has_method("seated_process"):
		seat.seated_process(self, delta)


func sit(on: Node) -> void:
	seat = on
	velocity = Vector3.ZERO
	$Body.disabled = true
	if on.has_method("seat_yaw"):
		yaw = on.seat_yaw()


func stand(at: Vector3) -> void:
	seat = null
	global_position = at
	$Body.disabled = false
	head.position.y = EYE


func _update_focus() -> void:
	var f: Node = null
	if ray.is_colliding():
		var c := ray.get_collider()
		var n := c as Node
		while n and not n.has_method("interact"):
			n = n.get_parent()
			if n == Game.world:
				n = null
				break
		f = n
	focus = f
	var text := ""
	if focus and focus.has_method("get_prompt"):
		text = focus.get_prompt()
	elif seat and seat.has_method("stand_prompt"):
		text = seat.stand_prompt()
	if text != _last_prompt:
		_last_prompt = text
		prompt_changed.emit(text)


func _surface() -> String:
	var col := get_last_slide_collision()
	if col:
		var c := col.get_collider()
		if c and c.has_meta("surface"):
			var s: String = c.get_meta("surface")
			if s != "terrain":
				return s
	if Game.world and Game.world.terrain:
		return Game.world.terrain.surface_at(global_position.x, global_position.z, Game.world.control_image)
	return "grass"


func _footstep(water_depth: float, swimming: bool) -> void:
	if water_depth > 0.08 or swimming:
		_play(steps_player, Game.world.sfx("splash_step") if Game.world else null, randf_range(0.85, 1.15), -4.0)
		return
	var s := _surface()
	var set_name := "grass"
	var vol := -8.0
	match s:
		"wood":
			set_name = "wood"; vol = -6.0
		"stone", "rock", "path":
			set_name = "concrete"; vol = -10.0
		"pebble":
			set_name = "snow"; vol = -9.0
		"carpet":
			set_name = "carpet"; vol = -8.0
		"forest":
			set_name = "grass"; vol = -10.0
	var arr: Array = footstep_sets.get(set_name, [])
	if arr.size() > 0:
		_play(steps_player, arr[randi() % arr.size()], randf_range(0.9, 1.1), vol)


func _play(p: AudioStreamPlayer3D, stream: AudioStream, pitch_ := 1.0, vol := -6.0) -> void:
	if stream == null:
		return
	p.stream = stream
	p.pitch_scale = pitch_
	p.volume_db = vol
	p.play()
