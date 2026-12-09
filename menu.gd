extends Control

const ROOM_LOBBY := preload("res://multiplayer_lobby.gd")
const PAINT_BUTTON := preload("res://paint_swipe_button.gd")
const STREET_PROPS := preload("res://street_props.gd")
const MAP_EDITOR := preload("res://map_editor.gd")
const ARENA := preload("res://arena.tscn")
const CHARACTER_PREVIEW := preload("res://bot_model.gd")
const CROSSHAIR := preload("res://crosshair.gd")
const MAP_FILE := "user://arenas.json"
const BUNDLED_MAPS := {"Strip Mall Plaza": "res://maps/strip_mall_plaza.json"}
# Raise the revision when a bundled map changes. Fingerprints identify untouched copies of earlier revisions.
const BUNDLED_REVISION := 3
const BUNDLED_EARLIER := {"Strip Mall Plaza": ["da62cc5a995ccbfa03997698e3c35ad2", "2debae95aac6a9d0661db7022c66ad9d"]}
const CONDITIONS := preload("res://arena_conditions.gd")
const DEV_BOT := preload("res://dev_bot.gd")
const DEV_ACCOUNT_EMAIL_HASH := "989a624e9f99da8294059ede331de09ab85bfacfad2544d21f22bb9e171c5d4e"
const DEV_EDITOR_UPDATES := "res://dev/character_editor_updates.json"
const DEV_EDITOR_FILE := "res://dev/character_editor.html"
const KEY_BINDINGS := preload("res://key_bindings.gd")
const CONFIG_FILE := "user://field-day.cfg"
const CHEAT_HASH := "97aa791eaa8aee573cd373f0c352ea67d7788d6aa00849b0eea29ba3f5fcb0e6" # SHA-256 of the cheat password
const CHEAT_OPTIONS := {
	"god_mode": "God mode (cannot be tagged)",
	"infinite_ammo": "Infinite ammunition",
	"one_hit": "One-hit tags (bots go down in one hit)",
	"fast_reload": "Instant reload",
}
const ROSTER := preload("res://character_roster.gd")
const MARKER_CATALOG := preload("res://marker_catalog.gd")

var home: VBoxContainer
var account_button: Button
var play_button: Button
var lobby: ROOM_LOBBY
var dev_button: Button
var game_update_button: Button
var signed_in_email := ""
var dev_bot: DEV_BOT
var dev_bot_status := ""
var dev_save_callback: JavaScriptObject
var npc_save_callback: JavaScriptObject
var editor_closed_callback: JavaScriptObject
var fps_before_editor := 0
const NPC_PROFILES := preload("res://npc_profiles.gd")
var frame: VBoxContainer
var mobile_device := false
var outfits: OptionButton
var maps: OptionButton
var map_preview: SubViewport
var map_preview_camera: Camera3D
var map_preview_model: Node3D
var map_preview_label: Label
var map_preview_angle := 0.65
var map_preview_window: Window
var large_preview: SubViewport
var large_preview_camera: Camera3D
var large_preview_zoom := 1.0
var large_preview_zoom_label: Label
var mode_picker: OptionButton
var ruleset_picker: OptionButton
var daylight_picker: OptionButton
var weather_picker: OptionButton
var mobile_button: CheckButton
var difficulty_picker: OptionButton
var layout: BoxContainer
var header: BoxContainer
var navigation: BoxContainer
var side: BoxContainer
var drawer: PanelContainer
var play_dock: PanelContainer
var drawer_views: Dictionary = {}
var navigation_buttons: Dictionary = {}
var active_drawer := ""
var stage: SubViewportContainer
var turntable: Node3D
var showcase_camera: Camera3D
var lineup_camera: Camera3D
var lineup: Dictionary = {}
var podium_tween: Tween
var lineup_tween: Tween
var lineup_revision := 0
var featured_skin := -1
var stage_name: Label
var personality_label: Label
var summary: Label
var display_font: FontVariation
var saved_maps: Dictionary = {}
var community_entries: Array = []
var community_selected: Dictionary = {}
var community_dialog: AcceptDialog
var community_list: ItemList
var community_status: Label
var community_more: Button
var community_use: Button
var community_busy := false
var arena: Node
var settings := ConfigFile.new()
var gameplay_keys: Dictionary
var pointer_settings: Dictionary
var pointer_pickers: Dictionary = {}
var pointer_sensitivity: HSlider
var pointer_value: Label
var pointer_status: Label
var binding_buttons: Dictionary = {}
var binding_status: Label
var binding_action := ""
var editor: Node3D
var cheats_unlocked := false # lasts for this run only, the password is asked again next launch
var cheats: Dictionary = {}

