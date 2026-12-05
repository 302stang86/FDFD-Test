extends RefCounted
# Flatten the CC0 furniture scenes into static visual and collision children.
# Never instantiate their original RigidBody3D physics in a match.
const MODELS := {
	"old_bed": ["bed_2",Vector3(1.4,1.02,2.05),true],
	"old_dining_chair": ["chair_2",Vector3(.49,.885,.48),false],
	"old_table": ["table_2",Vector3(1.62,.785,.82),false],
	"old_bookshelf": ["shelf_2",Vector3(.98,1.75,.56),false],
	"old_cabinet": ["cabinet_5",Vector3(1.2,.89,.56),false],
	"old_dresser": ["desk_drawers_1",Vector3(1.2,.89,.56),false],
	"wood_desk": ["desk_1",Vector3(1.6,.8,.7),false],
	"wood_bench": ["bench_1",Vector3(1.65,.65,.55),false],
	"wood_tall_cabinet": ["cabinet_1",Vector3(1.15,2,.66),false],
	"wood_shelf": ["shelf_4",Vector3(1.2,1.6,.5),false],
}
# Retain imported scenes for this session. Godot converts legacy mesh surfaces on
# first load; retaining the resource avoids repeating that conversion per prop.
static var scene_cache: Dictionary = {}
static func build(root: StaticBody3D,id: String) -> bool:
	if not MODELS.has(id): return false
	var spec: Array = MODELS[id]
	if not scene_cache.has(id):
		scene_cache[id] = load("res://assets/Furnitures/Scenes/furniture/furniture_%s.tscn" % spec[0])
	var scene := scene_cache[id] as PackedScene
	if scene == null: return false
	var source := scene.instantiate()
	var meshes := source.find_children("*","MeshInstance3D",true,false)
	if source is MeshInstance3D: meshes.push_front(source)
	var bounds := AABB()
	var visual := Node3D.new()
	var rotation := Basis(Vector3.UP,PI/2.0) if spec[2] else Basis.IDENTITY
	var first := true
	for node in meshes:
		var mesh := node as MeshInstance3D
		if mesh.mesh == null: continue
		var copied := MeshInstance3D.new()
		copied.mesh = mesh.mesh
		for i in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(i)
			if material != null: copied.set_surface_override_material(i,material)
		copied.transform = Transform3D(rotation,Vector3.ZERO) * local_transform(mesh,source)
		visual.add_child(copied)
		var b := copied.transform * copied.get_aabb()
		bounds = b if first else bounds.merge(b)
		first=false
	if first:
		source.free();visual.free();return false
	var target: Vector3 = spec[1]
	var factor := target / bounds.size
	var fit := Transform3D(Basis.from_scale(factor),-Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)*factor)
	visual.transform=fit
	root.add_child(visual)
	# transform the source collision boxes to the exact normalized visual footprint.
	for c in source.find_children("*","CollisionShape3D",true,false):
		if c.shape == null: continue
		var collision := CollisionShape3D.new()
		var transform:=fit*Transform3D(rotation,Vector3.ZERO)*local_transform(c,source)
		if c.shape is BoxShape3D:
			var box:=BoxShape3D.new()
			box.size=c.shape.size*transform.basis.get_scale().abs()
			collision.shape=box
			transform.basis=transform.basis.orthonormalized()
		else:
			collision.shape=c.shape
		collision.transform=transform
		root.add_child(collision)
	source.free()
	if root.find_children("*","CollisionShape3D",true,false).is_empty():
		var c:=CollisionShape3D.new()
		var box:=BoxShape3D.new()
		box.size=target;c.shape=box;c.position.y=target.y/2;root.add_child(c)
	return true
static func local_transform(node: Node3D,source: Node) -> Transform3D:
	var t:=node.transform
	var parent:=node.get_parent()
	while parent != null and parent != source:
		if parent is Node3D:t=parent.transform*t
		parent=parent.get_parent()
	if node != source and source is Node3D:t=source.transform*t
	return t
