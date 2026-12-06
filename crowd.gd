extends RefCounted
# Civilians who wander the arena, run or hide from gunfire, can be tagged out and come back
# somewhere else. They are never part of the teams, the score or the minimap.

const PROFILES := preload("res://npc_profiles.gd")
const MODEL := preload("res://civilian_model.gd")
const TRAVERSAL := preload("res://arena_traversal.gd")
const MAP_LAYOUT := preload("res://map_layout.gd")
const PONDS := preload("res://map_ponds.gd")
const COUNTS := [10, 15, 20] # small, medium, large
const LAYER := 1 << 16 # hit by paint, but never blocks the player or bots
const WALK_SPEED := 1.45
const RUN_SPEED := 4.3
const CROUCH_SPEED := 1.5
const RESPAWN_SECONDS := 5.0
const HEARING_SCALE := 1.35
const MIN_HEARING := 14.0
const IMPACT_RADIUS := 7.0
const CALM_SECONDS := 6.0
const NEW_AREA := 25.0
const CLIMB_CHANCE := 0.12
const WAYPOINT_REACH := 0.2

class Civilian:
	var body: CharacterBody3D
	var model: MODEL
	var variant := 0
	var profile: Dictionary = {}
	var mode := "idle" # idle, walk, run, hide
	var wait := 0.0
	var path := PackedVector3Array()
	var path_index := 0
	var goal := Vector3.INF
	var threat := Vector3.INF
	var scared := 0.0
	var react := 0.0
	var crouched := false
	var facing := Vector3.BACK
	var jump_left := 0.0
	var jump_direction := Vector3.ZERO
	var checked := Vector3.ZERO
	var check_left := 1.5
	var ladder := {} # {point, top} while above a ladder
	var next_ladder := {} # ladder being walked to
	var climb := [] # remaining kinematic waypoints
	var climb_left := 0.0
	var roof_left := 0.0

var arena: Node3D
var members: Array[Civilian] = []
var fallen: Array[Dictionary] = [] # {left, body}
var pending: Array[Dictionary] = [] # {left, from, variant}
var paths_left := 0
var profiles: Array = []

func _init(host: Node3D) -> void:
	arena = host

func target_count() -> int:
	if arena.online_client != null:
		return 0
	if arena.map_id <= arena.URBAN_MAP or arena.custom_layout.is_empty():
		return COUNTS[1]
	return COUNTS[clampi(MAP_LAYOUT.size_index(arena.custom_layout), 0, 2)]

func reset() -> void:
	for civilian in members:
		civilian.body.collision_layer = 0
		civilian.body.queue_free()
	for entry in fallen:
		entry.body.queue_free()
	members.clear()
	fallen.clear()
	pending.clear()
	profiles = PROFILES.load_profiles()
	var variants := profiles.duplicate()
	variants.shuffle()
	var taken: Array[Vector3] = [arena.player.position]
	for bot in arena.bots:
		taken.append(bot.position)
	for index in target_count():
		var point := find_spawn(taken, Vector3.INF)
		var profile: Dictionary = variants[index % variants.size()]
		var variant: int = int(profile.variants.pick_random())
		if point.is_finite():
			taken.append(point)
			spawn(point, variant, profile)
		else:
			pending.append({"left": 1.0 + index * 0.1, "from": Vector3.INF, "variant": variant, "profile": profile})

func nav_map() -> RID:
	return arena.bot_ai.nav_region.get_navigation_map()

func ground_points() -> Array[Vector3]:
	var ai = arena.bot_ai
	if not ai.indoor_ready:
		ai.find_indoor_points()
	return ai.indoor_points

func random_point() -> Vector3:
	var indoor := ground_points()
	# Open ground anywhere on the walkable mesh, but only where a real route leads.
	if randf() < 0.25 and not arena.respawn_candidates.is_empty():
		var anywhere := NavigationServer3D.map_get_random_point(nav_map(), 1, true)
		if not path_to(arena.respawn_candidates.pick_random(), anywhere).is_empty():
			return anywhere
	if not indoor.is_empty() and randf() < 0.45:
		return indoor.pick_random()
	if arena.respawn_candidates.is_empty():
		return Vector3.INF
	return arena.respawn_candidates.pick_random()

