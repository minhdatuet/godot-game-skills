extends Node
## Autoload "EvidenceRunner": engine-side half of the QA capture pass. It does
## NOTHING unless the process was started with user arguments after `--`, e.g.
##
##   godot --path . --resolution 1280x720 -- \
##     --evidence-out=/abs/report.json --evidence-run-id=pass-1 \
##     --evidence-mode=desktop --evidence-state=active-play --evidence-seed=42
##
## It seeds the game, applies and awaits the named state, freezes the
## simulation, waits for rendered frames, saves the viewport PNG beside the
## report (same stem), computes pixel metrics, samples engine diagnostics, writes
## the JSON report, and quits. godot-qa-release/scripts/run_godot_evidence.py
## launches it and merges engine console errors into the report.
##
## Optional arguments:
##   --evidence-frames=N          rendered frames to wait before capture (default 12)
##   --evidence-baseline=PATH     compare against a PNG baseline (visual regression)
##   --evidence-update-baseline   write the capture to the baseline path instead
##   --evidence-threshold=F       max allowed diff-pixel ratio (default 0.02)
##   --evidence-motion            seed/state only, leave the sim running with the
##                                autoplay bot (used with Godot's --write-movie)

const DEFAULT_FRAMES := 12
const PREP_TIMEOUT_SECONDS := 60.0
const EDGE_THRESHOLD := 24.0
const ANALYSIS_WIDTH := 256
const DIFF_CHANNEL_TOLERANCE := 8

var _args: Dictionary = {}
var _finished := false


func _ready() -> void:
	_args = _parse(OS.get_cmdline_user_args())
	if not _args.has("evidence-out"):
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(PREP_TIMEOUT_SECONDS, true, false, true).timeout.connect(_on_timeout)
	_run.call_deferred()


static func _parse(raw: PackedStringArray) -> Dictionary:
	var parsed: Dictionary = {}
	for item in raw:
		if not item.begins_with("--"):
			continue
		var body := item.substr(2)
		var split := body.find("=")
		if split == -1:
			parsed[body] = "true"
		else:
			parsed[body.substr(0, split)] = body.substr(split + 1)
	return parsed


func _arg(key: String, fallback: String = "") -> String:
	return str(_args.get(key, fallback))


func _run() -> void:
	var out_path := _arg("evidence-out")
	var mode := _arg("evidence-mode", "desktop")
	var requested: Variant = null
	if _arg("evidence-state") != "":
		requested = _arg("evidence-state")
	var report: Dictionary = {
		"runId": _arg("evidence-run-id"),
		"mode": mode,
		"state": requested,
		"requestedState": requested,
		"appliedState": null,
		"screenshotPath": out_path.get_basename() + ".png",
		"result": {"ok": false},
		"consoleErrors": [],
		"pageErrors": [],
		"engine": Engine.get_version_info().get("string", ""),
	}

	var hooks := get_node_or_null("/root/TestHooks")
	var diagnostics := get_node_or_null("/root/Diagnostics")
	if hooks == null or diagnostics == null:
		_fail(report, "TestHooks/Diagnostics autoloads are missing")
		return

	# Wait for the main scene to exist and bind itself.
	for _i in 600:
		if get_tree().current_scene != null and hooks.is_bound():
			break
		await get_tree().process_frame
	if not hooks.is_bound():
		_fail(report, "no game bound to TestHooks (call TestHooks.bind(self) in the game)")
		return

	if _arg("evidence-seed") != "":
		hooks.seed_run(int(_arg("evidence-seed")))

	hooks.set_reduced_motion(true)
	hooks.hide_debug_ui(true)

	if requested != null:
		var applied: Dictionary = await hooks.set_state(str(requested))
		if applied.has("error"):
			_fail(report, "set_state('%s') failed: %s" % [requested, applied["error"]])
			return
		if str(applied.get("state", "")) != str(requested):
			_fail(report, "set_state('%s') acknowledged '%s'" % [requested, applied.get("state", "")])
			return
		report["appliedState"] = applied["state"]
		hooks.set_paused_for_screenshot(true)  # freeze immediately after setup

	if _args.has("evidence-motion"):
		# Motion pass: simulation keeps running, an autoplay bot supplies input.
		hooks.set_reduced_motion(false)
		hooks.set_paused_for_screenshot(false)
		hooks.set_autoplay(true)
		report["result"] = {"ok": true, "motion": true}
		_write(out_path, report)
		return  # the runner stops us with --quit-after; do not quit here

	var frames := int(_arg("evidence-frames", str(DEFAULT_FRAMES)))
	for _i in maxi(frames, 2):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		_fail(report, "viewport image was empty")
		return
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var shot_error := image.save_png(str(report["screenshotPath"]))
	if shot_error != OK:
		_fail(report, "could not save screenshot (error %d)" % shot_error)
		return

	var metrics := _metrics(image)
	report["result"] = {
		"ok": bool(metrics["nonBlank"]),
		"metrics": metrics["metrics"],
		"renderBudget": diagnostics.render_budget_rows(mode),
	}
	report["gpu"] = diagnostics.gpu_info()
	report["diagnostics"] = diagnostics.snapshot()
	report["viewport"] = {"width": image.get_width(), "height": image.get_height()}

	if _arg("evidence-baseline") != "":
		report["visual"] = _compare_baseline(image, _arg("evidence-baseline"))

	_write(out_path, report)
	_finished = true
	get_tree().quit(0)


