class_name BattleSetup
extends RefCounted
## Pre-battle deployment (布陣), in the manner of tabletop wargames: before
## the first tick each side puts units on the map for free, up to SHARE of
## the map's weight cap, anywhere inside its own supply range, under any of
## its generals (within his establishment, cap and unit limit) or in the idle
## slot. Units can be taken back while setting up. The match starts when
## the simulation takes its first step; after that nothing here applies.

enum Result { OK, STARTED, BAD_UNIT, OVER_WEIGHT, GROUP_FULL, BAD_PLACE }

## Share of the map's weight cap that may be placed before the battle.
const SHARE: float = 0.5
## The AI keeps this much of its own setup weight for engineers in the idle slot.
const AI_ENGINEERS: int = 1


## Every ground unit type that may be placed (no aircraft).
static func unit_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in UnitType.ids():
		if UnitType.of(id).kind != UnitType.Kind.AIR:
			out.append(id)
	return out


## Still setting up: the simulation has not stepped yet.
static func open(sim: Simulation) -> bool:
	return sim.tick == 0 and sim.winner == Simulation.NO_WINNER


## Weight each side may place before the battle.
static func limit(sim: Simulation) -> int:
	return floori(sim.map.config.weight_cap * SHARE)


## Whether `side` may put a `unit_type` in `group` (Army.IDLE: the idle slot)
## at `cell`.
static func check(sim: Simulation, side: int, unit_type: StringName, group: int, cell: Vector2i) -> Result:
	if not open(sim):
		return Result.STARTED
	var t: UnitType = UnitType.of(unit_type)
	if t == null or t.structure or not unit_ids().has(unit_type):
		return Result.BAD_UNIT
	var a: Army = sim.armies[side]
	var w: int = t.weight
	if a != null and group != Army.IDLE:
		if not a.valid_group(group) or not a.generals[group].units.has(unit_type):
			return Result.BAD_UNIT
		w = maxi(0, w + roundi(a.generals[group].bonus(UnitMods.Stat.WEIGHT, t)))
		if a.group_weight(group, sim.group_units()) + w > a.caps[group] or a.is_full(group, sim.group_units()):
			return Result.GROUP_FULL
	if sim.field_weight(side) + w > limit(sim):
		return Result.OVER_WEIGHT
	if not cell_ok(sim, side, cell, t.vehicle):
		return Result.BAD_PLACE
	return Result.OK


## Passable and inside the side's supply range.
static func cell_ok(sim: Simulation, side: int, cell: Vector2i, vehicle: bool) -> bool:
	if not sim.map.in_bounds(cell) or not Movement.passable(sim.map, cell, vehicle):
		return false
	sim._update_supply()
	return sim.supply.in_supply(side, cell)


## Puts the unit down; null when `check` refuses.
static func place(sim: Simulation, side: int, unit_type: StringName, group: int, cell: Vector2i) -> GroupUnit:
	if check(sim, side, unit_type, group, cell) != Result.OK:
		return null
	var u: GroupUnit = sim.field_card(unit_type, side, cell, group if sim.armies[side] != null else Army.IDLE)
	sim.stats[side].deployed += 1
	return u


## Takes back one of `side`'s units placed in setup; false after the start.
static func remove(sim: Simulation, side: int, unit_id: int) -> bool:
	if not open(sim):
		return false
	var w: GroupUnit = sim.world_unit(unit_id)
	var u: SimUnit = sim.unit(unit_id)
	var e: GroupUnit = w if w != null else u
	if e == null or e.side != side or e.type.structure:
		return false
	var gone: Array[GroupUnit] = [e]
	if e is CombatVehicle:
		gone.assign(sim.soldier_world.section((e as CombatVehicle).section))
	var a: Army = sim.armies[side]
	for g: GroupUnit in gone:
		if a != null:
			a.assign(g, Army.IDLE, sim.tick, sim.group_units())
		if g is Squad:
			sim.soldier_world.remove_squad(g as Squad)
		elif g is CombatVehicle:
			sim.soldier_world.remove_vehicle(g as CombatVehicle)
	if u != null:
		sim.units.erase(u)
		sim._by_id.erase(u.id)
	sim.stats[side].deployed -= 1
	return true


## The AI's setup: a pair of engineers kept idle, then each general's
## establishment in turn, cheapest types first, until the weight runs out.
## Placed around the side's own held point nearest the enemy (its HQ when
## it holds none), spread over the cells in supply.
static func auto(sim: Simulation, side: int, seed_value: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var cells: Array[Vector2i] = _ai_cells(sim, side)
	if cells.is_empty():
		return
	var a: Army = sim.armies[side]
	var k: int = 0
	if a != null:
		for i: int in AI_ENGINEERS:
			for c: int in cells.size():
				if place(sim, side, &"engineer", Army.IDLE, cells[(k + c) % cells.size()]) != null:
					k += c + 1
					break
	var groups: Array = range(a.group_count()) if a != null else [Army.IDLE]
	var progress: bool = true
	while progress:
		progress = false
		for g: int in groups:
			var options: Array[StringName] = a.generals[g].units.duplicate() if a != null else unit_ids()
			options.erase(&"engineer")
			if options.is_empty():
				continue
			var id: StringName = options[rng.randi_range(0, options.size() - 1)]
			for c: int in mini(cells.size(), 40):
				if place(sim, side, id, g, cells[(k + c) % cells.size()]) != null:
					k += c + 1
					progress = true
					break


## Cells in supply around the side's most forward held point (or its HQ),
## nearest first, every other cell so units do not stack.
static func _ai_cells(sim: Simulation, side: int) -> Array[Vector2i]:
	var hq: SimUnit = sim.hq[side]
	var enemy: SimUnit = sim.hq[1 - side]
	if hq == null:
		return []
	var centre: Vector2 = Vector2(hq.cell())
	var best: float = INF
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] != side:
			continue
		var d: float = sim.map.pois[i].center.distance_to(Vector2(enemy.cell())) if enemy != null else 0.0
		if d < best:
			best = d
			centre = sim.map.pois[i].center
	sim._update_supply()
	var out: Array[Vector2i] = []
	var r: int = 14
	for y: int in range(int(centre.y) - r, int(centre.y) + r + 1, 2):
		for x: int in range(int(centre.x) - r, int(centre.x) + r + 1, 2):
			var c: Vector2i = Vector2i(x, y)
			if sim.map.in_bounds(c) and sim.supply.in_supply(side, c) and Movement.passable(sim.map, c, true):
				out.append(c)
	out.sort_custom(func(p: Vector2i, q: Vector2i) -> bool:
		return Vector2(p).distance_squared_to(centre) < Vector2(q).distance_squared_to(centre))
	return out
