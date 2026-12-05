extends Node3D
# In-game map editor. One 3D scene with two views of the same map: a top-down orthographic view
# (default) and a free-fly 3D camera (Tab). Everything you see is built by map_layout.gd, the same
# code the match uses, so what you place is what you play.
#
# Tools (1-4): Select/move, Wall, Road, Intersection. Pick an object in the palette to place props.
# Keys: Tab view, WASD move/pan (Shift fast, Space/C up/down when flying), mouse wheel zoom,
# middle-drag pan, right-drag look (flying), Q/E rotate 15 deg (Shift: 90), PageUp/PageDown height,
# [ ] scale, arrows nudge, Delete remove, Ctrl+C/V/D copy/paste/duplicate, Ctrl+Z/Y undo/redo,
# Ctrl+S save, G snap, Enter or right-click finishes a wall/road, Esc cancels.

signal closed
signal map_saved(title: String, layout: Dictionary)
signal map_deleted(title: String)
signal test_requested(layout: Dictionary)
signal publish_requested(title: String, layout: Dictionary)

const CONDITIONS := preload("res://arena_conditions.gd")
const MAP_LAYOUT := preload("res://map_layout.gd")
const STREET_PROPS := preload("res://street_props.gd")
const TEXTURES := MAP_LAYOUT.TEXTURE_PRESETS
const PARTS := MAP_LAYOUT.PARTS
const TOP_LEVEL := PARTS.STORY_HEIGHT * PARTS.STORY_COUNT
const OUTLINE_LABELS := {"draw_floor": "Draw custom floor", "draw_roof": "Draw custom roof", "draw_pond": "Draw pond", "draw_fill": "Draw textured fill"}
const URBAN_BORDER := preload("res://urban_border.gd")
var categories := {
	"Walls & partitions": ["build_wall", "build_wall_brick", "build_wall_plaster", "build_wall_wood", "build_wall_tile", "build_collapsed", "glass_partition", "brick_wall_low", "concrete_wall_tall", "wood_fence", "break_fence", "chain_link_fence", "retaining_wall"],
	"Doors, windows & storefronts": ["build_doorway", "build_window", "build_window_glass", "build_window_damaged", "build_window_reinforced", "glass_storefront", "glass_booth"],
	"Floors, roofs & stairs": ["draw_floor", "draw_roof", "build_floor", "build_roof", "build_straight_stairs", "build_l_stairs", "build_ramp", "pallet_stairs", "fire_escape"],
	"Furniture & interiors": STREET_PROPS.EDITOR_PARTS.FURNITURE.keys() + ["glass_cabinet", "vending_climb"],
	"Terrain & landscaping": ["draw_pond", "draw_fill", "shore_grass", "shore_reeds", "shore_flowers", "grass_tile", "dirt_tile", "rubble_tile", "tree_sapling", "tree_birch", "tree_maple", "tree_pine", "tree_oak", "hedge", "planter", "break_pot", "planter_tier"],
	"Vehicles & transportation": ["sedan", "break_car", "pickup", "suv", "break_van", "van_camper", "box_truck", "car_wreck", "flatbed", "box_truck_climb", "fire_truck", "tow_truck", "dump_truck", "police_car", "armored_truck", "cargo_trailer"],
	"Street furniture & shelters": ["hydrant", "trash_can", "bench", "bus_stop", "glass_bus_stop", "bus_shelter_enclosed", "billboard", "glass_advertising", "gazebo", "payphone_booth", "porta_potty"],
	"Barriers & debris": ["crate", "break_crate", "break_plywood", "jersey_barrier", "jersey_stack", "crowd_barricade", "bollard", "sawhorse", "barrel", "traffic_cone", "rubble_heap", "jersey_dirty", "jersey_broken_center", "jersey_broken_edge", "construction_cone", "cone_square", "security_bollard", "concrete_bollard", "type2_barrier", "type3_barrier", "type3_broken", "break_plastic"],
	"Containers & industrial": ["dumpster", "dumpster_climb", "dumpster_hideout", "pallet_stack", "break_pallet", "box_pile", "break_cardboard", "transformer_box", "transformer_climb", "generator", "ac_chiller", "material_bin", "cable_spools", "water_tank", "scaffold_tower", "container_20ft", "container_40ft", "container_interior", "utility_cabinet", "construction_tent", "culvert"],
	"Lighting & effects": ["ground_flare", "burning_barrel"] + STREET_PROPS.LIGHTS.LABELS.keys(),
	"Objectives": ["flag_red", "flag_blue", "flag_green"],
}
const PLAYER_SPAWN := Vector2(0, 35)
const BOT_SPAWNS := [Vector2(-30, -30), Vector2(30, -30), Vector2(0, -37), Vector2(-32, 8), Vector2(32, -8)]

var saved_maps: Dictionary = {}
var layout_builder := MAP_LAYOUT.new()
var entities: Array = []
var size_index := 1
var map_half := 48.0
var border_points := PackedVector2Array()
var border_corner := -1
var border_cursor := Vector2.ZERO
var border_preview: Node3D
var time_of_day := 0
var weather := 0
var daylight_picker: OptionButton
var weather_picker: OptionButton
var world_environment: Environment
var overhead_environment: Environment
var sun: DirectionalLight3D
var editor_floor: BoxMesh
var flat_floor_node: MeshInstance3D
var sculpt_mesh: MeshInstance3D
var terrain = MAP_LAYOUT.TERRAIN.new()
var terrain_enabled := false
var terrain_stroke := false
var terrain_tick := 0.0
var terrain_radius := 4.0
var terrain_strength := 0.35
var terrain_controls: VBoxContainer
var editor_grid: ImmediateMesh
var editor_spawns: Node3D
var size_picker: OptionButton
var built: Array = []
var layout_root: Node3D
var selection: Array[int] = []
var selection_bounds_cache: Dictionary = {}
var tool := "select"
var place_id := ""
var wall_style := "brick_low"
var build_level := 0.0
var level_picker: OptionButton
var road_type := "asphalt"
var road_width := 6.0
var road_walk := true
var snap_on := true
var snap_size := 1.0
var stack_on := true
var place_rot := 0.0
var draft: Array[Vector2] = []
var clipboard: Array = []
var undo_stack: Array[String] = []
var redo_stack: Array[String] = []
var dirty := false
var loaded_title := ""

var camera: Camera3D
var top_down := true
var zoom := 70.0
var focus := Vector2(0, 0)
var fly_yaw := 0.0
var fly_pitch := -0.5
var looking := false
var panning := false
var left_panning := false
var cursor := Vector2.ZERO
var cursor_valid := false
var ghost_root: Node3D
var overlay: ImmediateMesh
var drag := {}
var suppress_ui := false

var name_edit: LineEdit
var status: Label
var info: Label
var open_menu: MenuButton
var palette_list: ItemList
var asset_search: LineEdit
var search_all_categories: CheckBox
var favorite_ids: Array = []
var recent_ids: Array = []
var editor_prefs := ConfigFile.new()
var left_panel: PanelContainer
var right_panel: PanelContainer
var story_lock := false
var brush_mode := false
var autosave_left := 12.0
var destruction_label: Label
var glass_picker: OptionButton
const RECOVERY_FILE := "user://fdfd-editor-recovery.json"
const PREF_FILE := "user://fdfd-editor-prefs.cfg"
const REPLACEMENTS := {"build_window":"build_window_glass","bus_stop":"glass_bus_stop","bus_shelter_enclosed":"glass_bus_stop","crate":"break_crate","pallet_stack":"break_pallet","box_pile":"break_cardboard","wood_fence":"break_fence","sedan":"break_car","pickup":"break_car","suv":"break_car","van_camper":"break_van"}
var category_pick: OptionButton
var asset_filter: OptionButton
var catalog_count: Label
var asset_thumbnail_cache: Dictionary = {}
var asset_thumbnail_queue: Array[String] = []
var asset_thumbnail_generation := 0
var asset_thumbnail_busy := false
var asset_thumbnail_viewport: SubViewport
var asset_thumbnail_root: Node3D
var asset_thumbnail_camera: Camera3D
var asset_thumbnail_preview: TextureRect
var asset_thumbnail_toggle: CheckBox
var selected_asset_label: Label
var tool_buttons := {}
var wall_pick: OptionButton
var road_pick: OptionButton
var width_spin: SpinBox
var walk_check: CheckBox
var snap_check: CheckBox
var snap_pick: OptionButton
var stack_check: CheckBox
var view_button: Button
var props_box: VBoxContainer
var dev_images := false
var texture_picker: OptionButton
var texture_kind := ""
var image_buttons: HFlowContainer
var image_dialog: FileDialog
var image_targets: Array[Dictionary] = []
var web_image_callback: JavaScriptObject
var web_map_callback: JavaScriptObject
var prop_title: Label
var spin := {}
var style_pick: OptionButton
var light_picker: OptionButton
var closed_check: CheckBox
var confirm: ConfirmationDialog
var pending_confirm := Callable()
# mini window: shows the 3D view while the main view is top-down, and the top-down map while flying
var mini_panel: PanelContainer
var mini_container: SubViewportContainer
var mini_viewport: SubViewport
var mini_camera: Camera3D
var mini_label: Label
var mini_check: CheckBox
var mini_yaw := 0.6
var mini_elevation := 0.75
var mini_distance := 42.0
var mini_zoom := 80.0
var cam_marker: Node3D

func _ready() -> void:
	editor_prefs.load(PREF_FILE)
	favorite_ids = editor_prefs.get_value("assets","favorites",[])
	recent_ids = editor_prefs.get_value("assets","recent",[])
	build_world()
	build_ui()
	set_tool("select")
	apply_camera()
	set_status("Pick an object on the left to place it, or use the Wall / Road tools.")

# --- world -----------------------------------------------------------------------------------

func build_world() -> void:
	var world := WorldEnvironment.new()
	world_environment = Environment.new()
	overhead_environment = Environment.new()
	world.environment = world_environment
	add_child(world)
	sun = DirectionalLight3D.new()
	add_child(sun)
	apply_conditions()
	var floor_mesh := MeshInstance3D.new()
	flat_floor_node = floor_mesh
	editor_floor = BoxMesh.new()
	floor_mesh.mesh = editor_floor
	floor_mesh.position.y = -0.25
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#3e554a")
	floor_mesh.material_override = floor_material
	add_child(floor_mesh)
	var grid := MeshInstance3D.new()
	editor_grid = ImmediateMesh.new()
	grid.mesh = editor_grid
	grid.material_override = line_material()
	grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grid)
	editor_spawns = Node3D.new()
	add_child(editor_spawns)
	for spawn_point in [PLAYER_SPAWN] + BOT_SPAWNS:
		var marker := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 1.0
		disc.bottom_radius = 1.0
		disc.height = 0.06
		marker.mesh = disc
		marker.position = Vector3(spawn_point.x, 0.05, spawn_point.y)
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color("#3b8bd9") if spawn_point == PLAYER_SPAWN else Color("#d9553b")
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		marker.material_override = paint
		editor_spawns.add_child(marker)
	layout_root = Node3D.new()
	layout_root.name = "Layout"
	layout_root.set_meta("daylight", time_of_day)
	add_child(layout_root)
	ghost_root = Node3D.new()
	add_child(ghost_root)
	var overlay_node := MeshInstance3D.new()
	overlay = ImmediateMesh.new()
	overlay_node.mesh = overlay
	var overlay_material := line_material()
	overlay_material.no_depth_test = true
	overlay_material.render_priority = 10
	overlay_node.material_override = overlay_material
	overlay_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(overlay_node)
	camera = Camera3D.new()
	camera.far = 500.0
	camera.cull_mask = 1 # layer 2 holds the camera marker, which only the mini window shows
	add_child(camera)
	cam_marker = Node3D.new()
	var arrow := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(3.0, 5.0, 1.0)
	arrow.mesh = prism
	arrow.rotation.x = -PI / 2.0 # the tip points along -Z, the way the camera looks
	arrow.layers = 2
	var arrow_paint := StandardMaterial3D.new()
	arrow_paint.albedo_color = Color("#ffb020")
	arrow_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arrow.material_override = arrow_paint
	cam_marker.add_child(arrow)
	cam_marker.visible = false
	add_child(cam_marker)
	rebuild_perimeter()

func rebuild_perimeter() -> void:
	map_half = MAP_LAYOUT.SIZES[size_index] * 0.5
	editor_floor.size = Vector3(map_half * 2.0, 0.5, map_half * 2.0)
	editor_grid.clear_surfaces()
	if terrain_enabled:
		terrain.recalculate(entities)
	editor_grid.surface_begin(Mesh.PRIMITIVE_LINES)
	var extent := floori(map_half / 2.0)
	for step in range(-extent, extent + 1):
		var value := step * 2.0
		editor_grid.surface_set_color(Color(0.70, 0.85, 0.88, 0.34 if step % 5 == 0 else 0.13))
		if terrain_enabled:
			for axis in range(-int(map_half),int(map_half)):
				for v in [axis,axis+1]:
					editor_grid.surface_add_vertex(Vector3(value,terrain.height_at(Vector2(value,v))+0.03,v))
				for v in [axis,axis+1]:
					editor_grid.surface_add_vertex(Vector3(v,terrain.height_at(Vector2(v,value))+0.03,value))
		else:
			editor_grid.surface_add_vertex(Vector3(value, 0.03, -map_half))
			editor_grid.surface_add_vertex(Vector3(value, 0.03, map_half))
			editor_grid.surface_add_vertex(Vector3(-map_half, 0.03, value))
			editor_grid.surface_add_vertex(Vector3(map_half, 0.03, value))
	editor_grid.surface_end()
	editor_spawns.scale = Vector3(map_half / 48.0, 1.0, map_half / 48.0)
	editor_spawns.visible = border_points.is_empty()
	focus = focus.clamp(Vector2(-map_half, -map_half), Vector2(map_half, map_half))
	if size_picker != null:
		size_picker.select(size_index)
		var was_suppressed := suppress_ui
		suppress_ui = true
		for axis in ["x", "z"]:
			spin[axis][1].min_value = -map_half / 0.3048
			spin[axis][1].max_value = map_half / 0.3048
		suppress_ui = was_suppressed
	if border_preview != null:
		remove_child(border_preview)
		border_preview.queue_free()
		border_preview = null
	if not border_points.is_empty():
		border_preview = Node3D.new()
		if terrain_enabled:
			border_preview.set_meta("terrain",terrain)
		add_child(border_preview)
		var border := URBAN_BORDER.new()
		border_preview.add_child(border)
		border.generate_border(border_preview, border_points)

func change_map_size(index: int) -> void:
	if index == size_index:
		return
	var limit: float = MAP_LAYOUT.SIZES[index] * 0.5
	for point in border_points:
		if absf(point.x) > limit or absf(point.y) > limit:
			size_picker.select(size_index)
			set_status("Move or clear the border before choosing a smaller map.")
			return
	checkpoint()
	draft.clear()
	size_index = index
	zoom = MAP_LAYOUT.SIZES[index] * 1.04
	rebuild_perimeter()
	if terrain_enabled:
		rebuild_all()

func clear_border() -> void:
	if border_points.is_empty():
		return
	checkpoint()
	border_points.clear()
	draft.clear()
	rebuild_perimeter()
	set_status("Border cleared. Click to draw a new outline.")

func line_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material

# --- UI --------------------------------------------------------------------------------------

