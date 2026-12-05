extends SceneTree
# Civilians: count by map size, wandering, fear of gunfire, tagging and respawning.

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("NPC check failed: " + label)

func step(arena, seconds: float) -> void:
	for frame in int(seconds * 60.0):
		arena.bot_ai.update(1.0 / 60.0)
		await physics_frame

func run() -> void:
	var layouts := [{}, {"size": 0}, {"size": 2}]
	var expected := [15, 10, 20]
	for index in layouts.size():
		var arena = load("res://arena.tscn").instantiate()
		if index > 0:
			arena.map_id = 3
			arena.custom_layout = {"version": 1, "name": "npc", "size": layouts[index].size, "entities": []}
		root.add_child(arena)
		for frame in 60:
			await physics_frame
			if arena.crowd != null and arena.crowd.members.size() + arena.crowd.pending.size() > 0:
				break
		arena.set_physics_process(false)
		# Keep the bots out of the way so only the checks below tag anyone.
		for bot in arena.bots:
			bot.collision_layer = 0
		arena.bot_ai.states.clear()
		var crowd = arena.crowd
		await step(arena, 1.5)
		check(crowd.members.size() == expected[index], "map %d has %d civilians, expected %d" % [index, crowd.members.size(), expected[index]])
		check(arena.bots.all(func(bot) -> bool: return not bot.has_meta("civilian")), "civilians stay out of teams")
		var start := []
		for civilian in crowd.members:
			start.append(civilian.body.position)
		await step(arena, 25.0)
		var travelled := 0
		var upstairs := 0
		for i in mini(start.size(), crowd.members.size()):
			if crowd.members[i].body.position.distance_to(start[i]) > 3.0:
				travelled += 1
			if crowd.members[i].body.position.y > 1.8:
				upstairs += 1
			check(crowd.members[i].body.position.y > -1.0, "nobody falls through the map")
		check(travelled > start.size() / 2, "most civilians wander (%d of %d)" % [travelled, start.size()])
		print("map %d: %d civilians, %d travelled, %d upstairs" % [index, crowd.members.size(), travelled, upstairs])
		var victim = crowd.members[0]
		var shot_from: Vector3 = victim.body.position + Vector3(6, 0, 0)
		var before := {}
		for civilian in crowd.members:
			if civilian.body.position.distance_to(shot_from) < 14.0:
				before[civilian] = civilian.body.position.distance_to(shot_from)
		crowd.heard(shot_from, 17.0)
		await step(arena, 3.0)
		var reacted := 0
		for civilian in before:
			if civilian.mode in ["run", "hide"] or civilian.crouched or civilian.body.position.distance_to(shot_from) > before[civilian] + 1.0:
				reacted += 1
		check(reacted >= before.size() * 0.8, "gunfire frightens people (%d of %d)" % [reacted, before.size()])
		var modes := {}
		for civilian in before:
			modes[civilian.mode] = int(modes.get(civilian.mode, 0)) + 1
		print("  reactions ", modes)
		# A real paintball from close range tags a civilian.
		victim = crowd.members[0]
		var count: int = crowd.members.size()
		var hits: Array = arena.team_hits.duplicate()
		var aim: Vector3 = victim.body.position + Vector3.UP * 0.7
		var from := Vector3.INF
		for turn in 16:
			var candidate := aim + Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 16.0) * 1.2
			if arena.trace(candidate, aim, RID(), true).get("collider") == victim.body:
				from = candidate
				break
		check(from.is_finite(), "clear line to a civilian")
		var died: Vector3 = victim.body.position
		var body = victim.body
		arena.launch_paintball(from, aim, arena.player.get_rid(), 0, 0)
		for frame in 20:
			arena.advance_paintballs(1.0 / 60.0)
			await physics_frame
		check(crowd.members.size() == count - 1 and crowd.find(body) == null, "paint tags a civilian")
		check(arena.team_hits == hits, "tagging a civilian does not score")
		check(arena.outcome.is_empty(), "match continues")
		await step(arena, 7.0)
		check(crowd.members.size() == count, "civilian returns")
		if crowd.members.size() == count:
			var moved: float = crowd.members[-1].body.position.distance_to(died)
			check(moved > 6.0, "returns in a new area (%.1f m)" % moved)
		arena.start_match()
		await step(arena, 0.5)
		check(crowd.members.size() + crowd.pending.size() == expected[index], "restart keeps the count")
		arena.queue_free()
		await process_frame
		await physics_frame
	if failures == 0:
		print("NPC_CHECKS_OK")
	quit(1 if failures > 0 else 0)
