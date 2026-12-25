extends SceneTree
## Screenshots of units in training (not headless): the hand's list and the
## marks at the points, a deploy order being dragged, and its picker:
##   godot --path . --resolution 1600x900 --script res://tools/shot_training.gd -- --map=hegu --out=<folder>

const SETTLE: int = 6
const VIEWS: Array[String] = ["training", "near", "drag", "picker", "flat"]

var _main: Node
var _out: String = "user://shots"
var _frame: int = 0
var _shot: int = -1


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
	if _frame < 8:
		return false
	if _frame == 8:
		_begin()
	if _frame % SETTLE != 0:
		return false
	if _shot >= 0:
		root.get_texture().get_image().save_png(_out.path_join(VIEWS[_shot] + ".png"))
		print("saved ", VIEWS[_shot])
	_shot += 1
	if _shot >= VIEWS.size():
		return true
	_look(VIEWS[_shot])
	return false


func _begin() -> void:
	var map: GameMap = _main.map
	_main._formation.visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, map.config.weight_cap, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main.set_process(false)
	BattleSetup.auto(_main.sim, GameMap.Side.PLAYER, 5)
	_main._after_setup_change()
	_main._end_setup()
	var sim: Simulation = _main.sim
	for i: int in 5:
		sim.step()
	var held: Array[int] = Training.places(sim, GameMap.Side.PLAYER)
	for order: Array in [[&"deploy_heavy", &"tank", 0], [&"deploy_light", &"infantry", 0], [&"deploy_medium", &"ifv", 1], [&"deploy_light", &"infantry", 1]]:
		sim.sides[0].hand[0] = order[0]
		sim.sides[0].supply = 12.0
		sim.issue(SimCommand.deploy_order(0, 0, order[0], Vector2i(sim.map.pois[held[mini(order[2], held.size() - 1)]].center), order[1]))
		for i: int in 40:
			sim.step()
		print(order[1], " ", Simulation.Deploy.keys()[sim.last_deploy[0]])
	if sim.trainings.size() > 1:
		sim.trainings[1].paused = true
	sim.sides[0].hand[0] = &"deploy_medium"
	_main._units.capture_tick()
	_main._battle3d.units.capture_tick()
	_main._battle3d.refresh_ground()
	_main._hud.set_battle(sim)
	_main._battle3d.camera.set_process(false)


func _look(view: String) -> void:
	var sim: Simulation = _main.sim
	var place: int = Training.places(sim, 0)[0]
	var at: Vector2 = sim.map.pois[place].center
	var cam: CameraRig3D = _main._battle3d.camera
	match view:
		"training":
			cam._apply(14.4, at)
		"near":
			cam._apply(30.0, at)
		"drag":
			cam._apply(10.0, at)
			_main._deploy.set_card(&"deploy_medium")
			_main._deploy.set_cursor(Vector2i(at) + Vector2i(2, 2))
		"picker":
			_main._deploy.set_card(SideState.EMPTY)
			_main._on_card_dropped(0, &"deploy_medium", _main.view.world_to_screen(at * float(_main.style.cell_px)))
		"flat":
			_main._cancel_deploy_pick()
			_main.set_view_3d(false)
			_main.view.center_on(at * float(_main.style.cell_px))