func apply_conditions() -> void:
	CONDITIONS.apply(world_environment, sun, time_of_day, weather)
	if is_instance_valid(layout_root):
		layout_root.set_meta("daylight", time_of_day)
		for fixture in get_tree().get_nodes_in_group("map_fixtures"):
			if layout_root.is_ancestor_of(fixture):
				fixture.set_daylight(time_of_day)
	overhead_environment.background_mode = Environment.BG_COLOR
	overhead_environment.background_color = Color("#17232f")
	overhead_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	overhead_environment.ambient_light_color = world_environment.ambient_light_color.lerp(Color.WHITE, 0.55)
	overhead_environment.ambient_light_energy = maxf(0.48, world_environment.ambient_light_energy * 0.72)
	if daylight_picker != null:
		daylight_picker.select(time_of_day)
		weather_picker.select(weather)

func select_conditions(index: int, change_weather: bool) -> void:
	checkpoint()
	if change_weather:
		weather = index
	else:
		time_of_day = index
	apply_conditions()

func conditions_picker(items: Array, field: String, change_weather: bool) -> OptionButton:
	var options := OptionButton.new()
	options.tooltip_text = field + " · Saved with the map and shown in the 3D preview"
	options.accessibility_name = field
	for label in items:
		options.add_item(label)
	options.item_selected.connect(select_conditions.bind(change_weather))
	return options

func build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = editor_theme()
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# top bar
	var top := PanelContainer.new()
	root.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.add_theme_stylebox_override("panel", editor_style(Color("#172b40"),Color("#365772"),0,8))
	var top_rows := VBoxContainer.new()
	top_rows.add_theme_constant_override("separation",5)
	top.add_child(top_rows)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	top_rows.add_child(bar)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Untitled map"
	name_edit.max_length = 40
	name_edit.custom_minimum_size.x = 170
	bar.add_child(name_edit)
	var save_button := add_button(bar, "Save map", save_map, "Save (Ctrl+S). Saving over an existing name replaces that map.")
	accent_button(save_button, Color("#226ca3"))
	if OS.has_feature("web"):
		add_button(bar, "Publish Map", publish_map, "Publish the saved layout for all players to play.")
	open_menu = MenuButton.new()
	open_menu.text = "Open"
	open_menu.about_to_popup.connect(refresh_open_menu)
	open_menu.get_popup().id_pressed.connect(open_from_menu)
	bar.add_child(open_menu)
	add_button(bar, "New", func(): ask("Start a new empty map?", new_map))
	add_button(bar, "Del map", delete_map, "Delete the saved map with the name in the box")
	bar.add_child(VSeparator.new())
	add_button(bar, "Undo", undo)
	add_button(bar, "Redo", redo)
	bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation",6)
	top_rows.add_child(bar)
	snap_check = CheckBox.new()
	snap_check.text = "Snap"
	snap_check.button_pressed = true
	snap_check.toggled.connect(func(on: bool): snap_on = on)
	bar.add_child(snap_check)
	snap_pick = OptionButton.new()
	for size_value in [0.25, 0.5, 1.0, 2.0, 3.0]:
		snap_pick.add_item(feet_text(size_value))
		snap_pick.set_item_metadata(snap_pick.item_count - 1, size_value)
	snap_pick.select(2)
	snap_pick.item_selected.connect(func(index: int): snap_size = snap_pick.get_item_metadata(index))
	bar.add_child(snap_pick)
	stack_check = CheckBox.new()
	stack_check.text = "Stack"
	stack_check.button_pressed = true
	stack_check.tooltip_text = "Placed and dragged props rest on whatever is below them"
	stack_check.toggled.connect(func(on: bool): stack_on = on)
	bar.add_child(stack_check)
	mini_check = CheckBox.new()
	mini_check.text = "Mini view"
	mini_check.button_pressed = true
	mini_check.tooltip_text = "Show the small picture-in-picture window (3D preview or top-down map)"
	bar.add_child(mini_check)
	view_button = add_button(bar, "Top-down", toggle_view, "Switch between top-down and free-fly 3D (Tab)")
	var test_button := add_button(bar, "Test play", test_current_map)
	accent_button(test_button, Color("#197c80"))
	var more := MenuButton.new()
	more.text = "Tools"
	bar.add_child(more)
	for label in ["Validate map", "Recover autosave", "Toggle library", "Toggle inspector", "Wider panels", "Narrower panels", "Lock to active story", "Export map JSON", "Import map JSON"]:
		more.get_popup().add_item(label)
	more.get_popup().id_pressed.connect(editor_command)
	add_button(bar, "Exit", func(): if dirty: ask("Leave the editor? Unsaved changes will be lost.", func(): closed.emit()) else: closed.emit())
	# left panel
	var left := PanelContainer.new()
	left_panel = left
	root.add_child(left)
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_top = 90
	left.offset_left = 8
	left.offset_right = 285
	left.offset_bottom = 0
	var library_scroll := ScrollContainer.new()
	library_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	library_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	left.add_child(library_scroll)
	var left_box := VBoxContainer.new()
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library_scroll.add_child(left_box)
	var library_heading := Label.new()
	library_heading.text = "ASSET LIBRARY"
	style_heading(library_heading)
	left_box.add_child(library_heading)
	section_label(left_box,"MAP EDITING")
	var tools := GridContainer.new()
	tools.columns = 2
	left_box.add_child(tools)
	add_button(tools, "Select all", select_visible_entities)
	add_button(tools, "Deselect all", deselect_all_entities)
	add_button(tools, "Delete", delete_selection)
	add_button(tools, "Duplicate", duplicate_selection)
	add_button(tools, "Rotate 90°", func(): rotate_selection(90.0))
	add_button(tools, "Measure", measure_selection)
	section_label(left_box,"CONSTRUCTION")
	var construction := GridContainer.new()
	construction.columns = 2
	left_box.add_child(construction)
	for entry in [["select", "1 Select"], ["pan", "Hand / Pan"], ["wall", "2 Wall"], ["room", "Draw room"], ["draw_floor", "Draw floor"], ["draw_roof", "Draw roof"], ["road", "3 Road"], ["intersection", "4 Intersection"], ["draw_pond", "Draw pond"], ["border", "5 Border"]]:
		var button := Button.new()
		button.text = entry[1]
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(set_tool.bind(entry[0]))
		(tools if entry[0] in ["select", "pan"] else construction).add_child(button)
		tool_buttons[entry[0]] = button
	size_picker = OptionButton.new()
	for index in MAP_LAYOUT.SIZES.size():
		var meters := int(MAP_LAYOUT.SIZES[index])
		size_picker.add_item("%s · %s square" % [MAP_LAYOUT.SIZE_NAMES[index], feet_text(meters)])
	size_picker.select(size_index)
	size_picker.item_selected.connect(change_map_size)
	left_box.add_child(size_picker)
	var conditions_row := HBoxContainer.new()
	left_box.add_child(conditions_row)
	daylight_picker = conditions_picker(CONDITIONS.TIMES, "Time of day", false)
	weather_picker = conditions_picker(CONDITIONS.WEATHER, "Weather", true)
	conditions_row.add_child(daylight_picker)
	conditions_row.add_child(weather_picker)
	apply_conditions()
	add_button(construction, "Clear border", clear_border)
	if dev_images:
		add_button(construction, "Terrain", func(): set_tool("terrain_raise"))
		terrain_controls = VBoxContainer.new()
		left_box.add_child(terrain_controls)
		var terrain_buttons := GridContainer.new()
		terrain_buttons.columns = 2
		terrain_controls.add_child(terrain_buttons)
		for entry in [["terrain_raise","Raise"],["terrain_lower","Lower"],["terrain_smooth","Smooth"],["terrain_flatten","Flatten"]]:
			add_button(terrain_buttons, entry[1], set_tool.bind(entry[0]))
		var radius_label := Label.new()
		radius_label.text = "Brush diameter (ft)"
		terrain_controls.add_child(radius_label)
		var radius := HSlider.new()
		radius.min_value = 4
		radius.max_value = 40
		radius.step = 2
		radius.value = terrain_radius * 2.0 / 0.3048
		radius.value_changed.connect(func(value: float): terrain_radius = value * 0.3048 * 0.5)
		terrain_controls.add_child(radius)
		var strength_label := Label.new()
		strength_label.text = "Brush strength"
		terrain_controls.add_child(strength_label)
		var strength := HSlider.new()
		strength.min_value = 0.05
		strength.max_value = 1.0
		strength.step = 0.05
		strength.value = terrain_strength
		strength.value_changed.connect(func(value: float): terrain_strength = value)
		terrain_controls.add_child(strength)
		add_button(terrain_controls, "Reset terrain", func(): ask("Reset all sculpted elevations?", reset_terrain))
		terrain_controls.hide()
	wall_pick = OptionButton.new()
	for key in MAP_LAYOUT.WALLS:
		wall_pick.add_item(MAP_LAYOUT.WALLS[key]["label"])
		wall_pick.set_item_metadata(wall_pick.item_count - 1, key)
	wall_pick.item_selected.connect(func(index: int): wall_style = wall_pick.get_item_metadata(index))
	left_box.add_child(wall_pick)
	level_picker = OptionButton.new()
	for level in range(PARTS.STORY_COUNT + 1):
		level_picker.add_item("Roof level" if level == PARTS.STORY_COUNT else "Story %d base" % (level + 1))
	level_picker.tooltip_text = "Show this floor and the floors below. Sets the placement height for building pieces."
	level_picker.item_selected.connect(select_floor)
	left_box.add_child(level_picker)
	road_pick = OptionButton.new()
	for key in MAP_LAYOUT.ROADS:
		road_pick.add_item(MAP_LAYOUT.ROADS[key]["label"])
		road_pick.set_item_metadata(road_pick.item_count - 1, key)
	road_pick.item_selected.connect(func(index: int): road_type = road_pick.get_item_metadata(index))
	left_box.add_child(road_pick)
	var road_row := HBoxContainer.new()
	left_box.add_child(road_row)
	var width_label := Label.new()
	width_label.text = "Road width"
	road_row.add_child(width_label)
	width_spin = SpinBox.new()
	width_spin.min_value = 3.0 / 0.3048
	width_spin.max_value = 16.0 / 0.3048
	width_spin.step = 0.5
	width_spin.suffix = "ft"
	width_spin.value = 6.0 / 0.3048
	width_spin.value_changed.connect(func(value: float): road_width = value * 0.3048)
	road_row.add_child(width_spin)
	walk_check = CheckBox.new()
	walk_check.text = "Sidewalks"
	walk_check.button_pressed = true
	walk_check.toggled.connect(func(on: bool): road_walk = on)
	left_box.add_child(walk_check)
	left_box.add_child(HSeparator.new())
	section_label(left_box,"OBJECT CATALOG")
	asset_search = LineEdit.new()
	asset_search.placeholder_text = "Search all objects…"
	asset_search.text_changed.connect(func(_value: String): fill_palette(category_pick.selected))
	left_box.add_child(asset_search)
	search_all_categories = CheckBox.new()
	search_all_categories.text = "Search all categories"
	search_all_categories.button_pressed = true
	search_all_categories.toggled.connect(func(_on: bool): fill_palette(category_pick.selected))
	left_box.add_child(search_all_categories)
	category_pick = OptionButton.new()
	category_pick.add_item("Favorites")
	category_pick.add_item("Recently used")
	category_pick.add_item("All assets")
	for category in categories:
		category_pick.add_item(category)
	category_pick.item_selected.connect(func(index: int):
		editor_prefs.set_value("assets", "category", category_pick.get_item_text(index))
		editor_prefs.save(PREF_FILE)
		fill_palette(index))
	left_box.add_child(category_pick)
	asset_filter = OptionButton.new()
	for label in ["All objects", "Standard only", "Breakable only"]:
		asset_filter.add_item(label)
	asset_filter.item_selected.connect(func(_index: int): fill_palette(category_pick.selected))
	left_box.add_child(asset_filter)
	catalog_count = Label.new()
	left_box.add_child(catalog_count)
	selected_asset_label = Label.new()
	selected_asset_label.text = "Choose an asset for live placement preview"
	selected_asset_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_box.add_child(selected_asset_label)
	asset_thumbnail_toggle = CheckBox.new()
	asset_thumbnail_toggle.text = "Object thumbnails"
	asset_thumbnail_toggle.button_pressed = true
	asset_thumbnail_toggle.toggled.connect(func(_on: bool): fill_palette(category_pick.selected))
	left_box.add_child(asset_thumbnail_toggle)
	asset_thumbnail_preview = TextureRect.new()
	asset_thumbnail_preview.custom_minimum_size = Vector2(0, 112)
	asset_thumbnail_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	asset_thumbnail_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	asset_thumbnail_preview.hide()
	left_box.add_child(asset_thumbnail_preview)
	build_asset_thumbnail_viewport()
	palette_list = ItemList.new()
	palette_list.fixed_icon_size = Vector2i(48,48)
	palette_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	palette_list.custom_minimum_size.y = 320
	palette_list.item_selected.connect(func(index: int):
		place_id = palette_list.get_item_metadata(index)
		remember_asset(place_id)
		selected_asset_label.text = palette_list.get_item_text(index)
		update_asset_thumbnail_preview()
		set_tool(place_id if OUTLINE_LABELS.has(place_id) else "place"))
	left_box.add_child(palette_list)
	var quick := HFlowContainer.new()
	left_box.add_child(quick)
	add_button(quick, "Favorite", toggle_favorite)
	add_button(quick, "Brush ×5", func(): brush_mode = not brush_mode; set_status("Scatter brush " + ("ON" if brush_mode else "OFF")))
	var last_category := String(editor_prefs.get_value("assets", "category", "Walls & partitions"))
	var chosen := 2
	for index in category_pick.item_count:
		if category_pick.get_item_text(index) == last_category:
			chosen = index
	category_pick.select(chosen)
	fill_palette(chosen)
	# right panel
	var right := PanelContainer.new()
	right_panel = right
	root.add_child(right)
	right.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_top = 90
	right.offset_left = -285
	right.offset_right = -8
	right.offset_bottom = -38
	var inspector_scroll := ScrollContainer.new()
	inspector_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(inspector_scroll)
	props_box = VBoxContainer.new()
	props_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_scroll.add_child(props_box)
	var inspector_heading := Label.new()
	inspector_heading.text = "OBJECT PROPERTIES"
	style_heading(inspector_heading)
	props_box.add_child(inspector_heading)
	prop_title = Label.new()
	prop_title.text = "Nothing selected"
	prop_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prop_title.add_theme_color_override("font_color", Color("#89c8f4"))
	prop_title.add_theme_font_size_override("font_size", 16)
	props_box.add_child(prop_title)
	if dev_images:
		texture_picker = OptionButton.new()
		texture_picker.add_theme_constant_override("icon_max_width", 36)
		texture_picker.item_selected.connect(apply_texture_preset)
		props_box.add_child(texture_picker)
		image_buttons = HFlowContainer.new()
		props_box.add_child(image_buttons)
		add_button(image_buttons, "Image fill…", choose_image_fill)
		add_button(image_buttons, "Clear image", clear_image_fill)
		image_dialog = FileDialog.new()
		image_dialog.access = FileDialog.ACCESS_FILESYSTEM
		image_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		image_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Images"])
		image_dialog.file_selected.connect(read_image_fill)
		add_child(image_dialog)
	for entry in [["x", "X", -map_half, map_half, 0.25], ["z", "Z", -map_half, map_half, 0.25], ["y", "Height", 0.0, 12.0, 0.05], ["r", "Rotation", -360.0, 360.0, 1.0], ["pitch", "Pitch", -89.0, 89.0, 1.0], ["roll", "Roll", -89.0, 89.0, 1.0], ["length", "Length", 0.5, 24.0, 0.25], ["s", "Scale", 0.3, 3.0, 0.05]]:
		var row := HBoxContainer.new()
		props_box.add_child(row)
		var label := Label.new()
		label.text = entry[1]
		label.custom_minimum_size.x = 64
		row.add_child(label)
		var field := SpinBox.new()
		field.min_value = entry[2]
		field.max_value = entry[3]
		field.step = entry[4]
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var distance_field: bool = entry[0] in ["x","y","z","length"]
		if distance_field:
			field.min_value = float(entry[2]) / 0.3048
			field.max_value = float(entry[3]) / 0.3048
			field.step = 1.0 / 12.0
			field.suffix = "ft"
		field.value_changed.connect(func(value: float): property_changed(entry[0], value * 0.3048 if distance_field or (entry[0] == "s" and not selection.is_empty() and entities[selection[0]].get("k") == "road") else value))
		row.add_child(field)
		spin[entry[0]] = [row, field]
	style_pick = OptionButton.new()
	style_pick.item_selected.connect(func(index: int): property_changed("t", style_pick.get_item_metadata(index)))
	props_box.add_child(style_pick)
	light_picker = OptionButton.new()
	for mode in ["Light: Auto", "Light: On", "Light: Off"]:
		light_picker.add_item(mode)
	light_picker.item_selected.connect(func(index: int): property_changed("light_mode", index))
	props_box.add_child(light_picker)
	closed_check = CheckBox.new()
	closed_check.text = "Closed loop"
	closed_check.toggled.connect(func(on: bool): property_changed("closed", on))
	props_box.add_child(closed_check)
	props_box.add_child(HSeparator.new())
	section_label(props_box,"SELECTION & TRANSFORM")
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation",5)
	buttons.add_theme_constant_override("v_separation",5)
	props_box.add_child(buttons)
	var delete_button := add_button(buttons, "Delete", delete_selection)
	accent_button(delete_button,Color("#70414d"))
	add_button(buttons, "Duplicate", duplicate_selection)
	add_button(buttons, "Drop to ground", func(): property_changed("y", 0.0))
	add_button(buttons, "Select visible", select_visible_entities)
	add_button(buttons, "Deselect all", deselect_all_entities)
	add_button(buttons, "Group", group_selection)
	add_button(buttons, "Ungroup", ungroup_selection)
	add_button(buttons, "Lock", lock_selection)
	add_button(buttons, "Unlock all", unlock_all)
	add_button(buttons, "Align X", align_selection.bind(true))
	add_button(buttons, "Align Z", align_selection.bind(false))
	add_button(buttons, "Measure", measure_selection)
	props_box.add_child(HSeparator.new())
	section_label(props_box,"DESTRUCTION & TEMPLATES")
	var special := HFlowContainer.new()
	props_box.add_child(special)
	add_button(special, "Replace destructible", replace_selection)
	add_button(special, "Save template", save_template)
	add_button(special, "Place template", place_template)
	destruction_label = Label.new()
	destruction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props_box.add_child(destruction_label)
	glass_picker = OptionButton.new()
	for label in ["Open window","Standard glass","Damaged glass","Reinforced glass"]:
		glass_picker.add_item(label)
	glass_picker.item_selected.connect(change_glass)
	props_box.add_child(glass_picker)
	info = Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	props_box.add_child(info)
	right.offset_bottom = -250
	build_mini(root)
	# status line
	var bottom := PanelContainer.new()
	root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 285
	bottom.add_theme_stylebox_override("panel", editor_style(Color("#172b40"),Color("#365772"),0,5))
	status = Label.new()
	status.add_theme_color_override("font_color",Color("#a9cce8"))
	status.add_theme_font_size_override("font_size",13)
	bottom.add_child(status)
	confirm = ConfirmationDialog.new()
	confirm.confirmed.connect(func():
		if pending_confirm.is_valid():
			pending_confirm.call())
	add_child(confirm)
	selection_changed()

