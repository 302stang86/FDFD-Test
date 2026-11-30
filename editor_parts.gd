extends RefCounted

const STORY_HEIGHT := 2.5
const STORY_COUNT := 4
const WINDOW_BARRIER := 1 << 19
const WALL_IDS := ["build_wall", "build_doorway", "build_window", "build_collapsed"]

const LABELS := {
	"grass_tile": "Grass patch (4 × 4 m)", "dirt_tile": "Dirt patch (4 × 4 m)",
	"rubble_tile": "Rubble patch (4 × 4 m)",
	"tree_sapling": "Small sapling", "tree_birch": "Birch", "tree_maple": "Maple",
	"tree_pine": "Tall pine", "tree_oak": "Large oak",
	"build_wall": "Wall (4 m)", "build_doorway": "Open doorway wall (4 m)",
	"build_window": "Open window wall", "build_collapsed": "Partially collapsed brick wall",
	"build_straight_stairs": "Straight stairs (one story)", "build_l_stairs": "L-shaped stairs (one story)",
	"build_ramp": "Ramp (one story)",
	"build_floor": "Floor panel (4 × 4 m)", "build_roof": "Flat roof panel (4 × 4 m)",
}

static func build(id: String, width := 4.0) -> Node3D:
	var root := StaticBody3D.new()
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
			block(root, Vector3(0, STORY_HEIGHT / 2, 0), Vector3(width, STORY_HEIGHT, 0.24), Color("#947a66"), true)
		"build_doorway", "build_window":
			build_open_wall(root, id, width)
		"build_collapsed":
			build_collapsed_wall(root, width)
		"build_straight_stairs":
			build_flight(root, Vector3.ZERO, Vector3(0, STORY_HEIGHT, -5.0), 14)
		"build_l_stairs":
			var half := STORY_HEIGHT / 2
			build_flight(root, Vector3.ZERO, Vector3(0, half, -2.8), 7)
			block(root, Vector3(0, half - 0.09, -3.5), Vector3(1.4, 0.18, 1.4), Color("#847a6d"), true)
			build_flight(root, Vector3(0.7, half, -3.5), Vector3(3.5, STORY_HEIGHT, -3.5), 7)
		"build_ramp":
			build_flight(root, Vector3.ZERO, Vector3(0, STORY_HEIGHT, -5.0), 0)
		"build_floor":
			block(root, Vector3(0, 0.09, 0), Vector3(4, 0.18, 4), Color("#847a6d"), true)
		"build_roof":
			block(root, Vector3(0, 0.12, 0), Vector3(4, 0.24, 4), Color("#515c65"), true)
		_:
			var size := {"tree_sapling": 1.5, "tree_birch": 2.8, "tree_maple": 3.4, "tree_pine": 4.6, "tree_oak": 5.4}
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

static func block(root: StaticBody3D, point: Vector3, size: Vector3, color: Color, solid: bool) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	display(root, mesh, point, color)
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		var collider := CollisionShape3D.new()
		collider.position = point
		collider.shape = shape
		root.add_child(collider)

static func display(root: Node3D, mesh: Mesh, point: Vector3, color: Color) -> void:
	var piece := MeshInstance3D.new()
	piece.position = point
	piece.mesh = mesh
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	surface.roughness = 0.92
	piece.material_override = surface
	root.add_child(piece)

static func build_open_wall(root: StaticBody3D, id: String, width: float) -> void:
	var is_window := id == "build_window"
	var opening := minf(width * 0.64, 1.65 if is_window else 1.48)
	var sill := 0.95 if is_window else 0.0
	var head := 1.95 if is_window else 2.10
	var side := (width - opening) / 2.0
	var color := Color("#947a66")
	for sign_value in [-1.0, 1.0]:
		block(root, Vector3(sign_value * (width - side) / 2.0, STORY_HEIGHT / 2, 0), Vector3(side, STORY_HEIGHT, 0.24), color, true)
	block(root, Vector3(0, (STORY_HEIGHT + head) / 2, 0), Vector3(opening, STORY_HEIGHT - head, 0.24), color, true)
	if is_window:
		block(root, Vector3(0, sill / 2, 0), Vector3(opening, sill, 0.24), color, true)
		var barrier := StaticBody3D.new()
		barrier.collision_layer = WINDOW_BARRIER
		barrier.collision_mask = 0
		barrier.position.y = (sill + head) / 2
		add_box_shape(barrier, Vector3(opening + 0.02, head - sill + 0.02, 0.24))
		root.add_child(barrier)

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
	var width := 1.4
	var along := slope.normalized()
	var across := Vector3.UP.cross(along).normalized()
	flight.basis = Basis(across, along.cross(across), along)
	flight.position = (from + to) / 2.0 - flight.basis.y * 0.09
	var dimensions := Vector3(width, 0.18, slope.length())
	block(flight, Vector3.ZERO, dimensions, Color("#79736c"), true)
	root.add_child(flight)
	for step_index in steps:
		var step_depth := run.length() / steps
		var height := slope.y / steps
		var step := Node3D.new()
		step.rotation.y = atan2(direction.x, direction.z)
		step.position = from + direction * ((step_index + 0.5) * step_depth)
		var tread := BoxMesh.new()
		tread.size = Vector3(width, height + 0.05, step_depth)
		display(step, tread, Vector3(0, (step_index + 0.5) * height, 0), Color("#968674"))
		root.add_child(step)
