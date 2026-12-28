class_name SquadWorks
extends RefCounted
## Field works dug by infantry squads in a match (the squads' side of
## Simulation's field works): a BUILD order gives each squad a
## share of the line's cells; the squad walks next to the first cell still
## to do, works it for FieldWorks.work_ticks (quicker with its group's works
## bonuses) and moves on. Coming under fire, or any other order, calls the
## job off. A FIELD_JOB order (bridge job) sets a squad on or right by a
## bridge to blow it, one beside a broken bridge to rebuild it for supply, and any
## other to cut the wire around it; only losses call a bridge job off, being
## in sight of the enemy does not. State lives here, keyed by squad id, so the soldier world stays
## unaware of field works.

## How near the cell (cells, from the squad's centre) the squad must stand.
const REACH_CELLS: float = 1.2
## The fuse is lit once the squad is clear of the bridge, or after this long.
const CLEAR_TICKS: int = 20 * Simulation.TICK_RATE

## What a FIELD_JOB order would do where the squad stands.
enum Site { NONE, DEMOLISH, REPAIR, WIRE }

class Job:
	## DEMOLISH or REPAIR on `bridge`; NONE for the cells in `queue`.
	var site: Site = Site.NONE
	var bridge: int = -1
	var side: int = 0
	## The squad's health a tick ago, to notice losses.
	var health: float = 0.0
	var kind: int = Works.Type.NONE
	var queue: Array[Vector2i] = []
	## Ticks left on the first cell; 0 while walking there.
	var left: int = 0

var _sim: Simulation
var _jobs: Dictionary[int, Job] = {}
## Charges planted whose fuse waits for the squad to get off the bridge:
## squad id -> [bridge, ticks it still waits at most].
var _planted: Dictionary[int, Array] = {}


func _init(sim: Simulation) -> void:
	_sim = sim


func busy(id: int) -> bool:
	return _jobs.has(id)


## Ticks left on the cell being worked, 0 while walking or idle.
func left(id: int) -> int:
	return _jobs[id].left if _jobs.has(id) else 0


## Middle of the cell squad `id` is digging or wiring right now (cells),
## Vector2.INF when it does not.
func digging_at(id: int) -> Vector2:
	if left(id) <= 0 or _jobs[id].queue.is_empty():
		return Vector2.INF
	return Vector2(_jobs[id].queue[0]) + Vector2(0.5, 0.5)


## Calls the job off; an unfinished repair gives its supply back.
func cancel(id: int) -> void:
	if _jobs.has(id) and _jobs[id].site == Site.REPAIR and not _sim.bridges.in_stages(_jobs[id].bridge):
		_sim.sides[_jobs[id].side].gain(Bridges.REPAIR_COST, _sim.map.config.supply_cap)
	_drop(id)


## The job of squad `id` is over, done or not.
func _drop(id: int) -> void:
	_jobs.erase(id)
	var sq: Squad = _sim.squad(id)
	if sq != null:
		sq.digging_for = null


## `sq` digs a trench on `cells` where it holds the line for its general's
## `order` (DigIn).
func dig_in(sq: Squad, cells: Array[Vector2i], for_order: GroupOrder) -> void:
	order([sq] as Array[Squad], Works.Type.TRENCH, cells)
	sq.digging_for = for_order


## What `sq` could do with a FIELD_JOB order right now.
func site_of(sq: Squad) -> Site:
	if not sq.type.can_dig() or sq.riding != null or sq.housed != null:
		return Site.NONE
	var c: Vector2i = _sim.map.cell_of_m(sq.anchor)
	if _standing_near(c) >= 0 and not _sim.scripted:
		return Site.DEMOLISH
	if _sim.bridges.broken_near(c) >= 0:
		return Site.REPAIR
	return Site.NONE if _wire_near(c).is_empty() else Site.WIRE


## The standing bridge under or right next to `c`, or -1. A squad may plant
## from the bridge's end.
func _standing_near(c: Vector2i) -> int:
	for off: Vector2i in Simulation.slot_offsets(1):
		var b: int = _sim.bridges.at(c + off)
		if maxi(absi(off.x), absi(off.y)) <= 1 and b >= 0 and not _sim.bridges.broken[b]:
			return b
	return -1


