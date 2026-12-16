extends SceneTree
## View cost and screenshots (P2 of docs/map_3d_plan.md). Not headless:
##   godot --path . --resolution 1600x900 --script res://tools/measure_view.gd -- --view=3d [--shots=docs/screenshots] [--ticks=1800] [--units=40]
## Loads the main scene on hecheng192, starts a match with an AI on both
## sides plus `--units` extra units per side, then runs one simulation tick
## per frame with vsync off. Prints the render frame time (frame minus the
## tick) and the tick time (sim + both AIs), and with --shots saves a whole-
## map and a zoomed screenshot of the view. With --check it instead checks
## the 3D picking round trip, the F9 toggle and a bridge-break chunk rebuild.

const WARMUP_TICKS: int = 20

var _main: Node
var _sim: Simulation
var _ais: Array[AiPlayer] = []
var _ticks: int = 1800
var _extra: int = 40
var _shots: String = ""
var _frame: int = 0
var _last_us: int = 0
var _tick_us: int = 0
var _frames_ms: Array[float] = []
var _ticks_ms: Array[float] = []
var _shot_step: int = 0
var _check: bool = false


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--ticks="):
			_ticks = int(arg.trim_prefix("--ticks="))
		elif arg.begins_with("--units="):
			_extra = int(arg.trim_prefix("--units="))
		elif arg == "--check":
			_check = true
		elif arg.begins_with("--shots="):
			_shots = arg.trim_prefix("--shots=")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 3:
		_start()
		return false
	if _sim == null:
		return false
	if _check:
		return _run_checks()
	var now: int = Time.get_ticks_usec()
	if _last_us != 0 and _frame > 30:
		_frames_ms.append((now - _last_us - _tick_us) / 1000.0)
	_last_us = now
	var t0: int = Time.get_ticks_usec()
	if _ticks_ms.size() < _ticks:
		_sim.step()
		for ai: AiPlayer in _ais:
			ai.update()
		_main._units.capture_tick()
		_main._battle3d.units.capture_tick()
		if _sim.map_revision != _main._map_revision:
			_main._map_revision = _sim.map_revision
			_main._battle3d.refresh_ground()
		_main._selection.prune_dead()
		_tick_us = Time.get_ticks_usec() - t0
		_ticks_ms.append(_tick_us / 1000.0)
		_main._units.alpha = 0.5
		if _ticks_ms.size() == 300:
			_select_some()
		return false
	if _shots != "":
		return _take_shots()
	_report()
	return true


func _start() -> void:
	var map: GameMap = _main.map
	var loadout: Loadout = Loadout.starter(map.config.deck_size, map.config.weight_cap, GeneralCatalog.shared())
	(_main.get_node("Hud/FormationScreen") as Control).visible = false
	_main.start_match(loadout, AiPlayer.Difficulty.HARD)
	_main.set_process(false)
	_sim = _main.sim
	_ais = [_main.ai, AiPlayer.new(_sim, GameMap.Side.PLAYER, AiPlayer.Difficulty.HARD, 7)]
	var types: Array[StringName] = [&"tank", &"infantry", &"ifv", &"apc", &"spg", &"scout_car", &"engineer"]
	for side: int in 2:
		var zone: CellGroup = map.player_spawn if side == GameMap.Side.PLAYER else map.enemy_spawn
		for i: int in _extra:
			var t: UnitType = UnitType.of(types[i % types.size()])
			var at: Vector2i = TestCase.passable_near(map, Vector2i(zone.center.floor()) + Vector2i((i % 8) * 2 - 8, (i / 8) * 2 - 4), t.vehicle)
			var u: SimUnit = _sim.spawn(t, side, at)
			# Send them towards the middle so there is fighting to draw.
			_sim.issue(SimCommand.move(side, PackedInt32Array([u.id]), Vector2i(map.width / 2 + (i % 5) * 3 - 6, map.height / 2 + (i / 5) % 8 * 3 - 12)))
	print("view %s, %d units on the map" % ["3d" if _main.is_3d else "2d", _sim.units.size()])


## Selects a few player units so boxes, bars, group numbers and paths show.
func _select_some() -> void:
	var n: int = 0
	for u: SimUnit in _sim.units:
		if u.side == GameMap.Side.PLAYER and u.on_map() and not u.type.structure and n < 8:
			_main._units.selected[u.id] = true
			n += 1
	_main._selection._groups.store(0, _main._selection.selected_ids())


