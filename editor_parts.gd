extends RefCounted

const LEAF_BARRIER := 1 << 17
const BUILDING_SURFACE := preload("res://building_surface.gdshader")
const STORY_HEIGHT := 2.5
const STORY_COUNT := 4
const STAIR_WIDTH := 1.8
const STAIR_WALL := 0.12
const STAIR_GUARD := 1.0 # wall height above the upper floor
const DESTRUCT := preload("res://destructible_prop.gd")
const WINDOW_BARRIER := 1 << 19
const WALL_IDS := ["build_wall", "build_wall_brick", "build_wall_plaster", "build_wall_wood", "build_wall_tile", "build_doorway", "build_window", "build_window_glass", "build_window_damaged", "build_window_reinforced", "build_collapsed"]

const FURNITURE_ASSETS := preload("res://furniture_assets.gd")
const FURNITURE := {
	"old_sofa": "Torn sofa", "old_chair": "Worn armchair", "old_table": "Broken dining table",
	"old_dining_chair": "Damaged dining chair", "old_bed": "Damaged bed frame",
	"old_dresser": "Dresser with missing drawers", "old_bookshelf": "Leaning bookshelf",
	"old_cabinet": "Dented kitchen cabinet",
	"wood_desk": "Wood desk", "wood_bench": "Wood bench", "wood_tall_cabinet": "Tall wooden cabinet", "wood_shelf": "Wood shelving",
}
const LABELS := {
	"grass_tile": "Grass patch (4 × 4 m)", "dirt_tile": "Dirt patch (4 × 4 m)",
	"rubble_tile": "Rubble patch (4 × 4 m)",
	"tree_sapling": "Small sapling", "tree_birch": "Birch", "tree_maple": "Maple",
	"tree_pine": "Tall pine", "tree_oak": "Large oak",
	"build_wall": "Wall (4 m)", "build_wall_brick": "Worn brick wall", "build_wall_plaster": "Weathered plaster wall", "build_wall_wood": "Wood panel wall", "build_wall_tile": "Ceramic wall", "build_doorway": "Open doorway",
	"build_window": "Open window wall", "build_window_glass": "Window wall • breakable glass", "build_window_damaged": "Window wall • damaged glass", "build_window_reinforced": "Window wall • reinforced glass",
	"break_car": "Car • breakable windows and tires", "break_van": "Van • breakable windows and tires",
	"glass_bus_stop": "Glass bus stop", "glass_storefront": "Glass storefront", "glass_partition": "Glass office partition", "glass_booth": "Glass security booth", "glass_advertising": "Glass advertising display", "glass_cabinet": "Glass display cabinet", "break_crate": "Breakable wooden crate", "break_pallet": "Breakable pallet stack", "break_plywood": "Breakable plywood barrier", "break_cardboard": "Breakable cardboard boxes", "break_fence": "Breakable wooden fence", "break_plastic": "Breakable plastic barricade", "break_pot": "Breakable ceramic planter", "build_collapsed": "Partially collapsed brick wall",
	"build_straight_stairs": "Straight stairs (one story)", "build_l_stairs": "L-shaped stairs (one story)",
	"build_ramp": "Ramp (one story)",
	"build_floor": "Floor panel (4 × 4 m)", "build_roof": "Flat roof panel (4 × 4 m)",
}

