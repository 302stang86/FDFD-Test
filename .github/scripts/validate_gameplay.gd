extends SceneTree
# Deterministic local smoke checks; no online account or persistent saves.
const DESTRUCT := preload("res://destructible_prop.gd")
const TOUCH := preload("res://touch_controls.gd")
const TRAVERSAL := preload("res://arena_traversal.gd")

func _initialize() -> void:
	call_deferred("run")

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func tap_event(index: int, position: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = position
	e.pressed = pressed
	return e

func static_box(parent: Node3D, position: Vector3, dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)
	body.position = position

func validate_step() -> bool:
	var course := Node3D.new()
	root.add_child(course)
	static_box(course,Vector3(0,-0.1,0),Vector3(12,0.2,5))
	static_box(course,Vector3(2.2,0.10,0),Vector3(2,0.20,2))
	var body := CharacterBody3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 1.5
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y=0.75
	body.add_child(collider)
	course.add_child(body)
	body.position=Vector3(0,0.05,0)
	body.floor_snap_length=0.35
	var stepped := false
	for frame in range(70):
		await physics_frame
		body.velocity.x = 4.0 if frame > 5 else 0.0
		body.velocity.y = maxf(-8.0,body.velocity.y-12.0/60.0)
		stepped = TRAVERSAL.step_up(body,1.0/60.0) or stepped
		body.move_and_slide()
	var passed := stepped and body.position.x > 3.0
	course.queue_free()
	await process_frame
	return passed

func run() -> void:
	seed(12345)
	if not await validate_step():
		fail("Capsule failed to traverse a low step")
		return
	var touch := TOUCH.new()
	root.add_child(touch)
	touch.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	touch.size = Vector2(844,390)
	await process_frame
	touch.size = Vector2(844,390)
	var move: Vector2 = touch.move_center()
	touch._input(tap_event(0,move,true))
	touch._input(tap_event(1,touch.button_center("FIRE_RIGHT"),true))
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = move + Vector2(0,-50)
	drag.relative = Vector2(0,-50)
	touch._input(drag)
	if not touch.held("FIRE_RIGHT") or touch.move.y >= -0.1 or not touch.consume("FIRE"):
		fail("Simultaneous touch movement/fire failed")
		return
	touch._input(tap_event(1,touch.button_center("FIRE_RIGHT"),false))
	if touch.held("FIRE_RIGHT") or touch.move.y >= -0.1:
		fail("Releasing fire interrupted movement")
		return
	touch.clear_input()
	if not touch.move.is_zero_approx() or not touch.fingers.is_empty():
		fail("Touch reset retained inputs")
		return
	touch.free()
	var arena = load("res://arena.tscn").instantiate()
	arena.mobile_mode = true
	root.add_child(arena)
	for i in range(30):
		await physics_frame
	if not is_instance_valid(arena.player) or arena.bots.is_empty() or arena.supplies == null:
		fail("Gameplay failed to initialize")
		return
	var fixture = DESTRUCT.create(arena,Vector3(0,100,0),Vector3.ONE,Color.WHITE,3,"glass",true)
	if fixture.collision_layer != DESTRUCT.GLASS_LAYER or fixture.strike() or fixture.strike() or not fixture.strike() or fixture.collision_layer != 0 or fixture.visual.visible:
		fail("Destructible glass durability/collision failed")
		return
	fixture.reset_damage()
	if fixture.remaining != 3 or fixture.collision_layer != DESTRUCT.GLASS_LAYER or not fixture.visual.visible:
		fail("Destructible reset failed")
		return
	fixture.queue_free()
	var candidates: Array[Vector3] = []
	for x in range(8):
		for z in range(8):
			candidates.append(Vector3(x*4,0,z*4))
	candidates.append(candidates[0])
	var pool: Array[Vector3] = arena.build_respawn_pool(candidates)
	var duplicates: Array[Vector3] = [Vector3.ZERO,Vector3.ZERO]
	if pool.size() != 20 or arena.build_respawn_pool(duplicates).size() != 1:
		fail("Respawn pool size incorrect")
		return
	var seen := {}
	for point in pool:
		if seen.has(point):
			fail("Duplicate respawn point")
			return
		seen[point]=true
	var supplies = arena.supplies
	supplies.reset()
	var drop_at := Vector3(0,20,0)
	supplies.points.assign([drop_at])
	supplies.schedule_drop(10.0)
	if supplies.drops.size() != 1 or not supplies.location_occupied(drop_at):
		fail("Supply drop failed")
		return
	supplies.schedule_drop(10.0)
	if supplies.drops.size() != 1:
		fail("Overlapping supply drop was allowed")
		return
	# Exercise real weapon input/reload state using normal gameplay functions.
	arena.ammo = 1
	arena.reserve_store[arena.marker_id] = 10
	arena.cooldown = 0.0
	arena.reload = 0.0
	arena.fire_requested = true
	arena.update_trigger(1.0/60.0,false,false)
	if arena.ammo != 0 or arena.reload <= 0.0:
		fail("Last round did not trigger reload")
		return
	# Let the real bot controller process several seconds of a local match.
	arena.countdown_left = 0.0
	arena.go_left = 0.0
	var starting := {}
	for bot in arena.bots:
		starting[bot.get_instance_id()] = bot.position
	for i in range(180):
		await physics_frame
	for bot in arena.bots:
		if not is_instance_valid(bot) or not bot.position.is_finite() or not bot.velocity.is_finite():
			fail("Bot movement produced invalid state")
			return
	var moved := false
	for bot in arena.bots:
		if starting.has(bot.get_instance_id()) and bot.position.distance_to(starting[bot.get_instance_id()]) > 0.05:
			moved = true
	if not moved:
		fail("Bot controller did not advance")
		return
	root.remove_child(arena)
	arena.queue_free()
	await process_frame
	print("GAMEPLAY_REGRESSION_OK")
	quit(0)
