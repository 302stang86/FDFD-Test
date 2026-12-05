extends Node3D

const TRAVERSAL := preload("res://arena_traversal.gd")
const SPEED := 5.0
const CROUCH_SPEED := 2.65
const STANDING_HEIGHT := 1.5
const CROUCH_HEIGHT := 1.0
const STANDING_EYE := 1.35
const CROUCH_EYE := 0.85
const PONDS := preload("res://map_ponds.gd")
const KEY_BINDINGS := preload("res://key_bindings.gd")
const LOOK := 0.0025
const MOBILE_LOOK := 0.0013
const MOBILE_YAW_GAIN := 1.35
const MOBILE_PITCH_GAIN := 1.2
const AIM_SNAP_RANGE := 40.0
const AIM_SNAP_CONE := 0.12
const AIM_SNAP_CONE_ZOOMED := 0.17
const AIM_SNAP_RATE := 5.0
const COUNTDOWN_DURATION := 3.0
const GO_DURATION := 0.55
const MAX_HEALTH := 5
const TIMED_SECONDS := 180.0
const FLAG_MODE_SECONDS := 300.0
const TIMED_RESPAWN_HITS := 3
const TIMED_RESPAWN_SECONDS := 3.0
const RESPAWN_POINT_COUNT := 20
const PREFERRED_RESPAWN_DISTANCE := 24.0
const TOUCH_CONTROLS := preload("res://touch_controls.gd")
const ARENA_SIZE := 96.0
const URBAN_MAP := 2
const URBAN_BORDER := preload("res://urban_border.gd")
const ARENA_EDGE := ARENA_SIZE / 2.0
const ROSTER := preload("res://character_roster.gd")
const DEV_BOT := preload("res://dev_bot.gd")
const BOT_AI := preload("res://bot_ai.gd")
const CROWD := preload("res://crowd.gd")
const PLAYER_EMOTE := preload("res://player_emote.gd")
const BOT_MODEL := preload("res://bot_model.gd")
const ARENA_SCENERY := preload("res://arena_scenery.gd")
const STREET_PROPS := preload("res://street_props.gd")
const PLAYER_BODY := preload("res://player_body.gd")
const CONDITIONS := preload("res://arena_conditions.gd")
const SUPPLY_DROPS := preload("res://supply_drops.gd")
const MAP_LAYOUT := preload("res://map_layout.gd")
const SPLAT_SECONDS := 4.0
const PAINT_SPLAT := preload("res://paint_splat.gd")
const DESTRUCT := preload("res://destructible_prop.gd")
const BULLET_IMPACT := preload("res://bullet_impact.gd")
const LAUNCHER_SPLIT_DISTANCE := 1.0
const LAUNCHER_SPREAD_RADIUS := 0.34
const PROJECTILE_VOLLEY_HIT_CAP := 1
const CROSSHAIR := preload("res://crosshair.gd")
const SCOPE_VIEW := preload("res://scope_view.gd")
const PLAYER_PAINT := Color("#a51b20")
const BOT_PAINT := Color("#a51b20")
const SHOT_SOUNDS: Array[AudioStream] = [
	preload("res://assets/opengameart/audio/sks.wav"),
	preload("res://assets/opengameart/audio/mosin.wav"),
	preload("res://assets/opengameart/audio/shotty.wav"),
]
const CONTAINER_COVER: Array[PackedScene] = [
	preload("res://assets/opengameart/industrial/shipping-container-a.glb"),
	preload("res://assets/opengameart/industrial/shipping-container-b.glb"),
]
const MARKERS := preload("res://marker_catalog.gd")
const MARKER_VIEW := preload("res://marker_view.gd")
const OBJECTIVES := preload("res://objectives.gd")
const PROJECTILE_SPEEDS := MARKERS.SPEEDS

class LauncherBurst:
	var hits: Dictionary = {}

	func register(target: Node3D) -> bool:
		var id := target.get_instance_id()
		var count := int(hits.get(id, 0))
		if count >= PROJECTILE_VOLLEY_HIT_CAP:
			return false
		hits[id] = count + 1
		return true

class Paintball:
	var mesh: MeshInstance3D
	var velocity: Vector3
	var excluded: RID
	var color: Color
	var team: int
	var source: Vector3
	var can_split := false
	var burst: LauncherBurst
	var distance_left := 70.0

signal menu_requested

const MAGAZINES := MARKERS.MAGAZINES
const RELOAD_TIMES := MARKERS.RELOADS
const SHOT_INTERVALS := MARKERS.INTERVALS

var marker_id := 7
var edge_glow := 0.0
var edge_glow_nodes: Array[TextureRect] = []
const GLOW_HIT := 0.65
const GLOW_HALF := 0.33
const GLOW_WIDTH := 0.10
const FALL_STORY := 2.5
const FALL_DAMAGE_DROP := FALL_STORY * 3.0 - 0.1
const FALL_WARNING_DROP := FALL_STORY * 2.0 - 0.1
var primary_id := -1
var ammo_store := {}
var reserve_store := {}
var stamina := 100.0
var sprint_locked := false
const SPRINT_SPEED := 7.0
const RESERVE_MAGAZINES := 4
var map_id := 0
var menu_preview := false
var outfit_color := Color("#63774b")
var custom_layout: Dictionary = {}
var arena_edge := ARENA_EDGE
var active_outline := PackedVector2Array()
var cheats: Dictionary = {} # set by the menu once cheat mode is unlocked
var shot_audio: AudioStreamPlayer
const SPATIAL_AUDIO := preload("res://arena_spatial_audio.gd")
var spatial_audio: SPATIAL_AUDIO

func magazine_size() -> int:
	return MAGAZINES[marker_id]

var player: CharacterBody3D
var player_collider: CollisionShape3D
var standing_capsule: CapsuleShape3D
var crouching_capsule: CapsuleShape3D
var crouched := false
var camera: Camera3D
var crowd: CROWD
var emotes: PLAYER_EMOTE
var player_skin := 0
var marker_view: MARKER_VIEW
var hud: Label
var compass_label: Label
var damage_label: Label
var damage_left := 0.0
var minimap: Control
var casing_root: Node3D
var slide_left := 0.0
var lean_offset := 0.0
var slide_direction := Vector3.ZERO
var was_crouch_held := false
var damage_source := Vector3.ZERO
var loss_popup: ColorRect
var return_button: Button
var health_bar: ProgressBar
var health_caption: Label
var empty_hit_style: StyleBoxFlat
var filled_hit_style: StyleBoxFlat
var crosshair: CROSSHAIR
var scope_view: SCOPE_VIEW
var scoped := false
var crosshair_style := 0
var crosshair_color := CROSSHAIR.RETICLE_COLORS[3]
var crosshair_size := CROSSHAIR.DEFAULT_SIZE
var player_paint := PLAYER_PAINT
var countdown_label: Label
var respawn_screen: ColorRect
var respawn_number: Label
var countdown_left := COUNTDOWN_DURATION
var go_left := 0.0
var bots: Array[CharacterBody3D] = []
var online_client: JavaScriptObject
var online_host := false
var online_coop := false
var coop_slots: Array[CharacterBody3D] = []
var coop_positions: Array[Vector3] = []
var coop_round := 1
var coop_wins := 0
var coop_losses := 0
var coop_round_result := 0
var coop_break_left := 0.0
const COOP_WIN_TARGET := 3
const COOP_BREAK_SECONDS := 3.0
var opponent_skin := 0
var opponent: CharacterBody3D
var online_send_left := 0.0
var opponent_target := Vector3.ZERO
var has_opponent_pose := false
var online_peer_loaded := false
var online_conditions_received := false
var weather_environment: Environment
var weather_sun: DirectionalLight3D
var bot_ai: BOT_AI
var dev_bot: DEV_BOT
var defeated_bots: Array[CharacterBody3D] = []
var team_match := false
var six_vs_six := false
var timed_match := false
var rule_mode := 0
var mobile_mode := false
var gameplay_keys := KEY_BINDINGS.DEFAULTS.duplicate()
var pointer_settings := KEY_BINDINGS.DEFAULT_POINTER.duplicate()
var control_labels := {}
var keyboard_hud := ""
var time_left := TIMED_SECONDS
var player_respawn_left := 0.0
var player_collision_layer := 0
var bot_respawns: Array[Dictionary] = []
var respawn_candidates: Array[Vector3] = []
var team_hits := [0, 0]
var touch: TOUCH_CONTROLS
var result_message: Label
const COYOTE_SECONDS := 0.12
const JUMP_BUFFER_SECONDS := 0.12

var jump_held := false
var coyote_left := 0.0
var jump_buffer_left := 0.0
var difficulty := 1
var paintballs: Array[Paintball] = []
var arena_splats: Node3D
var paintball_mesh: SphereMesh
var spawn := Vector3(0, 0.1, 35)
var ammo := 16
var health := MAX_HEALTH
var hit_row: VBoxContainer
var armor_hit_style: StyleBoxFlat
var supplies: SUPPLY_DROPS
var objectives: OBJECTIVES
var reload := 0.0
var reload_audio: AudioStreamPlayer
var cooldown := 0.0
var outcome := ""
var fire_requested := false
var hold_armed := false
var hold_elapsed := 0.0
var shots_queued := 0
var sequence_shots := 0
var default_fov := 75.0
const BURST_HOLD_SECONDS := 0.14

var time_override := -1
var weather_override := -1
var time_of_day := 0
var weather := 0
var effect_lights: Array[Node] = []
var pond_outlines: Array[PackedVector2Array] = []

func bot_sight_limit(target: Vector3) -> float:
	var illuminated := false
	if time_of_day == 2:
		for effect in effect_lights:
			var falloff: float = effect.lamp.omni_range * 0.8
			var source: Vector3 = effect.lamp.global_position
			if source.distance_squared_to(target) > falloff * falloff:
				continue
			var ray := PhysicsRayQueryParameters3D.create(source, target, 1)
			if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				illuminated = true
				break
	return CONDITIONS.sight_limit(time_of_day, weather, illuminated)

