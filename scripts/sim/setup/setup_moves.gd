class_name SetupMoves
extends RefCounted
## Rearranging what a side has put down before the battle (BattleSetup has
## the rules for putting it down): moving and turning cards, finding each a
## place of its own near where it was dropped, and remembering a layout so it
## can be restored. A card is one squad, one section of vehicles or one card
## unit; it is named by the id of any of its members.

const NONE: Vector2i = Vector2i(-1, -1)
## How far (cells) from where it was dropped a card may end up to stand clear.
const SNAP_CELLS: int = 3
## Room between the vehicles or squad centres of two cards, metres.
const ROOM_M: float = 32.0


## Where a card goes: `unit_type` standing on `cell` (NONE: nowhere to stand
## near there), looking along `facing`. `id` is 0 for a card not placed yet.
class Spot extends RefCounted:
	var id: int = 0
	var unit_type: StringName = &""
	var group: int = Army.IDLE
	var cell: Vector2i = NONE
	var facing: Vector2 = Vector2.RIGHT


## Everyone on the same card as unit `id`; empty when it is gone.
static func members(sim: Simulation, id: int) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	var e: GroupUnit = sim.any_unit(id)
	if e is CombatVehicle:
		out.assign(sim.soldier_world.section((e as CombatVehicle).section))
	elif e != null:
		out.append(e)
	return out


