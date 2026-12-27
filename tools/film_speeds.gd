extends SceneTree
## Films a race of one unit type for each speed the roster has (UnitType.field_mps),
## all off together over the same flat ground, with the match's own rules:
##   godot --path . --resolution 1920x1080 --fixed-fps 30 --write-movie <out>.avi --script res://tools/film_speeds.gd
## Prints the time of each. FILM_SEC cuts the film short (a look at the picture).

## One of each speed, fastest first.
const CARDS: Array[StringName] = [&"scout_car", &"light_tank", &"ifv", &"tank", &"mortar", &"mrl", &"spg", &"heavy_tank",
	&"breakthrough_tank", &"infantry", &"javelin"]
const TRACK_M: float = 350.0
## How wide the lanes are, by card; a squad spreads out.
const LANE_M: float = 22.0
const WIDE_LANES: Dictionary[StringName, float] = {&"infantry": 50.0, &"javelin": 30.0}
## Room for the names left of the start and for the times right of the finish.
const LEFT_M: float = 140.0
const RIGHT_M: float = 80.0
const WAIT_SEC: float = 2.0
const END_SEC: float = 3.0

var _main: Node
var _frames: int = 0
var _origin: Vector2
var _mpc: float = 5.0
var _runners: Array[GroupUnit] = []
var _ways: PackedFloat64Array = PackedFloat64Array()
var _times: PackedFloat64Array = PackedFloat64Array()
var _go_tick: int = -1
var _done_frame: int = -1
var _paper: Control


func _initialize() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.practice = true
	_main.map_dir = CombatLab.MAP_DIR
	_main.sim_seed = 3
	_main.style.fog_unexplored = 0.0
	_main.style.fog_explored = 0.0
	root.add_child(_main)
	root.gui_disable_input = true


## Where lane `i` starts, across the track (metres); CARDS.size(): its far side.
func _lane(i: int) -> float:
	var y: float = 0.0
	for k: int in i:
		y += WIDE_LANES.get(CARDS[k], LANE_M)
	return y


func _mid(i: int) -> float:
	return (_lane(i) + _lane(i + 1)) * 0.5


## Top left cell of flat, open, dry ground of `size` cells, or (-1, -1).
func _flat(map: GameMap, size: Vector2i) -> Vector2i:
	for y: int in range(ceili(80.0 / _mpc), map.height - size.y - ceili(60.0 / _mpc)):
		var run: int = 0
		for x: int in range(ceili(150.0 / _mpc), map.width - ceili(80.0 / _mpc)):
			var ok: bool = true
			for dy: int in size.y:
				var c: Vector2i = Vector2i(x, y + dy)
				if map.terrain_at(c) != Terrain.Type.PLAIN or map.elevation_at(c) != map.elevation_at(Vector2i(x, y)):
					ok = false
					break
			run = run + 1 if ok else 0
			if run >= size.x:
				return Vector2i(x - size.x + 1, y)
	return Vector2i(-1, -1)


func _begin() -> void:
	var map: GameMap = _main.map
	_mpc = map.config.meters_per_cell
	(_main._formation as Control).visible = false
	_main.start_match(Loadout.starter(map.config.deck_size, GeneralCatalog.shared()), AiPlayer.Difficulty.NORMAL)
	_main._end_setup()
	_main._after_setup_change()
	(_main._hud as CanvasLayer).visible = false
	(_main._hud as CanvasLayer).process_mode = Node.PROCESS_MODE_DISABLED
	_main._order_marks.visible = false
	var at: Vector2i = _flat(map, Vector2i(ceili((TRACK_M + 70.0) / _mpc), ceili(_lane(CARDS.size()) / _mpc)))
	print("FILM map %dx%d, %.0f m cells, track at %s" % [map.width, map.height, _mpc, at])
	if at.x < 0:
		quit(1)
		return
	_origin = Vector2(at) * _mpc + Vector2(_mpc * 1.5, 0.0)
	var sim: Simulation = _main.sim
	# The generals' bonuses would make them faster than their cards say.
	sim.armies[GameMap.Side.PLAYER].generals.clear()
	var w: SoldierWorld = sim.squad_world()
	for i: int in CARDS.size():
		var p: Vector2 = _origin + Vector2(0.0, _mid(i))
		var t: UnitType = UnitType.of(CARDS[i])
		if t.vehicle:
			var v: CombatVehicle = w.add_vehicle(GameMap.Side.PLAYER, p, CARDS[i])
			v.speed_mps = t.field_mps()
			_runners.append(v)
		else:
			var sq: Squad = sim.spawn_squad(t, GameMap.Side.PLAYER, map.cell_of_m(p))
			_runners.append(sq)
		_ways.append(0.0)
		_times.append(-1.0)
	_paper = Control.new()
	_paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	_paper.draw.connect(_paint)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 50
	root.add_child(layer)
	layer.add_child(_paper)
	_look()


