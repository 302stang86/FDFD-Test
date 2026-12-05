extends RefCounted
# Builds a saved custom map (format version 2) into an arena or the map editor.
#
# layout = {"version": 2, "objects": [entity, ...]}
#   prop:  {"k":"prop", "id":"sedan", "x":0, "y":0 (height), "z":0, "r":0 (degrees), "s":1.0 (scale)}
#   wall:  {"k":"wall", "t":"brick_low", "p":[[x,z], ...], "y":0, "closed":false}
#   road:  {"k":"road", "w":6.0, "p":[[x,z], ...], "walk":true, "t":"asphalt"}
# Older saves (a dictionary of "x,z" cells) are converted by from_legacy().

const TERRAIN := preload("res://map_terrain.gd")
const STREET_PROPS := preload("res://street_props.gd")

const TEXTURE_PRESETS := preload("res://map_texture_presets.gd")
const IMAGE_FILL := preload("res://map_image_fill.gd")
const PONDS := STREET_PROPS.PONDS
const PARTS := STREET_PROPS.EDITOR_PARTS
const WALLS := {
	"brick_low": {"label": "Low brick wall", "h": 1.1, "t": 0.35, "color": "#8a4f3e", "cap": "#9a9a95"},
	"brick_tall": {"label": "Tall brick wall", "h": 3.0, "t": 0.35, "color": "#7e4a3a", "cap": "#8d8e8a"},
	"concrete_low": {"label": "Low concrete wall", "h": 1.1, "t": 0.3, "color": "#8d8e8a", "cap": "#6f706d"},
	"concrete_tall": {"label": "Tall concrete wall", "h": 3.0, "t": 0.3, "color": "#8d8e8a", "cap": "#6f706d"},
	"chain_link": {"label": "Chain-link fence", "h": 2.5, "t": 0.1, "color": "#9aa3a7", "cap": "#6c7478", "glass": true},
	"wood_fence": {"label": "Wood fence", "h": 1.9, "t": 0.15, "color": "#8a6a50", "cap": "#6e533d"},
	"hedge": {"label": "Hedge", "h": 1.1, "t": 0.8, "color": "#3b6b34", "cap": "#2f5a2b"},
	"jersey": {"label": "Jersey barriers", "h": 0.85, "t": 0.6, "color": "#a9a8a2", "cap": "#a9a8a2", "model": true},
	"build_wall": {"label": "Building wall", "h": PARTS.STORY_HEIGHT, "part": true, "t": 0.24},
	"build_wall_brick": {"label": "Worn brick building wall", "h": PARTS.STORY_HEIGHT, "part": true, "t": 0.24},
	"build_wall_plaster": {"label": "Weathered plaster wall", "h": PARTS.STORY_HEIGHT, "part": true, "t": 0.24},
	"build_wall_wood": {"label": "Wood panel wall", "h": PARTS.STORY_HEIGHT, "part": true, "t": 0.24},
	"build_wall_tile": {"label": "Ceramic wall", "h": PARTS.STORY_HEIGHT, "part": true, "t": 0.24},
	"build_doorway": {"label": "Open doorway", "h": PARTS.STORY_HEIGHT, "part": true, "t": 0.24},
	"build_window": {"label": "Open window wall", "h": PARTS.STORY_HEIGHT, "part": true, "t": 0.24},
	"build_window_glass": {"label": "Breakable glass window", "h": PARTS.STORY_HEIGHT, "part": true, "t": 0.24},
	"build_window_damaged": {"label": "Damaged glass window", "h": PARTS.STORY_HEIGHT, "part": true, "t": 0.24},
	"build_window_reinforced": {"label": "Reinforced glass window", "h": PARTS.STORY_HEIGHT, "part": true, "t": 0.24},
	"build_collapsed": {"label": "Partially collapsed brick", "h": PARTS.STORY_HEIGHT, "part": true, "t": 0.24},
}
const ROADS := {
	"asphalt": {"label": "Asphalt road", "color": "#3a3d40", "line": "#d9b84a", "side": "#8e8e88"},
	"dirt": {"label": "Dirt road", "color": "#6b5a42", "line": "#6b5a42", "side": "#6b5a42"},
}
const SIDEWALK := 1.6
const SIZES := [72.0, 96.0, 144.0]
const SIZE_NAMES := ["Small", "Medium", "Large"]

