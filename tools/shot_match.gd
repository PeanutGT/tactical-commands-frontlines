extends SceneTree
## Screenshots of the whole game for judging the UI and the models (not
## headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_match.gd -- --map=hegu --out=<folder> [--seconds=150] [--lineup] [--time]
## Saves the 編成 screen, the pre-battle setup, the open match, a group picked
## (default zoom and close up on the fight), then a line-up of every soldier
## and vehicle card of both sides. An AI plays each side. --lineup saves only
## the line-up, without playing the match first. --time saves no pictures of
## the fight but lets the match go on live at the default zoom and prints the
## frame time with the HUD and map marks shown and hidden, twice each.

const SETTLE: int = 6
const LINEUP_GAP: float = 5.0

var _main: Node
var _out: String = "user://shots"
var _seconds: float = 150.0
var _frame: int = 0
var _step: int = 0
var _wait: int = 0
var _me: AiPlayer
var _lineup_only: bool = false
var _time: bool = false
var _spans: Array[float] = []
var _last_us: int = 0
const TIME_FRAMES: int = 400


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg == "--lineup":
			_lineup_only = true
		elif arg == "--time":
			_time = true
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	# Keep the real pointer from opening tooltips in the pictures.
	root.gui_disable_input = true


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 10:
		if _frame == 2:
			_main.show_formation()
		return false
	if _time and _step == 4:
		return _time_frames()
	if _wait > 0:
		_wait -= 1
		return false
	_wait = SETTLE
	_step += 1
	if _lineup_only and _step in [3, 4, 5]:
		_step = 6
	match _step:
		1:
			_save("1_formation")
			var map: GameMap = _main.map
			_main._formation.visible = false
			_main.start_match(Loadout.starter(map.config.deck_size, map.config.weight_cap, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
			_main.set_process(false)
			BattleSetup.auto(_main.sim, GameMap.Side.PLAYER, 5)
			_main._after_setup_change()
		2:
			if not _lineup_only:
				_save("2_setup")
			_main._end_setup()
			_me = AiPlayer.new(_main.sim, GameMap.Side.PLAYER, AiPlayer.Difficulty.NORMAL, 7)
			_run(5.0)
		3:
			_save("3_open")
			_run(_seconds)
			_main._selection.select_group(0, true)
		4:
			_save("4_group")
			_look_at_fight(30.0)
		5:
			_save("5_fight")
			var one: Array[Squad] = _main.sim.squads_of(GameMap.Side.PLAYER)
			_main._selection.select_ids(PackedInt32Array([one[0].id]))
			_look_at_fight(64.0)
		6:
			if not _lineup_only:
				_save("6_close")
			_line_up()
		7:
			_save("7_lineup")
			return true
	return false


## One frame of the --time run; true when all four parts are done.
func _time_frames() -> bool:
	if _spans.is_empty() and _last_us == 0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		_main.set_process(true)
	var now: int = Time.get_ticks_usec()
	var part: int = _spans.size() / TIME_FRAMES
	if _last_us != 0:
		_spans.append((now - _last_us) / 1000.0)
	_last_us = now
	if _spans.size() % TIME_FRAMES != 0 or _spans.is_empty():
		return false
	var list: Array[float] = _spans.slice(part * TIME_FRAMES)
	list.sort()
	var sum: float = 0.0
	for v: float in list:
		sum += v
	print("%s: avg %.2f ms, median %.2f, p95 %.2f" % ["hidden" if part % 2 else "shown", sum / list.size(), list[list.size() / 2], list[int(list.size() * 0.95)]])
	var show: bool = part % 2 == 1
	(_main._hud as CanvasLayer).visible = show
	_main._battle3d.overlay.visible = show
	return part == 3


func _run(seconds: float) -> void:
	var sim: Simulation = _main.sim
	for i: int in roundi(seconds * Simulation.TICK_RATE):
		if sim.winner != Simulation.NO_WINNER:
			break
		sim.step()
		_me.update()
		_main.ai.update()
		_main._units.capture_tick()
		_main._battle3d.units.capture_tick()
	_main._battle3d.refresh_ground()
	_main._selection.prune_dead()
	_main._hud.set_battle(sim)


## Centres on the player's squad nearest an enemy it can see, else any squad.
func _look_at_fight(ppc: float) -> void:
	var sim: Simulation = _main.sim
	var at: Vector2 = Vector2.ZERO
	for sq: Squad in sim.squads_of(GameMap.Side.PLAYER):
		if at == Vector2.ZERO or sq.in_contact:
			at = sq.center
	_look(at / sim.map.config.meters_per_cell, ppc)


func _look(cells: Vector2, ppc: float) -> void:
	_main._battle3d.camera.zoom_at(ppc, root.get_visible_rect().size * 0.5)
	_main._battle3d.camera.center_on(cells)


## Every squad and vehicle card, blue on the left half and red on the right,
## on the player's home ground with the HUD and fog out of the way.
func _line_up() -> void:
	var sim: Simulation = _main.sim
	(_main._hud as CanvasLayer).visible = false
	_main._units.selected.clear()
	_main._battle3d.set_active(true)
	_main._battle3d._soldiers.shown = Callable()
	_main._battle3d.overlay.visible = false
	var w: SoldierWorld = sim.soldier_world
	w.soldiers.clear()
	w.squads.clear()
	w.vehicles.clear()
	var mpc: float = sim.map.config.meters_per_cell
	var mid: Vector2 = Vector2(sim.map.width, sim.map.height) * 0.5
	var origin: Vector2 = sim.home_centre(GameMap.Side.PLAYER).lerp(mid, 0.12) + Vector2(-2.0, 2.5)
	var i: int = 0
	for row: Array in UnitType.CARDS:
		var t: UnitType = UnitType.of(row[0])
		if t.kind == UnitType.Kind.AIR:
			continue
		for side: int in 2:
			var at: Vector2 = origin + Vector2(float(i % 6) * LINEUP_GAP * 0.86 + side * 1.9, float(i / 6) * 2.9)
			var e: GroupUnit = sim.field_card(row[0], side, Vector2i(at))
			_place(e, at * mpc, side)
		i += 1
	_look(origin + Vector2(12.0, 4.0), 58.0)


func _place(e: GroupUnit, at_m: Vector2, side: int) -> void:
	var w: SoldierWorld = _main.sim.soldier_world
	var way: Vector2 = Vector2(1.0, 0.35).normalized() if side == 0 else Vector2(-1.0, 0.35).normalized()
	if e is Squad:
		var sq: Squad = e
		sq.facing = way
		sq.in_contact = false
		for s: Soldier in sq.soldiers:
			var p: Vector2 = at_m + Vector2(float(s.slot % 3) * 9.0, float(s.slot / 3) * 11.0)
			s.pos = Vector3(p.x, p.y, 0.0)
			s.stance = Soldier.Stance.STAND
	elif e is CombatVehicle:
		var first: bool = true
		for v: CombatVehicle in w.vehicles.duplicate():
			if v.section_key() == (e as CombatVehicle).section_key():
				if first:
					v.pos = Vector3(at_m.x + 8.0, at_m.y + 10.0, 0.0)
					v.facing = way
					v.turret = way
				else:
					w.vehicles.erase(v)
				first = false


func _save(file: String) -> void:
	var path: String = _out.path_join(file + ".png")
	root.get_texture().get_image().save_png(path)
	print("saved %s" % path)
