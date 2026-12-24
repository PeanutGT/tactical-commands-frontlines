class_name SquadWorks
extends RefCounted
## Field works dug by engineer squads in a match (the squads' side of
## Simulation's engineer works): a BUILD order gives each engineer squad a
## share of the line's cells; the squad walks next to the first cell still
## to do, works it for FieldWorks.work_ticks (quicker with its group's works
## bonuses) and moves on. Coming under fire, or any other order, calls the
## job off. An ENGINEER order (bridge job) sets a squad on or right by a
## bridge to blow it, one beside a broken bridge to rebuild it for supply, and any
## other to cut the wire around it; only losses call a bridge job off, being
## in sight of the enemy does not. State lives here, keyed by squad id, so the soldier world stays
## unaware of field works.

## How near the cell (cells, from the squad's centre) the squad must stand.
const REACH_CELLS: float = 1.2

## What an ENGINEER order would do where the squad stands.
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


func _init(sim: Simulation) -> void:
	_sim = sim


func busy(id: int) -> bool:
	return _jobs.has(id)


## Ticks left on the cell being worked, 0 while walking or idle.
func left(id: int) -> int:
	return _jobs[id].left if _jobs.has(id) else 0


## Calls the job off; an unfinished repair gives its supply back.
func cancel(id: int) -> void:
	if _jobs.has(id) and _jobs[id].site == Site.REPAIR:
		_sim.sides[_jobs[id].side].gain(Bridges.REPAIR_COST, _sim.map.config.supply_cap)
	_jobs.erase(id)


## What `sq` could do with an ENGINEER order right now.
func site_of(sq: Squad) -> Site:
	if sq.type.id != &"engineer" or sq.riding != null:
		return Site.NONE
	var c: Vector2i = _sim.map.cell_of_m(sq.anchor)
	if _standing_near(c) >= 0:
		return Site.DEMOLISH
	if _sim.bridges.broken_near(c) >= 0:
		return Site.REPAIR
	return Site.NONE if _wire_near(c).is_empty() else Site.WIRE


## The standing bridge under or right next to `c`, or -1. A squad may plant
## from the bridge's end: the fuse is too short to walk off from the middle.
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


## ENGINEER order for `sq`; false when there is nothing to do there, or not
## the supply for a repair. A bridge job under way just goes on.
func start(sq: Squad) -> bool:
	if _jobs.has(sq.id) and _jobs[sq.id].site != Site.NONE:
		return true
	var site: Site = site_of(sq)
	if site == Site.NONE or (site == Site.REPAIR and _sim.sides[sq.side].supply < Bridges.REPAIR_COST):
		return false
	var c: Vector2i = _sim.map.cell_of_m(sq.anchor)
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
	if site == Site.DEMOLISH:
		j.bridge = _standing_near(c)
	else:
		j.bridge = _sim.bridges.broken_near(c)
		_sim.sides[sq.side].supply -= Bridges.REPAIR_COST
	j.left = bridge_ticks(sq, site)
	_jobs[sq.id] = j
	return true


static func bridge_ticks(sq: Squad, site: Site) -> int:
	return Bridges.PLANT_TICKS if site == Site.DEMOLISH else ceili(Bridges.REPAIR_TICKS / sq.mods.mult(UnitMods.Stat.REPAIR_SPEED))


## How far the bridge job of `sq` is, 0..1; -1 without one.
func bridge_done(sq: Squad) -> float:
	if not _jobs.has(sq.id) or _jobs[sq.id].site == Site.NONE:
		return -1.0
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
	j.left -= 1
	if j.left > 0:
		return
	_jobs.erase(sq.id)
	if j.site == Site.DEMOLISH:
		_sim.bridges.fuses.append([j.bridge, Bridges.FUSE_TICKS])
	else:
		_sim.bridges.rebuild(j.bridge)
		_sim._cells_changed(_sim.map.bridges[j.bridge].cells)


## Splits `cells` among the engineer squads in `squads`, round robin.
func order(squads: Array[Squad], kind: int, cells: Array[Vector2i]) -> void:
	var diggers: Array[Squad] = []
	for sq: Squad in squads:
		if sq.type.id == &"engineer" and sq.riding == null:
			diggers.append(sq)
	for k: int in diggers.size():
		var j: Job = Job.new()
		j.kind = kind
		for i: int in cells.size():
			if i % diggers.size() == k:
				j.queue.append(cells[i])
		cancel(diggers[k].id)
		_jobs[diggers[k].id] = j


func update() -> void:
	var w: SoldierWorld = _sim.soldier_world
	if w == null or _jobs.is_empty():
		return
	var mpc: float = _sim.map.config.meters_per_cell
	for id: int in _jobs.keys():
		var sq: Squad = _sim.squad(id)
		var j: Job = _jobs[id]
		if sq == null or sq.is_wiped_out() or sq.riding != null:
			cancel(id)
			continue
		if j.site != Site.NONE:
			_update_bridge(sq, j)
			continue
		if j.left > 0 and sq.in_contact:
			_jobs.erase(id)
			continue
		while not j.queue.is_empty() and not FieldWorks.needs_work(_sim.map, j.queue[0], j.kind):
			j.queue.pop_front()
			j.left = 0
		if j.queue.is_empty():
			_jobs.erase(id)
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
	return out