static func build(id: String, width := 4.0) -> Node3D:
	var root := StaticBody3D.new()
	if id in ["build_wall_wood"] or FURNITURE.has(id):
		root.set_meta("impact_material", "wood")
	elif id in ["build_wall_brick", "build_collapsed"]:
		root.set_meta("impact_material", "brick")
	elif id == "build_wall_tile":
		root.set_meta("impact_material", "ceramic")
	if FURNITURE.has(id):
		build_furniture(root, id)
		return root
	match id:
		"grass_tile", "dirt_tile", "rubble_tile":
			var palette := Color("#627544") if id == "grass_tile" else (Color("#8c6a4e") if id == "dirt_tile" else Color("#666970"))
			block(root, Vector3(0, 0.018, 0), Vector3(4, 0.028, 4), palette, false)
			for index in range(17):
				var x := fposmod(index * 1.763, 3.7) - 1.85
				var z := fposmod(index * 0.947, 3.7) - 1.85
				var height := 0.08 if id == "rubble_tile" else 0.016
				block(root, Vector3(x, 0.037, z), Vector3(0.14 + index % 4 * 0.045, height, 0.12 + index % 3 * 0.05), palette.lightened(index % 3 * 0.075), false)
		"build_wall":
			block(root, Vector3(0, STORY_HEIGHT / 2, 0), Vector3(width, STORY_HEIGHT, 0.24), Color("#947a66"), true, true)
		"build_wall_brick","build_wall_plaster","build_wall_wood","build_wall_tile":
			var styles := {"build_wall_brick":[Color("#8f6050"),1],"build_wall_plaster":[Color("#a4a092"),2],"build_wall_wood":[Color("#78614e"),3],"build_wall_tile":[Color("#aaa79b"),4]}
			block(root,Vector3(0,STORY_HEIGHT/2,0),Vector3(width,STORY_HEIGHT,.24),styles[id][0],true,true)
			for mesh in root.find_children("*","MeshInstance3D",true,false):
				mesh.material_override.set_shader_parameter("surface_style",styles[id][1])
		"build_doorway", "build_window", "build_window_glass", "build_window_damaged", "build_window_reinforced":
			build_open_wall(root, id, width)
		"break_car", "break_van":
			build_breakable_vehicle(root, id == "break_van")
		"glass_bus_stop", "glass_storefront", "glass_partition", "glass_booth", "glass_advertising", "glass_cabinet", "break_crate", "break_pallet", "break_plywood", "break_cardboard", "break_fence", "break_plastic", "break_pot":
			build_destructible(root, id)
		"build_collapsed":
			build_collapsed_wall(root, width)
		"build_straight_stairs":
			build_flight(root, Vector3.ZERO, Vector3(0, STORY_HEIGHT, -5.0), 14)
			enclose_straight(root)
		"build_l_stairs":
			var half := STORY_HEIGHT / 2
			var edge := STAIR_WIDTH / 2.0
			build_flight(root, Vector3.ZERO, Vector3(0, half, -3.5 + edge), 7)
			block(root, Vector3(0, half - 0.09, -3.5), Vector3(STAIR_WIDTH, 0.18, STAIR_WIDTH), Color("#847a6d"), true, true)
			build_flight(root, Vector3(edge, half, -3.5), Vector3(3.5, STORY_HEIGHT, -3.5), 7)
			enclose_l(root)
		"build_ramp":
			build_flight(root, Vector3.ZERO, Vector3(0, STORY_HEIGHT, -5.0), 0)
			enclose_straight(root)
		"build_floor":
			block(root, Vector3(0, 0.09, 0), Vector3(4, 0.18, 4), Color("#847a6d"), true, true)
		"build_roof":
			block(root, Vector3(0, 0.12, 0), Vector3(4, 0.24, 4), Color("#515c65"), true, true)
		"tree_oak":
			build_oak(root)
		_:
			var size := {"tree_sapling": 2.5, "tree_birch": 4.5, "tree_maple": 6.0, "tree_pine": 8.0, "tree_oak": 10.0}
			var h := float(size[id])
			var trunk := Color("#a6a195") if id == "tree_birch" else Color("#674e38")
			var leaf := Color("#63804a") if id != "tree_maple" else Color("#a36137")
			if id == "tree_pine":
				leaf = Color("#3f6a54")
			var trunk_size := maxf(0.13, h * 0.072)
			block(root, Vector3(0, h * 0.24, 0), Vector3(trunk_size, h * 0.48, trunk_size), trunk, true)
			for index in range(3):
				var canopy: PrimitiveMesh
				if id == "tree_pine":
					var cone := CylinderMesh.new()
					cone.top_radius = 0.0
					cone.bottom_radius = h * (0.22 - index * 0.041)
					cone.height = h * 0.36
					cone.radial_segments = 7
					canopy = cone
				else:
					var crown := SphereMesh.new()
					crown.radius = h * (0.16 if id == "tree_birch" else 0.21)
					crown.height = h * 0.43
					crown.radial_segments = 7
					crown.rings = 4
					canopy = crown
				var spread := 0.0 if id == "tree_pine" else (index - 1) * h * 0.12
				display(root, canopy, Vector3(spread, h * (0.56 + index * 0.10), 0), leaf.lightened(index * 0.09))
	return root

