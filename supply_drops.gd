extends Node3D

const PONDS := preload("res://map_ponds.gd")

const PICKUP := preload("res://supply_pickup.gd")
const LASER := preload("res://pickup_laser.gd")
const POINT_COUNT := 20
const FIRST_DROP := 10.0
const DROP_INTERVAL := 10.0
const MIN_DROP_SPACING := 2.0
const CLOAK_SECONDS := 30.0

var arena: Node3D
var points: Array[Vector3] = []
var drops: Dictionary = {}
var next_drop := FIRST_DROP
var serial := 0
var last_online_id := 0
var last_point := -1
var last_kind := -1
var item_pool: Array[int] = []
var notice := ""
var notice_left := 0.0

func _init(owner_arena: Node3D) -> void:
	arena = owner_arena

func reset() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	drops.clear()
	next_drop = FIRST_DROP
	last_point = -1
	last_kind = -1
	item_pool.clear()
	serial = 0
	last_online_id = 0
	notice_left = 0.0
	build_points()

func build_points() -> void:
	points.clear()
	var candidates: Array[Vector3] = []
	var outline: PackedVector2Array = arena.active_outline
	var edge: float = arena.arena_edge - 2.0
	for x in 21:
		for z in 21:
			var local := Vector2(lerpf(-edge, edge, x / 20.0), lerpf(-edge, edge, z / 20.0))
			if outline.is_empty() or Geometry2D.is_point_in_polygon(local, outline):
				candidates.append(Vector3(local.x, 0.0, local.y))
	if candidates.size() < POINT_COUNT:
		for x in 40:
			for z in 40:
				var local := Vector2(lerpf(-edge, edge, (x + 0.5) / 40.0), lerpf(-edge, edge, (z + 0.5) / 40.0))
				if Geometry2D.is_point_in_polygon(local, outline):
					candidates.append(Vector3(local.x, 0.0, local.y))
	if candidates.size() < POINT_COUNT and not outline.is_empty():
		var triangles := Geometry2D.triangulate_polygon(outline)
		for index in range(0, triangles.size(), 3):
			var a := outline[triangles[index]]
			var b := outline[triangles[index + 1]]
			var c := outline[triangles[index + 2]]
			for u in range(1, 8):
				for v in range(1, 9 - u):
					var sample := a + (b - a) * (u / 10.0) + (c - a) * (v / 10.0)
					candidates.append(Vector3(sample.x, 0, sample.y))
	candidates.assign(candidates.filter(func(point: Vector3):
		return not PONDS.submerged(Vector2(point.x, point.z), arena.pond_outlines, 0.5)))
	var body_ids := actor_rids(actors())
	var space := arena.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	while points.size() < POINT_COUNT and not candidates.is_empty():
		var best := -INF
		var chosen := 0
		for index in candidates.size():
			var candidate := candidates[index]
			var distance := -candidate.length_squared()
			if not points.is_empty():
				distance = INF
				for existing in points:
					distance = minf(distance, Vector2(candidate.x, candidate.z).distance_squared_to(Vector2(existing.x, existing.z)))
			if distance > best:
				best = distance
				chosen = index
		var position: Vector3 = candidates.pop_at(chosen)
		var ray := PhysicsRayQueryParameters3D.create(position + Vector3.UP * 240.0, position - Vector3.UP * 3.0, 1, body_ids)
		var ground := space.intersect_ray(ray)
		var surface: Vector3 = ground.get("position", position)
		position.y = maxf(15.0, surface.y + 9.0)
		points.append(position)

func actors() -> Array[CharacterBody3D]:
	var bodies: Array[CharacterBody3D] = [arena.player]
	bodies.append_array(arena.bots)
	if is_instance_valid(arena.opponent):
		bodies.append(arena.opponent)
	return bodies

func actor_rids(bodies: Array[CharacterBody3D]) -> Array[RID]:
	var ids: Array[RID] = []
	for body in bodies:
		ids.append(body.get_rid())
	return ids

func update_drops(delta: float) -> void:
	notice_left = maxf(0.0, notice_left - delta)
	var authoritative: bool = arena.online_client == null or arena.online_host
	var bodies := actors()
	var excluded := actor_rids(bodies)
	var space := arena.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	for id in drops.keys():
		var pickup: PICKUP = drops[id]
		pickup.advance(delta, space, excluded)
		if pickup.age >= pickup.lifetime or pickup.position.y < -2.0:
			remove_pickup(id)
		elif pickup.kind >= PICKUP.WEAPON_BASE:
			if pickup.landed and authoritative:
				bot_takes_weapon(id, pickup)
		elif authoritative and pickup.landed:
			var collector := closest_collector(pickup, bodies, space, excluded)
			if collector != null:
				collect(id, collector)
				if arena.online_client != null:
					arena.online_client.send(JSON.stringify({"g": [id, 0 if collector == arena.player else 1]}))
	if authoritative and not points.is_empty():
		schedule_drop(delta)
	for body in bodies:
		tick_effects(body, delta)

