extends "res://scripts/map_tour.gd"
## Retakes: the river from its bank, the falls from a clear spot, the campfire at sunset.


func _run() -> void:
	world.envc._target_mist = 0.1
	world.envc.mist = 0.1
	# the river: on the east bank, looking upstream into the redwoods
	await _seg_start("river", Vector2(-9.2, -93.8), 210.0, -4.0, 16.9)
	_look_at(Vector3(-22.0, 8.5, -108.0), 0.9)
	await _walk([Vector2(-11.6, -98.2)], 0.45, false)
	await _wait(2.5)
	_seg_end("river")
	# the falls: from the path where it opens out, walking slowly towards them
	await _seg_start("falls", Vector2(-38.6, -147.0), 150.0, 8.0, 16.4)
	_look_at(Vector3(-19.0, 19.0, -174.0), 0.8)
	await _walk([Vector2(-36.6, -153.5)], 0.5, false)
	_look_at(Vector3(-19.0, 13.0, -172.0), 0.6)
	await _wait(2.5)
	_seg_end("falls")
	# the campfire at sunset, the pond and the low sun behind the flames
	await _seg_start("campfire", Vector2(54.5, 34.5), -95.0, -4.0, 18.75)
	if not props.camp_lit:
		props._toggle_campfire(player)
	var camp := Vector3(46.0, world.terrain.height(46.0, 36.0) + 0.6, 36.0)
	_look_at(camp, 1.0)
	await _walk([Vector2(50.2, 35.4)], 0.45, false)
	_look_at(Vector3(20.0, 4.0, 40.0), 0.5)
	await _wait(3.0)
	_look_at(camp, 0.8)
	await _wait(2.0)
	_seg_end("campfire")
