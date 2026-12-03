extends Node3D

enum Kind { ARMOR, AMMO, LASER, ENERGY, CAPE, FIRST_AID }
const WEAPON_BASE := 6
const WEAPON_MODELS := preload("res://weapon_models.gd")
const NAMES := ["Armor", "Rapid-fire rounds", "Laser pen", "Energy drink", "Cloak cape", "First aid",
	"Semi-auto rifle", "Sniper-style marker", "Paint grenade launcher", "Compact auto", "Burst carbine", "Pump scatter marker", "Quiet scout marker"]
const COLORS := [Color("#73a9f9"), Color("#ffbb63"), Color("#6cffa2"), Color("#eeb85c"), Color("#bd82ff"), Color("#f65e65"),
	Color("#ffd27a"), Color("#ffd27a"), Color("#ffd27a"), Color("#ffd27a"), Color("#ffd27a"), Color("#ffd27a"), Color("#ffd27a")]
const LASER_COLORS := [Color("#34ff84"), Color("#369fff"), Color("#ff353f")]
const REST_HEIGHT := 0.28
const LIFETIME := 90.0
const COLLECT_RADIUS := 0.90
const WEAPON_PROMPT_RANGE := 2.5
const BOT_PICKUP_RANGE := 1.3

var id: int
var kind: int
var spawn_origin: Vector3
var age := 0.0
var lifetime := LIFETIME
var velocity := Vector3.ZERO
var landed := false
var model := Node3D.new()
var landing_marker: MeshInstance3D
var marker_material: StandardMaterial3D

func setup(serial: int, item: int, origin: Vector3) -> void:
	id = serial
	kind = item
	spawn_origin = origin
	position = origin
	add_child(model)
	var accent: Color = LASER_COLORS[id % LASER_COLORS.size()] if kind == Kind.LASER else COLORS[kind]
	var casing := material(Color("#263142"))
	var color := material(accent, 0.22)
	var trim := material(accent.lightened(0.30), 0.64)
	if kind >= WEAPON_BASE:
		var holder := Node3D.new()
		holder.scale = Vector3.ONE * 0.62
		holder.rotation.y = PI * 0.5
		holder.position.y = 0.05
		model.add_child(holder)
		WEAPON_MODELS.build(holder, kind - WEAPON_BASE, Color("#53676e") if kind - WEAPON_BASE >= 3 else Color.WHITE)
	match kind if kind < WEAPON_BASE else -1:
		Kind.ARMOR:
			block(Vector3(0.33, 0.32, 0.17), Vector3.ZERO, casing)
			block(Vector3(0.25, 0.24, 0.05), Vector3(0, -0.018, 0.102), color)
			for side in [-1, 1]:
				block(Vector3(0.085, 0.12, 0.16), Vector3(side * 0.11, 0.18, 0), trim)
		Kind.AMMO:
			block(Vector3(0.40, 0.14, 0.31), Vector3(0, -0.11, 0), casing)
			for x in [-0.115, 0, 0.115]:
				tube(0.039, 0.22, Vector3(x, 0.053, 0), color)
				tube(0.034, 0.047, Vector3(x, 0.17, 0), trim)
		Kind.LASER:
			var pen := tube(0.043, 0.38, Vector3.ZERO, casing)
			pen.rotation.z = PI * 0.32
			var emitter := tube(0.048, 0.055, Vector3(-0.157, 0.10, 0), trim)
			emitter.rotation.z = pen.rotation.z
			var grip := tube(0.05, 0.106, Vector3(0.06, -0.04, 0), color)
			grip.rotation.z = pen.rotation.z
		Kind.ENERGY:
			tube(0.10, 0.32, Vector3.ZERO, color)
			for y in [-0.155, 0.155]:
				tube(0.104, 0.024, Vector3(0, y, 0), casing)
			var stripe := block(Vector3(0.055, 0.22, 0.022), Vector3(0, 0, 0.101), trim)
			stripe.rotation.z = -0.30
		Kind.CAPE:
			var cloth := block(Vector3(0.34, 0.36, 0.075), Vector3(0, -0.01, 0), color)
			cloth.rotation.x = 0.25
			for x in [-0.13, 0, 0.13]:
				var fold := block(Vector3(0.045, 0.36, 0.062), Vector3(x, -0.012, 0.05), trim)
				fold.rotation.x = cloth.rotation.x
			block(Vector3(0.22, 0.045, 0.095), Vector3(0, 0.18, 0), casing)
		Kind.FIRST_AID:
			block(Vector3(0.39, 0.28, 0.24), Vector3.ZERO, color)
			block(Vector3(0.13, 0.055, 0.075), Vector3(0, 0.16, 0), casing)
			for side in [-1, 1]:
				block(Vector3(0.055, 0.17, 0.018), Vector3(0, 0, side * 0.128), trim)
				block(Vector3(0.17, 0.055, 0.018), Vector3(0, 0, side * 0.131), trim)
	var label := Label3D.new()
	label.text = NAMES[kind]
	label.font_size = 26
	label.pixel_size = 0.009
	label.modulate = accent.lightened(0.35)
	label.outline_size = 7
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 0.49 if kind < WEAPON_BASE else 0.42
	label.visibility_range_end = 17.0
	label.visibility_range_end_margin = 3.0
	model.add_child(label)
	build_landing_marker()

