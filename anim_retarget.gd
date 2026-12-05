extends RefCounted
# Copies a motion from one humanoid skeleton onto another with different bone names,
# proportions and rest pose. Results are baked into ordinary Animation resources.

const DEV_BOT := preload("res://dev_bot.gd")
const DANCE_ROOT := "res://assets/models/upgrades/dance/"
const RATE := 30.0

# Canonical bone -> [dance set, roster, civilian]
const BONES := {
	"hips": ["B-hips", "Hips", "mixamorig_Hips"],
	"spine": ["B-spine", "Spine", "mixamorig_Spine"],
	"chest": ["B-chest", "Chest", "mixamorig_Spine2"],
	"neck": ["B-neck", "Neck", "mixamorig_Neck"],
	"head": ["B-head", "Head", "mixamorig_Head"],
	"clavicle.l": ["B-shoulder.L", "Clavicle_L", "mixamorig_LeftShoulder"],
	"arm.l": ["B-upperArm.L", "UpperArm_L", "mixamorig_LeftArm"],
	"forearm.l": ["B-forearm.L", "ForeArm_L", "mixamorig_LeftForeArm"],
	"hand.l": ["B-hand.L", "Hand_L", "mixamorig_LeftHand"],
	"clavicle.r": ["B-shoulder.R", "Clavicle_R", "mixamorig_RightShoulder"],
	"arm.r": ["B-upperArm.R", "UpperArm_R", "mixamorig_RightArm"],
	"forearm.r": ["B-forearm.R", "ForeArm_R", "mixamorig_RightForeArm"],
	"hand.r": ["B-hand.R", "Hand_R", "mixamorig_RightHand"],
	"thigh.l": ["B-thigh.L", "Thigh_L", "mixamorig_LeftUpLeg"],
	"shin.l": ["B-shin.L", "Shin_L", "mixamorig_LeftLeg"],
	"foot.l": ["B-foot.L", "Foot_L", "mixamorig_LeftFoot"],
	"thigh.r": ["B-thigh.R", "Thigh_R", "mixamorig_RightUpLeg"],
	"shin.r": ["B-shin.R", "Shin_R", "mixamorig_RightLeg"],
	"foot.r": ["B-foot.R", "Foot_R", "mixamorig_RightFoot"],
}
# Limb bones whose rest direction is matched, so A-pose and T-pose rigs agree.
const ALIGN := {"arm.l": "forearm.l", "forearm.l": "hand.l", "arm.r": "forearm.r", "forearm.r": "hand.r",
	"thigh.l": "shin.l", "shin.l": "foot.l", "thigh.r": "shin.r", "shin.r": "foot.r"}
const ARMS := ["clavicle.l", "arm.l", "forearm.l", "hand.l", "clavicle.r", "arm.r", "forearm.r", "hand.r"]
const DANCE := 0
const ROSTER := 1
const CIVILIAN := 2

static var sources := {}
static var baked := {}

static func find_bone(skeleton: Skeleton3D, label: String) -> int:
	var index := skeleton.find_bone(label)
	if index < 0:
		index = skeleton.find_bone(label.replace(".", "_"))
	return index

static func skeleton_of(model: Node) -> Skeleton3D:
	var found := model.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null

static func to_model(model: Node, skeleton: Node3D) -> Transform3D:
	var result := skeleton.transform
	var parent := skeleton.get_parent()
	while parent != model and parent != null:
		if parent is Node3D:
			result = parent.transform * result
		parent = parent.get_parent()
	return result

static func rig(model: Node) -> Dictionary:
	var skeleton := skeleton_of(model)
	var data := {"names": [], "parents": [], "rests": [], "base": to_model(model, skeleton)}
	for index in skeleton.get_bone_count():
		data.names.append(skeleton.get_bone_name(index))
		data.parents.append(skeleton.get_bone_parent(index))
		data.rests.append(skeleton.get_bone_rest(index))
	return data

