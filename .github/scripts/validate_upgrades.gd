extends SceneTree
# Imported map objects, dance emotes, the menu character and the new control binding.

const PARTS := preload("res://editor_parts.gd")
const BOT_MODEL := preload("res://bot_model.gd")
const KEYS := preload("res://key_bindings.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("Upgrade check failed: " + label)

func run() -> void:
	var ids: Array = PARTS.UPGRADES.WAREHOUSE_LABELS.keys() + ["tree_sapling", "tree_birch", "tree_maple", "tree_pine", "tree_oak", "break_car", "break_van"]
	for id in ids:
		var part: Node3D = PARTS.build(id, 1.0)
		check(part != null and not part.find_children("*", "MeshInstance3D", true, false).is_empty(), id + " builds")
		check(PARTS.LABELS.has(id), id + " has a name")
		var panes := part.find_children("*", "StaticBody3D", true, false).filter(func(body) -> bool: return body.is_in_group("destructible_props"))
		if id in ["break_car", "break_van"]:
			check(panes.filter(func(body) -> bool: return body.material_kind == "glass").size() >= 3, id + " has breakable windows")
			check(panes.filter(func(body) -> bool: return body.material_kind == "rubber").size() == 4, id + " has four tires")
		if id == "wh_window":
			check(not panes.is_empty(), "warehouse window glass breaks")
		part.free()
	var arena = load("res://arena.tscn").instantiate()
	arena.player_skin = 2
	root.add_child(arena)
	for frame in 90:
		await physics_frame
		if arena.bots.size() > 0:
			break
	arena.countdown_left = 0.0
	arena.set_physics_process(false)
	for frame in 40:
		arena.player.velocity.y -= 0.2
		arena.player.move_and_slide()
		await physics_frame
	arena.emotes.press()
	check(arena.emotes.active(), "dance starts")
	if arena.emotes.active():
		var player: AnimationPlayer = arena.emotes.figure.imported_animation
		check(player.current_animation == "emote/dance1", "first dance plays: " + player.current_animation)
		for number in 8:
			arena.emotes.press()
			await process_frame
		check(player.current_animation == "emote/dance1", "dances cycle")
		check(arena.camera.current == false, "view shows the dancer")
		arena.hurt_player()
		check(not arena.emotes.active() and arena.camera.current, "being hit ends the dance")
	arena.queue_free()
	await process_frame
	var figure := BOT_MODEL.new()
	root.add_child(figure)
	figure.setup(0, false)
	figure.set_lounging(true)
	check(figure.imported_animation.current_animation == "emote/idle", "menu character stands at ease")
	figure.tick_lounge(20.0)
	figure.update_imported_motion()
	check(figure.imported_animation.current_animation.begins_with("emote/") and figure.emote != "", "menu character dances")
	figure.update_motion(Vector3.BACK, 1.5, 0.0)
	figure.update_imported_motion()
	check(figure.imported_animation.current_animation == "FDFD_Walk", "walking still works")
	check(KEYS.DEFAULTS.emote == KEY_B, "dance key")
	var settings := ConfigFile.new()
	var old := KEYS.DEFAULTS.duplicate()
	old.erase("emote")
	old.reload = KEY_B
	settings.set_value("controls", "keys", old)
	var loaded: Dictionary = KEYS.load_saved(settings)
	check(loaded.reload == KEY_B and loaded.emote == KEY_G, "older saved keys survive")
	if failures == 0:
		print("UPGRADE_CHECKS_OK")
	quit(1 if failures > 0 else 0)
