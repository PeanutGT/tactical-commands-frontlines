class_name AiObjects
extends RefCounted
## The field objects the AI builds and their builders (docs/core_redesign.md
## sections 7 and 8): it orders blueprints at the points it holds and its
## bridges (the supply junctions), inside its own control or spawn zone like
## any player, then keeps the infantry on the job and hands it back to its
## general once the work is done.
##
## A camp stands behind the front and a gun post of each kind at every point
## it holds; supply it can spare goes into an observation post, a signal
## station, wire and a hospital there. Nothing goes down where an enemy is
## known near or a blueprint was just lost, nor where no squad is near to
## build it; a destroyed object goes up again on its spot once that is safe.

## What it builds.
const WANTED: Array[StringName] = [&"obj_camp", &"obj_mg", &"obj_at_gun", &"obj_obs_post", &"obj_hospital", &"obj_comm", &"obj_wire"]
## Built only with this much supply in hand, so units come first.
const EXTRAS: Array[StringName] = [&"obj_obs_post", &"obj_hospital", &"obj_comm", &"obj_wire"]
const SPARE_SUPPLY: float = 8.0
## An extra this near the front point is still in use (cells); once the front
## has moved on, another goes up there.
const EXTRA_CELLS: float = 15.0
## A signal station needs this many units near it, a hospital this many hurt
## squads.
const COMM_UNITS: int = 4
const HOSPITAL_SQUADS: int = 1
## Kinds it puts at each point it holds, one within POST_CELLS of it, and how
## much less each further one of a kind is worth to it.
const AT_EACH_POINT: Array[StringName] = [&"obj_mg", &"obj_at_gun"]
const POST_CELLS: float = 10.0
const MORE_SCORE: float = 2.0
## Blueprints going up at the same time at most, one to a place.
const MAX_SITES: int = 3
## No blueprint with an enemy known this near, nor this near one that was
## shot to pieces, for this long.
const SAFE_CELLS: float = 15.0
const LOST_CELLS: float = 6.0
const LOST_SEC: float = 120.0
## The squad to build it comes from no further than this (cells).
const BUILDER_CELLS: float = 25.0
## Squads sent to each blueprint: one, for they are also its fighters.
const BUILDERS: int = 1
## How far from the anchor a blueprint may go (cells searched around it).
const SEARCH_SLOTS: int = 60
## Guns go this far ahead of the anchor, towards the enemy (cells); the camp
## this far behind it, towards home.
const GUN_AHEAD_CELLS: float = 2.0
const CAMP_BEHIND_CELLS: float = 4.0
## Wire goes further out than the guns.
const WIRE_AHEAD_CELLS: float = 5.0
## Scores against the cards in hand (a deploy order scores its unit's
## cost plus bonuses, up to about 20).
const SCORE: Dictionary[StringName, float] = {
	&"obj_camp": 9.0, &"obj_mg": 7.0, &"obj_at_gun": 6.0, &"obj_obs_post": 4.0,
	&"obj_hospital": 4.0, &"obj_wire": 3.0, &"obj_comm": 4.0,
}
## Extra for an anti-tank post when the side sees enemy armour, and for
## putting a lost object back where it stood.
const SEEN_ARMOR_SCORE: float = 6.0
const REBUILD_SCORE: float = 3.0

var ai: AiPlayer
## Builder id -> id of the blueprint it was sent to.
var builders: Dictionary[int, int] = {}
## Object id -> cell its last one went down on (for rebuilding).
var sites: Dictionary[StringName, Vector2i] = {}
## Builder id -> tick its hand-back has surely run by; left alone till then.
var _handing_back: Dictionary[int, int] = {}
## [squad, cell] of the last order to build, until its blueprint is down.
var _ordered: Array = []
## Blueprint id -> its cell, for those still going up.
var _open: Dictionary[int, Vector2i] = {}
## [cell, tick] of the blueprints lost.
var _lost: Array[Array] = []
## Tick that order has surely run by; no other is given till then.
var _order_due: int = -1


func _init(p_ai: AiPlayer) -> void:
	ai = p_ai


