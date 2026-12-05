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
	print("EDITOR_SMOKE_OK")
	quit(0)