func _ready() -> void:
	if menu_preview:
		build_map_geometry()
		return
	for action in gameplay_keys:
		control_labels[action] = KEY_BINDINGS.key_name(gameplay_keys[action]) if gameplay_keys[action] != KEY_NONE else ""
	keyboard_hud = "%s/%s/%s/%s move   %s crouch   %s jump   %s door   %s fire   %s aim   %s dance   %s menu" % [
		control_labels.forward, control_labels.left, control_labels.back, control_labels.right,
		control_labels.crouch, control_labels.jump, control_labels.door,
		pointer_label("fire"), pointer_label("aim"), control_labels.emote, control_labels.menu]
	time_of_day = CONDITIONS.setting(custom_layout, "time_of_day") if time_override < 0 else time_override
	weather = CONDITIONS.setting(custom_layout, "weather") if weather_override < 0 else weather_override
	var world := WorldEnvironment.new()
	weather_environment = Environment.new()
	world.environment = weather_environment
	weather_sun = DirectionalLight3D.new()
	CONDITIONS.apply(weather_environment, weather_sun, time_of_day, weather)
	add_child(world)
	add_child(weather_sun)

	build_map_geometry()

	if online_client == null and map_id <= URBAN_MAP and time_of_day == 2:
		var props := STREET_PROPS.new()
		props.place(self, "burning_barrel", Vector2(-6.5, 24.0), 0.0)
		props.place(self, "burning_barrel", Vector2(9.0, -23.0), 0.0)
		props.place(self, "ground_flare", Vector2(-5.2, 4.8), 0.0)
		props.place(self, "ground_flare", Vector2(5.7, -18.0), 0.0)
	for effect in get_tree().get_nodes_in_group("effect_light"):
		if is_ancestor_of(effect):
			effect_lights.append(effect)

	var scenery := ARENA_SCENERY.new()
	add_child(scenery)
	if not has_meta("terrain"):
		scenery.build(self, arena_edge, map_id, active_outline)
	arena_splats = Node3D.new()
	add_child(arena_splats)
	paintball_mesh = SphereMesh.new()
	paintball_mesh.radius = 0.012
	paintball_mesh.height = 0.024
	paintball_mesh.radial_segments = 8
	paintball_mesh.rings = 4

	player = actor(spawn)
	player.floor_snap_length = 0.35
	player.floor_constant_speed = true
	camera = Camera3D.new()
	default_fov = camera.fov
	camera.position.y = STANDING_EYE
	camera.current = true
	player.add_child(camera)
	marker_view = MARKER_VIEW.new()
	camera.add_child(marker_view)
	marker_view.build(marker_id, outfit_color)
	create_shot_audio()
	spatial_audio = SPATIAL_AUDIO.new()
	add_child(spatial_audio)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	scope_view = SCOPE_VIEW.new()
	scope_view.hide()
	overlay.add_child(scope_view)
	scope_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	create_edge_glow(overlay)
	hud = Label.new()
	hud.position = Vector2(20, 18)
	hud.add_theme_font_size_override("font_size", 20)
	hud.add_theme_color_override("font_outline_color", Color("#172021"))
	hud.add_theme_constant_override("outline_size", 6)
	overlay.add_child(hud)
	create_hit_counter(overlay)
	minimap = preload("res://combat_minimap.gd").new()
	minimap.arena = self
	overlay.add_child(minimap)
	minimap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	minimap.offset_left = -150
	minimap.offset_right = -14
	minimap.offset_top = 14
	minimap.offset_bottom = 150
	casing_root = Node3D.new()
	add_child(casing_root)
	compass_label = Label.new()
	compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	compass_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass_label.add_theme_font_size_override("font_size", 17)
	compass_label.add_theme_color_override("font_outline_color", Color.BLACK)
	compass_label.add_theme_constant_override("outline_size", 5)
	overlay.add_child(compass_label)
	compass_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	compass_label.offset_top = -54
	compass_label.offset_bottom = -28
	damage_label = Label.new()
	damage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	damage_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	damage_label.add_theme_color_override("font_color", Color("#ff4b4b"))
	damage_label.add_theme_color_override("font_outline_color", Color.BLACK)
	damage_label.add_theme_constant_override("outline_size", 5)
	overlay.add_child(damage_label)
	damage_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	damage_label.offset_top = 78
	damage_label.offset_bottom = 105
	crosshair = CROSSHAIR.new()
	crosshair.style_index = crosshair_style
	crosshair.ink = crosshair_color
	crosshair.diameter = crosshair_size
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(crosshair)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	countdown_label = Label.new()
	countdown_label.add_theme_font_size_override("font_size", 76)
	countdown_label.add_theme_constant_override("outline_size", 13)
	countdown_label.add_theme_color_override("font_outline_color", Color("#172021"))
	center.add_child(countdown_label)
	if mobile_mode:
		touch = TOUCH_CONTROLS.new()
		overlay.add_child(touch)
	create_respawn_screen(overlay)
	create_loss_popup(overlay)
	supplies = SUPPLY_DROPS.new(self)
	add_child(supplies)
	objectives = OBJECTIVES.new(self)
	bot_ai = BOT_AI.new(self, difficulty)
	crowd = CROWD.new(self)
	emotes = PLAYER_EMOTE.new(self)
	if online_client == null or map_id > URBAN_MAP:
		bot_ai.bake_map()
		var navigation_map := bot_ai.nav_region.get_navigation_map()
		for frame in range(12):
			await get_tree().physics_frame
			if NavigationServer3D.map_get_iteration_id(navigation_map) == 0:
				continue
			if NavigationServer3D.map_get_closest_point_owner(navigation_map, Vector3.ZERO).is_valid():
				break
	await get_tree().physics_frame
	start_match()
	if not mobile_mode and not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func build_map_geometry() -> void:
	if map_id > URBAN_MAP:
		arena_edge = MAP_LAYOUT.SIZES[MAP_LAYOUT.size_index(custom_layout)] * 0.5
		active_outline = MAP_LAYOUT.border_of(custom_layout)
	elif map_id == URBAN_MAP:
		active_outline = urban_footprint()
	var width := arena_edge * 2.0
	if map_id > URBAN_MAP and custom_layout.has("terrain"):
		var terrain := MAP_LAYOUT.TERRAIN.new(String(custom_layout["terrain"]))
		terrain.recalculate(custom_layout.get("objects", []))
		set_meta("terrain", terrain)
		terrain.build(self, int(arena_edge), Color("#485842"))
	else:
		box(Vector3(0, -0.25, 0), Vector3(width, 0.5, width), Color("#30363a") if not active_outline.is_empty() else Color("#485842"))
	for side in [-1, 1]:
		if active_outline.is_empty():
			box(Vector3(side * arena_edge, 1.5, 0), Vector3(0.5, 3, width), Color("#323e43"))
			box(Vector3(0, 1.5, side * arena_edge), Vector3(width, 3, 0.5), Color("#323e43"))
		if map_id != 0:
			continue
		for z in [-16, -6, 5, 14]:
			box(Vector3(side * 13, 0.65, z), Vector3(3, 1.3, 1), Color("#a17443"))
	if map_id == 0:
		for side in [-1, 1]:
			for z in [-33, -22, 1, 21, 33]:
				box(Vector3(side * 34, 0.7, z), Vector3(4, 1.4, 1.3), Color("#a17443"))
			for z in [-27, -12, 15, 28]:
				box(Vector3(side * 24, 0.65, z), Vector3(2.4, 1.3, 2.4), Color("#647984"))
			for z in [-39, 25, 39]:
				box(Vector3(side * 9, 0.65, z), Vector3(3.5, 1.3, 1.2), Color("#a17443"))
		build_field_day()
	elif map_id == URBAN_MAP:
		build_urban_arena()
	elif map_id > URBAN_MAP and MAP_LAYOUT.is_v2(custom_layout):
		if not active_outline.is_empty():
			var border := URBAN_BORDER.new()
			add_child(border)
			border.generate_border(self, active_outline)
			if not has_meta("terrain"):
				border.draw_footprint(active_outline)
		set_meta("daylight", time_of_day)
		for entity in custom_layout.get("objects", []):
			if entity.get("k") == "pond":
				pond_outlines.append(PONDS.outline(entity))
		MAP_LAYOUT.new().build(self, custom_layout)
	elif map_id > URBAN_MAP:
		for cell in custom_layout:
			var coordinates := String(cell).split(",")
			if coordinates.size() != 2 or not coordinates[0].is_valid_int() or not coordinates[1].is_valid_int():
				continue
			var x := coordinates[0].to_int()
			var z := coordinates[1].to_int()
			if absi(x) <= 20 and absi(z) <= 16:
				STREET_PROPS.new().place_cell(self, Vector2(x, z), custom_layout[cell])


func actor(point: Vector3, is_bot: bool = false, team: int = 0, skin: int = 0) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	if is_bot:
		body.set_meta("skin", skin)
		add_bot_part(body, Vector3(0, 0.55, 0), Vector3(0.55, 0.95, 0.4))
		add_bot_part(body, Vector3(0, 1.26, 0), Vector3(0.42, 0.42, 0.42))
		body.set_meta("health", base_hit_limit())
		body.set_meta("crouched", false)
		var sprite := BOT_MODEL.new()
		body.add_child(sprite)
		sprite.setup(skin, team == 0, dev_bot if dev_bot != null and skin == dev_bot.slot else null)
		body.set_meta("paint_sprite", sprite)
	else:
		body.set_script(PLAYER_BODY)
		standing_capsule = CapsuleShape3D.new()
		standing_capsule.radius = 0.28
		standing_capsule.height = STANDING_HEIGHT
		crouching_capsule = standing_capsule.duplicate()
		crouching_capsule.height = CROUCH_HEIGHT
		player_collider = CollisionShape3D.new()
		player_collider.shape = standing_capsule
		player_collider.position.y = STANDING_HEIGHT / 2.0
		body.add_child(player_collider)
	add_child(body)
	body.position = point
	body.floor_snap_length = 0.35
	body.collision_mask |= MAP_LAYOUT.PARTS.WINDOW_BARRIER | PONDS.WALK_BARRIER | DESTRUCT.GLASS_LAYER
	return body