static func size_index(layout: Dictionary) -> int:
	var value = layout.get("size", 1)
	return clampi(int(value), 0, SIZES.size() - 1) if value is int or value is float else 1

static func border_of(layout: Dictionary) -> PackedVector2Array:
	var raw = layout.get("border", [])
	var points := PackedVector2Array()
	if not raw is Array or raw.size() > 64:
		return points
	for point in raw:
		if not point is Array or point.size() != 2:
			return PackedVector2Array()
		if not (point[0] is float or point[0] is int) or not (point[1] is float or point[1] is int):
			return PackedVector2Array()
		points.append(Vector2(point[0], point[1]))
	return points if valid_border(points, SIZES[size_index(layout)] * 0.5) else PackedVector2Array()

static func valid_border(points: PackedVector2Array, edge: float) -> bool:
	if points.size() < 3 or points.size() > 64:
		return false
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		if not a.is_finite() or absf(a.x) > edge or absf(a.y) > edge or a.distance_to(b) < 0.1:
			return false
		for j in range(i + 2, points.size()):
			if i == 0 and j == points.size() - 1:
				continue
			var c := points[j]
			var d := points[(j + 1) % points.size()]
			if Geometry2D.segment_intersects_segment(a, b, c, d) != null:
				return false
			if Geometry2D.get_closest_point_to_segment(c, a, b).distance_squared_to(c) < 0.0001 or Geometry2D.get_closest_point_to_segment(a, c, d).distance_squared_to(a) < 0.0001:
				return false
	return not Geometry2D.triangulate_polygon(points).is_empty()

# --- conversion ------------------------------------------------------------------------------

static func is_v2(layout: Dictionary) -> bool:
	return layout.has("objects")

static func from_legacy(layout: Dictionary) -> Dictionary:
	if is_v2(layout):
		return layout.duplicate(true)
	var objects := []
	for cell in layout:
		var parts := String(cell).split(",")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			continue
		var id := "crate"
		var degrees := 0.0
		var value = layout[cell]
		if value is String:
			var bits := (value as String).split(":")
			id = bits[0]
			if bits.size() > 1 and bits[1].is_valid_float():
				degrees = bits[1].to_float()
		objects.append({"k": "prop", "id": id, "x": parts[0].to_float(), "y": 0.0, "z": parts[1].to_float(), "r": degrees, "s": 1.0})
	return {"version": 2, "objects": objects}

# --- building --------------------------------------------------------------------------------

# Builds every entity under `parent`. Returns one Array of nodes per entity (same order).
func build(parent: Node3D, layout: Dictionary) -> Array:
	var objects: Array = layout.get("objects", [])
	if layout.has("terrain") and not parent.has_meta("terrain"):
		var terrain := TERRAIN.new(String(layout["terrain"]))
		terrain.recalculate(objects)
		parent.set_meta("terrain", terrain)
	var built := []
	for index in range(objects.size()):
		built.append(build_entity(parent, objects[index], objects, index))
	return built

