extends Node
## Autoload "TestHooks": the deterministic contract the QA capture runner and
## tests rely on. The game calls bind(self) once. KEEP THESE HOOKS REAL as the
## game evolves: a silent no-op hook captures a live, animating scene and every
## baseline then diffs.
##
## The game object must implement:
##   seed_run(value: int)
##   apply_test_state(name: String) -> Dictionary   # {"state": name} or {"error": msg}
##   set_paused_for_screenshot(paused: bool)
##   set_reduced_motion(enabled: bool)
##   hide_debug_ui(hidden: bool)
##   get_debug_state() -> Dictionary

var _game: Object = null
var _autoplay := false


func bind(game: Object) -> void:
	_game = game


func unbind(game: Object) -> void:
	if _game == game:
		_game = null


func is_bound() -> bool:
	return _game != null and is_instance_valid(_game)


func seed_run(value: int) -> void:
	seed(value)  # global RNG too, in case third-party code uses randf()
	if is_bound():
		_game.seed_run(value)


## Returns {"state": name} on success, {"error": message} otherwise.
func set_state(state_name: String) -> Dictionary:
	if not is_bound():
		return {"error": "no game bound to TestHooks"}
	var result: Variant = await _game.apply_test_state(state_name)
	if result is Dictionary:
		return result
	return {"error": "apply_test_state returned a non-dictionary"}


func set_paused_for_screenshot(paused: bool) -> void:
	if is_bound():
		_game.set_paused_for_screenshot(paused)


func set_reduced_motion(enabled: bool) -> void:
	if is_bound():
		_game.set_reduced_motion(enabled)


func hide_debug_ui(hidden: bool) -> void:
	if is_bound():
		_game.hide_debug_ui(hidden)


## Real input from a seeking bot: used for motion captures. It presses input
## ACTIONS (the same path as keyboard, gamepad, and touch).
func set_autoplay(enabled: bool) -> void:
	_autoplay = enabled
	if not enabled:
		_release_move_actions()


func _physics_process(_delta: float) -> void:
	if not _autoplay or not is_bound():
		return
	var state: Dictionary = _game.get_debug_state()
	var target: Variant = state.get("nearest_pickup", null)
	if not (target is Dictionary):
		_release_move_actions()
		return
	var player: Dictionary = state["player"]["position"]
	var dx := float(target["x"]) - float(player["x"])
	var dz := float(target["z"]) - float(player["z"])
	var direction := Vector2(dx, dz)
	if direction.length() > 0.001:
		direction = direction.normalized()
	_press("move_right", maxf(direction.x, 0.0))
	_press("move_left", maxf(-direction.x, 0.0))
	_press("move_back", maxf(direction.y, 0.0))
	_press("move_forward", maxf(-direction.y, 0.0))


func _press(action: StringName, strength: float) -> void:
	if strength > 0.01:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _release_move_actions() -> void:
	for action in ["move_left", "move_right", "move_forward", "move_back"]:
		Input.action_release(action)