func add_bot_part(body: CharacterBody3D, point: Vector3, dimensions: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collider.shape = shape
	collider.position = point
	body.add_child(collider)

func set_bot_crouch(bot: CharacterBody3D, enabled: bool) -> void:
	if bot.get_meta("crouched") == enabled:
		return
	bot.set_meta("crouched", enabled)
	const STANDING_CENTERS := [0.55, 1.26]
	const STANDING_SIZES := [0.95, 0.42]
	var ratio := CROUCH_HEIGHT / STANDING_HEIGHT if enabled else 1.0
	for part in range(2):
		var collider := bot.get_child(part) as CollisionShape3D
		var shape := collider.shape as BoxShape3D
		collider.position.y = STANDING_CENTERS[part] * ratio
		shape.size.y = STANDING_SIZES[part] * ratio
	var sprite: BOT_MODEL = bot.get_meta("paint_sprite")
	sprite.set_crouching(enabled)

func box(point: Vector3, dimensions: Vector3, color: Color, parent: Node3D = null,
		collision: bool = true, visible_mesh: bool = true) -> Node3D:
	var object: Node3D = StaticBody3D.new() if collision else Node3D.new()
	if collision:
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = dimensions
		collider.shape = shape
		object.add_child(collider)
	if visible_mesh:
		var display := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = dimensions
		display.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		display.material_override = material
		object.add_child(display)
	var container := parent if parent != null else self
	container.add_child(object)
	object.position = point
	return object

func clear_paintballs() -> void:
	for ball in paintballs:
		ball.mesh.queue_free()
	paintballs.clear()

func clear_spawn_points(deterministic := false) -> Array[Vector3]:
	var nav_map := bot_ai.nav_region.get_navigation_map()
	var outline := active_outline
	var candidates: Array[Vector3] = []
	var clearance := BoxShape3D.new()
	clearance.size = Vector3(1.7, 1.65, 1.7)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	query.collision_mask = 1 | PONDS.WALK_BARRIER
	var excluded: Array[RID] = [player.get_rid()]
	for bot in bots:
		excluded.append(bot.get_rid())
	query.exclude = excluded
	var space := get_world_3d().direct_space_state
	var limit := floori(arena_edge) - 4
	for x in range(-limit, limit + 1, 4):
		for z in range(-limit, limit + 1, 4):
			var sample := Vector3(x, 0, z) if deterministic else Vector3(x + randf_range(-1.3, 1.3), 0.0, z + randf_range(-1.3, 1.3))
			if has_meta("terrain"):
				sample.y = get_meta("terrain").height_at(Vector2(sample.x,sample.z))
			var floor_point := NavigationServer3D.map_get_closest_point(nav_map, sample)
			if floor_point.distance_to(sample) > 1.4 or absf(floor_point.y - sample.y) > 0.65:
				continue
			if not outline.is_empty() and not Geometry2D.is_point_in_polygon(Vector2(floor_point.x, floor_point.z), outline):
				continue
			query.transform = Transform3D(Basis.IDENTITY, floor_point + Vector3.UP * 0.99)
			if space.intersect_shape(query, 1).is_empty():
				candidates.append(floor_point + Vector3.UP * 0.09)
	return candidates

func random_spawn_positions(enemy_count: int, ally_count: int) -> Array[Vector3]:
	var candidates := clear_spawn_points()
	respawn_candidates = build_respawn_pool(candidates)
	if candidates.size() < enemy_count + ally_count + 1:
		push_warning("Not enough clear spawn points to start the match.")
		return []
	candidates.shuffle()
	var positions: Array[Vector3] = [candidates.pop_back()]
	for index in range(enemy_count + ally_count):
		var best_index := 0
		var best_score := -INF
		for candidate_index in range(candidates.size()):
			var point := candidates[candidate_index]
			var nearest := INF
			for used in positions:
				nearest = minf(nearest, point.distance_to(used))
			var player_distance := point.distance_to(positions[0])
			var score := nearest + randf_range(0.0, 2.0)
			if index < enemy_count:
				score += minf(player_distance, 52.0) * 0.42
				if player_distance < 27.0:
					score -= 95.0
			else:
				for enemy_index in range(1, enemy_count + 1):
					if point.distance_to(positions[enemy_index]) < 25.0:
						score -= 32.0
			if score > best_score:
				best_score = score
				best_index = candidate_index
		positions.append(candidates.pop_at(best_index))
	return positions

func start_match() -> void:
	slide_left = 0.0
	lean_offset = 0.0
	camera.position.x = 0.0
	camera.rotation.z = 0.0
	if emotes != null:
		emotes.stop()
	was_crouch_held = false
	if is_instance_valid(bot_ai):
		bot_ai.request_nav_refresh()
	for object in get_tree().get_nodes_in_group("destructible_props"):
		if is_ancestor_of(object):
			object.reset_damage()
	var enemy_count := 6 if six_vs_six else (3 if team_match else 5)
	var ally_count := enemy_count - 1 if team_match else 0
	var locations := random_spawn_positions(enemy_count, ally_count) if online_client == null else (coop_spawn_points() if online_coop else duel_spawn_points())
	if locations.is_empty():
		show_match_result("This arena needs more open space to spawn all players.")
		return
	clear_paintballs()
	if player_respawn_left > 0.0 or (online_coop and player.collision_layer == 0):
		player.collision_layer = player_collision_layer
		marker_view.show()
	player_respawn_left = 0.0
	respawn_screen.hide()
	bot_respawns.clear()
	for mark in arena_splats.get_children():
		mark.queue_free()
	for bot in bots:
		bot.queue_free()
	bots.clear()
	for bot in defeated_bots:
		bot.queue_free()
	defeated_bots.clear()
	bot_ai.reset()
	coop_slots.clear()
	spawn = locations[0]
	var skins := range(ROSTER.PROFILES.size())
	skins.shuffle()
	if dev_bot != null:
		skins.erase(dev_bot.slot)
		skins.push_front(dev_bot.slot)
	if online_client != null:
		if is_instance_valid(opponent):
			opponent.collision_layer = 0
			opponent.queue_free()
		opponent = actor(locations[1], true, 0 if online_coop else 1, opponent_skin)
		if online_coop:
			opponent.set_meta("team", 0)
			for index in 2:
				var bot := actor(locations[index + 2], true, 1, index)
				bot.set_meta("team", 1)
				coop_slots.append(bot)
				bots.append(bot)
				if online_host:
					bot_ai.register(bot, 1, index, index)
		opponent_target = opponent.position
		has_opponent_pose = false
		opponent.get_meta("paint_sprite").update_motion(-opponent.position.normalized(), 0.0, 0.0)
	for index in range(locations.size() - 1 if online_client == null else 0):
		var team := 0 if index >= enemy_count else 1
		var bot := actor(locations[index + 1], true, team, skins[index % skins.size()])
		bots.append(bot)
		bot_ai.register(bot, team, index, bot_personality(skins[index % skins.size()]))
	player.position = spawn
	crowd.reset()
	set_crouched(false)
	camera.position.y = STANDING_EYE
	var toward_center := -Vector2(spawn.x, spawn.z)
	player.rotation.y = atan2(-toward_center.x, -toward_center.y)
	player.velocity = Vector3.ZERO
	jump_held = key_held("jump")
	coyote_left = 0.0
	jump_buffer_left = 0.0
	camera.rotation.x = 0
	marker_view.reset_motion()
	for effect in ["rapid_fire", "armor_hits", "pickup_laser", "laser_color", "cloak_seconds", "extra_hits"]:
		if effect == "pickup_laser" and player.has_meta(effect):
			player.get_meta(effect).queue_free()
		if player.has_meta(effect):
			player.remove_meta(effect)
	supplies.reset()
	objectives.reset()
	health = base_hit_limit()
	time_left = FLAG_MODE_SECONDS if rule_mode >= 2 else TIMED_SECONDS
	team_hits = [0, 0]
	if touch != null:
		touch.show()
	update_hit_counter()
	reset_loadout()
	ammo = magazine_size()
	reload = 0
	cooldown = 0
	outcome = ""
	loss_popup.hide()
	clear_trigger()
	countdown_left = COUNTDOWN_DURATION
	go_left = 0.0
	update_countdown()
	update_hud()
	if online_client != null and online_host:
		online_client.send(JSON.stringify({"l": true, "a": [time_of_day, weather]}))

func coop_spawn_points() -> Array[Vector3]:
	if not coop_positions.is_empty():
		return coop_positions
	var clear := clear_spawn_points(true)
	if clear.size() < 4:
		return []
	var pair := duel_spawn_points()
	var center := (pair[0] + pair[1]) * 0.5
	var axis := (pair[1] - pair[0]).normalized()
	if not online_host:
		axis = -axis
	clear.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		var a_score := (a - center).dot(axis)
		var b_score := (b - center).dot(axis)
		return a_score < b_score)
	var points: Array[Vector3] = [clear[0], clear[1], clear[-1], clear[-2]]
	if not online_host:
		var local := points[0]
		points[0] = points[1]
		points[1] = local
	coop_positions = points
	return points

func duel_spawn_points() -> Array[Vector3]:
	if map_id > URBAN_MAP:
		var candidates := clear_spawn_points(true)
		if candidates.size() < 2:
			return []
		var first := candidates.front() as Vector3
		var second := candidates.back() as Vector3
		for point in candidates:
			if point.distance_squared_to(first) > second.distance_squared_to(first):
				second = point
		for point in candidates:
			if point.distance_squared_to(second) > first.distance_squared_to(second):
				first = point
		var pair: Array[Vector3] = [first, second]
		if not online_host:
			pair.reverse()
		return pair
	var side := 1.0 if online_host else -1.0
	return [Vector3(0.0, 0.1, side * 18.0), Vector3(0.0, 0.1, -side * 18.0)]

func pointer_label(action: String) -> String:
	var label: String = KEY_BINDINGS.POINTER_BUTTONS[pointer_settings[action]]
	if not control_labels[action].is_empty():
		label += "/" + control_labels[action]
	return label

func key_held(action: String) -> bool:
	var code: int = gameplay_keys[action]
	return code != KEY_NONE and Input.is_physical_key_pressed(code)

