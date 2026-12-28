class_name BattleSetup
extends RefCounted
## Pre-battle deployment (布陣), in the manner of tabletop wargames: before
## the first tick each side puts units on the map for free, up to `limit`
## of weight, anywhere inside its own supply range, in any of its
## groups or in none, and only unit types the side brought.
## Units can be taken back while setting up. The match starts when
## the simulation takes its first step; after that nothing here applies.

## What each of the groups set up here is for (the AI's groups keep to it):
## armour assaults, guerrillas hold, recon screens ahead with the guns, then
## another assault and a rear guard, and round again.
const GROUP_JOBS: Array[General.Specialty] = [
	General.Specialty.ARMOR, General.Specialty.GUERRILLA, General.Specialty.RECON,
	General.Specialty.ARMOR, General.Specialty.LOGISTICS,
]
## Groups an army is set up in; the AI makes more as it grows (AiGroups).
const START_GROUPS: int = 3

enum Result { OK, STARTED, BAD_UNIT, OVER_WEIGHT, BAD_PLACE }

## Weight each side may place before the battle for every point of interest
## on the map, whoever holds it (Peanut, 2026-12-27), and at most this share
## of the map's weight cap (all there is on a map without points).
const WEIGHT_PER_POINT: int = 4
const SHARE: float = 0.5
## The AI keeps this much of its own setup weight for infantry in the idle slot, to build.
const AI_BUILDERS: int = 1
## The AI starts its groups around up to this many of its points, which are
## at least so far apart (cells): all at one point, both armies met in one
## pile in the middle and stayed there.
const AI_POSTS: int = 3
const AI_POST_GAP: float = 20.0
## Which of those points each group starts at (the last one when there are
## fewer), going round for more groups.
const AI_GROUP_POSTS: Array[int] = [0, 1, 2, 1, 0]


## Every ground unit type that may be placed (no aircraft, none that
## no deploy order fields).
static func unit_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in UnitType.ids():
		if DeployOrder.order_for(id) != &"":
			out.append(id)
	return out


## Still setting up: the simulation has not stepped yet.
static func open(sim: Simulation) -> bool:
	return sim.tick == 0 and sim.winner == Simulation.NO_WINNER


## Weight each side may place before the battle.
static func limit(sim: Simulation) -> int:
	var most: int = floori(sim.map.config.weight_cap * SHARE)
	return mini(WEIGHT_PER_POINT * sim.economy_points, most) if sim.economy_points > 0 else most


## Whether `side` may put a `unit_type` in `group` (Army.IDLE: the idle slot)
## at `cell`.
static func check(sim: Simulation, side: int, unit_type: StringName, group: int, cell: Vector2i) -> Result:
	if not open(sim):
		return Result.STARTED
	var t: UnitType = UnitType.of(unit_type)
	if t == null or t.structure or not unit_ids().has(unit_type) or not sim.sides[side].brings(unit_type):
		return Result.BAD_UNIT
	var a: Army = sim.armies[side]
	if a != null and group != Army.IDLE and not a.valid_group(group):
		return Result.BAD_UNIT
	var w: int = a.weight_of(t) if a != null else t.weight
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
	sim.stats[side].note_deployed(unit_type)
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
			a.assign(g, Army.IDLE, sim.tick)
		if g is Squad:
			sim.soldier_world.remove_squad(g as Squad)
		elif g is CombatVehicle:
			sim.soldier_world.remove_vehicle(g as CombatVehicle)
	if u != null:
		sim.units.erase(u)
		sim._by_id.erase(u.id)
	sim.stats[side].note_deployed(e.type.id, -1)
	return true


## Moves the units `ids` into `group` (Army.IDLE for the idle slot) at once.
static func regroup(sim: Simulation, side: int, ids: PackedInt32Array, group: int) -> void:
	var a: Army = sim.armies[side]
	if a == null or not open(sim):
		return
	for id: int in ids:
		a.assign(sim.any_unit(id), group, sim.tick)
	a.refresh(sim.group_units(), sim.tick)


## The AI's setup (and the player's 自動布陣): an infantry squad kept idle to
## build, then the usual types for each group's job (GROUP_JOBS) in turn (any
## it brought when it has none of them), until the weight runs out.
## Placed around the side's held points nearest the enemy, apart from each
## other (its HQ when it holds none), spread over the cells in supply.
static func auto(sim: Simulation, side: int, seed_value: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var posts: Array[Array] = []
	for at: Vector2 in ai_posts(sim, side):
		var near: Array[Vector2i] = _cells_around(sim, side, at)
		if not near.is_empty():
			posts.append(near)
	if posts.is_empty():
		return
	var a: Army = sim.armies[side]
	# How far down its cells each post is filled.
	var k: Array[int] = []
	k.resize(posts.size())
	k.fill(0)
	var may: Callable = func(id: StringName) -> bool: return sim.sides[side].brings(id)
	if a != null and may.call(&"infantry"):
		for i: int in AI_BUILDERS:
			for c: int in posts[0].size():
				if place(sim, side, &"infantry", Army.IDLE, posts[0][(k[0] + c) % posts[0].size()]) != null:
					k[0] += c + 1
					break
	var groups: Array = range(START_GROUPS) if a != null else [Army.IDLE]
	var progress: bool = true
	while progress:
		progress = false
		for g: int in groups:
			var options: Array[StringName] = (job_units(g) if a != null else unit_ids()).filter(may)
			if options.is_empty():
				options = unit_ids().filter(may)
			if options.is_empty():
				continue
			var id: StringName = options[rng.randi_range(0, options.size() - 1)]
			var p: int = mini(AI_GROUP_POSTS[g % AI_GROUP_POSTS.size()], posts.size() - 1) if g != Army.IDLE else 0
			for c: int in mini(posts[p].size(), 40):
				if place(sim, side, id, g, posts[p][(k[p] + c) % posts[p].size()]) != null:
					k[p] += c + 1
					progress = true
					break


## The job of group `g`, as the specialty that suits it.
static func job_of(g: int) -> General.Specialty:
	return GROUP_JOBS[g % GROUP_JOBS.size()]


## The usual unit types for group `g`'s job.
static func job_units(g: int) -> Array[StringName]:
	for gen: General in GeneralCatalog.shared().generals:
		if gen.specialty == job_of(g):
			return gen.units
	return unit_ids()


## Where the AI's groups start: its held points nearest the enemy first, each
## AI_POST_GAP from the ones before; its HQ when it holds none.
static func ai_posts(sim: Simulation, side: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if sim.hq[side] == null:
		return out
	var enemy: Vector2 = sim.home_centre(1 - side)
	var held: Array[Vector2] = []
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == side:
			held.append(sim.map.pois[i].center)
	held.sort_custom(func(p: Vector2, q: Vector2) -> bool:
		var dp: float = p.distance_squared_to(enemy)
		var dq: float = q.distance_squared_to(enemy)
		return dp < dq or (dp == dq and (p.x < q.x or (p.x == q.x and p.y < q.y))))
	for p: Vector2 in held:
		if out.size() < AI_POSTS and out.all(func(o: Vector2) -> bool: return o.distance_to(p) >= AI_POST_GAP):
			out.append(p)
	if out.is_empty():
		out.append(Vector2(sim.hq[side].cell()))
	return out


## Cells in supply around `centre`, nearest first, every other cell so units
## do not stack.
static func _cells_around(sim: Simulation, side: int, centre: Vector2) -> Array[Vector2i]:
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