# Builds one entity; returns the nodes it added directly to `parent`.
func build_entity(parent: Node3D, entity: Dictionary, all: Array, index: int) -> Array:
	var before := parent.get_child_count()
	var terrain = parent.get_meta("terrain", null) if parent.has_meta("terrain") else null
	if terrain != null and TERRAIN.ground_patch(entity):
		return [build_ground_patch(parent,entity,terrain)]
	if terrain != null and entity.get("k") == "prop":
		entity = entity.duplicate()
		entity["y"] = float(entity.get("y", 0)) + terrain.prop_offset(entity)
	match String(entity.get("k", "prop")):
		"prop":
			var props := STREET_PROPS.new()
			var id := String(entity.get("id", "crate"))
			if PONDS.PLANTS.has(id):
				var basis := Basis.from_euler(piece_rotation(entity)).scaled(Vector3.ONE * float(entity.get("s", 1.0)))
				var transform := Transform3D(basis, Vector3(entity["x"], entity["y"], entity["z"]))
				var plants := PONDS.planted(id, transform, all)
				plants.transform = transform
				parent.add_child(plants)
				return [plants]
			var prop := props.place(parent, id, Vector2(entity.get("x", 0.0), entity.get("z", 0.0)),
				deg_to_rad(float(entity.get("r", 0.0))), float(entity.get("y", 0.0)), float(entity.get("s", 1.0)), false, float(entity.get("length", 4.0)))
			if prop != null:
				prop.rotation = terrain.prop_rotation(entity,piece_rotation(entity)) if terrain != null else piece_rotation(entity)
				if terrain != null and String(entity.get("id")) in PARTS.WALL_IDS and absf(float(entity.get("y",0))) < 0.01:
					var centre := Vector2(entity["x"],entity["z"])
					var half := Vector2(float(entity.get("length",4.0))*float(entity.get("s",1))*0.5,0).rotated(-deg_to_rad(float(entity.get("r",0))))
					var a := centre-half
					var b := centre+half
					build_foundations(parent,{"p":[[a.x,a.y],[b.x,b.y]],"t":entity["id"]},terrain)
				if prop is STREET_PROPS.LIGHTS:
					prop.mode = int(entity.get("light_mode", 0))
					prop.set_daylight(int(parent.get_meta("daylight", 0)))
		"wall":
			build_wall(parent, entity)
			if terrain != null and absf(float(entity.get("y", 0))) < 0.01:
				build_foundations(parent, entity, terrain)
		"road":
			build_road(parent, entity, all, index)
		"slab":
			build_slab(parent, entity)
		"pond":
			parent.add_child(PONDS.build(PONDS.outline(entity), IMAGE_FILL.texture(entity.get("image_fill"))))
	var nodes := []
	for child_index in range(before, parent.get_child_count()):
		nodes.append(parent.get_child(child_index))
	if entity.get("k") not in ["prop", "pond", "road"] and not (entity.get("k") == "slab" and entity.get("t") == "fill" and terrain != null) and not piece_rotation(entity).is_zero_approx() and not nodes.is_empty():
		var origin := Vector2.ZERO
		var points := points_of(entity)
		for point in points:
			origin += point
		origin /= float(points.size())
		var pivot := Node3D.new()
		pivot.position = Vector3(origin.x, float(entity.get("y", 0.0)), origin.y)
		pivot.rotation = piece_rotation(entity)
		parent.add_child(pivot)
		for node in nodes:
			node.reparent(pivot, false)
			node.position -= pivot.position
		return [pivot]
	return nodes

static func piece_rotation(entity: Dictionary) -> Vector3:
	return Vector3(deg_to_rad(float(entity.get("pitch", 0.0))), deg_to_rad(float(entity.get("r", 0.0))),
		deg_to_rad(float(entity.get("roll", 0.0))))

