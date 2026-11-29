extends Node3D

var beam: MeshInstance3D
var halo: MeshInstance3D

func setup(color: Color) -> void:
	beam = cylinder(0.006, color.lerp(Color.WHITE, 0.44))
	halo = cylinder(0.018, Color(color, 0.20))

func aim(from: Vector3, to: Vector3) -> void:
	var offset := to - from
	var length := offset.length()
	visible = length > 0.04
	if not visible:
		return
	var axis := offset / length
	var side := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.96 else Vector3.UP).normalized()
	global_transform = Transform3D(Basis(side, axis * length, side.cross(axis)), (from + to) * 0.5)

func cylinder(radius: float, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var line := CylinderMesh.new()
	line.top_radius = radius
	line.bottom_radius = radius
	line.height = 1.0
	line.radial_segments = 6
	line.rings = 1
	instance.mesh = line
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = color
	if color.a < 1.0:
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	instance.material_override = paint
	add_child(instance)
	return instance