static func block(root: StaticBody3D, point: Vector3, size: Vector3, color: Color, solid: bool, architectural := false) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	display(root, mesh, point, color, architectural)
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		var collider := CollisionShape3D.new()
		collider.position = point
		collider.shape = shape
		root.add_child(collider)

static func display(root: Node3D, mesh: Mesh, point: Vector3, color: Color, architectural := false) -> void:
	var piece := MeshInstance3D.new()
	piece.position = point
	piece.mesh = mesh
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	surface.roughness = 0.92
	piece.material_override = building_material(color) if architectural else surface
	root.add_child(piece)

static func building_material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BUILDING_SURFACE
	material.set_shader_parameter("surface_color", color)
	return material

static func build_open_wall(root: StaticBody3D, id: String, width: float) -> void:
	var is_window := id.begins_with("build_window")
	var opening := minf(width * 0.64, 1.65 if is_window else 1.48)
	var sill := 0.95 if is_window else 0.0
	var head := 1.95 if is_window else 2.10
	var side := (width - opening) / 2.0
	var color := Color("#947a66")
	for sign_value in [-1.0, 1.0]:
		block(root, Vector3(sign_value * (width - side) / 2.0, STORY_HEIGHT / 2, 0), Vector3(side, STORY_HEIGHT, 0.24), color, true, true)
	block(root, Vector3(0, (STORY_HEIGHT + head) / 2, 0), Vector3(opening, STORY_HEIGHT - head, 0.24), color, true, true)
	if is_window:
		block(root, Vector3(0, sill / 2, 0), Vector3(opening, sill, 0.24), color, true, true)
		var barrier := StaticBody3D.new()
		barrier.collision_layer = WINDOW_BARRIER
		barrier.collision_mask = 0
		barrier.position.y = (sill + head) / 2
		add_box_shape(barrier, Vector3(opening + 0.02, head - sill + 0.02, 0.24))
		root.add_child(barrier)
		if id != "build_window":
			DESTRUCT.create(root, Vector3(0, (sill + head) / 2.0, 0), Vector3(opening, head - sill, 0.035), Color(0.48, 0.76, 0.88, 0.28), 3 if id == "build_window_reinforced" else 1, "glass", true, id == "build_window_damaged")

	# Keep the trim on the wall faces so the opening and its collider stay clear.
	var trim := Color("#484139") if is_window else Color("#64513c")
	var trim_width := minf(0.085, minf(side * 0.45, STORY_HEIGHT - head))
	for face in [-1.0, 1.0]:
		var z: float = face * 0.128
		for jamb in [-1.0, 1.0]:
			var x: float = jamb * (opening / 2.0 + trim_width / 2.0)
			block(root, Vector3(x, (sill + head) / 2.0, z), Vector3(trim_width, head - sill, 0.027), trim, false)
		block(root, Vector3(0, head + trim_width / 2.0, z), Vector3(opening + 2.0 * trim_width, trim_width, 0.027), trim.lightened(0.14), false)
		if is_window:
			block(root, Vector3(0, sill - trim_width / 2.0, z), Vector3(opening + 2.0 * trim_width, trim_width, 0.055), trim.lightened(0.20), false)