func _metrics(image: Image) -> Dictionary:
	var small: Image = image.duplicate()
	small.convert(Image.FORMAT_RGB8)
	if small.get_width() > ANALYSIS_WIDTH:
		var height := maxi(1, int(round(float(small.get_height()) * ANALYSIS_WIDTH / small.get_width())))
		small.resize(ANALYSIS_WIDTH, height, Image.INTERPOLATE_BILINEAR)
	var w := small.get_width()
	var h := small.get_height()
	var data := small.get_data()
	var count := w * h
	var bins: Dictionary = {}
	var luma := PackedFloat32Array()
	luma.resize(count)
	var hist := PackedInt32Array()
	hist.resize(256)
	var luma_sum := 0.0
	for i in count:
		var r: int = data[i * 3]
		var g: int = data[i * 3 + 1]
		var b: int = data[i * 3 + 2]
		var key: int = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4)
		bins[key] = int(bins.get(key, 0)) + 1
		var l := 0.2126 * r + 0.7152 * g + 0.0722 * b
		luma[i] = l
		hist[mini(int(l), 255)] += 1
		luma_sum += l

	var entropy := 0.0
	var dominant := 0
	for key in bins:
		var c: int = bins[key]
		dominant = maxi(dominant, c)
		var p := float(c) / count
		entropy -= p * log(p) / log(2.0)

	var edges := 0
	for y in range(1, h):
		for x in range(1, w):
			var i := y * w + x
			if absf(luma[i] - luma[i - 1]) + absf(luma[i] - luma[i - w]) > EDGE_THRESHOLD:
				edges += 1
	var edge_density := float(edges) / maxf(float((w - 1) * (h - 1)), 1.0)

	var low := _percentile(hist, count, 0.05)
	var high := _percentile(hist, count, 0.95)
	return {
		"nonBlank": bins.size() >= 4 and entropy >= 0.5,
		"metrics": {
			"colorEntropyBits": entropy,
			"dominantColorShare": float(dominant) / count,
			"edgeDensity": edge_density,
			"uniqueColorBins": bins.size(),
			"luminance": {"mean": luma_sum / count, "contrast": float(high - low)},
		},
	}


static func _percentile(hist: PackedInt32Array, total: int, fraction: float) -> int:
	var target := total * fraction
	var cumulative := 0
	for level in 256:
		cumulative += hist[level]
		if cumulative >= target:
			return level
	return 255


func _compare_baseline(image: Image, baseline_path: String) -> Dictionary:
	var threshold := float(_arg("evidence-threshold", "0.02"))
	if _args.has("evidence-update-baseline"):
		DirAccess.make_dir_recursive_absolute(baseline_path.get_base_dir())
		var save_error := image.save_png(baseline_path)
		return {"baseline": baseline_path, "updated": save_error == OK, "ok": save_error == OK, "diffRatio": 0.0}
	if not FileAccess.file_exists(baseline_path):
		return {"baseline": baseline_path, "ok": false, "error": "baseline missing", "diffRatio": 1.0}
	var baseline := Image.load_from_file(baseline_path)
	if baseline == null or baseline.get_size() != image.get_size():
		return {"baseline": baseline_path, "ok": false, "error": "baseline size mismatch", "diffRatio": 1.0}
	var a: Image = image.duplicate()
	var b: Image = baseline.duplicate()
	a.convert(Image.FORMAT_RGB8)
	b.convert(Image.FORMAT_RGB8)
	var width := 320
	if a.get_width() > width:
		var height := maxi(1, int(round(float(a.get_height()) * width / a.get_width())))
		a.resize(width, height, Image.INTERPOLATE_BILINEAR)
		b.resize(width, height, Image.INTERPOLATE_BILINEAR)
	var da := a.get_data()
	var db := b.get_data()
	var pixels := a.get_width() * a.get_height()
	var different := 0
	for i in pixels:
		var delta := maxi(
			absi(int(da[i * 3]) - int(db[i * 3])),
			maxi(absi(int(da[i * 3 + 1]) - int(db[i * 3 + 1])), absi(int(da[i * 3 + 2]) - int(db[i * 3 + 2]))),
		)
		if delta > DIFF_CHANNEL_TOLERANCE:
			different += 1
	var ratio := float(different) / maxf(float(pixels), 1.0)
	return {"baseline": baseline_path, "ok": ratio <= threshold, "diffRatio": ratio, "threshold": threshold}


func _write(path: String, report: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("EvidenceRunner: cannot write report to %s" % path)
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()


func _fail(report: Dictionary, message: String) -> void:
	_finished = true
	report["result"] = {"ok": false}
	(report["pageErrors"] as Array).append(message)
	_write(_arg("evidence-out"), report)
	push_error("EvidenceRunner: " + message)
	get_tree().quit(2)


func _on_timeout() -> void:
	if _finished:
		return
	var report: Dictionary = {
		"runId": _arg("evidence-run-id"),
		"mode": _arg("evidence-mode", "desktop"),
		"state": _arg("evidence-state") if _arg("evidence-state") != "" else null,
		"requestedState": _arg("evidence-state") if _arg("evidence-state") != "" else null,
		"appliedState": null,
		"screenshotPath": _arg("evidence-out").get_basename() + ".png",
		"result": {"ok": false},
		"consoleErrors": [],
		"pageErrors": [],
	}
	_fail(report, "capture preparation timed out after %d s" % int(PREP_TIMEOUT_SECONDS))
