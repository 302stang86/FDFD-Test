extends SceneTree
func _initialize() -> void:
	call_deferred("test_editor")

func test_editor() -> void:
	var editor = load("res://map_editor.gd").new()
	root.add_child(editor)
	await process_frame
	if not is_instance_valid(editor.palette_list) or not is_instance_valid(editor.asset_search) or not is_instance_valid(editor.props_box):
		push_error("Editor controls failed to initialize")
		quit(1)
		return
	editor.asset_search.text = "crate"
	editor.fill_palette(editor.category_pick.selected)
	if editor.palette_list.item_count < 1:
		push_error("Asset search failed")
		quit(1)
		return
	editor.add_entity({"k":"prop","id":"crate","x":0.0,"z":0.0,"y":0.0,"r":0.0,"s":1.0})
	editor.add_entity({"k":"prop","id":"crate","x":4.0,"z":0.0,"y":0.0,"r":0.0,"s":1.0})
	editor.selection.assign([0,1])
	editor.group_selection()
	editor.replace_selection()
	if editor.entities[0].get("id") != "break_crate" or editor.entities[0].get("editor_group","") == "":
		push_error("Editor group or replacement failed")
		quit(1)
		return
	editor.lock_selection()
	if editor.editable(editor.entities[0]):
		push_error("Object lock failed")
		quit(1)
		return
	# Selection mode and incompatible mixed-property regression checks.
	editor.unlock_all()
	editor.add_entity({"k":"road","p":[[-4,-4],[4,-4]],"w":6.0,"t":"asphalt","walk":true})
	editor.set_tool("road")
	editor.select_visible_entities()
	if editor.tool != "select" or editor.selection.size() != 3:
		push_error("Select All did not enter selection mode")
		quit(1)
		return
	editor.property_changed("s", 1.5)
	if editor.entities[2]["w"] != 6.0 or editor.entities[0]["s"] != 1.0:
		push_error("Mixed scale edited an incompatible property")
		quit(1)
		return
	editor.set_tool("wall")
	if not editor.selection.is_empty():
		push_error("Tool switch retained selection")
		quit(1)
		return
	editor.select_visible_entities()
	editor.deselect_all_entities()
	if not editor.selection.is_empty():
		push_error("Deselect All failed")
		quit(1)
		return
	editor.search_all_categories.button_pressed = false
	editor.asset_search.text = "crate"
	editor.fill_palette(3)
	if editor.palette_list.item_count != 0:
		push_error("Category-local search returned unrelated assets")
		quit(1)
		return
	editor.search_all_categories.button_pressed = true
	if editor.palette_list.item_count == 0:
		push_error("Global search did not return matching assets")
		quit(1)
		return
	# Imported furniture must retain visual meshes and normalized collisions.
	var furniture = load("res://furniture_assets.gd")
	for id in furniture.MODELS:
		var fixture := StaticBody3D.new()
		root.add_child(fixture)
		if not furniture.build(fixture,id) or fixture.find_children("*","MeshInstance3D",true,false).is_empty() or fixture.find_children("*","CollisionShape3D",true,false).is_empty():
			push_error("Upgraded furniture invalid: "+id)
			quit(1)
			return
		fixture.queue_free()
	if not is_instance_valid(editor.asset_thumbnail_toggle) or not is_instance_valid(editor.asset_thumbnail_preview):
		push_error("Asset thumbnail controls failed to initialize")
		quit(1)
		return
	print("EDITOR_SMOKE_OK")
	quit(0)
