extends RefCounted

const LABELS := {
	"forward": "Move forward",
	"back": "Move back",
	"left": "Strafe left",
	"right": "Strafe right",
	"jump": "Jump",
	"sprint": "Sprint",
	"lean_left": "Lean left",
	"lean_right": "Lean right",
	"reload": "Reload",
	"crouch": "Crouch",
	"door": "Use door",
	"swap": "Pick up weapon",
	"sidearm": "Switch to pistol / primary",
	"menu": "Return to menu",
	"emote": "Dance emote",
	"fire": "Fire",
	"aim": "Aim",
}

const DEFAULTS := {
	"forward": KEY_W,
	"back": KEY_S,
	"left": KEY_A,
	"right": KEY_D,
	"jump": KEY_SPACE,
	"sprint": KEY_SHIFT,
	"lean_left": KEY_Z,
	"lean_right": KEY_X,
	"reload": KEY_R,
	"crouch": KEY_C,
	"door": KEY_E,
	"swap": KEY_F,
	"sidearm": KEY_Q,
	"menu": KEY_M,
	"emote": KEY_B,
	"fire": KEY_NONE,
	"aim": KEY_NONE,
}

static func optional(action: String) -> bool:
	return DEFAULTS[action] == KEY_NONE

static func allowed(code: int) -> bool:
	return code != KEY_NONE and code not in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_TAB] and not key_name(code).is_empty()

static func key_name(code: int) -> String:
	return OS.get_keycode_string(code)

static func load_saved(settings: ConfigFile) -> Dictionary:
	var saved = settings.get_value("controls", "keys", {})
	if saved is not Dictionary:
		return DEFAULTS.duplicate()
	var keys := {}
	for action in DEFAULTS:
		var code = saved.get(action, DEFAULTS[action])
		if action == "emote" and not saved.has(action):
			# Saves from before dancing existed may already use its default key.
			for spare in [KEY_B, KEY_G, KEY_V, KEY_T, KEY_H, KEY_J]:
				if not spare in saved.values():
					code = spare
					break
		if typeof(code) != TYPE_INT or not (allowed(code) or (code == KEY_NONE and optional(action))):
			return DEFAULTS.duplicate()
		if code != KEY_NONE and code in keys.values():
			return DEFAULTS.duplicate()
		keys[action] = code
	return keys

const POINTER_BUTTONS := {
	MOUSE_BUTTON_LEFT: "Left click",
	MOUSE_BUTTON_RIGHT: "Right click",
	MOUSE_BUTTON_MIDDLE: "Middle click",
	MOUSE_BUTTON_XBUTTON1: "Back button",
	MOUSE_BUTTON_XBUTTON2: "Forward button",
}

const DEFAULT_POINTER := {
	"fire": MOUSE_BUTTON_LEFT,
	"aim": MOUSE_BUTTON_RIGHT,
	"sensitivity": 1.0,
}

static func load_pointer(settings: ConfigFile) -> Dictionary:
	var pointer := DEFAULT_POINTER.duplicate()
	var saved = settings.get_value("controls", "pointer", {})
	if saved is not Dictionary:
		return pointer
	var fire = saved.get("fire")
	var aim = saved.get("aim")
	if POINTER_BUTTONS.has(fire) and POINTER_BUTTONS.has(aim) and fire != aim:
		pointer.fire = fire
		pointer.aim = aim
	var sensitivity = saved.get("sensitivity")
	if typeof(sensitivity) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(sensitivity)):
		pointer.sensitivity = clampf(float(sensitivity), 0.25, 3.0)
	return pointer
