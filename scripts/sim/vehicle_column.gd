class_name VehicleColumn
extends RefCounted
## Vehicles told to drive as one column (縱列): one behind the other on the
## same road, evenly spaced, at the slowest one's speed, and all of them stop
## when one has to. The order is set by where they stand when they are sent
## off, the ones further along the way in front, and does not change on the
## way. Losing one halts the rest. Each vehicle drives its own path, so
## Traffic still keeps them out of the way of others; this only hands out the
## paths and holds their pace.

## From bumper to bumper on the move, metres.
const GAP_M: float = 16.0
## Closer than this share of its place behind the one ahead, a vehicle waits;
## further off than LATE, the ones in front slow down, and at LOST they wait.
const CLOSE: float = 0.65
const LATE: float = 1.8
const LOST: float = 3.2
## cap_mps 0 means no cap, so one that waits gets this.
const HELD_MPS: float = 0.01
## The way to the road counts this much longer than the road.
const OFF_ROAD: float = 1.3

class Column:
	## Front first.
	var ids: Array[int] = []
	var moving: bool = false
	## Moves after this one, metres.
	var legs: Array[Vector2] = []
	## How far behind the first one each stops, metres.
	var behind: Dictionary[int, float] = {}

var _sim: Simulation
var _columns: Array[Column] = []


func _init(sim: Simulation) -> void:
	_sim = sim


## Puts the vehicles among `units` in one column; false for fewer than two.
func form(units: Array[GroupUnit]) -> bool:
	var ids: Array[int] = []
	for e: GroupUnit in units:
		if e is CombatVehicle and e.is_alive():
			ids.append(e.id)
	if ids.size() < 2:
		return false
	for id: int in ids:
		leave(id)
	var c: Column = Column.new()
	c.ids = ids
	_columns.append(c)
	return true


func leave(id: int) -> void:
	for c: Column in _columns:
		if c.ids.has(id):
			c.ids.erase(id)
			_let_go(id)
			if c.ids.size() < 2:
				_drop(c)
			return


## The ids driving with `id`, front first; empty when it is in no column.
func with(id: int) -> Array[int]:
	var c: Column = _of(id)
	return c.ids.duplicate() if c != null else [] as Array[int]


## Whether `ids` are all in one column.
func together(ids: PackedInt32Array) -> bool:
	if ids.size() < 2:
		return false
	var c: Column = _of(ids[0])
	for id: int in ids:
		if c == null or not c.ids.has(id):
			return false
	return true


## Sends every column whose vehicles are all among `units` to `to` (metres)
## and returns the rest; a vehicle sent off without its column leaves it.
func take_move(units: Array[GroupUnit], to: Vector2, queued: bool) -> Array[GroupUnit]:
	if _columns.is_empty():
		return units
	var ids: Dictionary[int, bool] = {}
	for e: GroupUnit in units:
		ids[e.id] = true
	var gone: Dictionary[int, bool] = {}
	for c: Column in _columns.duplicate() as Array[Column]:
		if not c.ids.all(func(id: int) -> bool: return ids.has(id)):
			continue
		for id: int in c.ids:
			gone[id] = true
			var riders: Squad = _car(id).passengers if _car(id) != null else null
			if riders != null:
				gone[riders.id] = true
		if queued and c.moving:
			c.legs.append(to)
		else:
			c.legs.clear()
			_send(c, to)
	var rest: Array[GroupUnit] = []
	for e: GroupUnit in units:
		if not gone.has(e.id):
			leave(e.id)
			rest.append(e)
	return rest


## Stops the whole column `id` drives in.
func halt(id: int) -> void:
	var c: Column = _of(id)
	if c != null:
		_halt(c)


## Every tick: who has to slow down for whom.
func update() -> void:
	for c: Column in _columns.duplicate() as Array[Column]:
		_update(c)


func _update(c: Column) -> void:
	var w: SoldierWorld = _sim.soldier_world
	var cars: Array[CombatVehicle] = []
	var lost: bool = false
	for id: int in c.ids.duplicate() as Array[int]:
		var v: CombatVehicle = _car(id)
		if v == null or v.dead:
			c.ids.erase(id)
			lost = true
		else:
			cars.append(v)
	if lost and c.moving:
		_halt(c)
	if cars.size() < 2:
		_drop(c)
		return
	if not c.moving:
		return
	var slowest: float = INF
	var going: bool = false
	for v: CombatVehicle in cars:
		slowest = minf(slowest, v.top_mps())
		going = going or v.moving or v.needs_path
	if not going:
		c.moving = false
		for v: CombatVehicle in cars:
			v.cap_mps = 0.0
		if not c.legs.is_empty():
			_send(c, c.legs.pop_front())
		return
	for i: int in cars.size():
		var v: CombatVehicle = cars[i]
		var pace: float = slowest
		if i > 0:
			var near: float = _spread(c, cars[i - 1], v)
			if near < 1.0:
				pace = slowest * clampf((near - CLOSE) / (1.0 - CLOSE), 0.0, 1.0)
				if near <= CLOSE and not cars[i - 1].moving and not cars[i - 1].needs_path:
					# Whoever is ahead has stopped for good.
					w.order_halt(v)
			elif near > 1.15:
				pace = v.top_mps()
		if i < cars.size() - 1 and (cars[i + 1].moving or cars[i + 1].needs_path):
			var far: float = _spread(c, v, cars[i + 1])
			pace = minf(pace, slowest * clampf((LOST - far) / (LOST - LATE), 0.0, 1.0)) if far > LATE else pace
		v.cap_mps = maxf(pace, HELD_MPS)
		if pace < slowest * 0.3:
			# Waiting its turn, not stuck (Traffic).
			v.gain_tick = w.tick