# kind is DANCE (clip = file name) or ROSTER (clip = animation name).
static func source(kind: int, clip: String) -> Dictionary:
	var key := "%d:%s" % [kind, clip]
	if sources.has(key):
		return sources[key]
	var model: Node = (load(DANCE_ROOT + clip + ".glb") as PackedScene).instantiate() if kind == DANCE else DEV_BOT.bundled(0).scene.instantiate()
	var player := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var name := clip
	if kind == DANCE:
		for candidate in player.get_animation_list():
			if candidate != "RESET":
				name = candidate
				break
	var data := rig(model)
	data["animation"] = player.get_animation(name)
	data["kind"] = kind
	var tracks := {}
	var animation: Animation = data.animation
	for track in animation.get_track_count():
		var path := animation.track_get_path(track)
		if path.get_subname_count() == 0:
			continue
		var bone: int = data.names.find(String(path.get_subname(0)))
		if bone >= 0:
			tracks[[bone, animation.track_get_type(track)]] = track
	data["tracks"] = tracks
	model.free()
	sources[key] = data
	return data

static func globals(data: Dictionary, time: float) -> Array:
	var result := []
	result.resize(data.names.size())
	for index in data.names.size():
		solve(data, index, time, result)
	return result

static func solve(data: Dictionary, index: int, time: float, result: Array) -> Transform3D:
	if result[index] != null:
		return result[index]
	var local: Transform3D = data.rests[index]
	if time >= 0.0:
		var animation: Animation = data.animation
		var rotation := local.basis.get_rotation_quaternion()
		var scale := local.basis.get_scale()
		var origin := local.origin
		if data.tracks.has([index, Animation.TYPE_ROTATION_3D]):
			rotation = animation.rotation_track_interpolate(data.tracks[[index, Animation.TYPE_ROTATION_3D]], time)
		if data.tracks.has([index, Animation.TYPE_POSITION_3D]):
			origin = animation.position_track_interpolate(data.tracks[[index, Animation.TYPE_POSITION_3D]], time)
		local = Transform3D(Basis(rotation).scaled_local(scale), origin)
	var parent: int = data.parents[index]
	var above: Transform3D = solve(data, parent, time, result) if parent >= 0 else data.base
	result[index] = above * local
	return result[index]

static func turn(transform: Transform3D) -> Quaternion:
	return transform.basis.orthonormalized().get_rotation_quaternion()

static func index_in(data: Dictionary, canonical: String, kind: int) -> int:
	var label: String = BONES[canonical][kind]
	var found: int = data.names.find(label)
	return found if found >= 0 else data.names.find(label.replace(".", "_"))

# Bakes `clip` for the skeleton inside `model`. With `swing`, the arms hang relaxed (taken
# from the idle dance clip) and swing against the legs instead of holding a marker.
static func bake(model: Node, target_kind: int, cache_key: String, source_kind: int, clip: String, loop := true, swing := -1.0) -> Animation:
	var key := "%s|%d|%s|%s" % [cache_key, source_kind, clip, swing]
	if baked.has(key):
		return baked[key]
	var from := source(source_kind, clip)
	var relaxed := source(DANCE, "idle") if swing >= 0.0 else {}
	var skeleton := skeleton_of(model)
	var target := rig(model)
	var from_rest := globals(from, -1.0)
	var relaxed_rest := globals(relaxed, -1.0) if swing >= 0.0 else []
	var relaxed_pose := globals(relaxed, 0.0) if swing >= 0.0 else []
	var target_rest := globals(target, -1.0)
	var pairs := {}
	for canonical in BONES:
		var to := index_in(target, canonical, target_kind)
		var origin := index_in(from, canonical, source_kind)
		if to < 0 or origin < 0:
			continue
		var borrowed: bool = swing >= 0.0 and canonical in ARMS
		var data: Dictionary = relaxed if borrowed else from
		var rest: Array = relaxed_rest if borrowed else from_rest
		var data_index := index_in(data, canonical, DANCE) if borrowed else origin
		var align := Quaternion.IDENTITY
		var limb: String = canonical if ALIGN.has(canonical) else ("forearm" + canonical.substr(4) if canonical.begins_with("hand") else "")
		if ALIGN.has(limb):
			var kind := DANCE if borrowed else source_kind
			var a: Vector3 = rest[index_in(data, ALIGN[limb], kind)].origin - rest[index_in(data, limb, kind)].origin
			var b: Vector3 = target_rest[index_in(target, ALIGN[limb], target_kind)].origin - target_rest[index_in(target, limb, target_kind)].origin
			align = Quaternion(b.normalized(), a.normalized())
		pairs[to] = {"canonical": canonical, "index": data_index, "align": align, "borrowed": borrowed}
	var hips := index_in(target, "hips", target_kind)
	var source_hips := index_in(from, "hips", source_kind)
	var ratio: float = target_rest[hips].origin.y / maxf(from_rest[source_hips].origin.y, 0.01)
	var animation := Animation.new()
	var length: float = from.animation.length
	animation.length = length
	animation.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var path := String(model.get_path_to(skeleton))
	var tracks := {}
	for bone in pairs:
		tracks[bone] = animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(tracks[bone], NodePath(path + ":" + target.names[bone]))
	var slide := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(slide, NodePath(path + ":" + target.names[hips]))
	var frames := maxi(2, ceili(length * RATE) + 1)
	for frame in frames:
		var time := length * frame / float(frames - 1)
		var pose := globals(from, time)
		var solved := []
		solved.resize(target.names.size())
		for bone in target.names.size():
			pose_bone(target, bone, pairs, from, pose, from_rest, relaxed_pose, relaxed_rest, target_rest, swing, source_kind, solved)
		for bone in pairs:
			var parent: int = target.parents[bone]
			var above: Quaternion = solved[parent] if parent >= 0 else turn(target.base)
			animation.rotation_track_insert_key(tracks[bone], time, (above.inverse() * solved[bone]).normalized())
		var moved: Vector3 = target_rest[hips].origin + (pose[source_hips].origin - from_rest[source_hips].origin) * ratio
		# Keep travel with the game's own movement; only the bounce and sway stay in the clip.
		moved.x = clampf(moved.x, -0.35, 0.35)
		moved.z = clampf(moved.z, -0.35, 0.35)
		var hip_parent: int = target.parents[hips]
		var parent_global: Transform3D = target_rest[hip_parent] if hip_parent >= 0 else target.base
		animation.position_track_insert_key(slide, time, parent_global.affine_inverse() * moved)
	baked[key] = animation
	return animation

