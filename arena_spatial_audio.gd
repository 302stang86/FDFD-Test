extends Node3D
# Original procedural footstep sound; no third-party assets or native extensions.
const MARKERS := preload("res://marker_catalog.gd")
const MAX_VOICES := 32
const FOOT_RANGE := 18.0
const SHOT_RANGES := [36.0, 42.0, 50.0, 34.0, 38.0, 40.0, 18.0, 32.0]
const PITCHES := [1.0, 1.0, 1.0, 1.16, 0.95, 1.09, 1.26, 1.05]
var step_stream: AudioStreamWAV
var impact_streams := {}
var step_state: Dictionary = {}

func _ready() -> void:
	step_stream = make_step()
	for kind in ["glass", "metal", "wood", "brick", "concrete", "rubber", "ceramic"]:
		impact_streams[kind] = make_impact(kind)

static func make_step() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 27191
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var data := PackedByteArray()
	var count := 2425
	data.resize(count * 2)
	var previous := 0.0
	for i in count:
		var t := float(i) / 22050.0
		previous = lerpf(previous, rng.randf_range(-1.0, 1.0), 0.32)
		var envelope := exp(-t * 40.0) * minf(1.0, t * 550.0)
		var sample := (previous * 0.62 + sin(t * TAU * 103.0) * 0.38) * envelope
		data.encode_s16(i * 2, roundi(clampf(sample, -1.0, 1.0) * 26000.0))
	wav.data = data
	return wav

func play_at(point: Vector3, listener: Vector3, stream: AudioStream, radius: float, volume: float, pitch: float, unit: float) -> void:
	if not point.is_finite() or not listener.is_finite() or point.distance_squared_to(listener) >= radius * radius or get_child_count() >= MAX_VOICES:
		return
	var voice := AudioStreamPlayer3D.new()
	voice.stream = stream
	voice.volume_db = volume
	voice.pitch_scale = pitch
	voice.unit_size = unit
	voice.max_distance = radius
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	voice.max_db = 0.0
	voice.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	add_child(voice)
	voice.global_position = point
	voice.finished.connect(voice.queue_free)
	voice.play()

func shot(point: Vector3, marker: int, listener: Vector3, stream: AudioStream) -> void:
	if marker < 0 or marker >= SHOT_RANGES.size():
		return
	play_at(point, listener, stream, SHOT_RANGES[marker], -15.0 if marker == MARKERS.SCOUT else -7.0, PITCHES[marker], 5.0)

func update_steps(actors: Array, listener: Vector3, delta: float, active: bool) -> void:
	var seen: Dictionary = {}
	for actor in actors:
		if not is_instance_valid(actor) or not actor.visible or actor.collision_layer == 0:
			continue
		var id: int = actor.get_instance_id()
		seen[id] = true
		var p: Vector3 = actor.global_position
		var old: Dictionary = step_state.get(id, {"p": p, "travel": 0.0})
		var offset: Vector3 = p - old["p"]
		var distance := Vector2(offset.x, offset.z).length()
		var crouching: bool = actor.get_meta("crouched", false)
		var travel: float = old["travel"]
		# Reject teleport/respawn and vertical-only motion, and avoid footsteps while paused.
		if not active or delta <= 0.0 or distance > 2.0 or absf(offset.y) > 0.6:
			travel = 0.0
		elif distance > 0.001 and absf(offset.y) <= distance * 1.2 + 0.025:
			travel += distance
			var stride := 0.85 if crouching else 1.25
			if travel >= stride:
				travel = fmod(travel, stride)
				play_at(p + Vector3.UP * 0.12, listener, step_stream, FOOT_RANGE * (0.55 if crouching else 1.0), -17.0 if crouching else -9.0, randf_range(0.87, 1.13), 2.5)
		step_state[id] = {"p": p, "travel": travel}
	for id in step_state.keys():
		if not seen.has(id):
			step_state.erase(id)

func material_impact(point: Vector3, listener: Vector3, kind: String, broken: bool) -> void:
	var stream: AudioStream = impact_streams.get(kind, impact_streams.get("concrete", step_stream))
	play_at(point, listener, stream, 28.0 if broken else 16.0, -5.0 if broken else -13.0, randf_range(0.9, 1.1), 3.5)

static func make_impact(kind: String) -> AudioStreamWAV:
	var frequencies := {"glass": 2600.0, "metal": 1650.0, "wood": 290.0, "brick": 470.0, "concrete": 210.0, "rubber": 90.0, "ceramic": 1300.0}
	var hz: float = frequencies.get(kind, 210.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 14397
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(3300 * 2)
	for i in 3300:
		var t := float(i) / 22050.0
		var envelope := exp(-t * (25.0 if kind in ["glass","metal"] else 55.0))
		var value := (sin(t * TAU * hz) * 0.38 + rng.randf_range(-0.6,0.6)) * envelope
		data.encode_s16(i * 2, roundi(clampf(value,-1.0,1.0)*24000.0))
	wav.data = data
	return wav
