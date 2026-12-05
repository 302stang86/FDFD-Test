extends RefCounted
# Dance emotes. The view steps out of the marker camera to watch your character;
# moving, jumping, crouching, firing or being hit ends it.

const BOT_MODEL := preload("res://bot_model.gd")
const CLIPS := ["dance1", "dance2", "dance3", "dance4", "dance5", "dance6", "pose1", "pose2"]
const DISTANCE := 3.0
const EYE := 1.45

var arena: Node3D
var figure: BOT_MODEL
var view: Camera3D
var next := 0

func _init(host: Node3D) -> void:
	arena = host

func active() -> bool:
	return is_instance_valid(figure)

func allowed() -> bool:
	return arena.online_client == null and arena.outcome.is_empty() and arena.countdown_left <= 0.0 \
		and arena.player_respawn_left <= 0.0 and arena.player.is_on_floor() and not arena.player.climbing and not arena.crouched

# Starts dancing, or moves on to the next dance if already dancing.
func press() -> void:
	if not allowed():
		return
	if not active():
		start()
	figure.set_emote(CLIPS[next])
	next = (next + 1) % CLIPS.size()

func start() -> void:
	var player: CharacterBody3D = arena.player
	var head := player.global_position + Vector3.UP * EYE
	# Film from the front where there is room, otherwise from the clearest side.
	var forward := -player.global_basis.z
	var best := forward
	var reach := 0.0
	for angle in [0.0, 0.7, -0.7, 1.57, -1.57, PI]:
		var direction := forward.rotated(Vector3.UP, angle)
		var hit: Dictionary = arena.trace(head, head + direction * (DISTANCE + 0.25), player.get_rid())
		var clear: float = DISTANCE if hit.is_empty() else head.distance_to(hit.position) - 0.25
		if clear > reach + 0.4:
			best = direction
			reach = clear
		if reach >= DISTANCE:
			break
	figure = BOT_MODEL.new()
	arena.add_child(figure)
	figure.setup(arena.player_skin, false, arena.dev_bot if arena.dev_bot != null and arena.player_skin == arena.dev_bot.slot else null)
	figure.global_position = player.global_position
	figure.update_motion(best, 0.0, 0.0)
	view = Camera3D.new()
	arena.add_child(view)
	view.global_position = head + best * maxf(reach, 0.8)
	view.look_at(player.global_position + Vector3.UP * 0.85)
	view.current = true
	arena.marker_view.hide()
	arena.crosshair.hide()
	arena.set_scope(false)

func stop() -> void:
	if not active():
		return
	figure.queue_free()
	figure = null
	view.queue_free()
	view = null
	arena.camera.current = true
	if arena.player_respawn_left <= 0.0:
		arena.marker_view.show()
		arena.crosshair.show()
