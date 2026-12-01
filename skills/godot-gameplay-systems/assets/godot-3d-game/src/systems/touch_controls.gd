class_name TouchControls
extends CanvasLayer
## Virtual stick (left) and dash button (right). They drive the same input
## ACTIONS as keyboard and gamepad, so gameplay code is unchanged. Release is
## handled on touch-up, focus loss, and exit so a control can never stay stuck.

const STICK_RADIUS := 90.0
const BUTTON_RADIUS := 62.0
const MOVE_ACTIONS := ["move_left", "move_right", "move_forward", "move_back"]

var _root: Control
var _stick_base: Panel
var _stick_knob: Panel
var _dash_button: Panel
var _stick_index := -1
var _dash_index := -1
var _stick_origin := Vector2.ZERO


static func should_show() -> bool:
	# Not DisplayServer.is_touchscreen_available(): it reports true whenever
	# `emulate_touch_from_mouse` is on, which would show the sticks on every desktop.
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	var args := OS.get_cmdline_user_args()
	return args.has("--touch") or args.has("--evidence-mode=mobile")


func _ready() -> void:
	layer = 11
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_stick_base = _make_circle(STICK_RADIUS, Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.35))
	_stick_knob = _make_circle(STICK_RADIUS * 0.45, Color("#f5ba49", 0.55), Color("#f5ba49", 0.9))
	_dash_button = _make_circle(BUTTON_RADIUS, Color("#d94f35", 0.35), Color("#d94f35", 0.9))
	_root.add_child(_stick_base)
	_root.add_child(_stick_knob)
	_root.add_child(_dash_button)
	visible = should_show()
	get_viewport().size_changed.connect(_layout)
	_layout()


func _make_circle(radius: float, fill: Color, border: Color) -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2.ONE * radius * 2.0
	panel.size = Vector2.ONE * radius * 2.0
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(int(radius))
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	_stick_origin = Vector2(STICK_RADIUS + 56.0, view.y - STICK_RADIUS - 48.0)
	_stick_base.position = _stick_origin - _stick_base.size * 0.5
	_stick_knob.position = _stick_origin - _stick_knob.size * 0.5
	_dash_button.position = Vector2(view.x - BUTTON_RADIUS * 2.0 - 56.0, view.y - BUTTON_RADIUS * 2.0 - 56.0)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_on_press(touch.index, touch.position)
		else:
			_on_release(touch.index)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _stick_index:
			_update_stick(drag.position)


func _on_press(index: int, position: Vector2) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var dash_center := _dash_button.position + _dash_button.size * 0.5
	if _dash_index == -1 and position.distance_to(dash_center) <= BUTTON_RADIUS * 1.25:
		_dash_index = index
		Input.action_press("dash")
	elif _stick_index == -1 and position.x < viewport_size.x * 0.5:
		_stick_index = index
		_stick_origin = position  # floating stick: anchor where the thumb lands
		_stick_base.position = _stick_origin - _stick_base.size * 0.5
		_update_stick(position)


func _on_release(index: int) -> void:
	if index == _stick_index:
		_stick_index = -1
		_release_move()
		_layout()
	elif index == _dash_index:
		_dash_index = -1
		Input.action_release("dash")


func _update_stick(position: Vector2) -> void:
	var offset := (position - _stick_origin).limit_length(STICK_RADIUS)
	_stick_knob.position = _stick_origin + offset - _stick_knob.size * 0.5
	var strength := offset / STICK_RADIUS
	_set_action("move_right", strength.x)
	_set_action("move_left", -strength.x)
	_set_action("move_back", strength.y)
	_set_action("move_forward", -strength.y)


func _set_action(action: StringName, strength: float) -> void:
	if strength > 0.05:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _release_move() -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)


func _release_all() -> void:
	_stick_index = -1
	_dash_index = -1
	_release_move()
	Input.action_release("dash")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_all()


func _exit_tree() -> void:
	_release_all()