static func build_collapsed_wall(root: StaticBody3D, width: float) -> void:
	const ROWS := 13
	const EDGE := [0.85, 0.87, 0.80, 0.83, 0.76, 0.71, 0.78, 0.68, 0.65, 0.59, 0.67, 0.56, 0.60]
	var brick := Color("#77503c")
	var row_height := STORY_HEIGHT / ROWS
	var left := -width / 2.0
	for row in ROWS:
		var span: float = width * EDGE[row]
		var y := (row + 0.5) * row_height
		block(root, Vector3(left + span / 2.0, y, 0), Vector3(span, row_height, 0.21), Color("#74665a"), true)
		var start := left
		var brick_width := maxf(0.42, span / 14.0)
		var count := ceili(span / brick_width) + 1
		for column in count:
			var end := minf(left + span, start + brick_width * (0.5 if column == 0 and row % 2 == 1 else 1.0))
			if end - start <= 0.014:
				break
			var color := brick.lightened(float((row * 7 + column * 3) % 6) * 0.035)
			block(root, Vector3((start + end) / 2.0, y, 0), Vector3(end - start - 0.012, row_height - 0.012, 0.24), color, false)
			start = end

static func add_box_shape(body: StaticBody3D, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)

static func build_flight(root: StaticBody3D, from: Vector3, to: Vector3, steps: int) -> void:
	var run := Vector3(to.x - from.x, 0, to.z - from.z)
	var direction := run.normalized()
	var slope := to - from
	var flight := StaticBody3D.new()
	var width := STAIR_WIDTH
	var along := slope.normalized()
	var across := Vector3.UP.cross(along).normalized()
	flight.basis = Basis(across, along.cross(across), along)
	flight.position = (from + to) / 2.0 - flight.basis.y * 0.09
	var dimensions := Vector3(width, 0.18, slope.length())
	block(flight, Vector3.ZERO, dimensions, Color("#79736c"), true, true)
	root.add_child(flight)
	for step_index in steps:
		var step_depth := run.length() / steps
		var height := slope.y / steps
		var step := Node3D.new()
		step.rotation.y = atan2(direction.x, direction.z)
		step.position = from + direction * ((step_index + 0.5) * step_depth)
		var tread := BoxMesh.new()
		tread.size = Vector3(width, height + 0.05, step_depth)
		display(step, tread, Vector3(0, (step_index + 0.5) * height, 0), Color("#968674").darkened(0.10 * (step_index % 2)), true)
		root.add_child(step)

# A solid wall between two floor-plan points, from `base` up to `top`.
static func stair_wall(root: StaticBody3D, from: Vector2, to: Vector2, base: float, top: float) -> void:
	var run := to - from
	var size := Vector3(STAIR_WALL, top - base, STAIR_WALL)
	if absf(run.x) > absf(run.y):
		size.x = absf(run.x)
	else:
		size.z = absf(run.y)
	var middle := (from + to) / 2.0
	block(root, Vector3(middle.x, (base + top) / 2.0, middle.y), size, Color("#8a7260"), true, true)

# Walls on every side except the entrance at the bottom and the step-off at the top. They rise past
# the upper floor, so they also guard the stairwell opening there.
static func enclose_straight(root: StaticBody3D) -> void:
	var side := (STAIR_WIDTH + STAIR_WALL) / 2.0
	var top := STORY_HEIGHT + STAIR_GUARD
	for sign_value in [-1.0, 1.0]:
		stair_wall(root, Vector2(sign_value * side, 0.0), Vector2(sign_value * side, -5.0), 0.0, top)
	# closes the space under the high end
	stair_wall(root, Vector2(-side - STAIR_WALL / 2.0, -5.0 - STAIR_WALL / 2.0), Vector2(side + STAIR_WALL / 2.0, -5.0 - STAIR_WALL / 2.0), 0.0, STORY_HEIGHT - 0.2)
	# upper-floor rail above the entrance
	stair_wall(root, Vector2(-side, STAIR_WALL / 2.0), Vector2(side, STAIR_WALL / 2.0), STORY_HEIGHT, top)

