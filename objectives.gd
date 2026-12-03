extends RefCounted

# Capture the Flag and King of the Hill zones from map-editor flags.
# Red flag: Team B's (opponents) flag, captured by Team A (the player's team).
# Blue flag: Team A's flag, captured by Team B. Green flag: King of the Hill, either team captures.
# The capture timer runs while only one side is inside, pauses when a defender is inside, and
# resets to the full time when every capturer has left or been tagged out.
const CAPTURE_SECONDS := 60.0
const HEIGHT_TOLERANCE := 3.0
const TEAM_NAMES := ["Team A", "Team B"]
const FLAG_NAMES := {"flag_red": "Red flag", "flag_blue": "Blue flag", "flag_green": "Green hill"}

var arena: Node3D
var zones: Array[Dictionary] = []
var winner := -1

func _init(owner_arena: Node3D) -> void:
	arena = owner_arena

const DEFAULT_RADIUS := {"flag_red": 6.0, "flag_blue": 6.0, "flag_green": 7.0}

var auto_nodes: Array[Node] = []

# Rule 2 is Capture the Flag (red and blue flags), rule 3 is King of the Hill (green flag).
func wanted_flags() -> Array[String]:
	if arena.rule_mode == 2:
		return ["flag_red", "flag_blue"]
	if arena.rule_mode == 3:
		return ["flag_green"]
	return []

func reset() -> void:
	for node in auto_nodes:
		if is_instance_valid(node):
			node.queue_free()
	auto_nodes.clear()
	zones.clear()
	winner = -1
	var wanted := wanted_flags()
	var found := {}
	for node in arena.get_tree().get_nodes_in_group("objective_flag"):
		if not is_instance_valid(node) or not arena.is_ancestor_of(node) or node.has_meta("ghost"):
			continue
		var id := String(node.get_meta("flag_id", ""))
		node.visible = wanted.has(id)
		if not wanted.has(id) or found.has(id):
			continue
		found[id] = true
		add_zone(id, node.global_position, float(node.get_meta("capture_radius", 6.0)))
	for id in wanted:
		if not found.has(id):
			add_default_flag(id)

func add_zone(id: String, point: Vector3, radius: float) -> void:
	var attackers: Array = [0, 1] if id == "flag_green" else ([0] if id == "flag_red" else [1])
	var timers := {}
	for team in attackers:
		timers[team] = CAPTURE_SECONDS
	zones.append({"id": id, "point": point, "radius": radius, "attackers": attackers, "timers": timers, "state": ""})

# Maps without the needed flag get one near each team's spawn (hill at the center).
func add_default_flag(id: String) -> void:
	var home := Vector2(arena.spawn.x, arena.spawn.z)
	if home.length() < 8.0:
		home = Vector2(0.0, 14.0)
	var at := Vector2.ZERO
	if id == "flag_blue":
		at = home * 0.7
	elif id == "flag_red":
		at = -home * 0.7
	var ground: Dictionary = arena.trace(Vector3(at.x, 40.0, at.y), Vector3(at.x, -5.0, at.y), arena.player.get_rid())
	var height: float = ground.get("position", Vector3(at.x, 0.0, at.y)).y
	var radius: float = DEFAULT_RADIUS[id]
	var node: Node3D = arena.STREET_PROPS.new().place(arena, id, at, 0.0, height, 1.0, false, radius)
	if node != null:
		auto_nodes.append(node)
	add_zone(id, Vector3(at.x, height, at.y), radius)

func snapshot() -> Array:
	var values := [winner, -1.0, -1.0, -1.0, -1.0]
	for zone in zones:
		var timers: Dictionary = zone["timers"]
		match zone["id"]:
			"flag_red": values[1] = snappedf(timers[0], 0.1)
			"flag_blue": values[2] = snappedf(timers[1], 0.1)
			"flag_green":
				values[3] = snappedf(timers[0], 0.1)
				values[4] = snappedf(timers[1], 0.1)
	return values

