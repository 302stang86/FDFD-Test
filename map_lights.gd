extends StaticBody3D

const LABELS := {
	"street_light": ["Streetlight", "SL"],
	"traffic_light": ["Intersection signal", "TL"],
	"table_lamp": ["Table lamp", "LP"],
	"floor_lamp": ["Floor lamp", "FL"],
	"park_light": ["Park light post", "PL"],
	"flicker_light": ["Flickering wall light", "WL"],
	"motion_light": ["Motion floodlight", "ML"],
}

const DESTRUCT := preload("res://destructible_prop.gd")
var breakable: StaticBody3D
var fixture: String
var lamp: Light3D
var bulbs: Array[StandardMaterial3D] = []
var daytime := 0
var mode := 0
var elapsed := 0.0
var nearby: Array[Node3D] = []
var output := 2.2

func build(id: String, preview_only: bool) -> void:
	fixture = id
	var height: float = {"street_light": 5.5, "traffic_light": 3.8, "table_lamp": 0.48,
		"floor_lamp": 1.6, "park_light": 2.8, "flicker_light": 2.3, "motion_light": 3.0}[id]
	var steel := Color("#424946")
	var origin := Vector3.UP * height
	match id:
		"traffic_light":
			box(Vector3(0, height / 2, 0), Vector3(0.13, height, 0.13), steel, true)
			box(origin + Vector3(0.7, 0.5, 0), Vector3(1.55, 0.09, 0.09), steel)
			box(origin + Vector3(1.35, 0, 0), Vector3(0.29, 0.82, 0.22), Color("#5c4e29"))
			for i in 3:
				var color: Color = [Color("#ff452e"), Color("#ffbd1d"), Color("#56ff81")][i]
				bulbs.append(box(origin + Vector3(1.35, 0.24 - i * 0.24, 0.12), Vector3(0.17, 0.16, 0.035), color))
			update_signal()
		"table_lamp", "floor_lamp":
			box(Vector3(0, 0.04, 0), Vector3(0.31, 0.08, 0.31), steel, true)
			box(Vector3(0, height / 2, 0), Vector3(0.055, height, 0.055), steel, true)
			bulbs.append(box(origin, Vector3(0.39, 0.24, 0.39), Color("#d4b281")))
			output = 1.65
		"street_light", "park_light":
			box(Vector3(0, height / 2, 0), Vector3(0.16, height, 0.16), steel, true)
			if id == "street_light":
				box(origin + Vector3(0, 0, -0.55), Vector3(0.12, 0.1, 1.2), steel)
				origin.z -= 1.05
			box(origin, Vector3(0.46, 0.16, 0.44), steel)
			bulbs.append(box(origin - Vector3.UP * 0.1, Vector3(0.37, 0.07, 0.34), Color("#ffe6ab")))
		_:
			box(origin, Vector3(0.45, 0.25, 0.19), steel)
			bulbs.append(box(origin - Vector3(0, 0, 0.12), Vector3(0.36, 0.15, 0.08), Color("#dcc6a4")))
	if not preview_only:
		var break_point := origin + (Vector3(1.35,0,0.14) if id == "traffic_light" else Vector3.ZERO)
		var dimensions := Vector3(0.32,0.82,0.24) if id == "traffic_light" else Vector3(0.44,0.25,0.44)
		breakable = DESTRUCT.create(self, break_point, dimensions, Color(0.0,0.0,0.0,0.0), 3 if id == "traffic_light" else 1, "light", true)
		breakable.visual.hide()
	if preview_only:
		set_process(false)
		return
	add_to_group("map_fixtures")
	if id == "traffic_light":
		return
	if id in ["street_light", "motion_light"]:
		var beam := SpotLight3D.new()
		beam.spot_range = 14.0
		beam.spot_angle = 52.0
		beam.rotation.x = -PI / 2 if id == "street_light" else -0.5
		lamp = beam
	else:
		var glow := OmniLight3D.new()
		glow.omni_range = 8.0 if id == "park_light" else 5.5
		lamp = glow
	lamp.position = origin - Vector3.UP * 0.12
	lamp.light_color = Color("#ffe1ad")
	add_child(lamp)
	if id == "motion_light":
		var sensor := Area3D.new()
		sensor.collision_layer = 0
		var shape := SphereShape3D.new()
		shape.radius = 7
		var collider := CollisionShape3D.new()
		collider.shape = shape
		sensor.add_child(collider)
		add_child(sensor)
		sensor.body_entered.connect(func(body: Node3D):
			if body is CharacterBody3D: nearby.append(body))
		sensor.body_exited.connect(func(body: Node3D): nearby.erase(body))
	set_daylight(daytime)

func set_daylight(value: int) -> void:
	daytime = value
	if lamp != null:
		update_lamp()

func _process(delta: float) -> void:
	elapsed = fmod(elapsed + delta, 80.0)
	if fixture == "traffic_light":
		update_signal()
	elif lamp != null:
		update_lamp()

func update_lamp() -> void:
	var broken: bool = is_instance_valid(breakable) and breakable.remaining <= 0
	if is_instance_valid(breakable):
		breakable.visual.hide()
	var enabled := mode == 1 or (mode == 0 and daytime != 0)
	if fixture == "motion_light":
		enabled = enabled and not nearby.is_empty()
	enabled = enabled and not broken
	lamp.visible = enabled
	lamp.light_energy = output * (0.78 + 0.22 * sin(elapsed * 17.0) if fixture == "flicker_light" else 1.0)
	for material in bulbs:
		material.emission_enabled = enabled
		material.emission = material.albedo_color

func update_signal() -> void:
	var broken: bool = is_instance_valid(breakable) and breakable.remaining <= 0
	if is_instance_valid(breakable):
		breakable.visual.hide()
	var phase := fmod(elapsed, 20.0)
	var active := 0 if phase < 9.0 else (2 if phase < 17.0 else 1)
	for i in bulbs.size():
		bulbs[i].emission_enabled = not broken and i == active
		bulbs[i].emission = bulbs[i].albedo_color

func box(at: Vector3, dimensions: Vector3, color: Color, solid := false) -> StandardMaterial3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var display := MeshInstance3D.new()
	display.mesh = mesh
	display.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	display.material_override = material
	add_child(display)
	if solid:
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = dimensions
		collider.shape = shape
		collider.position = at
		add_child(collider)
	return material
