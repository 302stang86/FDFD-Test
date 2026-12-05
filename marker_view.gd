extends Node3D

const HIP := Vector3(0.33, -0.305, -0.44)
const MODEL_IDS := [0, 1, 2, 0, 0, 0, 0, 0]
const KICK := [0.055, 0.11, 0.145, 0.041, 0.061, 0.12, 0.031, 0.04]
const MODEL_TINT := [Color.WHITE, Color.WHITE, Color.WHITE, Color("#53676e"),
	Color("#63724d"), Color("#806148"), Color("#496d63"), Color("#3d4247")]

var muzzle: Marker3D
var flash: MeshInstance3D
var flash_left := 0.0
var kind := 0
var recoil := 0.0
var aim_blend := 0.0
var walking_phase := 0.0
var moving_blend := 0.0
const WEAPON_MODELS := preload("res://weapon_models.gd")
const REAR_HAND := Vector3(0.012, -0.12, 0.05)
const SUPPORT_HAND := [Vector3(-0.012, -0.074, -0.30), Vector3(-0.01, -0.097, -0.32), Vector3(0.0, -0.088, -0.385),
	Vector3(-0.01, -0.074, -0.29), Vector3(-0.012, -0.074, -0.27), Vector3(-0.01, -0.108, -0.36), Vector3(-0.01, -0.097, -0.34), Vector3(-0.016, -0.1, -0.012)]
var aim_position := Vector3(0.0, -0.06, -0.42)
var sleeve: StandardMaterial3D
var glove: StandardMaterial3D
var seam: StandardMaterial3D

func build(marker: int, outfit_tint: Color) -> void:
	kind = marker
	sleeve = material(outfit_tint.darkened(0.13), 0.0, 0.85)
	glove = material(Color("#2c3034"), 0.0, 0.9)
	seam = material(Color("#52575b"), 0.0, 0.8)
	position = HIP
	muzzle = Marker3D.new()
	add_child(muzzle)
	var built: Dictionary = WEAPON_MODELS.build(self, kind, MODEL_TINT[kind])
	muzzle.position = built.muzzle
	flash = MeshInstance3D.new()
	var flare := SphereMesh.new()
	flare.radius = 0.045
	flare.height = 0.09
	flare.radial_segments = 6
	flare.rings = 3
	flash.mesh = flare
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("#fff2b0")
	flash.material_override = glow
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle.add_child(flash)
	flash.scale = Vector3(1.0, 1.0, 3.0)
	flash.position.z = -0.07
	flash.hide()
	aim_position = Vector3(0.0, -float(built.sight), -0.42)
	build_hands()

func reset_motion() -> void:
	flash_left = 0.0
	if is_instance_valid(flash):
		flash.hide()
	recoil = 0.0
	aim_blend = 0.0
	moving_blend = 0.0
	walking_phase = 0.0
	position = HIP
	rotation = Vector3.ZERO

func punch() -> void:
	recoil = minf(recoil * 0.35 + KICK[kind], KICK[kind] * 1.4)
	flash_left = 0.035
	flash.visible = kind != 6

func animate(delta: float, aiming: bool, reload_progress: float, moving: bool) -> void:
	flash_left = maxf(0.0, flash_left - delta)
	if flash_left == 0.0:
		flash.hide()
	aim_blend = move_toward(aim_blend, 1.0 if aiming else 0.0, delta * 6.5)
	moving_blend = move_toward(moving_blend, 1.0 if moving else 0.0, delta * 6.0)
	walking_phase = fposmod(walking_phase + delta * 9.0, TAU)
	var sway := Vector3(sin(walking_phase) * 0.009, cos(walking_phase * 2.0) * 0.008, 0)
	sway *= moving_blend * (1.0 - aim_blend * 0.8)
	var dip := sin(PI * clampf(reload_progress, 0.0, 1.0))
	position = HIP.lerp(aim_position, aim_blend) + sway + Vector3(0.09 * dip, -0.27 * dip, recoil)
	rotation = Vector3(0.95 * recoil - dip * 0.44, 0.18 * dip, -0.42 * dip)
	recoil *= exp(-delta * 11.0)
	if recoil < 0.0001:
		recoil = 0.0

func build_hands() -> void:
	var support: Vector3 = SUPPORT_HAND[kind]
	var rear := rounded(REAR_HAND, Vector3(0.113, 0.115, 0.122), glove)
	rear.rotation.x = -0.28
	tube(REAR_HAND + Vector3(0.02, -0.02, 0.04), Vector3(0.18, -0.28, 0.35), 0.066, sleeve)
	rounded(support, Vector3(0.117, 0.09, 0.139), glove)
	tube(support + Vector3(-0.02, -0.025, 0.05), Vector3(-0.20, -0.27, 0.14), 0.063, sleeve)
	for index in range(3):
		box(support + Vector3(0.0, 0.03, -0.043 + index * 0.035), Vector3(0.079, 0.014, 0.012), seam)

func material(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.metallic = metallic
	result.roughness = roughness
	return result

func part(geometry: Mesh, point: Vector3, surface: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = geometry
	item.material_override = surface
	item.position = point
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	return item

func box(point: Vector3, size: Vector3, surface: Material) -> MeshInstance3D:
	var geometry := BoxMesh.new()
	geometry.size = size
	return part(geometry, point, surface)

func rounded(point: Vector3, size: Vector3, surface: Material) -> MeshInstance3D:
	var geometry := SphereMesh.new()
	geometry.radial_segments = 16
	geometry.rings = 8
	var item := part(geometry, point, surface)
	item.scale = size
	return item

func tube(start: Vector3, finish: Vector3, radius: float, surface: Material) -> MeshInstance3D:
	var geometry := CylinderMesh.new()
	geometry.top_radius = radius
	geometry.bottom_radius = radius
	geometry.height = start.distance_to(finish)
	geometry.radial_segments = 16
	geometry.rings = 1
	var item := part(geometry, (start + finish) * 0.5, surface)
	item.quaternion = Quaternion(Vector3.UP, start.direction_to(finish))
	return item