static func enclose_l(root: StaticBody3D) -> void:
	var side := (STAIR_WIDTH + STAIR_WALL) / 2.0
	var top := STORY_HEIGHT + STAIR_GUARD
	var near := -3.5 + side
	var far := -3.5 - side
	stair_wall(root, Vector2(-side, 0.0), Vector2(-side, far), 0.0, top) # outer side
	stair_wall(root, Vector2(side, 0.0), Vector2(side, near), 0.0, top) # inner side, first flight
	stair_wall(root, Vector2(side, near), Vector2(3.5, near), 0.0, top) # inner side, second flight
	stair_wall(root, Vector2(-side, far), Vector2(3.5, far), 0.0, top) # outer back
	# closes the space under the high end
	stair_wall(root, Vector2(3.5 + STAIR_WALL / 2.0, far), Vector2(3.5 + STAIR_WALL / 2.0, near), 0.0, STORY_HEIGHT - 0.2)
	# upper-floor rail above the entrance
	stair_wall(root, Vector2(-side, STAIR_WALL / 2.0), Vector2(side, STAIR_WALL / 2.0), STORY_HEIGHT, top)

static func build_oak(root: StaticBody3D) -> void:
	var bark := Color("#695140")
	var leaf := Color("#456635")
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.30
	trunk.bottom_radius = 0.46
	trunk.height = 6.6
	trunk.radial_segments = 10
	display(root, trunk, Vector3(0, 3.3, 0), bark)
	var flare := CylinderMesh.new()
	flare.top_radius = 0.46
	flare.bottom_radius = 0.66
	flare.height = 0.7
	flare.radial_segments = 10
	display(root, flare, Vector3(0, 0.35, 0), bark.darkened(0.08))
	var trunk_shape := CylinderShape3D.new()
	trunk_shape.radius = 0.42
	trunk_shape.height = 6.6
	var trunk_collider := CollisionShape3D.new()
	trunk_collider.shape = trunk_shape
	trunk_collider.position = Vector3(0, 3.3, 0)
	root.add_child(trunk_collider)
	for limb in [[Vector3(0, 6.0, 0), Vector3(-1.5, 7.3, -0.6)], [Vector3(0, 6.2, 0), Vector3(1.4, 7.4, 0.5)]]:
		var branch := CylinderMesh.new()
		var span: Vector3 = limb[1] - limb[0]
		branch.top_radius = 0.09
		branch.bottom_radius = 0.18
		branch.height = span.length()
		branch.radial_segments = 6
		var piece := MeshInstance3D.new()
		piece.mesh = branch
		var surface := StandardMaterial3D.new()
		surface.albedo_color = bark
		surface.roughness = 0.92
		piece.material_override = surface
		piece.position = limb[0] + span * 0.5
		piece.basis = Basis(Quaternion(Vector3.UP, span.normalized()))
		root.add_child(piece)
	var foliage := StaticBody3D.new()
	foliage.collision_layer = LEAF_BARRIER
	foliage.collision_mask = 0
	root.add_child(foliage)
	for crown in [
		Vector3(0, 8, 0), Vector3(-2.0, 7.35, -0.8),
		Vector3(1.9, 7.55, 0.7), Vector3(0.65, 7.7, -1.55),
		Vector3(-0.4, 7.42, 1.55), Vector3(0, 8.45, -0.2),
	]:
		var sphere := SphereMesh.new()
		sphere.radius = 1.83
		sphere.height = 3.1
		sphere.radial_segments = 12
		sphere.rings = 7
		display(foliage, sphere, crown, leaf.lightened(absf(crown.x) * 0.052))
		var shape := sphere.create_trimesh_shape()
		shape.backface_collision = true
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = crown
		foliage.add_child(collider)

