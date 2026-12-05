extends SceneTree

func _initialize() -> void:
	call_deferred("check_match")

func check_match() -> void:
	var scene := load("res://arena.tscn") as PackedScene
	if scene == null:
		quit(1)
		return
	var arena = scene.instantiate()
	root.add_child(arena)
	for frame in range(120):
		await physics_frame
		if is_instance_valid(arena.player) and is_instance_valid(arena.camera) and is_instance_valid(arena.countdown_label) and arena.bots.size() > 0:
			print("MATCH_START_OK")
			quit(0)
			return
	push_error("Match startup did not initialize player, HUD and bots")
	quit(1)
