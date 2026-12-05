extends Control

const MOVE_RADIUS := 66.0
const BUTTON_RADIUS := 42.0
const HIT_SLOP := 8.0
const TAP_SECONDS := 0.22
const DOUBLE_TAP_SECONDS := 0.32
const TAP_MOVE_LIMIT := 22.0
const MAX_EDGE_INSET := 120.0
const DEAD_ZONE := 0.16
const LOOK_RESPONSE := 24.0
const LOOK_MAX_RATE := 3200.0
const LOOK_EVENT_LIMIT := 90.0
const LOOK_BACKLOG_LIMIT := 160.0
const BUTTONS := ["FIRE_LEFT", "FIRE_RIGHT", "AIM", "CROUCH", "JUMP", "DOOR", "SWAP", "SIDE", "RELOAD", "SPRINT", "DANCE", "MENU"]

var fingers := {}
var move := Vector2.ZERO
var look_delta := Vector2.ZERO
var move_origin := Vector2.ZERO
var presses := {}
var door_available := false
var swap_available := false
var side_available := false
var aim_on := false
var inset_left := 0.0
var inset_right := 0.0
var look_down_msec := 0
var look_down_position := Vector2.ZERO
var look_moved := false
var last_tap_msec := -10000

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(clear_input)
	resized.connect(update_insets)
	visibility_changed.connect(clear_input)
	update_insets()

# Keep controls clear of notches and rounded screen corners.
func update_insets() -> void:
	inset_left = 0.0
	inset_right = 0.0
	if DisplayServer.get_name() == "headless":
		return
	var safe := DisplayServer.get_display_safe_area()
	var window := DisplayServer.window_get_size()
	if safe.size.x <= 0 or window.x <= 0:
		return
	var ratio := size.x / float(window.x)
	inset_left = clampf(safe.position.x * ratio, 0.0, MAX_EDGE_INSET)
	inset_right = clampf((float(window.x) - safe.end.x) * ratio, 0.0, MAX_EDGE_INSET)

func clear_input() -> void:
	fingers.clear()
	presses.clear()
	aim_on = false
	last_tap_msec = -10000
	move = Vector2.ZERO
	look_delta = Vector2.ZERO
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_input()

func control_scale() -> float:
	return clampf(minf((size.x - inset_left - inset_right) / 680.0, size.y / 480.0), 0.40, 1.5)

func button_radius(action: String) -> float:
	match action:
		"JUMP": return 54.0
		"FIRE_LEFT", "FIRE_RIGHT": return 46.0
		"AIM": return 44.0
		"CROUCH", "DOOR", "SWAP", "SIDE", "RELOAD", "SPRINT": return 40.0
		"MENU": return 30.0
		"DANCE": return 32.0
		_: return BUTTON_RADIUS

func button_center(action: String) -> Vector2:
	var factor := control_scale()
	var right := size.x - inset_right
	match action:
		"FIRE_LEFT": return Vector2(inset_left + 85 * factor, size.y - 245 * factor)
		"FIRE_RIGHT": return Vector2(right - 72 * factor, size.y - 78 * factor)
		"JUMP": return Vector2(right - 188 * factor, size.y - 78 * factor)
		"AIM": return Vector2(right - 72 * factor, size.y - 192 * factor)
		"CROUCH": return Vector2(right - 188 * factor, size.y - 196 * factor)
		"DOOR": return Vector2(right - 72 * factor, size.y - 300 * factor)
		"SWAP": return Vector2(right - 188 * factor, size.y - 310 * factor)
		"SIDE": return Vector2(right - 72 * factor, size.y - 404 * factor)
		"RELOAD": return Vector2(inset_left + 190 * factor, size.y - 245 * factor)
		"SPRINT": return Vector2(inset_left + 215 * factor, size.y - 97 * factor)
		"DANCE": return Vector2(inset_left + 85 * factor, size.y - 342 * factor)
		_: return Vector2(right - 64 * factor, 59 * factor)

func move_center() -> Vector2:
	var factor := control_scale()
	return Vector2(inset_left + 98 * factor, size.y - 97 * factor)

func button_at(point: Vector2) -> String:
	var best := ""
	var best_ratio := 1.0
	for button in BUTTONS:
		if not button_visible(button):
			continue
		var reach := (button_radius(button) + HIT_SLOP) * control_scale()
		var ratio := point.distance_to(button_center(button)) / reach
		if ratio <= best_ratio:
			best = button
			best_ratio = ratio
	return best

func button_visible(button: String) -> bool:
	match button:
		"DOOR": return door_available
		"SWAP": return swap_available
		"SIDE": return side_available
	return true