func _unhandled_input(event: InputEvent) -> void:
	if loss_popup.visible or mobile_mode and (event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == gameplay_keys.menu and not menu_requested.get_connections().is_empty():
			menu_requested.emit()
			return
		if event.physical_keycode == gameplay_keys.door and outcome == "" and countdown_left <= 0.0 and player_respawn_left <= 0.0:
			var door := nearest_door()
			if door != null:
				door.toggle_door()
		if event.physical_keycode == gameplay_keys.swap:
			swap_weapon()
		if event.physical_keycode == gameplay_keys.emote:
			emotes.press()
		if event.physical_keycode == gameplay_keys.sidearm:
			switch_sidearm()
		if event.physical_keycode == gameplay_keys.reload and weapon_swap_allowed():
			begin_reload()
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			clear_trigger()
			update_hud()
		if event.keycode == KEY_ENTER and outcome != "" and online_client == null:
			start_match()
		if not mobile_mode and gameplay_keys.fire != KEY_NONE and event.physical_keycode == gameplay_keys.fire:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and outcome.is_empty() and countdown_left <= 0.0:
				fire_requested = true
	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if event.button_index == MOUSE_BUTTON_LEFT:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == pointer_settings.fire and outcome.is_empty() and countdown_left <= 0.0:
			fire_requested = true
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var look: Vector2 = event.relative * LOOK * float(pointer_settings.sensitivity)
		if scoped:
			look *= clampf(camera.fov / default_fov, 0.25, 1.0) # finer aim through the scope
		player.rotate_y(-look.x)
		camera.rotation.x = clampf(camera.rotation.x - look.y, -1.45, 1.45)

# Swaps the held marker and crosshair for the telescopic view, and back.
func set_scope(enabled: bool) -> void:
	if enabled:
		scope_view.show_for(marker_id == MARKERS.SCOUT)
	if enabled == scoped:
		return
	scoped = enabled
	scope_view.visible = enabled
	crosshair.modulate.a = 0.0 if enabled else 1.0
	for part in marker_view.get_children():
		if part is Node3D:
			part.visible = not enabled

func _physics_process(delta: float) -> void:
	if outcome != "" or (online_client != null and opponent == null):
		set_scope(false)
		return
	var has_controls := mobile_mode or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if online_client != null:
		update_online_duel(delta)
		if not outcome.is_empty():
			return
		if not online_peer_loaded or (not online_host and not online_conditions_received):
			countdown_label.text = "Waiting…"
			return
	elif not has_controls and player_respawn_left <= 0.0:
		return
	if touch != null and touch.consume("MENU"):
		return_from_loss()
		return
	if online_coop and coop_round_result != 0:
		if online_host:
			coop_break_left -= delta
			if coop_break_left <= 0.0:
				coop_round += 1
				coop_round_result = 0
				start_match()
		update_hud()
		return
	if countdown_left > 0.0:
		countdown_left = maxf(0.0, countdown_left - delta)
		if countdown_left == 0.0:
			go_left = GO_DURATION
		update_countdown()
		update_hud()
		return
	supplies.update_drops(delta)
	if online_client == null and outcome.is_empty() and countdown_left <= 0.0:
		update_falls()
	if (online_client == null or online_host) and outcome.is_empty() and countdown_left <= 0.0 and coop_round_result == 0 and objectives.active():
		objectives.update(delta)
		if objectives.winner >= 0:
			finish_objective(objectives.winner)
	if go_left > 0.0:
		go_left = maxf(0.0, go_left - delta)
		if go_left == 0.0 and player_respawn_left <= 0.0:
			update_countdown()
	if online_client != null and not has_controls:
		set_scope(false)
		advance_paintballs(delta)
		update_hud()
		return
	if timed_match:
		time_left = maxf(0.0, time_left - delta)
		if time_left == 0.0:
			var title := "Draw" if team_hits[0] == team_hits[1] else ("Time up — your team wins" if team_hits[0] > team_hits[1] else "Time up — opponents win")
			show_match_result("%s\nHits: %d – %d" % [title, team_hits[0], team_hits[1]])
			return
	if timed_match:
		update_timed_respawns(delta)
	advance_paintballs(delta)
	if player_respawn_left > 0.0 or (online_coop and health <= 0):
		set_scope(false)
		bot_ai.update(delta)
		update_hud()
		return
	if outcome != "" or not has_controls:
		set_scope(false)
		update_hud()
		return
	var direction := Vector3(
		float(key_held("right")) - float(key_held("left")),
		0,
		float(key_held("back")) - float(key_held("forward"))
	)
	var was_jump_held := jump_held
	jump_held = key_held("jump")
	if touch != null:
		var move: Vector2 = touch.move
		var look: Vector2 = touch.take_look_delta(delta)
		direction = Vector3(move.x, 0.0, move.y)
		var look_scale := MOBILE_LOOK * float(pointer_settings.sensitivity) * clampf(camera.fov / default_fov, 0.3, 1.0)
		player.rotate_y(-look.x * look_scale * MOBILE_YAW_GAIN)
		camera.rotation.x = clampf(camera.rotation.x - look.y * look_scale * MOBILE_PITCH_GAIN, -1.45, 1.45)
		if reload > 0.0:
			touch.cancel_aim()
		apply_aim_snap(delta, look.length(), touch.aiming())
		jump_held = touch.held("JUMP")
		if touch.consume("DANCE"):
			emotes.press()
		if touch.consume("FIRE"):
			fire_requested = true
		if touch.consume("SWAP"):
			swap_weapon()
		if touch.consume("SIDE"):
			switch_sidearm()
		if touch.consume("RELOAD"):
			begin_reload()
		if touch.consume("DOOR"):
			var door := nearest_door()
			if door != null:
				door.toggle_door()
	var jump_pressed := jump_held and not was_jump_held
	if touch != null:
		jump_pressed = touch.consume("JUMP") or jump_pressed
	var crouch_held := touch.held("CROUCH") if touch != null else key_held("crouch")
	if emotes.active():
		var aim_held := touch.aiming() if touch != null else (Input.is_mouse_button_pressed(pointer_settings.aim) or key_held("aim"))
		if not direction.is_zero_approx() or jump_pressed or crouch_held or fire_requested or aim_held or fire_held():
			emotes.stop()
			fire_requested = false # the press that ends a dance does not also shoot
		else:
			player.velocity = Vector3.ZERO
			bot_ai.update(delta)
			update_hud()
			crosshair.hide()
			return
	var sprint_held_before := touch.held("SPRINT") if touch != null else key_held("sprint")
	if crouch_held and not was_crouch_held and sprint_held_before and not crouched and player.is_on_floor() and not player.climbing and direction.z < -0.1 and stamina >= 15.0:
		slide_left = 0.55
		slide_direction = (player.basis * direction.normalized()).normalized()
		stamina -= 15.0
	was_crouch_held = crouch_held
	update_crouch(delta)
	if slide_left > 0.0:
		set_crouched(true)
	var sprint_held := touch.held("SPRINT") if touch != null else key_held("sprint")
	var sprinting: bool = sprint_held and direction.z < -0.1 and not crouched and not player.climbing and player.is_on_floor() and not sprint_locked and not fire_held() and reload <= 0.0
	stamina = move_toward(stamina, 0.0 if sprinting else 100.0, delta * (20.0 if sprinting else 14.0))
	if stamina <= 0.0:
		sprint_locked = true
	elif stamina >= 30.0:
		sprint_locked = false
	var movement := player.basis * direction.limit_length() * (CROUCH_SPEED if crouched else (SPRINT_SPEED if sprinting else SPEED))
	if slide_left > 0.0:
		slide_left = maxf(0.0, slide_left - delta)
		movement = slide_direction * lerpf(3.0, 7.0, slide_left / 0.55)
		if not player.is_on_floor():
			slide_left = 0.0
	if update_climbing(-direction.z, jump_pressed):
		movement = Vector3.ZERO
		coyote_left = 0.0
		jump_buffer_left = 0.0
	else:
		player.velocity.x = movement.x
		player.velocity.z = movement.z
		player.velocity.y -= TRAVERSAL.GRAVITY * delta
		if crouched:
			coyote_left = 0.0
			jump_buffer_left = 0.0
		else:
			coyote_left = COYOTE_SECONDS if player.is_on_floor() else maxf(0.0, coyote_left - delta)
			jump_buffer_left = JUMP_BUFFER_SECONDS if jump_pressed else maxf(0.0, jump_buffer_left - delta)
			if coyote_left > 0.0 and jump_buffer_left > 0.0:
				var forward := Vector3(movement.x, 0.0, movement.z).normalized()
				if not forward.is_zero_approx() and TRAVERSAL.can_jump(player, forward):
					player.velocity.x = forward.x * TRAVERSAL.JUMP_TRAVEL_SPEED
					player.velocity.z = forward.z * TRAVERSAL.JUMP_TRAVEL_SPEED
				player.velocity.y = TRAVERSAL.JUMP_SPEED
				coyote_left = 0.0
				jump_buffer_left = 0.0
		TRAVERSAL.step_up(player, delta)
	player.move_and_slide()
	var lean_target := 0.0
	if touch == null and not player.climbing and slide_left <= 0.0:
		lean_target = (float(key_held("lean_right")) - float(key_held("lean_left"))) * 0.22
	var next_lean := move_toward(lean_offset, lean_target, delta * 1.5)
	var centre := player.global_position + Vector3.UP * camera.position.y
	var probe := centre + player.global_basis.x * next_lean
	if not trace(centre, probe, player.get_rid()).is_empty():
		next_lean = 0.0
	lean_offset = next_lean
	camera.position.x = lean_offset
	camera.rotation.z = -lean_offset * 0.45
	var aiming := (touch.aiming() if touch != null else (Input.is_mouse_button_pressed(pointer_settings.aim) or key_held("aim"))) and reload <= 0.0
	var reload_progress := 1.0 - reload / float(RELOAD_TIMES[marker_id]) if reload > 0.0 else 0.0
	marker_view.animate(delta, aiming, reload_progress, movement.length() > 0.1 and player.is_on_floor())
	supplies.update_player_laser()
	cooldown = maxf(cooldown - delta, -delta)
	camera.fov = move_toward(camera.fov, default_fov - (float(MARKERS.ZOOM[marker_id]) if aiming else 0.0), delta * 145.0)
	set_scope(aiming and MARKERS.has_scope(marker_id) and marker_view.aim_blend > 0.8)
	update_trigger(delta, fire_held(), aiming)
	if reload > 0:
		reload = maxf(reload - delta, 0)
		if reload == 0:
			var loaded := mini(magazine_size() - ammo, reserve_ammo())
			ammo += loaded
			reserve_store[marker_id] = reserve_ammo() - loaded
	bot_ai.update(delta)
	update_hud()

# Move toward a ladder to climb it. The jump action lets go.
# Returns true while the player is on a ladder (normal walking and gravity are skipped).
func update_climbing(up_input: float, jump_pressed: bool) -> bool:
	if not player.near_ladder and not player.climbing:
		return false
	if not player.climbing:
		var facing: Vector3 = -player.global_transform.basis.z
		var inward: Vector3 = -player.ladder_transform.basis.z
		if up_input > 0.0 and not crouched and facing.dot(inward) > 0.3:
			player.climbing = true
		else:
			return false
	if jump_pressed:
		player.climbing = false
		player.velocity = Vector3(0, 2.0, 0) + player.global_transform.basis.z * 1.5
		return true
	var ladder_frame: Transform3D = player.ladder_transform
	player.velocity = ladder_frame.basis.y.normalized() * up_input * player.climb_speed
	var local_height := (ladder_frame.affine_inverse() * player.global_position).y
	if up_input > 0.0 and local_height >= -0.05:
		player.global_position = player.ladder_transform * player.exit_offset
		player.velocity = Vector3.ZERO
		player.climbing = false
	elif up_input < 0.0 and player.is_on_floor():
		player.climbing = false
	return true

func nearest_door() -> Node:
	var best: Node = null
	var best_distance := 3.2
	for node in get_tree().get_nodes_in_group("enterables"):
		if not is_ancestor_of(node):
			continue
		var distance: float = node.reach(player.global_position)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best

func update_crouch(delta: float) -> void:
	if (touch.held("CROUCH") if touch != null else key_held("crouch")):
		set_crouched(true)
	elif crouched and has_standing_room():
		set_crouched(false)
	var eye_height := CROUCH_EYE if crouched else STANDING_EYE
	camera.position.y = move_toward(camera.position.y, eye_height, 5.5 * delta)

func set_crouched(enabled: bool) -> void:
	if crouched == enabled:
		return
	crouched = enabled
	player_collider.shape = crouching_capsule if crouched else standing_capsule
	player_collider.position.y = (CROUCH_HEIGHT if crouched else STANDING_HEIGHT) / 2.0

func has_standing_room() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = standing_capsule
	query.transform.origin = player.global_position + Vector3.UP * (STANDING_HEIGHT / 2.0 + 0.02)
	query.exclude = [player.get_rid()]
	query.collision_mask = player.collision_mask
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func trace(from: Vector3, to: Vector3, excluded: RID, projectile := false) -> Dictionary:
	var mask := 0xffffffff ^ (MAP_LAYOUT.PARTS.WINDOW_BARRIER | PONDS.WALK_BARRIER)
	if not projectile:
		mask &= ~DESTRUCT.GLASS_LAYER
	var ray := PhysicsRayQueryParameters3D.create(from, to, mask)
	ray.exclude = [excluded]
	return get_world_3d().direct_space_state.intersect_ray(ray)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_trigger()

# Touch only: gently pulls the view toward an opposing bot that is already near the crosshair.
# Bots are never changed, and a hard swipe overrides the pull.
func apply_aim_snap(delta: float, look_length: float, zoomed: bool) -> void:
	if not (zoomed or fire_held()) or reload > 0.0:
		return
	var cone := AIM_SNAP_CONE_ZOOMED if zoomed else AIM_SNAP_CONE
	var origin := camera.global_position
	var best_yaw := 0.0
	var best_pitch := 0.0
	var best_error := cone
	for bot in bots:
		if not is_instance_valid(bot) or int(bot.get_meta("team")) != 1:
			continue
		var point: Vector3 = bot.global_position + Vector3(0.0, 0.55 if bot.get_meta("crouched") else 0.9, 0.0)
		if origin.distance_to(point) > AIM_SNAP_RANGE:
			continue
		var local: Vector3 = player.global_basis.inverse() * (point - origin)
		if local.z >= 0.0:
			continue
		var yaw_error := atan2(-local.x, -local.z)
		var pitch_error := atan2(local.y, Vector2(local.x, local.z).length()) - camera.rotation.x
		var error := Vector2(yaw_error, pitch_error).length()
		if error >= best_error:
			continue
		var sight := trace(origin, point, player.get_rid())
		if sight.is_empty() or sight.get("collider") != bot:
			continue
		best_error = error
		best_yaw = yaw_error
		best_pitch = pitch_error
	if best_error >= cone:
		return
	var strength := (1.0 - best_error / cone) * minf(1.0, AIM_SNAP_RATE * delta)
	strength *= 1.0 - clampf(look_length / 12.0, 0.0, 0.7)
	player.rotate_y(best_yaw * strength)
	camera.rotation.x = clampf(camera.rotation.x + best_pitch * strength, -1.45, 1.45)

func fire_held() -> bool:
	if touch != null:
		return touch.held("FIRE_LEFT") or touch.held("FIRE_RIGHT")
	return Input.is_mouse_button_pressed(pointer_settings.fire) or key_held("fire")

func clear_trigger() -> void:
	fire_requested = false
	hold_armed = false
	hold_elapsed = 0.0
	shots_queued = 0
	sequence_shots = 0

func update_trigger(delta: float, held: bool, aiming: bool) -> void:
	var mode: int = MARKERS.MODES[marker_id]
	if touch != null and held and not hold_armed and shots_queued == 0 and reload <= 0.0 and cooldown <= 0.0 and ammo > 0:
		fire_requested = true
	if fire_requested:
		fire_requested = false
		if shots_queued == 0 and not hold_armed and reload <= 0.0:
			sequence_shots = 0
			hold_elapsed = 0.0
			hold_armed = mode == MARKERS.SEMI and held
			shots_queued = ammo if mode == MARKERS.AUTO else (3 if mode == MARKERS.BURST else 1)
	if hold_armed:
		if not held:
			hold_armed = false
		else:
			hold_elapsed += delta
			if hold_elapsed >= BURST_HOLD_SECONDS:
				shots_queued = maxi(shots_queued, 3 - sequence_shots)
				hold_armed = false
	if shots_queued == 0 or cooldown > 0.0 or reload > 0.0 or ammo == 0:
		return
	shots_queued -= 1
	sequence_shots += 1
	shoot(aiming)
	if ammo == 0:
		clear_trigger()
	elif mode == MARKERS.BURST and shots_queued == 0:
		cooldown += 0.23

func reserve_ammo() -> int:
	return int(reserve_store.get(marker_id, 0))

func begin_reload() -> void:
	if reload > 0.0 or ammo >= magazine_size() or reserve_ammo() <= 0:
		return
	clear_trigger()
	reload = 0.01 if cheats.get("fast_reload", false) else RELOAD_TIMES[marker_id]
	if is_instance_valid(reload_audio):
		reload_audio.play()

func replenish_ammo(body: CharacterBody3D) -> void:
	if body == player:
		for weapon in [MARKERS.PISTOL, primary_id]:
			if weapon >= 0:
				reserve_store[weapon] = mini(MAGAZINES[weapon] * 6, int(reserve_store.get(weapon, 0)) + MAGAZINES[weapon] * 2)
		if ammo == 0:
			begin_reload()
	else:
		body.set_meta("rapid_fire", true)

func shoot(aiming: bool) -> void:
	if not cheats.get("infinite_ammo", false):
		ammo -= 1
		if ammo == 0:
			begin_reload()
	cooldown += SHOT_INTERVALS[marker_id] * fire_interval_scale(player)
	shot_audio.play()
	spawn_casing()
	marker_view.punch()
	crosshair.fired()
	var origin := camera.global_position
	var spread: float = MARKERS.AIM_SPREAD[marker_id] if aiming else MARKERS.SPREAD[marker_id]
	if marker_id == MARKERS.COMPACT:
		spread *= 1.0 + mini(sequence_shots - 1, 14) * 0.10
	elif marker_id == MARKERS.CARBINE:
		spread *= 1.0 + (sequence_shots - 1) * 0.27
	var accurate_range: float = MARKERS.ACCURATE_RANGE[marker_id]
	if accurate_range > 0.0:
		var scan := trace(origin, origin - camera.global_basis.z * 70, player.get_rid())
		var aimed_distance: float = origin.distance_to(scan.get("position", origin - camera.global_basis.z * 70))
		spread *= 1.0 + maxf(0.0, aimed_distance - accurate_range) * 0.09 + aimed_distance / 90.0
	var shot_direction := (-camera.global_basis.z + camera.global_basis.x * randf_range(-spread, spread)
		+ camera.global_basis.y * randf_range(-spread, spread)).normalized()
	var aim_end := origin + shot_direction * 70
	var hit := trace(origin, aim_end, player.get_rid())
	var target: Vector3 = hit.get("position", aim_end)
	var muzzle := marker_view.muzzle.global_position
	var muzzle_blocked := trace(origin, muzzle, player.get_rid())
	if not muzzle_blocked.is_empty() or origin.distance_to(target) < 0.8:
		muzzle = origin
	launch_paintball(muzzle, target, player.get_rid(), 0, marker_id, player_paint)
	if online_client != null:
		online_client.send(JSON.stringify({"s": [muzzle.x, muzzle.y, muzzle.z, target.x, target.y, target.z, marker_id]}))

func update_online_duel(delta: float) -> void:
	var packet = JSON.parse_string(str(online_client.take()))
	if not packet is Dictionary:
		return
	online_peer_loaded = bool(packet.get("l", false))
	supplies.receive(packet.get("d", []), packet.get("g", []))
	if not online_host and objectives.active() and outcome.is_empty():
		objectives.apply_snapshot(packet.get("o"))
		if not online_coop and objectives.winner >= 0:
			finish_objective(objectives.winner)
			return
	if not online_host and not online_conditions_received:
		var conditions = packet.get("a")
		if conditions is Array and conditions.size() == 2:
			time_of_day = CONDITIONS.setting({"time_of_day": conditions[0]}, "time_of_day")
			weather = CONDITIONS.setting({"weather": conditions[1]}, "weather")
			CONDITIONS.apply(weather_environment, weather_sun, time_of_day, weather)
			for fixture in get_tree().get_nodes_in_group("map_fixtures"):
				if is_ancestor_of(fixture):
					fixture.set_daylight(time_of_day)
			online_conditions_received = true
	online_send_left -= delta
	if online_send_left <= 0.0:
		online_send_left = 0.05
		var point := player.position
		var speed := Vector2(player.velocity.x, player.velocity.z).length()
		var outgoing := {"p": [point.x, point.y, point.z, player.rotation.y, int(crouched), speed], "q": camera.rotation.x}
		if online_host and objectives.active():
			outgoing["o"] = objectives.snapshot()
		if online_host:
			outgoing["a"] = [time_of_day, weather]
			outgoing["l"] = true
		elif online_conditions_received:
			outgoing["l"] = true
		if online_coop and online_host:
			outgoing["c"] = coop_snapshot()
		online_client.send(JSON.stringify(outgoing))
	var pose = packet.get("p")
	if pose is Array and pose.size() == 6:
		var point := Vector3(pose[0], pose[1], pose[2])
		if absf(point.x) <= arena_edge and absf(point.z) <= arena_edge and absf(point.y) < 20.0:
			opponent_target = point
			if not has_opponent_pose:
				opponent.position = point
				has_opponent_pose = true
			set_bot_crouch(opponent, pose[4] == 1)
			var facing := -Vector3(sin(float(pose[3])), 0.0, cos(float(pose[3])))
			opponent.get_meta("paint_sprite").update_motion(facing, clampf(pose[5], 0.0, SPEED), delta)
			var pitch := clampf(float(packet.get("q", 0.0)), -1.45, 1.45)
			opponent.set_meta("duel_facing", facing * cos(pitch) + Vector3.UP * sin(pitch))
	opponent.position = opponent.position.lerp(opponent_target, minf(delta * 18.0, 1.0))
	if online_coop:
		if online_host:
			var result := 1 if remaining_opponents() == 0 else (-1 if health <= 0 and int(opponent.get_meta("health")) <= 0 else 0)
			if result != 0 and coop_round_result == 0:
				record_coop_round(result)
				online_client.send(JSON.stringify({"c": coop_snapshot()}))
				finish_coop_if_decided()
				return
		else:
			apply_coop_snapshot(packet.get("c"), delta)
			if not outcome.is_empty() or coop_round_result != 0:
				return
			play_remote_bot_shots(packet.get("b", []))
	if not online_coop and bool(packet.get("w", false)):
		show_match_result("You win!")
		return
	if countdown_left > 0.0 or coop_round_result != 0:
		return
	for shot in packet.get("s", []):
		if not shot is Array or shot.size() != 7:
			continue
		var from := Vector3(shot[0], shot[1], shot[2])
		var to := Vector3(shot[3], shot[4], shot[5])
		var marker := int(shot[6])
		if from.is_finite() and to.is_finite() and marker >= 0 and marker < PROJECTILE_SPEEDS.size() and from.distance_to(opponent_target) < 4.0 and to.distance_to(from) <= 75.0:
			launch_paintball(from, to, opponent.get_rid(), 0 if online_coop else 1, marker)
			opponent.get_meta("paint_sprite").play_action("Fire", 1, minf(0.22, SHOT_INTERVALS[marker]))

func coop_snapshot() -> Array:
	var slots := []
	for bot in coop_slots:
		if not is_instance_valid(bot) or not bots.has(bot):
			slots.append([])
			continue
		var state = bot_ai.states[bot]
		slots.append([bot.position.x, bot.position.y, bot.position.z, state.facing.x, state.facing.z,
			Vector2(bot.velocity.x, bot.velocity.z).length(), int(bot.get_meta("crouched", false))])
	return [slots, health, int(opponent.get_meta("health")), coop_round_result, coop_round, coop_wins, coop_losses]

func apply_coop_snapshot(packet, delta: float) -> void:
	if not packet is Array or packet.size() != 7 or not packet[0] is Array or packet[0].size() != 2:
		return
	var incoming_round := int(packet[4])
	if incoming_round < coop_round:
		return
	if incoming_round > coop_round:
		coop_round = incoming_round
		coop_round_result = 0
		start_match()
	coop_wins = int(packet[5])
	coop_losses = int(packet[6])
	var next_health := clampi(int(packet[2]), 0, MAX_HEALTH + 4)
	if next_health != health:
		health = next_health
		update_hit_counter()
		if health == 0:
			eliminate_coop_player()
	if int(packet[1]) <= 0:
		opponent.collision_layer = 0
		opponent.hide()
	for index in coop_slots.size():
		var bot := coop_slots[index]
		if not is_instance_valid(bot):
			continue
		var data = packet[0][index]
		if not data is Array:
			continue
		if data.is_empty():
			remove_tagged_bot(bot)
			coop_slots[index] = null
		elif data.size() == 7:
			var position_target := Vector3(data[0], data[1], data[2])
			bot.position = bot.position.lerp(position_target, minf(delta * 18.0, 1.0))
			set_bot_crouch(bot, bool(data[6]))
			bot.get_meta("paint_sprite").update_motion(Vector3(data[3], 0, data[4]), float(data[5]), delta)
	var result := int(packet[3])
	if result != 0 and coop_round_result == 0:
		coop_round_result = result
		clear_paintballs()
		finish_coop_if_decided()

func record_coop_round(result: int) -> void:
	coop_round_result = result
	if result == 1:
		coop_wins += 1
	else:
		coop_losses += 1
	coop_break_left = COOP_BREAK_SECONDS
	clear_paintballs()

func finish_coop_if_decided() -> void:
	if coop_wins >= COOP_WIN_TARGET or coop_losses >= COOP_WIN_TARGET:
		var title := "Co-op victory!" if coop_wins >= COOP_WIN_TARGET else "Co-op defeat."
		show_match_result("%s\nPlayers %d – %d Bots" % [title, coop_wins, coop_losses])

func eliminate_coop_player() -> void:
	player_collision_layer = player.collision_layer
	player.collision_layer = 0
	player.velocity = Vector3.ZERO
	marker_view.hide()
	fire_requested = false
	if touch != null:
		touch.clear_input()

func play_remote_bot_shots(shots: Array) -> void:
	for shot in shots:
		if not shot is Array or shot.size() != 8:
			continue
		var index := int(shot[0])
		var marker := int(shot[7])
		if index < 0 or index >= coop_slots.size() or marker < 0 or marker >= PROJECTILE_SPEEDS.size():
			continue
		var bot := coop_slots[index]
		if is_instance_valid(bot):
			var from := Vector3(shot[1], shot[2], shot[3])
			var to := Vector3(shot[4], shot[5], shot[6])
			if from.is_finite() and to.is_finite() and from.distance_to(bot.position) < 4.0 and to.distance_to(from) <= 75.0:
				launch_paintball(from, to, bot.get_rid(), 1, marker)
				bot.get_meta("paint_sprite").play_action("Fire", 1, minf(0.22, SHOT_INTERVALS[marker]))

func launch_paintball(from: Vector3, to: Vector3, excluded: RID, team: int, marker: int, paint := Color.TRANSPARENT) -> void:
	# One sound per trigger, including remote shots and bots firing at one another.
	if is_instance_valid(spatial_audio) and is_instance_valid(player) and excluded != player.get_rid() and marker >= 0 and marker < MARKER_VIEW.MODEL_IDS.size():
		spatial_audio.shot(from, marker, camera.global_position, SHOT_SOUNDS[MARKER_VIEW.MODEL_IDS[marker]])
	if online_coop and online_host and team == 1:
		var shooter := -1
		for index in coop_slots.size():
			if is_instance_valid(coop_slots[index]) and coop_slots[index].get_rid() == excluded:
				shooter = index
				break
		if shooter >= 0:
			online_client.send(JSON.stringify({"b": [shooter, from.x, from.y, from.z, to.x, to.y, to.z, marker]}))
	var ball := Paintball.new()
	ball.excluded = excluded
	ball.team = team
	ball.source = from
	ball.can_split = marker == MARKERS.LAUNCHER
	ball.color = paint if paint.a > 0.0 else (PLAYER_PAINT if team == 0 else BOT_PAINT)
	ball.velocity = from.direction_to(to) * float(PROJECTILE_SPEEDS[marker])
	bot_ai.heard(team, from, MARKERS.HEARING[marker])
	crowd.heard(from, MARKERS.HEARING[marker])
	if marker == MARKERS.PUMP:
		var volley := LauncherBurst.new()
		var direction := ball.velocity.normalized()
		var guide := Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.95 else Vector3.UP
		var side := direction.cross(guide).normalized()
		var up := side.cross(direction).normalized()
		for index in 5:
			var pellet := Paintball.new()
			pellet.excluded = excluded
			pellet.team = team
			pellet.source = from
			pellet.color = ball.color
			pellet.burst = volley
			pellet.distance_left = 25.0
			var offset := Vector3.ZERO
			if index > 0:
				var angle := (index - 1) * TAU / 4.0
				offset = (side * cos(angle) + up * sin(angle)) * 0.085
			pellet.velocity = (direction + offset).normalized() * float(PROJECTILE_SPEEDS[marker])
			spawn_projectile(pellet, from, 0.76)
		return
	spawn_projectile(ball, from, 1.65 if ball.can_split else 1.0)

func spawn_projectile(ball: Paintball, from: Vector3, model_scale: float) -> void:
	ball.mesh = MeshInstance3D.new()
	ball.mesh.mesh = paintball_mesh
	ball.mesh.material_override = paint_material(Color("#f4d7a0"))
	ball.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.mesh.scale = Vector3(1.0, 1.0, 6.0) * model_scale
	add_child(ball.mesh)
	ball.mesh.global_position = from
	if not ball.velocity.is_zero_approx():
		var direction := ball.velocity.normalized()
		ball.mesh.look_at(from + direction, Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.95 else Vector3.UP)
	paintballs.append(ball)

func split_launcher_round(ball: Paintball, point: Vector3, contact: Vector3, direction: Vector3) -> void:
	var burst := LauncherBurst.new()
	var guide := Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var right := direction.cross(guide).normalized()
	var up := right.cross(direction).normalized()
	var rotation_offset := randf_range(0.0, TAU)
	for index in range(5):
		var aim := contact
		if index > 0:
			var angle := rotation_offset + (index - 1) * TAU / 4.0
			var radius := LAUNCHER_SPREAD_RADIUS * randf_range(0.83, 1.10)
			aim += (right * cos(angle) + up * sin(angle)) * radius
		var fragment := Paintball.new()
		fragment.excluded = ball.excluded
		fragment.team = ball.team
		fragment.source = ball.source
		fragment.color = ball.color
		fragment.burst = burst
		fragment.velocity = point.direction_to(aim) * ball.velocity.length()
		if fragment.velocity.is_zero_approx():
			fragment.velocity = ball.velocity
		fragment.distance_left = 2.65
		spawn_projectile(fragment, point, 0.82)

func advance_paintballs(delta: float) -> void:
	for index in range(paintballs.size() - 1, -1, -1):
		var ball := paintballs[index]
		var origin := ball.mesh.global_position
		var direction := ball.velocity.normalized()
		var travel := minf(ball.velocity.length() * delta, ball.distance_left)
		var lookahead := minf(travel + LAUNCHER_SPLIT_DISTANCE, ball.distance_left) if ball.can_split else travel
		var hit := trace(origin, origin + direction * lookahead, ball.excluded, true)
		if not hit.is_empty() and not ball.can_split and hit["collider"] is DESTRUCT:
			var prop = hit["collider"]
			var contact: Vector3 = hit["position"]
			var broke: bool = prop.strike()
			if is_instance_valid(spatial_audio):
				spatial_audio.material_impact(contact, camera.global_position, prop.material_kind, broke)
			if broke:
				if prop.original_layer == 1 and is_instance_valid(bot_ai):
					bot_ai.request_nav_refresh()
				spawn_break_fragments(contact, prop.material_kind)
			if broke and prop.material_kind == "glass":
				ball.distance_left -= origin.distance_to(contact) + 0.05
				ball.mesh.global_position = contact + direction * 0.05
				continue
			ball.mesh.queue_free()
			paintballs.remove_at(index)
			continue
		if ball.can_split and not hit.is_empty():
			var contact: Vector3 = hit["position"]
			var split_after := maxf(0.0, origin.distance_to(contact) - LAUNCHER_SPLIT_DISTANCE)
			if split_after <= travel:
				ball.mesh.queue_free()
				paintballs.remove_at(index)
				split_launcher_round(ball, origin + direction * split_after, contact, direction)
				continue
		ball.distance_left -= travel
		if hit.is_empty() and ball.distance_left > 0.0:
			ball.mesh.global_position += direction * travel
			continue
		ball.mesh.queue_free()
		paintballs.remove_at(index)
		if not hit.is_empty():
			apply_paint_hit(ball, hit)
			if outcome != "":
				clear_paintballs()
				return

func apply_paint_hit(ball: Paintball, hit: Dictionary) -> void:
	var target: Node3D = hit["collider"]
	var position_hit: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	if target == player:
		if (not online_coop or online_host) and ball.team != 0 and (ball.burst == null or ball.burst.register(player)):
			damage_source = ball.source
			damage_left = 1.4
			hurt_player()
	elif target.has_meta("civilian"):
		crowd.tag(target as CharacterBody3D, position_hit, normal, ball.color, ball.source)
	elif target is CharacterBody3D:
		if target == opponent:
			if not online_coop or ball.team == 1:
				target.get_meta("paint_sprite").paint(position_hit, normal, ball.color)
			if online_coop and online_host and ball.team == 1 and (ball.burst == null or ball.burst.register(target)) and not absorb_armor_hit(target):
				var remaining := int(target.get_meta("health")) - 1
				target.set_meta("health", remaining)
				if remaining <= 0:
					target.collision_layer = 0
					target.hide()
		elif bots.has(target) and int(target.get_meta("team")) != ball.team:
			target.get_meta("paint_sprite").paint(position_hit, normal, ball.color)
			if (not online_coop or online_host) and (ball.burst == null or ball.burst.register(target)):
				damage_bot(target, ball.source, ball.team)
	else:
		add_splat(position_hit, normal, ball.color, 0.035)
		crowd.heard(position_hit, CROWD.IMPACT_RADIUS)
		if is_instance_valid(spatial_audio):
			spatial_audio.material_impact(position_hit, camera.global_position, String(target.get_meta("impact_material", "concrete")), false)
	if online_client == null and not timed_match and outcome.is_empty() and remaining_opponents() == 0:
		if mobile_mode:
			show_match_result("Arena cleared!")
		else:
			outcome = "Arena cleared! Press Enter to restart."

func base_hit_limit() -> int:
	return TIMED_RESPAWN_HITS if timed_match else MAX_HEALTH

func hit_limit(body: CharacterBody3D) -> int:
	return base_hit_limit() + int(body.get_meta("extra_hits", 0))

func fire_interval_scale(body: CharacterBody3D) -> float:
	return 0.5 if body.get_meta("rapid_fire", false) else 1.0

func absorb_armor_hit(body: CharacterBody3D) -> bool:
	var remaining := int(body.get_meta("armor_hits", 0))
	if remaining == 0:
		return false
	body.set_meta("armor_hits", remaining - 1)
	if body == player:
		update_hit_counter()
	return true

func heal_from_pickup(body: CharacterBody3D, first_aid: bool) -> void:
	if first_aid:
		body.set_meta("extra_hits", int(body.get_meta("extra_hits", 0)) + 1)
	var remaining := health if body == player else int(body.get_meta("health", base_hit_limit()))
	var limit := hit_limit(body)
	remaining = limit if first_aid else mini(limit, remaining + 1)
	if body == player:
		health = remaining
		update_hit_counter()
	else:
		body.set_meta("health", remaining)

func hurt_player(from_fall := false) -> void:
	if health <= 0 or cheats.get("god_mode", false) or player_respawn_left > 0.0:
		return
	emotes.stop()
	flash_edges(GLOW_HIT)
	if mobile_mode:
		Input.vibrate_handheld(90 if from_fall else 40)
	if absorb_armor_hit(player):
		return
	if timed_match:
		team_hits[1] += 1
		health -= 1
		update_hit_counter()
		if health <= 0:
			player_respawn_left = TIMED_RESPAWN_SECONDS
			player_collision_layer = player.collision_layer
			player.collision_layer = 0
			marker_view.hide()
			supplies.update_player_laser()
			clear_trigger()
			if touch != null:
				touch.clear_input()
			update_timed_respawn_countdown()
		return
	health -= 1
	update_hit_counter()
	if health <= 0:
		if online_coop:
			eliminate_coop_player()
			return
		if online_client != null:
			online_client.send(JSON.stringify({"w": true}))
		show_loss_popup()


func build_respawn_pool(candidates: Array[Vector3]) -> Array[Vector3]:
	if candidates.size() <= RESPAWN_POINT_COUNT:
		return candidates.duplicate()

	# Spread the pool across the arena by adding the point farthest from
	# the points already chosen. The first point varies each match.
	var pool: Array[Vector3] = [candidates.pick_random()]
	var distances := PackedFloat32Array()
	distances.resize(candidates.size())
	distances.fill(INF)
	while pool.size() < RESPAWN_POINT_COUNT:
		var newest: Vector3 = pool.back()
		var best_index := 0
		var best_distance := -1.0
		for index in range(candidates.size()):
			var distance := minf(distances[index], candidates[index].distance_squared_to(newest))
			distances[index] = distance
			if distance > best_distance:
				best_distance = distance
				best_index = index
		pool.append(candidates[best_index])
	return pool

func distant_respawn_point(include_player: bool) -> Vector3:
	var clear_points: Array[Vector3] = []
	var distances := PackedFloat32Array()
	var best_distance := 0.0
	var clearance := BoxShape3D.new()
	clearance.size = Vector3(1.7, 1.65, 1.7)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	query.collision_mask = 1 | PONDS.WALK_BARRIER
	var space := get_world_3d().direct_space_state
	for point in respawn_candidates:
		query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * 0.90)
		if not space.intersect_shape(query, 1).is_empty():
			continue
		var nearest := 96.0
		if include_player:
			nearest = minf(nearest, point.distance_to(player.position))
		for bot in bots:
			nearest = minf(nearest, point.distance_to(bot.position))
		clear_points.append(point)
		distances.append(nearest)
		best_distance = maxf(best_distance, nearest)

	# Give every clear, sufficiently distant point a chance. In a crowded
	# arena, pick among the safest available points.
	if clear_points.is_empty():
		return Vector3.INF
	var ranked := distances.duplicate()
	ranked.sort()
	var varied_minimum := ranked[maxi(0, ranked.size() - 3)]
	var minimum := minf(varied_minimum, maxf(best_distance * 0.65, minf(PREFERRED_RESPAWN_DISTANCE, best_distance - 6.0)))
	var distant: Array[Vector3] = []
	for index in range(clear_points.size()):
		if distances[index] >= minimum:
			distant.append(clear_points[index])
	return distant.pick_random()