static func points_of(entity: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for point in entity.get("p", []):
		out.append(Vector2(point[0], point[1]))
	return out

# Clip each terrain triangle to the decal footprint. Every resulting
# vertex lies on the same plane as the actual ground; even steep slopes
# cannot create gaps or floating rectangular plates.
func conform_ground_mesh(polygon: PackedVector2Array, terrain, offset: float, rect: Rect2, repeat_size: float, tiled: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bounds := IMAGE_FILL.bounds(polygon)
	for z in range(maxi(-TERRAIN.HALF,floori(bounds.position.y)),mini(TERRAIN.HALF,ceili(bounds.end.y))):
		for x in range(maxi(-TERRAIN.HALF,floori(bounds.position.x)),mini(TERRAIN.HALF,ceili(bounds.end.x))):
			var a:=Vector2(x,z)
			var b:=Vector2(x+1,z)
			var c:=Vector2(x,z+1)
			var d:=Vector2(x+1,z+1)
			for tri in [PackedVector2Array([a,b,c]),PackedVector2Array([b,d,c])]:
				for clipped in Geometry2D.intersect_polygons(tri,polygon):
					var indices:=Geometry2D.triangulate_polygon(clipped)
					for i in indices:
						var p:Vector2=clipped[i]
						surface.set_uv(p/repeat_size if tiled else IMAGE_FILL.uv(p,rect))
						surface.add_vertex(Vector3(p.x,terrain.surface_at(p)+offset,p.y))
	surface.generate_normals()
	return surface.commit()

func build_ground_patch(parent:Node3D,entity:Dictionary,terrain) -> Node3D:
	var root:=Node3D.new()
	root.name="TerrainPatch"
	var id:=String(entity["id"])
	var palette:=Color("#627544") if id=="grass_tile" else (Color("#8c6a4e") if id=="dirt_tile" else Color("#666970"))
	var centre:=Vector2(entity.get("x",0),entity.get("z",0))
	var scale_factor:=float(entity.get("s",1))
	var angle:=-deg_to_rad(float(entity.get("r",0)))
	var polygon:=PackedVector2Array()
	for corner in [Vector2(-2,-2),Vector2(2,-2),Vector2(2,2),Vector2(-2,2)]:
		polygon.append(centre+corner.rotated(angle)*scale_factor)
	var mesh:=MeshInstance3D.new()
	mesh.mesh=conform_ground_mesh(polygon,terrain,.025,IMAGE_FILL.bounds(polygon),1.0,false)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=palette
	mat.roughness=1.0
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mesh.material_override=mat
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mesh)
	for i in 17:
		var p:=centre+Vector2(fposmod(i*1.763,3.7)-1.85,fposmod(i*.947,3.7)-1.85).rotated(angle)*scale_factor
		var detail:=MeshInstance3D.new()
		var box:=BoxMesh.new()
		box.size=Vector3(.14+i%4*.045,.08 if id=="rubble_tile" else .016,.12+i%3*.05)*scale_factor
		detail.mesh=box
		detail.position=Vector3(p.x,terrain.surface_at(p)+.026+box.size.y*.5,p.y)
		detail.rotation.y=-angle
		var paint:=StandardMaterial3D.new()
		paint.albedo_color=palette.lightened(i%3*.075)
		detail.material_override=paint
		root.add_child(detail)
	parent.add_child(root)
	return root

func build_slab(parent: Node3D, entity: Dictionary) -> void:
	var points := PackedVector2Array(points_of(entity))
	var triangles := Geometry2D.triangulate_polygon(points)
	if triangles.is_empty():
		return
	var decal: bool = entity["t"] == "fill"
	var level := maxf(0.015, float(entity.get("y", 0.0)))
	var preset = entity.get("texture_preset")
	var has_preset := TEXTURE_PRESETS.valid(entity["t"], preset)
	var image := TEXTURE_PRESETS.texture(preset) if has_preset else IMAGE_FILL.texture(entity.get("image_fill"))
	var repeat_size := float(TEXTURE_PRESETS.PRESETS[preset][3]) if has_preset else 1.0
	var rect := IMAGE_FILL.bounds(points)
	var thickness := Vector3.UP * 0.18
	var edges := SurfaceTool.new()
	edges.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(0, triangles.size(), 3):
		var corners := PackedVector3Array()
		for j in [0, 1, 2]:
			var p := points[triangles[index + j]]
			corners.append(Vector3(p.x, level + (0.008 if decal else 0.0), p.y))
		var hull := corners.duplicate()
		for vertex in corners:
			var point := Vector2(vertex.x, vertex.z)
			surface.set_uv(point / repeat_size if has_preset else IMAGE_FILL.uv(point, rect))
			surface.add_vertex(vertex)
			hull.append(vertex - thickness)
		if decal:
			continue
		for j in [2, 1, 0]:
			edges.add_vertex(corners[j] - thickness)
		var shape := ConvexPolygonShape3D.new()
		shape.points = hull
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
	for index in range(0 if decal else points.size()):
		var a := Vector3(points[index].x, level, points[index].y)
		var next := points[(index + 1) % points.size()]
		var b := Vector3(next.x, level, next.y)
		for vertex in [a, a - thickness, b, b, a - thickness, b - thickness]:
			edges.add_vertex(vertex)
	surface.generate_normals()
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color("#515c65") if entity["t"] == "roof" else Color("#847a6d")
	if image != null:
		material.albedo_color = Color.WHITE
		material.albedo_texture = image
		material.texture_repeat = has_preset
	var mesh := MeshInstance3D.new()
	if decal and parent.has_meta("terrain"):
		mesh.mesh = conform_ground_mesh(points,parent.get_meta("terrain"),.025,rect,repeat_size,has_preset)
	else:
		mesh.mesh = surface.commit()
	if decal: mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.material_override = material if decal or image != null else PARTS.building_material(material.albedo_color)
	body.add_child(mesh)
	if not decal:
		edges.generate_normals()
		var fascia := MeshInstance3D.new()
		fascia.mesh = edges.commit()
		fascia.material_override = PARTS.building_material(material.albedo_color.darkened(0.22) if image == null else Color("#6b6964"))
		body.add_child(fascia)
	parent.add_child(body)

func solid(parent: Node3D, at: Vector3, yaw: float, size: Vector3, color: Color, alpha := 1.0, mesh_size := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	body.rotation.y = yaw
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	var display := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size if mesh_size == Vector3.ZERO else mesh_size
	display.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color, alpha)
	material.roughness = 0.95
	if alpha < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	display.material_override = material
	body.add_child(display)
	parent.add_child(body)
	return body

func build_foundations(parent: Node3D, entity: Dictionary, terrain) -> void:
	var points := points_of(entity)
	if entity.get("closed", false) and points.size() > 2:
		points.append(points[0])
	var style: Dictionary = WALLS.get(entity.get("t"), WALLS["brick_low"])
	for i in range(points.size()-1):
		var a := points[i]
		var b := points[i+1]
		var length := a.distance_to(b)
		if length < 0.05:
			continue
		var count := maxi(1, ceili(length))
		for j in count:
			var start := a.lerp(b, float(j)/count)
			var end := a.lerp(b, float(j+1)/count)
			var middle := (start+end)*0.5
			var low: float = minf(terrain.height_at(start, true), minf(terrain.height_at(end, true), terrain.height_at(middle, true)))
			if low >= -0.015:
				continue
			var depth := -low + 0.12
			solid(parent, Vector3(middle.x,-depth*0.5,middle.y), atan2(b.x-a.x,b.y-a.y), Vector3(float(style["t"])+0.04,depth,start.distance_to(end)+0.025), Color("#73716b"))

func build_wall(parent: Node3D, entity: Dictionary) -> void:
	var style: Dictionary = WALLS.get(String(entity.get("t", "brick_low")), WALLS["brick_low"])
	var points := points_of(entity)
	if bool(entity.get("closed", false)) and points.size() > 2:
		points.append(points[0])
	var base := float(entity.get("y", 0.0))
	var height: float = style["h"]
	if style.get("part", false):
		for index in range(points.size() - 1):
			var delta := points[index + 1] - points[index]
			if delta.length() < 0.25:
				continue
			var piece := PARTS.build(entity["t"], delta.length())
			var center := points[index] + delta / 2.0
			piece.position = Vector3(center.x, base, center.y)
			piece.rotation.y = atan2(-delta.y, delta.x)
			parent.add_child(piece)
		return
	var thick: float = style["t"]
	var color := Color(style["color"] as String)
	var cap := Color(style["cap"] as String)
	var glass: bool = style.get("glass", false)
	for index in range(points.size() - 1):
		var a := points[index]
		var b := points[index + 1]
		var length := a.distance_to(b)
		if length < 0.05:
			continue
		var middle := (a + b) * 0.5
		var yaw := atan2(b.x - a.x, b.y - a.y)
		if style.get("model", false):
			jersey_run(parent, a, b, base, yaw)
			continue
		var body := solid(parent, Vector3(middle.x, base + height / 2.0, middle.y), yaw, Vector3(thick, height, length + thick),
			color, 0.4 if glass else 1.0)
		if not glass:
			var wall_mesh := body.get_child(1) as MeshInstance3D
			wall_mesh.material_override = PARTS.building_material(color)
			var top := MeshInstance3D.new()
			var top_mesh := BoxMesh.new()
			top_mesh.size = Vector3(thick * 1.12, 0.07, length + thick * 1.12)
			top.mesh = top_mesh
			var top_material := StandardMaterial3D.new()
			top_material.albedo_color = cap
			top.material_override = top_material
			top.position.y = height / 2.0 + 0.03
			body.add_child(top)
	# a post at every vertex so corners and T-joints close up cleanly
	if not style.get("model", false):
		for point in points:
			solid(parent, Vector3(point.x, base + height / 2.0 + 0.02, point.y), 0.0,
				Vector3(thick * 1.1, height + 0.04, thick * 1.1), cap if glass else color.darkened(0.08))
	mark_run(parent, points, thick * 0.5 + 0.9)

func jersey_run(parent: Node3D, a: Vector2, b: Vector2, base: float, yaw: float) -> void:
	var length := a.distance_to(b)
	var pieces := maxi(1, int(round(length / 2.5)))
	var piece := length / pieces
	var scene := STREET_PROPS.new().scene_for("jersey_barrier")
	for index in range(pieces):
		var centre := a.lerp(b, (index + 0.5) / pieces)
		var body := StaticBody3D.new()
		body.position = Vector3(centre.x, base, centre.y)
		body.rotation.y = yaw
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.6, 0.85, piece)
		collider.shape = shape
		collider.position.y = 0.425
		body.add_child(collider)
		if scene != null:
			var model := scene.instantiate() as Node3D
			model.scale = Vector3(1, 1, piece / 2.5)
			body.add_child(model)
		parent.add_child(body)