func has_room(point: Vector3) -> bool:
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 1.45, 0.7)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = 1 | PONDS.WALK_BARRIER | MAP_LAYOUT.PARTS.WINDOW_BARRIER
	query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.92)
	return arena.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

# A clear spot on the walkable mesh, spread out from `taken` and away from `avoid`.
func find_spawn(taken: Array[Vector3], avoid: Vector3) -> Vector3:
	var best := Vector3.INF
	var best_score := -INF
	var accepted := 0
	for attempt in 80:
		var point := random_point()
		if not point.is_finite():
			break
		var snapped := NavigationServer3D.map_get_closest_point(nav_map(), point)
		if Vector2(snapped.x - point.x, snapped.z - point.z).length() > 0.6 or absf(snapped.y - point.y) > 0.8:
			continue
		if not has_room(snapped):
			continue
		var nearest := 40.0
		for other in taken:
			nearest = minf(nearest, snapped.distance_to(other))
		if nearest < 2.0:
			continue
		var score := nearest + randf() * 8.0
		if avoid.is_finite():
			score += minf(snapped.distance_to(avoid), NEW_AREA) * 2.0
		if score > best_score:
			best = snapped
			best_score = score
		accepted += 1
		if accepted >= 10:
			break
	return best

func spawn(point: Vector3, variant: int, profile: Dictionary = {}) -> Civilian:
	var civilian := Civilian.new()
	var body := CharacterBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 1 | PONDS.WALK_BARRIER | MAP_LAYOUT.PARTS.WINDOW_BARRIER
	body.floor_snap_length = 0.3
	arena.add_bot_part(body, Vector3(0, 0.55, 0), Vector3(0.5, 0.95, 0.36))
	arena.add_bot_part(body, Vector3(0, 1.26, 0), Vector3(0.36, 0.42, 0.36))
	body.set_meta("civilian", true)
	civilian.model = MODEL.new()
	body.add_child(civilian.model)
	if profile.is_empty():
		profile = PROFILES.defaults()[0]
	civilian.profile = profile
	civilian.model.setup(variant,Color.html(profile.colors.pick_random()),Color.html(profile.bottoms.pick_random()))
	body.set_meta("npc_profile",profile.id)
	arena.add_child(body)
	body.position = point
	civilian.body = body
	civilian.variant = variant
	civilian.wait = randf_range(0.2, 3.0)
	civilian.checked = point
	civilian.facing = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	civilian.model.update_motion(civilian.facing, 0.0, 0.0)
	members.append(civilian)
	return civilian

func find(body: Object) -> Civilian:
	for civilian in members:
		if civilian.body == body:
			return civilian
	return null

# A shot or impact nearby frightens people.
func heard(point: Vector3, radius: float) -> void:
	var reach := maxf(radius * HEARING_SCALE, MIN_HEARING) if radius > IMPACT_RADIUS else radius
	for civilian in members:
		if civilian.body.position.distance_to(point) > reach:
			continue
		if civilian.scared <= 0.0:
			civilian.react = randf_range(0.1, 0.45) / float(civilian.profile.get("fear",1.0))
			civilian.mode = "idle"
			civilian.threat = point
			civilian.goal = Vector3.INF
		elif civilian.threat.distance_to(point) > 6.0:
			civilian.threat = point
			if civilian.mode == "hide" and not is_covered(civilian.body.position, point, civilian.body.get_rid()):
				civilian.goal = Vector3.INF
		civilian.scared = (CALM_SECONDS + randf_range(0.0, 2.0)) * float(civilian.profile.get("fear",1.0))

