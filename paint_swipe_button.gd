extends Button

const PAINT := preload("res://paint_swipe.gdshader")
const SWIPE_SECONDS := 0.22
const PRESS_FLASH_SECONDS := 0.24
const SPLATTER_COLORS := [Color("#f59e0b"), Color("#38bdf8"), Color("#a3e635")]

static var droplet_texture: GradientTexture2D

var background := ColorRect.new()
var press_tween: Tween
var hover_nudge := 0.0

var brush := ShaderMaterial.new()
var swipe := 0.0
var press_flash := 0.0
var touch_input := false
var keyboard_input := false
var pointer_splatter_from_menu := false
var focus_ring := false

func _ready() -> void:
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
	resized.connect(func(): pivot_offset = size * 0.5)
	pivot_offset = size * 0.5
	button_down.connect(func(): press_flash = PRESS_FLASH_SECONDS)
	pressed.connect(play_press_effect)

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
	var nudge := move_toward(hover_nudge, 1.0 if pointer_over and not disabled else 0.0, delta / 0.18)
	if nudge != hover_nudge:
		hover_nudge = nudge
		var shift := 8.0 * smoothstep(0.0, 1.0, hover_nudge)
		background.offset_left = shift
		background.offset_right = shift
	var active := not disabled and (button_pressed or press_flash > 0.0 or focused or pointer_over)
	var next := move_toward(swipe, 1.0 if active else 0.0, delta / SWIPE_SECONDS)
	if next != swipe:
		swipe = next
		brush.set_shader_parameter("hover_progress", smoothstep(0.0, 1.0, swipe))

func play_press_effect() -> void:
	var local_hit := size * 0.5 if keyboard_input else get_local_mouse_position().clamp(Vector2.ZERO, size)
	var hit_pos := get_global_transform_with_canvas() * local_hit
	if press_tween != null:
		press_tween.kill()
	scale = Vector2.ONE * 0.94
	press_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	press_tween.tween_property(self, "scale", Vector2.ONE, 0.20)
	if keyboard_input or not pointer_splatter_from_menu:
		spawn_paint_splatter(get_viewport(), hit_pos)

static func spawn_paint_splatter(viewport: Viewport, hit_pos: Vector2) -> void:
	if droplet_texture == null:
		var edge := Gradient.new()
		edge.set_color(0, Color.WHITE)
		edge.set_color(1, Color.TRANSPARENT)
		edge.add_point(0.72, Color.WHITE)
		droplet_texture = GradientTexture2D.new()
		droplet_texture.width = 12
		droplet_texture.height = 12
		droplet_texture.fill = GradientTexture2D.FILL_RADIAL
		droplet_texture.fill_from = Vector2(0.5, 0.5)
		droplet_texture.fill_to = Vector2(1.0, 0.5)
		droplet_texture.gradient = edge

	var particles := CPUParticles2D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = 20
	particles.lifetime = 0.45
	particles.spread = 180.0
	particles.initial_velocity_min = 90.0
	particles.initial_velocity_max = 260.0
	particles.gravity = Vector2(0.0, 350.0)
	particles.scale_amount_min = 0.28
	particles.scale_amount_max = 0.78
	particles.texture = droplet_texture
	particles.color = SPLATTER_COLORS.pick_random()
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	particles.color_ramp = fade
	particles.position = hit_pos
	particles.z_index = 100
	particles.finished.connect(particles.queue_free)
	viewport.add_child(particles)
	particles.emitting = true