static func build_furniture(root: StaticBody3D, id: String) -> void:
	if FURNITURE_ASSETS.build(root,id):
		return
	var wood := Color("#625044")
	var fabric := Color("#6e574e")
	var dark := Color("#372d29")
	match id:
		"old_sofa", "old_chair":
			var width := 2.15 if id == "old_sofa" else 0.91
			block(root, Vector3(0, 0.29, 0), Vector3(width, 0.43, 0.84), dark, true)
			block(root, Vector3(0, 0.7, 0.31), Vector3(width - 0.11, 0.65, 0.21), fabric, true)
			for side in [-1.0, 1.0]:
				block(root, Vector3(side * (width / 2 - 0.09), 0.54, -0.01), Vector3(0.16, 0.34, 0.8), fabric, true)
			block(root, Vector3(-0.08, 0.54, -0.12), Vector3(width * 0.68, 0.13, 0.51), fabric.lightened(0.13), true)
			block(root, Vector3(width * 0.29, 0.505, -0.10), Vector3(0.18, 0.06, 0.22), Color("#a18b61"), false)
		"old_table", "old_dining_chair":
			var table := id == "old_table"
			var width := 1.62 if table else 0.49
			var depth := 0.82 if table else 0.48
			var head := 0.74 if table else 0.45
			block(root, Vector3(0, head, 0), Vector3(width, 0.09, depth), wood, true)
			for sign_value in [-1, 1]:
				block(root, Vector3(-width * 0.38, head / 2, sign_value * depth * 0.38), Vector3(0.08, head, 0.08), dark, true)
			block(root, Vector3(width * 0.38, head / 2, depth * 0.38), Vector3(0.08, head, 0.08), dark, true)
			if not table:
				block(root, Vector3(0, 0.69, 0.21), Vector3(0.41, 0.39, 0.08), wood, true)
		"old_bed":
			block(root, Vector3(0, 0.20, 0), Vector3(1.4, 0.27, 2.05), wood, true)
			block(root, Vector3(0, 0.58, 0.96), Vector3(1.41, 0.88, 0.11), dark, true)
			block(root, Vector3(-0.2, 0.38, -0.08), Vector3(0.94, 0.16, 1.64), Color("#8b8170"), true)
			block(root, Vector3(-0.16, 0.468, 0.12), Vector3(0.43, 0.018, 0.28), fabric, false)
		_:
			var h := 1.75 if id == "old_bookshelf" else 0.89
			var width := 0.89 if id == "old_bookshelf" else 1.1
			var body := Node3D.new()
			if id == "old_bookshelf":
				body.rotation.z = 0.07
			var furnishing := StaticBody3D.new()
			body.add_child(furnishing)
			root.add_child(body)
			block(furnishing, Vector3(0, h / 2, 0.22), Vector3(width, h, 0.08), dark, true)
			for side in [-1.0, 1.0]:
				block(furnishing, Vector3(side * width / 2, h / 2, 0), Vector3(0.10, h, 0.48), wood, true)
			for i in [0, 1, 3]:
				block(furnishing, Vector3(0, 0.04 + (h - 0.08) * i / 3.0, 0), Vector3(width, 0.07, 0.47), wood, true)
			if id != "old_bookshelf":
				block(furnishing, Vector3(0, 0.24, -0.28), Vector3(width - 0.12, 0.27, 0.18), wood.lightened(0.12), true)
				block(furnishing, Vector3(0, 0.28, -0.39), Vector3(0.23, 0.032, 0.07), dark, false)

