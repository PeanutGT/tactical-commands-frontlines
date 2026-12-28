extends SceneTree
## Screenshots of the campaign level 渡河 (not headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_crossing.gd -- --out=<folder> --campaign=crossing[-break]
## From the start: the menu entry, the opening, the column on the one-lane
## bridge. From the break: the broken bridge, half repaired, repaired, people
## in the ford, and the result.

const P: int = GameMap.Side.PLAYER
const SETTLE: int = 8

var _main: Node
var _out: String = "user://shots"


func _initialize() -> void:
	var at_break: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		at_break = at_break or arg.ends_with("-break")
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	root.gui_disable_input = true
	await process_frame
	_main.paused = true
	if at_break:
		_from_break()
	else:
		_from_start()


func _from_start() -> void:
	var sim: Simulation = _main.sim
	_run(0.2)
	await _save("1_start")
	var car: CombatVehicle = sim.vehicles_of(P).filter(func(v: CombatVehicle) -> bool: return v.type.id != UnitType.TRUCK)[0]
	sim.issue(SimCommand.move(P, [car.id], Vector2i(28, 114)))
	_run(14.0)
	var convoy: PackedInt32Array = [car.id]
	for t: CombatVehicle in _main.level.trucks:
		convoy.append(t.id)
	sim.issue(SimCommand.vehicle_column(P, convoy, true))
	sim.issue(SimCommand.move(P, convoy, Vector2i(31, 101)))
	_run(26.0)
	_main._selection.select_ids(convoy)
	await _save("2_column", Vector2(30.0, 107.0), 24.0)
	_main.set_menu(true)
	await _save("3_menu")
	_main.set_menu(false)
	_main._hand.visible = false
	_main.show_start()
	await _save("4_start_menu")
	quit()


func _from_break() -> void:
	var sim: Simulation = _main.sim
	var level: CrossingLevel = _main.level
	_run(1.0)
	await _save("5_break")
	var squads: PackedInt32Array = []
	for s: Squad in sim.squads_of(P):
		if s.type.id != UnitType.VILLAGERS:
			squads.append(s.id)
	sim.issue(SimCommand.field_job(P, squads))
	sim.issue(SimCommand.unload(P, [level.trucks[0].id]))
	_run(30.0)
	sim.issue(SimCommand.move(P, [level.villagers[0].id], Vector2i(36, 91)))
	_run(24.0)
	_main._selection.select_ids(squads)
	await _save("6_gangway", Vector2(34.0, 98.0), 18.0)
	_run(40.0)
	await _save("7_repaired", Vector2(34.0, 98.0), 18.0)
	for i: int in [1, 2] as Array[int]:
		var at: Vector2 = Vector2(41.0, 135.5 + i) * sim.map.config.meters_per_cell
		sim.soldier_world.order_halt(level.trucks[i])
		level.trucks[i].pos = Vector3(at.x, at.y, 0.0)
		sim.soldier_world.order_unload(level.trucks[i])
		sim.issue(SimCommand.move(P, [level.villagers[i].id], Vector2i(50, 136)))
	_run(25.0)
	await _save("8_ford", Vector2(44.0, 136.0), 22.0)
	_run(300.0)
	_main._show_result()
	await _save("9_result")
	quit()


func _run(seconds: float) -> void:
	for i: int in roundi(seconds * Simulation.TICK_RATE):
		if _main.sim.winner != Simulation.NO_WINNER:
			break
		_main.sim.step()
		_main.level.update()
		_main._units.capture_tick()
		_main._battle3d.units.capture_tick()
	_main._battle3d.refresh_ground()


func _save(shot: String, at: Vector2 = Vector2.INF, cells: float = 0.0) -> void:
	if at.is_finite():
		_main.view.frame(at * float(_main.style.cell_px), cells * float(_main.style.cell_px))
	for i: int in SETTLE:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(shot + ".png"))
