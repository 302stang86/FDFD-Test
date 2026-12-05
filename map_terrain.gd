extends RefCounted
# Fixed world-coordinate grid preserves sculpting across changes in map size.
const LIMIT := preload("res://editor_parts.gd").STORY_HEIGHT * 0.5
const HALF := 72
const SIDE := 145
const COUNT := SIDE * SIDE
var raw := PackedByteArray()
var heights := PackedFloat32Array()
var locked := PackedByteArray()

func _init(encoded: String = "") -> void:
	raw = Marshalls.base64_to_raw(encoded) if not encoded.is_empty() else PackedByteArray()
	if raw.size() != COUNT or not valid_encoded(encoded):
		raw.resize(COUNT)
		raw.fill(125)
	heights.resize(COUNT)
	locked.resize(COUNT)
	recalculate([])

static func valid_encoded(value: Variant) -> bool:
	if not value is String or value.length() > 28036:
		return false
	if value.is_empty():
		return true
	var bytes := Marshalls.base64_to_raw(value)
	if bytes.size() != COUNT:
		return false
	for byte in bytes:
		if byte > 250:
			return false
	return true

func encode() -> String:
	return Marshalls.raw_to_base64(raw)

func index(x: int, z: int) -> int:
	return (z + HALF) * SIDE + x + HALF

func recalculate(entities: Array) -> void:
	locked.fill(0)
	for i in COUNT:
		heights[i] = (float(raw[i]) - 125.0) * 0.01
	for entity in entities:
		if entity.get("k") == "road":
			lock_road(entity)
			continue
		var is_floor: bool = entity.get("k") == "slab" and entity.get("t") == "floor" and absf(float(entity.get("y", 0))) < 0.01
		var is_panel: bool = entity.get("k") == "prop" and entity.get("id") == "build_floor" and absf(float(entity.get("y",0))) < 0.01
		var is_pond: bool = entity.get("k") == "pond"
		if not is_floor and not is_pond and not is_panel:
			continue
		var polygon := PackedVector2Array()
		for p in entity.get("p", []):
			polygon.append(Vector2(p[0], p[1]))
		if is_panel:
			var centre := Vector2(entity.get("x",0),entity.get("z",0))
			var angle := -deg_to_rad(float(entity.get("r",0)))
			for corner in [Vector2(-2,-2),Vector2(2,-2),Vector2(2,2),Vector2(-2,2)]:
				polygon.append(centre+corner.rotated(angle)*float(entity.get("s",1)))
		if polygon.size() < 3:
			continue
		var bounds := Rect2(polygon[0], Vector2.ZERO)
		for p in polygon:
			bounds = bounds.expand(p)
		for z in range(maxi(-HALF, floori(bounds.position.y)), mini(HALF, ceili(bounds.end.y)) + 1):
			for x in range(maxi(-HALF, floori(bounds.position.x)), mini(HALF, ceili(bounds.end.x)) + 1):
				var point := Vector2(x,z)
				var inside := Geometry2D.is_point_in_polygon(point, polygon)
				# Cover the entire footprint, including fractional grid corners.
				if not inside:
					for j in polygon.size():
						if Geometry2D.get_closest_point_to_segment(point,polygon[j],polygon[(j+1)%polygon.size()]).distance_to(point) < 0.71:
							inside = true
							break
				if inside:
					var i := index(x, z)
					locked[i] = 1
					heights[i] = 0.0

# Roads, including optional sidewalks and bend/intersection joins, sit at
# story-one ground level. Preserve raw sculpt heights for undo/deletion.
func lock_road(entity: Dictionary) -> void:
	var points: Array = entity.get("p", [])
	# A road point can belong to any of the neighboring terrain triangles;
	# lock every possible supporting grid vertex, not only its centerline.
	var reach := float(entity.get("w",6.0))*0.5 + (1.6 if entity.get("walk",true) else 0.0) + sqrt(2.0)
	for j in range(points.size()-1):
		var a := Vector2(points[j][0],points[j][1])
		var b := Vector2(points[j+1][0],points[j+1][1])
		if a.distance_squared_to(b)<0.000001:continue
		for z in range(maxi(-HALF,floori(minf(a.y,b.y)-reach)),mini(HALF,ceili(maxf(a.y,b.y)+reach))+1):
			for x in range(maxi(-HALF,floori(minf(a.x,b.x)-reach)),mini(HALF,ceili(maxf(a.x,b.x)+reach))+1):
				var p := Vector2(x,z)
				if Geometry2D.get_closest_point_to_segment(p,a,b).distance_squared_to(p)<=reach*reach:
					var i := index(x,z)
					locked[i]=1
					heights[i]=0.0

