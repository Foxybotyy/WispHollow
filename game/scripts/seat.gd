extends StaticBody3D
## A place to sit (chair, log, bench, swing, boat). The player is parked at `seat_node`'s
## position and may look around; optional callbacks animate the seat while seated.

var seat_node: Node3D          # where the player's feet go
var exit_node: Node3D          # where the player stands up
var eye := 1.12
var look_yaw := 0.0            # world yaw the player faces when sitting
var sit_prompt := "Sit down"
var stand_text := "E  Stand up"
var on_sit: Callable
var on_stand: Callable
var process_fn: Callable       # func(player, delta)
var can_stand: Callable        # optional: returns false to refuse standing (e.g. boat away from dock)
var occupied := false


func get_prompt() -> String:
	return "" if occupied else "E  " + sit_prompt


func interact(player: Node) -> void:
	if occupied:
		return
	occupied = true
	player.sit(self)
	if on_sit.is_valid():
		on_sit.call(player)


func stand_prompt() -> String:
	return stand_text


func stand_up(player: Node) -> void:
	if can_stand.is_valid() and not can_stand.call():
		return
	occupied = false
	player.stand(exit_node.global_position if exit_node else global_position + Vector3(0, 0.2, 0))
	if on_stand.is_valid():
		on_stand.call(player)


func seat_transform() -> Transform3D:
	return seat_node.global_transform


func seat_yaw() -> float:
	return look_yaw


func seat_eye() -> float:
	return eye


func seated_process(player: Node, delta: float) -> void:
	if process_fn.is_valid():
		process_fn.call(player, delta)
