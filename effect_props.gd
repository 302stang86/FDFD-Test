extends Node3D

const LABELS := {"ground_flare": ["Ground flare", "FL"], "burning_barrel": ["Burning 55-gallon barrel", "FB"]}
const FLAME := preload("res://prop_flame.gdshader")
const SMOKE := preload("res://prop_smoke.gdshader")
const STEEL := preload("res://barrel_steel.gdshader")

var lamp: OmniLight3D
var smoke: Array[MeshInstance3D] = []
var phase := 0.0
var barrel := false

func build(id: String, preview_only: bool) -> void:
	barrel = id == "burning_barrel"
	set_meta("keep_radius", 0.48 if barrel else 0.0)
	if barrel:
		add_to_group("keep_out")
		build_barrel()
	else:
		var casing := cylinder(0.019, 0.019, 0.31, Color("#8e2423"))
		casing.rotation.z = PI * 0.5
		casing.position.y = 0.025
		var collar := cylinder(0.021, 0.021, 0.045, Color("#c8be9e"))
		collar.rotation.z = PI * 0.5
		collar.position = Vector3(0.124, 0.025, 0)
	var origin := Vector3(0, 0.79, 0) if barrel else Vector3(0.16, 0.06, 0)
	var flame := billboard(FLAME)
	flame.position = origin + Vector3.UP * (0.28 if barrel else 0.10)
	flame.scale = Vector3(0.61, 0.78, 1) if barrel else Vector3(0.24, 0.29, 1)
	flame.material_override.set_shader_parameter("flare", not barrel)
	if preview_only:
		return
	add_to_group("effect_light")
	lamp = OmniLight3D.new()
	lamp.light_color = Color("#ffb264") if barrel else Color("#ff3325")
	lamp.omni_range = 6.0 if barrel else 4.5
	lamp.omni_attenuation = 1.45
	lamp.position = origin + Vector3.UP * (0.45 if barrel else 0.13)
	add_child(lamp)
	for index in 5:
		var puff := billboard(SMOKE)
		puff.material_override.set_shader_parameter("seed", float(index) * 7.3)
		smoke.append(puff)
	update_effect(origin)

func _process(delta: float) -> void:
	if lamp == null:
		return
	phase = fmod(phase + delta, 180.0)
	update_effect(Vector3(0, 0.93, 0) if barrel else Vector3(0.16, 0.08, 0))

func update_effect(origin: Vector3) -> void:
	var flutter := sin(phase * 13.0) * 0.13 + sin(phase * 21.0) * 0.05
	lamp.light_energy = (2.0 if barrel else 1.65) * (1.0 + flutter)
	for index in smoke.size():
		var age := fposmod(phase * (0.32 if barrel else 0.49) + float(index) / smoke.size(), 1.0)
		var puff := smoke[index]
		puff.position = origin + Vector3(age * (0.58 if barrel else 1.25), age * (2.2 if barrel else 0.78), sin(age * 3.0 + index) * age * 0.24)
		puff.scale = Vector3(0.34, 0.35, 1).lerp(Vector3(1.55, 1.45, 1), age)
		puff.material_override.set_shader_parameter("opacity", sin(age * PI) * (0.25 if barrel else 0.33))

func billboard(shader: Shader) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = Vector2.ONE
	instance.mesh = plane
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = shader
	instance.material_override = material
	add_child(instance)
	return instance

func cylinder(top: float, bottom: float, height: float, tint: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.8
	material.metallic = 0.55
	instance.material_override = material
	add_child(instance)
	return instance

func build_barrel() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.297
	shape.height = 0.88
	collision.shape = shape
	collision.position.y = 0.44
	body.add_child(collision)
	var shell := cylinder(0.286, 0.286, 0.88, Color.WHITE)
	shell.position.y = 0.44
	(shell.mesh as CylinderMesh).cap_top = false
	var finish := ShaderMaterial.new()
	finish.shader = STEEL
	shell.material_override = finish
	for height in [0.045, 0.29, 0.61, 0.87]:
		var rib := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.274
		ring.outer_radius = 0.303
		ring.rings = 24
		ring.ring_segments = 8
		rib.mesh = ring
		rib.position.y = height
		rib.material_override = finish
		add_child(rib)
	var coals := cylinder(0.262, 0.26, 0.025, Color("#3b2216"))
	coals.position.y = 0.75
	var coal_material := coals.material_override as StandardMaterial3D
	coal_material.emission_enabled = true
	coal_material.emission = Color("#772908")
	for index in 5:
		var charred := MeshInstance3D.new()
		var wood := BoxMesh.new()
		wood.size = Vector3(0.20 + 0.032 * index, 0.055, 0.057)
		charred.mesh = wood
		charred.material_override = coal_material
		charred.position = Vector3(sin(index * 4.0) * 0.065, 0.77 + 0.012 * index, cos(index * 4.0) * 0.062)
		charred.rotation.y = index * 1.9
		add_child(charred)
