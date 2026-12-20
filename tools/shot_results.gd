extends SceneTree
## Screenshot of the results screen after an AI-against-AI match (not headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_results.gd -- --out=/tmp/results.png [--map=res://maps/hecheng] [--minutes=15] [--seed=18]
## The west side's AI plays for the player, so the screen reads its groups.

var _frames: int = 0
var _out: String = "user://results.png"
var _show: Callable


func _initialize() -> void:
	var dir: String = "res://maps/hecheng"
	var minutes: float = 15.0
	var seed_value: int = 18
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--map="):
			dir = arg.trim_prefix("--map=")
		elif arg.begins_with("--minutes="):
			minutes = float(arg.trim_prefix("--minutes="))
		elif arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
	var sim: Simulation = Simulation.new(MapLoader.load_map(dir), seed_value)
	AiPlayer.setup(sim, GameMap.Side.PLAYER, seed_value)
	AiPlayer.setup(sim, GameMap.Side.ENEMY, seed_value + 100)
	var a: AiPlayer = AiPlayer.new(sim, GameMap.Side.PLAYER, AiPlayer.Difficulty.NORMAL, seed_value)
	var b: AiPlayer = AiPlayer.new(sim, GameMap.Side.ENEMY, AiPlayer.Difficulty.NORMAL, seed_value + 100)
	var cap: int = int(minutes * 60.0 * Simulation.TICK_RATE)
	while sim.tick < cap and sim.winner == Simulation.NO_WINNER:
		sim.step()
		a.update()
		b.update()
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.18, 0.2, 0.17)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var menu: MatchMenu = MatchMenu.new()
	root.add_child(menu)
	var w: int = sim.winner if sim.winner != Simulation.NO_WINNER else (0 if sim.battle.index.total >= 0.0 else 1)
	var title: String = ["勝利", "敗北", "平手"][mini(w, 2)]
	var col: Color = UiTheme.side_color(w) if w <= 1 else UiTheme.UNKNOWN
	var summary: ResultSummary = ResultSummary.from_sim(sim, sim.end_reason, w)
	_show = func() -> void: menu.show_result(title, summary, col, sim.stats)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		_show.call()
	if _frames == 10:
		root.get_texture().get_image().save_png(_out)
		return true
	return false
