extends RefCounted
# Imported models for map objects: detailed trees, breakable vehicles and the warehouse kit.
# Sources are listed in assets/models/upgrades/CREDITS.md.

const DESTRUCT := preload("res://destructible_prop.gd")
const ROOT := "res://assets/models/upgrades/"
const TREE_HEIGHTS := {"tree_sapling": 2.7, "tree_birch": 4.8, "tree_maple": 6.2, "tree_oak": 10.0}

const WAREHOUSE_LABELS := {
	"wh_wall": "Warehouse wall (10 m)", "wh_wall_green": "Warehouse wall, green stripe (10 m)",
	"wh_wall_short": "Warehouse wall (2.5 m)", "wh_doorway": "Warehouse doorway", "wh_window": "Warehouse window • breakable glass",
	"wh_bay_frame": "Loading bay opening", "wh_bay_door": "Closed roll-up bay door", "wh_door": "Warehouse door panel",
	"wh_column": "Warehouse column", "wh_girder": "Overhead girder", "wh_floor": "Warehouse floor slab",
	"wh_shelf": "Warehouse shelving", "wh_light": "Hanging warehouse light",
	"wh_box1": "Cardboard box A", "wh_box2": "Cardboard box B", "wh_box3": "Cardboard box C", "wh_box4": "Cardboard box D",
	"wh_box5": "Cardboard box E", "wh_box6": "Cardboard box F", "wh_box7": "Cardboard box G",
}

static var scenes := {}

static func model(path: String) -> Node3D:
	if not scenes.has(path):
		scenes[path] = load(ROOT + path + ".glb") as PackedScene
	return (scenes[path] as PackedScene).instantiate() as Node3D

static func meshes_of(node: Node) -> Array:
	var found := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		found.push_front(node)
	return found

# Transform of `node` relative to `root`, usable before either is inside the scene tree.
static func relative(node: Node3D, root: Node) -> Transform3D:
	var result := node.transform
	var parent := node.get_parent()
	while parent != root and parent != null:
		if parent is Node3D:
			result = parent.transform * result
		parent = parent.get_parent()
	return result