func build_mini(root: Control) -> void:
	mini_panel = PanelContainer.new()
	root.add_child(mini_panel)
	mini_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	mini_panel.offset_left = -285
	mini_panel.offset_top = -242
	mini_panel.offset_right = -8
	mini_panel.offset_bottom = -38
	var column := VBoxContainer.new()
	mini_panel.add_child(column)
	mini_label = Label.new()
	style_heading(mini_label)
	column.add_child(mini_label)
	mini_container = SubViewportContainer.new()
	mini_container.stretch = true
	mini_container.custom_minimum_size = Vector2(210, 140)
	mini_container.gui_input.connect(mini_input)
	column.add_child(mini_container)
	mini_viewport = SubViewport.new()
	mini_viewport.world_3d = get_viewport().world_3d # the same map, seen by a second camera
	mini_viewport.size = Vector2i(218, 164)
	mini_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	mini_container.add_child(mini_viewport)
	mini_camera = Camera3D.new()
	mini_camera.far = 500.0
	mini_camera.cull_mask = 3
	mini_viewport.add_child(mini_camera)

func mini_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var factor := 0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1
			if top_down:
				mini_distance = clampf(mini_distance * factor, 12.0, 120.0)
			else:
				mini_zoom = clampf(mini_zoom * factor, 20.0, maxf(130.0, map_half * 2.2))
		elif event.button_index == MOUSE_BUTTON_LEFT and not top_down:
			mini_jump(event.position)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if top_down: # drag to orbit the 3D preview
			mini_yaw -= event.relative.x * 0.012
			mini_elevation = clampf(mini_elevation + event.relative.y * 0.01, 0.15, 1.5)
		else: # drag across the map to move the flying camera
			mini_jump(event.position)

# Click or drag on the mini map to move the free-fly camera over that spot.
func mini_jump(local: Vector2) -> void:
	var size := mini_container.size
	var spot := Vector2(camera.position.x, camera.position.z) + (local - size / 2.0) / size.y * mini_zoom
	camera.position.x = clampf(spot.x, -map_half, map_half)
	camera.position.z = clampf(spot.y, -map_half, map_half)

func update_mini() -> void:
	if mini_camera == null:
		return
	var preview_environment := world_environment if top_down else overhead_environment
	if mini_camera.environment != preview_environment:
		mini_camera.environment = preview_environment
	mini_panel.visible = mini_check.button_pressed and right_panel.visible
	mini_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if mini_panel.visible else SubViewport.UPDATE_DISABLED
	if not mini_panel.visible:
		cam_marker.visible = false
		return
	if top_down:
		mini_label.text = "3D preview (drag to orbit)"
		var target := Vector3(focus.x, 0.0, focus.y)
		var offset := Vector3(sin(mini_yaw) * cos(mini_elevation), sin(mini_elevation), cos(mini_yaw) * cos(mini_elevation)) * mini_distance
		mini_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		mini_camera.fov = 60.0
		mini_camera.position = target + offset
		mini_camera.look_at(target)
		cam_marker.visible = false
	else:
		mini_label.text = "Top-down map (click to move)"
		mini_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		mini_camera.size = mini_zoom
		mini_camera.position = Vector3(camera.position.x, 120.0, camera.position.z)
		mini_camera.rotation = Vector3(-PI / 2.0, 0, 0)
		cam_marker.visible = true
		cam_marker.position = Vector3(camera.position.x, 60.0, camera.position.z)
		cam_marker.rotation = Vector3(0, fly_yaw, 0)

func add_button(parent: Control, text: String, action: Callable, tip := "") -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tip
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func ask(question: String, action: Callable) -> void:
	confirm.dialog_text = question
	pending_confirm = action
	confirm.popup_centered()

func set_status(text: String) -> void:
	if status != null:
		status.text = text

func is_breakable(id: String) -> bool:
	return id.begins_with("break_") or id.begins_with("glass_") or id.begins_with("build_window_") or (STREET_PROPS.LIGHTS.LABELS.has(id) and id != "ground_flare")

func fill_palette(index: int) -> void:
	palette_list.clear()
	var category := category_pick.get_item_text(index)
	var ids: Array = favorite_ids.duplicate() if category == "Favorites" else (recent_ids.duplicate() if category == "Recently used" else categories.get(category, []).duplicate())
	var query := asset_search.text.strip_edges().to_lower()
	if (not query.is_empty() and search_all_categories.button_pressed) or category == "All assets":
		ids = []
		for group in categories.values():
			for id in group:
				if not ids.has(id):
					ids.append(id)
	var known_ids := STREET_PROPS.catalog() + STREET_PROPS.EDITOR_PARTS.LABELS.keys()
	for id in ids:
		if id == "draw_fill" and not dev_images:
			continue
		var breakable := is_breakable(String(id))
		if (asset_filter.selected == 1 and breakable) or (asset_filter.selected == 2 and not breakable):
			continue
		if not OUTLINE_LABELS.has(id) and not known_ids.has(id):
			continue
		var title: String = OUTLINE_LABELS[id] if OUTLINE_LABELS.has(id) else STREET_PROPS.label_of(id)[0]
		if not query.is_empty() and not (query in title.to_lower() or query in String(id) or (breakable and "breakable" in query)):
			continue
		if breakable:
			title += "  [Reinforced]" if id == "build_window_reinforced" else "  [Breakable]"
		palette_list.add_item(title)
		var row := palette_list.item_count - 1
		palette_list.set_item_metadata(row, id)
		if asset_thumbnail_toggle.button_pressed and asset_thumbnail_cache.has(id):
			palette_list.set_item_icon(row, asset_thumbnail_cache[id])
		if breakable:
			palette_list.set_item_custom_fg_color(row, Color("#ffd08b"))
		if id == place_id:
			palette_list.select(row)
	catalog_count.text = "%d matching assets" % palette_list.item_count
	queue_asset_thumbnails()

func build_asset_thumbnail_viewport() -> void:
	if DisplayServer.get_name() == "headless":
		return
	asset_thumbnail_viewport = SubViewport.new()
	asset_thumbnail_viewport.size = Vector2i(160,160)
	asset_thumbnail_viewport.own_world_3d = true
	asset_thumbnail_viewport.transparent_bg = false
	asset_thumbnail_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(asset_thumbnail_viewport)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#1b2b3f")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#c2d5ef")
	environment.environment.ambient_light_energy = 0.7
	asset_thumbnail_viewport.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35,-35,0)
	light.light_energy = 1.3
	asset_thumbnail_viewport.add_child(light)
	asset_thumbnail_root = Node3D.new()
	asset_thumbnail_viewport.add_child(asset_thumbnail_root)
	asset_thumbnail_camera = Camera3D.new()
	asset_thumbnail_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	asset_thumbnail_camera.current = true
	asset_thumbnail_viewport.add_child(asset_thumbnail_camera)

func update_asset_thumbnail_preview() -> void:
	if asset_thumbnail_preview == null:
		return
	var show := asset_thumbnail_toggle.button_pressed and asset_thumbnail_cache.has(place_id)
	asset_thumbnail_preview.visible = show
	asset_thumbnail_preview.texture = asset_thumbnail_cache.get(place_id) if show else null

func queue_asset_thumbnails() -> void:
	asset_thumbnail_generation += 1
	asset_thumbnail_queue.clear()
	update_asset_thumbnail_preview()
	if not is_instance_valid(asset_thumbnail_viewport) or not asset_thumbnail_toggle.button_pressed:
		return
	for i in palette_list.item_count:
		var id := String(palette_list.get_item_metadata(i))
		if not OUTLINE_LABELS.has(id) and not asset_thumbnail_cache.has(id):
			asset_thumbnail_queue.append(id)
	if not asset_thumbnail_busy:
		call_deferred("render_asset_thumbnails")

func render_asset_thumbnails() -> void:
	if asset_thumbnail_busy or not is_instance_valid(asset_thumbnail_viewport):
		return
	asset_thumbnail_busy = true
	while is_inside_tree() and not asset_thumbnail_queue.is_empty():
		var id: String = asset_thumbnail_queue.pop_front()
		var generation := asset_thumbnail_generation
		for child in asset_thumbnail_root.get_children():
			asset_thumbnail_root.remove_child(child)
			child.queue_free()
		var instance := STREET_PROPS.new().place(asset_thumbnail_root,id,Vector2.ZERO,0.0,0.0,1.0,true)
		if not is_instance_valid(instance):
			continue
		var bounds := AABB()
		var first := true
		for node in instance.find_children("*","MeshInstance3D",true,false):
			var mesh := node as MeshInstance3D
			if mesh.mesh == null:
				continue
			var box: AABB = mesh.global_transform * mesh.get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
		if first:
			continue
		instance.remove_from_group("keep_out")
		var extent := maxf(0.25, bounds.size.length())
		var centre := bounds.get_center()
		asset_thumbnail_camera.position = centre + Vector3(1,0.75,1).normalized() * extent * 2.0
		asset_thumbnail_camera.look_at(centre)
		asset_thumbnail_camera.size = extent * 1.1
		asset_thumbnail_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if not is_inside_tree() or not is_instance_valid(asset_thumbnail_viewport):
			break
		var image := asset_thumbnail_viewport.get_texture().get_image()
		if image != null and not image.is_empty():
			var texture := ImageTexture.create_from_image(image)
			asset_thumbnail_cache[id] = texture
			if generation == asset_thumbnail_generation and asset_thumbnail_toggle.button_pressed:
				for row in palette_list.item_count:
					if String(palette_list.get_item_metadata(row)) == id:
						palette_list.set_item_icon(row,texture)
				update_asset_thumbnail_preview()
		# One render per frame, so filters and construction input remain responsive.
		await get_tree().process_frame
	if is_instance_valid(asset_thumbnail_root):
		for child in asset_thumbnail_root.get_children():
			asset_thumbnail_root.remove_child(child)
			child.queue_free()
	asset_thumbnail_busy = false

# --- tools -----------------------------------------------------------------------------------

func set_tool(name: String) -> void:
	finish_terrain_stroke()
	if name.begins_with("terrain_") and (not dev_images or build_level != 0.0):
		set_status("Terrain sculpting is DEV-only and available on Story 1.")
		return
	if terrain_controls != null:
		terrain_controls.visible = name.begins_with("terrain_")
	finish_draft(false)
	end_drag()
	border_corner = -1
	if name != "select" and not selection.is_empty():
		selection.clear()
		selection_changed()
	tool = name
	for key in tool_buttons:
		tool_buttons[key].button_pressed = key == name
	wall_pick.visible = name == "wall"
	road_pick.visible = name == "road" or name == "intersection"
	width_spin.get_parent().visible = name == "road" or name == "intersection"
	walk_check.visible = name == "road" or name == "intersection"
	if name != "place":
		if not OUTLINE_LABELS.has(name):
			palette_list.deselect_all()
		clear_ghost()
	else:
		rebuild_ghost()
	match name:
		"terrain_raise", "terrain_lower", "terrain_smooth", "terrain_flatten": set_status("Hold left mouse to sculpt. Maximum ±4.1 ft (half a story). Floors are protected.")
		"select": set_status("Drag empty terrain to pan; drag an object to move it. Hold Space to pan anywhere.")
		"pan": set_status("Hand tool: hold left mouse and drag to pan without editing objects.")
		"border": set_status("Click corners, then click the first corner or press Enter to close. Drag existing corners to reshape the border.")
		"room": set_status("Click two opposite corners to draw a rectangular room with an open doorway. Right-click cancels.")
		"wall": set_status("Click to add wall points (they snap to other walls so corners connect). Enter / right-click to finish. Click the first point to close a loop.")
		"road": set_status("Click to lay road points. Enter / right-click to finish. Roads that touch get crosswalks automatically.")
		"intersection": set_status("Click to drop a 4-way intersection (two crossing roads using the road settings).")
		"draw_fill": set_status("Draw an outline, then select a texture in Properties.")
		"draw_pond": set_status("Click shoreline corners. Press Enter or click the first corner to finish the pond.")
		"draw_floor", "draw_roof": set_status("Choose a story, then click corners at wall ends. Press Enter or click the first corner to finish.")
		"place": set_status("Click to place. Q/E rotate, PageUp/PageDown height, right-click or Esc to stop.")