func update_timed_respawns(delta: float) -> void:
	if player_respawn_left > 0.0:
		player_respawn_left = maxf(0.0, player_respawn_left - delta)
		if player_respawn_left <= 0.0:
			var point := distant_respawn_point(false)
			if point == Vector3.INF:
				player_respawn_left = 0.25
			else:
				player.position = point
				player.velocity = Vector3.ZERO
				player.set_climbing_ladder(false, Transform3D.IDENTITY, 0.0, Vector3.ZERO)
				player.set_hiding(false)
				set_crouched(false)
				camera.position.y = STANDING_EYE
				camera.rotation.x = 0
				player.collision_layer = player_collision_layer
				marker_view.reset_motion()
				marker_view.show()
				coyote_left = 0.0
				jump_buffer_left = 0.0
				health = hit_limit(player)
				reset_loadout()
				ammo = magazine_size()
				reload = 0.0
				cooldown = 0.0
				go_left = 0.0
				if touch != null:
					touch.clear_input()
				update_hit_counter()
		update_timed_respawn_countdown()
	for index in range(bot_respawns.size() - 1, -1, -1):
		var pending := bot_respawns[index]
		pending.left -= delta
		if pending.left > 0.0:
			continue
		var point := distant_respawn_point(player_respawn_left <= 0.0)
		if point == Vector3.INF:
			pending.left = 0.25
			continue
		var bot := actor(point, true, pending.team, pending.skin)
		bot.set_meta("rapid_fire", pending.rapid_fire)
		bot.set_meta("extra_hits", pending.extra_hits)
		bot.set_meta("health", hit_limit(bot))
		if pending.laser >= 0:
			supplies.equip_laser(bot, pending.laser)
		bots.append(bot)
		bot_ai.register(bot, pending.team, bots.size() - 1, bot_personality(pending.skin))
		bot_respawns.remove_at(index)