# Invisible markers every few metres so grass, dirt and rubble stay off walls and roads.
func mark_run(parent: Node3D, points: Array[Vector2], radius: float) -> void:
	for index in range(points.size() - 1):
		var a := points[index]
		var b := points[index + 1]
		var steps := maxi(1, int(a.distance_to(b) / 2.0))
		for step in range(steps + 1):
			var at := a.lerp(b, float(step) / steps)
			var marker := Node3D.new()
			marker.position = Vector3(at.x, 0, at.y)
			marker.set_meta("keep_radius", radius)
			marker.add_to_group("keep_out")
			parent.add_child(marker)

# --- roads -----------------------------------------------------------------------------------

func build_road(parent: Node3D, entity: Dictionary, all: Array, index: int) -> void:
	var style: Dictionary = ROADS.get(String(entity.get("t", "asphalt")), ROADS["asphalt"])
	var width := float(entity.get("w", 6.0))
	var points := points_of(entity)
	if points.size() < 2:
		return
	var level := 0.02 + float(index % 6) * 0.0012
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	var curbs := SurfaceTool.new()
	curbs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in range(points.size() - 1):
		strip(surface, points[segment], points[segment + 1], width, level)
		if entity.get("walk", true):
			strip(curbs, points[segment], points[segment + 1], width + SIDEWALK * 2.0, 0.013)
	for joint in range(1, points.size() - 1): # fill the wedge on the outside of every bend
		disc(surface, points[joint], width * 0.5, level)
		if entity.get("walk", true):
			disc(curbs, points[joint], width * 0.5 + SIDEWALK, 0.013)
	if String(entity.get("t", "asphalt")) == "asphalt":
		for segment in range(points.size() - 1):
			markings(paint, points, segment, width, level + 0.006, all, index)
		for junction in junction_crosswalks(points, width, all, index):
			crosswalk(paint, junction[0], junction[1], width, level + 0.006)
	var root := Node3D.new()
	root.name = "Road"
	parent.add_child(root)
	root.add_child(road_mesh(curbs, Color(style["side"] as String), parent))
	root.add_child(road_mesh(surface, Color(style["color"] as String), parent))
	root.add_child(road_mesh(paint, Color("#e8e6df"), parent))
	mark_run(root, points, width * 0.5 + (SIDEWALK if entity.get("walk", true) else 0.0) + 0.4)

