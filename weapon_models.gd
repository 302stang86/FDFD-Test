extends RefCounted

# Procedural first-person weapon models. Everything is lofted from smooth cross-sections
# (rounded rectangles and circles) so barrels, receivers and stocks read as real hardware
# instead of low-poly boxes. Units are meters, forward is -Z, and the bore axis is y = 0.

const SIDES := 24

static func palette(accent: Color, tinted: bool) -> Dictionary:
	return {
		"polymer": surface(Color("#2e3338"), 0.05, 0.5),
		"metal": surface(Color("#59606a"), 0.6, 0.4),
		"steel": surface(Color("#3d434a"), 0.7, 0.34),
		"body": surface(accent, 0.15, 0.5) if tinted else surface(Color("#444a52"), 0.5, 0.42),
		"furniture": surface(accent, 0.05, 0.6) if tinted else surface(Color("#2e3338"), 0.05, 0.5),
		"wood": surface(Color("#5c3a22"), 0.0, 0.5),
		"rubber": surface(Color("#0d0e0f"), 0.0, 0.92),
		"glass": glass(),
	}

static func surface(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.metallic = metallic
	result.metallic_specular = 0.6
	result.roughness = roughness
	return result

static func glass() -> StandardMaterial3D:
	var result := surface(Color("#1d3a4a"), 0.3, 0.08)
	result.emission_enabled = true
	result.emission = Color("#2c6d93")
	result.emission_energy_multiplier = 0.55
	return result

static func S(z: float, y: float, half_width: float, half_height: float) -> Array:
	return [Vector3(0.0, y, z), half_width, half_height]

# Sweep a rounded cross-section through the stations. roundness 0 is nearly boxy, 1 is an ellipse.
static func loft(parent: Node3D, stations: Array, material: Material, roundness := 1.0, caps := true) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var exponent := lerpf(9.0, 2.0, clampf(roundness, 0.0, 1.0))
	var rings: Array = []
	var count := stations.size()
	for index in count:
		var point: Vector3 = stations[index][0]
		var before: Vector3 = stations[maxi(index - 1, 0)][0]
		var after: Vector3 = stations[mini(index + 1, count - 1)][0]
		var tangent := (after - before).normalized()
		var up := Vector3.RIGHT.cross(tangent).normalized()
		var ring: Array = []
		for side in SIDES:
			var angle := TAU * float(side) / float(SIDES)
			var c := cos(angle)
			var s := sin(angle)
			var x := signf(c) * pow(absf(c), 2.0 / exponent) * float(stations[index][1])
			var y := signf(s) * pow(absf(s), 2.0 / exponent) * float(stations[index][2])
			ring.append(point + Vector3.RIGHT * x + up * y)
		rings.append(ring)
	for index in count - 1:
		var axis: Vector3 = stations[index][0]
		for side in SIDES:
			var next := (side + 1) % SIDES
			var a0: Vector3 = rings[index][side]
			var a1: Vector3 = rings[index][next]
			var b0: Vector3 = rings[index + 1][side]
			var b1: Vector3 = rings[index + 1][next]
			triangle(tool, a0, a1, b0, a0 - axis)
			triangle(tool, a1, b1, b0, a1 - axis)
	if caps:
		for end in [0, count - 1]:
			var middle: Vector3 = stations[end][0]
			var neighbor: Vector3 = stations[1][0] if end == 0 else stations[count - 2][0]
			var outward: Vector3 = middle - neighbor
			var cap_tool := tool
			cap_tool.set_smooth_group(-1)
			for side in SIDES:
				triangle(cap_tool, middle, rings[end][side], rings[end][(side + 1) % SIDES], outward)
			cap_tool.set_smooth_group(0)
	tool.generate_normals()
	return finish(parent, tool, material)

# Vertex order that Godot treats as front-facing for a triangle whose outside is the hint direction.
static func triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	tool.add_vertex(a)
	tool.add_vertex(b)
	tool.add_vertex(c)

static func finish(parent: Node3D, tool: SurfaceTool, material: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = tool.commit()
	item.material_override = material
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

# Flat-shaded boxes merged into one mesh. Each entry is [center, size].
static func boxes(parent: Node3D, entries: Array, material: Material) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for entry in entries:
		var center: Vector3 = entry[0]
		var size: Vector3 = entry[1]
		var half := size * 0.5
		for axis in 3:
			for direction in [-1.0, 1.0]:
				var normal := Vector3.ZERO
				normal[axis] = direction
				var u := Vector3.ZERO
				u[(axis + 1) % 3] = half[(axis + 1) % 3]
				var v := Vector3.ZERO
				v[(axis + 2) % 3] = half[(axis + 2) % 3]
				var face := center + normal * half[axis]
				triangle(tool, face - u - v, face + u - v, face + u + v, normal)
				triangle(tool, face - u - v, face + u + v, face - u + v, normal)
	tool.generate_normals()
	return finish(parent, tool, material)

static func tube(parent: Node3D, start: Vector3, finish_point: Vector3, radius_start: float, radius_end: float, material: Material, segments := 5) -> MeshInstance3D:
	var stations: Array = []
	for index in segments:
		var t := float(index) / float(segments - 1)
		stations.append([start.lerp(finish_point, t), lerpf(radius_start, radius_end, t), lerpf(radius_start, radius_end, t)])
	return loft(parent, stations, material, 1.0, true)

static func rail(parent: Node3D, z_from: float, z_to: float, y: float, material: Material) -> void:
	var entries: Array = [[Vector3(0, y, (z_from + z_to) * 0.5), Vector3(0.0105, 0.0035, absf(z_to - z_from))]]
	var z := minf(z_from, z_to) + 0.008
	while z < maxf(z_from, z_to) - 0.006:
		entries.append([Vector3(0, y + 0.004, z), Vector3(0.0125, 0.0042, 0.0062)])
		z += 0.0125
	boxes(parent, entries, material)

static func disc(parent: Node3D, center: Vector3, radius: float, material: Material, depth := 0.002) -> void:
	loft(parent, [[center + Vector3(0, 0, depth), radius, radius], [center - Vector3(0, 0, depth), radius, radius]], material, 1.0, true)

# Build the weapon for kind and return the muzzle position and the sight-line height.
static func build(root: Node3D, kind: int, accent: Color) -> Dictionary:
	var m := palette(accent, kind >= 3)
	var imported := imported_marker(root,kind,m)
	if not imported.is_empty(): return imported
	match kind:
		0: return rifle(root, m, false, false)
		1: return sniper(root, m, false)
		2: return launcher(root, m)
		3: return smg(root, m)
		4: return rifle(root, m, true, true)
		5: return shotgun(root, m)
		6: return sniper(root, m, true)
		_: return pistol(root, m)

# Static, textured paintball-marker visuals adapted from the supplied retro pack.
# Existing recoil, reload, fire modes, muzzle effects and gloved hands remain authoritative.
static func imported_marker(root: Node3D,kind:int,m:Dictionary) -> Dictionary:
	var variants := {0:["rifle",-.694,.07],3:["smg",-.506,.049],4:["carbine",-.564,.06],5:["shotgun",-.644,.035],7:["pistol",-.206,.035]}
	if not variants.has(kind): return {}
	var spec: Array = variants[kind]
	var scene := load("res://assets/models/markers_imported/%s.glb" % spec[0]) as PackedScene
	if scene == null: return {}
	var model := scene.instantiate() as Node3D
	root.add_child(model)
	# Bright paint-marker identification ring; the paintball simulation is unchanged.
	var muzzle_z:float=spec[1]
	tube(root,Vector3(0,0,muzzle_z+.012),Vector3(0,0,muzzle_z+.028),.014,.014,m.furniture,12)
	if kind in [0,4]: magazine(root,m,-.075,.115,.03,.022,m.metal)
	elif kind == 3: magazine(root,m,-.1,.17,.045,.017,m.metal)
	return {"muzzle":Vector3(0,0,muzzle_z),"sight":float(spec[2])}

static func pistol_grip(root: Node3D, m: Dictionary, z: float, material: Material, trigger_z := -0.03) -> void:
	loft(root, [S(z - 0.012, -0.045, 0.0165, 0.021), S(z + 0.004, -0.11, 0.0185, 0.0215), S(z + 0.02, -0.175, 0.0175, 0.0225)], material, 0.7)
	# trigger guard and trigger
	loft(root, [S(trigger_z - 0.045, -0.052, 0.004, 0.004), S(trigger_z - 0.048, -0.082, 0.004, 0.004), S(trigger_z - 0.02, -0.092, 0.004, 0.004), S(trigger_z + 0.004, -0.07, 0.004, 0.004)], m.metal, 1.0)
	loft(root, [S(trigger_z - 0.02, -0.048, 0.003, 0.003), S(trigger_z - 0.014, -0.075, 0.003, 0.003)], m.steel, 1.0)

static func magazine(root: Node3D, m: Dictionary, z: float, length: float, curve: float, depth: float, material: Material) -> void:
	var stations: Array = []
	for index in 6:
		var t := float(index) / 5.0
		stations.append(S(z - curve * t * t, -0.05 - length * t, 0.0165, depth * (0.85 + 0.15 * t)))
	loft(root, stations, material, 0.45)
	var base: Array = stations[5]
	loft(root, [S(base[0].z - curve * 0.02, base[0].y - 0.002, 0.0185, depth * 1.12), S(base[0].z - curve * 0.02, base[0].y - 0.012, 0.0185, depth * 1.12)], m.rubber, 0.4)

static func rifle(root: Node3D, m: Dictionary, carbine: bool, optic: bool) -> Dictionary:
	var muzzle_z := -0.56 if carbine else -0.69
	var guard_end := -0.39 if carbine else -0.44
	var barrel_end := muzzle_z + 0.065
	# stock
	tube(root, Vector3(0, -0.008, 0.045), Vector3(0, -0.008, 0.14), 0.0185, 0.0185, m.metal)
	loft(root, [S(0.075, -0.012, 0.0205, 0.026), S(0.125, -0.021, 0.0215, 0.036), S(0.185, -0.036, 0.019, 0.05)], m.furniture, 0.6)
	loft(root, [S(0.185, -0.036, 0.0195, 0.051), S(0.195, -0.036, 0.018, 0.048)], m.rubber, 0.6)
	# receivers
	loft(root, [S(0.05, -0.03, 0.0235, 0.031), S(-0.04, -0.031, 0.0238, 0.031), S(-0.17, -0.03, 0.0235, 0.029)], m.body, 0.35)
	loft(root, [S(0.045, 0.013, 0.021, 0.0225), S(-0.04, 0.013, 0.0222, 0.0235), S(-0.175, 0.013, 0.021, 0.0225)], m.body, 0.3)
	boxes(root, [[Vector3(0.0, 0.034, 0.038), Vector3(0.018, 0.012, 0.03)]], m.metal)
	boxes(root, [[Vector3(0.0222, 0.014, -0.075), Vector3(0.003, 0.012, 0.045)], [Vector3(-0.0222, 0.014, -0.075), Vector3(0.003, 0.012, 0.045)], [Vector3(0.0238, -0.03, -0.012), Vector3(0.003, 0.008, 0.024)]], m.rubber)
	pistol_grip(root, m, 0.045, m.furniture)
	magazine(root, m, -0.075, 0.115, 0.03, 0.0165 if carbine else 0.022, m.metal)
	# handguard and barrel
	loft(root, [S(-0.17, 0.0, 0.0245, 0.0245), S(guard_end, 0.0, 0.0245, 0.0245)], m.furniture, 0.95)
	var slots: Array = []
	var slot_z := -0.2
	while slot_z > guard_end + 0.03:
		slots.append([Vector3(0.0243, 0.0, slot_z), Vector3(0.003, 0.012, 0.018)])
		slots.append([Vector3(-0.0243, 0.0, slot_z), Vector3(0.003, 0.012, 0.018)])
		slot_z -= 0.033
	boxes(root, slots, m.rubber)
	loft(root, [S(guard_end, 0.0, 0.0255, 0.0255), S(guard_end - 0.012, 0.0, 0.0255, 0.0255)], m.metal, 1.0)
	tube(root, Vector3(0, 0, guard_end), Vector3(0, 0, barrel_end), 0.0085, 0.0085, m.steel)
	# flash hider
	tube(root, Vector3(0, 0, barrel_end), Vector3(0, 0, muzzle_z), 0.0125, 0.0125, m.steel)
	loft(root, [S(muzzle_z + 0.004, 0.0, 0.0138, 0.0138), S(muzzle_z + 0.012, 0.0, 0.0138, 0.0138)], m.steel, 1.0)
	# rails and sights
	rail(root, 0.04, guard_end + 0.03, 0.0345, m.metal)
	var sight_height := 0.052
	if optic:
		sight_height = 0.062
		loft(root, [S(0.0, 0.049, 0.012, 0.014), S(-0.08, 0.051, 0.0165, 0.022), S(-0.115, 0.052, 0.0165, 0.022)], m.polymer, 0.5)
		disc(root, Vector3(0, 0.064, -0.116), 0.0145, m.glass, 0.003)
		boxes(root, [[Vector3(0, 0.041, -0.05), Vector3(0.016, 0.01, 0.07)]], m.metal)
	else:
		boxes(root, [[Vector3(0, 0.048, 0.03), Vector3(0.006, 0.024, 0.008)], [Vector3(0, 0.043, 0.036), Vector3(0.02, 0.006, 0.012)]], m.steel)
		boxes(root, [[Vector3(0, 0.017, guard_end - 0.016), Vector3(0.018, 0.034, 0.018)], [Vector3(0, 0.05, guard_end - 0.016), Vector3(0.0035, 0.034, 0.0035)]], m.steel)
	boxes(root, [[Vector3(0, 0.03, 0.05), Vector3(0.012, 0.01, 0.02)]], m.metal)
	return {"muzzle": Vector3(0, 0, muzzle_z - 0.004), "sight": sight_height}

static func sniper(root: Node3D, m: Dictionary, quiet: bool) -> Dictionary:
	var muzzle_z := -0.88 if not quiet else -0.8
	var wood: Material = m.furniture
	# stock with cheek rise and thumb grip
	loft(root, [S(0.2, -0.045, 0.019, 0.055), S(0.14, -0.034, 0.021, 0.044), S(0.07, -0.032, 0.023, 0.04), S(-0.02, -0.035, 0.024, 0.032), S(-0.2, -0.032, 0.023, 0.025), S(-0.42, -0.03, 0.02, 0.022)], wood, 0.55)
	loft(root, [S(0.2, -0.045, 0.02, 0.056), S(0.208, -0.045, 0.019, 0.054)], m.rubber, 0.55)
	loft(root, [S(0.045, -0.04, 0.0165, 0.021), S(0.062, -0.11, 0.0185, 0.0215), S(0.078, -0.172, 0.0175, 0.0225)], wood, 0.7)
	# action, barrel and bolt
	tube(root, Vector3(0, 0.002, 0.08), Vector3(0, 0.002, -0.24), 0.0215, 0.0215, m.metal)
	tube(root, Vector3(0.0, 0.0, -0.24), Vector3(0, 0, muzzle_z + 0.06), 0.0155, 0.0105, m.steel, 6)
	tube(root, Vector3(0.022, 0.006, 0.03), Vector3(0.07, -0.012, 0.036), 0.0045, 0.0045, m.steel, 3)
	loft(root, [[Vector3(0.07, -0.012, 0.036), 0.012, 0.012], [Vector3(0.082, -0.016, 0.037), 0.012, 0.012]], m.rubber, 1.0)
	if quiet:
		tube(root, Vector3(0, 0, -0.42), Vector3(0, 0, muzzle_z), 0.028, 0.028, m.polymer, 3)
		loft(root, [S(muzzle_z, 0.0, 0.0285, 0.0285), S(muzzle_z - 0.004, 0.0, 0.0285, 0.0285)], m.steel, 1.0)
	else:
		loft(root, [S(muzzle_z + 0.06, 0.0, 0.0125, 0.0125), S(muzzle_z + 0.03, 0.0, 0.0165, 0.0165), S(muzzle_z, 0.0, 0.0165, 0.0165)], m.steel, 1.0)
		boxes(root, [[Vector3(0.0, 0.0, muzzle_z + 0.045), Vector3(0.036, 0.005, 0.006)], [Vector3(0.0, 0.0, muzzle_z + 0.03), Vector3(0.036, 0.005, 0.006)]], m.polymer)
	magazine(root, m, -0.08, 0.04, 0.0, 0.03, m.polymer)
	loft(root, [S(-0.02, -0.052, 0.003, 0.003), S(-0.025, -0.078, 0.003, 0.003), S(0.0, -0.088, 0.003, 0.003), S(0.014, -0.066, 0.003, 0.003)], m.metal, 1.0)
	# scope on two rings
	var scope_y := 0.058
	boxes(root, [[Vector3(0, 0.035, -0.07), Vector3(0.02, 0.014, 0.04)], [Vector3(0, 0.035, -0.2), Vector3(0.02, 0.014, 0.04)], [Vector3(0, 0.046, -0.07), Vector3(0.024, 0.014, 0.012)], [Vector3(0, 0.046, -0.2), Vector3(0.024, 0.014, 0.012)]], m.metal)
	var scope_back := 0.03
	var scope_front := -0.3
	loft(root, [S(scope_back, scope_y, 0.0215, 0.0215), S(scope_back - 0.04, scope_y, 0.0165, 0.0165), S(scope_front + 0.04, scope_y, 0.0165, 0.0165), S(scope_front, scope_y, 0.029, 0.029), S(scope_front - 0.05, scope_y, 0.031, 0.031)], m.polymer, 1.0)
	loft(root, [S(-0.12, scope_y, 0.019, 0.019), S(-0.15, scope_y, 0.019, 0.019)], m.steel, 1.0)
	loft(root, [S(-0.08, scope_y + 0.016, 0.0095, 0.0095), S(-0.08, scope_y + 0.03, 0.0095, 0.0095)], m.steel, 1.0)
	disc(root, Vector3(0, scope_y, scope_front - 0.05), 0.028, m.glass, 0.001)
	disc(root, Vector3(0, scope_y, scope_back + 0.001), 0.0165, m.glass, 0.001)
	return {"muzzle": Vector3(0, 0, muzzle_z - 0.004), "sight": scope_y}

static func launcher(root: Node3D, m: Dictionary) -> Dictionary:
	# stock and frame
	tube(root, Vector3(0, -0.006, 0.04), Vector3(0, -0.006, 0.16), 0.014, 0.014, m.metal)
	loft(root, [S(0.16, -0.02, 0.022, 0.05), S(0.176, -0.02, 0.02, 0.048)], m.rubber, 0.5)
	loft(root, [S(0.08, -0.03, 0.021, 0.02), S(0.14, -0.03, 0.022, 0.03), S(0.16, -0.025, 0.022, 0.045)], m.furniture, 0.5)
	loft(root, [S(0.05, -0.01, 0.0265, 0.037), S(-0.06, -0.01, 0.0285, 0.043), S(-0.16, -0.012, 0.0285, 0.04)], m.body, 0.4)
	pistol_grip(root, m, 0.04, m.furniture, -0.02)
	# revolving cylinder with chamber ribs
	loft(root, [S(-0.14, 0.0, 0.062, 0.062), S(-0.19, 0.0, 0.066, 0.066), S(-0.27, 0.0, 0.066, 0.066), S(-0.29, 0.0, 0.058, 0.058)], m.metal, 1.0)
	for index in 4:
		var z := -0.155 - index * 0.04
		loft(root, [S(z, 0.0, 0.068, 0.068), S(z - 0.01, 0.0, 0.068, 0.068)], m.steel, 1.0)
	for index in 6:
		var angle := TAU * float(index) / 6.0
		disc(root, Vector3(cos(angle) * 0.04, sin(angle) * 0.04, -0.292), 0.0145, m.rubber, 0.001)
	# barrel and muzzle
	tube(root, Vector3(0, 0, -0.29), Vector3(0, 0, -0.5), 0.036, 0.034, m.steel, 3)
	loft(root, [S(-0.5, 0.0, 0.039, 0.039), S(-0.52, 0.0, 0.039, 0.039)], m.metal, 1.0)
	disc(root, Vector3(0, 0, -0.521), 0.028, m.rubber, 0.0015)
	# vertical foregrip, rail and sights
	loft(root, [S(-0.385, -0.03, 0.017, 0.017), S(-0.385, -0.1, 0.019, 0.019), S(-0.385, -0.13, 0.017, 0.017)], m.furniture, 1.0)
	loft(root, [S(-0.39, -0.03, 0.028, 0.012), S(-0.39, -0.045, 0.028, 0.012)], m.metal, 0.5)
	rail(root, 0.04, -0.3, 0.0495, m.metal)
	boxes(root, [[Vector3(0, 0.064, -0.01), Vector3(0.003, 0.03, 0.004)], [Vector3(0, 0.064, -0.01), Vector3(0.018, 0.003, 0.004)], [Vector3(0, 0.05, -0.38), Vector3(0.02, 0.022, 0.016)]], m.steel)
	return {"muzzle": Vector3(0, 0, -0.525), "sight": 0.062}

static func smg(root: Node3D, m: Dictionary) -> Dictionary:
	var muzzle_z := -0.5
	# telescoping stock
	tube(root, Vector3(0.0, 0.0, 0.03), Vector3(0.0, 0.0, 0.1), 0.0155, 0.0155, m.metal, 3)
	loft(root, [S(0.06, -0.012, 0.015, 0.024), S(0.1, -0.018, 0.016, 0.034)], m.furniture, 0.6)
	loft(root, [S(0.1, -0.018, 0.017, 0.035), S(0.108, -0.018, 0.016, 0.034)], m.rubber, 0.6)
	# receiver, handguard, suppressed barrel
	loft(root, [S(0.04, 0.0, 0.0245, 0.03), S(-0.1, 0.0, 0.0255, 0.033), S(-0.24, 0.0, 0.0245, 0.03)], m.body, 0.45)
	loft(root, [S(-0.24, -0.004, 0.0255, 0.026), S(-0.35, -0.004, 0.0255, 0.026)], m.furniture, 0.55)
	tube(root, Vector3(0, 0, -0.35), Vector3(0, 0, -0.43), 0.0085, 0.0085, m.steel, 3)
	loft(root, [S(-0.34, 0.0, 0.019, 0.019), S(-0.4, 0.0, 0.0215, 0.0215), S(muzzle_z + 0.006, 0.0, 0.0215, 0.0215), S(muzzle_z, 0.0, 0.0215, 0.0215)], m.polymer, 1.0)
	loft(root, [S(muzzle_z, 0.0, 0.0225, 0.0225), S(muzzle_z - 0.004, 0.0, 0.0225, 0.0225)], m.steel, 1.0)
	pistol_grip(root, m, 0.03, m.furniture)
	magazine(root, m, -0.1, 0.17, 0.045, 0.017, m.metal)
	# charging handle slot, sights and wire sight hoods
	boxes(root, [[Vector3(0.0258, 0.012, -0.12), Vector3(0.004, 0.008, 0.08)], [Vector3(0, 0.04, -0.33), Vector3(0.004, 0.022, 0.004)], [Vector3(0, 0.038, 0.02), Vector3(0.02, 0.014, 0.022)]], m.steel)
	rail(root, 0.02, -0.23, 0.0335, m.metal)
	return {"muzzle": Vector3(0, 0, muzzle_z - 0.006), "sight": 0.05}

static func shotgun(root: Node3D, m: Dictionary) -> Dictionary:
	var muzzle_z := -0.64
	var wood: Material = m.furniture
	loft(root, [S(0.21, -0.05, 0.02, 0.058), S(0.14, -0.04, 0.022, 0.048), S(0.06, -0.035, 0.0225, 0.04), S(0.015, -0.03, 0.022, 0.034)], wood, 0.55)
	loft(root, [S(0.21, -0.05, 0.021, 0.059), S(0.218, -0.05, 0.02, 0.057)], m.rubber, 0.55)
	loft(root, [S(0.03, -0.04, 0.0165, 0.021), S(0.046, -0.1, 0.0185, 0.0215), S(0.062, -0.165, 0.0175, 0.0225)], wood, 0.7)
	# receiver, barrel, magazine tube
	loft(root, [S(0.02, 0.0, 0.0245, 0.032), S(-0.07, 0.0, 0.0255, 0.036), S(-0.17, 0.0, 0.0245, 0.032)], m.metal, 0.4)
	boxes(root, [[Vector3(0.0262, 0.004, -0.08), Vector3(0.004, 0.018, 0.06)]], m.steel)
	tube(root, Vector3(0, 0.0, -0.17), Vector3(0, 0.0, muzzle_z), 0.0155, 0.0155, m.steel, 3)
	tube(root, Vector3(0, -0.032, -0.14), Vector3(0, -0.032, -0.55), 0.0135, 0.0135, m.steel, 3)
	loft(root, [S(-0.55, -0.032, 0.0165, 0.0165), S(-0.56, -0.032, 0.0165, 0.0165)], m.metal, 1.0)
	loft(root, [S(muzzle_z + 0.01, 0.0, 0.0175, 0.0175), S(muzzle_z, 0.0, 0.0175, 0.0175)], m.steel, 1.0)
	# pump forend
	loft(root, [S(-0.26, -0.03, 0.0275, 0.034), S(-0.3, -0.03, 0.03, 0.04), S(-0.42, -0.03, 0.03, 0.04), S(-0.455, -0.03, 0.0275, 0.034)], wood, 0.6)
	pistol_grip(root, m, 0.03, wood, -0.02)
	boxes(root, [[Vector3(0, 0.019, muzzle_z + 0.02), Vector3(0.0035, 0.012, 0.0035)], [Vector3(0, 0.02, -0.02), Vector3(0.012, 0.006, 0.05)]], m.steel)
	return {"muzzle": Vector3(0, 0, muzzle_z - 0.004), "sight": 0.04}

static func pistol(root: Node3D, m: Dictionary) -> Dictionary:
	var muzzle_z := -0.2
	# slide with front and rear serrations, barrel tip and frame
	loft(root, [S(0.04, 0.012, 0.0125, 0.017), S(-0.02, 0.014, 0.0135, 0.019), S(-0.12, 0.014, 0.0135, 0.019), S(muzzle_z, 0.013, 0.0125, 0.017)], m.metal, 0.35)
	loft(root, [S(muzzle_z, 0.013, 0.0125, 0.017), S(muzzle_z - 0.004, 0.013, 0.0105, 0.0145)], m.steel, 0.5)
	loft(root, [S(0.04, -0.012, 0.0135, 0.016), S(-0.02, -0.014, 0.0145, 0.016), S(-0.14, -0.014, 0.0145, 0.014), S(-0.17, -0.012, 0.0135, 0.012)], m.rubber, 0.45)
	boxes(root, [[Vector3(0.0138, 0.016, 0.0), Vector3(0.002, 0.012, 0.03)], [Vector3(0, 0.032, muzzle_z + 0.012), Vector3(0.004, 0.008, 0.006)], [Vector3(0, 0.03, 0.036), Vector3(0.016, 0.008, 0.008)]], m.steel)
	pistol_grip(root, m, 0.03, m.rubber, -0.03)
	magazine(root, m, 0.034, 0.06, 0.0, 0.021, m.steel)
	return {"muzzle": Vector3(0, 0, muzzle_z - 0.006), "sight": 0.04}
