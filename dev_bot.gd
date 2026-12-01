extends RefCounted

const ROSTER := preload("res://character_roster.gd")
const SLOT := 5
const BUNDLED_FILE := "res://assets/models/characters/bunny_cosplay.glb.gz"
const FILE := "user://dev_bunny_cosplay.glb"
const MAX_BYTES := 40 * 1024 * 1024
const ACTIONS := {
	"Idle": "Idle",
	"Walk": "Walk",
	"Run": "Run",
	"Crouch": "Crouch idle",
	"CrouchWalk": "Crouch walk",
	"Climb": "Ladder climb",
	"Fire": "Fire",
	"CrouchFire": "Crouched fire",
	"Reload": "Reload",
	"CrouchReload": "Crouched reload",
	"Hit": "Tagged",
	"CrouchHit": "Tagged while crouched",
	"Eliminated": "Eliminated / respawning",
}
const LOOPS := ["Idle", "Walk", "Run", "Crouch", "CrouchWalk", "Climb"]

static var bundled_models: Dictionary = {}

var scene: PackedScene
var slot := SLOT
var personality := SLOT
var height := 1.5

static func bundled(skin: int = SLOT):
	if skin < 0 or skin >= ROSTER.PROFILES.size():
		return null
	if not bundled_models.has(skin):
		var candidate := new()
		var path := BUNDLED_FILE if skin == SLOT else "res://assets/models/roster/%d.glb.gz" % skin
		var compressed := FileAccess.get_file_as_bytes(path)
		var error := candidate.import_glb(compressed.decompress_dynamic(MAX_BYTES, FileAccess.COMPRESSION_GZIP), false)
		bundled_models[skin] = candidate if error.is_empty() and candidate.slot == skin else null
		if bundled_models[skin] == null:
			push_warning("Default model could not be loaded for %s: %s" % [ROSTER.profile(skin)[0], error])
	return bundled_models[skin]

static func editor_config() -> Dictionary:
	var profiles := []
	for profile in ROSTER.PROFILES:
		profiles.append({"outfit": profile[0], "name": profile[2], "description": profile[3]})
	return {"slot": SLOT, "profiles": profiles, "actions": ACTIONS, "loops": LOOPS}

func load_saved() -> String:
	var file := FileAccess.open(FILE, FileAccess.READ)
	if file == null:
		return "No saved DEV replacement. Default roster models are active."
	if file.get_length() > MAX_BYTES:
		return "The saved GLB exceeds 40 MB."
	return import_glb(file.get_buffer(file.get_length()), false)

func import_glb(bytes: PackedByteArray, persist: bool = true) -> String:
	if bytes.size() < 20 or bytes.size() > MAX_BYTES or bytes.decode_u32(0) != 0x46546c67:
		return "Choose an FDFD bot GLB under 40 MB."
	if bytes.decode_u32(4) != 2 or bytes.decode_u32(8) != bytes.size() or bytes.decode_u32(16) != 0x4e4f534a:
		return "The GLB header is invalid."
	var json_length := bytes.decode_u32(12)
	if json_length > bytes.size() - 20:
		return "The GLB is incomplete."
	var json = JSON.parse_string(bytes.slice(20, 20 + json_length).get_string_from_utf8())
	if not json is Dictionary:
		return "The GLB metadata could not be read."
	var profile := {}
	for node in json.get("nodes", []):
		if node is Dictionary and node.get("extras") is Dictionary:
			var extra = node.extras.get("fdfdBot")
			if extra is Dictionary:
				profile = extra
				break
	var target_slot := int(profile.get("slot", -1))
	if profile.get("version") != 1 or target_slot < 0 or target_slot >= ROSTER.PROFILES.size():
		return "Use Export Test Bot in the Character Editor and choose a roster slot."
	var profile_index := int(profile.get("personality", -1))
	var model_height := float(profile.get("height", 0.0))
	if profile_index < 0 or profile_index >= ROSTER.PROFILES.size() or model_height < 0.8 or model_height > 3.0:
		return "The bot personality or height is invalid."

	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_buffer(bytes, "", state) != OK:
		return "Godot could not import this GLB."
	var model := document.generate_scene(state, 30.0, false)
	if model == null:
		return "Godot could not create the bot model."
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty() or model.find_children("*", "Skeleton3D", true, false).is_empty():
		model.free()
		return "The GLB needs a skeleton and animation tracks."
	var animation_player := players[0] as AnimationPlayer
	for action in ACTIONS:
		var clip := StringName("FDFD_" + action)
		if not animation_player.has_animation(clip) or animation_player.get_animation(clip).get_track_count() == 0:
			model.free()
			return "The GLB is missing the %s animation." % ACTIONS[action]
		animation_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if action in LOOPS else Animation.LOOP_NONE
	if profile.get("hairVertexColors", false) == true:
		enable_hair_vertex_colors(model)
	enable_baked_maps(state, json.get("materials", []))
	var bundle := PackedScene.new()
	var pack_error := bundle.pack(model)
	model.free()
	if pack_error != OK:
		return "The imported bot could not be prepared for the match."
	if persist:
		var error := save_glb(bytes)
		if not error.is_empty():
			return error
	scene = bundle
	slot = target_slot
	personality = profile_index
	height = model_height
	return ""

static func enable_baked_maps(state: GLTFState, descriptors: Array) -> void:
	# Godot may retain the occlusion texture while ignoring its glTF UV set.
	var materials := state.get_materials()
	for index in mini(materials.size(), descriptors.size()):
		var descriptor = descriptors[index]
		if not descriptor is Dictionary:
			continue
		var occlusion = descriptor.get("occlusionTexture")
		var material := materials[index] as BaseMaterial3D
		if not occlusion is Dictionary or material == null or material.ao_texture == null:
			continue
		var texture_transform = occlusion.get("extensions", {}).get("KHR_texture_transform", {})
		if texture_transform.get("texCoord", occlusion.get("texCoord", 0)) == 1:
			material.ao_enabled = true
			material.ao_on_uv2 = true
			material.ao_light_affect = 0.35

static func enable_hair_vertex_colors(model: Node) -> void:
	# The runtime glTF importer retains COLOR_0 but does not enable it on these materials.
	for child in model.find_children("Hair*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var colors = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]
			var source := mesh.get_active_material(surface) as BaseMaterial3D
			if source == null or colors == null or colors.is_empty():
				continue
			var material := source.duplicate() as BaseMaterial3D
			material.vertex_color_use_as_albedo = true
			material.vertex_color_is_srgb = false
			mesh.set_surface_override_material(surface, material)

func save_glb(bytes: PackedByteArray) -> String:
	var temp := FILE + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return "The test replacement could not be saved on this device."
	file.store_buffer(bytes)
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(temp, FILE) != OK:
		DirAccess.remove_absolute(temp)
		return "The test replacement could not be saved on this device."
	if OS.has_feature("web"):
		JavaScriptBridge.force_fs_sync()
	return ""

func restore_original() -> String:
	if FileAccess.file_exists(FILE) and DirAccess.remove_absolute(FILE) != OK:
		return "The saved test replacement could not be removed."
	if OS.has_feature("web"):
		JavaScriptBridge.force_fs_sync()
	scene = null
	slot = SLOT
	personality = SLOT
	height = 1.5
	return ""
