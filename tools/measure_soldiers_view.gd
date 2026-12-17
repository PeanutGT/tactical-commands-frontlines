extends SceneTree
## Draw cost of the soldier prototype scene. Not headless:
##   godot --path . --resolution 1600x900 --script res://tools/measure_soldiers_view.gd -- --map=hegu --per-side=200 [--frames=600] [--shot=docs/screenshots/soldier_proto.png] [--hide-figures]
## Runs the prototype one simulation tick per frame with vsync off and
## prints the frame time without the tick, draw calls, primitives and
## figures drawn; with --shot saves a screenshot at the end.

var _scene: Node
var _frame: int = 0
var _frames: int = 600
var _shot: String = ""
var _hide: bool = false
var _last_us: int = 0
var _render_ms: Array[float] = []
var _draws: Array[int] = []
var _prims: Array[int] = []


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			_frames = int(arg.trim_prefix("--frames="))
		elif arg == "--hide-figures":
			_hide = true
		elif arg.begins_with("--shot="):
			_shot = arg.trim_prefix("--shot=")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_scene = (load("res://scenes/proto/soldier_proto.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 5:
		return false
	_scene.paused = true
	_scene.soldiers.visible = not _hide
	var now: int = Time.get_ticks_usec()
	var t0: int = now
	_scene.step_once()
	var tick_us: int = Time.get_ticks_usec() - t0
	if _last_us != 0 and _frame > 30:
		_render_ms.append((now - _last_us) / 1000.0)
		_draws.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		_prims.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	_last_us = Time.get_ticks_usec() - tick_us
	if _render_ms.size() >= _frames:
		_report()
		return true
	return false


func _report() -> void:
	var sorted: Array[float] = _render_ms.duplicate()
	sorted.sort()
	var avg: float = 0.0
	for t: float in sorted:
		avg += t
	avg /= sorted.size()
	var draws: int = 0
	for d: int in _draws:
		draws = maxi(draws, d)
	var prims: int = 0
	for p: int in _prims:
		prims = maxi(prims, p)
	print("%s, %d per side, renderer %s, adapter %s" % [_scene.map_name, _scene.per_side,
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name()])
	print("frame without tick: avg %.2f ms, p95 %.2f ms, worst %.2f ms over %d frames" % [
		avg, sorted[int(sorted.size() * 0.95)], sorted[sorted.size() - 1], sorted.size()])
	print("draw calls (most) %d, primitives (most) %d, figures drawn now %d" % [draws, prims, _scene.soldiers.drawn()])
	print(_scene.stats_text().get_slice("\n", 1))
	if _shot != "":
		var img: Image = root.get_texture().get_image()
		img.save_png(_shot)
		print("saved ", _shot)