func _wire_near(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			if FieldWorks.needs_work(_sim.map, c + Vector2i(x, y), Works.Type.NONE):
				out.append(c + Vector2i(x, y))
	return out


## FIELD_JOB order for `sq`; false when there is nothing to do there, or not
## the supply for a repair, or another squad of its side is at that bridge
## already. A bridge job under way just goes on.
func start(sq: Squad) -> bool:
	if _jobs.has(sq.id) and _jobs[sq.id].site != Site.NONE:
		return true
	var site: Site = site_of(sq)
	var c: Vector2i = _sim.map.cell_of_m(sq.anchor)
	var stages: bool = site == Site.REPAIR and _sim.bridges.in_stages(_sim.bridges.broken_near(c))
	if site == Site.NONE or (site == Site.REPAIR and not stages and _sim.sides[sq.side].supply < Bridges.REPAIR_COST):
		return false
	var bridge: int = _standing_near(c) if site == Site.DEMOLISH else (_sim.bridges.broken_near(c) if site == Site.REPAIR else -1)
	if bridge >= 0 and not stages and _taken(bridge, sq.side):
		return false
	cancel(sq.id)
	_sim.soldier_world.order_halt(sq)
	if site == Site.WIRE:
		var none: Array[Squad] = [sq]
		order(none, Works.Type.NONE, _wire_near(c))
		return true
	var j: Job = Job.new()
	j.site = site
	j.side = sq.side
	j.health = _health(sq)
	j.bridge = bridge
	if site == Site.REPAIR and not stages:
		_sim.sides[sq.side].supply -= Bridges.REPAIR_COST
	j.left = bridge_ticks(sq, site)
	_jobs[sq.id] = j
	return true


## Whether a squad of `side` works on bridge `b` or has just mined it.
func _taken(b: int, side: int) -> bool:
	for id: int in _jobs:
		if _jobs[id].bridge == b and _jobs[id].side == side:
			return true
	for id: int in _planted:
		var sq: Squad = _sim.squad(id)
		if _planted[id][0] == b and sq != null and sq.side == side:
			return true
	return false


static func bridge_ticks(sq: Squad, site: Site) -> int:
	return Bridges.PLANT_TICKS if site == Site.DEMOLISH else ceili(Bridges.REPAIR_TICKS / sq.mods.mult(UnitMods.Stat.REPAIR_SPEED))


## How far the bridge job of `sq` is, 0..1; -1 without one.
func bridge_done(sq: Squad) -> float:
	if not _jobs.has(sq.id) or _jobs[sq.id].site == Site.NONE:
		return -1.0
	if _jobs[sq.id].site == Site.REPAIR and _sim.bridges.in_stages(_jobs[sq.id].bridge):
		return _sim.bridges.staged.share()
	return clampf(1.0 - float(_jobs[sq.id].left) / bridge_ticks(sq, _jobs[sq.id].site), 0.0, 1.0)


static func _health(sq: Squad) -> float:
	var h: float = 0.0
	for s: Soldier in sq.soldiers:
		h += s.hp
	return h


func _update_bridge(sq: Squad, j: Job) -> void:
	var health: float = _health(sq)
	if health < j.health or _sim.bridges.broken[j.bridge] != (j.site == Site.REPAIR):
		cancel(sq.id)
		return
	j.health = health
	if j.site == Site.REPAIR and _sim.bridges.in_stages(j.bridge):
		_repair_in_stages(sq, j)
		return
	j.left -= 1
	if j.left > 0:
		return
	_jobs.erase(sq.id)
	if j.site == Site.DEMOLISH:
		_planted[sq.id] = [j.bridge, CLEAR_TICKS]
		if _sim.world_orders.legs(sq.id).is_empty():
			_sim.soldier_world.order_move(sq, _clear_spot(sq, j.bridge), true)
	else:
		_sim.bridges.rebuild(j.bridge)
		_sim._cells_changed(_sim.map.bridges[j.bridge].cells)


## Squads on bridge `b` right now, by id.
func repairing(b: int) -> Array[int]:
	var out: Array[int] = []
	for id: int in _jobs:
		if _jobs[id].bridge == b and _jobs[id].site == Site.REPAIR:
			out.append(id)
	return out


## A tick of `sq`'s share of the work on the bridge that comes back in stages.
func _repair_in_stages(sq: Squad, j: Job) -> void:
	var st: Bridges.Staged = _sim.bridges.staged
	var first: bool = repairing(j.bridge)[0] == sq.id
	st.done_sec += Simulation.TICK_SEC * (1.0 if first else Bridges.Staged.HELP) * sq.mods.mult(UnitMods.Stat.REPAIR_SPEED)
	var cells: Array[Vector2i] = _sim.map.bridges[j.bridge].cells
	if st.done_sec >= st.drive_sec:
		for id: int in repairing(j.bridge):
			_drop(id)
		_sim.bridges.rebuild(j.bridge)
		_sim._cells_changed(cells)
	elif st.done_sec >= st.walk_sec and not _sim.bridges.open_to_walkers(j.bridge):
		_sim.bridges.open_on_foot(j.bridge)
		_sim._cells_changed(cells)


## Splits `cells` among the infantry squads in `squads`, round robin.
func order(squads: Array[Squad], kind: int, cells: Array[Vector2i]) -> void:
	var diggers: Array[Squad] = []
	for sq: Squad in squads:
		if sq.type.can_dig() and sq.riding == null:
			diggers.append(sq)
	for k: int in diggers.size():
		var j: Job = Job.new()
		j.kind = kind
		for i: int in cells.size():
			if i % diggers.size() == k:
				j.queue.append(cells[i])
		cancel(diggers[k].id)
		_jobs[diggers[k].id] = j


## Middle of the nearest cell clear of bridge `b` that `sq` can walk straight to.
func _clear_spot(sq: Squad, b: int) -> Vector2:
	var map: GameMap = _sim.map
	var from: Vector2i = map.cell_of_m(sq.anchor)
	for off: Vector2i in Simulation.slot_offsets(400):
		var c: Vector2i = from + off
		if map.in_bounds(c) and Movement.passable(map, c, false) and not _by_bridge(c, b, 2) \
				and Movement.straight_leg_ok(map, from, c, false, 0.0):
			return (Vector2(c) + Vector2(0.5, 0.5)) * map.config.meters_per_cell
	return sq.anchor


func _by_bridge(c: Vector2i, b: int, reach: int) -> bool:
	for y: int in range(-reach, reach + 1):
		for x: int in range(-reach, reach + 1):
			if _sim.bridges.at(c + Vector2i(x, y)) == b:
				return true
	return false


func _update_planted() -> void:
	for id: int in _planted.keys():
		var b: int = _planted[id][0]
		_planted[id][1] -= 1
		if _sim.bridges.broken[b]:
			_planted.erase(id)
			continue
		var sq: Squad = _sim.squad(id)
		var on_it: bool = false
		if sq != null and sq.riding == null:
			for s: Soldier in sq.soldiers:
				on_it = on_it or (s.is_ok() and _sim.bridges.at(_sim.map.cell_of_m(s.ground_pos())) == b)
			# Still beside it: the rest of its way may cross a corner of it.
			on_it = on_it or (sq.moving and _by_bridge(_sim.map.cell_of_m(sq.anchor), b, 2))
		if not on_it or _planted[id][1] <= 0:
			_sim.bridges.fuses.append([b, Bridges.FUSE_TICKS])
			_planted.erase(id)


func update() -> void:
	_update_planted()
	var w: SoldierWorld = _sim.soldier_world
	if w == null or _jobs.is_empty():
		return
	var mpc: float = _sim.map.config.meters_per_cell
	for id: int in _jobs.keys():
		if not _jobs.has(id):
			continue  # Its bridge was finished together with another squad.
		var sq: Squad = _sim.squad(id)
		var j: Job = _jobs[id]
		if sq == null or sq.is_wiped_out() or sq.riding != null:
			cancel(id)
			continue
		if j.site != Site.NONE:
			_update_bridge(sq, j)
			continue
		if (j.left > 0 or sq.digging_for != null) and sq.in_contact:
			_drop(id)
			continue
		while not j.queue.is_empty() and not FieldWorks.needs_work(_sim.map, j.queue[0], j.kind):
			j.queue.pop_front()
			j.left = 0
		if j.queue.is_empty():
			_drop(id)
			continue
		var c: Vector2i = j.queue[0]
		var centre: Vector2 = Vector2(c) + Vector2(0.5, 0.5)
		if sq.anchor.distance_to(centre * mpc) > REACH_CELLS * mpc:
			j.left = 0
			if not sq.moving and not sq.needs_path:
				w.order_move(sq, centre * mpc, true)
			continue
		if j.left <= 0:
			w.order_halt(sq)
			j.left = total_ticks(sq, j.kind)
		j.left -= 1
		if j.left > 0:
			continue
		j.queue.pop_front()
		_sim.change_cells([c] as Array[Vector2i], Simulation.KEEP, j.kind)


## Ticks one cell of `kind` takes squad `sq` (Simulation.work_total_ticks).
static func total_ticks(sq: Squad, kind: int) -> int:
	var pace: float = sq.mods.total(UnitMods.Stat.WORKS_SPEED)
	if kind == Works.Type.TRENCH or kind == Works.Type.WIRE:
		pace += sq.mods.total(UnitMods.Stat.TRENCH_WIRE_SPEED)
	return ceili(FieldWorks.work_ticks(kind) / maxf(UnitMods.MIN_MULT, 1.0 + pace))


func hash_parts() -> Array:
	var out: Array = []
	var ids: Array = _jobs.keys()
	ids.sort()
	for id: int in ids:
		out.append([id, _jobs[id].kind, _jobs[id].queue, _jobs[id].left, _jobs[id].site, _jobs[id].bridge, _jobs[id].health])
	var waiting: Array = _planted.keys()
	waiting.sort()
	for id: int in waiting:
		out.append([id, _planted[id]])
	return out
