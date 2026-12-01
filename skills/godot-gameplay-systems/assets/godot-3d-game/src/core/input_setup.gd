class_name InputSetup
extends RefCounted
## Registers the game's input actions in code so the contract is visible and
## testable. Keyboard, gamepad, and touch all drive the same actions; scripts
## read actions (Input.get_vector, is_action_pressed), never raw key events.
## Projects may move these into Project Settings -> Input Map instead.

const DEADZONE := 0.2


static func ensure_actions() -> void:
	if InputMap.has_action("move_left"):
		return  # already configured (Project Settings or an earlier call)
	_add_action("move_left", [KEY_A, KEY_LEFT], JOY_AXIS_LEFT_X, -1.0)
	_add_action("move_right", [KEY_D, KEY_RIGHT], JOY_AXIS_LEFT_X, 1.0)
	_add_action("move_forward", [KEY_W, KEY_UP], JOY_AXIS_LEFT_Y, -1.0)
	_add_action("move_back", [KEY_S, KEY_DOWN], JOY_AXIS_LEFT_Y, 1.0)
	_add_action("dash", [KEY_SPACE, KEY_SHIFT], JOY_AXIS_INVALID, 0.0, JOY_BUTTON_A)
	_add_action("restart", [KEY_R], JOY_AXIS_INVALID, 0.0, JOY_BUTTON_Y)


static func _add_action(
	action: StringName,
	keys: Array,
	axis: JoyAxis = JOY_AXIS_INVALID,
	axis_value: float = 0.0,
	button: JoyButton = JOY_BUTTON_INVALID,
) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, DEADZONE)
	for keycode in keys:
		var key_event := InputEventKey.new()
		key_event.physical_keycode = keycode as Key
		InputMap.action_add_event(action, key_event)
	if axis != JOY_AXIS_INVALID:
		var motion := InputEventJoypadMotion.new()
		motion.axis = axis
		motion.axis_value = axis_value
		InputMap.action_add_event(action, motion)
	if button != JOY_BUTTON_INVALID:
		var button_event := InputEventJoypadButton.new()
		button_event.button_index = button
		InputMap.action_add_event(action, button_event)