func schedule_drop(delta: float) -> void:
	next_drop -= delta
	if next_drop > 0.0001:
		return
	next_drop = DROP_INTERVAL
	var available: Array[int] = []
	for index in points.size():
		if not location_occupied(points[index]):
			available.append(index)
	if available.is_empty():
		return
	if available.size() > 1:
		available.erase(last_point)
	last_point = available.pick_random()
	serial += 1
	var item := next_item()
	var origin := points[last_point]
	spawn(serial, item, origin)
	if arena.online_client != null:
		arena.online_client.send(JSON.stringify({"d": [serial, item, origin.x, origin.y, origin.z]}))

func location_occupied(origin: Vector3) -> bool:
	var location := Vector2(origin.x, origin.z)
	var spacing_squared := MIN_DROP_SPACING * MIN_DROP_SPACING
	for pickup: PICKUP in drops.values():
		var start := Vector2(pickup.spawn_origin.x, pickup.spawn_origin.z)
		var current := Vector2(pickup.position.x, pickup.position.z)
		if location.distance_squared_to(start) < spacing_squared or location.distance_squared_to(current) < spacing_squared:
			return true
	return false

func next_item() -> int:
	if item_pool.is_empty():
		item_pool.assign(range(PICKUP.NAMES.size()))
		item_pool.shuffle()
		if item_pool.back() == last_kind:
			var swap_index := randi_range(0, item_pool.size() - 2)
			item_pool[-1] = item_pool[swap_index]
			item_pool[swap_index] = last_kind
	last_kind = item_pool.pop_back()
	return last_kind

func spawn_weapon_drop(weapon: int, origin: Vector3, seconds: float) -> void:
	serial += 1
	spawn(serial, PICKUP.WEAPON_BASE + weapon, origin)
	drops[serial].lifetime = seconds

# Nearest landed weapon drop within prompt range of the player, or null.
func nearest_weapon_drop() -> PICKUP:
	var best: PICKUP
	var best_distance := PICKUP.WEAPON_PROMPT_RANGE
	for pickup: PICKUP in drops.values():
		if pickup.kind < PICKUP.WEAPON_BASE or not pickup.landed:
			continue
		var distance: float = arena.player.global_position.distance_to(pickup.global_position - Vector3.UP * PICKUP.REST_HEIGHT)
		if distance <= best_distance:
			best = pickup
			best_distance = distance
	return best

func nearest_weapon_drop_for(point: Vector3, limit: float) -> PICKUP:
	var best: PICKUP
	var best_distance := limit
	for pickup: PICKUP in drops.values():
		if pickup.kind < PICKUP.WEAPON_BASE or not pickup.landed:
			continue
		var distance := Vector2(point.x, point.z).distance_to(Vector2(pickup.position.x, pickup.position.z))
		if distance <= best_distance:
			best = pickup
			best_distance = distance
	return best

# Bots swap automatically when they walk over a weapon while still on the pistol.
func bot_takes_weapon(id: int, pickup: PICKUP) -> void:
	for bot in arena.bots:
		if not is_instance_valid(bot) or bot.collision_layer == 0:
			continue
		if int(bot.get_meta("marker", 7)) != arena.MARKERS.PISTOL:
			continue
		if Vector2(bot.position.x, bot.position.z).distance_to(Vector2(pickup.position.x, pickup.position.z)) <= PICKUP.BOT_PICKUP_RANGE:
			arena.bot_ai.equip(bot, pickup.kind - PICKUP.WEAPON_BASE)
			remove_pickup(id)
			if arena.online_client != null:
				arena.online_client.send(JSON.stringify({"g": [id, 0]}))
			return

func closest_collector(pickup: PICKUP, bodies: Array[CharacterBody3D], space: PhysicsDirectSpaceState3D, excluded: Array[RID]) -> CharacterBody3D:
	var closest: CharacterBody3D
	var best := PICKUP.COLLECT_RADIUS * PICKUP.COLLECT_RADIUS
	for body in bodies:
		if arena.online_coop and (body.collision_layer == 0 or (body != arena.player and body != arena.opponent)):
			continue
		if body == arena.player and arena.player_respawn_left > 0.0:
			continue
		if body == arena.opponent and not arena.has_opponent_pose:
			continue
		var foot: Vector3 = arena.opponent_target if body == arena.opponent else body.global_position
		var center := foot + Vector3.UP * 0.38
		var distance := center.distance_squared_to(pickup.global_position)
		if distance > best:
			continue
		var query := PhysicsRayQueryParameters3D.create(center, pickup.global_position, 1, excluded)
		if space.intersect_ray(query).is_empty():
			closest = body
			best = distance
	return closest

