extends SceneTree
## Films one of the detailed vehicles (tools/blender/make_cars.py) close up in
## a match: it drives up with its commander looking out, fights a carrier and a squad
## and is lost at the end, its turret thrown off (VehicleTop):
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie <out>.avi --script res://tools/film_tank.gd -- [vehicle] [cells wide] [seconds] [lost at] [enemy at] [plain]
## `plain` draws the ordinary model for comparison.

const FROM: Vector2 = Vector2(24.0, 62.0)

var _main: Node
var _frames: int = 0
var _time: float = 0.0
var _args: PackedStringArray
var _v: CombatVehicle
var _foe: CombatVehicle
## The supply truck is still a card unit.
var _truck: SimUnit
var _look: Vector2 = Vector2.INF
var _shot: int = -100000


func _arg(i: int, usual: float) -> float:
	return float(_args[i]) if _args.size() > i else usual


func _initialize() -> void:
	_args = OS.get_cmdline_user_args()
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.practice = true
	_main.map_dir = CombatLab.MAP_DIR
	_main.sim_seed = 3
	_main.style.fog_unexplored = 0.0
	_main.style.fog_explored = 0.0
	root.add_child(_main)
	root.gui_disable_input = true


func _begin() -> void:
	var map: GameMap = _main.map
	(_main._formation as Control).visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main._end_setup()
	_main._after_setup_change()
	(_main._hud as CanvasLayer).visible = false
	(_main._hud as CanvasLayer).process_mode = Node.PROCESS_MODE_DISABLED
	_main._order_marks.visible = false
	var mpc: float = map.config.meters_per_cell
	var world: SoldierWorld = _main.sim.squad_world()
	var card: StringName = StringName(_args[0]) if _args.size() > 0 else &"tank"
	var at: Vector2 = Vector2(CombatLab.X0, 0.0) + FROM
	if card == &"supply_truck":
		for v: CombatVehicle in world.vehicles.duplicate():
			world.vehicles.erase(v)
		_truck = _main.sim.spawn(UnitType.supply_truck(), GameMap.Side.PLAYER, Vector2i(at))
		_main.sim.lead_move(_truck, Vector2i(at + Vector2(14.0, 1.0)), false)
		return
	# One whose turret flies off.
	while _v == null or not VehicleTop.is_thrown(_v.id):
		for v: CombatVehicle in world.vehicles.duplicate():
			world.vehicles.erase(v)
		for v: CombatVehicle in world.add_section(GameMap.Side.PLAYER, at * mpc, card):
			if _v == null or VehicleTop.is_thrown(v.id):
				_v = v
	for v: CombatVehicle in world.vehicles.duplicate():
		if v != _v:
			world.vehicles.erase(v)
	_v.speed_mps = _v.type.field_mps()
	_v.facing = Vector2.RIGHT.rotated(-0.5)
	_v.turret = _v.facing
	_v.mg_way = _v.facing
	_v.max_hp = 100000.0
	_v.hp = _v.max_hp
	# As far as it gets before the enemy comes.
	world.order_vehicle_move(_v, at * mpc + Vector2(minf(90.0, _v.speed_mps * _arg(4, 20.0) * 0.8), 12.0))


## A carrier and a squad, out of the picture.
func _add_foe() -> void:
	var world: SoldierWorld = _main.sim.squad_world()
	_foe = world.add_vehicle(GameMap.Side.ENEMY, _v.ground_pos() + Vector2(110.0, 60.0), &"apc")
	# Hard to kill, but with no more strength than guns think worth a shot.
	_foe.hp = 100000.0
	_foe.weapon = null
	_foe.facing = Vector2.UP
	world.add_squad(GameMap.Side.ENEMY, _v.ground_pos() + Vector2(70.0, -90.0), 5)


func _process(delta: float) -> bool:
	_frames += 1
	if _frames == 4:
		_begin()
	elif _frames > 4:
		_time += delta
		_main._battle3d._soldiers.shown = Callable()
		_main._battle3d._rounds.shown = Callable()
		if _args.has("plain"):
			Soldiers3D.plain_cars = true
		if _truck == null and _foe == null and _time > _arg(4, 6.0):
			_add_foe()
		if _v != null and _v.gun_tick != _shot:
			_shot = _v.gun_tick
			print("FILM main gun fires in frame %d" % _frames)
		if _v != null and not _v.dead and _time > _arg(3, 17.0):
			_v.hp = 0.0
			_v.dead = true
			_v.dead_tick = _main.sim.squad_world().tick
			_v.moving = false
			_v.speed = 0.0
		var rig: CameraRig3D = _main._battle3d.camera
		rig.max_px_per_cell = 500.0
		var at: Vector2 = _v.ground_pos() / _main.map.config.meters_per_cell if _v != null else Vector2(_truck.pos) / Simulation.SUBCELL
		_look = at if _look == Vector2.INF else _look.lerp(at, 1.0 - exp(-3.0 * delta))
		rig.set_yaw(0.75)
		var wide: float = _arg(1, 3.4)
		# The vehicle stands up from the ground, so the middle is a little above it.
		rig.frame(_look + ViewMath3D.screen_to_ground(Vector2(0.0, wide * 0.3), rig.yaw), wide)
	return _frames > 4 and _time > _arg(2, 24.0)
