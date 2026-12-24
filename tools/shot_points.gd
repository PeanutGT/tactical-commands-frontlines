extends SceneTree
## Screenshots of the points of interest (PointSigns; not headless), with the points near the first bridge put into set states:
##   godot --path . --resolution 1600x900 --script res://tools/shot_points.gd -- --map=hegu --out=<folder> [--seconds=25] [--time]
## --time then measures frames with and without the districts. Views: near (being taken), fight (contested,
## camera turned), mid (flags half gone), far (default zoom), all (whole map).

const SETTLE: int = 5
const VIEWS: Array[String] = ["near", "fight", "mid", "far", "all"]

var _main: Node
var _out: String = "user://shots"
var _seconds: float = 25.0
var _frame: int = 0
var _shot: int = -1
const PARTS: int = 6
const TIME_FRAMES: int = 250
var _time: bool = false
var _ground: Material
var _pass: Material
var _spans: Array[float] = []
var _spans_left: int = 0
var _last_us: int = 0
var _sent: Dictionary[int, bool] = {}


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--seconds="):
			_seconds = float(arg.trim_prefix("--seconds="))
		elif arg == "--time":
			_time = true
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	root.gui_disable_input = true


func _process(_delta: float) -> bool:
	_frame += 1
	if _spans_left > 0:
		return _time_frame()
	if _frame < 8:
		return false
	if _frame == 8:
		_begin()
	if _frame % SETTLE != 0:
		return false
	if _shot >= 0:
		var file: String = VIEWS[_shot] + ".png"
		root.get_texture().get_image().save_png(_out.path_join(file))
		print("saved ", file)
	_shot += 1
	if _shot >= VIEWS.size():
		if _time:
			_measure()
			return false
		return true
	_look(VIEWS[_shot])
	return false


## Frame times at the default zoom, in turn with and without the districts.
func _measure() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_look("far")
	_ground = _main._battle3d.terrain.chunks[0].material_override
	_pass = _ground.next_pass
	_spans_left = PARTS * TIME_FRAMES
	_last_us = Time.get_ticks_usec()


func _time_frame() -> bool:
	var now: int = Time.get_ticks_usec()
	_spans.append((now - _last_us) / 1000.0)
	_last_us = now
	_spans_left -= 1
	if _spans_left % TIME_FRAMES == 0:
		_spans.sort()
		print("%s: median %.2f ms" % ["with districts" if _ground.next_pass != null else "without", _spans[_spans.size() / 2]])
		_spans.clear()
		_ground.next_pass = null if _ground.next_pass != null else _pass
	return _spans_left == 0


func _begin() -> void:
	var map: GameMap = _main.map
	_main._formation.visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, map.config.weight_cap, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main.set_process(false)
	BattleSetup.auto(_main.sim, GameMap.Side.PLAYER, 5)
	_main._after_setup_change()
	_main._end_setup()
	var me: AiPlayer = AiPlayer.new(_main.sim, GameMap.Side.PLAYER, AiPlayer.Difficulty.NORMAL, 7)
	for i: int in roundi(_seconds * Simulation.TICK_RATE):
		_main.sim.step()
		me.update()
		_main.ai.update()
		_main._units.capture_tick()
		_main._battle3d.units.capture_tick()
	_send(GameMap.Side.PLAYER, _bridge(1), Vector2(-1.2, 0.3))
	_send(GameMap.Side.PLAYER, _bridge(0), Vector2(-1.6, 0.4))
	_send(GameMap.Side.ENEMY, _bridge(0), Vector2(1.0, -0.8))
	for i: int in 4:
		_main.sim.step()
		_main._units.capture_tick()
		_main._battle3d.units.capture_tick()
	_main._battle3d.refresh_ground()
	_main._hud.set_battle(_main.sim)
	_main._battle3d.camera.set_process(false)
	_state(_bridge(0), GameMap.Side.PLAYER, GameMap.Side.ENEMY, 0.4, 3)
	_state(_bridge(1), CellGroup.NO_OWNER, GameMap.Side.PLAYER, 0.65, 1)


## The points nearest the middle of the map, by how far west they are.
func _bridge(n: int) -> int:
	var map: GameMap = _main.map
	var order: Array = range(map.pois.size())
	var mid: Vector2 = Vector2(map.width, map.height) * Vector2(0.39, 0.5)
	order.sort_custom(func(a: int, b: int) -> bool: return map.pois[a].center.distance_to(mid) < map.pois[b].center.distance_to(mid))
	var two: Array = order.slice(0, 2)
	two.sort_custom(func(a: int, b: int) -> bool: return map.pois[a].center.x < map.pois[b].center.x)
	return two[n]


## Puts a squad and a vehicle of `side` that were not used yet on point `i`.
func _send(side: int, i: int, off: Vector2) -> void:
	var mpc: float = _main.map.config.meters_per_cell
	var to: Vector2 = (_main.map.pois[i].center + off) * mpc
	for sq: Squad in _main.sim.squads_of(side):
		if not _sent.has(sq.id):
			_sent[sq.id] = true
			var from: Vector2 = sq.center
			for s: Soldier in sq.soldiers:
				s.pos += Vector3(to.x - from.x, to.y - from.y, 0.0)
			sq.center = to
			break
	for v: CombatVehicle in _main.sim.soldier_world.vehicles:
		if v.side == side and not _sent.has(v.id):
			_sent[v.id] = true
			v.pos = Vector3(to.x + 4.0, to.y + 26.0, v.pos.z)
			break


func _state(i: int, own: int, taker: int, share: float, presence: int) -> void:
	var p: CapturePoints = _main.sim.points
	p.owner[i] = own
	p.taker[i] = taker
	p.progress[i] = roundi(share * CapturePoints.CAPTURE_TICKS)
	p.presence[i] = presence


func _look(view: String) -> void:
	var cam: CameraRig3D = _main._battle3d.camera
	var map: GameMap = _main.map
	var west: Vector2 = map.pois[_bridge(0)].center
	var east: Vector2 = map.pois[_bridge(1)].center
	cam.set_yaw(deg_to_rad(40.0) if view == "fight" else 0.0)
	var hud: CanvasLayer = _main._hud
	hud.visible = view in ["mid", "far", "all"]
	match view:
		"near":
			cam._apply(34.0, east)
		"fight":
			cam._apply(34.0, west)
		"mid":
			cam._apply(22.5, (west + east) * 0.5)
		"far":
			cam._apply(14.4, (west + east) * 0.5)
		"all":
			cam.fit()