func clear_ghost() -> void:
	for child in ghost_root.get_children():
		ghost_root.remove_child(child)
		child.queue_free()

func rebuild_ghost() -> void:
	clear_ghost()
	if place_id == "":
		return
	var node := STREET_PROPS.new().place(ghost_root, place_id, Vector2.ZERO, 0.0, 0.0, 1.0, true)
	if node == null:
		return
	for child in node.find_children("*", "CollisionObject3D", true, false):
		child.collision_layer = 0
		child.collision_mask = 0
	for child in node.find_children("*", "GeometryInstance3D", true, false):
		child.transparency = 0.45
	node.remove_from_group("keep_out")
	node.set_meta("ghost", true)

# --- camera ----------------------------------------------------------------------------------

func toggle_view() -> void:
	top_down = not top_down
	if not top_down:
		camera.position = Vector3(focus.x, 22.0, focus.y + 22.0)
		fly_yaw = 0.0
		fly_pitch = -0.6
	else:
		focus = (Vector2(camera.position.x, camera.position.z) + Vector2(0, -22.0)).clamp(Vector2(-map_half, -map_half), Vector2(map_half, map_half))
	view_button.text = "Top-down" if top_down else "Free-fly 3D"
	apply_camera()

func apply_camera() -> void:
	var preview_environment := overhead_environment if top_down else world_environment
	if camera.environment != preview_environment:
		camera.environment = preview_environment
	if top_down:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = zoom
		camera.position = Vector3(focus.x, 120.0, focus.y)
		camera.rotation = Vector3(-PI / 2.0, 0, 0)
	else:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = 70.0
		camera.rotation = Vector3(fly_pitch, fly_yaw, 0)

func make_current() -> void:
	camera.make_current()

func _process(delta: float) -> void:
	if left_panning and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		left_panning = false
	if panning and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		panning = false
	autosave_left -= delta
	if autosave_left <= 0.0:
		autosave_left = 12.0
		if dirty and not terrain_stroke and drag.is_empty():
			write_recovery()
	var move := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var typing := get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is SpinBox
	var fast := 2.5 if Input.is_key_pressed(KEY_SHIFT) else 1.0
	if not typing and not left_panning and not panning and move != Vector2.ZERO and not Input.is_key_pressed(KEY_CTRL):
		if top_down:
			focus += move * zoom * 0.7 * fast * delta
			focus = focus.clamp(Vector2(-map_half, -map_half), Vector2(map_half, map_half))
		else:
			var basis := camera.global_transform.basis
			var heading := Vector3(basis.x.x, 0, basis.x.z).normalized() * move.x + Vector3(basis.z.x, 0, basis.z.z).normalized() * move.y
			var lift := float(Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_C))
			camera.position += (heading + Vector3.UP * lift) * 14.0 * fast * delta
	elif not typing and not top_down and not left_panning and not panning:
		var lift_only := float(Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_C))
		camera.position.y += lift_only * 14.0 * fast * delta
	apply_camera()
	update_cursor()
	if terrain_stroke:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			finish_terrain_stroke()
		elif cursor_valid:
			terrain_tick += delta
			if terrain_tick >= 0.12:
				terrain_tick = 0.0
				sculpt_here()
	update_ghost()
	draw_overlay()
	update_mini()

func ground_point(screen: Vector2, level: float) -> Variant:
	var origin := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	return Plane(Vector3.UP, level).intersects_ray(origin, direction)

func update_cursor() -> void:
	var mouse := get_viewport().get_mouse_position()
	var over_ui := get_viewport().gui_get_hovered_control() != null
	var level := build_level if tool == "wall" or tool in ["room", "draw_floor", "draw_roof"] else 0.0
	var hit = ground_point(mouse, level)
	if terrain_enabled and not top_down and tool.begins_with("terrain_"):
		var ray := PhysicsRayQueryParameters3D.create(camera.project_ray_origin(mouse), camera.project_ray_origin(mouse)+camera.project_ray_normal(mouse)*500.0, 1)
		var contact := get_world_3d().direct_space_state.intersect_ray(ray)
		if not contact.is_empty():
			hit = contact["position"]
	cursor_valid = hit != null and not over_ui and not looking
	if hit != null:
		cursor = Vector2(hit.x, hit.z)

# --- snapping and stacking -------------------------------------------------------------------

func select_floor(index: int) -> void:
	finish_terrain_stroke()
	if index != 0 and tool.begins_with("terrain_"):
		set_tool("select")
	end_drag()
	draft.clear()
	build_level = index * PARTS.STORY_HEIGHT
	for entity_index in built.size():
		update_floor_visibility(entity_index)
	selection_changed()

func floor_visible(entity: Dictionary) -> bool:
	# A prop raised on furniture still belongs to the floor that supports it.
	var height := float(entity.get("y", 0.0))
	return build_level >= TOP_LEVEL or height < build_level + PARTS.STORY_HEIGHT - 0.001

func update_floor_visibility(index: int) -> void:
	var visible_on_floor := floor_visible(entities[index])
	for node in built[index]:
		if node is Node3D:
			node.visible = visible_on_floor

func deselect_all_entities() -> void:
	end_drag()
	selection.clear()
	selection_changed()
	set_status("Selection cleared.")

func select_visible_entities() -> void:
	set_tool("select")
	selection.clear()
	for index in entities.size():
		if floor_visible(entities[index]) and editable(entities[index]):
			selection.append(index)
	selection_changed()
	set_status("Selected %d visible editable objects." % selection.size())

func snap_value(point: Vector2) -> Vector2:
	if not snap_on:
		return point
	return Vector2(snappedf(point.x, snap_size), snappedf(point.y, snap_size))

# Snap to an existing wall/road point when close (so lines connect), otherwise to the grid.
func snap_vertex(point: Vector2, skip_entity := -1, skip_vertex := -1) -> Vector2:
	var best := point
	var best_distance := 1.0
	for index in range(entities.size()):
		var entity: Dictionary = entities[index]
		if not floor_visible(entity) or entity.get("k", "") not in ["wall", "road"]:
			continue
		var points := MAP_LAYOUT.points_of(entity)
		for vertex in range(points.size()):
			if index == skip_entity and vertex == skip_vertex:
				continue
			var distance := points[vertex].distance_to(point)
			if distance < best_distance:
				best_distance = distance
				best = points[vertex]
	if best != point:
		return best
	return snap_value(point)

func surface_height(at: Vector2, exclude: Array) -> float:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(at.x, 40.0, at.y), Vector3(at.x, -3.0, at.y), 1)
	var ignored: Array[RID] = []
	ignored.assign(exclude)
	for index in built.size():
		if not floor_visible(entities[index]):
			ignored.append_array(bodies_of(built[index]))
	query.exclude = ignored
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return terrain.height_at(at) if terrain_enabled else 0.0
	return snappedf(hit["position"].y, 0.05)

func bodies_of(nodes: Array) -> Array:
	var found := []
	for node in nodes:
		if not is_instance_valid(node):
			continue
		if node is CollisionObject3D:
			found.append(node.get_rid())
		for child in node.find_children("*", "CollisionObject3D", true, false):
			found.append(child.get_rid())
	return found

func building_max_height(entity: Dictionary) -> float:
	var kind := String(entity.get("k", "prop"))
	var id := String(entity.get("id", ""))
	if kind == "slab" or id in ["build_floor", "build_roof"]:
		return TOP_LEVEL
	if kind == "wall" and MAP_LAYOUT.WALLS.get(entity.get("t"), {}).get("part", false):
		return TOP_LEVEL - PARTS.STORY_HEIGHT
	if id.begins_with("build_"):
		return TOP_LEVEL - PARTS.STORY_HEIGHT
	return 12.0

func placement_height(at: Vector2, excluded: Array) -> float:
	if MAP_LAYOUT.PONDS.PLANTS.has(place_id):
		return 0.0
	if place_id.begins_with("build_"):
		return minf(build_level, building_max_height({"id": place_id}))
	return surface_height(at, excluded) if stack_on else (terrain.height_at(at) if terrain_enabled else 0.0)

func outline_snap(point: Vector2) -> Vector2:
	if tool in ["draw_pond", "draw_fill"]:
		return snap_value(point)
	var closest := snap_value(point)
	var best := 1.0
	for entity in entities:
		if entity.get("k") != "wall" and not PARTS.WALL_IDS.has(entity.get("id")):
			continue
		var height := float(entity.get("y", 0.0))
		var rise := 0.0
		var points: Array[Vector2] = []
		var rotation := Basis.from_euler(MAP_LAYOUT.piece_rotation(entity))
		var origin := entity_centre(entity)
		if entity.get("k") == "wall":
			var style: Dictionary = MAP_LAYOUT.WALLS.get(entity.get("t"), {})
			rise = float(style.get("h", PARTS.STORY_HEIGHT))
			points = MAP_LAYOUT.points_of(entity)
		else:
			rise = PARTS.STORY_HEIGHT * float(entity["s"])
			var offset := Vector2(float(entity.get("length", 4.0)) * float(entity["s"]) / 2.0, 0)
			points.assign([origin - offset, origin + offset])
		var snapped_corners: Array[Vector2] = []
		for corner in points:
			var local := corner - origin
			for edge_height in [0.0, rise]:
				var world := rotation * Vector3(local.x, edge_height, local.y)
				if absf(height + world.y - build_level) < 0.05:
					snapped_corners.append(origin + Vector2(world.x, world.z))
		for corner in snapped_corners:
			var distance := corner.distance_to(point)
			if distance < best:
				best = distance
				closest = corner
	return closest

func update_ghost() -> void:
	if ghost_root.get_child_count() == 0:
		return
	var ghost := ghost_root.get_child(0) as Node3D
	ghost.visible = tool == "place" and cursor_valid
	if not ghost.visible:
		return
	var at := snap_value(cursor)
	if terrain_enabled and MAP_LAYOUT.TERRAIN.ground_patch({"k":"prop","id":place_id}) and build_level == 0.0:
		var key := str(place_id,at,place_rot)
		if ghost.get_meta("patch_key","") != key:
			clear_ghost()
			ghost = layout_builder.build_ground_patch(ghost_root,{"k":"prop","id":place_id,"x":at.x,"z":at.y,"s":1.0,"r":place_rot},terrain)
			ghost.set_meta("patch_key",key)
			for child in ghost.find_children("*","GeometryInstance3D",true,false):
				child.transparency=0.45
		return
	if ghost.has_meta("patch_key"):
		rebuild_ghost()
		if ghost_root.get_child_count()==0:return
		ghost=ghost_root.get_child(0) as Node3D
	var height := placement_height(at, bodies_of([ghost]))
	ghost.position = Vector3(at.x, height, at.y)
	ghost.rotation.y = deg_to_rad(place_rot)

# --- overlay (selection, drafts, handles) ----------------------------------------------------

func entity_bounds(index: int) -> AABB:
	var entity: Dictionary = entities[index]
	if entity.get("k", "prop") != "prop":
		var points := MAP_LAYOUT.points_of(entity)
		var base := float(entity.get("y", 0.0))
		var box := AABB(Vector3(points[0].x, base, points[0].y), Vector3.ZERO)
		for point in points:
			box = box.expand(Vector3(point.x, base, point.y))
		var extra := float(entity.get("w", 1.0)) * 0.5 if entity["k"] == "road" else 0.6
		return box.grow(extra).expand(Vector3(box.position.x, base + 1.0, box.position.z))
	var nodes: Array = built[index]
	var result := AABB()
	var first := true
	for node in nodes:
		if not is_instance_valid(node) or not node is Node3D:
			continue
		for mesh in node.find_children("*", "MeshInstance3D", true, false):
			var box: AABB = (mesh as MeshInstance3D).global_transform * (mesh as MeshInstance3D).get_aabb()
			result = box if first else result.merge(box)
			first = false
	if first:
		result = AABB(Vector3(entity["x"] - 0.5, entity["y"], entity["z"] - 0.5), Vector3(1, 1, 1))
	return result

func line_box(box: AABB, color: Color) -> void:
	var corners := []
	for index in range(8):
		corners.append(box.position + Vector3(box.size.x * (index & 1), box.size.y * ((index >> 1) & 1), box.size.z * ((index >> 2) & 1)))
	for pair in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
		overlay.surface_set_color(color)
		overlay.surface_add_vertex(corners[pair[0]])
		overlay.surface_set_color(color)
		overlay.surface_add_vertex(corners[pair[1]])

func line_between(a: Vector3, b: Vector3, color: Color) -> void:
	overlay.surface_set_color(color)
	overlay.surface_add_vertex(a)
	overlay.surface_set_color(color)
	overlay.surface_add_vertex(b)

func handle_size() -> float:
	return zoom * 0.012 if top_down else camera.global_position.distance_to(Vector3(cursor.x, 0, cursor.y)) * 0.02

