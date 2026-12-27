extends SceneTree
## Screenshots of the rings and icons on units under skills (not headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_skills.gd -- --map=hegu --out=<folder>
## near: each man and vehicle ringed; far: one ring per squad.

const P: int = GameMap.Side.PLAYER

var _main: Node
var _out: String = "user://shots"
var _frame: int = 0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	root.gui_disable_input = true


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 5:
		_main.start_match(Loadout.starter(_main.map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	elif _frame == 13:
		BattleSetup.auto(_main.sim, P, 5)
		_main._after_setup_change()
		_main._end_setup()
		_main.set_process(false)
		_main.sim.step()
		_mark_units()
		_look(60.0)
	elif _frame == 25:
		_save("near")
		_look(18.0)
	elif _frame == 37:
		_save("far")
		return true
	return false


## A different effect on each section, some with two.
func _mark_units() -> void:
	var sim: Simulation = _main.sim
	var on: int = sim.tick + 10000
	for u: GroupUnit in sim.group_units():
		if u.side != P:
			continue
		match u.section_key() % 6:
			0: u.boost_until = on
			1: u.rapid_until = on
			2: u.mended_tick = sim.tick
			3: u.ambush_armed = true
			4:
				u.boost_until = on
				u.rapid_until = on
			5:
				if u is CombatVehicle:
					u.aps_until = on
					(u as CombatVehicle).shield = 100.0


func _look(ppc: float) -> void:
	var at: Vector2 = Vector2.ZERO
	for u: GroupUnit in _main.sim.group_units():
		if u.side == P and u is CombatVehicle:
			at = _main.sim.world_cells(u)
			break
	var cam: Variant = _main._battle3d.camera
	cam.zoom_at(ppc, root.get_visible_rect().size * 0.5)
	cam.center_on(at)


func _save(file: String) -> void:
	var path: String = _out.path_join(file + ".png")
	root.get_texture().get_image().save_png(path)
	print("saved %s" % path)