func _run_checks() -> bool:
	if _frame < 10:
		_sim.step()
		return false
	var view: WorldView = _main.view
	var worst: float = 0.0
	var tried: int = 0
	for u: SimUnit in _sim.units:
		if u.on_map():
			var w: Vector2 = _main._units.world_pos(u)
			var screen: Vector2 = view.world_to_screen(w)
			if root.get_visible_rect().has_point(screen):
				worst = maxf(worst, view.screen_to_world(screen).distance_to(w))
				tried += 1
	print("3d pick round trip over %d units: worst %.4f world px" % [tried, worst])
	_main.set_view_3d(false)
	_main.set_view_3d(true)
	print("toggle 3d -> 2d -> 3d: is_3d %s" % _main.is_3d)
	var t0: int = Time.get_ticks_usec()
	_sim.damage_bridge(0, 1.0e9)
	var t1: int = Time.get_ticks_usec()
	var changed: Array[Vector2i] = _main._battle3d.terrain.refresh()
	var t2: int = Time.get_ticks_usec()
	_main._terrain.build(_sim.map, _main.style)
	var t3: int = Time.get_ticks_usec()
	print("bridge break: sim %.1f ms; 3d refresh %.1f ms (%d cells, chunks %s); 2d rebuild %.1f ms" % [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, changed.size(), str(_main._battle3d.terrain.last_rebuilt), (t3 - t2) / 1000.0])
	_check_works()
	var t4: int = Time.get_ticks_usec()
	for i: int in 10:
		_sim.supply.mark_dirty()
		_sim._update_supply()
	print("supply rebuild (both sides, %d points held): %.2f ms" % [_sim.poi_owner.count(0) + _sim.poi_owner.count(1), (Time.get_ticks_usec() - t4) / 10000.0])
	return true


## One trench cell and one wire cell finished, as an engineer would: the sim
## change and the 3D refresh it costs.
func _check_works() -> void:
	var at: Vector2i = Vector2i(_sim.map.width / 2, _sim.map.height / 2)
	for off: Vector2i in Simulation.slot_offsets(64):
		if FieldWorks.can_build(_sim.map, at + off) and FieldWorks.can_build(_sim.map, at + off + Vector2i(1, 0)):
			at += off
			break
	for kind: int in [Works.Type.TRENCH, Works.Type.WIRE]:
		var c: Vector2i = at if kind == Works.Type.TRENCH else at + Vector2i(1, 0)
		var t0: int = Time.get_ticks_usec()
		_sim.change_cells([c] as Array[Vector2i], Simulation.KEEP, kind)
		var t1: int = Time.get_ticks_usec()
		var changed: Array[Vector2i] = _main._battle3d.refresh_ground()
		var t2: int = Time.get_ticks_usec()
		print("works %s at %s: sim %.2f ms; 3d refresh %.1f ms (%d cells, chunks %s, wire %d)" % [Works.Type.keys()[kind], c, (t1 - t0) / 1000.0,
			(t2 - t1) / 1000.0, changed.size(), str(_main._battle3d.terrain.last_rebuilt), _main._battle3d.works.wire_count()])


func _take_shots() -> bool:
	_shot_step += 1
	var view: WorldView = _main.view
	var tag: String = "3d" if _main.is_3d else "2d"
	match _shot_step:
		1:
			view.fit()
		4:
			_save("p2_%s_full.png" % tag)
			var focus: Vector2 = Vector2(_sim.map.width, _sim.map.height) * 0.5
			for u: SimUnit in _sim.units:
				if u.side == GameMap.Side.PLAYER and _main._units.selected.has(u.id):
					focus = _main._units.world_pos(u) / float(_main.style.cell_px)
					break
			view.center_on(focus * float(_main.style.cell_px))
			if _main.is_3d:
				_main._battle3d.camera.zoom_at(40.0, root.get_visible_rect().size * 0.5)
				_main._battle3d.camera.center_on(focus)
			else:
				_main._camera.zoom_at(2.5, root.get_visible_rect().size * 0.5)
				_main._camera.center_on(focus * float(_main.style.cell_px))
		8:
			_save("p2_%s_zoom.png" % tag)
		9:
			_report()
			return true
	return false


func _save(file: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + _shots))
	var path: String = "res://".path_join(_shots).path_join(file)
	root.get_texture().get_image().save_png(path)
	print("saved %s" % ProjectSettings.globalize_path(path))


func _report() -> void:
	print("render frame ms: %s" % _stats(_frames_ms))
	# The first ticks build the pathfinding tables (P1: ~2.3 s on 192²).
	print("tick ms (sim + 2 AIs), after %d warm-up ticks: %s" % [WARMUP_TICKS, _stats(_ticks_ms.slice(WARMUP_TICKS))])
	print("units at end: %d, sim state hash %d" % [_sim.units.size(), _sim.state_hash()])


static func _stats(a: Array[float]) -> String:
	if a.is_empty():
		return "none"
	var s: Array[float] = a.duplicate()
	s.sort()
	var sum: float = 0.0
	for v: float in s:
		sum += v
	return "n %d, mean %.2f, median %.2f, p95 %.2f, p99 %.2f, max %.1f" % [s.size(), sum / s.size(), s[s.size() / 2], s[int(s.size() * 0.95)], s[int(s.size() * 0.99)], s[s.size() - 1]]
