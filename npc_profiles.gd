extends RefCounted
# Local civilian roster, intentionally separate from combat bot GLB replacements.
const FILE := "user://fdfd-npc-profiles-v1.json"
const ALLOWED := [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,19]
const PERSONALITIES := ["calm","cautious","curious","nervous"]
const MAX_PROFILES := 30

static func defaults() -> Array:
	return [
		{"id":"casual","name":"Casual civilian","variants":[0,6,8,9],"colors":["#dad6d1","#b6cedd","#d5b9ab"],"bottoms":["#b9c9dc","#d2c7b9"],"personality":"calm","walk":1.45,"run":4.3,"fear":1.0,"climb":0.08},
		{"id":"work","name":"Construction worker","variants":[2,3,10],"colors":["#e0c89a","#d2e1a0","#c9d8e1"],"bottoms":["#c3b7a6","#d2d6db"],"personality":"cautious","walk":1.4,"run":4.1,"fear":1.15,"climb":0.15},
		{"id":"business","name":"Business professional","variants":[4,7,8],"colors":["#e0e5ec","#cbd9ed","#e2d9d0"],"bottoms":["#c6c6d0","#d7cac2"],"personality":"calm","walk":1.3,"run":3.8,"fear":1.0,"climb":0.03},
		{"id":"urban","name":"Urban civilian","variants":[1,12,19],"colors":["#c5c4dc","#b7d6cd","#ddc4c8"],"bottoms":["#c5cad7","#b9c8d1"],"personality":"curious","walk":1.55,"run":4.3,"fear":0.85,"climb":0.12},
		{"id":"maintenance","name":"Maintenance worker","variants":[2,3,10],"colors":["#b4c9dd","#d1c2ac","#b6c9ba"],"bottoms":["#c3c4c8","#c0b7aa"],"personality":"cautious","walk":1.4,"run":4.0,"fear":1.1,"climb":0.18},
		{"id":"athletic","name":"Athletic civilian","variants":[5,11,13,14],"colors":["#e6c8c8","#bbd6dd","#e6d6aa"],"bottoms":["#bfc5d2","#d8c8c4"],"personality":"nervous","walk":1.7,"run":4.8,"fear":1.3,"climb":0.10}
	]

static func valid_colors(values: Variant) -> bool:
	if not values is Array or values.is_empty() or values.size() > 8:
		return false
	for value in values:
		if not value is String or value.length() != 7 or not value.begins_with("#") or not Color.html_is_valid(value):
			return false
	return true

static func valid(profiles: Variant) -> bool:
	if not profiles is Array or profiles.is_empty() or profiles.size() > MAX_PROFILES:
		return false
	var ids := {}
	for p in profiles:
		if not p is Dictionary or not p.get("id") is String or not p.get("name") is String or p.id.is_empty() or p.id.length() > 48 or p.name.is_empty() or p.name.length() > 40 or ids.has(p.id):
			return false
		ids[p.id] = true
		if not p.get("variants") is Array or p.variants.is_empty() or p.variants.size() > ALLOWED.size():
			return false
		for v in p.variants:
			if not (v is int or v is float) or float(v) != floorf(float(v)) or not ALLOWED.has(int(v)):
				return false
		if not valid_colors(p.get("colors")) or not valid_colors(p.get("bottoms")) or not PERSONALITIES.has(p.get("personality")):
			return false
		for bounds in [["walk",0.8,2.0],["run",2.5,5.0],["fear",0.5,1.5],["climb",0.0,0.35]]:
			var number = p.get(bounds[0])
			if not (number is int or number is float) or not is_finite(float(number)) or number < bounds[1] or number > bounds[2]:
				return false
	return true

static func load_profiles() -> Array:
	if FileAccess.file_exists(FILE):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if valid(parsed):
			return parsed
	return defaults()

static func save_profiles(profiles: Variant) -> String:
	if not valid(profiles):
		return "Invalid NPC profiles or disallowed clothing."
	var file := FileAccess.open(FILE+".tmp",FileAccess.WRITE)
	if file == null:
		return "NPC profiles could not be saved."
	file.store_string(JSON.stringify(profiles))
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(FILE+".tmp",FILE) != OK:
		return "NPC profiles could not be saved."
	if OS.has_feature("web"):
		JavaScriptBridge.force_fs_sync()
	return ""

static func outfit_color(vertex: Vector3, top: Color, bottom: Color) -> Color:
	# Imported civilian clothing is baked into its mesh. Apply region tints,
	# preserving source texture detail and protecting head, hands and footwear.
	if vertex.y >= 0.79 and vertex.y <= 1.23 and absf(vertex.x) < 0.17:
		return Color.WHITE.lerp(top,0.65)
	if vertex.y >= 0.25 and vertex.y < 0.79:
		return Color.WHITE.lerp(bottom,0.65)
	return Color.WHITE
