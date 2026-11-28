extends Button

const PAINT := preload("res://paint_swipe.gdshader")
const SWIPE_SECONDS := 0.22
const PRESS_FLASH_SECONDS := 0.24

var brush := ShaderMaterial.new()
var swipe := 0.0
var press_flash := 0.0
var touch_input := false
var keyboard_input := false
var focus_ring := false

func _ready() -> void:
	var background := ColorRect.new()
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.show_behind_parent = true
	brush.shader = PAINT
	brush.set_shader_parameter("seed", float(posmod(text.hash(), 97)) + 1.0)
	background.material = brush
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var spacing := StyleBoxEmpty.new()
	spacing.set_content_margin(SIDE_LEFT, 16)
	spacing.set_content_margin(SIDE_RIGHT, 16)
	spacing.set_content_margin(SIDE_TOP, 8)
	spacing.set_content_margin(SIDE_BOTTOM, 8)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, spacing)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		add_theme_color_override(state, Color("#fff8e8"))
	add_theme_color_override("font_outline_color", Color("#201627"))
	add_theme_constant_override("outline_size", 5)
	button_down.connect(func(): press_flash = PRESS_FLASH_SECONDS)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		touch_input = true
		keyboard_input = false
	elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		touch_input = false
		keyboard_input = true
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		touch_input = false
		keyboard_input = false

func _process(delta: float) -> void:
	press_flash = maxf(0.0, press_flash - delta)
	var focused := has_focus() and keyboard_input and not disabled
	if focused != focus_ring:
		focus_ring = focused
		brush.set_shader_parameter("keyboard_focus", focus_ring)
	var pointer_over := is_hovered() and not touch_input
	var active := not disabled and (button_pressed or press_flash > 0.0 or focused or pointer_over)
	var next := move_toward(swipe, 1.0 if active else 0.0, delta / SWIPE_SECONDS)
	if next != swipe:
		swipe = next
		brush.set_shader_parameter("hover_progress", smoothstep(0.0, 1.0, swipe))
