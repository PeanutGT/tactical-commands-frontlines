extends SceneTree
## Screenshots of the selection readout in a small staged fight, no AI (not
## headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_panel.gd -- --map=hegu288 --out=<folder>
## Saves: one squad, one tank section, a squad with an enemy tank section
## looked at, an enemy squad, several units, an enemy lost from
## sight beside one picked soldier, a section with one tank in sight.

const SETTLE: int = 12
const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY

var _main: Node
var _out: String = "user://shots"
var _frame: int = 0
var _step: int = 0
var _wait: int = 0
var _own: Array[GroupUnit] = []
var _foes: Array[GroupUnit] = []


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.practice = true
	root.add_child(_main)
	root.gui_disable_input = true


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame > 10:
		_main._scale_lines()
	if _frame < 10:
		return false
	if _wait > 0:
		_wait -= 1
		return false
	_wait = SETTLE
	_step += 1
	match _step:
		1:
			_stage()
		2:
			_pick([_own[0]])
		3:
			_save("1_squad")
			_pick([_own[1]])
		4:
			_save("2_tanks")
			_pick([_own[0]])
			_look_at_enemy(_foes[1])
		5:
			_save("3_enemy_tanks")
			_pick([_own[1]])
			_look_at_enemy(_foes[0])
		6:
			_save("4_enemy_squad")
			_pick(_own)
		7:
			_save("5_many")
			_pick([_own[0]])
			_main._selection.focus_soldier = (_own[0] as Squad).soldiers[1].id
			# Out of sight for five seconds.
			_look_at_enemy(_foes[1])
			_main._hud.enemy_panel.refresh()
			_main.sim.vision.seen[P].clear()
			_main.sim.tick += 5 * Simulation.TICK_RATE
		8:
			_save("6_lost_and_one_man")
			_main.sim.vision.seen[P][_foes[1].id] = true
			_main._selection.select_ids(PackedInt32Array([_own[1].id]))
		9:
			_save("7_one_seen")
			_main._battle3d.camera.zoom_at(24.0, root.get_visible_rect().size * 0.5)
			_pick([_own[3]])
		10:
			_save("8_reach_tank")
			_pick([])
			_look_at_enemy(_foes[1])
		11:
			_save("9_reach_enemy")
			_pick([_own[0]])
			_main._battle3d.camera.zoom_at(46.0, root.get_visible_rect().size * 0.5)
			ViewOptions.set_on(ViewOptions.Option.AIM, true)
			ViewOptions.set_on(ViewOptions.Option.PATHS, true)
			_wait = 2
		12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23:
			for i: int in 3:
				_main.sim.step()
				_main._units.capture_tick()
				_main._battle3d.units.capture_tick()
			_wait = 2
		24:
			_save("10_aims_paths")
			_time_reach()
			ViewOptions.set_on(ViewOptions.Option.AIM, false)
			ViewOptions.set_on(ViewOptions.Option.PATHS, false)
			_moves()
		25:
			_save("11_moves")
			_main._battle3d.camera.zoom_at(96.0, root.get_visible_rect().size * 0.5)
		26:
			_save("12_moves_close")
			_main._battle3d.camera.zoom_at(12.0, root.get_visible_rect().size * 0.5)
		27:
			_save("13_moves_far")
			return true
	return false


## Sends the vehicles off, with a stop on the way, and one waiting order.
func _moves() -> void:
	var sim: Simulation = _main.sim
	_main._path_decals.active = true
	for i: int in [1, 3] as Array[int]:
		var ids: PackedInt32Array = PackedInt32Array(_main._selection._card_ids(_own[i]))
		var at: Vector2i = Vector2i(sim.world_cells(_own[i]).floor())
		sim.issue(SimCommand.move(P, ids, at + Vector2i(3 * i - 4, -9), false, i == 3))
		sim.issue(SimCommand.move(P, ids, at + Vector2i(8, -12), true))
	for k: int in 12:
		sim.step()
		_main._units.capture_tick()
		_main._battle3d.units.capture_tick()
	_main._selection.show_pending = true
	sim.issue(SimCommand.move(P, PackedInt32Array([_own[0].id]), Vector2i(sim.world_cells(_own[0]).floor()) + Vector2i(6, -3)))
	_main._selection.queue_redraw()


## Milliseconds to work out the ground of a selection anew.
func _time_reach() -> void:
	_pick(_own)
	var sim: Simulation = _main.sim
	for cold: bool in [true, false] as Array[bool]:
		if cold:
			sim.vision._views.clear()
		var t: int = Time.get_ticks_usec()
		UnitReach.of(sim.vision, UnitReach.posts(sim, P, PackedInt32Array(_main._units.selected.keys()))).image()
		print("reach of %d units, %s: %.1f ms" % [_main._units.selected.size(), "cold" if cold else "cached", (Time.get_ticks_usec() - t) / 1000.0])


func _stage() -> void:
	_main._formation.visible = false
	_main._start_menu.visible = false
	_main._show_screen(null)
	_main.start_match(Loadout.starter(_main.map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main.set_process(false)
	_main._end_setup()
	var sim: Simulation = _main.sim
	var at: Vector2i = _open_ground()
	for id: StringName in [&"infantry", &"tank", &"javelin", &"ifv"] as Array[StringName]:
		_own.append(sim.field_card(id, P, at + Vector2i(_own.size() * 3 - 4, 5)))
	for id: StringName in [&"infantry", &"heavy_tank"] as Array[StringName]:
		_foes.append(sim.field_card(id, E, at + Vector2i(_foes.size() * 5 - 2, -4)))
	for i: int in 6 * Simulation.TICK_RATE:
		sim.step()
		_main._units.capture_tick()
		_main._battle3d.units.capture_tick()
	_main._battle3d.refresh_ground()
	_main._hud.set_battle(sim)
	_main._battle3d.camera.zoom_at(46.0, root.get_visible_rect().size * 0.5)
	_main._battle3d.camera.center_on(Vector2(at))


## The middle of the open cells nearest the player's side of the map centre.
func _open_ground() -> Vector2i:
	var map: GameMap = _main.map
	var mid: Vector2i = Vector2i(map.width / 2, map.height / 2)
	for r: int in range(0, mid.x - 12, 3):
		for a: int in 16:
			var c: Vector2i = mid + Vector2i(Vector2.from_angle(TAU * a / 16.0) * r)
			if _open(map, c):
				return c
	return mid


func _open(map: GameMap, c: Vector2i) -> bool:
	for y: int in range(-7, 8):
		for x: int in range(-7, 10):
			var at: Vector2i = c + Vector2i(x, y)
			if not map.is_playable(at) or map.terrain_at(at) != Terrain.Type.PLAIN:
				return false
	return true


func _pick(units: Array[GroupUnit]) -> void:
	var ids: PackedInt32Array = PackedInt32Array()
	for e: GroupUnit in units:
		ids.append_array(_main._selection._card_ids(e))
	_main._selection.select_ids(ids)


func _look_at_enemy(e: GroupUnit) -> void:
	if _main._selection.has_method(&"inspect"):
		_main._selection.call(&"inspect", e)


func _save(file: String) -> void:
	var path: String = _out.path_join(file + ".png")
	root.get_texture().get_image().save_png(path)
	print("saved %s" % path)