func update_timed_respawn_countdown() -> void:
	respawn_screen.visible = player_respawn_left > 0.0
	if respawn_screen.visible:
		crosshair.hide()
		countdown_label.hide()
		respawn_number.text = str(ceili(player_respawn_left))
	else:
		update_countdown()

func remaining_opponents() -> int:
	var count := 0
	for bot in bots:
		if int(bot.get_meta("team")) == 1:
			count += 1
	return count

func bot_personality(skin: int) -> int:
	return dev_bot.personality if dev_bot != null and skin == dev_bot.slot else skin

func damage_bot(bot: CharacterBody3D, from: Vector3, scoring_team: int) -> void:
	if absorb_armor_hit(bot):
		bot_ai.hit(bot, from)
		return
	var remaining := int(bot.get_meta("health")) - 1
	if timed_match:
		team_hits[scoring_team] += 1
		bot.set_meta("health", remaining)
		if remaining <= 0:
			bot_respawns.append({
				"left": TIMED_RESPAWN_SECONDS, "team": bot.get_meta("team"), "skin": bot.get_meta("skin"),
				"rapid_fire": bot.get_meta("rapid_fire", false), "extra_hits": bot.get_meta("extra_hits", 0),
				"laser": bot.get_meta("laser_color", -1)
			})
			remove_tagged_bot(bot)
			return
	else:
		remaining = 0 if cheats.get("one_hit", false) else remaining
		bot.set_meta("health", remaining)
		if remaining <= 0:
			remove_tagged_bot(bot)
			return
	bot_ai.hit(bot, from)
	bot.get_meta("paint_sprite").play_action("Hit", 2)