func draw_overlay() -> void:
	overlay.clear_surfaces()
	overlay.surface_begin(Mesh.PRIMITIVE_LINES)
	var any := false
	var size := handle_size()
	for index in selection:
		if index >= entities.size():
			continue
		var entity: Dictionary = entities[index]
		if not selection_bounds_cache.has(index):
			selection_bounds_cache[index] = entity_bounds(index)
		line_box(selection_bounds_cache[index], Color("#ffd24a"))
		any = true
		if selection.size() == 1 and entity.get("k", "prop") != "prop":
			for point in MAP_LAYOUT.points_of(entity):
				var base := float(entity.get("y", 0.0)) + 0.1
				line_between(Vector3(point.x - size, base, point.y), Vector3(point.x + size, base, point.y), Color("#4ae0ff"))
				line_between(Vector3(point.x, base, point.y - size), Vector3(point.x, base, point.y + size), Color("#4ae0ff"))
				line_between(Vector3(point.x - size, base, point.y - size), Vector3(point.x + size, base, point.y + size), Color("#4ae0ff"))
				line_between(Vector3(point.x - size, base, point.y + size), Vector3(point.x + size, base, point.y - size), Color("#4ae0ff"))
	if tool == "border" and not border_points.is_empty():
		for index in border_points.size():
			var point := border_cursor if index == border_corner else border_points[index]
			var next_index := (index + 1) % border_points.size()
			var next := border_cursor if next_index == border_corner else border_points[next_index]
			line_between(Vector3(point.x, 0.24, point.y), Vector3(next.x, 0.24, next.y), Color("#4ae0ff"))
			line_between(Vector3(point.x - size, 0.25, point.y), Vector3(point.x + size, 0.25, point.y), Color("#4ae0ff"))
			line_between(Vector3(point.x, 0.25, point.y - size), Vector3(point.x, 0.25, point.y + size), Color("#4ae0ff"))
		any = true
	if tool == "room" and not draft.is_empty() and cursor_valid:
		var a: Vector2 = draft[0]
		var b := snap_value(cursor)
		var corners := [a, Vector2(b.x,a.y), b, Vector2(a.x,b.y), a]
		for i in range(4):
			line_between(Vector3(corners[i].x,build_level + 0.05,corners[i].y),Vector3(corners[i+1].x,build_level + 0.05,corners[i+1].y),Color("#7dff6a"))
		any = true
	if (tool in ["wall", "road", "border"] or OUTLINE_LABELS.has(tool)) and not draft.is_empty():
		var half := road_width * 0.5 if tool == "road" else 0.15
		var level := build_level + 0.04 if tool == "wall" or tool in ["room", "draw_floor", "draw_roof"] else 0.2
		var points := draft.duplicate()
		if cursor_valid:
			points.append(border_position(cursor) if tool == "border" else (outline_snap(cursor) if OUTLINE_LABELS.has(tool) else snap_vertex(cursor)))
		for point_index in range(points.size()):
			var point: Vector2 = points[point_index]
			line_between(Vector3(point.x - size, level, point.y), Vector3(point.x + size, level, point.y), Color("#7dff6a"))
			line_between(Vector3(point.x, level, point.y - size), Vector3(point.x, level, point.y + size), Color("#7dff6a"))
			if point_index > 0:
				var from: Vector2 = points[point_index - 1]
				line_between(Vector3(from.x, level, from.y), Vector3(point.x, level, point.y), Color("#7dff6a"))
				var direction := (point - from).normalized()
				var side := Vector2(-direction.y, direction.x) * half
				for sign_value in [-1.0, 1.0]:
					var shift: Vector2 = side * sign_value
					line_between(Vector3(from.x + shift.x, level, from.y + shift.y), Vector3(point.x + shift.x, level, point.y + shift.y), Color(0.49, 1.0, 0.42, 0.5))
		any = true
	elif cursor_valid and (tool == "wall" or tool == "road" or tool == "intersection"):
		var spot := snap_vertex(cursor)
		line_between(Vector3(spot.x - size, 0.2, spot.y), Vector3(spot.x + size, 0.2, spot.y), Color("#7dff6a"))
		line_between(Vector3(spot.x, 0.2, spot.y - size), Vector3(spot.x, 0.2, spot.y + size), Color("#7dff6a"))
		any = true
	if tool.begins_with("terrain_") and cursor_valid:
		for i in 40:
			var a := cursor + Vector2.from_angle(TAU*i/40.0)*terrain_radius
			var b := cursor + Vector2.from_angle(TAU*(i+1)/40.0)*terrain_radius
			line_between(Vector3(a.x,terrain.height_at(a)+0.08,a.y),Vector3(b.x,terrain.height_at(b)+0.08,b.y),Color("#7dff6a"))
		any = true
	if not any:
		line_between(Vector3.ZERO, Vector3.ZERO, Color(0, 0, 0, 0))
	overlay.surface_end()

# --- entities --------------------------------------------------------------------------------

func current_layout() -> Dictionary:
	var outline := []
	for point in border_points:
		outline.append([point.x, point.y])
	var result := {"version": 2, "objects": entities.duplicate(true), "size": size_index, "border": outline, "time_of_day": time_of_day, "weather": weather}
	if terrain_enabled:
		result["terrain"] = terrain.encode()
	return result

func refresh_terrain_mesh(collision := true) -> void:
	selection_bounds_cache.clear()
	if is_instance_valid(sculpt_mesh):
		remove_child(sculpt_mesh)
		sculpt_mesh.queue_free()
		sculpt_mesh = null
	flat_floor_node.visible = not terrain_enabled
	if is_instance_valid(editor_spawns):
		for marker in editor_spawns.get_children():
			var at: Vector3 = marker.position
			marker.position.y = 0.05 + (terrain.surface_at(Vector2(at.x,at.z)*map_half/48.0) if terrain_enabled else 0.0)
	if terrain_enabled:
		terrain.recalculate(entities)
		sculpt_mesh = terrain.build(self, int(map_half), Color("#3e554a"), collision)
		layout_root.set_meta("terrain", terrain)
	else:
		layout_root.remove_meta("terrain")

func sculpt_here() -> void:
	var amount := terrain_strength * 0.18
	if tool == "terrain_lower":
		amount = -amount
	terrain.sculpt(cursor, terrain_radius, amount, tool, map_half)
	refresh_terrain_mesh(false)
	for i in entities.size():
		if entities[i].get("k") == "slab" and entities[i].get("t") == "fill":
			refresh_ground_visual(i)
		elif MAP_LAYOUT.TERRAIN.ground_patch(entities[i]):
			refresh_ground_visual(i)
		elif entities[i].get("k") == "prop" and not String(entities[i].get("id","")).begins_with("build_") and not MAP_LAYOUT.PONDS.PLANTS.has(entities[i].get("id")):
			apply_prop(i)

func finish_terrain_stroke() -> void:
	if not terrain_stroke:
		return
	terrain_stroke = false
	rebuild_all()
	rebuild_perimeter()

func reset_terrain() -> void:
	checkpoint()
	terrain = MAP_LAYOUT.TERRAIN.new()
	terrain_enabled = false
	rebuild_all()
	rebuild_perimeter()

func rebuild_all() -> void:
	selection_bounds_cache.clear()
	refresh_terrain_mesh()
	for child in layout_root.get_children():
		layout_root.remove_child(child)
		child.queue_free()
	built = layout_builder.build(layout_root, {"objects": entities})
	for index in built.size():
		update_floor_visibility(index)
	selection_changed()

func refresh_ground_visual(index:int) -> void:
	selection_bounds_cache.erase(index)
	for node in built[index]:
		if is_instance_valid(node):
			layout_root.remove_child(node)
			node.queue_free()
	built[index]=layout_builder.build_entity(layout_root,entities[index],entities,index)
	update_floor_visibility(index)

func rebuild_entity(index: int) -> void:
	selection_bounds_cache.erase(index)
	if terrain_enabled and (entities[index].get("k") in ["slab", "pond", "road"] or entities[index].get("id") == "build_floor"):
		rebuild_all()
		return
	for node in built[index]:
		if is_instance_valid(node):
			layout_root.remove_child(node)
			node.queue_free()
	built[index] = layout_builder.build_entity(layout_root, entities[index], entities, index)
	update_floor_visibility(index)
	if entities[index].get("k") == "pond":
		refresh_shoreline()

func refresh_shoreline() -> void:
	for index in built.size():
		if MAP_LAYOUT.PONDS.PLANTS.has(entities[index].get("id")):
			rebuild_entity(index)

func checkpoint() -> void:
	undo_stack.append(JSON.stringify(current_layout()))
	if undo_stack.size() > 120:
		undo_stack.pop_front()
	redo_stack.clear()
	dirty = true

func restore(snapshot: String) -> void:
	var parsed = JSON.parse_string(snapshot)
	if not parsed is Dictionary:
		return
	entities = parsed["objects"]
	terrain_enabled = parsed.has("terrain")
	terrain = MAP_LAYOUT.TERRAIN.new(String(parsed.get("terrain", "")))
	size_index = MAP_LAYOUT.size_index(parsed)
	border_points = MAP_LAYOUT.border_of(parsed)
	load_conditions(parsed)
	draft.clear()
	rebuild_perimeter()
	rebuild_all()

func undo() -> void:
	if undo_stack.is_empty():
		return
	redo_stack.append(JSON.stringify(current_layout()))
	restore(undo_stack.pop_back())
	dirty = true

func redo() -> void:
	if redo_stack.is_empty():
		return
	undo_stack.append(JSON.stringify(current_layout()))
	restore(redo_stack.pop_back())
	dirty = true

func add_entity(entity: Dictionary) -> int:
	entities.append(entity)
	if terrain_enabled and (entity.get("k") in ["slab", "pond", "road"] or entity.get("id") == "build_floor"):
		rebuild_all()
		return entities.size()-1
	built.append(layout_builder.build_entity(layout_root, entity, entities, entities.size() - 1))
	update_floor_visibility(entities.size() - 1)
	if entity.get("k") == "pond":
		refresh_shoreline()
	return entities.size() - 1

func new_map() -> void:
	checkpoint()
	entities.clear()
	terrain_enabled = false
	terrain = MAP_LAYOUT.TERRAIN.new()
	border_points.clear()
	draft.clear()
	size_index = 1
	load_conditions({})
	zoom = 70.0
	rebuild_perimeter()
	selection.clear()
	loaded_title = ""
	name_edit.text = ""
	rebuild_all()

func load_conditions(layout: Dictionary) -> void:
	time_of_day = CONDITIONS.setting(layout, "time_of_day")
	weather = CONDITIONS.setting(layout, "weather")
	apply_conditions()

func load_layout(layout: Dictionary, title: String) -> void:
	entities = MAP_LAYOUT.from_legacy(layout)["objects"]
	terrain_enabled = layout.has("terrain")
	terrain = MAP_LAYOUT.TERRAIN.new(String(layout.get("terrain", "")))
	size_index = MAP_LAYOUT.size_index(layout)
	border_points = MAP_LAYOUT.border_of(layout)
	load_conditions(layout)
	draft.clear()
	zoom = 70.0 if size_index == 1 else MAP_LAYOUT.SIZES[size_index] * 1.04
	rebuild_perimeter()
	undo_stack.clear()
	redo_stack.clear()
	selection.clear()
	loaded_title = title
	name_edit.text = title
	dirty = false
	rebuild_all()
	set_status("Opened \"%s\" (%d objects)." % [title, entities.size()])

func refresh_open_menu() -> void:
	var popup := open_menu.get_popup()
	popup.clear()
	var names := saved_maps.keys()
	names.sort()
	for index in range(names.size()):
		popup.add_item(String(names[index]), index)
	if names.is_empty():
		popup.add_item("(no saved maps yet)", 0)
		popup.set_item_disabled(0, true)

func open_from_menu(id: int) -> void:
	var names := saved_maps.keys()
	names.sort()
	if id < names.size():
		var title := String(names[id])
		load_layout(saved_maps[title], title)

func finish_pending_border() -> bool:
	finish_terrain_stroke()
	if (tool == "border" or OUTLINE_LABELS.has(tool)) and not draft.is_empty():
		finish_draft(true)
	return tool != "border" or draft.is_empty()

func test_current_map() -> void:
	finish_terrain_stroke()
	if finish_pending_border():
		test_requested.emit(current_layout())

func publish_map() -> void:
	var title := name_edit.text.strip_edges()
	if title.is_empty() or dirty or not saved_maps.has(title) or loaded_title != title:
		set_status("Save this map locally before publishing it.")
		return
	var layout: Dictionary = saved_maps[title]
	ask("Publish “%s” so anyone can play it?" % title, func(): publish_requested.emit(title, layout))

func save_map() -> void:
	finish_terrain_stroke()
	if not finish_pending_border():
		return
	var title := name_edit.text.strip_edges()
	if title.is_empty():
		set_status("Type a map name first.")
		return
	var replacing := saved_maps.has(title)
	var layout := current_layout()
	saved_maps[title] = layout
	loaded_title = title
	dirty = false
	map_saved.emit(title, layout)
	if FileAccess.file_exists(RECOVERY_FILE):
		DirAccess.remove_absolute(RECOVERY_FILE)
	set_status("%s \"%s\" (%d objects)." % ["Replaced" if replacing else "Saved", title, entities.size()])

func delete_map() -> void:
	var title := name_edit.text.strip_edges()
	if not saved_maps.has(title):
		set_status("That name is not a saved map.")
		return
	ask("Delete the saved map \"%s\" for good?" % title, func():
		saved_maps.erase(title)
		map_deleted.emit(title)
		set_status("Deleted \"%s\"." % title))

# --- selection and properties ----------------------------------------------------------------

func selection_changed() -> void:
	selection_bounds_cache.clear()
	selection.assign(selection.filter(func(index: int): return index >= 0 and index < entities.size() and floor_visible(entities[index]) and editable(entities[index])))
	if props_box == null:
		return
	suppress_ui = true
	var has := not selection.is_empty()
	if image_buttons != null:
		image_buttons.visible = selection.any(func(index: int): return entities[index].get("k") == "pond")
		update_texture_picker()
	for key in spin:
		spin[key][0].visible = false
	style_pick.visible = false
	light_picker.visible = false
	closed_check.visible = false
	if not has:
		prop_title.text = "Nothing selected"
	else:
		var entity: Dictionary = entities[selection[0]]
		var kind := String(entity.get("k", "prop"))
		var extra := "" if selection.size() == 1 else "  (+%d more)" % (selection.size() - 1)
		for key in ["pitch", "roll"]:
			spin[key][0].visible = kind != "pond"
			spin[key][1].value = float(entity.get(key, 0.0))
		spin["y"][1].max_value = maxf(building_max_height(entity), float(entity.get("y", 0.0))) / 0.3048
		if kind == "prop":
			prop_title.text = STREET_PROPS.label_of(String(entity["id"]))[0] + extra
			for key in ["x", "z", "y", "r", "s"]:
				spin[key][0].visible = true
				spin[key][1].value = float(entity.get(key, 1.0 if key == "s" else 0.0)) / (0.3048 if key in ["x","y","z"] else 1.0)
			light_picker.visible = STREET_PROPS.LIGHTS.LABELS.has(entity["id"]) and entity["id"] != "traffic_light"
			if light_picker.visible:
				light_picker.select(int(entity.get("light_mode", 0)))
			if PARTS.WALL_IDS.has(entity["id"]):
				spin["length"][0].visible = true
				spin["length"][1].value = float(entity.get("length", 4.0)) / 0.3048
			if STREET_PROPS.FLAG_PROPS.is_flag(String(entity["id"])):
				spin["length"][0].visible = true
				spin["length"][1].min_value = 2.0 / 0.3048
				spin["length"][1].value = float(entity.get("length", STREET_PROPS.FLAG_PROPS.DEFAULT_RADIUS)) / 0.3048
				spin["length"][0].get_child(0).text = "Radius"
				spin["s"][0].visible = false
			elif PARTS.WALL_IDS.has(entity["id"]):
				spin["length"][0].get_child(0).text = "Length"
				spin["length"][1].min_value = 0.5 / 0.3048
			if String(entity["id"]).begins_with("build_"):
				spin["s"][0].visible = false
		elif kind == "pond":
			prop_title.text = "Pond (%d points)%s" % [entity["p"].size(), extra]
		elif kind == "slab":
			prop_title.text = {"roof": "Custom roof", "floor": "Custom floor", "fill": "Image fill"}[entity["t"]] + extra
			spin["y"][0].visible = true
			spin["y"][1].value = float(entity.get("y", 0.0)) / 0.3048
		elif kind == "wall":
			prop_title.text = "Wall (%d points)%s" % [entity["p"].size(), extra]
			spin["y"][0].visible = true
			spin["y"][1].value = float(entity.get("y", 0.0)) / 0.3048
			style_pick.visible = true
			style_pick.clear()
			for key in MAP_LAYOUT.WALLS:
				style_pick.add_item(MAP_LAYOUT.WALLS[key]["label"])
				style_pick.set_item_metadata(style_pick.item_count - 1, key)
				if key == entity.get("t", "brick_low"):
					style_pick.select(style_pick.item_count - 1)
			closed_check.visible = true
			closed_check.button_pressed = bool(entity.get("closed", false))
		else:
			prop_title.text = "Road (%d points)%s" % [entity["p"].size(), extra]
			spin["s"][0].visible = true
			spin["s"][1].min_value = 3.0 / 0.3048
			spin["s"][1].suffix = "ft"
			spin["s"][1].max_value = 16.0 / 0.3048
			spin["s"][1].value = float(entity.get("w", 6.0)) / 0.3048
			closed_check.visible = true
			closed_check.text = "Sidewalks"
			closed_check.button_pressed = bool(entity.get("walk", true))
	if not has or entities[selection[0]].get("k", "prop") != "road":
		spin["s"][1].min_value = 0.3
		spin["s"][1].suffix = ""
		spin["s"][1].max_value = 3.0
		closed_check.text = "Closed loop"
	if has:
		for key in spin:
			spin[key][0].visible = spin[key][0].visible and common_property(key)
		style_pick.visible = style_pick.visible and common_property("t")
		light_picker.visible = light_picker.visible and common_property("light_mode")
		closed_check.visible = closed_check.visible and common_property("closed")
		if selection.size() > 1:
			prop_title.text = "%d objects selected · shared properties only" % selection.size()
	info.text = "%d objects on the map · %d selected" % [entities.size(), selection.size()]
	if destruction_label != null:
		destruction_label.text = destruction_description()
		glass_picker.visible = not selection.is_empty() and selection.all(func(index: int): return String(entities[index].get("id","")).begins_with("build_window"))
		if glass_picker.visible:
			glass_picker.select(["build_window","build_window_glass","build_window_damaged","build_window_reinforced"].find(entities[selection[0]].get("id")))
	suppress_ui = false

