class_name FireLines
extends Node2D
## The advanced options for the selected units and the enemy being looked at
## (ViewOptions): a dashed line from each gun to what it is aiming at, and the
## way each round took, which stays a moment and fades. The enemy's show only
## while he and the ground under them are in sight. Reads the simulation,
## changes nothing; works in both views.

const PATH_SEC: float = 2.0
const MOST_PATHS: int = 160
const AIM_WIDTH: float = 1.5
const PATH_WIDTH: float = 2.0
const DASH: float = 7.0
## Own, enemy.
const AIM_COLORS: Array[Color] = [Color(0.5, 0.95, 1.0, 0.8), Color(1.0, 0.45, 0.4, 0.85)]
const PATH_COLORS: Array[Color] = [Color(1.0, 0.92, 0.45, 0.95), Color(1.0, 0.5, 0.25, 0.95)]


class Way:
	extends RefCounted
	var side: int
	## Where it went, metres with height.
	var points: PackedVector3Array = PackedVector3Array()
	var left: float = PATH_SEC
	## Still in the air.
	var round: Round


## Callable(p: Vector3 in metres) -> screen point, height included; the flat
## place in the 2D view.
var place: Callable
## Game speed, 0 while the clock stands still.
var match_speed: float = 1.0
var _sim: Simulation
var _layer: UnitLayer
var _view: WorldView
var _cell_px: float = 1.0
var _ways: Array[Way] = []
var _flying: Dictionary[int, Way] = {}
var _read: int = -1


func setup(sim: Simulation, layer: UnitLayer, view: WorldView, style: StylePack) -> void:
	_sim = sim
	_layer = layer
	_view = view
	_cell_px = float(style.cell_px)
	_ways.clear()
	_flying.clear()
	_read = -1


func _process(delta: float) -> void:
	if _sim == null or _sim.soldier_world == null:
		return
	collect(delta * match_speed)
	queue_redraw()


## Takes in the rounds fired since the last call and ages the others.
func collect(delta: float) -> void:
	var flight: RoundFlight = _sim.soldier_world.rounds
	var on: bool = ViewOptions.is_on(ViewOptions.Option.PATHS)
	if on and _read >= 0:
		var fresh: int = mini(flight.event_count - _read, flight.events.size())
		for i: int in range(flight.events.size() - fresh, flight.events.size()):
			var e: ShotEvent = flight.events[i]
			if e.kind == ShotEvent.Kind.TRACER and watched(e.by):
				var w: Way = Way.new()
				w.side = e.side
				w.points = PackedVector3Array([e.at, e.to])
				_ways.append(w)
		for r: Round in flight.flying:
			if not _flying.has(r.id) and watched(r.by):
				var w: Way = Way.new()
				w.side = r.side
				w.round = r
				w.points = PackedVector3Array([r.from])
				_flying[r.id] = w
				_ways.append(w)
	_read = flight.event_count
	if not on:
		_ways.clear()
		_flying.clear()
		return
	for id: int in _flying.keys():
		var w: Way = _flying[id]
		if w.points[-1] != w.round.pos:
			w.points.append(w.round.pos)
		if not flight.flying.has(w.round):
			w.round = null
			_flying.erase(id)
	var keep: Array[Way] = []
	for w: Way in _ways:
		if w.round == null:
			w.left -= delta
		if w.left > 0.0:
			keep.append(w)
	_ways = keep.slice(maxi(0, keep.size() - MOST_PATHS))


## Whether `id` is selected, or the enemy looked at and in sight.
func watched(id: int) -> bool:
	if id == 0:
		return false
	if _layer.selected.has(id):
		return true
	if not _layer.inspected.has(id):
		return false
	var e: GroupUnit = _sim.world_unit(id)
	return e != null and Viewer.sees_id(_sim.vision, _layer.view_side, id, e.side)


## [from, to, side] in metres for every gun of the watched units on a target.
func aims() -> Array[Array]:
	var out: Array[Array] = []
	for ids: Dictionary[int, bool] in [_layer.selected, _layer.inspected] as Array[Dictionary]:
		for id: int in ids:
			if not watched(id):
				continue
			var e: GroupUnit = _sim.world_unit(id)
			if e is Squad and (e as Squad).riding == null:
				for s: Soldier in (e as Squad).soldiers:
					if s.is_ok() and s.aim != Vector2.ZERO:
						out.append([s.ground_pos(), s.aim_at, e.side])
			elif e is CombatVehicle and e.is_alive():
				var v: CombatVehicle = e
				if v.aim != Vector2.ZERO:
					out.append([v.ground_pos(), v.aim_at, e.side])
				if v.mg_aim != Vector2.ZERO:
					out.append([v.ground_pos(), v.mg_aim_at, e.side])
	return out


func _draw() -> void:
	if _sim == null or _sim.soldier_world == null:
		return
	draw_set_transform_matrix(get_canvas_transform().affine_inverse())
	if ViewOptions.is_on(ViewOptions.Option.AIM):
		for a: Array in aims():
			var from: Vector2 = _ground(a[0])
			var to: Vector2 = _ground(a[1])
			var col: Color = AIM_COLORS[a[2]]
			draw_dashed_line(from, to, col, AIM_WIDTH, DASH)
			draw_arc(to, 5.0, 0.0, TAU, 14, col, AIM_WIDTH, true)
	for w: Way in _ways:
		var col: Color = Color(PATH_COLORS[w.side], PATH_COLORS[w.side].a * clampf(w.left / PATH_SEC, 0.0, 1.0))
		for i: int in w.points.size() - 1:
			if _sees(w.points[i], w.side) and _sees(w.points[i + 1], w.side):
				draw_line(_air(w.points[i]), _air(w.points[i + 1]), col, PATH_WIDTH, true)


func _sees(p: Vector3, side: int) -> bool:
	var c: Vector2i = _sim.map.cell_of_m(Vector2(p.x, p.y))
	return Viewer.owns(_layer.view_side, side) or (_sim.map.in_bounds(c) and Viewer.cell_visible(_sim.vision, _layer.view_side, c))


func _ground(m: Vector2) -> Vector2:
	return _view.world_to_screen(m / _sim.map.config.meters_per_cell * _cell_px)


func _air(p: Vector3) -> Vector2:
	var at: Vector2 = place.call(p) if place.is_valid() else Vector2.INF
	return at if at.is_finite() else _ground(Vector2(p.x, p.y))