func road_mesh(tool: SurfaceTool, color: Color, _parent: Node3D) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := tool.commit()
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance

func drape_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, terrain, depth := 0) -> void:
	var ab := a.distance_squared_to(b)
	var bc := b.distance_squared_to(c)
	var ca := c.distance_squared_to(a)
	if maxf(ab,maxf(bc,ca)) > 2.25 and depth < 15:
		if ab >= bc and ab >= ca:
			var m := (a+b)*0.5
			drape_triangle(surface,a,m,c,terrain,depth+1)
			drape_triangle(surface,m,b,c,terrain,depth+1)
		elif bc >= ca:
			var m := (b+c)*0.5
			drape_triangle(surface,a,b,m,terrain,depth+1)
			drape_triangle(surface,a,m,c,terrain,depth+1)
		else:
			var m := (c+a)*0.5
			drape_triangle(surface,a,b,m,terrain,depth+1)
			drape_triangle(surface,m,b,c,terrain,depth+1)
		return
	for p in [a,b,c]:
		surface.set_normal(Vector3.UP)
		surface.add_vertex(p+Vector3.UP*terrain.height_at(Vector2(p.x,p.z)))

func quad(tool: SurfaceTool, corners: Array, level: float) -> void:
	for tri in [[0, 1, 2], [0, 2, 3]]:
		for corner_index in tri:
			var corner: Vector2 = corners[corner_index]
			tool.set_normal(Vector3.UP)
			tool.add_vertex(Vector3(corner.x, level, corner.y))

