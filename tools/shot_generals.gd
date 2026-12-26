extends SceneTree
## Screenshots of the generals' row with more and more generals (not headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_generals.gd -- --map=hegu --out=<folder>
## Saves the row with three generals and the recruiting list open, then with
## 6 and with 14 generals.

const SETTLE: int = 8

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
		_main._formation.visible = false
		_main.start_match(Loadout.starter(_main.map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
		_main.set_process(false)
		BattleSetup.auto(_main.sim, GameMap.Side.PLAYER, 5)
		_main._end_setup()
		for i: int in 40:
			_main.sim.step()
		_main.sim.sides[GameMap.Side.PLAYER].supply = 13.0
		_main._selection.select_group(1, true)
	elif _frame == 5 + SETTLE:
		_main._hud.group_bar._recruit.pressed.emit()
	elif _frame == 5 + SETTLE * 2:
		_save("recruit")
		_main._hud.group_bar._recruit_panel.hide()
		_recruit_to(6)
	elif _frame == 5 + SETTLE * 3:
		_save("generals_6")
		_recruit_to(14)
	elif _frame == 5 + SETTLE * 4:
		_save("generals_14")
		return true
	return false


func _recruit_to(count: int) -> void:
	var a: Army = _main.sim.armies[GameMap.Side.PLAYER]
	while a.group_count() < count:
		a.recruit(a.recruits()[0], _main.sim.tick)


func _save(file: String) -> void:
	var path: String = _out.path_join(file + ".png")
	root.get_texture().get_image().save_png(path)
	print("saved %s" % path)
