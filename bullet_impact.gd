extends RefCounted
# Procedural bullet scar; compatible with WebGL / Compatibility renderer.
static var shared_mesh: ImmediateMesh
static var shared_material: StandardMaterial3D

static func make(radius: float) -> MeshInstance3D:
	if shared_mesh == null:
		shared_mesh = ImmediateMesh.new()
		shared_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 16:
			var angle := TAU * float(i) / 16.0
			var next := TAU * float(i + 1) / 16.0
			var a := Vector2.from_angle(angle)
			var b := Vector2.from_angle(next)
			var outer_a := a * (0.92 + 0.12 * sin(angle * 7.0))
			var outer_b := b * (0.92 + 0.12 * sin(next * 7.0))
			tri(Vector2.ZERO, a * 0.54, b * 0.54, Color("#111116"), Color("#27272a"), Color("#27272a"))
			tri(a * 0.54, outer_a, outer_b, Color("#343436"), Color("#8d8981"), Color("#77736e"))
			tri(a * 0.54, outer_b, b * 0.54, Color("#343436"), Color("#77736e"), Color("#343436"))
		shared_mesh.surface_end()
		shared_material = StandardMaterial3D.new()
		shared_material.vertex_color_use_as_albedo = true
		shared_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shared_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mark := MeshInstance3D.new()
	mark.mesh = shared_mesh
	mark.material_override = shared_material
	mark.scale = Vector3.ONE * radius
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mark

static func tri(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color, cc: Color) -> void:
	for item in [[a,ca],[b,cb],[c,cc]]:
		shared_mesh.surface_set_color(item[1])
		shared_mesh.surface_add_vertex(Vector3(item[0].x,item[0].y,0.0))
