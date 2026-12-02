extends CanvasLayer

var mobile := false
var blocked := false
var orientation_poll := 0.0
var owns_pause := false
var overlay: ColorRect

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mobile = OS.has_feature("mobile") or OS.has_feature("web_ios") or OS.has_feature("web_android")
	if OS.has_feature("web"):
		mobile = mobile or bool(JavaScriptBridge.eval("matchMedia('(pointer: coarse)').matches && navigator.maxTouchPoints > 0"))
	if not mobile:
		set_process(false)
		return
	layer = 120
	overlay = ColorRect.new()
	overlay.color = Color("#101329")
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	center.add_child(stack)
	var title := Label.new()
	title.text = "ROTATE YOUR PHONE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	stack.add_child(title)
	var hint := Label.new()
	hint.text = "Turn sideways to continue Field Day."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(hint)
	overlay.hide()
	get_tree().node_added.connect(_on_node_added)
	set_process(true)

func _on_node_added(node: Node) -> void:
	if node is LineEdit or node is TextEdit:
		_enlarge_field.call_deferred(node)

func _enlarge_field(node: Control) -> void:
	if not is_instance_valid(node):
		return
	node.custom_minimum_size.y = maxf(node.custom_minimum_size.y, 64.0)
	node.add_theme_font_size_override("font_size", maxi(node.get_theme_font_size("font_size"), 22))

func _process(delta: float) -> void:
	orientation_poll -= delta
	if orientation_poll > 0.0:
		return
	orientation_poll = 0.1
	var portrait := false
	if OS.has_feature("web"):
		portrait = bool(JavaScriptBridge.eval("screen.orientation && screen.orientation.type ? screen.orientation.type.startsWith('portrait') : (typeof window.orientation === 'number' ? Math.abs(window.orientation) !== 90 : screen.height > screen.width)"))
	else:
		var dimensions := DisplayServer.window_get_size()
		portrait = dimensions.y > dimensions.x
	if portrait == blocked:
		return
	blocked = portrait
	overlay.visible = blocked
	if blocked:
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null:
			focused.release_focus()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		owns_pause = not get_tree().paused
		if owns_pause:
			get_tree().paused = true
	else:
		if owns_pause:
			get_tree().paused = false
		owns_pause = false
