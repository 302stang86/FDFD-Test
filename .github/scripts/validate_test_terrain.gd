extends SceneTree
const Terrain = preload("res://map_terrain.gd")

func _initialize() -> void:
	var terrain = Terrain.new()
	terrain.raw[terrain.index(0,0)] = 225
	terrain.recalculate([])
	var point := Vector2(0.25,0.25)
	var expected := 0.5
	if not is_equal_approx(terrain.surface_at(point), expected):
		push_error("Terrain triangle interpolation is incorrect")
		quit(1)
		return
	if not is_equal_approx(terrain.prop_offset({"k":"prop","id":"sedan","x":point.x,"z":point.y}), expected):
		push_error("Prop placement does not match rendered terrain")
		quit(1)
		return
	var before: String = terrain.encode()
	terrain.sculpt(point, 0.0, 1.0, "raise", 72.0)
	if terrain.encode() != before:
		push_error("Invalid brush changed terrain")
		quit(1)
		return
	terrain.recalculate([{"k":"road","p":[[-3,0],[3,0]],"w":2.0,"walk":false}])
	if not is_zero_approx(terrain.surface_at(point)):
		push_error("Road footprint is not flat")
		quit(1)
		return
	terrain.recalculate([])
	if not is_equal_approx(terrain.surface_at(point), expected):
		push_error("Removing a road did not restore terrain")
		quit(1)
		return
	print("Test terrain checks passed")
	quit(0)
