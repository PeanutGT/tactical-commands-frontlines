extends SceneTree
## Screenshots of the four generals and the player's groups (not headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_groups.gd -- --map=hegu --out=<folder>
## Saves the 編成 screen with a gap in the line-up, the setup screen, the
## battle before any group is made, with three groups and with all nine.

const SETTLE: int = 8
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
		var l: Loadout = Loadout.starter(_main.map.config.deck_size, GeneralCatalog.shared())
		l.generals.remove_at(1)
		_main.show_formation()
		_main._formation.loadout = l
		for id: StringName in _main._formation._general_buttons:
			_main._formation._general_buttons[id].set_pressed_no_signal(l.generals.has(id))
		_main._formation._rebuild_group_rows()
	elif _frame == 5 + SETTLE:
		_save("formation")
		_main._formation.visible = false
		_main.start_match(Loadout.starter(_main.map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	elif _frame == 5 + SETTLE * 2:
		_save("setup_empty")
		BattleSetup.auto(_main.sim, P, 5)
		_main._after_setup_change()
	elif _frame == 5 + SETTLE * 3:
		_save("setup_auto")
		_main._end_setup()
		_main.set_process(false)
		_main.sim.step()
		_regroup(func(_i: int) -> int: return Army.IDLE)
	elif _frame == 5 + SETTLE * 4:
		_save("no_groups")
		_regroup(func(i: int) -> int: return 0 if i < 14 else 1 + i % 2)
		_main._selection.select_group(0, true)
	elif _frame == 5 + SETTLE * 5:
		_save("groups_3")
		_regroup(func(i: int) -> int: return i % 9)
		GeneralSkills.use(_main.sim, P, 0)
	elif _frame == 5 + SETTLE * 6:
		_save("groups_9")
		return true
	return false


## Puts the player's i-th squad or section into group `pick(i)`.
func _regroup(pick: Callable) -> void:
	var a: Army = _main.sim.armies[P]
	var keys: Array[int] = []
	for u: GroupUnit in _main.sim.group_units():
		if a.eligible(u):
			if not keys.has(u.section_key()):
				keys.append(u.section_key())
			a.assign(u, pick.call(keys.find(u.section_key())), _main.sim.tick)
	a.refresh(_main.sim.group_units(), _main.sim.tick)


func _save(file: String) -> void:
	var path: String = _out.path_join(file + ".png")
	root.get_texture().get_image().save_png(path)
	print("saved %s" % path)
