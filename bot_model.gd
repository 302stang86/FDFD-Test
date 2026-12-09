extends Node3D
# 3D character for a bot. It keeps the interface of the old pixel sprite
# (setup / set_crouching / update_motion / paint) so arena.gd and bot_ai.gd barely change.

const CHARACTER_MODELS := preload("res://character_models.gd")
const DEV_BOT := preload("res://dev_bot.gd")
const PAINT_SPLAT := preload("res://paint_splat.gd")
const LEG_RIG := preload("res://leg_crouch_rig.gd")
const MENU_DANCE := preload("res://menu_dance.gd")
const ALLY_COLOR := Color(0.12, 0.56, 1.0, 0.5)
const ALLY_GLOW := Color(0.04, 0.36, 1.0, 0.22)
var badge_phase := 0.0
const TURN_SPEED := 12.0
const STRIDE_RATE := 3.6
const MAX_STAINS := 14

var imported_animation: AnimationPlayer
var imported_skeleton: Skeleton3D
var ground_speed := 0.0
var climbing := false
var action_priority := 0
var eliminated := false
var dancing := false

var skin_id := 0
var model: Node3D
var parts: Dictionary = {}
var leg_rigs: Dictionary = {}
var heading := 0.0
var walk_phase := 0.0
var walk_blend := 0.0
var crouching := false
var crouch_blend := 0.0
var rest_origins := {}
var ally_badge: Label3D
var stains: Array[MeshInstance3D] = []

func setup(skin: int, allied: bool, replacement: DEV_BOT = null) -> void:
	skin_id = skin
	if replacement == null:
		replacement = DEV_BOT.bundled(skin)
	if replacement != null:
		model = Node3D.new()
		add_child(model)
		var imported := replacement.scene.instantiate() as Node3D
		model.add_child(imported)
		imported.scale *= CHARACTER_MODELS.STAND_HEIGHT / replacement.height
		imported_animation = imported.find_children("*", "AnimationPlayer", true, false)[0]
		imported_skeleton = imported.find_children("*", "Skeleton3D", true, false)[0]
		install_hair_springs(imported_skeleton, replacement.height)
		imported_animation.animation_finished.connect(func(_clip: StringName): action_priority = 0)
		update_imported_motion()
		imported_animation.advance(0.0)
	else:
		model = CHARACTER_MODELS.make(skin)
		add_child(model)
		for part_name in CHARACTER_MODELS.PARTS:
			var part := model.find_child(part_name, true, false) as Node3D
			if part != null:
				parts[part_name] = part
				rest_origins[part_name] = part.position
		for key in ["LegA", "LegB"]:
			var part: Node3D = parts.get(key)
			if part != null:
				var rig := LEG_RIG.new()
				if rig.install(part):
					leg_rigs[key] = rig
	if allied:
		ally_badge = Label3D.new()
		ally_badge.text = "▼"
		ally_badge.font_size = 64
		ally_badge.outline_size = 8
		ally_badge.outline_modulate = ALLY_GLOW
		ally_badge.pixel_size = 0.0035
		ally_badge.modulate = ALLY_COLOR
		ally_badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		ally_badge.no_depth_test = false
		add_child(ally_badge)
	refresh()

# Optional auxiliary chains are present only on newly exported flowing hair.
# Legacy models and fixed short styles incur no spring simulation cost.
static func install_hair_springs(rig: Skeleton3D, height: float) -> void:
	if rig == null or rig.find_bone("Hair_Side_L_1") < 0:
		return
	var simulator := SpringBoneSimulator3D.new()
	simulator.name = "HairSprings"
	rig.add_child(simulator)
	var collars := ["Neck", "Chest", "UpperArm_L", "UpperArm_R"]
	for bone_name in collars:
		if rig.find_bone(bone_name) < 0:
			continue
		var capsule := SpringBoneCollisionCapsule3D.new()
		capsule.name = "HairCollision_" + bone_name
		simulator.add_child(capsule)
		capsule.bone_name = bone_name
		if bone_name == "Chest":
			capsule.radius = height * 0.060
			capsule.height = height * 0.16
			capsule.set_position_offset(Vector3(0, height * 0.025, 0))
		elif bone_name == "Neck":
			capsule.radius = height * 0.032
			capsule.height = height * 0.085
		else:
			capsule.radius = height * 0.030
			capsule.height = height * 0.13
			var side := 1.0 if bone_name.ends_with("_L") else -1.0
			capsule.set_position_offset(Vector3(side * height * 0.025, 0, 0))
			capsule.set_rotation_offset(Quaternion(Vector3.BACK, side * PI * 0.5))
	var roots := ["Hair_Side_L", "Hair_Side_R", "Hair_Back_L", "Hair_Back_R"]
	simulator.set_setting_count(roots.size())
	for i in roots.size():
		simulator.set_root_bone_name(i, roots[i] + "_1")
		simulator.set_end_bone_name(i, roots[i] + "_4")
		simulator.set_radius(i, height * 0.004)
		simulator.set_stiffness(i, 0.55)
		simulator.set_drag(i, 0.7)
		simulator.set_gravity(i, 0.15)
		simulator.set_gravity_direction(i, Vector3.DOWN)
		simulator.set_enable_all_child_collisions(i, true)