func _ready() -> void:
	settings.load(CONFIG_FILE)
	gameplay_keys = KEY_BINDINGS.load_saved(settings)
	pointer_settings = KEY_BINDINGS.load_pointer(settings)
	if FileAccess.file_exists(MAP_FILE):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(MAP_FILE))
		if parsed is Dictionary:
			saved_maps = parsed
	add_bundled_maps()
	install_theme()
	var background := TextureRect.new()
	background.texture = preload("res://assets/ui/menu_arena_dusk.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.028, 0.10, 0.28)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	frame = VBoxContainer.new()
	frame.add_theme_constant_override("separation", 0)
	add_child(frame)
	frame.set_anchors_and_offsets_preset(PRESET_TOP_LEFT)
	var padding := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		padding.add_theme_constant_override("margin_" + edge, 16)
	padding.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	padding.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(padding)
	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation", 14)
	padding.add_child(main)
	header = BoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	main.add_child(header)
	var brand := VBoxContainer.new()
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(brand)
	var eyebrow := heading(brand, "FIRE DEFENSE", 19, Color("#2fd8f5"))
	var wordmark := heading(brand, "FIELD DAY", 49, Color("#ffad38"))
	for line in [eyebrow, wordmark]:
		line.add_theme_font_override("font", display_font)
		line.add_theme_color_override("font_outline_color", Color("#15102d"))
		line.add_theme_constant_override("outline_size", 6)
	var header_actions := HBoxContainer.new()
	header_actions.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.add_child(header_actions)
	menu_button(header_actions, "Settings", func(): show_drawer("Settings"), true)
	menu_button(header_actions, "Help", show_help, true)
	account_button = menu_button(header_actions, "Guest", show_drawer.bind("Multiplayer"), true)
	dev_button = menu_button(header_actions, "DEV", open_dev, true)
	dev_button.visible = can_use_dev()
	if OS.has_feature("web"):
		setup_game_updates(header_actions)
	layout = BoxContainer.new()
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 14)
	main.add_child(layout)
	side = BoxContainer.new()
	side.add_theme_constant_override("separation", 12)
	layout.add_child(side)
	navigation = BoxContainer.new()
	navigation.vertical = true
	navigation.add_theme_constant_override("separation", 7)
	side.add_child(navigation)
	drawer = menu_panel(side, Color("#18163de8"))
	var drawer_shell := VBoxContainer.new()
	drawer.add_child(drawer_shell)
	var sections := ["Operative", "Weapons & Aim", "Arena", "Match Rules", "Multiplayer", "Settings", "Controls", "Mouse / Trackpad"]
	var accents := [Color("#ff4fa3"), Color("#ff7a2f"), Color("#2fd8f5"), Color("#b6f23a"), Color("#ffd23f"), Color("#54dbc4"), Color("#a798ff"), Color("#2fd8f5"), Color("#2fd8f5")]
	for index in range(sections.size()):
		var section: String = sections[index]
		if section not in ["Settings", "Controls", "Mouse / Trackpad"]:
			var tab := menu_button(navigation, section, show_drawer.bind(section), true)
			tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
			tab.add_theme_font_override("font", display_font)
			navigation_buttons[section] = tab
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 8)
		drawer_shell.add_child(page)
		drawer_views[section] = page
		var title_row := HBoxContainer.new()
		page.add_child(title_row)
		var title := heading(title_row, section, 24, accents[index])
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		menu_button(title_row, "Close", show_drawer.bind(""))
		page.hide()

	home = drawer_views["Operative"]
	var outfit_names := []
	for entry in ROSTER.PROFILES:
		outfit_names.append(entry[0])
	outfits = picker("Outfit", outfit_names)
	outfits.tooltip_text = "Use Up and Down to browse operatives."
	personality_label = add_label("")
	personality_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outfits.select(saved_option("outfit", 5, outfits.item_count))
	home = drawer_views["Weapons & Aim"]
	build_aim_controls()
	home = drawer_views["Arena"]
	maps = picker("Map", [])
	build_map_preview(home)
	maps.item_selected.connect(func(_index: int): refresh_map_preview())
	daylight_picker = picker("Time of day", ["Map default"] + CONDITIONS.TIMES)
	weather_picker = picker("Weather", ["Map default"] + CONDITIONS.WEATHER)
	daylight_picker.tooltip_text = "Applies to solo matches and online duels you host."
	daylight_picker.select(saved_option("time_of_day", 0, daylight_picker.item_count))
	weather_picker.tooltip_text = "Applies to solo matches and online duels you host."
	weather_picker.select(saved_option("weather", 0, weather_picker.item_count))
	refresh_maps()
	add_button("Create a map", open_editor)
	if OS.has_feature("web"):
		add_button("Community Maps", open_community_maps)
	home = drawer_views["Match Rules"]
	mode_picker = segmented_picker("Match mode", ["1v5", "3v3", "6v6"])
	difficulty_picker = segmented_picker("Bot difficulty", ["Easy", "Normal", "Hard"])
	ruleset_picker = segmented_picker("Scoring", ["5-hit elimination", "Timed", "Capture the Flag", "King of the Hill"])
	select_rule(mode_picker, saved_option("mode", 0, 3))
	select_rule(difficulty_picker, saved_option("difficulty", 1, 3))
	select_rule(ruleset_picker, saved_option("ruleset", 0, 4))
	lobby = ROOM_LOBBY.new()
	lobby.selected_skin = func() -> int: return outfits.selected
	lobby.community_map_options = func():
		var options := community_entries.duplicate()
		if not community_selected.is_empty() and not options.any(func(entry): return entry.id == community_selected.id):
			options.append(community_selected)
		return options
	lobby.community_result.connect(on_community_result)
	lobby.match_ready.connect(play_online_match)
	lobby.connection_lost.connect(func(message: String):
		if is_instance_valid(arena) and arena.online_client != null and arena.outcome.is_empty():
			arena.show_match_result(message))
	lobby.room_changed.connect(func(open: bool):
		if play_button != null:
			play_button.disabled = open)
	lobby.account_changed.connect(update_account_button)
	drawer_views["Multiplayer"].add_child(lobby)
	home = drawer_views["Settings"]
	add_label("Master volume")
	var volume := HSlider.new()
	volume.max_value = 100
	volume.value = clampf(float(settings.get_value("audio", "volume", 65)), 0, 100)
	home.add_child(volume)
	apply_volume(volume.value)
	volume.value_changed.connect(apply_volume)
	mobile_device = OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile")
	if OS.has_feature("web"):
		mobile_device = mobile_device or bool(JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches"))
	mobile_button = CheckButton.new()
	mobile_button.text = "Mobile controls"
	mobile_button.button_pressed = bool(settings.get_value("match", "mobile", mobile_device))
	home.add_child(mobile_button)
	mobile_button.toggled.connect(func(_active: bool):
		save_match_setup()
		update_menu_layout())
	add_button("Controls", show_drawer.bind("Controls"))
	add_button("Cheat mode", open_cheats)
	build_key_controls(drawer_views["Controls"])
	build_pointer_controls(drawer_views["Mouse / Trackpad"])

	build_stage()
	var dock_margin := MarginContainer.new()
	for edge in ["left", "right", "bottom"]:
		dock_margin.add_theme_constant_override("margin_" + edge, 16)
	frame.add_child(dock_margin)
	var dock_wrapper := HBoxContainer.new()
	dock_margin.add_child(dock_wrapper)
	dock_wrapper.alignment = BoxContainer.ALIGNMENT_END
	play_dock = menu_panel(dock_wrapper, Color("#151537ee"))
	var dock_row := HBoxContainer.new()
	dock_row.add_theme_constant_override("separation", 14)
	play_dock.add_child(dock_row)
	summary = heading(dock_row, "", 16, Color("#dfe5ff"))
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var play := menu_button(dock_row, "PLAY MATCH", play_match, true)
	play_button = play
	play.add_theme_font_size_override("font_size", 24)
	play.add_theme_font_override("font", display_font)
	play.custom_minimum_size.y = 56
	for option in [outfits, maps, mode_picker, difficulty_picker, ruleset_picker, daylight_picker, weather_picker]:
		option.item_selected.connect(func(_index: int): save_match_setup())
	outfits.item_selected.connect(func(_index: int): refresh_showcase())
	refresh_showcase()
	update_summary()
	resized.connect(update_menu_layout)
	frame.minimum_size_changed.connect(update_menu_layout.call_deferred)
	update_menu_layout()
	show_drawer("Match Rules" if size.x >= 900.0 else "")

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		pass
	elif event is InputEventScreenTouch and event.pressed:
		pass
	if active_drawer == "Controls" and event is InputEventKey and not binding_action.is_empty():
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			capture_binding(event.physical_keycode)
		return
	if active_drawer != "Operative" or outfits == null:
		return
	if event is InputEventKey and event.pressed and not outfits.get_popup().visible:
		if event.keycode == KEY_UP or event.keycode == KEY_DOWN:
			var step := -1 if event.keycode == KEY_UP else 1
			step_showcase(step)
			get_viewport().set_input_as_handled()

func update_menu_layout() -> void:
	var mobile_layout := mobile_device or mobile_button.button_pressed
	var compact := not mobile_layout and size.x < 900.0
	header.vertical = size.x < 520.0
	layout.vertical = compact
	side.vertical = compact
	for button in navigation_buttons.values():
		button.custom_minimum_size.x = 0 if compact else 148
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	navigation.vertical = not compact or size.x < 640.0
	drawer.custom_minimum_size.x = 0 if compact else 300
	stage.custom_minimum_size.y = 260 if compact else 340
	play_dock.custom_minimum_size.x = 0 if compact else 465
	play_dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL if compact else Control.SIZE_SHRINK_END

	# Measure the visible drawer so all menu controls fit without scrolling.
	var minimum := frame.get_combined_minimum_size().max(Vector2.ONE)
	if mobile_layout:
		minimum = minimum.max(Vector2(940, 650))
	var factor := clampf(minf(size.x / minimum.x, size.y / minimum.y), 0.01, 1.0)
	frame.scale = Vector2.ONE * factor
	frame.size = size / factor

func can_use_dev() -> bool:
	return (ProjectSettings.get_setting("fdfd/guest_dev_tools", false) == true and ProjectSettings.get_setting("application/config/name") == "Fire Defense Field Day Test") or cheats_unlocked or signed_in_email.sha256_text() == DEV_ACCOUNT_EMAIL_HASH

func update_dev_access() -> void:
	dev_button.visible = can_use_dev()
	update_menu_layout.call_deferred()

func update_account_button(account_email: String) -> void:
	signed_in_email = account_email.strip_edges().to_lower()
	update_dev_access()
	account_button.text = "Guest" if account_email.is_empty() else "Account"
	account_button.tooltip_text = account_email

func show_drawer(section: String) -> void:
	if not binding_action.is_empty():
		finish_binding("")
	active_drawer = "" if section == active_drawer else section
	if active_drawer == "Arena":
		refresh_map_preview()
	else:
		release_map_preview()
	drawer.visible = not active_drawer.is_empty()
	for key in drawer_views:
		drawer_views[key].visible = key == active_drawer
	for key in navigation_buttons:
		var button: Button = navigation_buttons[key]
		button.set_pressed_no_signal(key == active_drawer)

func build_key_controls(page: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	page.add_child(grid)
	for action in KEY_BINDINGS.LABELS:
		var button := menu_button(grid, "", begin_binding.bind(action))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_exited.connect(func():
			if binding_action == action:
				finish_binding(""))
		binding_buttons[action] = button
	binding_status = Label.new()
	binding_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(binding_status)
	var actions := HBoxContainer.new()
	page.add_child(actions)
	menu_button(actions, "Restore default keys", func(): save_bindings(KEY_BINDINGS.DEFAULTS.duplicate(), "Default keys restored."))
	menu_button(actions, "Mouse / Trackpad", show_drawer.bind("Mouse / Trackpad"))
	finish_binding("")

func begin_binding(action: String) -> void:
	binding_buttons[action].grab_focus()
	finish_binding("")
	binding_action = action
	binding_buttons[action].text = "%s  ·  Press a key" % KEY_BINDINGS.LABELS[action]
	binding_status.text = "Esc cancels. Backspace clears this key." if KEY_BINDINGS.optional(action) else "Esc cancels."

func finish_binding(message: String) -> void:
	binding_action = ""
	for action in binding_buttons:
		var code: int = gameplay_keys[action]
		var name := "Mouse only" if code == KEY_NONE else KEY_BINDINGS.key_name(code)
		binding_buttons[action].text = "%s  ·  %s" % [KEY_BINDINGS.LABELS[action], name]
	binding_status.text = message if not message.is_empty() else "Select an action to change its key."

func capture_binding(code: int) -> void:
	if code == KEY_ESCAPE:
		finish_binding("")
		return
	if code == KEY_BACKSPACE and KEY_BINDINGS.optional(binding_action):
		code = KEY_NONE
	elif not KEY_BINDINGS.allowed(code):
		binding_status.text = "Choose another key. Esc cancels."
		return
	var keys := gameplay_keys.duplicate()
	var other = keys.find_key(code) if code != KEY_NONE else null
	var message := "%s updated." % KEY_BINDINGS.LABELS[binding_action]
	if other != null and other != binding_action:
		if keys[binding_action] == KEY_NONE and not KEY_BINDINGS.optional(other):
			binding_status.text = "%s uses that key. Choose another key." % KEY_BINDINGS.LABELS[other]
			return
		keys[other] = keys[binding_action]
		message = "Swapped %s and %s." % [KEY_BINDINGS.LABELS[binding_action], KEY_BINDINGS.LABELS[other]]
	keys[binding_action] = code
	save_bindings(keys, message)

func save_bindings(keys: Dictionary, message: String) -> void:
	settings.set_value("controls", "keys", keys)
	if settings.save(CONFIG_FILE) == OK:
		gameplay_keys = keys
		finish_binding(message)
	else:
		settings.set_value("controls", "keys", gameplay_keys)
		finish_binding("Could not save key bindings.")

func build_pointer_controls(page: VBoxContainer) -> void:
	pointer_value = heading(page, "", 16, Color.WHITE)
	pointer_sensitivity = HSlider.new()
	pointer_sensitivity.min_value = 0.25
	pointer_sensitivity.max_value = 3.0
	pointer_sensitivity.step = 0.05
	page.add_child(pointer_sensitivity)
	pointer_sensitivity.value_changed.connect(func(value: float):
		var updated := pointer_settings.duplicate()
		updated.sensitivity = value
		save_pointer_settings(updated))
	for action in ["fire", "aim"]:
		heading(page, KEY_BINDINGS.LABELS[action], 16, Color.WHITE)
		var option := OptionButton.new()
		for button in KEY_BINDINGS.POINTER_BUTTONS:
			option.add_item(KEY_BINDINGS.POINTER_BUTTONS[button], button)
		page.add_child(option)
		pointer_pickers[action] = option
		option.item_selected.connect(change_pointer_button.bind(action))
	pointer_status = heading(page, "", 15, Color.WHITE)
	pointer_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	page.add_child(actions)
	menu_button(actions, "Back to keys", show_drawer.bind("Controls"))
	menu_button(actions, "Restore mouse defaults", func(): save_pointer_settings(KEY_BINDINGS.DEFAULT_POINTER.duplicate()))
	refresh_pointer_controls()

func change_pointer_button(index: int, action: String) -> void:
	var updated := pointer_settings.duplicate()
	var other := "aim" if action == "fire" else "fire"
	var button: int = pointer_pickers[action].get_item_id(index)
	if updated[other] == button:
		updated[other] = updated[action]
	updated[action] = button
	save_pointer_settings(updated)

func refresh_pointer_controls() -> void:
	pointer_sensitivity.set_value_no_signal(pointer_settings.sensitivity)
	pointer_value.text = "Look sensitivity  ·  %d%%" % roundi(pointer_settings.sensitivity * 100.0)
	for action in pointer_pickers:
		var option: OptionButton = pointer_pickers[action]
		option.select(option.get_item_index(pointer_settings[action]))

func save_pointer_settings(updated: Dictionary) -> void:
	settings.set_value("controls", "pointer", updated)
	if settings.save(CONFIG_FILE) == OK:
		pointer_settings = updated
		pointer_status.text = ""
	else:
		settings.set_value("controls", "pointer", pointer_settings)
		pointer_status.text = "Could not save mouse settings."
	refresh_pointer_controls()

func update_summary() -> void:
	if summary != null and maps.selected >= 0:
		summary.text = "%s\n%s  ·  %s bots  ·  %s" % [
			maps.get_item_text(maps.selected), mode_picker.text, difficulty_picker.text, ruleset_picker.text]

func panel_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	for side_id in [SIDE_TOP, SIDE_BOTTOM, SIDE_LEFT, SIDE_RIGHT]:
		style.set_content_margin(side_id, 12)
	return style

func install_theme() -> void:
	theme = Theme.new()
	theme.default_font_size = 16
	display_font = FontVariation.new()
	display_font.base_font = ThemeDB.fallback_font
	display_font.variation_embolden = 0.85
	for type_id in ["Button", "OptionButton"]:
		for state in ["normal", "hover", "pressed", "focus"]:
			var highlight: bool = state == "pressed" or state == "focus"
			var fill := Color("#373a7c") if state != "normal" else Color("#252b62")
			theme.set_stylebox(state, type_id, panel_style(fill, Color("#8d99ef") if highlight else Color("#454778")))

func menu_panel(parent: Control, fill: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", panel_style(fill, Color("#464a7d")))
	parent.add_child(panel)
	return panel

func heading(parent: Control, value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func menu_button(parent: Control, value: String, callback: Callable, painted := false) -> Button:
	var button: Button = PAINT_BUTTON.new() if painted else Button.new()
	if painted:
		button.pointer_splatter_from_menu = true
	button.text = value
	button.custom_minimum_size.y = 44
	parent.add_child(button)
	button.pressed.connect(callback)
	if parent == navigation:
		button.toggle_mode = true
	return button

func add_label(value: String) -> Label:
	var label := Label.new()
	label.text = value
	home.add_child(label)
	return label

func add_button(value: String, callback: Callable) -> void:
	menu_button(home, value, callback)

func picker(label: String, values: Array) -> OptionButton:
	add_label(label)
	var options := OptionButton.new()
	for value in values:
		options.add_item(value)
	home.add_child(options)
	return options

func segmented_picker(label: String, values: Array) -> OptionButton:
	add_label(label)
	var picker_value := OptionButton.new()
	home.add_child(picker_value)
	picker_value.hide()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	home.add_child(row)
	var buttons: Array[Button] = []
	var group := ButtonGroup.new()
	for index in range(values.size()):
		var button := menu_button(row, values[index], func():
			picker_value.select(index)
			picker_value.item_selected.emit(index))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.button_group = group
		button.add_theme_stylebox_override("pressed", panel_style(Color("#ffcf35"), Color("#ffefa0")))
		button.add_theme_color_override("font_pressed_color", Color("#17132b"))
		buttons.append(button)
		picker_value.add_item(values[index])
	picker_value.set_meta("segments", buttons)
	return picker_value

func select_rule(picker_value: OptionButton, index: int) -> void:
	picker_value.select(index)
	var button: Button = picker_value.get_meta("segments")[index]
	button.button_pressed = true

func build_aim_controls() -> void:
	var sample := ColorRect.new()
	sample.color = Color("#101635")
	sample.custom_minimum_size.y = 72
	home.add_child(sample)
	var reticle := CROSSHAIR.new()
	sample.add_child(reticle)
	reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := picker("Crosshair", CROSSHAIR.STYLES)
	var color := picker("Crosshair color", CROSSHAIR.RETICLE_COLOR_NAMES)
	style.select(aim_option("style", 0, CROSSHAIR.STYLES.size()))
	color.select(aim_option("color", 3, CROSSHAIR.RETICLE_COLOR_NAMES.size()))
	var size_label := add_label("Crosshair size")
	var size_slider := HSlider.new()
	size_slider.min_value = CROSSHAIR.MIN_SIZE
	size_slider.max_value = CROSSHAIR.MAX_SIZE
	size_slider.step = 1
	size_slider.value = aim_size()
	home.add_child(size_slider)
	var refresh := func():
		reticle.style_index = style.selected
		reticle.ink = CROSSHAIR.RETICLE_COLORS[color.selected]
		reticle.diameter = int(size_slider.value)
		reticle.queue_redraw()
		size_label.text = "Crosshair size · %d" % reticle.diameter
	var save_aim := func(_value: float):
		settings.set_value("aim", "style", style.selected)
		settings.set_value("aim", "color", color.selected)
		settings.set_value("aim", "size", int(size_slider.value))
		settings.save(CONFIG_FILE)
		refresh.call()
	for option in [style, color]:
		option.item_selected.connect(save_aim)
	size_slider.value_changed.connect(save_aim)
	refresh.call()

func aim_option(key: String, default_value: int, count: int) -> int:
	var option := int(settings.get_value("aim", key, default_value))
	return option if option >= 0 and option < count else default_value

func aim_size() -> int:
	return clampi(int(settings.get_value("aim", "size", CROSSHAIR.DEFAULT_SIZE)), CROSSHAIR.MIN_SIZE, CROSSHAIR.MAX_SIZE)

func apply_aim_settings() -> void:
	arena.crosshair_style = aim_option("style", 0, CROSSHAIR.STYLES.size())
	arena.crosshair_color = CROSSHAIR.RETICLE_COLORS[aim_option("color", 3, CROSSHAIR.RETICLE_COLOR_NAMES.size())]
	arena.crosshair_size = aim_size()

func apply_volume(value: float) -> void:
	AudioServer.set_bus_mute(0, value == 0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(value / 100.0, 0.001)))
	settings.set_value("audio", "volume", value)
	settings.save(CONFIG_FILE)

func build_stage() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	layout.add_child(panel)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var content := VBoxContainer.new()
	panel.add_child(content)
	var stage_area := Control.new()
	stage_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(stage_area)
	var backdrop := SubViewportContainer.new()
	backdrop.stretch = true
	backdrop.stretch_shrink = 1
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.self_modulate = Color(0.89, 0.92, 1.0, 0.66)
	stage_area.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background_view := SubViewport.new()
	background_view.transparent_bg = true
	background_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	backdrop.add_child(background_view)
	stage = SubViewportContainer.new()
	stage.stretch = true
	stage.gui_input.connect(rotate_showcase)
	stage_area.add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	stage.add_child(viewport)
	background_view.world_3d = viewport.find_world_3d()
	var scene_root := Node3D.new()
	viewport.add_child(scene_root)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_CLEAR_COLOR
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#c2ccff")
	world.environment.ambient_light_energy = 0.65
	scene_root.add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-34, 22, 0)
	key.light_color = Color("#ffe4c3")
	scene_root.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-17, 170, 0)
	rim.light_color = Color("#6de1ff")
	rim.light_energy = 0.7
	scene_root.add_child(rim)
	var plinth := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.62
	disc.bottom_radius = 0.68
	disc.height = 0.13
	plinth.mesh = disc
	var finish := StandardMaterial3D.new()
	finish.albedo_color = Color("#555064")
	finish.roughness = 0.71
	plinth.material_override = finish
	plinth.position.y = -0.065
	scene_root.add_child(plinth)
	turntable = Node3D.new()
	scene_root.add_child(turntable)
	showcase_camera = stage_camera(scene_root, 1)
	lineup_camera = stage_camera(background_view, 2)
	stage.resized.connect(func(): layout_showcase())
	add_showcase_arrow(stage_area, -1)
	add_showcase_arrow(stage_area, 1)
	var caption_wrap := menu_panel(content, Color("#161537d9"))
	caption_wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stage_name = heading(caption_wrap, "", 20, Color("#f5f7ff"))
	stage_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint := heading(content, "Drag to rotate selected operative", 14, Color("#a6afdc"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func add_showcase_arrow(parent: Control, step: int) -> void:
	var arrow := menu_button(parent, "‹" if step < 0 else "›", step_showcase.bind(step))
	arrow.name = "PreviousOperative" if step < 0 else "NextOperative"
	arrow.tooltip_text = "Previous operative" if step < 0 else "Next operative"
	arrow.accessibility_name = arrow.tooltip_text
	arrow.add_theme_font_size_override("font_size", 24)
	arrow.anchor_left = 0.19 if step < 0 else 0.81
	arrow.anchor_right = arrow.anchor_left
	arrow.anchor_top = 0.73
	arrow.anchor_bottom = arrow.anchor_top
	arrow.offset_left = -25
	arrow.offset_right = 25
	arrow.offset_top = -24
	arrow.offset_bottom = 24

func stage_camera(parent: Node, layer: int) -> Camera3D:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.cull_mask = layer
	camera.position = Vector3(0, 1.02, 5.2)
	parent.add_child(camera)
	camera.look_at(Vector3(0, 0.78, 0))
	camera.make_current()
	return camera

func step_showcase(step: int) -> void:
	var index := wrapi(outfits.selected + step, 0, outfits.item_count)
	outfits.select(index)
	outfits.item_selected.emit(index)

func refresh_showcase() -> void:
	var selected := outfits.selected
	var profile := ROSTER.profile(selected)
	stage_name.text = "%s · %s" % [outfits.text, profile[2]]
	personality_label.text = profile[3]
	lineup_revision += 1
	var revision := lineup_revision
	var already_present: bool = lineup.has(selected) and lineup[selected].visible
	if not is_visible_in_tree():
		return
	var selected_model := ensure_showcase_model(selected)
	if featured_skin >= 0 and not already_present:
		var direction := -signf(lineup_offset(featured_skin))
		selected_model.position = Vector3(direction * 0.63, 0.0, -0.9)
		selected_model.scale = Vector3.ONE * 0.84
	if podium_tween != null and featured_skin != outfits.selected:
		podium_tween.kill()
	layout_showcase(featured_skin >= 0)
	featured_skin = selected
	fill_showcase_lineup(revision)

func fill_showcase_lineup(revision: int) -> void:
	for slot in [-1, 1, -2, 2]:
		await get_tree().process_frame
		if revision != lineup_revision or not is_visible_in_tree():
			return
		if absi(slot) > lineup_radius():
			continue
		var index := wrapi(outfits.selected + slot, 0, outfits.item_count)
		if not lineup.has(index):
			ensure_showcase_model(index)

func ensure_showcase_model(skin: int) -> Node3D:
	if lineup.has(skin):
		return lineup[skin]
	var figure := CHARACTER_PREVIEW.new()
	turntable.add_child(figure)
	figure.setup(skin, false)
	figure.process_mode = Node.PROCESS_MODE_DISABLED
	lineup[skin] = figure
	place_showcase_model(skin, false)
	return figure

func lineup_offset(skin: int) -> int:
	var middle := floori(outfits.item_count * 0.5)
	return wrapi(skin - outfits.selected + middle, 0, outfits.item_count) - middle

func lineup_radius() -> int:
	return 2 if stage.size.x / maxf(stage.size.y, 1.0) >= 1.42 else 1

func set_showcase_layer(figure: Node3D, layer: int) -> void:
	for mesh in figure.find_children("*", "GeometryInstance3D", true, false):
		mesh.layers = layer

func layout_showcase(animate := false) -> void:
	if not is_visible_in_tree() or showcase_camera == null or outfits == null or lineup.is_empty():
		return
	var aspect := stage.size.x / maxf(stage.size.y, 1.0)
	showcase_camera.size = maxf(1.84, 1.12 / maxf(aspect, 0.45))
	lineup_camera.size = showcase_camera.size
	if lineup_tween != null:
		lineup_tween.kill()
	lineup_tween = null
	# Only keep the figures that can actually be seen on the current stage.
	for skin in lineup.keys():
		if absi(lineup_offset(skin)) > lineup_radius():
			var figure: Node3D = lineup[skin]
			lineup.erase(skin)
			figure.free()
	DEV_BOT.retain_bundled(lineup.keys())
	for skin in lineup:
		place_showcase_model(skin, animate)
	if not animate:
		fill_showcase_lineup(lineup_revision)

func place_showcase_model(skin: int, animate: bool) -> void:
	var figure: CHARACTER_PREVIEW = lineup[skin]
	var slot := lineup_offset(skin)
	figure.visible = absi(slot) <= lineup_radius()
	if not figure.visible:
		set_showcase_idle(figure, 0.0, false)
		return
	var foreground := slot == 0
	set_showcase_layer(figure, 1 if foreground else 2)
	var aspect := stage.size.x / maxf(stage.size.y, 1.0)
	var spacing := clampf(aspect * 0.33, 0.39, 0.74)
	var destination := Vector3(slot * spacing, 0.0, 0.14 if foreground else -0.74 - absi(slot) * 0.15)
	var model_scale := Vector3.ONE * (1.10 if foreground else (0.88 if absi(slot) == 1 else 0.73))
	var idle_angle := figure.rotation.y if foreground and not animate else -signf(slot) * 0.16
	var offset := destination - figure.position
	if not animate or offset.length_squared() < 0.003:
		figure.position = destination
		figure.scale = model_scale
		set_showcase_idle(figure, idle_angle, foreground)
		return
	var start := figure.position
	var start_scale := figure.scale
	var direction := offset.normalized()
	var facing := atan2(direction.x, direction.z)
	var duration := clampf(offset.length() / 1.48, 0.55, 1.5)
	var speed := offset.length() / duration
	figure.stop_dance()
	figure.process_mode = Node.PROCESS_MODE_INHERIT
	figure.rotation.y = 0.0
	figure.update_motion(direction, speed, 0.0)
	figure.update_imported_motion()
	if lineup_tween == null:
		lineup_tween = create_tween().set_parallel()
	lineup_tween.tween_method(func(progress: float):
		figure.position = start.lerp(destination, progress)
		figure.scale = start_scale.lerp(model_scale, progress)
		var turn := smoothstep(0.60, 1.0, progress)
		var angle := lerp_angle(facing, idle_angle, turn)
		figure.update_motion(Vector3(sin(angle), 0, cos(angle)), speed, 1.0 / 60.0)
		if progress >= 1.0:
			set_showcase_idle(figure, idle_angle, foreground)
			if foreground:
				celebrate_on_podium(figure)
	, 0.0, 1.0, duration)

# After walking to the podium: wait two seconds, dance for three, then return to idle.
func celebrate_on_podium(figure: CHARACTER_PREVIEW) -> void:
	if podium_tween != null:
		podium_tween.kill()
	podium_tween = create_tween()
	podium_tween.tween_interval(2.0)
	podium_tween.tween_callback(figure.start_dance)
	podium_tween.tween_interval(3.0)
	podium_tween.tween_callback(figure.stop_dance)

func set_showcase_idle(figure: CHARACTER_PREVIEW, angle: float, foreground: bool) -> void:
	if not foreground:
		figure.stop_dance()
	figure.rotation.y = angle
	figure.update_motion(Vector3.BACK, 0.0, 0.0)
	figure.walk_blend = 0.0
	figure.update_imported_motion()
	if not foreground and figure.imported_animation != null:
		figure.imported_animation.advance(0.14)
	figure.process_mode = Node.PROCESS_MODE_INHERIT if foreground else Node.PROCESS_MODE_DISABLED

func rotate_showcase(event: InputEvent) -> void:
	if event is InputEventScreenDrag or (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		if outfits != null and lineup.has(outfits.selected):
			if lineup_tween != null and lineup_tween.is_running():
				layout_showcase()
			lineup[outfits.selected].rotate_y(event.relative.x * 0.012)
		stage.accept_event()

func show_help() -> void:
	show_info("How to play", "Click the arena to capture the mouse and start the countdown.\n\nSee Settings → Controls for movement, jump, crouch, door, and menu keys. Walk toward a ladder to climb, use forward and back to move on it, and press jump to let go.\n\nThe default mouse controls are left-click to fire and right-click to aim. Change them under Controls → Mouse / Trackpad, or assign keyboard alternatives in Controls. Your weapon reloads automatically when empty. Eliminate every opponent to win. In team matches, teammates have blue downward triangles. Timed matches score hits and allow respawns after elimination.\n\nFor mobile, turn on Mobile controls in Settings and rotate to landscape. Move with the left stick and drag the right side to look. Use either FIRE button. Tap a semi-auto for one shot or hold for three. One press on the compact auto fires the current magazine. DOOR appears when you can open or close a nearby door.\n\nEsc releases the mouse.")

func show_info(title: String, body: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = title
	dialog.dialog_text = body
	dialog.dialog_autowrap = true
	dialog.min_size = Vector2i(460, 130)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()

func saved_option(key: String, fallback: int, count: int) -> int:
	var index := int(settings.get_value("match", key, fallback))
	return index if index >= 0 and index < count else fallback

func save_match_setup() -> void:
	settings.set_value("match", "outfit", outfits.selected)
	settings.set_value("match", "mode", mode_picker.selected)
	settings.set_value("match", "difficulty", difficulty_picker.selected)
	settings.set_value("match", "ruleset", ruleset_picker.selected)
	settings.set_value("match", "mobile", mobile_button.button_pressed)
	settings.set_value("match", "map", maps.get_selected_metadata())
	settings.set_value("match", "time_of_day", daylight_picker.selected)
	settings.set_value("match", "weather", weather_picker.selected)
	settings.save(CONFIG_FILE)
	update_summary()

# A separate, on-demand 3D world uses the same geometry as the playable arena.
func build_map_preview(parent: Control) -> void:
	var view := SubViewportContainer.new()
	view.custom_minimum_size = Vector2(0, 158)
	view.stretch = true
	view.stretch_shrink = 1
	parent.add_child(view)
	map_preview = SubViewport.new()
	map_preview.own_world_3d = true
	map_preview.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	view.add_child(map_preview)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#20263a")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#e4ebff")
	world.environment.ambient_light_energy = 0.85
	map_preview.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.0
	map_preview.add_child(sun)
	map_preview_camera = Camera3D.new()
	map_preview_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	map_preview_camera.far = 500.0
	map_preview.add_child(map_preview_camera)
	map_preview_camera.make_current()
	var controls := HBoxContainer.new()
	parent.add_child(controls)
	menu_button(controls, "‹", turn_map_preview.bind(-1))
	map_preview_label = heading(controls, "3D map preview", 13, Color("#a6afdc"))
	map_preview_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_button(controls, "›", turn_map_preview.bind(1))
	view.resized.connect(position_map_preview)
	menu_button(parent, "Preview", open_large_map_preview, true)

# Share the geometry with the small preview, but give the modal its own camera.
func open_large_map_preview() -> void:
	if not is_instance_valid(map_preview_model):
		refresh_map_preview()
	if not is_instance_valid(map_preview_model):
		return
	if is_instance_valid(map_preview_window):
		return
	large_preview_zoom = 1.0
	map_preview_window = Window.new()
	map_preview_window.title = "Map preview — " + maps.get_item_text(maps.selected)
	map_preview_window.transient = true
	map_preview_window.exclusive = true
	map_preview_window.unresizable = true
	map_preview_window.theme = theme
	map_preview_window.close_requested.connect(close_large_map_preview)
	add_child(map_preview_window)
	var shell := PanelContainer.new()
	map_preview_window.add_child(shell)
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	shell.add_child(content)
	var view := SubViewportContainer.new()
	view.stretch = true
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.mouse_filter = Control.MOUSE_FILTER_STOP
	content.add_child(view)
	large_preview = SubViewport.new()
	large_preview.world_3d = map_preview.find_world_3d()
	large_preview.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	view.add_child(large_preview)
	large_preview_camera = Camera3D.new()
	large_preview_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	large_preview_camera.far = 500.0
	large_preview.add_child(large_preview_camera)
	large_preview_camera.make_current()
	view.resized.connect(position_large_map_preview)
	view.gui_input.connect(large_map_preview_input)
	var controls := HBoxContainer.new()
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(controls)
	menu_button(controls, "‹", turn_map_preview.bind(-1))
	menu_button(controls, "›", turn_map_preview.bind(1))
	menu_button(controls, "−", zoom_large_map_preview.bind(1.0 / 1.25))
	large_preview_zoom_label = heading(controls, "100%", 16, Color("#dfe5ff"))
	menu_button(controls, "+", zoom_large_map_preview.bind(1.25))
	menu_button(controls, "Reset", reset_large_map_preview)
	menu_button(controls, "Close", close_large_map_preview)
	var available := get_viewport_rect().size
	map_preview_window.popup_centered(Vector2i(minf(1100.0, available.x * 0.94), minf(760.0, available.y * 0.85)))
	position_large_map_preview()

func close_large_map_preview() -> void:
	if is_instance_valid(map_preview_window):
		map_preview_window.hide()
		map_preview_window.queue_free()
	map_preview_window = null
	large_preview = null
	large_preview_camera = null

func reset_large_map_preview() -> void:
	map_preview_angle = 0.65
	large_preview_zoom = 1.0
	position_map_preview()

func zoom_large_map_preview(factor: float) -> void:
	large_preview_zoom = clampf(large_preview_zoom * factor, 0.75, 5.0)
	position_large_map_preview()

func large_map_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_large_map_preview(1.25)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_large_map_preview(1.0 / 1.25)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		map_preview_angle -= event.relative.x * 0.012
		position_map_preview()
	elif event is InputEventScreenDrag:
		map_preview_angle -= event.relative.x * 0.012
		position_map_preview()

func position_large_map_preview() -> void:
	if not is_instance_valid(large_preview_camera) or not is_instance_valid(map_preview_model):
		return
	var edge: float = map_preview_model.arena_edge
	var aspect := float(large_preview.size.x) / maxf(float(large_preview.size.y), 1.0)
	large_preview_camera.size = edge * 3.1 * maxf(1.0, 1.0 / aspect) / large_preview_zoom
	large_preview_camera.position = Vector3(sin(map_preview_angle), 1.15, cos(map_preview_angle)) * edge * 2.5
	large_preview_camera.look_at(Vector3(0, 2, 0))
	if is_instance_valid(large_preview_zoom_label):
		large_preview_zoom_label.text = "%d%%" % roundi(large_preview_zoom * 100.0)

func turn_map_preview(direction: int) -> void:
	map_preview_angle += float(direction) * PI / 4.0
	position_map_preview()

func position_map_preview() -> void:
	if not is_instance_valid(map_preview_model):
		return
	var edge: float = map_preview_model.arena_edge
	var aspect := float(map_preview.size.x) / maxf(float(map_preview.size.y), 1.0)
	map_preview_camera.size = edge * 3.35 * maxf(1.0, 1.0 / aspect)
	map_preview_camera.position = Vector3(sin(map_preview_angle), 1.15, cos(map_preview_angle)) * edge * 2.5
	map_preview_camera.look_at(Vector3(0, 2, 0))
	position_large_map_preview()

func release_map_preview() -> void:
	close_large_map_preview()
	if is_instance_valid(map_preview_model):
		map_preview_model.free()
	map_preview_model = null

func refresh_map_preview() -> void:
	if not is_visible_in_tree() or map_preview == null or maps.selected < 0 or active_drawer != "Arena":
		return
	if is_instance_valid(map_preview_model):
		map_preview_model.free()
		map_preview_model = null
	var model = ARENA.instantiate()
	model.menu_preview = true
	model.process_mode = Node.PROCESS_MODE_DISABLED
	model.map_id = maps.selected if maps.selected < 3 else 3
	if maps.selected >= 3:
		var key := String(maps.get_selected_metadata())
		model.custom_layout = community_selected.get("layout", {}) if key.begins_with("community:") else saved_maps.get(key.trim_prefix("local:"), {})
	map_preview_model = model
	map_preview.add_child(model)
	map_preview_label.text = "Rotate preview"
	position_map_preview()

func refresh_maps() -> void:
	var selected: Variant = maps.get_selected_metadata()
	if selected == null:
		selected = settings.get_value("match", "map", "builtin:urban")
	maps.clear()
	maps.add_item("Field Day Arena")
	maps.set_item_metadata(0, "builtin:field_day")
	maps.add_item("Open Field")
	maps.set_item_metadata(1, "builtin:open_field")
	maps.add_item("Urban Perimeter")
	maps.set_item_metadata(2, "builtin:urban")
	var names := saved_maps.keys()
	names.sort()
	for title in names:
		maps.add_item(title + " (local)")
		maps.set_item_metadata(maps.item_count - 1, "local:" + title)
	if not community_selected.is_empty():
		maps.add_item(String(community_selected.title) + " (community)")
		maps.set_item_metadata(maps.item_count - 1, "community:" + String(community_selected.id))
	maps.select(2)
	for index in range(maps.item_count):
		if maps.get_item_metadata(index) == selected:
			maps.select(index)
			break
	update_summary()
	refresh_map_preview()

func setup_game_updates(actions: HBoxContainer) -> void:
	game_update_button = menu_button(actions, "Update available", reload_game, true)
	game_update_button.hide()
	JavaScriptBridge.eval("""
		(() => {
			const current = document.querySelector('meta[name="field-day-build"]')?.content;
			if (!current || window.fieldDayUpdate) return;
			const destination = new URL('.', location.href);
			const manifest = new URL('version.json', destination);
			window.fieldDayUpdate = { available: '', reload() {
				if (!this.available) return;
				destination.searchParams.set('v', this.available);
				location.assign(destination.href);
			}};
			async function check() {
				try {
					const response = await fetch(manifest, { cache: 'no-store' });
					if (!response.ok) return;
					const { build } = await response.json();
					if (/^build-[a-f0-9]{12}$/.test(build)) {
						window.fieldDayUpdate.available = build === current ? '' : build;
					}
				} catch {}
			}
			check();
			setInterval(check, 60000);
		})();
	""", true)
	var timer := Timer.new()
	timer.wait_time = 5.0
	timer.timeout.connect(func():
		var update = JavaScriptBridge.get_interface("fieldDayUpdate")
		game_update_button.visible = update != null and not String(update.available).is_empty())
	add_child(timer)
	timer.start()

func reload_game() -> void:
	if is_instance_valid(arena) or is_instance_valid(editor):
		return
	var update = JavaScriptBridge.get_interface("fieldDayUpdate")
	if update != null:
		update.reload()

# Menu previews are not required during a match or the map editor.
# Free their models before instantiating the playable world.
func release_menu_previews() -> void:
	lineup_revision += 1
	if lineup_tween != null:
		lineup_tween.kill()
		lineup_tween = null
	if podium_tween != null:
		podium_tween.kill()
		podium_tween = null
	for figure in lineup.values():
		if is_instance_valid(figure):
			figure.free()
	lineup.clear()
	featured_skin = -1
	release_map_preview()
	DEV_BOT.retain_bundled([])

func restore_menu_previews() -> void:
	# Let the departing match/editor finish its queued deletion first.
	await get_tree().process_frame
	if not is_visible_in_tree() or is_instance_valid(arena) or is_instance_valid(editor):
		return
	DEV_BOT.retain_bundled([])
	refresh_showcase()
	refresh_map_preview()

func play_match(replacement: DEV_BOT = null) -> void:
	release_menu_previews()
	arena = ARENA.instantiate()
	arena.gameplay_keys = gameplay_keys
	arena.pointer_settings = pointer_settings
	arena.dev_bot = replacement
	apply_aim_settings()
	arena.marker_id = MARKER_CATALOG.PISTOL
	arena.outfit_color = Color(ROSTER.profile(outfits.selected)[1])
	arena.map_id = maps.selected
	arena.time_override = daylight_picker.selected - 1
	arena.weather_override = weather_picker.selected - 1
	arena.team_match = mode_picker.selected > 0
	arena.six_vs_six = mode_picker.selected == 2
	arena.timed_match = ruleset_picker.selected >= 1
	arena.rule_mode = ruleset_picker.selected
	arena.mobile_mode = mobile_button.button_pressed
	arena.difficulty = difficulty_picker.selected
	arena.cheats = cheats.duplicate()
	if maps.selected >= 3:
		var map_key := String(maps.get_selected_metadata())
		arena.custom_layout = community_selected.layout if map_key.begins_with("community:") else saved_maps[map_key.trim_prefix("local:")]
	arena.menu_requested.connect(return_home)
	hide()
	add_child(arena)

func play_online_match(host: bool, opponent_skin: int, map_layout: Dictionary, arena_id: int, coop: bool, difficulty: int, rule := 0) -> void:
	if is_instance_valid(arena):
		lobby.leave_match()
		return
	if not map_layout.is_empty() and not MAP_EDITOR.MAP_LAYOUT.valid_published(map_layout):
		lobby.leave_match()
		show_info("Online duel", "This published arena could not be loaded.")
		return
	release_menu_previews()
	arena = ARENA.instantiate()
	arena.gameplay_keys = gameplay_keys
	arena.pointer_settings = pointer_settings
	apply_aim_settings()
	arena.online_client = JavaScriptBridge.get_interface("fieldDayRooms")
	arena.online_host = host
	arena.online_coop = coop
	arena.difficulty = difficulty
	arena.rule_mode = rule if rule in [0, 2, 3] else 0
	arena.opponent_skin = opponent_skin
	arena.marker_id = MARKER_CATALOG.PISTOL
	arena.map_id = clampi(arena_id, 0, 2) if map_layout.is_empty() else 3
	arena.custom_layout = map_layout
	if host:
		arena.time_override = daylight_picker.selected - 1
		arena.weather_override = weather_picker.selected - 1
	arena.mobile_mode = mobile_button.button_pressed
	arena.menu_requested.connect(return_home)
	hide()
	add_child(arena)

func open_cheats() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Cheat mode"
	dialog.ok_button_text = "Close"
	dialog.confirmed.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	var form := VBoxContainer.new()
	form.custom_minimum_size.x = 340
	form.add_theme_constant_override("separation", 8)
	dialog.add_child(form)
	if cheats_unlocked:
		build_cheat_toggles(form)
	else:
		add_dialog_label(form, "Enter the password to unlock cheat mode.")
		var password := LineEdit.new()
		password.secret = true
		password.placeholder_text = "Password"
		form.add_child(password)
		var status := add_dialog_label(form, "")
		var unlock := Button.new()
		unlock.text = "Unlock"
		form.add_child(unlock)
		var try_unlock := func():
			if password.text.sha256_text() == CHEAT_HASH:
				cheats_unlocked = true
				update_dev_access()
				for child in form.get_children():
					child.queue_free()
				build_cheat_toggles(form)
				dialog.reset_size()
			else:
				status.text = "Wrong password."
				password.clear()
		unlock.pressed.connect(try_unlock)
		password.text_submitted.connect(func(_text: String): try_unlock.call())
	add_child(dialog)
	dialog.popup_centered()

func open_dev() -> void:
	if not can_use_dev():
		return
	if dev_bot == null:
		dev_bot = DEV_BOT.new()
		dev_bot_status = dev_bot.load_saved()
	var dialog := AcceptDialog.new()
	dialog.title = "DEV"
	dialog.ok_button_text = "Close"
	dialog.confirmed.connect(dialog.queue_free)
	dialog.close_requested.connect(dialog.queue_free)
	var form := VBoxContainer.new()
	form.custom_minimum_size.x = 360
	dialog.add_child(form)
	menu_button(form, "Character Editor", func():
		dialog.hide()
		dialog.queue_free()
		open_character_editor())
	var status := add_dialog_label(form, "")
	var test := menu_button(form, "Play DEV Test Match", func():
		if not can_use_dev() or dev_bot.scene == null:
			return
		dialog.hide()
		dialog.queue_free()
		play_match(dev_bot))
	var restore := menu_button(form, "Restore Default Operative", func():
		if not can_use_dev():
			return
		dev_bot_status = dev_bot.restore_original()
		refresh_dev_status(status, test)
		dialog.reset_size())
	menu_button(form, "Import Test Bot GLB", func(): pick_test_bot(status, test))
	restore.tooltip_text = "Remove the local roster replacement."
	refresh_dev_status(status, test)
	add_child(dialog)
	dialog.popup_centered()

func refresh_dev_status(status: Label, test: Button) -> void:
	test.disabled = dev_bot.scene == null
	if not dev_bot_status.is_empty():
		status.text = dev_bot_status
	elif dev_bot.scene == null:
		status.text = "Default roster. Save a test bot from the Character Editor to run a test match."
	else:
		status.text = "%s test replacement · %s personality" % [ROSTER.profile(dev_bot.slot)[0], ROSTER.profile(dev_bot.personality)[2]]

func pick_test_bot(status: Label, test: Button) -> void:
	if not can_use_dev():
		return
	if OS.has_feature("web"):
		dev_save_callback = JavaScriptBridge.create_callback(func(args: Array):
			save_web_test_bot(args)
			if args.size() == 1 and args[0] is JavaScriptObject:
				dev_bot_status = String(args[0].result)
			if is_instance_valid(status) and is_instance_valid(test):
				refresh_dev_status(status, test))
		var window := JavaScriptBridge.get_interface("window")
		window.fdfdImportTestBot = dev_save_callback
		JavaScriptBridge.eval("""
			(() => {
				const receive = window.fdfdImportTestBot;
				delete window.fdfdImportTestBot;
				const input = document.createElement('input');
				input.type = 'file';
				input.accept = '.glb,model/gltf-binary';
				input.onchange = async () => {
					const file = input.files?.[0];
					if (!file) return;
					try {
						const data = file.size <= 40 * 1024 * 1024 ? new Uint8Array(await file.arrayBuffer()) : new Uint8Array();
						receive({data, result: null});
					} catch (error) { console.error("File read failed", error); }
				};
				input.click();
			})()
		""", true)
		return
	var picker := FileDialog.new()
	picker.title = "Import roster test bot"
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.add_filter("*.glb", "Field Day test bot")
	picker.file_selected.connect(func(path: String):
		if can_use_dev():
			var file := FileAccess.open(path, FileAccess.READ)
			if file == null or file.get_length() > DEV_BOT.MAX_BYTES:
				dev_bot_status = "Choose a readable GLB under 40 MB."
			else:
				dev_bot_status = dev_bot.import_glb(file.get_buffer(file.get_length()))
			if is_instance_valid(status):
				refresh_dev_status(status, test)
		picker.queue_free())
	picker.canceled.connect(picker.queue_free)
	status.get_window().add_child(picker)
	picker.popup_centered_ratio(0.75)

func save_web_test_bot(args: Array) -> void:
	if args.size() != 1 or not args[0] is JavaScriptObject:
		return
	var request: JavaScriptObject = args[0]
	if not can_use_dev() or dev_bot == null:
		request.result = "Sign in with the DEV account or unlock Cheat mode to save a test bot."
		return
	var buffer = request.data
	if not JavaScriptBridge.is_js_buffer(buffer) or int(buffer.byteLength) > DEV_BOT.MAX_BYTES:
		request.result = "The test bot GLB exceeds 40 MB."
		return
	var error := dev_bot.import_glb(JavaScriptBridge.js_buffer_to_packed_byte_array(buffer))
	if error.is_empty():
		dev_bot_status = ""
	request.result = error

func save_web_npc_profiles(args: Array) -> void:
	if args.size() != 1 or not args[0] is JavaScriptObject:
		return
	var request: JavaScriptObject = args[0]
	if not can_use_dev():
		request.result = "DEV access required."
		return
	var data := String(request.data)
	if data.length() > 65536:
		request.result = "NPC profile data too large."
		return
	request.result = NPC_PROFILES.save_profiles(JSON.parse_string(data))

func open_character_editor() -> void:
	if not can_use_dev():
		return
	var editor_html := FileAccess.get_file_as_string(DEV_EDITOR_FILE)
	if editor_html.is_empty():
		show_info("Character Editor", "The editor file could not be loaded.")
		return
	# The editor embeds a multi-megabyte mesh payload. Keep text edits separate from that payload.
	var updates = JSON.parse_string(FileAccess.get_file_as_string(DEV_EDITOR_UPDATES))
	if not updates is Array:
		show_info("Character Editor", "The editor updates could not be loaded.")
		return
	for update in updates:
		if editor_html.count(update[0]) != 1:
			show_info("Character Editor", "The editor source and updates do not match.")
			return
		editor_html = editor_html.replace(update[0], update[1])
	editor_html = editor_html.replace('id="fdfdBotConfig">null', 'id="fdfdBotConfig">' + JSON.stringify(DEV_BOT.editor_config()))
	if OS.has_feature("web"):
		dev_save_callback = JavaScriptBridge.create_callback(save_web_test_bot)
		var window := JavaScriptBridge.get_interface("window")
		window.fdfdSaveTestBot = dev_save_callback
		npc_save_callback = JavaScriptBridge.create_callback(save_web_npc_profiles)
		window.fdfdSaveNpcProfiles = npc_save_callback
		window.fdfdNpcProfiles = JSON.stringify(NPC_PROFILES.load_profiles())
		editor_closed_callback = JavaScriptBridge.create_callback(resume_after_character_editor)
		window.fdfdEditorClosed = editor_closed_callback
		pause_for_character_editor()
		JavaScriptBridge.eval("""
			((html) => {
				const dialog = document.createElement('dialog');
				dialog.setAttribute('aria-label', 'Character Editor');
				dialog.style.cssText = 'box-sizing:border-box;position:fixed;inset:0;margin:0;width:100%;height:100%;max-width:none;max-height:none;border:0;padding:0;display:flex;flex-direction:column;background:#17132b;color:white;';
				const close = document.createElement('button');
				close.textContent = 'Back to Field Day';
				close.style.cssText = 'align-self:flex-start;margin:6px;padding:10px 16px;cursor:pointer;';
				close.onclick = () => dialog.close();
				const frame = document.createElement('iframe');
				frame.title = 'Character Editor';
				const saveTestBot = window.fdfdSaveTestBot;
				frame.fdfdSaveBot = buffer => {
					const request = { data: new Uint8Array(buffer), result: null };
					saveTestBot(request);
					return request.result;
				};
				delete window.fdfdSaveTestBot;
				const saveNpcProfiles = window.fdfdSaveNpcProfiles;
				frame.fdfdNpcProfiles = window.fdfdNpcProfiles;
				frame.fdfdSaveNpcProfiles = data => { const request = {data, result:null}; saveNpcProfiles(request); if (!request.result) frame.fdfdNpcProfiles = data; return request.result; };
				delete window.fdfdSaveNpcProfiles;
				delete window.fdfdNpcProfiles;
				frame.style.cssText = 'flex:1;width:100%;min-height:0;border:0;';
				if (document.querySelector('meta[name="field-day-roster-publisher"]')?.content &&
						window.fieldDayRooms?.read &&
						JSON.parse(window.fieldDayRooms.read()).email.toLowerCase() === 'mp1@firedefense.com') {
					frame.fdfdPublishOperative = (slot, glb) => window.fieldDayRooms.publishOperative(slot, glb);
				}
				const editorClosed = window.fdfdEditorClosed;
				delete window.fdfdEditorClosed;
				frame.srcdoc = html;
				dialog.append(close, frame);
				dialog.addEventListener('close', () => {
					dialog.remove();
					editorClosed();
					document.querySelector('canvas')?.focus();
				}, { once: true });
				document.body.append(dialog);
				dialog.showModal();
			})(
		""" + JSON.stringify(editor_html) + ")", true)
		return
	var path := "user://character_editor.html"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		show_info("Character Editor", "The editor file could not be written.")
		return
	file.store_string(editor_html)
	var save_error := file.get_error()
	file.close()
	if save_error != OK or OS.shell_open(ProjectSettings.globalize_path(path)) != OK:
		show_info("Character Editor", "The editor could not be opened in your browser.")

# Stop the game while the web editor covers it, to leave memory and processing power for the editor.
func pause_for_character_editor() -> void:
	release_menu_previews()
	fps_before_editor = Engine.max_fps
	Engine.max_fps = 5
	RenderingServer.render_loop_enabled = false
	get_tree().paused = true

func resume_after_character_editor(_args: Array) -> void:
	get_tree().paused = false
	RenderingServer.render_loop_enabled = true
	Engine.max_fps = fps_before_editor
	restore_menu_previews()

func add_dialog_label(parent: Control, value: String) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func build_cheat_toggles(form: VBoxContainer) -> void:
	add_dialog_label(form, "Cheats apply to the next match you start.")
	for key in CHEAT_OPTIONS:
		var toggle := CheckBox.new()
		toggle.text = CHEAT_OPTIONS[key]
		toggle.button_pressed = cheats.get(key, false)
		toggle.toggled.connect(func(on: bool):
			if on:
				cheats[key] = true
			else:
				cheats.erase(key))
		form.add_child(toggle)

func return_home() -> void:
	if arena.online_client != null:
		lobby.leave_match()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	arena.queue_free()
	arena = null
	show()
	restore_menu_previews()

func open_editor() -> void:
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") or (OS.has_feature("web") and bool(JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches && navigator.maxTouchPoints > 0"))):
		show_info("Map editor","Map editing is available on desktop only.")
		return
	release_menu_previews()
	editor = MAP_EDITOR.new()
	editor.dev_images = can_use_dev()
	editor.saved_maps = saved_maps.duplicate(true)
	editor.map_saved.connect(on_editor_saved)
	editor.map_deleted.connect(on_editor_deleted)
	editor.publish_requested.connect(publish_community_map)
	editor.closed.connect(close_editor)
	editor.test_requested.connect(test_layout)
	hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_child(editor)
	editor.make_current()

func open_community_maps() -> void:
	if is_instance_valid(community_dialog):
		return
	community_dialog = AcceptDialog.new()
	community_dialog.title = "Community Maps"
	community_dialog.min_size = Vector2i(420, 415)
	community_dialog.confirmed.connect(community_dialog.queue_free)
	community_dialog.close_requested.connect(community_dialog.queue_free)
	var form := VBoxContainer.new()
	community_dialog.add_child(form)
	community_status = heading(form, "Choose a published map for solo play or a duel you host.", 14, Color("#dfe5ff"))
	community_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	community_list = ItemList.new()
	community_list.custom_minimum_size = Vector2(370, 250)
	community_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	form.add_child(community_list)
	var actions := HBoxContainer.new()
	form.add_child(actions)
	menu_button(actions, "Refresh", func(): request_community("list", {}))
	community_more = menu_button(actions, "Load more", func(): request_community("more", {}))
	community_more.hide()
	community_use = menu_button(actions, "Select map", func():
		var selected := community_list.get_selected_items()
		if not selected.is_empty():
			request_community("load", community_entries[selected[0]]))
	community_use.disabled = true
	community_list.item_selected.connect(func(_index: int): community_use.disabled = community_busy)
	add_child(community_dialog)
	community_dialog.popup_centered()
	community_entries.clear()
	request_community("list", {})

func request_community(action: String, data: Dictionary) -> void:
	if community_busy:
		return
	var client := JavaScriptBridge.get_interface("fieldDayRooms")
	if client == null:
		return
	community_busy = true
	if is_instance_valid(community_dialog):
		community_status.text = "Loading…"
		community_use.disabled = true
	client.community(action, JSON.stringify(data))

func publish_community_map(title: String, layout: Dictionary) -> void:
	if lobby.account_email.is_empty():
		editor.set_status("Sign in from Account on the main menu, then reopen your saved map to publish.")
		return
	if community_busy:
		editor.set_status("A Community Maps request is already running.")
		return
	if not MAP_EDITOR.MAP_LAYOUT.valid_published(layout):
		editor.set_status("This layout exceeds publishing limits or contains an invalid object.")
		return
	editor.set_status("Publishing “%s”…" % title)
	request_community("publish", {"title": title, "layout": layout})

func on_community_result(result: Dictionary) -> void:
	community_busy = false
	var action := String(result.get("action", ""))
	var error := String(result.get("error", ""))
	if not error.is_empty():
		if is_instance_valid(community_dialog):
			community_status.text = error
			community_use.disabled = community_list.get_selected_items().is_empty()
		if action == "publish" and is_instance_valid(editor):
			editor.set_status(error)
		return
	if action == "publish" or action == "load":
		var entry: Dictionary = result["entry"]
		if not entry.get("layout") is Dictionary or not MAP_EDITOR.MAP_LAYOUT.valid_published(entry["layout"]):
			if is_instance_valid(community_dialog):
				community_status.text = "This map contains an invalid layout."
			return
		community_selected = entry
		refresh_maps()
		maps.select(maps.item_count - 1)
		refresh_map_preview()
		save_match_setup()
		if is_instance_valid(community_dialog):
			community_dialog.queue_free()
		if action == "publish" and is_instance_valid(editor):
			editor.set_status("Published “%s” to Community Maps." % entry.title)
	elif is_instance_valid(community_dialog):
		if action == "list":
			community_entries.clear()
			community_list.clear()
		for entry in result.get("entries", []):
			community_entries.append(entry)
			community_list.add_item(String(entry.title))
		community_more.visible = bool(result.get("more", false))
		community_use.disabled = community_list.get_selected_items().is_empty()
		community_status.text = "Choose a map for solo play or a duel you host." if not community_entries.is_empty() else "No maps have been published yet."

# Maps shipped with the game are copied into the local list, so they can be edited or deleted.
# A newer revision replaces an untouched copy. An edited copy is kept and the new one is added beside it.
func add_bundled_maps() -> void:
	var changed := false
	for title in BUNDLED_MAPS:
		var revision := int(settings.get_value("bundled_maps", title, 0))
		if revision >= BUNDLED_REVISION:
			continue
		var layout = JSON.parse_string(FileAccess.get_file_as_string(BUNDLED_MAPS[title]))
		if not layout is Dictionary:
			continue
		var target := ""
		if saved_maps.has(title):
			if revision > 0:
				var untouched: bool = map_fingerprint(saved_maps[title]) in BUNDLED_EARLIER.get(title, [])
				target = title if untouched else title + " (updated)"
		elif revision == 0:
			target = title
		if not target.is_empty():
			saved_maps[target] = layout
			if not write_maps():
				continue
		settings.set_value("bundled_maps", title, BUNDLED_REVISION)
		changed = true
	if changed:
		settings.save(CONFIG_FILE)

func map_fingerprint(layout) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(layout, "", true)), "", true).md5_text()

