class_name AiObjects
extends RefCounted
## The AI's object cards and their builders (docs/core_redesign.md sections 7
## and 8): it puts blueprints down at its front point and its bridges (the
## supply junctions), inside its own control or spawn zone like any player,
## then walks infantry over to build them (it never goes on its own)
## and hands it back to its general once the work is done. When an
## object is destroyed its card comes back round; the AI then puts it down
## at the same spot again first, so the infantry rebuilds it.

## Squads sent to each blueprint: one, for they are also its fighters.
const BUILDERS: int = 1
## How far from the anchor a blueprint may go (cells searched around it).
const SEARCH_SLOTS: int = 60
## Guns go this far ahead of the anchor, towards the enemy (cells); the camp
## this far behind it, towards home.
const GUN_AHEAD_CELLS: float = 2.0
const CAMP_BEHIND_CELLS: float = 4.0
## Scores against the hand's other cards (a deploy order scores its unit's
## cost plus bonuses, up to about 20).
const SCORE: Dictionary[StringName, float] = {
	&"obj_camp": 9.0, &"obj_mg": 7.0, &"obj_at_gun": 6.0, &"obj_obs_post": 4.0,
	&"obj_hospital": 4.0, &"obj_wire": 3.0, &"obj_comm": 4.0,
}
## Extra for an anti-tank post when the side sees enemy armour, and for
## putting a lost object back where it stood.
const SEEN_ARMOR_SCORE: float = 6.0
const REBUILD_SCORE: float = 3.0
## With no infantry on the field for this long (seconds), an object card goes
## down anyway as a blueprint for infantry still to come, so it does not
## hold a hand slot all match.
const STUCK_SEC: float = 60.0

var ai: AiPlayer
## Builder id -> id of the blueprint it was sent to.
var builders: Dictionary[int, int] = {}
## Object card -> cell its last object went down on (for rebuilding).
var sites: Dictionary[StringName, Vector2i] = {}
## Builder id -> tick its hand-back has surely run by; left alone till then.
var _handing_back: Dictionary[int, int] = {}
## Tick since which the side has had no infantry on the field (-1: it has some).
var _no_builder_since: int = -1


func _init(p_ai: AiPlayer) -> void:
	ai = p_ai


## [cell, score] for putting object card `card` down now, [] when not worth
## it: a blueprint still waiting, no free spot, or no infantry to build it
## (until STUCK_SEC without one).
func plan(card: StringName, enemies: Array[SimUnit]) -> Array:
	var sim: Simulation = ai.sim
	if not _blueprints().is_empty():
		return []
	if builders_on_field().is_empty():
		if _no_builder_since < 0:
			_no_builder_since = sim.tick
		if sim.tick - _no_builder_since < roundi(STUCK_SEC * Simulation.TICK_RATE):
			return []
	else:
		_no_builder_since = -1
	var score: float = SCORE.get(card, 3.0)
	if card == &"obj_at_gun":
		var seen: Array[GroupUnit] = []
		seen.append_array(enemies)
		seen.append_array(ai.seen_world_enemies())
		for e: GroupUnit in seen:
			if e.type.kind == UnitType.Kind.ARMOR:
				score += SEEN_ARMOR_SCORE
				break
	if sites.has(card) and ObjectWorks.can_place(sim, ai.side, card, sites[card]):
		return [sites[card], score + REBUILD_SCORE]
	var cell: Vector2i = spot(card)
	return [] if cell.x < 0 else [cell, score]


## Where object card `card` goes: around the anchor (the front point, a held
## bridge further forward, or home), guns ahead of it and the camp behind
## it; the free cell nearest that spot. (-1, -1) for none.
func spot(card: StringName) -> Vector2i:
	var sim: Simulation = ai.sim
	var anchor: Vector2 = _anchor()
	var enemy: Vector2 = Vector2(ai.enemy_hq_cell())
	var home: Vector2 = sim.home_centre(ai.side)
	var want: Vector2 = anchor
	if card == &"obj_camp":
		want = anchor + (home - anchor).normalized() * minf(CAMP_BEHIND_CELLS, anchor.distance_to(home))
	elif card == &"obj_mg" or card == &"obj_at_gun" or card == &"obj_obs_post" or card == &"obj_wire":
		want = anchor + (enemy - anchor).normalized() * GUN_AHEAD_CELLS
	var c0: Vector2i = ai.clamp_cell(want)
	for off: Vector2i in Simulation.slot_offsets(SEARCH_SLOTS):
		var c: Vector2i = c0 + off
		if ObjectWorks.can_place(sim, ai.side, card, c):
			return c
	return Vector2i(-1, -1)


## Remembers where `card` went down, for rebuilding it there.
func placed(card: StringName, cell: Vector2i) -> void:
	sites[card] = cell


