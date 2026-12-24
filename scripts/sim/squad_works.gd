class_name SquadWorks
extends RefCounted
## Field works dug by engineer squads in a match (the squads' side of
## Simulation's engineer works): a BUILD order gives each engineer squad a
## share of the line's cells; the squad walks next to the first cell still
## to do, works it for FieldWorks.work_ticks (quicker with its group's works
## bonuses) and moves on. Coming under fire, or any other order, calls the
## job off. State lives here, keyed by squad id, so the soldier world stays
## unaware of field works.

## How near the cell (cells, from the squad's centre) the squad must stand.
const REACH_CELLS: float = 1.2

class Job:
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


func cancel(id: int) -> void:
	_jobs.erase(id)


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
			_jobs.erase(id)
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
		out.append([id, _jobs[id].kind, _jobs[id].queue, _jobs[id].left])
	return out