func _start() -> void:
	var w: SoldierWorld = _main.sim.squad_world()
	_go_tick = _main.sim.tick
	for i: int in CARDS.size():
		var to: Vector2 = _origin + Vector2(TRACK_M + 25.0, _mid(i))
		if _runners[i] is Squad:
			w.order_move(_runners[i] as Squad, to, true)
		else:
			w.order_vehicle_move(_runners[i] as CombatVehicle, to)


## Ways found go by the middles of cells, which would lead some across the
## next lane; these keep to the middle of their own.
func _straighten() -> void:
	for i: int in CARDS.size():
		var v: CombatVehicle = _runners[i] as CombatVehicle
		if v != null and not v.needs_path and v.path_index < v.path.size():
			v.path = PackedVector2Array([Vector2(_origin.x + TRACK_M + 25.0, _origin.y + _mid(i))])
			v.path_index = 0


func _look() -> void:
	var mid: Vector2 = _origin + Vector2((TRACK_M + RIGHT_M - LEFT_M) * 0.5, _lane(CARDS.size()) * 0.5 - 8.0)
	_main._battle3d.camera.set_yaw(0.0)
	_main.view.frame(mid / _mpc * _main.style.cell_px, (LEFT_M + TRACK_M + RIGHT_M) / _mpc * _main.style.cell_px)


func _seconds() -> float:
	return (_main.sim.tick - _go_tick) / float(Simulation.TICK_RATE) if _go_tick >= 0 else 0.0


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 4:
		_begin()
	if _frames <= 4 or _paper == null:
		return false
	_main._battle3d._soldiers.shown = Callable()
	_look()
	if _go_tick < 0 and _frames > 34 + roundi(WAIT_SEC * 30.0):
		_start()
	if _go_tick >= 0:
		_straighten()
		var left: int = 0
		for i: int in CARDS.size():
			_ways[i] = SquadLeader.pos_of(_runners[i]).x - _origin.x
			if _times[i] < 0.0:
				if _ways[i] >= TRACK_M:
					_times[i] = _seconds()
					print("FILM %s: %.1f m/s on the card, %.1f s, %.2f m/s" % [CARDS[i], _runners[i].type.field_mps(), _times[i], TRACK_M / _times[i]])
				else:
					left += 1
		if left == 0 and _done_frame < 0:
			_done_frame = _frames
	_paper.queue_redraw()
	var cut: float = float(OS.get_environment("FILM_SEC")) if OS.has_environment("FILM_SEC") else 150.0
	return _frames > cut * 30.0 or (_done_frame > 0 and _frames > _done_frame + END_SEC * 30.0)


func _px(m: Vector2) -> Vector2:
	return _main.view.world_to_screen(m / _mpc * _main.style.cell_px)


func _text(at: Vector2, text: String, size: int, color: Color) -> void:
	var font: Font = _paper.get_theme_default_font()
	_paper.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 10, Color(0, 0, 0, 0.85))
	_paper.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _paint() -> void:
	var high: float = _lane(CARDS.size())
	for i: int in CARDS.size() + 1:
		_paper.draw_line(_px(_origin + Vector2(-12.0, _lane(i))), _px(_origin + Vector2(TRACK_M, _lane(i))), Color(1, 1, 1, 0.22), 2.0)
	for m: int in range(0, roundi(TRACK_M) + 1, 50):
		var ends: bool = m == 0 or m == roundi(TRACK_M)
		_paper.draw_line(_px(_origin + Vector2(m, 0.0)), _px(_origin + Vector2(m, high)), Color(1, 1, 1, 0.9 if ends else 0.25), 5.0 if ends else 2.0)
		_text(_px(_origin + Vector2(m, 0.0)) + Vector2(-30.0, -14.0), "%d m" % m, 28, Color.WHITE)
	for i: int in CARDS.size():
		var y: float = _px(_origin + Vector2(0.0, _mid(i))).y + 14.0
		var t: UnitType = _runners[i].type
		_text(Vector2(34.0, y), t.display_name, 36, Color.WHITE)
		_text(Vector2(272.0, y), "%.1f" % t.field_mps(), 38, Color(1.0, 0.86, 0.35))
		if _times[i] >= 0.0:
			_text(Vector2(_px(_origin + Vector2(TRACK_M + 41.0, 0.0)).x, y), "%.0f 秒" % _times[i], 38, Color(0.6, 1.0, 0.6))
	_text(Vector2(272.0, 56.0), "m/s", 28, Color(0.85, 0.85, 0.85))
	_text(Vector2(34.0, 56.0), "%.1f 秒" % _seconds(), 50, Color.WHITE)
