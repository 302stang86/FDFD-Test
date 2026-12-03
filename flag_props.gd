extends Node3D

# Objective flags placed in the map editor. The red flag is Team B's (opponents), the blue flag is
# Team A's (the player's team) for Capture the Flag, and the green flag is a King of the Hill zone.
const LABELS := {
	"flag_red": ["Red flag (Team B, Capture the Flag)", "FR"],
	"flag_blue": ["Blue flag (Team A, Capture the Flag)", "FB"],
	"flag_green": ["Green flag (King of the Hill)", "FG"],
}
const COLORS := {"flag_red": Color("#e2413f"), "flag_blue": Color("#3d7fe6"), "flag_green": Color("#3fc460")}
const DEFAULT_RADIUS := 6.0

var flag_id := ""
var radius := DEFAULT_RADIUS

static func is_flag(id: String) -> bool:
	return LABELS.has(id)

func build(id: String, capture_radius: float) -> void:
	flag_id = id
	radius = clampf(capture_radius, 1.0, 24.0)
	var tint: Color = COLORS[id]
	set_meta("keep_radius", 0.3)
	set_meta("flag_id", id)
	set_meta("capture_radius", radius)
	add_to_group("objective_flag")
	var steel := material(Color("#9aa3a8"), 0.8, 0.35)
	var cloth := material(tint, 0.0, 0.8)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.emission_enabled = true
	cloth.emission = tint
	cloth.emission_energy_multiplier = 0.25
	part(CylinderMesh.new(), Vector3(0, 1.6, 0), steel, func(mesh: CylinderMesh):
		mesh.top_radius = 0.035
		mesh.bottom_radius = 0.045
		mesh.height = 3.2)
	part(SphereMesh.new(), Vector3(0, 3.24, 0), steel, func(mesh: SphereMesh):
		mesh.radius = 0.07
		mesh.height = 0.14)
	part(CylinderMesh.new(), Vector3(0, 0.06, 0), steel, func(mesh: CylinderMesh):
		mesh.top_radius = 0.28
		mesh.bottom_radius = 0.32
		mesh.height = 0.12)
	part(BoxMesh.new(), Vector3(0.52, 2.78, 0), cloth, func(mesh: BoxMesh):
		mesh.size = Vector3(1.0, 0.62, 0.03))
	var glow := material(Color(tint.r, tint.g, tint.b, 0.16), 0.0, 1.0)
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	part(CylinderMesh.new(), Vector3(0, 0.02, 0), glow, func(mesh: CylinderMesh):
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = 0.02
		mesh.radial_segments = 48)
	var wall := material(Color(tint.r, tint.g, tint.b, 0.10), 0.0, 1.0)
	wall.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wall.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	part(CylinderMesh.new(), Vector3(0, 1.0, 0), wall, func(mesh: CylinderMesh):
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = 2.0
		mesh.radial_segments = 48
		mesh.cap_top = false
		mesh.cap_bottom = false)
	var ring := material(Color(tint.r, tint.g, tint.b, 0.85), 0.0, 1.0)
	ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	part(TorusMesh.new(), Vector3(0, 0.05, 0), ring, func(mesh: TorusMesh):
		mesh.inner_radius = maxf(radius - 0.09, 0.1)
		mesh.outer_radius = radius + 0.09
		mesh.rings = 64
		mesh.ring_segments = 4)

func material(color: Color, metal: float, rough: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.metallic = metal
	paint.roughness = rough
	return paint

func part(mesh: Mesh, at: Vector3, paint: Material, setup: Callable) -> void:
	setup.call(mesh)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