func remove_tagged_bot(bot: CharacterBody3D) -> void:
	bots.erase(bot)
	bot_ai.remove(bot)
	bot.collision_layer = 0
	if bot.has_meta("pickup_laser"):
		bot.get_meta("pickup_laser").hide()
	var duration: float = bot.get_meta("paint_sprite").play_elimination()
	if duration <= 0.0:
		bot.hide()
		bot.queue_free()
		return
	defeated_bots.append(bot)
	get_tree().create_timer(duration).timeout.connect(func():
		if is_instance_valid(bot) and defeated_bots.has(bot):
			defeated_bots.erase(bot)
			bot.queue_free())

func paint_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func add_splat(point: Vector3, normal: Vector3, color: Color, radius: float) -> void:
	if normal.is_zero_approx():
		return
	var limit := 64 if mobile_mode else 128
	while arena_splats.get_child_count() >= limit:
		var oldest := arena_splats.get_child(0)
		arena_splats.remove_child(oldest)
		oldest.queue_free()
	var mark := BULLET_IMPACT.make(radius)
	arena_splats.add_child(mark)
	PAINT_SPLAT.place(mark, point, normal)
	get_tree().create_timer(20.0).timeout.connect(mark.queue_free)

func update_countdown() -> void:
	crosshair.visible = countdown_left <= 0.0
	countdown_label.visible = countdown_left > 0.0 or go_left > 0.0
	countdown_label.text = str(ceili(countdown_left)) if countdown_left > 0.0 else "GO!"

func create_respawn_screen(overlay: CanvasLayer) -> void:
	respawn_screen = ColorRect.new()
	respawn_screen.color = Color.BLACK
	respawn_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	respawn_screen.hide()
	overlay.add_child(respawn_screen)
	respawn_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	respawn_screen.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(stack)

	var title := Label.new()
	title.text = "Toasted"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	stack.add_child(title)
	respawn_number = Label.new()
	respawn_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	respawn_number.add_theme_font_size_override("font_size", 64)
	stack.add_child(respawn_number)

func create_loss_popup(overlay: CanvasLayer) -> void:
	loss_popup = ColorRect.new()
	loss_popup.color = Color("#0a1015bb")
	loss_popup.hide()
	overlay.add_child(loss_popup)
	loss_popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	loss_popup.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#24373d")
	style.border_color = Color("#65848b")
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	for side in [SIDE_TOP, SIDE_BOTTOM, SIDE_LEFT, SIDE_RIGHT]:
		style.set_content_margin(side, 24)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 18)
	panel.add_child(layout)
	result_message = Label.new()
	result_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_message.add_theme_font_size_override("font_size", 30)
	layout.add_child(result_message)
	return_button = Button.new()
	return_button.text = "Return to Main Menu"
	return_button.custom_minimum_size.y = 40
	return_button.pressed.connect(return_from_loss)
	layout.add_child(return_button)

func finish_objective(team: int) -> void:
	if online_coop:
		if coop_round_result == 0:
			record_coop_round(1 if team == 0 else -1)
			online_client.send(JSON.stringify({"c": coop_snapshot()}))
			finish_coop_if_decided()
		return
	var mine := 1 if online_client != null and not online_host else 0
	if team == mine:
		if mobile_mode or online_client != null:
			show_match_result("Objective captured! Your team wins the round.")
		else:
			outcome = "Objective captured! Your team wins the round. Press Enter to restart."
	else:
		show_match_result("The opposing team captured the objective." if online_client == null else "Your opponent captured the objective.")

func show_loss_popup() -> void:
	show_match_result("Failed-No PTO Approved")

func show_match_result(label: String) -> void:
	if emotes != null:
		emotes.stop()
	respawn_screen.hide()
	outcome = label
	result_message.text = label
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if touch != null:
		touch.hide()
	loss_popup.show()
	return_button.grab_focus()

func return_from_loss() -> void:
	if menu_requested.get_connections().is_empty():
		get_tree().change_scene_to_file("res://menu.tscn")
	else:
		menu_requested.emit()

func create_hit_counter(overlay: CanvasLayer) -> void:
	hit_row = VBoxContainer.new()
	hit_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hit_row.add_theme_constant_override("separation", 3)
	overlay.add_child(hit_row)
	hit_row.anchor_left = 0.5
	hit_row.anchor_right = 0.5
	hit_row.offset_top = 18
	health_caption = Label.new()
	health_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	health_caption.add_theme_font_size_override("font_size", 16)
	health_caption.add_theme_color_override("font_outline_color", Color.BLACK)
	health_caption.add_theme_constant_override("outline_size", 4)
	hit_row.add_child(health_caption)
	health_bar = ProgressBar.new()
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_bar.show_percentage = false
	health_bar.max_value = 100
	health_bar.custom_minimum_size.y = 16
	empty_hit_style = StyleBoxFlat.new()
	empty_hit_style.bg_color = Color("#263147")
	empty_hit_style.border_color = Color("#d8e0e7")
	empty_hit_style.set_border_width_all(2)
	empty_hit_style.set_corner_radius_all(5)
	filled_hit_style = StyleBoxFlat.new()
	filled_hit_style.bg_color = Color("#35c66d")
	filled_hit_style.set_corner_radius_all(5)
	health_bar.add_theme_stylebox_override("background", empty_hit_style)
	health_bar.add_theme_stylebox_override("fill", filled_hit_style)
	hit_row.add_child(health_bar)
	get_viewport().size_changed.connect(update_hit_counter)

func update_hit_counter() -> void:
	if not is_instance_valid(health_bar) or not is_instance_valid(player):
		return
	var capacity := maxi(1, hit_limit(player))
	var armor := int(player.get_meta("armor_hits", 0))
	var percent := clampf(float(health) / capacity * 100.0, 0.0, 100.0)
	health_bar.value = percent
	filled_hit_style.bg_color = Color("#35c66d") if percent > 50.0 else (Color("#e6b43a") if percent > 25.0 else Color("#e23c42"))
	health_caption.text = "HEALTH %d%%" % roundi(percent)
	if armor > 0:
		health_caption.text += "  |  ARMOR %d" % armor
	var width := clampf(get_viewport().get_visible_rect().size.x * 0.32, 125.0, 300.0)
	hit_row.offset_left = -width / 2.0
	hit_row.offset_right = width / 2.0

func update_hud() -> void:
	var message := "" if loss_popup.visible else outcome
	if not mobile_mode and outcome.is_empty() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		message = "Click the arena to start the countdown." if countdown_left > 0.0 and online_client == null else "Click the arena to capture the mouse."
	if online_coop and health <= 0 and outcome.is_empty():
		message = "Eliminated · Your teammate is still playing"
	if online_coop and coop_round_result != 0 and outcome.is_empty():
		message = ("Round won" if coop_round_result == 1 else "Round lost") + " · Next round shortly"
	var status := "%s  ·  " % MARKERS.NAMES[marker_id] + ("Reloading" if reload > 0 else "%d / %d rounds" % [ammo, reserve_ammo()])
	status += "   |   Stamina %d%%" % roundi(stamina)
	if ammo == 0 and reserve_ammo() == 0 and reload <= 0.0:
		status += "   |   OUT OF AMMO"
	if player.get_meta("rapid_fire", false):
		status += "   |   Rapid fire ×2"
	var cloak := ceili(float(player.get_meta("cloak_seconds", 0.0)))
	if cloak > 0:
		status += "   |   Cloaked %ds" % cloak
	if supplies.notice_left > 0.0:
		message = supplies.notice if message.is_empty() else message + "   |   " + supplies.notice
	if dev_bot != null:
		status += "   |   DEV BOT TEST"
	if not cheats.is_empty():
		status += "   |   CHEATS ON"
	if outcome.is_empty() and player != null:
		var hint := ""
		if player.climbing:
			hint = "Climbing: %s up, %s down, %s let go" % [control_labels.forward, control_labels.back, control_labels.jump]
		elif player.near_ladder:
			hint = "Face the ladder and hold %s to climb" % control_labels.forward
		elif nearest_door() != null:
			hint = "%s open / close door" % control_labels.door
		if supplies.nearest_weapon_drop() != null:
			var near_weapon: Node = supplies.nearest_weapon_drop()
			hint = ("%s swap to %s" % ["Tap SWAP to" if mobile_mode else control_labels.swap, near_weapon.NAMES[near_weapon.kind]] + ("   " + hint if not hint.is_empty() else ""))
		if primary_id >= 0:
			hint = (hint + "   " if not hint.is_empty() else "") + "%s switch to %s" % ["Tap SIDE to" if mobile_mode else control_labels.sidearm, "primary" if marker_id == MARKERS.PISTOL else "pistol"]
		if player.hiding:
			hint = ("HIDDEN   " + hint).strip_edges()
		if not hint.is_empty():
			message = hint if message.is_empty() else message + "   " + hint
	var summary := ("Round %d/5 · Players %d – %d Bots · %d bots left" % [coop_round, coop_wins, coop_losses, remaining_opponents()] if online_coop else "Online Duel") if online_client != null else "Opponents: %d" % remaining_opponents()
	if timed_match:
		var seconds := ceili(time_left)
		summary = "%d:%02d   |   Hits: %d – %d" % [floori(seconds / 60.0), seconds % 60, team_hits[0], team_hits[1]]
	if objectives != null and objectives.active():
		summary += "   |   " + objectives.status()
	var controls := keyboard_hud
	if mobile_mode:
		controls = "Left stick: move    Drag right side: look    Double-tap right side: jump    AIM: tap to toggle"
		touch.set_door_available(nearest_door() != null)
		touch.set_weapon_buttons(supplies.nearest_weapon_drop() != null, primary_id >= 0)
		if player.climbing:
			message = "Move stick up/down to climb. Jump to let go."
		elif player.near_ladder:
			message = "Face the ladder and move forward."
		elif nearest_door() != null:
			message = "Tap DOOR to open or close."
	hud.text = "%s   |   %s\n%s\n%s" % [status, summary, controls, message]

func urban_footprint() -> PackedVector2Array:
	var outline := PackedVector2Array()
	for vertex in URBAN_BORDER.LOOP:
		outline.append((Vector2(vertex) - URBAN_BORDER.GRID_CENTER) * 6.0)
	return outline

func build_urban_arena() -> void:
	spawn = Vector3(0, 0.1, 31.8)
	var border := URBAN_BORDER.new()
	border.grid_scale = 6.0
	add_child(border)
	border.generate_border(self)
	border.draw_footprint()
	box(Vector3(0, 0.005, 2), Vector3(16, 0.01, 54), Color("#3f454a"), self, false)
	for x in [-8, 8]:
		box(Vector3(x, 0.028, 2), Vector3(1.5, 0.055, 54), Color("#a29d90"), self, false)
	for z in range(-23, 29, 5):
		box(Vector3(0, 0.012, z), Vector3(0.14, 0.015, 2.0), Color("#d2ad5c"), self, false)
	for x in [-16, 16]:
		for z in [-19, 9, 23]:
			box(Vector3(x, 0.62, z), Vector3(3.8, 1.24, 1.5), Color("#777b78"))
			box(Vector3(x, 1.18, z), Vector3(3.9, 0.13, 1.58), Color("#b08f56"), self, false)
	build_field_day()
	STREET_PROPS.new().build(self)

