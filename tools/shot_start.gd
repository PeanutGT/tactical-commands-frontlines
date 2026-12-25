extends SceneTree
## Screenshots of the screens before a match and of watching two AIs (not
## headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_start.gd -- --map=hegu --out=<folder> [--seconds=90] [--time]
## Saves the start screen, the 編成 screen, the watch setup, then a watched
## match after --seconds: everything, a fight close up, blue's eyes, paused,
## the menu and the result (the match is played on for at most 25 s of real
## time, then called for red). Nothing is written to the player's settings.
## --time instead prints the frame time of the start screen and the match.

const SETTLE: int = 8
const RESULT_REAL_MS: int = 25000
const TIME_FRAMES: int = 300

var _main: Node
var _out: String = "user://shots"
var _seconds: float = 90.0
var _time: bool = false


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg == "--time":
			_time = true
	DirAccess.make_dir_recursive_absolute(_out)
	var t: int = Time.get_ticks_msec()
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	print("scene up in %d ms" % (Time.get_ticks_msec() - t))
	root.gui_disable_input = true
	_shoot()


func _shoot() -> void:
	await _save("1_start")
	if _time:
		await _time_frames("start screen")
	_main.show_formation()
	await _save("2_formation")
	var t: int = Time.get_ticks_usec()
	_main.show_watch_setup()
	print("watch setup opens in %d ms" % ((Time.get_ticks_usec() - t) / 1000))
	await _save("3_watch_setup")
	var plan: WatchPlan = WatchPlan.new()
	_main.start_watch(plan)
	await _save("4_watch_open")
	if _time:
		await _time_frames("watch, opening")
	_run(_seconds, Time.get_ticks_msec() + 120000)
	await _save("5_watch_all")
	if _time:
		await _time_frames("watch, after %d s" % roundi(_seconds))
		quit()
		return
	_main.next_fight()
	await _save("6_fight")
	_main.watch_as(GameMap.Side.PLAYER)
	_main.set_paused(true)
	_main.view.fit()
	await _save("7_blue_paused")
	_main.watch_as(Viewer.ALL)
	_main._on_escape()
	await _save("8_menu")
	_main._on_escape()
	_main.set_paused(false)
	_run(3600.0, Time.get_ticks_msec() + RESULT_REAL_MS)
	if _main.sim.winner == Simulation.NO_WINNER:
		_main.sim.winner = GameMap.Side.ENEMY
	_main._show_result()
	await _save("9_result")
	quit()


## Plays on for `seconds` of the match, or until `deadline` (real ms).
func _run(seconds: float, deadline: int) -> void:
	var sim: Simulation = _main.sim
	for i: int in roundi(seconds * Simulation.TICK_RATE):
		if sim.winner != Simulation.NO_WINNER or Time.get_ticks_msec() > deadline:
			break
		sim.step()
		_main.blue_ai.update()
		_main.ai.update()
		_main._units.capture_tick()
		_main._battle3d.units.capture_tick()
	print("at %d s of the match" % (sim.tick / Simulation.TICK_RATE))
	_main._battle3d.refresh_ground()
	_main._hud.set_battle(sim)


func _time_frames(what: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var spans: Array[float] = []
	var last: int = Time.get_ticks_usec()
	for i: int in TIME_FRAMES:
		await process_frame
		var now: int = Time.get_ticks_usec()
		spans.append((now - last) / 1000.0)
		last = now
	spans.sort()
	print("%s: median %.2f ms, p95 %.2f" % [what, spans[TIME_FRAMES / 2], spans[int(TIME_FRAMES * 0.95)]])


func _save(shot: String) -> void:
	for i: int in SETTLE:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot + ".png"))