## The cards of `ids`, each once, by its first member's id; buildings and the
## other side's units left out.
static func cards(sim: Simulation, side: int, ids: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for id: int in ids:
		var all: Array[GroupUnit] = members(sim, id)
		if not all.is_empty() and all[0].side == side and not all[0].type.structure and not out.has(all[0].id):
			out.append(all[0].id)
	return out


## Every card `side` has on the map.
static func all_cards(sim: Simulation, side: int) -> PackedInt32Array:
	var ids: PackedInt32Array = PackedInt32Array()
	for u: GroupUnit in sim.group_units():
		ids.append(u.id)
	return cards(sim, side, ids)


## How card `id` stands now.
static func spot_of(sim: Simulation, id: int) -> Spot:
	var all: Array[GroupUnit] = members(sim, id)
	var s: Spot = Spot.new()
	s.id = id
	s.unit_type = all[0].type.id
	var a: Army = sim.armies[all[0].side]
	s.group = a.group(all[0].id) if a != null else Army.IDLE
	var mid: Vector2 = Vector2.ZERO
	for m: GroupUnit in all:
		mid += _pos_m(sim, m)
	s.cell = sim.map.cell_of_m(mid / all.size())
	if all[0] is Squad:
		s.facing = (all[0] as Squad).facing
	elif all[0] is CombatVehicle:
		s.facing = (all[0] as CombatVehicle).facing
	return s


## From `side`'s HQ towards the enemy's (unit vector).
static func front(sim: Simulation, side: int) -> Vector2:
	if sim.hq[side] == null or sim.hq[1 - side] == null:
		return Vector2.RIGHT if side == GameMap.Side.PLAYER else Vector2.LEFT
	return Vector2(sim.hq[1 - side].pos - sim.hq[side].pos).normalized()


## Where the vehicles (or the one squad) of a card stand with its middle on
## `cell`, metres.
static func footprint(sim: Simulation, unit_type: StringName, cell: Vector2i, facing: Vector2) -> PackedVector2Array:
	var at: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * sim.map.config.meters_per_cell
	var out: PackedVector2Array = PackedVector2Array()
	if not Simulation.is_section_card(unit_type):
		out.append(at)
		return out
	var n: int = maxi(1, UnitType.of(unit_type).figures)
	for i: int in n:
		out.append(at + facing.orthogonal() * -SoldierRules.SECTION_SPACING_M * (i - (n - 1) * 0.5))
	return out


## `cards` moved together by `by` cells and turned: to `way`, or when that is
## zero each by `turn` radians. Each gets a place clear of everyone who stays
## and of those before it.
static func plan(sim: Simulation, side: int, moved: PackedInt32Array, by: Vector2i, turn: float = 0.0, way: Vector2 = Vector2.ZERO) -> Array[Spot]:
	sim._update_supply()
	var out: Array[Spot] = []
	var taken: PackedVector2Array = _standing(sim, side, moved)
	for id: int in moved:
		var s: Spot = spot_of(sim, id)
		s.facing = way if way != Vector2.ZERO else s.facing.rotated(turn)
		s.cell = _clear_cell(sim, side, s.unit_type, s.cell + by, s.facing, taken)
		if s.cell != NONE:
			taken.append_array(footprint(sim, s.unit_type, s.cell, s.facing))
		out.append(s)
	return out


## Where a new `unit_type` for `group` dropped on `cell` would stand.
static func plan_new(sim: Simulation, side: int, unit_type: StringName, group: int, cell: Vector2i, facing: Vector2) -> Spot:
	sim._update_supply()
	var s: Spot = Spot.new()
	s.unit_type = unit_type
	s.group = group
	s.facing = facing
	s.cell = _clear_cell(sim, side, unit_type, cell, facing, _standing(sim, side, PackedInt32Array()))
	return s


## Puts every card of `spots` where it says, all or none; false when one has
## no place or the battle has begun.
static func apply(sim: Simulation, side: int, spots: Array[Spot]) -> bool:
	if not BattleSetup.open(sim):
		return false
	for s: Spot in spots:
		var all: Array[GroupUnit] = members(sim, s.id)
		if all.is_empty() or all[0].side != side or all[0].type.structure \
				or not BattleSetup.cell_ok(sim, side, s.cell, all[0].type.vehicle):
			return false
	for s: Spot in spots:
		_stand(sim, s)
	sim.mark_vision_dirty()
	return true


## Puts a new card down as BattleSetup.place does, looking along its facing;
## null when refused.
static func place(sim: Simulation, side: int, s: Spot) -> GroupUnit:
	var e: GroupUnit = BattleSetup.place(sim, side, s.unit_type, s.group, s.cell)
	if e != null:
		s.id = e.id
		_stand(sim, s)
	return e


static func layout(sim: Simulation, side: int) -> Array[Spot]:
	var out: Array[Spot] = []
	for id: int in all_cards(sim, side):
		out.append(spot_of(sim, id))
	return out


## Goes back to `spots` (from layout): cards still there move back and keep
## their ids, new ones go, those taken back come in again.
static func restore(sim: Simulation, side: int, spots: Array[Spot]) -> void:
	if not BattleSetup.open(sim):
		return
	var keep: Dictionary[int, bool] = {}
	for s: Spot in spots:
		keep[s.id] = true
	var here: PackedInt32Array = all_cards(sim, side)
	for id: int in here:
		if not keep.has(id):
			BattleSetup.remove(sim, side, id)
	for s: Spot in spots:
		if here.has(s.id):
			_stand(sim, s)
		else:
			place(sim, side, s)
	sim.mark_vision_dirty()


## The nearest cell to `want` where the whole card stands on open ground in
## supply with room around it; else `want` itself if the rules allow it.
static func _clear_cell(sim: Simulation, side: int, unit_type: StringName, want: Vector2i, facing: Vector2, taken: PackedVector2Array) -> Vector2i:
	var vehicle: bool = UnitType.of(unit_type).vehicle
	var best: Vector2i = NONE
	var best_d: int = SNAP_CELLS * SNAP_CELLS + 1
	for y: int in range(-SNAP_CELLS, SNAP_CELLS + 1):
		for x: int in range(-SNAP_CELLS, SNAP_CELLS + 1):
			var d: int = x * x + y * y
			var c: Vector2i = want + Vector2i(x, y)
			if d < best_d and _open(sim, side, c, vehicle) and _fits(sim, footprint(sim, unit_type, c, facing), vehicle, taken):
				best = c
				best_d = d
	if best == NONE and _open(sim, side, want, vehicle):
		return want
	return best


static func _open(sim: Simulation, side: int, c: Vector2i, vehicle: bool) -> bool:
	return sim.map.in_bounds(c) and sim.supply.in_supply(side, c) and Movement.passable(sim.map, c, vehicle)


static func _fits(sim: Simulation, feet: PackedVector2Array, vehicle: bool, taken: PackedVector2Array) -> bool:
	for p: Vector2 in feet:
		var c: Vector2i = sim.map.cell_of_m(p)
		if not sim.map.in_bounds(c) or not Movement.passable(sim.map, c, vehicle):
			return false
		for q: Vector2 in taken:
			if p.distance_squared_to(q) < ROOM_M * ROOM_M:
				return false
	return true


## Where `side`'s squads and vehicles stand, but for the cards in `without`.
static func _standing(sim: Simulation, side: int, without: PackedInt32Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for id: int in all_cards(sim, side):
		if not without.has(id):
			for m: GroupUnit in members(sim, id):
				out.append(_pos_m(sim, m))
	return out


static func _pos_m(sim: Simulation, e: GroupUnit) -> Vector2:
	if e is SimUnit:
		return Vector2((e as SimUnit).pos) / float(Simulation.SUBCELL) * sim.map.config.meters_per_cell
	return (e as Squad).anchor if e is Squad else (e as CombatVehicle).ground_pos()


## Stands card `s.id` on its cell, as if it had come in there.
static func _stand(sim: Simulation, s: Spot) -> void:
	var at: Vector2 = (Vector2(s.cell) + Vector2(0.5, 0.5)) * sim.map.config.meters_per_cell
	var feet: PackedVector2Array = footprint(sim, s.unit_type, s.cell, s.facing)
	var all: Array[GroupUnit] = members(sim, s.id)
	for i: int in all.size():
		if all[i] is Squad:
			var sq: Squad = all[i]
			sq.anchor = at
			sq.target = at
			sq.center = at
			sq.facing = s.facing
			for man: Soldier in sq.soldiers:
				man.facing = s.facing
				var p: Vector2 = sq.slot_world(man.slot)
				sim.soldier_world._place(man, p if Movement.passable(sim.map, sim.map.cell_of_m(p), false) else at)
		elif all[i] is CombatVehicle:
			var v: CombatVehicle = all[i]
			if v.dead:
				continue
			var p: Vector2 = feet[i] if Movement.passable(sim.map, sim.map.cell_of_m(feet[i]), true) else at
			v.pos = Vector3(p.x, p.y, sim.soldier_world.ground_height(sim.map.cell_of_m(p)))
			v.target = p
			v.facing = s.facing
			v.turret = s.facing
			v.mg_way = s.facing
		else:
			var u: SimUnit = all[i]
			u.pos = Simulation.cell_center(s.cell)
			u.prev_pos = u.pos