func tag(body: CharacterBody3D, point: Vector3, normal: Vector3, color: Color, source: Vector3) -> void:
	var civilian := find(body)
	if civilian == null:
		return
	civilian.model.paint(point, normal, color)
	members.erase(civilian)
	body.collision_layer = 0
	var duration := civilian.model.play_elimination()
	fallen.append({"left": duration, "body": body})
	pending.append({"left": RESPAWN_SECONDS, "from": body.position, "variant": civilian.variant, "profile": civilian.profile})
	heard(source, 20.0)
	heard(body.position, 12.0)

func update(delta: float) -> void:
	for index in range(fallen.size() - 1, -1, -1):
		fallen[index].left -= delta
		if fallen[index].left <= 0.0:
			fallen[index].body.queue_free()
			fallen.remove_at(index)
	for index in range(pending.size() - 1, -1, -1):
		var entry := pending[index]
		entry.left -= delta
		if entry.left > 0.0:
			continue
		var taken: Array[Vector3] = [arena.player.position]
		for bot in arena.bots:
			taken.append(bot.position)
		var point := find_spawn(taken, entry.from)
		if point.is_finite():
			spawn(point, entry.variant, entry.profile)
			pending.remove_at(index)
		else:
			entry.left = 1.0
	paths_left = 3
	for civilian in members:
		tick(civilian, delta)

func tick(civilian: Civilian, delta: float) -> void:
	var body := civilian.body
	if body.position.y < -12.0:
		var home := find_spawn([arena.player.position], body.position)
		if home.is_finite():
			body.position = home
			body.velocity = Vector3.ZERO
		return
	civilian.scared -= delta
	civilian.react -= delta
	civilian.wait -= delta
	civilian.roof_left -= delta
	civilian.jump_left = maxf(0.0, civilian.jump_left - delta)
	if not civilian.climb.is_empty():
		tick_climb(civilian, delta)
		return
	if civilian.scared > 0.0:
		if civilian.react <= 0.0 and not civilian.goal.is_finite():
			flee(civilian)
	else:
		if civilian.mode in ["run", "hide"]:
			civilian.mode = "idle"
			civilian.goal = Vector3.INF
			civilian.path.clear()
			civilian.wait = randf_range(0.5, 2.0)
		if civilian.mode == "idle" and civilian.wait <= 0.0 and paths_left > 0:
			wander(civilian)
	move(civilian, delta)

func path_to(from: Vector3, to: Vector3) -> PackedVector3Array:
	var path := NavigationServer3D.map_get_path(nav_map(), from, to, true)
	if path.is_empty() or Vector2(path[-1].x - to.x, path[-1].z - to.z).length() > 0.8 or absf(path[-1].y - to.y) > 0.9:
		return PackedVector3Array()
	return path

func head_for(civilian: Civilian, goal: Vector3, path: PackedVector3Array, mode: String) -> void:
	civilian.goal = goal
	civilian.path = path
	civilian.path_index = 1
	civilian.mode = mode
	civilian.checked = civilian.body.position
	civilian.check_left = 1.5

func wander(civilian: Civilian) -> void:
	paths_left -= 1
	var from := civilian.body.position
	if not civilian.ladder.is_empty() and civilian.roof_left <= 0.0:
		var back := path_to(from, civilian.ladder.top)
		if from.distance_to(civilian.ladder.top) < 0.6:
			var top: Vector3 = civilian.ladder.top
			var base: Vector3 = civilian.ladder.point
			start_climb(civilian, [Vector3(base.x, top.y, base.z), base])
			civilian.ladder = {}
		elif not back.is_empty():
			head_for(civilian, civilian.ladder.top, back, "walk")
		else:
			civilian.ladder = {}
		return
	if civilian.ladder.is_empty() and randf() < float(civilian.profile.get("climb",CLIMB_CHANCE)):
		var ladders: Array = arena.bot_ai.tactical_nodes.nodes.filter(func(node: Dictionary) -> bool:
			return node.kind == "climb" and from.distance_to(node.point) < 30.0)
		if not ladders.is_empty():
			var ladder: Dictionary = ladders.pick_random()
			var approach := path_to(from, ladder.point)
			if not approach.is_empty():
				head_for(civilian, ladder.point, approach, "walk")
				civilian.next_ladder = ladder
				return
	var goal := random_point()
	if not goal.is_finite():
		civilian.wait = 1.0
		return
	var path := path_to(from, goal)
	if path.is_empty() or from.distance_to(goal) < 3.0:
		civilian.wait = randf_range(0.2, 0.8)
		return
	civilian.next_ladder = {}
	head_for(civilian, goal, path, "walk")

