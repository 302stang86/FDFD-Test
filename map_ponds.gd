extends RefCounted

const IMAGE_FILL := preload("res://map_image_fill.gd")
const WALK_BARRIER := 1 << 18
const HEIGHT := 30.0
const PLANTS := {"shore_grass": "Tall shoreline grass", "shore_reeds": "Shoreline reeds", "shore_flowers": "Shoreline wildflowers"}

static func outline(entity: Dictionary) -> PackedVector2Array:
	var points := PackedVector2Array()
	for p in entity.get("p", []):
		points.append(Vector2(p[0], p[1]))
	return points

static func build(points: PackedVector2Array, image: Texture2D = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = WALK_BARRIER
	body.collision_mask = 0
	var triangulated := Geometry2D.triangulate_polygon(points)
	if triangulated.is_empty():
		return body
	var rect := IMAGE_FILL.bounds(points)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(0, triangulated.size(), 3):
		var vertices := PackedVector3Array()
		for j in [0, 1, 2]:
			var point := points[triangulated[index + j]]
			var pos := Vector3(point.x, 0.035, point.y)
			surface.set_uv(IMAGE_FILL.uv(point, rect))
			surface.add_vertex(pos)
			vertices.append(pos - Vector3.UP)
			vertices.append(pos + Vector3.UP * HEIGHT)
		var shape := ConvexPolygonShape3D.new()
		shape.points = vertices
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
	surface.generate_normals()
	var water := MeshInstance3D.new()
	water.mesh = surface.commit()
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://pond_surface.gdshader")
	if image != null:
		material.set_shader_parameter("image_fill", image)
		material.set_shader_parameter("use_image_fill", true)
	water.material_override = material
	body.add_child(water)
	return body

static func planted(id: String, transform: Transform3D, entities: Array) -> Node3D:
	var patch := Node3D.new()
	var ponds: Array[PackedVector2Array] = []
	for entity in entities:
		if entity.get("k") == "pond":
			ponds.append(outline(entity))
	for index in 36:
		var at := Vector3(fposmod(index * 1.731, 3.72) - 1.86, 0, fposmod(index * 2.137, 3.72) - 1.86)
		var world := transform * at
		var tilt := Vector2(transform.basis.y.x, transform.basis.y.z).length()
		if submerged(Vector2(world.x, world.z), ponds, 0.14 * transform.basis.x.length() + 1.35 * tilt):
			continue
		var height := 0.48 + 0.09 * (index % 5)
		if id == "shore_reeds":
			height += 0.32
		var green := Color("#546328").lightened(float(index % 4) * 0.085)
		var blade := tuft(patch, Vector3(0.055, height, 0.045), at + Vector3.UP * height / 2, green)
		blade.rotation.z = float(index % 5 - 2) * 0.05
		if id == "shore_flowers":
			var bloom: Color = [Color("#f6ce62"), Color("#efe1d9"), Color("#bf88ce")][index % 3]
			tuft(patch, Vector3(0.17, 0.06, 0.15), at + Vector3.UP * height, bloom)
		elif id == "shore_reeds":
			tuft(patch, Vector3(0.085, 0.12, 0.08), at + Vector3.UP * height, Color("#6b472d"))
	return patch

static func submerged(point: Vector2, ponds: Array[PackedVector2Array], padding: float) -> bool:
	for polygon in ponds:
		if Geometry2D.is_point_in_polygon(point, polygon):
			return true
		for index in polygon.size():
			var edge := Geometry2D.get_closest_point_to_segment(point, polygon[index], polygon[(index + 1) % polygon.size()])
			if point.distance_to(edge) < padding:
				return true
	return false

static func tuft(parent: Node3D, dimensions: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = dimensions
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material_override = material
	parent.add_child(mesh)
	return mesh