func update_texture_picker() -> void:
	var kind := ""
	if not selection.is_empty():
		var first: Dictionary = entities[selection[0]]
		if first.get("k") == "slab":
			kind = String(first.get("t", ""))
	var shown := TEXTURES.OPTIONS.has(kind) and selection.all(
		func(index: int): return entities[index].get("k") == "slab" and entities[index].get("t") == kind)
	texture_picker.visible = shown
	if not shown:
		return
	if texture_kind != kind:
		texture_kind = kind
		texture_picker.clear()
		texture_picker.add_item("Original surface")
		texture_picker.tooltip_text = "Choose a surface texture."
		texture_picker.set_item_metadata(0, "")
		for id in TEXTURES.OPTIONS[kind]:
			texture_picker.add_icon_item(TEXTURES.icon(id), TEXTURES.PRESETS[id][0])
			texture_picker.set_item_metadata(texture_picker.item_count - 1, id)
	var selected_id = entities[selection[0]].get("texture_preset", "")
	if not selection.all(func(index: int): return entities[index].get("texture_preset", "") == selected_id):
		texture_picker.select(-1)
		return
	for index in texture_picker.item_count:
		if texture_picker.get_item_metadata(index) == selected_id:
			texture_picker.select(index)
			return
	texture_picker.select(0)

func apply_texture_preset(option: int) -> void:
	if not dev_images or suppress_ui or not texture_picker.visible:
		return
	var id: String = texture_picker.get_item_metadata(option)
	checkpoint()
	for index in selection:
		if id.is_empty():
			entities[index].erase("texture_preset")
		else:
			entities[index]["texture_preset"] = id
		rebuild_entity(index)
	set_status("Original surface restored." if id.is_empty() else "Texture applied.")

func choose_image_fill() -> void:
	if not dev_images:
		return
	image_targets.assign(selection.map(func(index: int): return entities[index]).filter(func(e: Dictionary): return e.get("k") == "pond"))
	if image_targets.is_empty():
		return
	if not OS.has_feature("web"):
		image_dialog.popup_centered_ratio(0.7)
		return
	web_image_callback = JavaScriptBridge.create_callback(read_web_image_fill)
	var window := JavaScriptBridge.get_interface("window")
	window.fdfdChooseMapImage = web_image_callback
	JavaScriptBridge.eval("""
		(() => {
			const receive = window.fdfdChooseMapImage;
			delete window.fdfdChooseMapImage;
			const input = document.createElement('input');
			input.type = 'file';
			input.accept = '.png,.jpg,.jpeg,.webp';
			input.onchange = async () => {
				const file = input.files?.[0];
				if (!file) return;
				if (file.size > 8 * 1024 * 1024) {
					receive(null, '');
					return;
				}
				try { receive(new Uint8Array(await file.arrayBuffer()), file.name.split('.').pop()); }
				catch { receive(null, ''); }
			};
			input.click();
		})()
	""", true)

func read_web_image_fill(args: Array) -> void:
	if args.size() != 2 or args[0] == null or not JavaScriptBridge.is_js_buffer(args[0]):
		set_status("Choose a PNG, JPG or WebP image under 8 MB.")
		return
	apply_image_fill(JavaScriptBridge.js_buffer_to_packed_byte_array(args[0]), String(args[1]))

func read_image_fill(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAP_LAYOUT.IMAGE_FILL.MAX_INPUT:
		set_status("Choose a PNG, JPG or WebP image under 8 MB.")
		return
	apply_image_fill(file.get_buffer(file.get_length()), path.get_extension())

func apply_image_fill(bytes: PackedByteArray, extension: String) -> void:
	if not dev_images or image_targets.is_empty():
		return
	var encoded := MAP_LAYOUT.IMAGE_FILL.from_upload(bytes, extension)
	if encoded.is_empty():
		set_status("Could not open the image. Choose a PNG, JPG or WebP under 8 MB.")
		return
	var indices: Array[int] = []
	for index in entities.size():
		if image_targets.any(func(entity: Dictionary): return is_same(entity, entities[index])):
			indices.append(index)
	image_targets.clear()
	if indices.is_empty():
		return
	checkpoint()
	for index in indices:
		entities[index]["image_fill"] = encoded
		rebuild_entity(index)
	set_status("Image fill applied.")

func clear_image_fill() -> void:
	if not dev_images:
		return
	var indices := selection.filter(func(index: int): return entities[index].get("k") == "pond" and entities[index].has("image_fill"))
	if indices.is_empty():
		return
	checkpoint()
	for index in indices:
		entities[index].erase("image_fill")
		rebuild_entity(index)
	set_status("Image fill cleared.")

func property_semantic(entity: Dictionary, key: String) -> String:
	var kind := String(entity.get("k", "prop"))
	var id := String(entity.get("id", ""))
	match key:
		"x", "z", "r": return key if kind == "prop" else ""
		"y": return "height" if kind in ["prop", "wall", "slab"] else ""
		"pitch", "roll": return key if kind in ["prop", "slab"] else ""
		"s": return "road_width" if kind == "road" else ("scale" if kind == "prop" and not id.begins_with("build_") and not STREET_PROPS.FLAG_PROPS.is_flag(id) else "")
		"t": return "wall_style" if kind == "wall" else ""
		"closed": return "sidewalks" if kind == "road" else ("closed_wall" if kind == "wall" else "")
		"length": return "flag_radius" if STREET_PROPS.FLAG_PROPS.is_flag(id) else ("wall_length" if PARTS.WALL_IDS.has(id) else "")
		"light_mode": return "light_mode" if STREET_PROPS.LIGHTS.LABELS.has(id) and id != "traffic_light" else ""
	return ""

func common_property(key: String) -> bool:
	if selection.is_empty() or (selection.size() > 1 and key in ["x", "z"]):
		return false
	var semantic := property_semantic(entities[selection[0]], key)
	return not semantic.is_empty() and selection.all(func(index: int): return property_semantic(entities[index], key) == semantic)

func property_changed(key: String, value) -> void:
	if suppress_ui or not common_property(key):
		return
	checkpoint()
	for index in selection:
		var entity: Dictionary = entities[index]
		var kind := String(entity.get("k", "prop"))
		if kind == "pond" or (key == "light_mode" and not STREET_PROPS.LIGHTS.LABELS.has(entity.get("id"))):
			continue
		if key == "length" and not PARTS.WALL_IDS.has(entity.get("id")) and not STREET_PROPS.FLAG_PROPS.is_flag(String(entity.get("id", ""))):
			continue
		if kind == "road" and key == "s":
			entity["w"] = value
		elif kind == "road" and key == "closed":
			entity["walk"] = value
		elif key in ["x", "z"] and selection.size() > 1:
			continue
		else:
			entity[key] = minf(float(value), building_max_height(entity)) if key == "y" else value
		if kind == "prop" and key not in ["length", "light_mode"]:
			apply_prop(index)
		else:
			rebuild_entity(index)
	if key == "y":
		selection_changed()

func apply_prop(index: int) -> void:
	selection_bounds_cache.erase(index)
	var entity: Dictionary = entities[index]
	if terrain_enabled and MAP_LAYOUT.TERRAIN.ground_patch(entity):
		refresh_ground_visual(index)
		return
	if MAP_LAYOUT.PONDS.PLANTS.has(entity.get("id")) or (terrain_enabled and (entity.get("id") == "build_floor" or entity.get("id") in PARTS.WALL_IDS)):
		rebuild_entity(index)
		return
	var nodes: Array = built[index]
	if nodes.is_empty() or not is_instance_valid(nodes[0]):
		return
	var root := nodes[0] as Node3D
	root.position = Vector3(entity["x"], float(entity["y"]) + (terrain.prop_offset(entity) if terrain_enabled else 0.0), entity["z"])
	root.rotation = terrain.prop_rotation(entity,MAP_LAYOUT.piece_rotation(entity)) if terrain_enabled else MAP_LAYOUT.piece_rotation(entity)
	update_floor_visibility(index)
	var scl := float(entity["s"])
	var old_scale := root.scale.x
	root.scale = Vector3.ONE * scl
	if root.has_meta("keep_radius") and old_scale != 0.0:
		root.set_meta("keep_radius", float(root.get_meta("keep_radius")) * scl / old_scale)

func delete_selection() -> void:
	if selection.is_empty():
		return
	if selection.size() >= 10:
		var snapshot := selection.duplicate()
		ask("Delete %d selected objects? You can undo this action." % snapshot.size(), func():
			if selection == snapshot:
				delete_selected_confirmed()
			else:
				set_status("Selection changed; deletion cancelled."))
		return
	delete_selected_confirmed()

func delete_selected_confirmed() -> void:
	if selection.is_empty():
		return
	checkpoint()
	var doomed := selection.duplicate()
	doomed.sort()
	doomed.reverse()
	for index in doomed:
		for node in built[index]:
			if is_instance_valid(node):
				layout_root.remove_child(node)
				node.queue_free()
		entities.remove_at(index)
		built.remove_at(index)
	selection.clear()
	rebuild_all()

func copy_selection() -> void:
	clipboard.clear()
	for index in selection:
		clipboard.append(entities[index].duplicate(true))
	set_status("Copied %d object(s)." % clipboard.size())

func entity_centre(entity: Dictionary) -> Vector2:
	if entity.get("k", "prop") == "prop":
		return Vector2(entity["x"], entity["z"])
	var points := MAP_LAYOUT.points_of(entity)
	var total := Vector2.ZERO
	for point in points:
		total += point
	return total / maxf(points.size(), 1.0)

func shift_entity(entity: Dictionary, offset: Vector2) -> void:
	if entity.get("k", "prop") == "prop":
		entity["x"] = float(entity["x"]) + offset.x
		entity["z"] = float(entity["z"]) + offset.y
	else:
		for point in entity["p"]:
			point[0] = float(point[0]) + offset.x
			point[1] = float(point[1]) + offset.y

func paste(at: Vector2, snap_it := true) -> void:
	if clipboard.is_empty():
		return
	checkpoint()
	var centre := Vector2.ZERO
	for entity in clipboard:
		centre += entity_centre(entity)
	centre /= clipboard.size()
	var offset := (snap_value(at) if snap_it else at) - centre
	selection.clear()
	for entity in clipboard:
		if entity.get("k", "prop") == "prop" and STREET_PROPS.FLAG_PROPS.is_flag(String(entity.get("id", ""))) and flag_placed(String(entity["id"])):
			continue
		var copy: Dictionary = entity.duplicate(true)
		shift_entity(copy, offset)
		selection.append(add_entity(copy))
	selection_changed()

func duplicate_selection() -> void:
	copy_selection()
	if clipboard.is_empty():
		return
	var centre := Vector2.ZERO
	for entity in clipboard:
		centre += entity_centre(entity)
	paste(centre / clipboard.size() + Vector2(snap_size * 2.0 + 1.0, snap_size * 2.0 + 1.0), false)

func rotate_selection(degrees: float) -> void:
	if tool == "place":
		place_rot = fmod(place_rot + degrees, 360.0)
		return
	if selection.is_empty():
		return
	checkpoint()
	for index in selection:
		var entity: Dictionary = entities[index]
		if entity.get("k", "prop") == "prop":
			entity["r"] = fmod(float(entity["r"]) + degrees, 360.0)
			apply_prop(index)
		else:
			var centre := entity_centre(entity)
			for point in entity["p"]:
				var turned := (Vector2(point[0], point[1]) - centre).rotated(deg_to_rad(degrees)) + centre
				point[0] = snappedf(turned.x, 0.05)
				point[1] = snappedf(turned.y, 0.05)
			rebuild_entity(index)
	selection_changed()

func nudge_selection(offset: Vector2) -> void:
	if selection.is_empty():
		return
	checkpoint()
	for index in selection:
		shift_entity(entities[index], offset)
		if entities[index].get("k", "prop") == "prop":
			apply_prop(index)
		else:
			rebuild_entity(index)
	selection_changed()

func change_height(amount: float) -> void:
	if tool == "place" or selection.is_empty():
		return
	checkpoint()
	for index in selection:
		if entities[index].get("k") == "pond":
			continue
		entities[index]["y"] = clampf(float(entities[index].get("y", 0.0)) + amount, 0.0, building_max_height(entities[index]))
		if entities[index].get("k", "prop") == "prop":
			apply_prop(index)
		else:
			rebuild_entity(index)
	selection_changed()

func change_scale(factor: float) -> void:
	if selection.is_empty():
		return
	checkpoint()
	for index in selection:
		if entities[index].get("k", "prop") == "prop" and not String(entities[index]["id"]).begins_with("build_"):
			entities[index]["s"] = clampf(float(entities[index]["s"]) * factor, 0.3, 3.0)
			apply_prop(index)
	selection_changed()

# --- picking ---------------------------------------------------------------------------------

func distance_to_polyline(point: Vector2, points: Array[Vector2]) -> float:
	var best := INF
	for index in range(points.size() - 1):
		best = minf(best, Geometry2D.get_closest_point_to_segment(point, points[index], points[index + 1]).distance_to(point))
	return best

func pick(screen: Vector2) -> int:
	var origin := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	var best := -1
	var best_score := INF
	var road_plane = Plane(Vector3.UP, 0.02).intersects_ray(origin, direction)
	for index in range(entities.size()):
		var entity: Dictionary = entities[index]
		if not floor_visible(entity) or not editable(entity):
			continue
		var kind := String(entity.get("k", "prop"))
		var score := INF
		if kind == "prop":
			var hit = entity_bounds(index).intersects_ray(origin, direction)
			if hit != null:
				score = origin.distance_to(hit)
		elif kind in ["slab", "pond"]:
			var centre := entity_centre(entity)
			var pivot := Vector3(centre.x, float(entity.get("y", 0.0)), centre.y)
			var basis := Basis.from_euler(MAP_LAYOUT.piece_rotation(entity))
			var hit = Plane(basis.y, pivot).intersects_ray(origin, direction)
			if hit != null:
				var local: Vector3 = basis.inverse() * (hit - pivot) + pivot
				if Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), PackedVector2Array(MAP_LAYOUT.points_of(entity))):
					score = origin.distance_to(hit)
		elif kind == "wall":
			var style: Dictionary = MAP_LAYOUT.WALLS.get(String(entity.get("t", "brick_low")), MAP_LAYOUT.WALLS["brick_low"])
			var points := MAP_LAYOUT.points_of(entity)
			if bool(entity.get("closed", false)) and points.size() > 2:
				points.append(points[0])
			var wall_plane = ground_point(screen, float(entity.get("y", 0.0)) + float(style["h"]) * 0.5)
			if wall_plane != null and distance_to_polyline(Vector2(wall_plane.x, wall_plane.z), points) < float(style["t"]) * 0.5 + 0.45:
				score = origin.distance_to(wall_plane)
		elif kind == "road" and road_plane != null:
			var reach := float(entity.get("w", 6.0)) * 0.5
			if distance_to_polyline(Vector2(road_plane.x, road_plane.z), MAP_LAYOUT.points_of(entity)) < reach:
				score = 1000.0 + origin.distance_to(road_plane)
		if score < best_score:
			best_score = score
			best = index
	return best

