class_name AiPosts
extends RefCounted
## The AI's infantry on the points it defends: up to half the squads of a
## group holding a point go into houses that cover it, and where none stands
## near enough they dig a trench across the way the enemy comes. Its generals
## only man houses right at their place in the line (Garrison.POST_M), and
## most points have none that near. Through commands only, as a player would;
## a squad goes back to its general once its group is sent elsewhere or its
## trench is dug.

const EVERY_TICKS: int = 5 * Simulation.TICK_RATE
## A house this near the point covers it (rifles reach 300 m).
const HOUSE_REACH_M: float = 200.0
## Squads this near the point have arrived (cells).
const THERE_CELLS: float = 12.0
## Share of a group's squads that may be away in houses or digging.
const SHARE: float = 0.5
## The order counts as defending a point with its target this near it.
const ON_POINT_CELLS: float = 3.0
## Houses towards the enemy are taken first: metres this counts for.
const AHEAD_PULL: float = 0.5
## Trench length each side of its middle, how far ahead of the point it runs,
## and how many dug cells near the point are enough (cells).
const TRENCH_HALF: int = 3
const TRENCH_AHEAD: float = 3.0
const DUG_IN_CELLS: int = 6

var ai: AiPlayer
## Squad id -> [group, target of the order it is here for, tick sent].
var sent: Dictionary[int, Array] = {}


func _init(p_ai: AiPlayer) -> void:
	ai = p_ai


## Once a second. Adds the squads at their posts to `reserved`, which the
## AI's other orders leave alone, and takes nobody already in it.
func update(reserved: Dictionary[int, bool]) -> void:
	var a: Army = ai.sim.armies[ai.side]
	if a == null or ai.sim.soldier_world == null:
		return
	_release(a)
	if ai.sim.tick % EVERY_TICKS == 0:
		for g: int in a.group_count():
			_man(a, g, reserved)
	for id: int in sent:
		reserved[id] = true


## Hands back whoever is no longer needed at his post, or has none.
func _release(a: Army) -> void:
	var done: PackedInt32Array = PackedInt32Array()
	for id: int in sent.keys():
		var sq: Squad = ai.sim.any_unit(id) as Squad
		if sq == null or sq.is_wiped_out():
			sent.erase(id)
			continue
		var o: GroupOrder = a.orders[sent[id][0]]
		var idle: bool = sq.housed == null and sq.house_target == null and not ai.sim.squad_works.busy(id) \
			and ai.sim.tick - int(sent[id][2]) > EVERY_TICKS
		if o.kind != GroupOrder.Kind.DEFEND or o.target != sent[id][1] or idle:
			sent.erase(id)
			done.append(id)
	if not done.is_empty():
		ai.send(SimCommand.release(ai.side, done))


## Sends the next squad of group `g` to a post at the point it defends.
func _man(a: Army, g: int, reserved: Dictionary[int, bool]) -> void:
	var o: GroupOrder = a.orders[g]
	if o.kind != GroupOrder.Kind.DEFEND or not _holds(o.target):
		return
	var all: int = 0
	var away: int = 0
	var best: Squad = null
	for e: GroupUnit in ai.sim.world_members(ai.side, g):
		var sq: Squad = e as Squad
		if sq == null or sq.is_wiped_out():
			continue
		all += 1
		if sent.has(sq.id) or sq.housed != null:
			away += 1
		elif sq.type.can_dig() and sq.riding == null and not sq.in_contact and a.under_general(sq.id) and not reserved.has(sq.id) \
				and _far(sq, o) <= THERE_CELLS and (best == null or _far(sq, o) < _far(best, o)):
			best = sq
	if best == null or away + 1 > ceili(all * SHARE):
		return
	var b: Scenery.Building = house_for(best, o.target)
	var ids: PackedInt32Array = PackedInt32Array([best.id])
	if b != null:
		ai.send(SimCommand.garrison(ai.side, ids, b.rect.position))
	elif _dug(o.target) < DUG_IN_CELLS and sent.values().all(func(s: Array) -> bool: return s[1] != o.target):
		var ahead: Vector2 = (Vector2(ai.enemy_hq_cell()) - Vector2(o.target)).normalized()
		var mid: Vector2 = Vector2(o.target) + ahead * TRENCH_AHEAD
		var across: Vector2 = ahead.orthogonal() * TRENCH_HALF
		ai.send(SimCommand.build(ai.side, ids, ai.clamp_cell(mid - across), ai.clamp_cell(mid + across), Works.Type.TRENCH))
	else:
		return
	sent[best.id] = [g, o.target, ai.sim.tick]


## The house open to `sq` that covers the point at `target` best: near it,
## rather ahead of it than behind; null for none within HOUSE_REACH_M.
func house_for(sq: Squad, target: Vector2i) -> Scenery.Building:
	var w: SoldierWorld = ai.sim.soldier_world
	if w.scenery == null:
		return null
	var mpc: float = ai.sim.map.config.meters_per_cell
	var at: Vector2 = (Vector2(target) + Vector2(0.5, 0.5)) * mpc
	var ahead: Vector2 = (Vector2(ai.enemy_hq_cell()) - Vector2(target)).normalized()
	var best: Scenery.Building = null
	var best_d: float = INF
	for b: Scenery.Building in w.scenery.buildings:
		var off: Vector2 = Garrison.middle(w, b) - at
		var d: float = off.length() - off.dot(ahead) * AHEAD_PULL
		if off.length() <= HOUSE_REACH_M and d < best_d and Garrison.open_to(w, sq, b):
			best = b
			best_d = d
	return best


func _holds(target: Vector2i) -> bool:
	for i: int in ai.sim.map.pois.size():
		if ai.sim.poi_owner[i] == ai.side and ai.sim.map.pois[i].center.distance_to(Vector2(target)) <= ON_POINT_CELLS:
			return true
	return false


func _far(sq: Squad, o: GroupOrder) -> float:
	return ai.sim.world_cells(sq).distance_to(Vector2(o.target))


## Cells of field works around `target`.
func _dug(target: Vector2i) -> int:
	var n: int = 0
	for off: Vector2i in Simulation.slot_offsets(80):
		if ai.sim.map.in_bounds(target + off) and ai.sim.map.works_at(target + off) != Works.Type.NONE:
			n += 1
	return n