static func build_destructible(root: StaticBody3D, id: String) -> void:
	var frame := Color("#586772")
	var tint := Color(0.48, 0.76, 0.88, 0.28)
	if id.begins_with("glass_"):
		var width := 3.6 if id in ["glass_bus_stop", "glass_storefront"] else (2.2 if id == "glass_partition" else 1.25)
		var height := 2.3 if id != "glass_cabinet" else 1.15
		var depth := 1.45 if id in ["glass_bus_stop", "glass_booth"] else (0.65 if id == "glass_cabinet" else 0.20)
		for x in [-1.0, 1.0]:
			block(root, Vector3(x * width / 2.0, height / 2.0, -depth / 2.0), Vector3(0.09, height, 0.09), frame, true)
		block(root, Vector3(0, height, -depth / 2.0), Vector3(width + 0.1, 0.10, 0.1), frame, true)
		block(root, Vector3(0, 0.12, -depth / 2.0), Vector3(width, 0.24, 0.1), frame, true)
		var panels := 3 if width > 3.0 else 1
		for i in panels:
			var x := -width / 2.0 + width * (i + 0.5) / panels
			DESTRUCT.create(root, Vector3(x, (height + 0.24) / 2.0, -depth / 2.0), Vector3(width / panels - 0.035, height - 0.24, 0.035), tint, 1, "glass", true)
		if id in ["glass_bus_stop", "glass_booth", "glass_cabinet"]:
			for side in [-1.0, 1.0]:
				block(root, Vector3(side * width / 2.0, height / 2.0, depth / 2.0), Vector3(0.09, height, 0.09), frame, true)
				DESTRUCT.create(root, Vector3(side * width / 2.0, (height + 0.24) / 2.0, 0), Vector3(0.035, height - 0.24, depth), tint, 1, "glass", true)
			block(root, Vector3(0, height + 0.06, 0), Vector3(width + 0.24, 0.12, depth + 0.24), frame, true)
		if id == "glass_bus_stop":
			block(root, Vector3(0, 0.48, -0.32), Vector3(width - 0.4, 0.12, 0.4), frame, true)
		return
	var config := {
		"break_crate": [Vector3(1.5,1.3,1.5), Color("#87674a"), 8, "wood"],
		"break_pallet": [Vector3(1.2,0.7,0.9), Color("#9a7953"), 6, "wood"],
		"break_plywood": [Vector3(2.4,1.6,0.14), Color("#a9875a"), 6, "wood"],
		"break_cardboard": [Vector3(1.1,0.9,0.9), Color("#b29465"), 2, "cardboard"],
		"break_fence": [Vector3(3.0,1.8,0.13), Color("#785d43"), 6, "wood"],
		"break_plastic": [Vector3(1.8,0.95,0.45), Color("#d87b32"), 4, "plastic"],
		"break_pot": [Vector3(0.55,0.55,0.55), Color("#a55b43"), 2, "ceramic"]
	}
	var value: Array = config[id]
	var size: Vector3 = value[0]
	DESTRUCT.create(root, Vector3(0, size.y / 2.0, 0), size, value[1], value[2], value[3])

static func build_breakable_vehicle(root: StaticBody3D, van: bool) -> void:
	var body_color := Color("#596979") if van else Color("#6f6e68")
	var length := 4.6 if van else 4.0
	var cabin_height := 1.0 if van else 0.65
	block(root, Vector3(0,0.48,0),Vector3(1.8,0.55,length),body_color,true)
	block(root, Vector3(0,0.84+cabin_height,0),Vector3(1.72,0.12,2.1),body_color,true)
	for x in [-1.0,1.0]:
		for z in [-1.0,1.0]:
			block(root,Vector3(x*0.81,0.84+cabin_height*0.5,z),Vector3(0.1,cabin_height,0.12),body_color,true)
			DESTRUCT.create(root,Vector3(x*0.92,0.32,z*1.35),Vector3(0.26,0.55,0.55),Color("#292b2d"),4,"rubber")
		DESTRUCT.create(root,Vector3(x*0.84,0.84+cabin_height*0.5,0),Vector3(0.035,cabin_height,1.9),Color(0.48,0.76,0.88,0.30),1,"glass",true)
	for z in [-1.0,1.0]:
		DESTRUCT.create(root,Vector3(0,0.84+cabin_height*0.5,z),Vector3(1.6,cabin_height,0.035),Color(0.48,0.76,0.88,0.30),1,"glass",true)