func handle_at(screen: Vector2) -> Array:
	if selection.size() != 1:
		return []
	for index in selection:
		var entity: Dictionary = entities[index]
		if entity.get("k", "prop") == "prop":
			continue
		var points := MAP_LAYOUT.points_of(entity)
		for vertex in range(points.size()):
			var world := Vector3(points[vertex].x, float(entity.get("y", 0.0)), points[vertex].y)
			if camera.is_position_behind(world):
				continue
			if camera.unproject_position(world).distance_to(screen) < 13.0:
				return [index, vertex]
	return []

func segment_at(screen: Vector2) -> Array:
	var hit = ground_point(screen, 0.3)
	if hit == null:
		return []
	var point := Vector2(hit.x, hit.z)
	for index in selection:
		var entity: Dictionary = entities[index]
		if entity.get("k", "prop") == "prop":
			continue
		var points := MAP_LAYOUT.points_of(entity)
		for vertex in range(points.size() - 1):
			var closest := Geometry2D.get_closest_point_to_segment(point, points[vertex], points[vertex + 1])
			if closest.distance_to(point) < 1.2:
				return [index, vertex, closest]
	return []

# --- input -----------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		handle_mouse_button(event)
	elif event is InputEventMouseMotion:
		handle_mouse_motion(event)
	elif event is InputEventKey and event.pressed and not event.echo:
		handle_key(event)

func handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if event.pressed:
			var factor := 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14
			if top_down:
				zoom = clampf(zoom * factor, 10.0, maxf(130.0, map_half * 2.2))
			else:
				camera.position += -camera.global_transform.basis.z * (4.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -4.0)
		return
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		panning = event.pressed
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			if tool == "border" and not draft.is_empty():
				finish_draft(true)
			elif tool == "wall" or tool == "road":
				if draft.size() >= 2:
					finish_draft(true)
				else:
					finish_draft(false)
					set_tool("select")
			elif tool == "place" or tool == "intersection" or tool == "room" or OUTLINE_LABELS.has(tool):
				set_tool("select")
			elif not top_down:
				looking = true
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif looking:
			looking = false
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not event.pressed:
		if left_panning:
			left_panning = false
			return
		finish_terrain_stroke()
		if border_corner >= 0:
			finish_border_drag()
		end_drag()
		return
	get_viewport().gui_release_focus()
	var mouse := event.position
	if tool == "pan" or Input.is_physical_key_pressed(KEY_SPACE):
		left_panning = true
		return
	match tool:
		"terrain_raise", "terrain_lower", "terrain_smooth", "terrain_flatten":
			if cursor_valid and build_level == 0.0 and dev_images:
				checkpoint()
				terrain_enabled = true
				terrain.recalculate(entities)
				terrain_stroke = true
				terrain_tick = 0.0
				sculpt_here()
		"select": begin_select(mouse, event)
		"room": click_room(mouse)
		"place": place_here()
		"wall", "road", "draw_floor", "draw_roof", "draw_pond", "draw_fill": add_draft_point(mouse)
		"border": click_border(mouse)
		"intersection": drop_intersection()

func handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if looking:
		fly_yaw -= event.relative.x * 0.003
		fly_pitch = clampf(fly_pitch - event.relative.y * 0.003, -1.5, 1.5)
		return
	if panning or left_panning:
		if top_down:
			var per_pixel := zoom / get_viewport().get_visible_rect().size.y
			focus -= Vector2(event.relative.x, event.relative.y) * per_pixel
			focus = focus.clamp(Vector2(-map_half, -map_half), Vector2(map_half, map_half))
		else:
			camera.position -= camera.global_transform.basis.x * event.relative.x * 0.05 - camera.global_transform.basis.y * event.relative.y * 0.05
		return
	if border_corner >= 0:
		var hit = ground_point(event.position, 0.0)
		if hit != null:
			border_cursor = border_position(Vector2(hit.x, hit.z))
	elif not drag.is_empty():
		update_drag(event.position)

func handle_key(event: InputEventKey) -> void:
	var ctrl := event.ctrl_pressed or event.meta_pressed
	match event.keycode:
		KEY_1: set_tool("select")
		KEY_2: set_tool("wall")
		KEY_3: set_tool("road")
		KEY_4: set_tool("intersection")
		KEY_5: set_tool("border")
		KEY_H: set_tool("pan")
		KEY_TAB: toggle_view()
		KEY_G: snap_check.button_pressed = not snap_on
		KEY_ESCAPE:
			if not draft.is_empty():
				finish_draft(false)
			elif tool != "select":
				set_tool("select")
			else:
				selection.clear()
				selection_changed()
		KEY_ENTER, KEY_KP_ENTER: finish_draft(true)
		KEY_DELETE, KEY_BACKSPACE: delete_selection()
		KEY_Q: rotate_selection(-90.0 if event.shift_pressed else -15.0)
		KEY_E: rotate_selection(90.0 if event.shift_pressed else 15.0)
		KEY_PAGEUP: change_height(0.25)
		KEY_PAGEDOWN: change_height(-0.25)
		KEY_BRACKETLEFT: change_scale(0.9)
		KEY_BRACKETRIGHT: change_scale(1.1)
		KEY_LEFT: nudge_selection(Vector2(-snap_size, 0))
		KEY_RIGHT: nudge_selection(Vector2(snap_size, 0))
		KEY_UP: nudge_selection(Vector2(0, -snap_size))
		KEY_DOWN: nudge_selection(Vector2(0, snap_size))
		KEY_Z:
			if ctrl:
				redo() if event.shift_pressed else undo()
		KEY_Y:
			if ctrl:
				redo()
		KEY_C:
			if ctrl:
				copy_selection()
		KEY_V:
			if ctrl:
				paste(cursor if cursor_valid else Vector2.ZERO)
		KEY_D:
			if ctrl:
				duplicate_selection()
		KEY_S:
			if ctrl:
				save_map()
		KEY_A:
			if ctrl:
				select_visible_entities()

# --- select / drag ---------------------------------------------------------------------------

func begin_select(mouse: Vector2, event: InputEventMouseButton) -> void:
	var handle := [] if event.shift_pressed else handle_at(mouse)
	if not handle.is_empty():
		if event.ctrl_pressed:
			var entity: Dictionary = entities[handle[0]]
			var minimum := 3 if entity.get("k") in ["slab", "pond"] else 2
			if entity["p"].size() > minimum:
				var points: Array = entity["p"].duplicate(true)
				points.remove_at(handle[1])
				if not valid_slab_edit(entity, points):
					return
				checkpoint()
				entity["p"] = points
				rebuild_entity(handle[0])
			return
		checkpoint()
		drag = {"kind": "vertex", "entity": handle[0], "vertex": handle[1], "moved": false}
		return
	if event.alt_pressed:
		var segment := segment_at(mouse)
		if not segment.is_empty():
			var entity: Dictionary = entities[segment[0]]
			var spot: Vector2 = snap_value(segment[2])
			var points: Array = entity["p"].duplicate(true)
			points.insert(segment[1] + 1, [spot.x, spot.y])
			if not valid_slab_edit(entity, points):
				return
			checkpoint()
			entity["p"] = points
			rebuild_entity(segment[0])
			drag = {"kind": "vertex", "entity": segment[0], "vertex": segment[1] + 1, "moved": false}
			return
	var hit := pick(mouse)
	if hit < 0:
		if not event.shift_pressed and not event.ctrl_pressed and not event.alt_pressed:
			left_panning = true
		if not event.shift_pressed:
			selection.clear()
			selection_changed()
		return
	if event.shift_pressed:
		if selection.has(hit):
			selection.erase(hit)
		else:
			selection.append(hit)
	else:
		selection.assign([hit])
		var group = entities[hit].get("editor_group", "")
		if group != "":
			for i in entities.size():
				if i != hit and entities[i].get("editor_group", "") == group and editable(entities[i]) and floor_visible(entities[i]):
					selection.append(i)
	selection_changed()
	if selection.is_empty() or event.shift_pressed:
		return
	var level := float(entities[hit].get("y", 0.0))
	var start = ground_point(mouse, level)
	if start == null:
		return
	checkpoint()
	var originals := {}
	for index in selection:
		var entity: Dictionary = entities[index]
		originals[index] = entity.duplicate(true)
	drag = {"kind": "move", "start": Vector2(start.x, start.z), "level": level, "orig": originals, "moved": false}

func valid_slab_edit(entity: Dictionary, points: Array) -> bool:
	if entity.get("k") not in ["slab", "pond"]:
		return true
	var outline := PackedVector2Array(MAP_LAYOUT.points_of({"p": points}))
	return MAP_LAYOUT.valid_border(outline, map_half)

func update_drag(mouse: Vector2) -> void:
	if drag["kind"] == "vertex":
		var entity: Dictionary = entities[drag["entity"]]
		var hit = ground_point(mouse, float(entity.get("y", 0.0)))
		if hit == null:
			return
		var spot := snap_vertex(Vector2(hit.x, hit.z), drag["entity"], drag["vertex"])
		var points: Array = entity["p"].duplicate(true)
		points[drag["vertex"]] = [spot.x, spot.y]
		if not valid_slab_edit(entity, points):
			return
		entity["p"] = points
		drag["moved"] = true
		rebuild_entity(drag["entity"])
		return
	var hit = ground_point(mouse, drag["level"])
	if hit == null:
		return
	var delta := Vector2(hit.x, hit.z) - Vector2(drag["start"])
	var originals: Dictionary = drag["orig"]
	var first_index: int = originals.keys()[0]
	var anchor := entity_centre(originals[first_index])
	var target := snap_value(anchor + delta)
	var offset := target - anchor
	if offset == Vector2.ZERO and not drag["moved"]:
		return
	drag["moved"] = true
	for index in originals:
		var entity: Dictionary = entities[index]
		var original: Dictionary = originals[index]
		if entity.get("k", "prop") == "prop":
			entity["x"] = float(original["x"]) + offset.x
			entity["z"] = float(original["z"]) + offset.y
			if stack_on and originals.size() == 1 and not String(entity["id"]).begins_with("build_") and not MAP_LAYOUT.PONDS.PLANTS.has(entity["id"]):
				entity["y"] = surface_height(Vector2(entity["x"], entity["z"]), bodies_of(built[index])) - (terrain.prop_offset(entity) if terrain_enabled else 0.0)
			apply_prop(index)
		else:
			for point_index in range(entity["p"].size()):
				entity["p"][point_index] = [float(original["p"][point_index][0]) + offset.x, float(original["p"][point_index][1]) + offset.y]
			rebuild_entity(index)
	selection_changed()

func end_drag() -> void:
	if drag.is_empty():
		return
	if not drag["moved"] and not undo_stack.is_empty():
		undo_stack.pop_back()
	drag = {}

# --- placing / drawing -----------------------------------------------------------------------

func place_here() -> void:
	if place_id == "" or not cursor_valid:
		return
	if STREET_PROPS.FLAG_PROPS.is_flag(place_id) and flag_placed(place_id):
		set_status("Only one %s is allowed per map. Select it to move or delete it." % STREET_PROPS.label_of(place_id)[0])
		return
	checkpoint()
	var at := snap_value(cursor)
	var height := placement_height(at, bodies_of(ghost_root.get_children()))
	var fresh := {"k": "prop", "id": place_id, "x": at.x, "y": height, "z": at.y, "r": place_rot, "s": 1.0}
	if terrain_enabled:
		if height >= PARTS.STORY_HEIGHT - 0.1 or build_level > 0:
			fresh["on_floor"] = true
		fresh["y"] = height - terrain.prop_offset(fresh)
	if STREET_PROPS.FLAG_PROPS.is_flag(place_id):
		fresh["length"] = STREET_PROPS.FLAG_PROPS.DEFAULT_RADIUS
	var index := add_entity(fresh)
	selection = [index]
	if brush_mode and place_id in ["grass_tile","dirt_tile","rubble_tile","tree_sapling","tree_birch","tree_maple","tree_pine","shore_grass","shore_reeds","shore_flowers"]:
		for n in 4:
			var copy: Dictionary = fresh.duplicate(true)
			copy["x"] = clampf(at.x + randf_range(-3.0,3.0), -map_half, map_half)
			copy["z"] = clampf(at.y + randf_range(-3.0,3.0), -map_half, map_half)
			copy["r"] = randf_range(0.0,360.0)
			selection.append(add_entity(copy))
	selection_changed()

func flag_placed(id: String) -> bool:
	return entities.any(func(entity: Dictionary): return entity.get("k", "prop") == "prop" and entity.get("id") == id)

func click_room(mouse: Vector2) -> void:
	var hit = ground_point(mouse, build_level)
	if hit == null:
		return
	var spot := snap_value(Vector2(hit.x, hit.z)).clamp(Vector2(-map_half,-map_half),Vector2(map_half,map_half))
	if draft.is_empty():
		draft.append(spot)
		return
	var first: Vector2 = draft[0]
	var lo := Vector2(minf(first.x,spot.x),minf(first.y,spot.y))
	var hi := Vector2(maxf(first.x,spot.x),maxf(first.y,spot.y))
	if hi.x-lo.x < 4.0 or hi.y-lo.y < 3.0:
		set_status("Room needs at least 13 ft wide and 10 ft deep.")
		return
	if build_level >= TOP_LEVEL:
		set_status("Choose a story below the roof level.")
		return
	checkpoint()
	var mid := (lo.x+hi.x)*0.5
	var gap := 3.0
	var wall := {"k":"wall","t":"build_wall","y":build_level,"closed":false,"p":[[mid+gap*0.5,lo.y],[hi.x,lo.y],[hi.x,hi.y],[lo.x,hi.y],[lo.x,lo.y],[mid-gap*0.5,lo.y]]}
	var wall_index := add_entity(wall)
	var door_index := add_entity({"k":"prop","id":"build_doorway","x":mid,"z":lo.y,"y":build_level,"r":0.0,"s":1.0,"length":gap})
	selection = [wall_index,door_index]
	draft.clear()
	selection_changed()
	set_status("Room created with doorway. Draw another room or select an object.")