## [cell, score] for building object `id` now, [] when not worth it: enough
## of it standing, too many blueprints waiting, no safe free spot, or no
## infantry near to build it.
func plan(id: StringName, enemies: Array[SimUnit]) -> Array:
	var sim: Simulation = ai.sim
	if sim.tick <= _order_due or _open.size() >= MAX_SITES:
		return []
	if EXTRAS.has(id) and (sim.sides[ai.side].supply < SPARE_SUPPLY or not _extra_wanted(id)):
		return []
	var standing: int = ObjectWorks.built(sim, ai.side, id).size()
	if id == &"obj_camp" and (standing > 0 or _going_up(id)):
		return []
	var score: float = SCORE.get(id, 3.0) - (standing * MORE_SCORE if AT_EACH_POINT.has(id) else 0.0)
	if id == &"obj_at_gun":
		var seen: Array[GroupUnit] = []
		seen.append_array(enemies)
		seen.append_array(ai.seen_world_enemies())
		for e: GroupUnit in seen:
			if e.type.kind == UnitType.Kind.ARMOR:
				score += SEEN_ARMOR_SCORE
				break
	if sites.has(id) and not EXTRAS.has(id) and not _has_post(id, Vector2(sites[id])) and _good(id, sites[id]):
		return [sites[id], score + REBUILD_SCORE]
	var cell: Vector2i = spot(id)
	return [] if cell.x < 0 else [cell, score]


## Whether the front point still lacks extra `id` and has a use for it.
func _extra_wanted(id: StringName) -> bool:
	var held: Array[Vector2] = ai.held_points_by_front()
	if held.is_empty() or _going_up(id):
		return false
	var front: Vector2 = held[0]
	for u: SimUnit in ObjectWorks.built(ai.sim, ai.side, id):
		if AiPlayer.cells_of(u).distance_to(front) <= EXTRA_CELLS:
			return false
	match id:
		&"obj_wire":
			for off: Vector2i in Simulation.slot_offsets(roundi(EXTRA_CELLS * EXTRA_CELLS)):
				var c: Vector2i = Vector2i(front.floor()) + off
				if ai.sim.map.in_bounds(c) and ai.sim.map.works_at(c) == Works.Type.WIRE:
					return false
		&"obj_comm":
			var reach: float = ai.sim.map.meters_to_cells(FieldObject.COMM_RADIUS_M)
			return ai.own_units().filter(func(e: GroupUnit) -> bool: return ai.cells_any(e).distance_to(front) <= reach).size() >= COMM_UNITS
		&"obj_hospital":
			return ai.sim.soldier_world != null and ai.sim.squads_of(ai.side).filter(AiHospital.hurt).size() >= HOSPITAL_SQUADS
	return true


## Whether a blueprint of `id` is still going up.
func _going_up(id: StringName) -> bool:
	return _open.keys().any(func(b: int) -> bool: return ai.sim.unit(b) != null and ai.sim.unit(b).type.object_id == id)


## Where object `id` goes: around the anchor (the front point, a held
## bridge further forward, or home) or, for guns, the first held point
## without one: guns ahead of it, wire further ahead, the rest behind it; the
## free safe cell nearest that spot. (-1, -1) for none.
func spot(id: StringName) -> Vector2i:
	var places: Array[Vector2] = []
	if not EXTRAS.has(id):
		places.append(_anchor())
	if EXTRAS.has(id) or AT_EACH_POINT.has(id):
		places.append_array(ai.held_points_by_front())
	for p: Vector2 in places.slice(0, 1) if EXTRAS.has(id) or not AT_EACH_POINT.has(id) else places:
		if AT_EACH_POINT.has(id) and _has_post(id, p):
			continue
		var c: Vector2i = _spot_at(id, p)
		if c.x >= 0:
			return c
	return Vector2i(-1, -1)


func _spot_at(id: StringName, anchor: Vector2) -> Vector2i:
	var enemy: Vector2 = Vector2(ai.enemy_hq_cell())
	var home: Vector2 = ai.sim.home_centre(ai.side)
	var want: Vector2 = anchor
	match id:
		&"obj_camp", &"obj_hospital", &"obj_comm":
			want = anchor + (home - anchor).normalized() * minf(CAMP_BEHIND_CELLS, anchor.distance_to(home))
		&"obj_wire":
			want = anchor + (enemy - anchor).normalized() * WIRE_AHEAD_CELLS
		_:
			want = anchor + (enemy - anchor).normalized() * GUN_AHEAD_CELLS
	var c0: Vector2i = ai.clamp_cell(want)
	if not _safe(c0) or _nearest_free_builders(want, 1).is_empty():
		return Vector2i(-1, -1)
	for off: Vector2i in Simulation.slot_offsets(SEARCH_SLOTS):
		if _good(id, c0 + off):
			return c0 + off
	return Vector2i(-1, -1)


func _good(id: StringName, c: Vector2i) -> bool:
	if not ObjectWorks.can_place(ai.sim, ai.side, id, c) or not _safe(c) or _nearest_free_builders(Vector2(c), 1).is_empty():
		return false
	# Wire across a road would hold up its own men.
	return id != &"obj_wire" or not Array(Simulation.slot_offsets(9)).any(func(off: Vector2i) -> bool:
		return ai.sim.map.in_bounds(c + off) and ai.sim.map.terrain_at(c + off) == Terrain.Type.ROAD)


