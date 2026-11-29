extends RefCounted

const TIMES := ["Day", "Sunset", "Night"]
const WEATHER := ["Clear", "Light fog", "Heavy fog"]
const SUN_ANGLES := [Vector3(-55, -25, 0), Vector3(-13, -55, 0), Vector3(-39, 56, 0)]
const SUN_COLORS := [Color("#fff4e2"), Color("#ffb16e"), Color("#9fbaff")]
const AMBIENT_COLORS := [Color("#cad9ea"), Color("#b9a4bd"), Color("#7b9dd5")]
const SKY_COLORS := [Color("#87a7bd"), Color("#c18169"), Color("#192842")]
const HORIZON_COLORS := [Color("#b6c9d5"), Color("#edaa83"), Color("#354866")]
const SUN_ENERGY := [1.0, 0.95, 0.20]
const AMBIENT_ENERGY := [0.65, 0.52, 0.31]
const SIGHT_LIMIT := [31.0, 23.0, 12.0]

static func setting(layout: Dictionary, key: String) -> int:
	var value = layout.get(key, 0)
	if (value is int or value is float) and is_finite(float(value)):
		return clampi(int(value), 0, 2)
	return 0

static func apply(world: Environment, sun: DirectionalLight3D, time: int, weather: int) -> void:
	if world.sky == null:
		world.sky = Sky.new()
		var material := ProceduralSkyMaterial.new()
		material.sun_angle_max = 5.0
		world.sky.sky_material = material
	world.background_mode = Environment.BG_SKY
	var sky := world.sky.sky_material as ProceduralSkyMaterial
	sky.sky_top_color = SKY_COLORS[time]
	sky.sky_horizon_color = HORIZON_COLORS[time]
	sky.ground_horizon_color = HORIZON_COLORS[time]
	sky.ground_bottom_color = SKY_COLORS[time].darkened(0.45)
	world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color = AMBIENT_COLORS[time]
	world.ambient_light_energy = AMBIENT_ENERGY[time]
	sun.rotation_degrees = SUN_ANGLES[time]
	sun.light_color = SUN_COLORS[time]
	sun.light_energy = SUN_ENERGY[time] * (0.68 if weather == 2 else 1.0)
	sun.light_angular_distance = 0.7 if time == 1 else 0.4
	sun.shadow_enabled = true
	world.fog_enabled = weather > 0
	world.fog_mode = Environment.FOG_MODE_DEPTH
	world.fog_light_color = HORIZON_COLORS[time].lerp(Color("#aab3b6"), 0.42 if time != 2 else 0.12)
	world.fog_light_energy = 0.7 if time == 2 else 0.92
	world.fog_sun_scatter = 0.0
	world.fog_density = 1.0
	world.fog_depth_begin = 2.5 if weather == 2 else 7.0
	world.fog_depth_end = 15.0 if weather == 2 else 35.0
	world.fog_depth_curve = 1.1

static func sight_limit(time: int, weather: int, illuminated: bool) -> float:
	var light_limit := 31.0
	if time == 1:
		light_limit = 28.0
	elif time == 2:
		light_limit = 23.0 if illuminated else 14.0
	return minf(light_limit, SIGHT_LIMIT[weather])