func set_weapon_buttons(swap: bool, side: bool) -> void:
	if swap_available != swap or side_available != side:
		swap_available = swap
		side_available = side
		queue_redraw()

func set_door_available(available: bool) -> void:
	if door_available != available:
		door_available = available
		queue_redraw()

func held(action: String) -> bool:
	return fingers.values().has(action)

func aiming() -> bool:
	return aim_on

func cancel_aim() -> void:
	if aim_on:
		aim_on = false
		queue_redraw()

func consume(action: String) -> bool:
	return presses.erase(action)

func take_look_delta(delta: float) -> Vector2:
	var motion := (look_delta * (1.0 - exp(-LOOK_RESPONSE * delta))).limit_length(LOOK_MAX_RATE * maxf(delta, 1.0 / 60.0))
	look_delta -= motion
	if look_delta.length_squared() < 0.01:
		look_delta = Vector2.ZERO
	return motion

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	var index: int = event.index
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if fingers.has(index):
				return
			var action := button_at(event.position)
			if action.is_empty() and not held("move") and event.position.distance_to(move_center()) <= (MOVE_RADIUS + 22.0) * control_scale():
				action = "move"
				move_origin = event.position
			if action.is_empty() and event.position.x >= size.x * 0.5 and not held("look"):
				action = "look"
				look_delta = Vector2.ZERO
				look_down_msec = Time.get_ticks_msec()
				look_down_position = event.position
				look_moved = false
			if action.is_empty():
				return
			fingers[index] = action
			if action.begins_with("FIRE"):
				presses["FIRE"] = true
			elif action in ["JUMP", "DOOR", "SWAP", "SIDE", "RELOAD", "DANCE", "MENU"]:
				presses[action] = true
			elif action == "AIM":
				aim_on = not aim_on
		elif fingers.has(index):
			if fingers[index] == "move":
				move = Vector2.ZERO
			elif fingers[index] == "look":
				if event.canceled:
					look_delta = Vector2.ZERO
				else:
					register_look_tap()
			fingers.erase(index)
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
	if not fingers.has(index):
		return
	var claim: String = fingers[index]
	if claim == "move":
		var offset: Vector2 = (event.position - move_origin) / (MOVE_RADIUS * control_scale())
		var strength := clampf((offset.length() - DEAD_ZONE) / (1.0 - DEAD_ZONE), 0.0, 1.0)
		move = offset.normalized() * strength * strength
	elif claim == "look" and event is InputEventScreenDrag:
		if event.position.distance_to(look_down_position) > TAP_MOVE_LIMIT * control_scale():
			look_moved = true
		var motion: Vector2 = event.relative / control_scale()
		look_delta = (look_delta + motion.limit_length(LOOK_EVENT_LIMIT)).limit_length(LOOK_BACKLOG_LIMIT)
	queue_redraw()
	get_viewport().set_input_as_handled()

# A quick double tap on the look area jumps, so the look thumb never has to leave the screen.
func register_look_tap() -> void:
	var now := Time.get_ticks_msec()
	if look_moved or now - look_down_msec > int(TAP_SECONDS * 1000.0):
		return
	if now - last_tap_msec <= int(DOUBLE_TAP_SECONDS * 1000.0):
		presses["JUMP"] = true
		last_tap_msec = -10000
	else:
		last_tap_msec = now

func _draw() -> void:
	var factor := control_scale()
	var radius := MOVE_RADIUS * factor
	var center := move_origin if held("move") else move_center()
	draw_circle(center, radius, Color("#18252b9e"))
	draw_arc(center, radius, 0, TAU, 40, Color("#ffffff89"), 2.0, true)
	draw_circle(center + move * radius * 0.7, 22 * factor, Color("#97d8d8d0"))
	var font := ThemeDB.fallback_font
	for action in BUTTONS:
		if not button_visible(action):
			continue
		var point := button_center(action)
		var caption: String = "FIRE" if action.begins_with("FIRE") else action
		var radius_here := button_radius(action) * factor
		var lit: bool = held(action) or (action == "AIM" and aim_on)
		draw_circle(point, radius_here, Color("#3c8d92dd") if lit else Color("#18252bc0"))
		draw_arc(point, radius_here, 0, TAU, 24, Color("#ffffff89") if not (action == "AIM" and aim_on) else Color("#ffffffe0"), 1.5 if action != "JUMP" else 2.5, true)
		var font_size := maxi(10, roundi(16 * factor))
		var metrics := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(font, point + Vector2(-metrics.x * 0.5, 4), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
