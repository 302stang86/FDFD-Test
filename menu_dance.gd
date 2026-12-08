extends RefCounted
# The podium dance for menu characters. A roster character that carries its own clip named
# "Dance..." plays that one. Otherwise a three second loop is built from its idle pose.

const LIBRARY := &"menu"
const LENGTH := 3.0
const RATE := 30.0

static func clip_for(player: AnimationPlayer, skeleton: Skeleton3D) -> StringName:
	for clip in player.get_animation_list():
		if String(clip).to_lower().trim_prefix("fdfd_").begins_with("dance"):
			return clip
	if player.has_animation(&"menu/dance"):
		return &"menu/dance"
	if not player.has_animation(&"FDFD_Idle") or skeleton.find_bone("Hips") < 0:
		return &""
	if not player.has_animation_library(LIBRARY):
		player.add_animation_library(LIBRARY, AnimationLibrary.new())
	player.get_animation_library(LIBRARY).add_animation(&"dance", build(player.get_animation(&"FDFD_Idle"), skeleton))
	return &"menu/dance"

static func build(idle: Animation, skeleton: Skeleton3D) -> Animation:
	var count := skeleton.get_bone_count()
	var local_rotation: Array[Quaternion] = []
	var local_position: Array[Vector3] = []
	for bone in count:
		var rest := skeleton.get_bone_rest(bone)
		local_rotation.append(rest.basis.get_rotation_quaternion())
		local_position.append(rest.origin)
	var prefix := ""
	for track in idle.get_track_count():
		var path := idle.track_get_path(track)
		var bone := skeleton.find_bone(path.get_concatenated_subnames())
		if bone < 0:
			continue
		prefix = String(path.get_concatenated_names())
		if idle.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			local_rotation[bone] = idle.rotation_track_interpolate(track, 0.0)
		elif idle.track_get_type(track) == Animation.TYPE_POSITION_3D:
			local_position[bone] = idle.position_track_interpolate(track, 0.0)
	# Idle pose in skeleton space: +Y is up and the character faces +Z.
	var turn: Array[Quaternion] = []
	var point: Array[Vector3] = []
	turn.resize(count)
	point.resize(count)
	for bone in count:
		var parent := skeleton.get_bone_parent(bone)
		turn[bone] = local_rotation[bone] if parent < 0 else turn[parent] * local_rotation[bone]
		point[bone] = local_position[bone] if parent < 0 else point[parent] + turn[parent] * local_position[bone]
	var hips := skeleton.find_bone("Hips")
	var leg := point[skeleton.find_bone("Thigh_L")].distance_to(point[skeleton.find_bone("Foot_L")])

	var animation := Animation.new()
	animation.length = LENGTH
	animation.loop_mode = Animation.LOOP_LINEAR
	var rotation_tracks: Array[int] = []
	for bone in count:
		var track := animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(track, NodePath(prefix + ":" + skeleton.get_bone_name(bone)))
		rotation_tracks.append(track)
	var hip_track := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(hip_track, NodePath(prefix + ":Hips"))

	for frame in int(LENGTH * RATE) + 1:
		var time := frame / RATE
		var sway := sin(time * TAU / 1.5)
		var beat := time * TAU / 0.75
		var knee := 0.34 * (0.5 - 0.5 * cos(beat * 2.0))
		var shift := Vector3(sway * leg * 0.055, -leg * (1.0 - cos(knee)), 0.0)
		var lean := -asin(clampf(shift.x / leg, -0.5, 0.5))
		var change: Array[Quaternion] = []
		var solved: Array[Quaternion] = []
		change.resize(count)
		solved.resize(count)
		for bone in count:
			var name := skeleton.get_bone_name(bone)
			var parent := skeleton.get_bone_parent(bone)
			var delta := Quaternion.IDENTITY if parent < 0 else change[parent]
			var side := signf(point[bone].x)
			if name == "Hips":
				delta = Quaternion(Vector3.UP, sway * 0.20)
			elif name == "Spine":
				delta = delta * Quaternion(Vector3.BACK, -sway * 0.12)
			elif name == "Chest":
				delta = delta * Quaternion(Vector3.UP, sway * 0.18) * Quaternion(Vector3.BACK, -sway * 0.06)
			elif name == "Head":
				delta = delta * Quaternion(Vector3.RIGHT, 0.10 * sin(beat * 2.0)) * Quaternion(Vector3.BACK, sway * 0.10)
			elif name.begins_with("Thigh_"):
				delta = Quaternion(Vector3.BACK, lean) * Quaternion(Vector3.RIGHT, -knee)
			elif name.begins_with("Shin_"):
				delta = Quaternion(Vector3.BACK, lean) * Quaternion(Vector3.RIGHT, knee)
			elif name.begins_with("Foot_"):
				delta = Quaternion.IDENTITY
			elif name.begins_with("UpperArm_") or name.begins_with("ForeArm_"):
				# Arms pump up in turn: the side the hips move toward goes high.
				var raise := 0.5 + 0.5 * sway * side
				var aim := Vector3(side * 0.85, lerpf(-0.60, 0.30, raise), 0.20)
				if name.begins_with("ForeArm_"):
					aim = Vector3(side * lerpf(0.05, 0.25, raise), lerpf(0.45, 1.0, raise), lerpf(0.85, 0.25, raise))
				var next := skeleton.find_bone(name.replace("UpperArm_", "ForeArm_") if name.begins_with("UpperArm_") else name.replace("ForeArm_", "Hand_"))
				if next >= 0:
					var current := (point[next] - point[bone]).normalized()
					delta = Quaternion(current, aim.normalized())
			change[bone] = delta
			solved[bone] = delta * turn[bone]
			var local := solved[bone] if parent < 0 else solved[parent].inverse() * solved[bone]
			animation.rotation_track_insert_key(rotation_tracks[bone], time, local.normalized())
		var above := skeleton.get_bone_parent(hips)
		var offset := shift if above < 0 else solved[above].inverse() * shift
		animation.position_track_insert_key(hip_track, time, local_position[hips] + offset)
	return animation