func is_covered(point: Vector3, threat: Vector3, excluded: RID) -> bool:
	return arena.trace(point + Vector3.UP * 0.76, threat + Vector3.UP * 1.1, excluded).get("collider") is StaticBody3D

# Half the time look for somewhere out of sight to crouch, otherwise run well clear.
func flee(civilian: Civilian) -> void:
	if paths_left <= 0:
		return
	paths_left -= 1
	civilian.next_ladder = {}
	var from := civilian.body.position
	var threat := civilian.threat
	if randf() < 0.55:
		var options: Array[Vector3] = []
		for node in arena.bot_ai.tactical_nodes.nodes:
			if node.kind != "climb" and from.distance_to(node.point) < 14.0:
				options.append(node.point)
		options.shuffle()
		options.resize(mini(options.size(), 10))
		for index in 10:
			var spot := from + Vector3.FORWARD.rotated(Vector3.UP, index * TAU / 10.0) * (4.0 if index % 2 == 0 else 9.0)
			options.append(NavigationServer3D.map_get_closest_point(nav_map(), spot))
		options.sort_custom(func(a: Vector3, b: Vector3) -> bool: return from.distance_squared_to(a) < from.distance_squared_to(b))
		for spot in options:
			if spot.distance_to(threat) < 4.0 or not is_covered(spot, threat, civilian.body.get_rid()):
				continue
			var path := path_to(from, spot)
			if not path.is_empty():
				head_for(civilian, spot, path, "hide")
				return
	var best := Vector3.INF
	var best_path := PackedVector3Array()
	var best_score := -INF
	var tried := 0
	for attempt in 24:
		var point := random_point()
		if not point.is_finite():
			break
		var score := point.distance_to(threat) - from.distance_to(point) * 0.45
		if score <= best_score:
			continue
		var path := path_to(from, point)
		if path.is_empty():
			continue
		best = point
		best_path = path
		best_score = score
		tried += 1
		if tried >= 5:
			break
	if best.is_finite():
		head_for(civilian, best, best_path, "run")
	else:
		head_for(civilian, from, PackedVector3Array(), "hide")

