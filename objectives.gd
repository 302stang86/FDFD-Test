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

func reset() -> void:
	zones.clear()
	winner = -1
	for node in arena.get_tree().get_nodes_in_group("objective_flag"):
		if not is_instance_valid(node) or not arena.is_ancestor_of(node) or node.has_meta("ghost"):
			continue
		var id := String(node.get_meta("flag_id", ""))
		var attackers: Array = [0, 1] if id == "flag_green" else ([0] if id == "flag_red" else [1])
		var timers := {}
		for team in attackers:
			timers[team] = CAPTURE_SECONDS
		zones.append({"id": id, "point": node.global_position, "radius": float(node.get_meta("capture_radius", 6.0)),
			"attackers": attackers, "timers": timers, "state": ""})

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
