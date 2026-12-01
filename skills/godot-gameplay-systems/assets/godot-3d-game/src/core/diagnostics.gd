extends Node
## Autoload "Diagnostics": one place that answers "what is the game doing and
## what does it cost right now". The QA capture runner and the bot playtest read
## snapshot(); the game registers a `provider` Callable that returns its own
## debug dictionary (frame, score, player, state ...).

var provider: Callable = Callable()

const _MB := 1048576.0


func snapshot() -> Dictionary:
	var data: Dictionary = {}
	if provider.is_valid():
		var game_state: Variant = provider.call()
		if game_state is Dictionary:
			data = (game_state as Dictionary).duplicate(true)
	data["fps"] = Performance.get_monitor(Performance.TIME_FPS)
	data["engine_frame"] = Engine.get_process_frames()
	data["time_scale"] = Engine.time_scale
	data["render"] = {
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"texture_mem_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / _MB,
		"buffer_mem_mb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / _MB,
		"video_mem_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / _MB,
	}
	data["scene"] = {
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"orphan_nodes": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
	}
	data["physics"] = {
		"active_3d": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		"pairs_3d": Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS),
		"islands_3d": Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT),
	}
	data["memory"] = {"static_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / _MB}
	return data


func gpu_info() -> Dictionary:
	var adapter := RenderingServer.get_video_adapter_name()
	var lowered := adapter.to_lower()
	var software := false
	for token in ["llvmpipe", "lavapipe", "swiftshader", "softpipe", "software", "microsoft basic render"]:
		if lowered.contains(token):
			software = true
	return {
		"adapter": adapter,
		"vendor": RenderingServer.get_video_adapter_vendor(),
		"renderingMethod": RenderingServer.get_current_rendering_method(),
		"softwareRendered": software,
	}


## Rows compare live numbers against the starting budgets in
## godot-aaa-graphics-builder/references/technical-art.md.
func render_budget_rows(mode: String) -> Array:
	var mobile := mode == "mobile"
	var render: Dictionary = snapshot()["render"]
	var budgets := {
		"draw_calls": 150.0 if mobile else 300.0,
		"primitives": 300000.0 if mobile else 750000.0,
		"texture_mem_mb": 128.0 if mobile else 256.0,
	}
	var rows: Array = []
	for metric in budgets:
		var value: float = float(render[metric])
		var budget: float = budgets[metric]
		rows.append({"metric": metric, "value": value, "budget": budget, "over": value > budget})
	return rows