# Exact height of the rendered triangular terrain, rather than the bilinear
# height used for prop offsets. Ground decals must share the terrain triangles.
func surface_at(p: Vector2) -> float:
	var q := p.clamp(Vector2(-HALF,-HALF),Vector2(HALF,HALF))
	var x := mini(floori(q.x),HALF-1)
	var z := mini(floori(q.y),HALF-1)
	var u:=q.x-x
	var v:=q.y-z
	var a:=heights[index(x,z)]
	var b:=heights[index(x+1,z)]
	var c:=heights[index(x,z+1)]
	var d:=heights[index(x+1,z+1)]
	return a+(b-a)*u+(c-a)*v if u+v<=1.0 else d+(c-d)*(1.0-u)+(b-d)*(1.0-v)

static func ground_patch(entity: Dictionary) -> bool:
	return entity.get("k") == "prop" and entity.get("id") in ["grass_tile","dirt_tile","rubble_tile"] and not entity.get("on_floor",false)

func height_at(p: Vector2, original := false) -> float:
	var q := p.clamp(Vector2(-HALF, -HALF), Vector2(HALF, HALF))
	var x := mini(floori(q.x), HALF - 1)
	var z := mini(floori(q.y), HALF - 1)
	var a := index(x, z)
	var b := index(x + 1, z)
	var c := index(x, z + 1)
	var d := index(x + 1, z + 1)
	var h := heights if not original else PackedFloat32Array()
	if original:
		return lerpf(lerpf((raw[a]-125)*0.01, (raw[b]-125)*0.01, q.x-x), lerpf((raw[c]-125)*0.01, (raw[d]-125)*0.01, q.x-x), q.y-z)
	return lerpf(lerpf(h[a], h[b], q.x-x), lerpf(h[c], h[d], q.x-x), q.y-z)

func sculpt(p: Vector2, radius: float, amount: float, mode: String, edge: float) -> void:
	if radius <= 0.0 or not is_finite(radius) or not is_finite(amount):
		return
	edge = clampf(edge, 0.0, HALF)
	var before := heights.duplicate()
	for z in range(maxi(-int(edge), floori(p.y-radius)), mini(int(edge), ceili(p.y+radius)) + 1):
		for x in range(maxi(-int(edge), floori(p.x-radius)), mini(int(edge), ceili(p.x+radius)) + 1):
			var i := index(x,z)
			var distance := p.distance_to(Vector2(x,z))
			# Keep the outside rim level, so every boundary remains sealed.
			if locked[i] or distance > radius or abs(x) >= edge or abs(z) >= edge:
				continue
			var falloff := 0.5 * (1.0 + cos(PI * distance / radius))
			var value := before[i]
			if mode == "terrain_smooth":
				var avg := (before[i-1]+before[i+1]+before[i-SIDE]+before[i+SIDE])*0.25
				value = lerpf(value, avg, minf(1.0, absf(amount)*falloff*4.0))
			elif mode == "terrain_flatten":
				value = move_toward(value, 0.0, absf(amount)*falloff)
			else:
				value += amount * falloff
			raw[i] = clampi(roundi(value*100.0)+125, 0, 250)
			heights[i] = (float(raw[i])-125.0)*0.01

func build(parent: Node3D, edge: int, color: Color, collision := true) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(-edge, edge):
		for x in range(-edge, edge):
			for p in [Vector2(x,z),Vector2(x+1,z),Vector2(x,z+1),Vector2(x+1,z),Vector2(x+1,z+1),Vector2(x,z+1)]:
				surface.add_vertex(Vector3(p.x,height_at(p),p.y))
	surface.index()
	surface.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.name = "SculptedTerrain"
	mesh.mesh = surface.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = mat
	parent.add_child(mesh)
	if collision:
		mesh.create_trimesh_collision()
	return mesh

func prop_offset(entity: Dictionary) -> float:
	var id := String(entity.get("id", ""))
	if entity.get("k") != "prop" or id.begins_with("build_") or id.begins_with("stair") or id.begins_with("ladder") or entity.get("on_floor", false) or float(entity.get("y", 0)) >= 2.5:
		return 0.0
	return surface_at(Vector2(entity.get("x",0),entity.get("z",0)))

func prop_rotation(entity: Dictionary, rotation: Vector3) -> Vector3:
	if String(entity.get("id")) not in ["sedan","pickup","box_truck","car_wreck","flatbed","fire_truck","tow_truck","dump_truck","police_car","suv","armored_truck"] or entity.get("on_floor",false) or float(entity.get("y",0)) >= 2.5:
		return rotation
	var p := Vector2(entity.get("x",0),entity.get("z",0))
	var forward := Vector2(0,1).rotated(-rotation.y)
	var right := Vector2(1,0).rotated(-rotation.y)
	var pitch := -atan2(surface_at(p+forward)-surface_at(p-forward),2.0)
	var roll := atan2(surface_at(p+right)-surface_at(p-right),2.0)
	return Vector3(rotation.x+pitch,rotation.y,rotation.z+roll)