func advance(delta: float, space: PhysicsDirectSpaceState3D, actors: Array[RID]) -> void:
	age += delta
	if not landed:
		velocity.y = maxf(-16.0, velocity.y - delta * 10.0)
		var next := position + velocity * delta
		var query := PhysicsRayQueryParameters3D.create(position, next - Vector3.UP * REST_HEIGHT, 1, actors)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			position = next
		else:
			var normal: Vector3 = hit["normal"]
			var point: Vector3 = hit["position"]
			position = point + Vector3.UP * REST_HEIGHT
			landed = normal.y >= 0.70
			if not landed:
				position += normal * 0.15
				var slope := Vector3(normal.x, 0, normal.z).normalized()
				velocity = slope * 2.2 + Vector3.DOWN * 1.2
	update_landing_marker(space, actors)
	model.rotation.y = age * 0.9
	model.position.y = sin(age * 3.0) * (0.07 if landed else 0.028)

func build_landing_marker() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.69
	ring.outer_radius = 0.78
	ring.rings = 32
	ring.ring_segments = 6
	landing_marker = MeshInstance3D.new()
	landing_marker.mesh = ring
	landing_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker_material = StandardMaterial3D.new()
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	landing_marker.material_override = marker_material
	add_child(landing_marker)
	landing_marker.top_level = true
	landing_marker.hide()

func update_landing_marker(space: PhysicsDirectSpaceState3D, actors: Array[RID]) -> void:
	if landed:
		landing_marker.hide()
		return
	var ray := PhysicsRayQueryParameters3D.create(global_position, Vector3(global_position.x, -2.0, global_position.z), 1, actors)
	var hit := space.intersect_ray(ray)
	landing_marker.visible = not hit.is_empty()
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	var point: Vector3 = hit["position"]
	var side := normal.cross(Vector3.FORWARD if absf(normal.z) < 0.95 else Vector3.RIGHT).normalized()
	var pulse := 0.5 + sin(age * 9.0) * 0.5
	var radius := lerpf(0.91, 1.13, pulse)
	var axes := Basis(side * radius, normal * 0.22, side.cross(normal) * radius)
	landing_marker.global_transform = Transform3D(axes, point + normal * 0.035)
	marker_material.albedo_color = Color(1.0, 0.76, 0.26, lerpf(0.48, 0.91, pulse))

func material(tint: Color, glow := 0.0) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	paint.roughness = 0.47
	paint.metallic = 0.15
	paint.emission_enabled = glow > 0.0
	paint.emission = tint
	paint.emission_energy_multiplier = glow
	return paint

func block(size: Vector3, center: Vector3, paint: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh_part(mesh, center, paint)

func tube(radius: float, height: float, center: Vector3, paint: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	return mesh_part(mesh, center, paint)

func mesh_part(mesh: Mesh, center: Vector3, paint: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = paint
	part.position = center
	model.add_child(part)
	return part