func strip(tool: SurfaceTool, a: Vector2, b: Vector2, width: float, level: float) -> void:
	var direction := (b - a).normalized()
	var side := Vector2(-direction.y, direction.x) * width * 0.5
	quad(tool, [a - side, b - side, b + side, a + side], level)

func disc(tool: SurfaceTool, centre: Vector2, radius: float, level: float) -> void:
	var count := 20
	for step in range(count):
		var first := centre + Vector2.from_angle(TAU * step / count) * radius
		var second := centre + Vector2.from_angle(TAU * (step + 1) / count) * radius
		for corner in [centre, second, first]:
			tool.set_normal(Vector3.UP)
			tool.add_vertex(Vector3(corner.x, level, corner.y))

func distance_to_other_roads(point: Vector2, all: Array, index: int, extra := 0.0) -> bool:
	for other_index in range(all.size()):
		var other: Dictionary = all[other_index]
		if other_index == index or other.get("k", "") != "road":
			continue
		var other_points := points_of(other)
		var reach := float(other.get("w", 6.0)) * 0.5 + extra
		for segment in range(other_points.size() - 1):
			var closest := Geometry2D.get_closest_point_to_segment(point, other_points[segment], other_points[segment + 1])
			if closest.distance_to(point) < reach:
				return true
	return false

func markings(tool: SurfaceTool, points: Array[Vector2], segment: int, width: float, level: float, all: Array, index: int) -> void:
	var a := points[segment]
	var b := points[segment + 1]
	var length := a.distance_to(b)
	var direction := (b - a) / maxf(length, 0.001)
	var side := Vector2(-direction.y, direction.x)
	var distance := 1.0
	while distance < length - 1.0:
		var start := a + direction * distance
		var finish := a + direction * minf(distance + 2.0, length - 0.5)
		if not distance_to_other_roads(start, all, index, 0.8) and not distance_to_other_roads(finish, all, index, 0.8):
			quad(tool, [start - side * 0.07, finish - side * 0.07, finish + side * 0.07, start + side * 0.07], level)
		distance += 4.5
	if width >= 7.0: # wider roads get white edge lines
		for sign_value in [-1.0, 1.0]:
			var edge_offset: Vector2 = side * (width * 0.5 - 0.35) * sign_value
			if length > 1.0:
				quad(tool, [a + edge_offset - side * 0.05, b + edge_offset - side * 0.05, b + edge_offset + side * 0.05, a + edge_offset + side * 0.05], level)

# Crosswalk positions: where this road meets or crosses another road, one on each approach.
func junction_crosswalks(points: Array[Vector2], width: float, all: Array, index: int) -> Array:
	var found := []
	for segment in range(points.size() - 1):
		var a := points[segment]
		var b := points[segment + 1]
		var length := a.distance_to(b)
		if length < 0.5:
			continue
		var direction := (b - a) / length
		for other_index in range(all.size()):
			var other: Dictionary = all[other_index]
			if other_index == index or other.get("k", "") != "road":
				continue
			var other_points := points_of(other)
			var other_half := float(other.get("w", 6.0)) * 0.5
			for other_segment in range(other_points.size() - 1):
				var hit = Geometry2D.segment_intersects_segment(a, b, other_points[other_segment], other_points[other_segment + 1])
				if hit == null:
					for end_point in [a, b]:
						var closest := Geometry2D.get_closest_point_to_segment(end_point, other_points[other_segment], other_points[other_segment + 1])
						if closest.distance_to(end_point) < 0.4:
							hit = closest
							break
				if hit == null:
					continue
				var along: float = (hit - a).dot(direction)
				for sign_value in [-1.0, 1.0]:
					var spot: float = along + sign_value * (other_half + SIDEWALK * 0.5 + 1.4)
					if spot > 0.6 and spot < length - 0.6:
						found.append([a + direction * spot, direction])
	return found