func spawn(id: int, kind: int, origin: Vector3) -> void:
	var pickup := PICKUP.new()
	pickup.setup(id, kind, origin)
	add_child(pickup)
	drops[id] = pickup

func remove_pickup(id: int) -> void:
	drops[id].queue_free()
	drops.erase(id)

func receive(dropped: Array, collected: Array) -> void:
	if arena.online_host:
		# The host decides every pickup except weapon swaps, which the guest reports.
		for entry in collected:
			var taken := int(entry[0])
			if drops.has(taken) and drops[taken].kind >= PICKUP.WEAPON_BASE:
				remove_pickup(taken)
		return
	for entry in dropped:
		var id := int(entry[0])
		if id <= last_online_id:
			continue
		var origin := Vector3(entry[2], entry[3], entry[4])
		if absf(origin.x) > arena.arena_edge or absf(origin.z) > arena.arena_edge or origin.y < 9.0 or origin.y > 249.0:
			continue
		last_online_id = id
		spawn(id, int(entry[1]), origin)
	for entry in collected:
		var id := int(entry[0])
		if drops.has(id):
			collect(id, arena.player if entry[1] == 1 else arena.opponent)

func collect(id: int, body: CharacterBody3D) -> void:
	var pickup: PICKUP = drops[id]
	apply(body, pickup.kind, id)
	remove_pickup(id)

func apply(body: CharacterBody3D, kind: int, id: int) -> void:
	match kind:
		PICKUP.Kind.ARMOR:
			body.set_meta("armor_hits", 3)
			if body == arena.player:
				arena.update_hit_counter()
		PICKUP.Kind.AMMO:
			body.set_meta("rapid_fire", true)
		PICKUP.Kind.LASER:
			equip_laser(body, id % PICKUP.LASER_COLORS.size())
		PICKUP.Kind.ENERGY:
			arena.heal_from_pickup(body, false)
		PICKUP.Kind.CAPE:
			body.set_meta("cloak_seconds", CLOAK_SECONDS)
			if body.has_meta("paint_sprite"):
				body.get_meta("paint_sprite").hide()
		PICKUP.Kind.FIRST_AID:
			arena.heal_from_pickup(body, true)
	if body == arena.player:
		notice = PICKUP.NAMES[kind]
		notice_left = 2.5

func equip_laser(body: CharacterBody3D, color_index: int) -> void:
	var old: Node = body.get_meta("pickup_laser") if body.has_meta("pickup_laser") else null
	if is_instance_valid(old):
		old.queue_free()
	var laser := LASER.new()
	body.add_child(laser)
	laser.top_level = true
	laser.setup(PICKUP.LASER_COLORS[color_index])
	laser.hide()
	body.set_meta("pickup_laser", laser)
	body.set_meta("laser_color", color_index)

func trace_laser(body: CharacterBody3D, origin: Vector3, target: Vector3) -> void:
	var laser: LASER = body.get_meta("pickup_laser") if body.has_meta("pickup_laser") else null
	if is_instance_valid(laser):
		var hit: Dictionary = arena.trace(origin, target, body.get_rid())
		laser.aim(origin, hit.get("position", target))

func update_player_laser() -> void:
	var player: CharacterBody3D = arena.player
	if not player.has_meta("pickup_laser"):
		return
	if arena.player_respawn_left > 0.0:
		player.get_meta("pickup_laser").hide()
		return
	var muzzle: Vector3 = arena.marker_view.muzzle.global_position
	var view: Camera3D = arena.camera
	var start := view.global_position
	var far := start - view.global_basis.z * 70.0
	var hit: Dictionary = arena.trace(start, far, player.get_rid())
	trace_laser(player, muzzle, hit.get("position", far))

func tick_effects(body: CharacterBody3D, delta: float) -> void:
	var cloak := float(body.get_meta("cloak_seconds", 0.0))
	if cloak > 0.0:
		cloak = maxf(0.0, cloak - delta)
		body.set_meta("cloak_seconds", cloak)
		if cloak == 0.0 and body.has_meta("paint_sprite"):
			body.get_meta("paint_sprite").show()
	if body == arena.opponent and body.has_meta("pickup_laser"):
		var facing: Vector3 = body.get_meta("duel_facing", Vector3.FORWARD)
		var origin := body.global_position + Vector3.UP * (0.72 if body.get_meta("crouched") else 1.22)
		update_other_laser(body, origin + facing * 0.33, origin + facing * 48.0)

func update_other_laser(body: CharacterBody3D, origin: Vector3, target: Vector3) -> void:
	if not body.has_meta("pickup_laser"):
		return
	if float(body.get_meta("cloak_seconds", 0.0)) > 0.0:
		body.get_meta("pickup_laser").hide()
	else:
		trace_laser(body, origin, target)