func add_draft_point(mouse: Vector2) -> void:
	var outline := OUTLINE_LABELS.has(tool)
	var level := build_level if tool in ["wall", "draw_floor", "draw_roof"] else 0.0
	var hit = ground_point(mouse, level)
	if hit == null:
		return
	var point := Vector2(hit.x, hit.z)
	var spot := outline_snap(point) if outline else snap_vertex(point)
	spot = spot.clamp(Vector2(-map_half, -map_half), Vector2(map_half, map_half))
	if (tool == "wall" or outline) and draft.size() >= 3 and spot.distance_to(draft[0]) < 0.6:
		finish_draft(true, true)
		return
	if not draft.is_empty() and spot.distance_to(draft[-1]) < 0.05:
		return
	draft.append(spot)

func border_position(point: Vector2) -> Vector2:
	return snap_value(point).clamp(Vector2(-map_half, -map_half), Vector2(map_half, map_half))

func click_border(mouse: Vector2) -> void:
	var hit = ground_point(mouse, 0.0)
	if hit == null:
		return
	var spot := border_position(Vector2(hit.x, hit.z))
	if draft.is_empty():
		for index in border_points.size():
			var point := border_points[index]
			if camera.unproject_position(Vector3(point.x, 0, point.y)).distance_to(mouse) <= 12.0:
				border_corner = index
				border_cursor = point
				return
	elif draft.size() >= 3 and spot.distance_to(draft[0]) < 0.6:
		finish_draft(true)
		return
	if draft.size() < 64 and (draft.is_empty() or spot.distance_to(draft[-1]) >= 0.1):
		draft.append(spot)

func finish_border_drag() -> void:
	var points := border_points.duplicate()
	points[border_corner] = border_cursor
	border_corner = -1
	if points != border_points:
		set_border(points)

func set_border(points: PackedVector2Array) -> bool:
	if not MAP_LAYOUT.valid_border(points, map_half):
		set_status("A border needs at least three corners and a closed outline without crossings.")
		return false
	checkpoint()
	border_points = points
	rebuild_perimeter()
	set_status("Urban border applied. Drag a corner to adjust it.")
	return true

func finish_draft(commit: bool, closed := false) -> void:
	if tool == "room":
		draft.clear()
		return
	if tool == "border":
		if not commit or (not draft.is_empty() and set_border(PackedVector2Array(draft))):
			draft.clear()
		return
	var outline := OUTLINE_LABELS.has(tool)
	if commit and outline and not MAP_LAYOUT.valid_border(PackedVector2Array(draft), map_half):
		set_status("The outline needs 3–64 corners without crossing edges.")
		return
	if commit and draft.size() >= 2:
		checkpoint()
		var points := []
		for point in draft:
			points.append([point.x, point.y])
		var entity := {}
		if tool == "wall":
			entity = {"k": "wall", "t": wall_style, "p": points, "closed": closed}
			entity["y"] = minf(build_level, building_max_height(entity))
		elif tool == "draw_pond":
			entity = {"k": "pond", "p": points}
		elif tool == "draw_fill" and dev_images:
			entity = {"k": "slab", "t": "fill", "p": points, "y": 0.0, "texture_preset": "dirt"}
		elif outline:
			entity = {"k": "slab", "t": "roof" if tool == "draw_roof" else "floor", "p": points, "y": build_level}
		else:
			entity = {"k": "road", "t": road_type, "w": road_width, "p": points, "walk": road_walk}
		var index := add_entity(entity)
		if tool == "road" and not terrain_enabled:
			for other in range(entities.size() - 1): # roads that now meet this one need new crosswalks
				if entities[other].get("k", "") == "road":
					rebuild_entity(other)
		selection = [index]
		selection_changed()
	draft.clear()

func drop_intersection() -> void:
	if not cursor_valid:
		return
	checkpoint()
	var centre := snap_value(cursor)
	var reach := 24.0
	var first := add_entity({"k": "road", "t": road_type, "w": road_width, "walk": road_walk,
		"p": [[centre.x - reach, centre.y], [centre.x + reach, centre.y]]})
	var second := add_entity({"k": "road", "t": road_type, "w": road_width, "walk": road_walk,
		"p": [[centre.x, centre.y - reach], [centre.x, centre.y + reach]]})
	for index in range(entities.size()):
		if not terrain_enabled and entities[index].get("k", "") == "road":
			rebuild_entity(index)
	selection = [first, second]
	selection_changed()

func change_glass(index: int) -> void:
	if suppress_ui or selection.is_empty():
		return
	checkpoint()
	for i in selection:
		if String(entities[i].get("id","")).begins_with("build_window"):
			entities[i]["id"] = ["build_window","build_window_glass","build_window_damaged","build_window_reinforced"][index]
	rebuild_all()

func feet_text(meters: float) -> String:
	var inches := roundi(absf(meters) / 0.0254)
	return "%s%d ft %d in" % ["-" if meters < 0 else "", floori(inches / 12.0), inches % 12]

func remember_asset(id: String) -> void:
	recent_ids.erase(id)
	recent_ids.push_front(id)
	if recent_ids.size() > 20:
		recent_ids.pop_back()
	editor_prefs.set_value("assets","recent",recent_ids)
	editor_prefs.save(PREF_FILE)

func toggle_favorite() -> void:
	if place_id.is_empty():
		set_status("Select an asset first.")
		return
	if favorite_ids.has(place_id):
		favorite_ids.erase(place_id)
	else:
		favorite_ids.append(place_id)
	editor_prefs.set_value("assets","favorites",favorite_ids)
	editor_prefs.save(PREF_FILE)
	set_status("Favorites updated.")
	if category_pick.selected == 0:
		fill_palette(0)

func editable(entity: Dictionary) -> bool:
	return not entity.get("editor_locked",false) and (not story_lock or absf(float(entity.get("y",0.0))-build_level)<0.2)

func group_selection() -> void:
	if selection.size() < 2:
		return
	checkpoint()
	var id := str(Time.get_ticks_usec())
	for i in selection:
		entities[i]["editor_group"] = id
	set_status("Grouped %d objects." % selection.size())

func ungroup_selection() -> void:
	if selection.is_empty():
		return
	checkpoint()
	for i in selection:
		entities[i].erase("editor_group")

func lock_selection() -> void:
	if selection.is_empty():
		return
	checkpoint()
	for i in selection:
		entities[i]["editor_locked"] = true
	selection.clear()
	selection_changed()

func unlock_all() -> void:
	checkpoint()
	for entity in entities:
		entity.erase("editor_locked")
	set_status("All objects unlocked.")

func align_selection(x_axis: bool) -> void:
	if selection.size() < 2:
		return
	checkpoint()
	var first := entity_centre(entities[selection[0]])
	for i in selection:
		var point := entity_centre(entities[i])
		shift_entity(entities[i],Vector2(first.x-point.x,0) if x_axis else Vector2(0,first.y-point.y))
	rebuild_all()

func measure_selection() -> void:
	if selection.size() < 2:
		set_status("Select two objects to measure their center distance.")
		return
	set_status("Distance: " + feet_text(entity_centre(entities[selection[0]]).distance_to(entity_centre(entities[selection[1]]))))

func replace_selection() -> void:
	if selection.is_empty():
		return
	checkpoint()
	var count := 0
	for i in selection:
		var entity: Dictionary = entities[i]
		var id := String(entity.get("id",""))
		if REPLACEMENTS.has(id):
			entity["id"] = REPLACEMENTS[id]
			count += 1
	rebuild_all()
	set_status("Replaced %d objects with destructible variants." % count)

func destruction_description() -> String:
	if selection.is_empty():
		return ""
	var id := String(entities[selection[0]].get("id",""))
	if id.begins_with("glass_") or id.begins_with("break_") or id.begins_with("build_window_"):
		return "Destructible • " + ("Reinforced glass: 3 hits" if id == "build_window_reinforced" else "Material-specific durability")
	return "Use Replace destructible for supported objects."

func save_template() -> void:
	if selection.is_empty():
		return
	copy_selection()
	editor_prefs.set_value("templates","latest",clipboard.duplicate(true))
	editor_prefs.save(PREF_FILE)
	set_status("Building template saved.")

func place_template() -> void:
	clipboard = editor_prefs.get_value("templates","latest",[])
	paste(cursor if cursor_valid else focus)

func write_recovery() -> void:
	var file := FileAccess.open(RECOVERY_FILE,FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"title":name_edit.text,"layout":current_layout()}))

func recover_autosave() -> void:
	if not FileAccess.file_exists(RECOVERY_FILE):
		set_status("No autosave is available.")
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(RECOVERY_FILE))
	if data is Dictionary and data.get("layout") is Dictionary:
		ask("Restore the unsaved editor recovery copy?",func():
			load_layout(data["layout"],String(data.get("title","Recovered map")))
			dirty = true)

func editor_command(id: int) -> void:
	match id:
		0:
			var valid := MAP_LAYOUT.valid_published(current_layout())
			set_status(("Map structure valid" if valid else "Map requires validation") + (" • High object count; performance may suffer" if entities.size() > 350 else " • %d objects" % entities.size()))
		1: recover_autosave()
		2: left_panel.visible = not left_panel.visible
		3: right_panel.visible = not right_panel.visible
		4,5:
			var width := clampf(left_panel.offset_right + (30 if id == 4 else -30),230.0,360.0)
			left_panel.offset_right = width
			right_panel.offset_left = -width
			mini_panel.offset_left = -width
		6:
			story_lock = not story_lock
			selection_changed()
			set_status("Active-story lock " + ("ON" if story_lock else "OFF"))
		7: export_map_json()
		8: import_map_json()

# Editor-only visual theme; gameplay menus and map data are unaffected.
func editor_style(fill: Color, edge: Color, radius: int = 5, inset: int = 7) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = inset
	style.content_margin_right = inset
	style.content_margin_top = inset
	style.content_margin_bottom = inset
	return style

func editor_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 14
	var ink := Color("#e5f1fb")
	var muted := Color("#9bb5ca")
	var edge := Color("#42617d")
	var panel := editor_style(Color("#20364a"), edge, 7, 9)
	theme.set_stylebox("panel","PanelContainer",panel)
	for type in ["Button","OptionButton","MenuButton"]:
		theme.set_stylebox("normal",type,editor_style(Color("#2b455d"),edge,5,5))
		theme.set_stylebox("hover",type,editor_style(Color("#386382"),Color("#73b8ec"),5,5))
		theme.set_stylebox("pressed",type,editor_style(Color("#215e91"),Color("#7fcaff"),5,5))
		theme.set_stylebox("disabled",type,editor_style(Color("#25394a"),Color("#334d62"),5,5))
		theme.set_stylebox("focus",type,editor_style(Color(0,0,0,0),Color("#8ccfff"),5,5))
		for color_name in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			theme.set_color(color_name,type,ink)
		theme.set_color("font_disabled_color",type,muted.darkened(0.3))
	theme.set_stylebox("normal","LineEdit",editor_style(Color("#132639"),edge,5,6))
	theme.set_stylebox("focus","LineEdit",editor_style(Color("#182f44"),Color("#7dc7fb"),5,6))
	theme.set_color("font_color","LineEdit",ink)
	theme.set_color("font_placeholder_color","LineEdit",muted)
	theme.set_color("caret_color","LineEdit",Color("#8ecfff"))
	theme.set_color("selection_color","LineEdit",Color("#25689b"))
	theme.set_stylebox("panel","ItemList",editor_style(Color("#14283b"),edge,5,4))
	theme.set_stylebox("selected","ItemList",editor_style(Color("#225f8e"),Color("#6eb6ed"),5,4))
	theme.set_stylebox("selected_focus","ItemList",editor_style(Color("#286fa5"),Color("#80c7ff"),5,4))
	theme.set_color("font_color","ItemList",ink)
	theme.set_color("font_selected_color","ItemList",Color.WHITE)
	theme.set_constant("v_separation","ItemList",5)
	theme.set_constant("icon_margin","ItemList",7)
	theme.set_color("font_color","Label",ink)
	theme.set_color("font_color","CheckBox",ink)
	theme.set_color("font_hover_color","CheckBox",Color("#89c8f4"))
	theme.set_constant("separation","VBoxContainer",6)
	theme.set_constant("separation","HBoxContainer",6)
	theme.set_constant("h_separation","GridContainer",6)
	theme.set_constant("v_separation","GridContainer",6)
	theme.set_stylebox("panel","PopupMenu",editor_style(Color("#20364a"),edge,5,6))
	theme.set_stylebox("hover","PopupMenu",editor_style(Color("#286fa5"),Color("#80c7ff"),4,4))
	theme.set_color("font_color","PopupMenu",ink)
	return theme

func style_heading(label: Label) -> void:
	label.add_theme_font_size_override("font_size",16)
	label.add_theme_color_override("font_color",Color("#a4d8ff"))

func section_label(parent: Control, value: String) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size",12)
	label.add_theme_color_override("font_color",Color("#92b6d4"))
	parent.add_child(label)

func accent_button(button: Button, color: Color) -> void:
	button.add_theme_stylebox_override("normal",editor_style(color,color.lightened(0.3),5,6))
	button.add_theme_stylebox_override("hover",editor_style(color.lightened(0.15),Color("#a5d7fb"),5,6))
	button.add_theme_stylebox_override("pressed",editor_style(color.darkened(0.12),Color("#8ecfff"),5,6))

func export_map_json() -> void:
	if not finish_pending_border():
		return
	var title := name_edit.text.strip_edges()
	if title.is_empty():
		title = "Untitled map"
	var data := JSON.stringify({"title": title, "layout": current_layout()}, "\t")
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(data.to_utf8_buffer(), title.validate_filename() + ".json", "application/json")
		set_status("Exported " + title + " as JSON.")
	else:
		var path := "user://" + title.validate_filename() + ".json"
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_string(data)
			set_status("Exported to " + ProjectSettings.globalize_path(path))

func import_map_json() -> void:
	if not OS.has_feature("web"):
		set_status("JSON import is available in the browser editor.")
		return
	web_map_callback = JavaScriptBridge.create_callback(receive_map_json)
	var window := JavaScriptBridge.get_interface("window")
	window.fdfdImportMap = web_map_callback
	JavaScriptBridge.eval("""
		(() => {
			const receive = window.fdfdImportMap;
			delete window.fdfdImportMap;
			const input = document.createElement('input');
			input.type = 'file';
			input.accept = '.json,application/json';
			input.onchange = async () => {
				const file = input.files?.[0];
				if (!file) return;
				if (file.size > 10 * 1024 * 1024) { receive(""); return; }
				try { receive(await file.text()); } catch (error) { console.error("Map import failed", error); receive(""); }
			};
			input.click();
		})()
	""", true)

func receive_map_json(args: Array) -> void:
	if args.size() != 1:
		return
	call_deferred("apply_imported_map_json", String(args[0]))

func apply_imported_map_json(data: String) -> void:
	var parsed = JSON.parse_string(data)
	if not parsed is Dictionary or not parsed.get("layout") is Dictionary or not MAP_LAYOUT.valid_published(parsed["layout"]):
		set_status("Invalid map JSON or map exceeds layout limits.")
		return
	var title := String(parsed.get("title", "Imported map")).strip_edges().left(40)
	if title.is_empty():
		title = "Imported map"
	var count: int = parsed["layout"]["objects"].size()
	ask("Open imported map \"%s\" (%d objects)? Current unsaved edits will be replaced. Saved maps remain unchanged." % [title, count], func():
		load_layout(parsed["layout"], title)
		dirty = true
		set_status("Imported %s (%d objects). Use Save map to save it." % [title, entities.size()]))