## No enemy known near `c`, and no blueprint lost there of late.
func _safe(c: Vector2i) -> bool:
	return ai.commander.foe_at(Vector2(c), SAFE_CELLS) <= 0.0 and not _lost.any(func(l: Array) -> bool:
		return Vector2(l[0]).distance_to(Vector2(c)) <= LOST_CELLS)


## Whether an object of `id` stands or goes up at `at`.
func _has_post(id: StringName, at: Vector2) -> bool:
	return ai.sim.units.any(func(u: SimUnit) -> bool:
		return u.side == ai.side and u.type.object_id == id and u.is_alive() and AiPlayer.cells_of(u).distance_to(at) <= POST_CELLS)


## Sends the nearest free squad to build object `id` at `cell`, and remembers
## the spot for rebuilding it there.
func build(id: StringName, cell: Vector2i) -> void:
	var crew: Array[GroupUnit] = _nearest_free_builders(Vector2(cell) + Vector2(0.5, 0.5), BUILDERS)
	if crew.is_empty():
		return
	sites[id] = cell
	_ordered = [crew[0].id, cell]
	_order_due = ai.sim.tick + AiPlayer.REACTION_TICKS[ai.difficulty] + 1
	ai.send(SimCommand.build_object(ai.side, PackedInt32Array([crew[0].id]), id, cell))


## Once a second: sends infantry to unbuilt blueprints and hands back those
## whose blueprint is done or gone. Returns the squads at work (and those
## just handed back), which the AI's other orders leave alone.
func update_builders() -> Dictionary[int, bool]:
	var sim: Simulation = ai.sim
	var a: Army = sim.armies[ai.side]
	var waiting: Array[SimUnit] = _blueprints()
	_note_lost(waiting)
	var done: PackedInt32Array = PackedInt32Array()
	for id: int in builders.keys():
		var e: GroupUnit = sim.any_unit(id)
		var b: SimUnit = sim.unit(builders[id])
		if e == null or not e.is_alive() or (e is SimUnit and ((e as SimUnit).routing or (e as SimUnit).retreating)):
			builders.erase(id)
		elif b == null or not b.is_alive() or not b.is_blueprint() or not _calm(b):
			builders.erase(id)
			done.append(id)
	if not done.is_empty() and a != null:
		ai.send(SimCommand.release(ai.side, done))
		for id: int in done:
			_handing_back[id] = sim.tick + AiPlayer.REACTION_TICKS[ai.difficulty] + 1
	var reach: float = sim.map.meters_to_cells(FieldObject.BUILD_REACH_M) * 0.75
	for b: SimUnit in waiting:
		if not _calm(b):
			continue
		var sent: int = 0
		for id: int in builders.keys():
			if builders[id] == b.id:
				sent += 1
		if sent == 0 and not _ordered.is_empty() and _ordered[1] == b.cell() and sim.any_unit(_ordered[0]) != null:
			builders[int(_ordered[0])] = b.id
			sent += 1
			_ordered = []
		for e: GroupUnit in _nearest_free_builders(AiPlayer.cells_of(b), BUILDERS - sent):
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


## Notes which blueprints were shot to pieces since the last look.
func _note_lost(waiting: Array[SimUnit]) -> void:
	var now: int = ai.sim.tick
	for id: int in _open:
		var b: SimUnit = ai.sim.unit(id)
		# Finished wire is no object any more.
		if (b == null or not b.is_alive()) and ai.sim.map.works_at(_open[id]) != Works.Type.WIRE:
			_lost.append([_open[id], now])
	while not _lost.is_empty() and now - int(_lost[0][1]) > roundi(LOST_SEC * Simulation.TICK_RATE):
		_lost.pop_front()
	_open.clear()
	for b: SimUnit in waiting:
		_open[b.id] = b.cell()


## Whether work on blueprint `b` can go on: no enemy known near it.
func _calm(b: SimUnit) -> bool:
	return ai.commander.foe_at(AiPlayer.cells_of(b), SAFE_CELLS) <= 0.0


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


func _nearest_free_builders(at: Vector2, n: int) -> Array[GroupUnit]:
	var free: Array[GroupUnit] = []
	if n <= 0:
		return free
	for e: GroupUnit in builders_on_field():
		if ai.cells_any(e).distance_to(at) > BUILDER_CELLS:
			continue
		if not builders.has(e.id) and not ai.posts.sent.has(e.id) and not ai.hospital.sent.has(e.id) and not (e is Squad and ((e as Squad).in_contact or ai.sim.world_orders.retreating(e.id))) and not (e is SimUnit and ((e as SimUnit).routing or (e as SimUnit).board_id != 0)):
			free.append(e)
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
