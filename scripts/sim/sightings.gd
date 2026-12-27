class_name Sightings
extends RefCounted
## 最後目擊標記 (Peanut, 2026-12-27): where each side last saw an enemy squad
## or vehicle section that it has lost sight of, for KEEP_SEC. Only for the
## player to look at: no rule and no AI uses it, and it tells nothing the side
## did not see for itself.

const KEEP_SEC: float = 45.0


class Mark:
	## Squad or section (GroupUnit.section_key), its card and side.
	var key: int
	var type: UnitType
	var side: int
	## Cells.
	var at: Vector2
	## When it was last seen, and whether it is out of sight since.
	var tick: int
	var lost: bool = false


## Side -> section_key -> Mark of everyone it sees now or lost lately.
var _marks: Array[Dictionary] = [{}, {}]


## Right after each Vision.update, with the same `eyes`.
func update(sim: Simulation, eyes: Array[Vision.Eye]) -> void:
	var here: Dictionary[int, bool] = {}
	var fresh: Array[Dictionary] = [{}, {}]
	for e: Vision.Eye in eyes:
		var u: GroupUnit = sim.world_unit(e.id)
		var key: int = u.section_key()
		here[key] = true
		var by: int = 1 - e.side
		if fresh[by].has(key) or not sim.vision.seen[by].has(e.id):
			continue
		var m: Mark = Mark.new()
		m.key = key
		m.type = u.type
		m.side = e.side
		m.at = e.pos
		m.tick = sim.tick
		fresh[by][key] = m
	for by: int in 2:
		var old: Dictionary = _marks[by]
		_marks[by] = fresh[by]
		for key: int in old:
			var m: Mark = old[key]
			if fresh[by].has(key) or sim.tick - m.tick > KEEP_SEC * Simulation.TICK_RATE:
				continue
			# Killed or gone aboard a carrier before its eyes: nothing to look for.
			if not here.has(key) and not m.lost:
				continue
			m.lost = true
			# Somebody looks at the spot and there is nobody: it has moved on.
			var c: Vector2i = Vector2i(m.at.floor())
			if sim.vision.cell_visible(by, c) and not hides(sim, c):
				continue
			_marks[by][key] = m


## Ground somebody may still be on without being seen.
static func hides(sim: Simulation, c: Vector2i) -> bool:
	var t: int = sim.map.terrain_at(c)
	return t == Terrain.Type.FOREST or t == Terrain.Type.CROPS or t == Terrain.Type.BUILDING \
		or sim.map.works_at(c) != Works.Type.NONE or sim.vision.smoke[sim.map.index_of(c)] > 0


## What `side` has lost sight of.
func lost(side: int) -> Array[Mark]:
	var out: Array[Mark] = []
	for m: Mark in _marks[side].values():
		if m.lost:
			out.append(m)
	return out