# The guest never runs the capture itself; it shows the host's timers and result.
func apply_snapshot(values) -> void:
	if not values is Array or values.size() != 5:
		return
	winner = clampi(int(values[0]), -1, 1)
	for zone in zones:
		var parts: Array[String] = []
		var picks: Array = [[1, 0]] if zone["id"] == "flag_red" else ([[2, 1]] if zone["id"] == "flag_blue" else [[3, 0], [4, 1]])
		for pick in picks:
			var remaining := clampf(float(values[pick[0]]), 0.0, CAPTURE_SECONDS)
			zone["timers"][pick[1]] = remaining
			if remaining < CAPTURE_SECONDS - 0.05:
				parts.append("%s capturing %d s" % [TEAM_NAMES[pick[1]], ceili(remaining)])
		zone["state"] = ", ".join(parts)

func active() -> bool:
	return not zones.is_empty()

func inside(body: Node3D, zone: Dictionary) -> bool:
	var point: Vector3 = zone["point"]
	var offset: Vector3 = body.global_position - point
	return Vector2(offset.x, offset.z).length() <= float(zone["radius"]) and absf(offset.y) <= HEIGHT_TOLERANCE

func count_in(zone: Dictionary, team: int) -> int:
	var total := 0
	if team == 0 and arena.player_respawn_left <= 0.0 and arena.health > 0 and inside(arena.player, zone):
		total += 1
	for bot in arena.bots:
		if is_instance_valid(bot) and bot.collision_layer != 0 and int(bot.get_meta("team", 1)) == team and inside(bot, zone):
			total += 1
	if arena.online_client != null and is_instance_valid(arena.opponent) and arena.has_opponent_pose and arena.opponent.collision_layer != 0:
		if team == (0 if arena.online_coop else 1) and inside(arena.opponent, zone):
			total += 1
	return total

func update(delta: float) -> void:
	if zones.is_empty() or winner >= 0:
		return
	for zone in zones:
		var present := [count_in(zone, 0), count_in(zone, 1)]
		var states: Array[String] = []
		for team in zone["attackers"]:
			var rivals: int = present[1 - team]
			if present[team] == 0:
				zone["timers"][team] = CAPTURE_SECONDS
			elif rivals > 0:
				states.append("%s contested" % TEAM_NAMES[team])
			else:
				zone["timers"][team] = maxf(0.0, float(zone["timers"][team]) - delta)
				states.append("%s capturing %d s" % [TEAM_NAMES[team], ceili(zone["timers"][team])])
				if zone["timers"][team] <= 0.0:
					winner = team
					return
		zone["state"] = ", ".join(states)

func status() -> String:
	var parts: Array[String] = []
	for zone in zones:
		var text: String = zone["state"]
		parts.append("%s: %s" % [FLAG_NAMES[zone["id"]], text if not text.is_empty() else "held"])
	return "   |   ".join(parts)

# A point inside a zone for a bot to head for, or Vector3.INF when the map has no flags.
# Attackers go to enemy flags and hills; defenders guard their own flag or the hill.
func goal_for(team: int, defend: bool) -> Vector3:
	var attack: Array[Dictionary] = []
	var guard: Array[Dictionary] = []
	for zone in zones:
		if zone["id"] == "flag_green":
			attack.append(zone)
			guard.append(zone)
		elif zone["attackers"].has(team):
			attack.append(zone)
		else:
			guard.append(zone)
	var pool := guard if defend else attack
	if pool.is_empty():
		pool = attack if defend else guard
	if pool.is_empty():
		return Vector3.INF
	var zone: Dictionary = pool.pick_random()
	var angle := randf() * TAU
	var spread := float(zone["radius"]) * 0.55 * sqrt(randf())
	var point: Vector3 = zone["point"]
	return Vector3(point.x + cos(angle) * spread, point.y, point.z + sin(angle) * spread)
