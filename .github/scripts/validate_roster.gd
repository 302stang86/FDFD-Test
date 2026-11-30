extends SceneTree

const MODEL := preload("res://dev_bot.gd")
const ROSTER := preload("res://character_roster.gd")

func _initialize() -> void:
	for slot in ROSTER.PROFILES.size():
		var path := MODEL.BUNDLED_FILE if slot == MODEL.SLOT else "res://assets/models/roster/%d.glb.gz" % slot
		var compressed := FileAccess.get_file_as_bytes(path)
		var bytes := compressed.decompress_dynamic(MODEL.MAX_BYTES, FileAccess.COMPRESSION_GZIP)
		var candidate := MODEL.new()
		var error := candidate.import_glb(bytes, false)
		if not error.is_empty() or candidate.slot != slot:
			push_error("Roster slot %d failed validation: %s" % [slot, error if not error.is_empty() else "model targets a different slot"])
			quit(1)
			return
	quit()