static func add_box(body: Node3D, center: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = center
	body.add_child(collider)

static func tree(root: StaticBody3D, id: String) -> void:
	var visual := model("trees/" + id.trim_prefix("tree_"))
	visual.scale = Vector3.ONE * float(TREE_HEIGHTS[id])
	root.add_child(visual)

# A destructible piece that keeps the imported mesh instead of the default box.
static func breakable_mesh(parent: Node3D, source: MeshInstance3D, transform: Transform3D, hits: int, kind: String, glass: bool) -> void:
	var bounds: AABB = transform * source.get_aabb()
	var size := bounds.size.max(Vector3.ONE * 0.04)
	var prop = DESTRUCT.create(parent, bounds.get_center(), size, Color.WHITE, hits, kind, glass)
	var visual: MeshInstance3D = prop.visual
	visual.mesh = source.mesh
	visual.transform = Transform3D(Basis.IDENTITY, -bounds.get_center()) * transform
	var material := source.get_active_material(0) as StandardMaterial3D
	if material != null:
		var own := material.duplicate() as StandardMaterial3D
		if glass:
			own.cull_mode = BaseMaterial3D.CULL_DISABLED
		prop.surface = own
		prop.original_color = own.albedo_color
		visual.material_override = own

static func vehicle(root: StaticBody3D, pickup: bool) -> void:
	root.set_meta("impact_material", "metal")
	var source := model("cars/pickup" if pickup else "cars/car")
	var glass := AABB()
	var body_bounds := AABB()
	var has_glass := false
	var has_body := false
	for node in meshes_of(source):
		var mesh := node as MeshInstance3D
		var transform := relative(mesh, source)
		var bounds: AABB = transform * mesh.get_aabb()
		var label := String(mesh.name)
		if label.begins_with("Glass"):
			breakable_mesh(root, mesh, transform, 1, "glass", true)
			glass = bounds if not has_glass else glass.merge(bounds)
			has_glass = true
		elif label.begins_with("Tire"):
			breakable_mesh(root, mesh, transform, 4, "rubber", false)
		else:
			var copy := MeshInstance3D.new()
			copy.mesh = mesh.mesh
			copy.transform = transform
			root.add_child(copy)
			if mesh.get_aabb().get_longest_axis_size() > 2.0:
				body_bounds = bounds if not has_body else body_bounds.merge(bounds)
				has_body = true
	source.free()
	# Solid lower body, roof and corner posts leave the windows open to paint once broken.
	var floor_height := 0.38
	var waist := glass.position.y
	var width := body_bounds.size.x * 0.9
	add_box(root, Vector3(0, (floor_height + waist) * 0.5, body_bounds.get_center().z), Vector3(width, waist - floor_height, body_bounds.size.z * 0.96))
	var roof := glass.end.y
	add_box(root, Vector3(0, roof + 0.05, glass.get_center().z), Vector3(glass.size.x * 0.82, 0.1, glass.size.z * 0.62))
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			add_box(root, Vector3(x * glass.size.x * 0.40, (waist + roof) * 0.5, glass.get_center().z + z * glass.size.z * 0.30), Vector3(0.09, roof - waist, 0.1))

static func warehouse(root: StaticBody3D, id: String) -> void:
	var file := id.trim_prefix("wh_")
	if file == "doorway":
		file = "doorframe"
	root.set_meta("impact_material", "cardboard" if file.begins_with("box") else ("wood" if file == "shelf" else ("brick" if file in ["wall", "wall_green", "wall_short", "doorframe", "window"] else "concrete" if file in ["column", "floor"] else "metal")))
	var visual := model("warehouse/" + file)
	var lift := 0.0
	if file == "girder":
		lift = 2.5
	elif file == "light":
		lift = 2.3
	visual.position.y = lift
	root.add_child(visual)
	var bounds := AABB()
	var first := true
	for node in meshes_of(visual):
		var mesh := node as MeshInstance3D
		var transform := visual.transform * relative(mesh, visual)
		var area: AABB = transform * mesh.get_aabb()
		bounds = area if first else bounds.merge(area)
		first = false
	if file in ["doorframe", "window", "bay_frame", "column", "girder", "shelf"]:
		# Openings and shelf gaps need the real shape, so bots and paint pass through them.
		for node in meshes_of(visual):
			var mesh := node as MeshInstance3D
			var transform := visual.transform * relative(mesh, visual)
			var faces := PackedVector3Array()
			var panes := PackedVector3Array()
			for surface in mesh.mesh.get_surface_count():
				var arrays := mesh.mesh.surface_get_arrays(surface)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var material := mesh.get_active_material(surface)
				var is_glass := material != null and material.resource_name == "Glass"
				for index in indices:
					if is_glass:
						panes.append(transform * points[index])
					else:
						faces.append(transform * points[index])
			if not faces.is_empty():
				var shape := ConcavePolygonShape3D.new()
				shape.set_faces(faces)
				shape.backface_collision = true
				var collider := CollisionShape3D.new()
				collider.shape = shape
				root.add_child(collider)
			if not panes.is_empty():
				split_glass(root, mesh, transform)
	elif file != "light":
		add_box(root, bounds.get_center(), bounds.size)
	if file == "light":
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, lift - 0.15, 0)
		lamp.omni_range = 7.0
		lamp.light_energy = 0.8
		lamp.light_color = Color("#fff1d8")
		root.add_child(lamp)

# Moves the glass surface of a window into its own breakable pane.
static func split_glass(root: StaticBody3D, source: MeshInstance3D, transform: Transform3D) -> void:
	var solid := ArrayMesh.new()
	var pane := ArrayMesh.new()
	var pane_material: Material
	for surface in source.mesh.get_surface_count():
		var material := source.get_active_material(surface)
		var is_glass := material != null and material.resource_name == "Glass"
		var target := pane if is_glass else solid
		target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.mesh.surface_get_arrays(surface))
		target.surface_set_material(target.get_surface_count() - 1, material)
		if is_glass:
			pane_material = material
	if pane.get_surface_count() == 0:
		return
	source.mesh = solid
	var holder := MeshInstance3D.new()
	holder.mesh = pane
	holder.material_override = pane_material
	breakable_mesh(root, holder, transform, 1, "glass", true)
	holder.free()