static func pose_bone(target: Dictionary, bone: int, pairs: Dictionary, from: Dictionary, pose: Array, from_rest: Array, relaxed_pose: Array, relaxed_rest: Array, target_rest: Array, swing: float, source_kind: int, solved: Array) -> Quaternion:
	if solved[bone] != null:
		return solved[bone]
	var result: Quaternion
	if pairs.has(bone):
		var pair: Dictionary = pairs[bone]
		var now: Array = relaxed_pose if pair.borrowed else pose
		var rest: Array = relaxed_rest if pair.borrowed else from_rest
		var delta: Quaternion = turn(now[pair.index]) * turn(rest[pair.index]).inverse()
		result = delta * pair.align * turn(target_rest[bone])
		var canonical: String = pair.canonical
		if pair.borrowed and swing > 0.0 and not canonical.begins_with("clavicle"):
			var other := ".r" if canonical.ends_with(".l") else ".l"
			var thigh: Vector3 = pose[index_in(from, "shin" + other, source_kind)].origin - pose[index_in(from, "thigh" + other, source_kind)].origin
			var angle := atan2(thigh.z, -thigh.y) * swing
			if canonical.begins_with("forearm") or canonical.begins_with("hand"):
				angle = angle * 1.15 + swing * 0.35
			result = Quaternion(Vector3.RIGHT, -angle) * result
	else:
		var parent: int = target.parents[bone]
		var above: Quaternion = pose_bone(target, parent, pairs, from, pose, from_rest, relaxed_pose, relaxed_rest, target_rest, swing, source_kind, solved) if parent >= 0 else turn(target.base)
		result = above * turn(target.rests[bone])
	if pairs.has(bone) and target.parents[bone] >= 0:
		pose_bone(target, target.parents[bone], pairs, from, pose, from_rest, relaxed_pose, relaxed_rest, target_rest, swing, source_kind, solved)
	solved[bone] = result
	return result

# Adds the dance emotes to a roster character's own animation player, under "emote/".
static func add_emotes(model: Node, player: AnimationPlayer, cache_key: String, clips: Array) -> void:
	if not player.has_animation_library("emote"):
		player.add_animation_library("emote", AnimationLibrary.new())
	var library := player.get_animation_library("emote")
	var base := player.get_node(player.root_node)
	for clip in clips:
		if not library.has_animation(clip):
			library.add_animation(clip, bake(base, ROSTER, cache_key, DANCE, clip))