func move(civilian: Civilian, delta: float) -> void:
	var body := civilian.body
	var travel := Vector3.ZERO
	while civilian.path_index < civilian.path.size():
		var offset := civilian.path[civilian.path_index] - body.position
		offset.y = 0.0
		if offset.length() > WAYPOINT_REACH:
			travel = offset.normalized()
			break
		civilian.path_index += 1
	var arrived := travel.is_zero_approx() and civilian.mode != "idle"
	if arrived:
		arrive(civilian)
	var crouching := civilian.mode == "hide" and civilian.goal.is_finite() and body.position.distance_to(civilian.goal) < 0.8
	set_crouched(civilian, crouching)
	var speed := float(civilian.profile.get("run",RUN_SPEED)) if civilian.scared > 0.0 and civilian.react <= 0.0 else float(civilian.profile.get("walk",WALK_SPEED))
	if civilian.crouched:
		speed = CROUCH_SPEED
	if not travel.is_zero_approx():
		civilian.facing = travel
		civilian.check_left -= delta
		if civilian.check_left <= 0.0:
			if body.position.distance_to(civilian.checked) < 0.35:
				civilian.path.clear()
				civilian.goal = Vector3.INF
				civilian.mode = "idle"
				civilian.wait = randf_range(0.1, 0.6)
				body.position = NavigationServer3D.map_get_closest_point(nav_map(), body.position) if not has_room(body.position) else body.position
			civilian.checked = body.position
			civilian.check_left = 1.5
	if not civilian.jump_direction.is_zero_approx():
		if body.is_on_floor() and civilian.jump_left < 0.85:
			civilian.jump_direction = Vector3.ZERO
		else:
			travel = civilian.jump_direction
			speed = TRAVERSAL.JUMP_TRAVEL_SPEED
	body.velocity.x = travel.x * speed
	body.velocity.z = travel.z * speed
	body.velocity.y -= TRAVERSAL.GRAVITY * delta
	if not TRAVERSAL.step_up(body, delta) and not civilian.crouched and body.is_on_floor() and civilian.jump_left <= 0.0 and not travel.is_zero_approx():
		if TRAVERSAL.can_jump(body, travel):
			civilian.jump_direction = travel
			body.velocity = travel * TRAVERSAL.JUMP_TRAVEL_SPEED + Vector3.UP * TRAVERSAL.JUMP_SPEED
			civilian.jump_left = 1.0
	body.move_and_slide()
	var motion := body.get_real_velocity()
	motion.y = 0.0
	civilian.model.update_motion(civilian.facing, motion.length(), delta)

func arrive(civilian: Civilian) -> void:
	civilian.path.clear()
	civilian.path_index = 0
	if civilian.mode == "walk":
		civilian.mode = "idle"
		civilian.wait = randf_range(0.8, 4.0)
		if not civilian.next_ladder.is_empty():
			var ladder: Dictionary = civilian.next_ladder
			civilian.next_ladder = {}
			if civilian.body.position.distance_to(ladder.point) < 0.9:
				var top: Vector3 = ladder.top
				var base: Vector3 = ladder.point
				civilian.ladder = ladder
				civilian.roof_left = randf_range(8.0, 18.0)
				start_climb(civilian, [Vector3(base.x, top.y, base.z), top])
		civilian.goal = Vector3.INF
	elif civilian.mode == "run":
		# Still frightened: pick another place further on.
		civilian.mode = "idle"
		civilian.goal = Vector3.INF
		civilian.react = randf_range(0.2, 0.8)
	elif civilian.mode == "hide" and civilian.goal.is_finite() and civilian.body.position.distance_to(civilian.goal) >= 0.8:
		civilian.goal = Vector3.INF

func start_climb(civilian: Civilian, points: Array) -> void:
	civilian.climb = points
	civilian.climb_left = 6.0
	civilian.model.climbing = true
	set_crouched(civilian, false)

func tick_climb(civilian: Civilian, delta: float) -> void:
	var body := civilian.body
	civilian.climb_left -= delta
	body.velocity = Vector3.ZERO
	var target: Vector3 = civilian.climb[0]
	body.position = body.position.move_toward(target, 2.6 * delta)
	civilian.model.update_motion(civilian.facing, 0.0, delta)
	if body.position.distance_to(target) < 0.05:
		civilian.climb.pop_front()
	if civilian.climb_left <= 0.0:
		civilian.climb.clear()
		civilian.ladder = {}
	if civilian.climb.is_empty():
		civilian.model.climbing = false
		civilian.mode = "idle"
		civilian.goal = Vector3.INF
		civilian.wait = randf_range(0.5, 2.0)

func set_crouched(civilian: Civilian, enabled: bool) -> void:
	if civilian.crouched == enabled:
		return
	civilian.crouched = enabled
	var ratio := 0.7 if enabled else 1.0
	for part in 2:
		var collider := civilian.body.get_child(part) as CollisionShape3D
		collider.position.y = [0.55, 1.26][part] * ratio
		(collider.shape as BoxShape3D).size.y = [0.95, 0.42][part] * ratio
	civilian.model.set_crouching(enabled)
