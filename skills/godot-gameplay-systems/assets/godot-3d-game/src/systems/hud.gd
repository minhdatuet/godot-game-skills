class_name Hud
extends CanvasLayer
## Genre-appropriate arcade HUD built from Control nodes. Reads state through
## update(); it never owns game rules. Containers ignore the mouse so the HUD
## never swallows gameplay or touch input.

var _margin: MarginContainer
var _score_label: Label
var _timer_label: Label
var _banner: Label
var _debug_label: Label
var _target := 0


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_margin = MarginContainer.new()
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_margin)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(column)

	var bar := HBoxContainer.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bar)
	_score_label = _make_chip(bar, "Shards", "0 / 0")
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer)
	_timer_label = _make_chip(bar, "Time", "00:00.0")

	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 14)
	_debug_label.visible = OS.is_debug_build()
	column.add_child(_debug_label)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	_banner = Label.new()
	_banner.add_theme_font_size_override("font_size", 56)
	_banner.add_theme_color_override("font_color", Color("#f5ba49"))
	_banner.add_theme_color_override("font_outline_color", Color("#151713"))
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.visible = false
	center.add_child(_banner)

	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()


func _make_chip(parent: Control, title: String, value: String) -> Label:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.07, 0.8)
	style.border_color = Color("#f5ba49")
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var caption := Label.new()
	caption.text = title.to_upper()
	caption.add_theme_font_size_override("font_size", 14)
	caption.add_theme_color_override("font_color", Color("#9aa093"))
	box.add_child(caption)
	var label := Label.new()
	label.text = value
	label.custom_minimum_size = Vector2(150.0, 0.0)  # fixed width: values must not shift layout
	label.add_theme_font_size_override("font_size", 30)
	box.add_child(label)
	return label


func _apply_safe_area() -> void:
	var inset := Vector4(16.0, 16.0, 16.0, 16.0)  # left, top, right, bottom
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var screen := DisplayServer.screen_get_size()
		var logical := get_viewport().get_visible_rect().size
		var k := logical.x / maxf(float(screen.x), 1.0)
		inset.x += safe.position.x * k
		inset.y += safe.position.y * k
		inset.z += (screen.x - safe.end.x) * k
		inset.w += (screen.y - safe.end.y) * k
	_margin.add_theme_constant_override("margin_left", int(inset.x))
	_margin.add_theme_constant_override("margin_top", int(inset.y))
	_margin.add_theme_constant_override("margin_right", int(inset.z))
	_margin.add_theme_constant_override("margin_bottom", int(inset.w))


func set_target(target: int) -> void:
	_target = target


func update_state(score: int, target: int, elapsed: float, complete: bool) -> void:
	_target = target
	_score_label.text = "%d / %d" % [score, target]
	var minutes := int(elapsed / 60.0)
	_timer_label.text = "%02d:%04.1f" % [minutes, fmod(elapsed, 60.0)]
	if complete:
		_banner.text = "COURSE CLEAR\nPress R to run again"
	_banner.visible = complete


func flash_pickup() -> void:
	_score_label.pivot_offset = _score_label.size * 0.5
	_score_label.scale = Vector2.ONE * 1.2
	_score_label.create_tween().tween_property(_score_label, "scale", Vector2.ONE, 0.12) \
		.set_ease(Tween.EASE_OUT)


func set_debug_visible(visible_now: bool) -> void:
	_debug_label.visible = visible_now


func set_debug_text(text: String) -> void:
	_debug_label.text = text


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if OS.is_debug_build() and key != null and key.pressed and key.keycode == KEY_F3:
		_debug_label.visible = not _debug_label.visible