## Once a second: sends infantry to unbuilt blueprints and hands back those
## whose blueprint is done or gone. Returns the squads at work (and those
## just handed back), which the AI's other orders leave alone.
func update_builders() -> Dictionary[int, bool]:
	var sim: Simulation = ai.sim
	var a: Army = sim.armies[ai.side]
	var done: PackedInt32Array = PackedInt32Array()
	for id: int in builders.keys():
		var e: GroupUnit = sim.any_unit(id)
		var b: SimUnit = sim.unit(builders[id])
		if e == null or not e.is_alive() or (e is SimUnit and ((e as SimUnit).routing or (e as SimUnit).retreating)):
			builders.erase(id)
		elif b == null or not b.is_alive() or not b.is_blueprint():
			builders.erase(id)
			done.append(id)
	if not done.is_empty() and a != null:
		ai.send(SimCommand.release(ai.side, done))
		for id: int in done:
			_handing_back[id] = sim.tick + AiPlayer.REACTION_TICKS[ai.difficulty] + 1
	var reach: float = sim.map.meters_to_cells(FieldObject.BUILD_REACH_M) * 0.75
	for b: SimUnit in _blueprints():
		var sent: int = 0
		for id: int in builders.keys():
			if builders[id] == b.id:
				sent += 1
		for e: GroupUnit in _nearest_free_builders(b, BUILDERS - sent):
			builders[e.id] = b.id
		for id: int in builders.keys():
			var e: GroupUnit = sim.any_unit(id)
			# order_move skips one already on its way there; anything else
			# (idle, or walked off by its general) is sent (again).
			if builders[id] == b.id and ai.cells_any(e).distance_to(AiPlayer.cells_of(b)) > reach:
				ai.order_move_any(e, _beside(b, e.type.vehicle))
	var out: Dictionary[int, bool] = {}
	for id: int in builders.keys():
		out[id] = true
	# Just handed back: until the release has run, no other order may take
	# them over again.
	for id: int in _handing_back.keys():
		if _handing_back[id] < sim.tick:
			_handing_back.erase(id)
		else:
			out[id] = true
	return out


## The side's infantry on the map that can build.
func builders_on_field() -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	for u: SimUnit in ai.sim.units:
		if u.side == ai.side and u.type.can_dig() and u.on_map() and u.is_alive() and not u.retreating:
			out.append(u)
	if ai.sim.soldier_world != null:
		for sq: Squad in ai.sim.squads_of(ai.side):
			if sq.type.can_dig() and sq.riding == null:
				out.append(sq)
	return out


func _blueprints() -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in ai.sim.units:
		if u.side == ai.side and u.type.is_object() and u.is_alive() and u.is_blueprint():
			out.append(u)
	return out


func _nearest_free_builders(b: SimUnit, n: int) -> Array[GroupUnit]:
	var free: Array[GroupUnit] = []
	if n <= 0:
		return free
	for e: GroupUnit in builders_on_field():
		if not builders.has(e.id) and not ai.posts.sent.has(e.id) and not (e is Squad and ((e as Squad).in_contact or ai.sim.world_orders.retreating(e.id))) and not (e is SimUnit and ((e as SimUnit).routing or (e as SimUnit).board_id != 0)):
			free.append(e)
	var at: Vector2 = AiPlayer.cells_of(b)
	free.sort_custom(func(x: GroupUnit, y: GroupUnit) -> bool:
		var dx: float = ai.cells_any(x).distance_squared_to(at)
		var dy: float = ai.cells_any(y).distance_squared_to(at)
		return dx < dy or (dx == dy and x.id < y.id))
	return free.slice(0, n)


## A cell next to blueprint `b` the squad can stand on (the blueprint's
## own when nothing else is free).
func _beside(b: SimUnit, vehicle: bool) -> Vector2i:
	for off: Vector2i in Simulation.slot_offsets(9):
		var c: Vector2i = b.cell() + off
		if off != Vector2i.ZERO and ai.sim.map.in_bounds(c) and Movement.passable(ai.sim.map, c, vehicle):
			return c
	return b.cell()


## The front point, or the held bridge furthest forward when that is nearer
## the enemy, or home when the side holds nothing.
func _anchor() -> Vector2:
	var sim: Simulation = ai.sim
	var held: Array[Vector2] = ai.held_points_by_front()
	var enemy: Vector2 = Vector2(ai.enemy_hq_cell())
	var best: Vector2 = held[0] if not held.is_empty() else sim.home_centre(ai.side)
	for k: int in sim.battle.sites.size():
		var s: Battle.KeySite = sim.battle.sites[k]
		if s.kind == Battle.SiteKind.BRIDGE and sim.battle.site_holder[k] == ai.side \
				and s.center.distance_squared_to(enemy) < best.distance_squared_to(enemy):
			best = s.center
	return best
