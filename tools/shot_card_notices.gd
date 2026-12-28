extends SceneTree
## Screenshots of the notices for the enemy's cards and of the rings where
## cards are about to work, in a staged scene with no AI (not headless):
##   godot --path . --resolution 1600x900 --script res://tools/shot_card_notices.gd -- --map=hegu288 --out=<folder>
## 1: several notices; 2: one opened, enemy shells on the way; 3: every kind
## of own card waiting; 4: a deploy order opened.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY

var _main: Node
var _out: String = "user://shots"
var _frame: int = 0
var _at: Vector2i


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	# No AI, and nothing is written to the player's files.
	_main.practice = true
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frame += 1
	match _frame:
		5:
			_main.start_match(Loadout.starter(_main.map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
		13:
			BattleSetup.auto(_main.sim, P, 5)
			_main._after_setup_change()
			_main._end_setup()
			_main.set_process(false)
			var sq: Squad = _main.sim.squads_of(P)[0]
			_at = Vector2i(_main.sim.world_cells(sq).floor())
			_main._battle3d.camera.zoom_at(30.0, root.get_visible_rect().size * 0.5)
			_main._battle3d.camera.center_on(Vector2(_at))
			_steps(5)
			_enemy(&"deploy_medium", Vector2i(-1, -1))
			_enemy(&"field_mend", Vector2i(3, 3))
			_enemy(&"deploy_medium", Vector2i(-1, -1))
			_enemy(&"artillery", _at)
			_enemy(&"line_barrage", _at + Vector2i(0, 12))
			_steps(30)
		25:
			_save("1_notices")
			_press(1)
		37:
			_save("2_opened")
			_press(1)
			for c: StringName in [&"smoke", &"drone_recon", &"field_repair", &"barrage"]:
				_put(P, c, _at + Vector2i(3, -3))
			_steps(20)
		49:
			_save("3_own_waiting")
			_press(3)
		61:
			_save("4_deploy")
			return true
	return false


func _steps(n: int) -> void:
	for i: int in n:
		_main.sim.step()
	_main._units.capture_tick()
	_main._battle3d.units.capture_tick()


## A real click on notice `i`, through the window's input.
func _press(i: int) -> void:
	var at: Vector2 = _main._hud.card_notices._notices[i].get_global_rect().get_center()
	for down: bool in [true, false]:
		var mb: InputEventMouseButton = InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.position = at
		mb.global_position = at
		mb.pressed = down
		root.push_input(mb, true)


func _enemy(card: StringName, at: Vector2i) -> void:
	_put(E, card, at)
	_steps(4)


## Puts `card` in play as Simulation._run_deploy does, without paying.
func _put(side: int, card: StringName, at: Vector2i) -> void:
	var sim: Simulation = _main.sim
	sim.card_plays.append(CardPlay.new(side, card, sim.tick))
	if not Card.is_deploy(card):
		sim.effects.append(Support.play(sim, side, card, at))


func _save(file: String) -> void:
	var path: String = _out.path_join(file + ".png")
	root.get_texture().get_image().save_png(path)
	print("saved %s" % path)