func build_field_day() -> void:
	var cover_points := [Vector3(-4, 0.6, 13), Vector3(5, 0.6, 8), Vector3(-6, 0.6, -12), Vector3(7, 0.6, -14)]
	var cover_size := Vector3(2, 1.2, 2)
	# Dimensions from the imported GLB, including its authored node scale.
	var container_size := Vector3(1.38, 1.289185, 3.046667) * 0.27
	for index in range(cover_points.size()):
		var cover := box(cover_points[index], cover_size, Color.WHITE, self, true, false)
		var display := Node3D.new()
		display.position.y = -cover_size.y * 0.5
		display.scale = cover_size / container_size
		cover.add_child(display)
		display.add_child(CONTAINER_COVER[index % CONTAINER_COVER.size()].instantiate())

	var building := Color("#695943")
	box(Vector3(0, 1.95, -4), Vector3(8, 0.1, 6), building)
	box(Vector3(0, 3.95, -4), Vector3(8, 0.1, 6), building)
	for x in [-3.9, 3.9]:
		box(Vector3(x, 1, -4), Vector3(0.2, 2, 6), building)
	box(Vector3(0, 1, -6.9), Vector3(8, 2, 0.2), building)
	box(Vector3(0, 2.4, -6.9), Vector3(8, 0.8, 0.2), building)
	box(Vector3(0, 2.4, -1.1), Vector3(8, 0.8, 0.2), building)
	box(Vector3(4.85, 1.94, -2.48), Vector3(2.4, 0.12, 2.5), building)
	# Raised exterior steps. Each tread rises 0.2 m.
	for step in range(10):
		var height := (step + 1) * 0.2
		box(Vector3(5, height / 2.0, 4 - step * 0.55),
			Vector3(1.8, height, 0.56), Color("#7b6b55"), self, false)
	# A continuous collision ramp lets CharacterBody3D climb the visible steps.
	var ramp := box(Vector3(5, 0.94, 1.525), Vector3(1.75, 0.12, 5.89),
		building, self, true, false)
	ramp.rotation.x = atan2(2.0, 5.5)


func create_edge_glow(overlay: CanvasLayer) -> void:
	for side in 2:
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(0.89, 0.16, 0.16, 1.0), Color(0.89, 0.16, 0.16, 0.0)])
		gradient.offsets = PackedFloat32Array([0.0, 1.0])
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill_from = Vector2(0, 0) if side == 0 else Vector2(1, 0)
		texture.fill_to = Vector2(1, 0) if side == 0 else Vector2(0, 0)
		texture.width = 128
		texture.height = 4
		var strip := TextureRect.new()
		strip.texture = texture
		strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		strip.stretch_mode = TextureRect.STRETCH_SCALE
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.add_child(strip)
		strip.anchor_top = 0.0
		strip.anchor_bottom = 1.0
		strip.anchor_left = 0.0 if side == 0 else 1.0 - GLOW_WIDTH
		strip.anchor_right = GLOW_WIDTH if side == 0 else 1.0
		strip.offset_left = 0.0
		strip.offset_right = 0.0
		strip.offset_top = 0.0
		strip.offset_bottom = 0.0
		strip.modulate.a = 0.0
		edge_glow_nodes.append(strip)

func flash_edges(strength: float) -> void:
	edge_glow = maxf(edge_glow, strength)

func _process(delta: float) -> void:
	if is_instance_valid(minimap):
		minimap.queue_redraw()
	if is_instance_valid(compass_label) and is_instance_valid(player):
		var heading := fposmod(rad_to_deg(-player.rotation.y), 360.0)
		var direction: String = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][int(round(heading / 45.0)) % 8]
		compass_label.text = "%s  •  %03d°" % [direction, roundi(heading) % 360]
		damage_left = maxf(0.0, damage_left - delta)
		damage_label.visible = damage_left > 0.0
		if damage_left > 0.0:
			var offset := player.global_basis.inverse() * (damage_source - player.global_position)
			var side := "FRONT" if offset.z < 0.0 else "REAR"
			if absf(offset.x) > absf(offset.z):
				side = "RIGHT" if offset.x > 0.0 else "LEFT"
			damage_label.text = "INCOMING • " + side
			damage_label.modulate.a = minf(1.0, damage_left * 2.0)
	if is_instance_valid(spatial_audio) and is_instance_valid(camera):
		var actors: Array = bots.duplicate()
		if is_instance_valid(opponent) and has_opponent_pose and not actors.has(opponent):
			actors.append(opponent)
		spatial_audio.update_steps(actors, camera.global_position, delta, countdown_left <= 0.0 and outcome.is_empty() and coop_round_result == 0 and (online_client != null or mobile_mode or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED))
	if edge_glow > 0.0:
		edge_glow = move_toward(edge_glow, 0.0, delta * 1.1)
	for strip in edge_glow_nodes:
		strip.modulate.a = edge_glow

# Tracks each actor's highest point since last standing so landings can hurt.
func update_falls() -> void:
	var actors_to_check: Array = [player] + bots
	for body: CharacterBody3D in actors_to_check:
		if not is_instance_valid(body) or body.collision_layer == 0:
			continue
		var height: float = body.global_position.y
		var last_height := float(body.get_meta("fall_last_y", height))
		var peak := float(body.get_meta("fall_peak", height))
		body.set_meta("fall_last_y", height)
		var resting: bool = body.is_on_floor() or (body == player and (player.climbing or player.hiding))
		if body != player and bot_ai.states.has(body) and bot_ai.states[body].climbing:
			resting = true
		if absf(height - last_height) > 1.5:
			peak = height
		if resting:
			var drop: float = peak - height
			if body == player and player_respawn_left <= 0.0 and outcome.is_empty():
				if drop >= FALL_DAMAGE_DROP:
					hurt_player(true)
				elif drop >= FALL_WARNING_DROP:
					flash_edges(GLOW_HALF)
			elif body != player and drop >= FALL_DAMAGE_DROP and bots.has(body):
				damage_bot(body, body.global_position, 1 - int(body.get_meta("team", 1)))
			peak = height
		else:
			peak = maxf(peak, height)
		body.set_meta("fall_peak", peak)

func rebuild_marker_view() -> void:
	if scope_view != null:
		set_scope(false)
	var was_hidden: bool = marker_view != null and not marker_view.visible
	if marker_view != null:
		marker_view.queue_free()
	marker_view = MARKER_VIEW.new()
	camera.add_child(marker_view)
	marker_view.build(marker_id, outfit_color)
	marker_view.visible = not was_hidden
	create_shot_audio()

func equip_weapon(weapon: int) -> void:
	if weapon == marker_id:
		return
	ammo_store[marker_id] = ammo
	marker_id = weapon
	ammo = int(ammo_store.get(weapon, MAGAZINES[weapon]))
	reload = 0.0
	cooldown = 0.3
	clear_trigger()
	if touch != null:
		touch.cancel_aim()
	rebuild_marker_view()

# Everyone starts each round and each respawn with only the pistol.
func reset_loadout() -> void:
	primary_id = -1
	ammo_store.clear()
	reserve_store.clear()
	reserve_store[MARKERS.PISTOL] = MAGAZINES[MARKERS.PISTOL] * RESERVE_MAGAZINES
	stamina = 100.0
	sprint_locked = false
	var changed := marker_id != MARKERS.PISTOL
	marker_id = MARKERS.PISTOL
	if marker_view != null and changed:
		rebuild_marker_view()

func weapon_swap_allowed() -> bool:
	return outcome == "" and countdown_left <= 0.0 and player_respawn_left <= 0.0

func swap_weapon() -> void:
	if not weapon_swap_allowed():
		return
	var pickup: Node = supplies.nearest_weapon_drop()
	if pickup == null:
		return
	var weapon: int = pickup.kind - supplies.PICKUP.WEAPON_BASE
	var old := primary_id
	var drop_point: Vector3 = player.global_position + (-player.global_basis.z) * 1.1 + Vector3.UP * 0.9
	supplies.remove_pickup(pickup.id)
	if online_client != null:
		online_client.send(JSON.stringify({"g": [pickup.id, 0]}))
	if old >= 0 and online_client == null:
		supplies.spawn_weapon_drop(old, drop_point, 30.0)
		ammo_store.erase(old)
		reserve_store.erase(old)
	primary_id = weapon
	ammo_store.erase(weapon)
	reserve_store[weapon] = MAGAZINES[weapon] * RESERVE_MAGAZINES
	if marker_id != MARKERS.PISTOL:
		marker_id = MARKERS.PISTOL
		ammo = int(ammo_store.get(MARKERS.PISTOL, MAGAZINES[MARKERS.PISTOL]))
	equip_weapon(weapon)
	supplies.notice = "Equipped " + MARKERS.NAMES[weapon]
	supplies.notice_left = 2.5

func switch_sidearm() -> void:
	if not weapon_swap_allowed() or primary_id < 0:
		return
	equip_weapon(MARKERS.PISTOL if marker_id == primary_id else primary_id)

func create_shot_audio() -> void:
	if is_instance_valid(shot_audio):
		shot_audio.queue_free()
	shot_audio = AudioStreamPlayer.new()
	shot_audio.stream = SHOT_SOUNDS[MARKER_VIEW.MODEL_IDS[marker_id]]
	shot_audio.pitch_scale = [1.0, 1.0, 1.0, 1.16, 0.95, 1.09, 1.26, 1.05][marker_id]
	shot_audio.volume_db = -18.0 if marker_id == MARKERS.SCOUT else -9.0
	shot_audio.max_polyphony = 3
	add_child(shot_audio)
	if not is_instance_valid(reload_audio):
		reload_audio = AudioStreamPlayer.new()
		reload_audio.stream = make_reload_sound()
		reload_audio.volume_db = -12.0
		add_child(reload_audio)

func make_reload_sound() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(8820 * 2)
	for i in 8820:
		var time := float(i) / 22050.0
		var pulse := exp(-absf(time - 0.035) * 145.0) + exp(-absf(time - 0.24) * 160.0)
		data.encode_s16(i * 2, roundi(sin(time * TAU * 780.0) * pulse * 14000.0))
	wav.data = data
	return wav

func spawn_break_fragments(point: Vector3, kind: String) -> void:
	var color := Color("#b0e5ee") if kind == "glass" else (Color("#ad906a") if kind in ["wood", "cardboard"] else Color("#bd9873"))
	for i in (5 if mobile_mode else 9):
		var shard := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.045, 0.08, 0.025) if kind == "glass" else Vector3(0.07, 0.05, 0.045)
		shard.mesh = mesh
		shard.material_override = paint_material(color)
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shard)
		shard.global_position = point
		var end := point + Vector3(randf_range(-0.8, 0.8), -0.8, randf_range(-0.8, 0.8))
		var tween := shard.create_tween()
		tween.tween_property(shard, "position", to_local(end), 0.45)
		tween.tween_callback(shard.queue_free)

func spawn_casing() -> void:
	if not is_instance_valid(casing_root) or casing_root.get_child_count() >= (12 if mobile_mode else 30):
		return
	var casing := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.009
	mesh.bottom_radius = 0.009
	mesh.height = 0.038
	mesh.radial_segments = 6
	casing.mesh = mesh
	casing.material_override = paint_material(Color("#d6ad58"))
	casing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	casing_root.add_child(casing)
	casing.global_position = camera.global_position + camera.global_basis.x * 0.21 - camera.global_basis.z * 0.36 - Vector3.UP * 0.14
	var end := casing.position + camera.global_basis.x * 0.9 - Vector3.UP * 0.8
	var tween := casing.create_tween().set_parallel(true)
	tween.tween_property(casing, "position", end, 0.55)
	tween.tween_property(casing, "rotation", Vector3(4.0, 2.5, 5.0), 0.55)
	tween.chain().tween_callback(casing.queue_free)