## How far along the road `back` is behind `front`, 1 when just right.
static func _spread(c: Column, front: CombatVehicle, back: CombatVehicle) -> float:
	return (_left(c, back) - _left(c, front)) / _place(front, back)


## What `v` still has to go to where the first one stops, metres.
static func _left(c: Column, v: CombatVehicle) -> float:
	var long: float = c.behind.get(v.id, 0.0)
	if not v.moving:
		return long + v.ground_pos().distance_to(v.target)
	var from: Vector2 = v.ground_pos()
	for k: int in range(v.path_index, v.path.size()):
		long += from.distance_to(v.path[k])
		from = v.path[k]
	return long


static func _place(front: CombatVehicle, back: CombatVehicle) -> float:
	return front.half.x + back.half.x + GAP_M


func _send(c: Column, to: Vector2) -> void:
	var w: SoldierWorld = _sim.soldier_world
	var cars: Array[CombatVehicle] = []
	for id: int in c.ids:
		var v: CombatVehicle = _car(id)
		if v != null and not v.dead:
			cars.append(v)
	if cars.size() < 2:
		return
	var from: Vector2i = _sim.map.cell_of_m(cars[0].ground_pos())
	var goal: Vector2i = w.reachable_near(from, _sim.map.cell_of_m(to), true)
	if goal != _sim.map.cell_of_m(to):
		to = (Vector2(goal) + Vector2(0.5, 0.5)) * _sim.map.config.meters_per_cell
	var way: PackedVector2Array = w.drive_way(cars[0].ground_pos(), to)
	if way.is_empty():
		return
	way.insert(0, cars[0].ground_pos())
	_line_up(cars, way)
	c.ids.assign(cars.map(func(v: CombatVehicle) -> int: return v.id))
	way = w.drive_way(cars[0].ground_pos(), to)
	way.insert(0, cars[0].ground_pos())
	var back: float = 0.0
	for i: int in cars.size():
		var v: CombatVehicle = cars[i]
		var own: PackedVector2Array = way.slice(1)
		if i > 0:
			back += _place(cars[i - 1], v)
			# Onto the first one's road.
			var onto: Array = join(way, v.ground_pos())
			own = w.drive_way(v.ground_pos(), onto[1])
			own.append_array(way.slice(int(onto[0]) + 1))
		c.behind[v.id] = back
		own = cut_end(v.ground_pos(), own, back)
		_sim._take_world(v)
		w.follow_way(v, own)
		v.cap_mps = HELD_MPS if i > 0 else 0.0
	c.moving = true


## Where a vehicle at `at` best joins `way`: [index of that leg (from its
## point to the next), the place on it, metres from `at` to the end that way].
static func join(way: PackedVector2Array, at: Vector2) -> Array:
	var after: float = 0.0
	var best: Array = [0, at, INF]
	for k: int in range(way.size() - 2, -1, -1):
		var on: Vector2 = Geometry2D.get_closest_point_to_segment(at, way[k], way[k + 1])
		var long: float = at.distance_to(on) * OFF_ROAD + on.distance_to(way[k + 1]) + after
		if long < best[2]:
			best = [k, on, long]
		after += way[k].distance_to(way[k + 1])
	return best


## Sorts `cars` by who has the least way to go along `way`.
static func _line_up(cars: Array[CombatVehicle], way: PackedVector2Array) -> void:
	var left: Dictionary[int, float] = {}
	for v: CombatVehicle in cars:
		left[v.id] = join(way, v.ground_pos())[2]
	cars.sort_custom(func(a: CombatVehicle, b: CombatVehicle) -> bool:
		return left[a.id] < left[b.id] if left[a.id] != left[b.id] else a.id < b.id)


## `way`, walked from `from`, without its last `less` metres; empty when it is
## no longer than that.
static func cut_end(from: Vector2, way: PackedVector2Array, less: float) -> PackedVector2Array:
	var out: PackedVector2Array = way.duplicate()
	while not out.is_empty() and less > 0.0:
		var last: Vector2 = out[-1]
		var before: Vector2 = out[-2] if out.size() > 1 else from
		var long: float = last.distance_to(before)
		if long > less:
			out[-1] = last.move_toward(before, less)
			return out
		less -= long
		out.remove_at(out.size() - 1)
	return out


func _halt(c: Column) -> void:
	c.moving = false
	c.legs.clear()
	for id: int in c.ids:
		_let_go(id)
		if _car(id) != null:
			_sim.soldier_world.order_halt(_car(id))


func _drop(c: Column) -> void:
	for id: int in c.ids:
		_let_go(id)
	_columns.erase(c)


func _let_go(id: int) -> void:
	if _car(id) != null:
		_car(id).cap_mps = 0.0


func _car(id: int) -> CombatVehicle:
	return _sim.world_unit(id) as CombatVehicle


func _of(id: int) -> Column:
	for c: Column in _columns:
		if c.ids.has(id):
			return c
	return null


func hash_parts() -> Array:
	return _columns.map(func(c: Column) -> Array: return [c.ids, c.moving, c.legs])
