extends StaticBody3D
# Reusable breakable object. Glass uses a dedicated bullet-only collision layer.
const GLASS_LAYER := 1 << 20
var durability := 1
var remaining := 1
var material_kind := "glass"
var original_layer := 1
var damaged_start := false
var visual: MeshInstance3D
var surface: StandardMaterial3D
var original_color: Color

static func create(parent: Node3D, point: Vector3, size: Vector3, tint: Color, hits: int, kind: String, glass := false, damaged := false) -> StaticBody3D:
	var body = load("res://destructible_prop.gd").new()
	body.position = point
	body.material_kind = kind
	body.durability = hits
	body.damaged_start = damaged
	body.remaining = 1 if damaged else hits
	body.original_layer = GLASS_LAYER if glass else 1
	body.collision_layer = body.original_layer
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	var mesh := BoxMesh.new()
	mesh.size = size
	body.visual = MeshInstance3D.new()
	body.visual.mesh = mesh
	body.surface = StandardMaterial3D.new()
	body.original_color = tint
	body.surface.albedo_color = tint
	body.surface.roughness = 0.18 if glass else 0.85
	if glass:
		body.surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		body.surface.cull_mode = BaseMaterial3D.CULL_DISABLED
		body.visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.visual.material_override = body.surface
	body.add_child(body.visual)
	body.add_to_group("destructible_props")
	parent.add_child(body)
	return body

func strike() -> bool:
	if remaining <= 0:
		return true
	remaining -= 1
	if remaining > 0:
		surface.albedo_color = original_color.darkened(0.12 * (durability - remaining))
		return false
	collision_layer = 0
	visual.hide()
	return true

func reset_damage() -> void:
	remaining = 1 if damaged_start else durability
	collision_layer = original_layer
	visual.show()
	surface.albedo_color = original_color
