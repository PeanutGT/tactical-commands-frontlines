extends SceneTree
## Screenshot of the 編成 screen (not headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_formation.gd -- --out=/tmp/formation.png [--page=0]

var _frames: int = 0
var _out: String = "user://formation.png"
var _page: int = 0
var _screen: FormationScreen


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--page="):
			_page = int(arg.trim_prefix("--page="))
	_screen = (load("res://scenes/ui/formation_screen.tscn") as PackedScene).instantiate() as FormationScreen
	root.add_child(_screen)
	var l: Loadout = Loadout.starter(8, 40, GeneralCatalog.shared())
	_screen.setup(l, 8, 40, AiPlayer.Difficulty.NORMAL, MapCatalog.list(), "res://maps/gaotai")
	_screen.step_cap(0, 4)
	_screen.step_cap(4, -6)
	_screen.step_cap(0, 6)
	_screen.show_page(_page as FormationScreen.Page)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 10:
		root.get_texture().get_image().save_png(_out)
		return true
	return false
