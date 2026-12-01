extends SceneTree
## Headless bot playtest. Drives the game through real input ACTIONS (the same
## path keyboard, gamepad, and touch use) with a lawnmower sweep of the arena,
## then reports whether the loop actually plays:
##
##   godot --headless --fixed-fps 60 --path . -s res://tests/bot_playtest.gd -- \
##     --seed=42 --out=res://artifacts/bot-playtest.json
##
## `--fixed-fps` disables real-time sync so the run finishes in seconds.
## Exit code 0 = every assertion passed, 1 = at least one failed.
## Adapt WAYPOINTS and the assertions to the game's controls and level layout; add
## a reckless run (seek hazards) and assert the fail state and retry path for
## games that have them. Engine errors printed during the run are collected by
## godot-qa-release/scripts/run_bot_playtest.py.

const MAX_FRAMES := 4000
const SOFTLOCK_WINDOW := 150  # frames of held input with no movement and no progress

var _hooks: Node
var _scene: Node
var _waypoints: Array[Vector2] = []
var _waypoint_index := 0
var _frames := 0
var _wait_frames := 0
var _finished := false
var _distance := 0.0
var _last_position := Vector3.ZERO
var _score_before := 0
var _score_after := 0
var _first_score_frame := -1
var _softlock_windows := 0
var _window_start_position := Vector3.ZERO
var _window_start_score := 0
var _window_frames := 0
var _failures: PackedStringArray = []
var _out_path := "res://artifacts/bot-playtest.json"


func _initialize() -> void:
	var args := _parse_args()
	_out_path = args.get("out", _out_path)
	# `root` is not inside the active tree yet during _initialize(): use a RELATIVE path.
	_hooks = root.get_node_or_null("TestHooks")
	if _hooks == null:
		_failures.append("TestHooks autoload is missing")
		_finish()
		return
	_hooks.seed_run(int(args.get("seed", "42")))
	var packed := load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		_failures.append("res://scenes/main.tscn failed to load (run `godot --headless --import` first?)")
		_finish()
		return
	_scene = packed.instantiate()
	root.add_child(_scene)
	# Lawnmower rows 1.6 apart cover every pickup within the player's reach.
	var z := -6.4
	var left_to_right := true
	while z <= 6.5:
		var x_from := -10.0 if left_to_right else 10.0
		var x_to := 10.0 if left_to_right else -10.0
		_waypoints.append(Vector2(x_from, z))
		_waypoints.append(Vector2(x_to, z))
		left_to_right = not left_to_right
		z += 1.6


func _parse_args() -> Dictionary:
	var parsed: Dictionary = {}
	for item in OS.get_cmdline_user_args():
		if item.begins_with("--") and item.contains("="):
			var split := item.find("=")
			parsed[item.substr(2, split - 2)] = item.substr(split + 1)
	return parsed


func _physics_process(_delta: float) -> bool:
	if _finished:
		return true
	if _scene == null or not _hooks.is_bound():
		_wait_frames += 1
		if _wait_frames > 120:  # the game never bound itself to TestHooks: fail instead of hanging
			_failures.append("the game never bound to TestHooks (script errors during load?)")
			_finish()
			return true
		return false
	var state: Dictionary = _scene.get_debug_state()
	var position := Vector3(
		float(state["player"]["position"]["x"]),
		0.0,
		float(state["player"]["position"]["z"]),
	)
	if _frames == 0:
		_last_position = position
		_window_start_position = position
		_score_before = int(state["score"])
		_window_start_score = _score_before
	_frames += 1
	_distance += position.distance_to(_last_position)
	_last_position = position
	_score_after = int(state["score"])
	if _score_after > _score_before and _first_score_frame == -1:
		_first_score_frame = _frames

	if bool(state["complete"]) or _waypoint_index >= _waypoints.size() or _frames >= MAX_FRAMES:
		_finish()
		return true

	var target := _waypoints[_waypoint_index]
	var to_target := Vector2(target.x - position.x, target.y - position.z)
	if to_target.length() < 0.5:
		_waypoint_index += 1
	else:
		var direction := to_target.normalized()
		_press("move_right", maxf(direction.x, 0.0))
		_press("move_left", maxf(-direction.x, 0.0))
		_press("move_back", maxf(direction.y, 0.0))
		_press("move_forward", maxf(-direction.y, 0.0))

	_window_frames += 1
	if _window_frames >= SOFTLOCK_WINDOW:
		var moved := position.distance_to(_window_start_position)
		if moved < 0.5 and _score_after == _window_start_score:
			_softlock_windows += 1
		_window_frames = 0
		_window_start_position = position
		_window_start_score = _score_after
	return false


func _press(action: StringName, strength: float) -> void:
	if strength > 0.01:
		Input.action_press(action, strength)
	else:
		Input.action_release(action)


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	_finished = true
	for action in ["move_left", "move_right", "move_forward", "move_back", "dash"]:
		if InputMap.has_action(action):
			Input.action_release(action)
	_assert(_frames >= 60, "the loop did not advance (frames=%d)" % _frames)
	_assert(_distance > 5.0, "input produced almost no movement (distance=%.2f)" % _distance)
	_assert(_score_after > _score_before, "the sweep never scored: objective unreachable, unreadable, or broken")
	_assert(_softlock_windows == 0, "softlock windows detected: %d" % _softlock_windows)
	var report := {
		"framesAdvanced": _frames,
		"distanceTravelled": _distance,
		"scoreBefore": _score_before,
		"scoreAfter": _score_after,
		"stepOfFirstScore": _first_score_frame,
		"softlockWindows": _softlock_windows,
		"waypointsReached": _waypoint_index,
		"waypointsTotal": _waypoints.size(),
		"seed": int(_parse_args().get("seed", "42")),
		"passed": _failures.is_empty(),
		"failures": Array(_failures),
	}
	var json := JSON.stringify(report, "\t")
	print("BOT_REPORT ", json.replace("\n", " ").replace("\t", ""))
	var absolute := ProjectSettings.globalize_path(_out_path) if _out_path.begins_with("res://") else _out_path
	DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	var file := FileAccess.open(absolute, FileAccess.WRITE)
	if file != null:
		file.store_string(json)
		file.close()
	for failure in _failures:
		printerr("BOT_FAIL ", failure)
	quit(0 if _failures.is_empty() else 1)