func set_crouching(enabled: bool) -> void:
	if crouching == enabled:
		return
	crouching = enabled
	refresh()

func refresh() -> void:
	if ally_badge != null:
		var height: float = lerpf(CHARACTER_MODELS.STAND_HEIGHT, CHARACTER_MODELS.CROUCH_HEIGHT, crouch_blend)
		ally_badge.position.y = height + 0.28 + sin(badge_phase) * 0.045

func _process(delta: float) -> void:
	badge_phase = fposmod(badge_phase + delta * 2.5, TAU)
	crouch_blend = move_toward(crouch_blend, 1.0 if crouching else 0.0, delta * 6.5)
	if imported_animation != null:
		update_imported_motion()
		refresh()
		return
	var lean := smoothstep(0.0, 1.0, crouch_blend)
	var leg_amplitude: float = CHARACTER_MODELS.LEG_SWING[skin_id]
	var swing := sin(walk_phase) * walk_blend * leg_amplitude * lerpf(1.0, 0.36, lean)
	var drop := 0.27 * lean
	if not leg_rigs.is_empty():
		drop = 0.0
		for rig in leg_rigs.values():
			drop += rig.drop_for(lean)
		drop /= leg_rigs.size()
	var pelvis := Vector3(0, 0.68, 0)
	var shift := Vector3(0, -drop, -0.11 * lean)
	var tilt := 0.30 * lean
	var torso_basis := Basis(Vector3.RIGHT, tilt)
	for key in ["Torso", "ArmA", "ArmB"]:
		var origin: Vector3 = rest_origins.get(key, pelvis)
		var offset := pelvis + torso_basis * (origin - pelvis) + shift - origin
		var angle := tilt
		if key == "ArmA":
			angle -= 0.85 * lean + swing * 0.8
		elif key == "ArmB":
			angle -= 0.70 * lean - swing * 0.8
		pose_part(key, offset, angle)
	pose_leg("LegA", lean, swing)
	pose_leg("LegB", lean, -swing)
	if ally_badge != null:
		ally_badge.position.y = lerpf(CHARACTER_MODELS.STAND_HEIGHT, CHARACTER_MODELS.CROUCH_HEIGHT, lean) + 0.28 + sin(badge_phase) * 0.045

func update_imported_motion() -> void:
	if eliminated or action_priority > 0:
		return
	var action := "Idle"
	if climbing:
		action = "Climb"
	elif crouching:
		action = "CrouchWalk" if ground_speed > 0.35 else "Crouch"
	elif ground_speed > 0.35:
		action = "Run" if ground_speed > 3.0 else "Walk"
	var clip := StringName("FDFD_" + action)
	if not imported_animation.has_animation(clip):
		clip = &"FDFD_Idle"
	if not imported_animation.has_animation(clip):
		return
	var rate := 1.0
	if action == "Walk":
		rate = clampf(ground_speed / 2.0, 0.65, 1.5)
	elif action == "Run":
		rate = clampf(ground_speed / 4.5, 0.75, 1.35)
	elif action == "CrouchWalk":
		rate = clampf(ground_speed / 1.6, 0.65, 1.5)
	if imported_animation.current_animation != clip:
		imported_animation.play(clip, 0.13)
	imported_animation.speed_scale = rate

func set_climbing(enabled: bool) -> void:
	climbing = enabled

func play_action(action: String, priority: int, duration := 0.0) -> void:
	if imported_animation == null or eliminated or priority < action_priority:
		return
	var clip := StringName("FDFD_" + ("Crouch" if crouching else "") + action)
	if not imported_animation.has_animation(clip):
		return
	action_priority = priority
	imported_animation.speed_scale = 1.0
	var speed := imported_animation.get_animation(clip).length / duration if duration > 0.0 else 1.0
	imported_animation.stop(true)
	imported_animation.play(clip, 0.07, speed)

