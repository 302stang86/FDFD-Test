extends Node3D
# Retro civilian character. Its motions are copied from the game's roster and dance sets.

const RETARGET := preload("res://anim_retarget.gd")
const PAINT_SPLAT := preload("res://paint_splat.gd")
const ROOT := "res://assets/models/upgrades/civilians/"
const VARIANTS := 20
const PROFILES := preload("res://npc_profiles.gd")
const TURN_SPEED := 10.0
const MAX_STAINS := 6
# name: [source set, source clip, loops, arm swing (-1 keeps the source arms)]
const CLIPS := {
	"idle": [RETARGET.DANCE, "idle", true, -1.0],
	"walk": [RETARGET.ROSTER, "FDFD_Walk", true, 0.75],
	"run": [RETARGET.ROSTER, "FDFD_Run", true, 1.1],
	"crouch": [RETARGET.ROSTER, "FDFD_Crouch", true, 0.0],
	"crouchwalk": [RETARGET.ROSTER, "FDFD_CrouchWalk", true, 0.3],
	"climb": [RETARGET.ROSTER, "FDFD_Climb", true, -1.0],
	"down": [RETARGET.ROSTER, "FDFD_Eliminated", false, -1.0],
}

var variant := 0
var model: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer
var heading := 0.0
var ground_speed := 0.0
var crouching := false
var climbing := false
var eliminated := false
var stains := 0

func setup(index: int, top := Color.WHITE, bottom := Color.WHITE) -> void:
	variant = posmod(index, VARIANTS)
	model = Node3D.new()
	add_child(model)
	var figure := (load(ROOT + "%02d.glb" % variant) as PackedScene).instantiate() as Node3D
	model.add_child(figure)
	apply_clothing_colors(figure,top,bottom)
	skeleton = RETARGET.skeleton_of(figure)
	player = AnimationPlayer.new()
	figure.add_child(player)
	var library := AnimationLibrary.new()
	for clip in CLIPS:
		var plan: Array = CLIPS[clip]
		library.add_animation(clip, RETARGET.bake(figure, RETARGET.CIVILIAN, "civ%d" % variant, plan[0], plan[1], plan[2], plan[3]))
	player.add_animation_library("", library)
	player.play("idle")
	player.seek(randf() * 1.5, true)

func set_crouching(enabled: bool) -> void:
	crouching = enabled

func update_motion(facing: Vector3, speed: float, delta: float) -> void:
	if eliminated:
		return
	ground_speed = speed
	if not facing.is_zero_approx():
		var target := atan2(facing.x, facing.z)
		heading = target if delta <= 0.0 else lerp_angle(heading, target, clampf(delta * TURN_SPEED, 0.0, 1.0))
		model.rotation.y = heading
	var clip := "idle"
	var rate := 1.0
	if climbing:
		clip = "climb"
	elif crouching:
		clip = "crouchwalk" if speed > 0.35 else "crouch"
	elif speed > 2.6:
		clip = "run"
		rate = clampf(speed / 4.3, 0.75, 1.3)
	elif speed > 0.25:
		clip = "walk"
		rate = clampf(speed / 1.8, 0.6, 1.3)
	if player.current_animation != clip:
		player.play(clip, 0.15)
	player.speed_scale = rate

func play_elimination() -> float:
	eliminated = true
	player.speed_scale = 1.0
	var length := player.get_animation("down").length
	var duration := minf(length, 2.4)
	player.play("down", 0.1, length / duration)
	return duration

func paint(point: Vector3, normal: Vector3, color: Color) -> void:
	if stains >= MAX_STAINS:
		return
	stains += 1
	var local := model.to_local(point)
	var bone := "mixamorig_Spine2"
	if local.y < (0.40 if crouching else 0.66):
		bone = "mixamorig_LeftUpLeg" if local.x > 0.0 else "mixamorig_RightUpLeg"
	elif local.y > (0.84 if crouching else 1.12):
		bone = "mixamorig_Head"
	var anchor := BoneAttachment3D.new()
	skeleton.add_child(anchor)
	anchor.bone_name = bone
	var splat := PAINT_SPLAT.make(color.darkened(0.15), randf_range(0.05, 0.08))
	anchor.add_child(splat)
	PAINT_SPLAT.place(splat, point, normal if not normal.is_zero_approx() else model.global_basis.z)

func apply_clothing_colors(figure: Node3D, top: Color, bottom: Color) -> void:
	for node in figure.find_children("*","MeshInstance3D",true,false):
		var instance := node as MeshInstance3D
		if not instance.mesh is ArrayMesh:
			continue
		var old := instance.mesh as ArrayMesh
		var colored := ArrayMesh.new()
		for surface in old.get_surface_count():
			var arrays := old.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors := PackedColorArray()
			for vertex in vertices:
				colors.append(PROFILES.outfit_color(vertex,top,bottom))
			arrays[Mesh.ARRAY_COLOR] = colors
			colored.add_surface_from_arrays(old.surface_get_primitive_type(surface),arrays)
			var source := old.surface_get_material(surface) as BaseMaterial3D
			if source != null:
				var material := source.duplicate() as BaseMaterial3D
				material.vertex_color_use_as_albedo = true
				colored.surface_set_material(surface,material)
		instance.mesh = colored
