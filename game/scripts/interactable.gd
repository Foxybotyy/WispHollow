extends StaticBody3D
## Something the player can look at and use. `prompt` may be a String or a Callable returning one.

var prompt: Variant = ""
var action: Callable


func get_prompt() -> String:
	if prompt is Callable:
		return (prompt as Callable).call()
	return prompt


func interact(player: Node) -> void:
	if action.is_valid():
		action.call(player)