# Menu only: dance on the spot until stop_dance() hands control back to idle.
func start_dance() -> void:
	if imported_animation == null or eliminated:
		return
	var clip := MENU_DANCE.clip_for(imported_animation, imported_skeleton)
	if clip.is_empty():
		return
	dancing = true
	action_priority = 1
	imported_animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	imported_animation.speed_scale = 1.0
	imported_animation.play(clip, 0.25)

func stop_dance() -> void:
	if not dancing:
		return
	dancing = false
	action_priority = 0
	if imported_animation.has_animation(&"FDFD_Idle"):
		imported_animation.play(&"FDFD_Idle", 0.35)

func play_elimination() -> float:
	if imported_animation == null:
		return 0.0
	eliminated = true
	if ally_badge != null:
		ally_badge.hide()
	var clip := &"FDFD_Eliminated"
	if not imported_animation.has_animation(clip):
		return 0.0
	imported_animation.speed_scale = 1.0
	var length := imported_animation.get_animation(clip).length
	var duration := minf(length, 2.6)
	imported_animation.play(clip, 0.10, length / duration)
	return duration

func pose_leg(key: String, crouch: float, swing: float) -> void:
	var rig: LEG_RIG = leg_rigs.get(key)
	if rig != null:
		rig.pose(crouch, swing * 0.46, maxf(0.0, swing) * 0.22)
	else:
		pose_part(key, Vector3(0, -0.20, -0.04) * crouch, swing)

func pose_part(key: String, offset: Vector3, angle: float) -> void:
	var part: Node3D = parts.get(key)
	if part != null:
		part.position = rest_origins[key] + offset
		part.rotation.x = angle

# facing: world direction the bot looks; speed: ground speed in m/s. delta == 0 snaps the heading.
func update_motion(facing: Vector3, speed: float, delta: float) -> void:
	ground_speed = speed
	if facing.is_zero_approx():
		return
	var target := atan2(facing.x, facing.z)
	heading = target if delta <= 0.0 else lerp_angle(heading, target, clampf(delta * TURN_SPEED, 0.0, 1.0))
	model.rotation.y = heading
	var moving := speed > 0.35
	walk_blend = move_toward(walk_blend, 1.0 if moving else 0.0, maxf(delta, 0.0) * 6.0)
	if moving:
		walk_phase = fposmod(walk_phase + delta * speed * STRIDE_RATE, TAU)

# A paintball hit leaves a splat on the character. `point` is in world space.
func paint(point: Vector3, normal: Vector3, color: Color) -> void:
	var splat := PAINT_SPLAT.make(Color("#a51b20"), randf_range(0.055, 0.085))
	var local := model.to_local(point)
	local.x = clampf(local.x, -0.24, 0.24)
	local.z = clampf(local.z, -0.16, 0.16)
	var parent: Node3D = parts.get("Torso", model)
	if local.y < (0.40 if crouching else 0.66):
		parent = parts.get("LegA" if local.x < 0.0 else "LegB", model)
	var world_position := model.to_global(local)
	if imported_skeleton != null:
		var bone_name := "Chest"
		if local.y < (0.40 if crouching else 0.66):
			bone_name = "Thigh_L" if local.x > 0.0 else "Thigh_R"
		elif local.y > (0.84 if crouching else 1.15):
			bone_name = "Head"
		var bone := imported_skeleton.find_bone(bone_name)
		if bone >= 0:
			var anchor := BoneAttachment3D.new()
			imported_skeleton.add_child(anchor)
			anchor.bone_idx = bone
			parent = anchor
	if local.y < (0.40 if crouching else 0.66):
		var rig: LEG_RIG = leg_rigs.get("LegA" if local.x < 0.0 else "LegB")
		if rig != null:
			parent = rig.stain_parent(world_position)
	parent.add_child(splat)
	PAINT_SPLAT.place(splat, world_position, normal if not normal.is_zero_approx() else model.global_basis.z)
	stains.append(splat)
	if stains.size() > MAX_STAINS:
		var oldest: MeshInstance3D = stains.pop_front()
		if oldest.get_parent() is BoneAttachment3D:
			oldest.get_parent().queue_free()
		else:
			oldest.queue_free()