func write_maps() -> bool:
	var file := FileAccess.open(MAP_FILE, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(saved_maps))
	file.close()
	return true

func select_saved_map(title: String) -> void:
	refresh_maps()
	for index in range(3, maps.item_count):
		if maps.get_item_metadata(index) == "local:" + title:
			maps.select(index)
			refresh_map_preview()
			save_match_setup()
			break

func on_editor_saved(title: String, layout: Dictionary) -> void:
	saved_maps[title] = layout
	if not write_maps():
		editor.set_status("The map could not be written to disk.")
	select_saved_map(title)

func on_editor_deleted(title: String) -> void:
	saved_maps.erase(title)
	write_maps()
	refresh_maps()

func close_editor() -> void:
	if editor != null:
		editor.queue_free()
		editor = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show()
	restore_menu_previews()

# Test-play the map being edited. The editor leaves the scene tree while the match runs.
func test_layout(layout: Dictionary) -> void:
	remove_child(editor)
	arena = ARENA.instantiate()
	arena.gameplay_keys = gameplay_keys
	arena.pointer_settings = pointer_settings
	apply_aim_settings()
	arena.marker_id = MARKER_CATALOG.PISTOL
	arena.outfit_color = Color(ROSTER.profile(outfits.selected)[1])
	arena.map_id = 3
	arena.team_match = mode_picker.selected > 0
	arena.six_vs_six = mode_picker.selected == 2
	arena.timed_match = ruleset_picker.selected >= 1
	arena.rule_mode = ruleset_picker.selected
	arena.mobile_mode = mobile_button.button_pressed
	arena.difficulty = difficulty_picker.selected
	arena.cheats = cheats.duplicate()
	arena.custom_layout = layout
	arena.menu_requested.connect(return_to_editor)
	add_child(arena)

func return_to_editor() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	arena.queue_free()
	arena = null
	DEV_BOT.retain_bundled([])
	add_child(editor)
	editor.make_current()