func crosswalk(tool: SurfaceTool, centre: Vector2, direction: Vector2, width: float, level: float) -> void:
	var side := Vector2(-direction.y, direction.x)
	var count := int((width - 0.6) / 0.9)
	for step in range(count):
		var offset := (step - (count - 1) / 2.0) * 0.9
		var middle: Vector2 = centre + side * offset
		quad(tool, [middle - direction * 1.2 - side * 0.22, middle + direction * 1.2 - side * 0.22,
			middle + direction * 1.2 + side * 0.22, middle - direction * 1.2 + side * 0.22], level)

static func valid_published(layout: Dictionary) -> bool:
	if layout.has("terrain") and not TERRAIN.valid_encoded(layout["terrain"]):
		return false
	if layout.get("version") != 2 or not layout.get("objects") is Array or layout["objects"].size() > 650:
		return false
	var outline = layout.get("border", [])
	if not outline is Array or (not outline.is_empty() and border_of(layout).is_empty()):
		return false
	var props := STREET_PROPS.catalog() + STREET_PROPS.EDITOR_PARTS.LABELS.keys()
	var total_points := 0
	var flags := {}
	for item in layout["objects"]:
		if not item is Dictionary:
			return false
		if item.get("k") == "prop" and STREET_PROPS.FLAG_PROPS.LABELS.has(item.get("id")):
			if flags.has(item["id"]):
				return false
			flags[item["id"]] = true
		for angle in ["pitch", "roll"]:
			if not bounded_number(item.get(angle, 0), 89.0):
				return false
		match item.get("k"):
			"prop":
				if not props.has(item.get("id")):
					return false
				for key in ["x", "y", "z", "r", "s"]:
					if not bounded_number(item.get(key), 720.0):
						return false
				if item["s"] < 0.05 or item["s"] > 8:
					return false
				if item.has("length") and (not bounded_number(item["length"], 24.0) or item["length"] < 0.5):
					return false
				var light_mode = item.get("light_mode", 0)
				if not bounded_number(light_mode, 2.0) or float(light_mode) < 0.0 or float(light_mode) != floorf(float(light_mode)):
					return false
			"wall", "road", "slab", "pond":
				var kind: String = item["k"]
				var styles := WALLS if kind == "wall" else ROADS
				if not item.get("p") is Array or item["p"].size() < 2:
					return false
				if kind not in ["slab", "pond"] and not styles.has(item.get("t")):
					return false
				total_points += item["p"].size()
				if total_points > 1200:
					return false
				for point in item["p"]:
					if not point is Array or point.size() != 2 or not bounded_number(point[0], 144.0) or not bounded_number(point[1], 144.0):
						return false
				if kind in ["slab", "pond"] and not valid_border(PackedVector2Array(points_of(item)), 144.0):
					return false
				if item.has("texture_preset") and (kind != "slab" or not TEXTURE_PRESETS.valid(item.get("t"), item["texture_preset"])):
					return false
				if item.has("image_fill") and (kind not in ["slab", "pond"] or IMAGE_FILL.png_bytes(item["image_fill"]).is_empty()):
					return false
				if kind == "slab" and item.get("t") not in ["floor", "roof", "fill"]:
					return false
				if kind != "road" and not bounded_number(item.get("y", 0), 144.0):
					return false
				if kind == "road" and (not bounded_number(item.get("w"), 24.0) or item["w"] < 1.0):
					return false
			_:
				return false
	return true

static func bounded_number(value: Variant, limit: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and absf(float(value)) <= limit
