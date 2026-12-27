class_name ObjectWorks
extends RefCounted
## Rules of object blueprints (docs/core_redesign.md section 7 物件):
## where one may go down, infantry building it, and what a finished object
## does each tick. Objects are SimUnits (FieldObject.type_of) in
## Simulation.units; static helpers keep their rules out of Simulation.


## Builders this share of the reach away, or nearer, work from where they stand.
const STAND_SHARE: float = 0.75
## Middle to middle of two cells that touch at a corner, and a bit.
const NEXT_CELL: float = 1.5


## Whether `side` may put object `id` down at `cell` (supply aside):
## open ground in its own control or spawn zone (Simulation.blueprint_cell_ok)
## that foot units can stand on, not a bridge, ford or marsh, and at least
## FieldObject.GAP_M from every other object.
static func can_place(sim: Simulation, side: int, id: StringName, cell: Vector2i) -> bool:
	if not FieldObject.is_object(id) or not sim.blueprint_cell_ok(side, cell):
		return false
	if not Movement.passable(sim.map, cell, false):
		return false
	var t: int = sim.map.terrain_at(cell)
	if t == Terrain.Type.BRIDGE or t == Terrain.Type.FORD or t == Terrain.Type.MARSH:
		return false
	var gap: float = sim.map.meters_to_cells(FieldObject.GAP_M)
	var at: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
	for u: SimUnit in sim.units:
		if u.type.is_object() and (Vector2(u.pos) / Simulation.SUBCELL).distance_to(at) < gap:
			return false
	return true


## Whether the infantry among `ids` could be sent to build object `id` at
## `cell` now: someone to build it, the supply for it, and a place for it.
static func can_order(sim: Simulation, side: int, ids: PackedInt32Array, id: StringName, cell: Vector2i) -> Simulation.Deploy:
	if builders(sim, side, ids, cell).is_empty():
		return Simulation.Deploy.BAD_UNIT
	if not can_place(sim, side, id, cell):
		return Simulation.Deploy.BAD_PLACE
	return Simulation.Deploy.OK if sim.sides[side].supply >= FieldObject.cost(id) else Simulation.Deploy.NO_SUPPLY


## How far from a blueprint its builders may stand (cells). Every cell next to
## it is near enough, the diagonal ones too, however large the map's cells.
static func reach_cells(map: GameMap) -> float:
	return maxf(map.meters_to_cells(FieldObject.BUILD_REACH_M), NEXT_CELL)


static func in_reach(sim: Simulation, sq: Squad, b: SimUnit) -> bool:
	return sim.world_cells(sq).distance_to(Vector2(b.pos) / Simulation.SUBCELL) <= reach_cells(sim.map)


## The infantry among `ids` that goes to build at `cell`: those with the
## fewest blueprints still to build, then the nearest ones, free to walk there, at most FieldObject.MAX_BUILDERS (more would not help).
static func builders(sim: Simulation, side: int, ids: PackedInt32Array, cell: Vector2i) -> PackedInt32Array:
	var at: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
	var able: Array[GroupUnit] = []
	for id: int in ids:
		var e: GroupUnit = sim.any_unit(id)
		if e == null or e.side != side or not e.is_alive() or not e.type.can_dig() or able.has(e):
			continue
		if e is Squad and ((e as Squad).riding != null or sim.world_orders.retreating(id)):
			continue
		if e is SimUnit and (not (e as SimUnit).on_map() or (e as SimUnit).routing or (e as SimUnit).retreating):
			continue
		able.append(e)
	able.sort_custom(func(x: GroupUnit, y: GroupUnit) -> bool:
		var nx: int = sim.build_queue.count(x.id)
		var ny: int = sim.build_queue.count(y.id)
		if nx != ny:
			return nx < ny
		var dx: float = _cells_of(sim, x).distance_squared_to(at)
		var dy: float = _cells_of(sim, y).distance_squared_to(at)
		return dx < dy or (dx == dy and x.id < y.id))
	var out: PackedInt32Array = PackedInt32Array()
	for e: GroupUnit in able.slice(0, FieldObject.MAX_BUILDERS):
		out.append(e.id)
	return out


## Where builder `id` goes to work on a blueprint at `cell`: (-1, -1) to stay
## where it stands (near enough, and not inside a house), else the free cell
## next to it that is nearest, none of `taken`.
static func post_for(sim: Simulation, id: int, cell: Vector2i, taken: Array[Vector2i]) -> Vector2i:
	var e: GroupUnit = sim.any_unit(id)
	var at: Vector2 = _cells_of(sim, e)
	var reach: float = reach_cells(sim.map) * STAND_SHARE
	if at.distance_to(Vector2(cell) + Vector2(0.5, 0.5)) <= reach and not (e is Squad and (e as Squad).housed != null):
		return Vector2i(-1, -1)
	var best: Vector2i = cell
	for off: Vector2i in Simulation.slot_offsets(9):
		var c: Vector2i = cell + off
		if off == Vector2i.ZERO or maxi(absi(off.x), absi(off.y)) > 1 or taken.has(c) or not sim.map.in_bounds(c) or not Movement.passable(sim.map, c, false):
			continue
		if best == cell or at.distance_squared_to(Vector2(c)) < at.distance_squared_to(Vector2(best)):
			best = c
	return best


static func _cells_of(sim: Simulation, e: GroupUnit) -> Vector2:
	return Vector2((e as SimUnit).pos) / Simulation.SUBCELL if e is SimUnit else sim.world_cells(e)


## Puts down a blueprint of object `id` for `side` at `cell` (no checks, no cost).
static func place(sim: Simulation, side: int, id: StringName, cell: Vector2i) -> SimUnit:
	var u: SimUnit = sim.spawn(FieldObject.type_of(id), side, cell)
	u.build_left = FieldObject.BUILD_TICKS
	u.hp = u.type.max_hp * FieldObject.BLUEPRINT_HP_SHARE
	return u


## How far a blueprint is, 0..1.
static func done_share(b: SimUnit) -> float:
	return clampf(1.0 - b.build_left / FieldObject.BUILD_TICKS, 0.0, 1.0)


## Finishes a blueprint at once: full health (less what it lost), and its
## effect starts (a camp feeds supply, wire is laid).
static func finish(sim: Simulation, u: SimUnit) -> void:
	if not u.is_blueprint():
		return
	u.hp += u.type.max_hp * (1.0 - FieldObject.BLUEPRINT_HP_SHARE) * u.build_left / FieldObject.BUILD_TICKS
	u.build_left = 0.0
	_on_built(sim, u)


## Once per tick: infantry builds blueprints, hospitals heal
## (once a second), those of a side that cannot pay its upkeep do not.
static func update(sim: Simulation) -> void:
	sim.build_queue.at_work.clear()
	var blueprints: Array[SimUnit] = []
	var hospitals: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if not u.type.is_object() or not u.is_alive():
			continue
		if u.is_blueprint():
			blueprints.append(u)
		elif u.type.object_id == &"obj_hospital":
			hospitals.append(u)
	if not blueprints.is_empty():
		_build(sim, blueprints)
	if not hospitals.is_empty() and sim.tick % Simulation.TICK_RATE == 0:
		var broke: Array[bool] = [sim.is_broke(0), sim.is_broke(1)]
		hospitals = hospitals.filter(func(h: SimUnit) -> bool: return not broke[h.side])
		_heal(sim, hospitals)
		heal_squads(sim, hospitals)


## Built objects `id` of `side` (alive).
static func built(sim: Simulation, side: int, id: StringName) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if u.side == side and u.type.object_id == id and u.is_alive() and not u.is_blueprint():
			out.append(u)
	return out


## Whether `cell` lies within FieldObject.CAMP_DEPLOY_M of a built camp of `side`.
static func near_camp(sim: Simulation, side: int, cell: Vector2i) -> bool:
	var reach: float = sim.map.meters_to_cells(FieldObject.CAMP_DEPLOY_M)
	var at: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
	for u: SimUnit in built(sim, side, &"obj_camp"):
		if (Vector2(u.pos) / Simulation.SUBCELL).distance_to(at) <= reach:
			return true
	return false


## Supply handed out by built camps (SupplyRules.CAMP_SUPPLY at each).
static func supply_sources(sim: Simulation) -> Array[SupplySource]:
	var out: Array[SupplySource] = []
	for u: SimUnit in sim.units:
		if u.type.object_id == &"obj_camp" and u.is_alive() and not u.is_blueprint():
			out.append(SupplySource.make(u.side, u.cell(), SupplyRules.CAMP_SUPPLY))
	return out


## Influence of built objects (blueprints push none).
static func sources(sim: Simulation) -> Array[InfluenceSource]:
	var out: Array[InfluenceSource] = []
	var tile_m: float = sim.map.config.meters_per_cell
	for u: SimUnit in sim.units:
		if u.type.is_object() and u.is_alive() and not u.is_blueprint():
			var camp: bool = u.type.object_id == &"obj_camp"
			out.append(InfluenceSource.make(u.side, InfluenceFeed.unit_pos_m(u, tile_m),
				InfluenceRules.CAMP_STRENGTH if camp else InfluenceRules.OBJECT_STRENGTH,
				InfluenceRules.CAMP_RADIUS_M if camp else InfluenceRules.OBJECT_RADIUS_M))
	return out


## 通訊站: units of a side near its built stations get their group bonuses
## FieldObject.COMM_BOOST stronger. Call right after the armies refresh
## (which hands out fresh, shared UnitMods, so this never stacks).
static func boost_commands(sim: Simulation) -> void:
	var stations: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if u.type.object_id == &"obj_comm" and u.is_alive() and not u.is_blueprint():
			stations.append(u)
	if stations.is_empty():
		return
	var r: float = sim.map.meters_to_cells(FieldObject.COMM_RADIUS_M) * Simulation.SUBCELL
	var r2: float = r * r
	var boosted: Dictionary[UnitMods, UnitMods] = {}
	for u: SimUnit in sim.units:
		if u.type.structure or u.mods.is_empty():
			continue
		for s: SimUnit in stations:
			if s.side == u.side and float((u.pos - s.pos).length_squared()) <= r2:
				_boost(u, boosted)
				break
	if sim.soldier_world == null:
		return
	var men: Array[GroupUnit] = []
	men.assign(sim.soldier_world.squads)
	men.append_array(sim.soldier_world.vehicles)
	var reach: float = sim.map.meters_to_cells(FieldObject.COMM_RADIUS_M)
	for u: GroupUnit in men:
		if u.mods.is_empty() or not u.is_alive():
			continue
		var at: Vector2 = sim.world_cells(u)
		for s: SimUnit in stations:
			if s.side == u.side and at.distance_to(Vector2(s.pos) / Simulation.SUBCELL) <= reach:
				_boost(u, boosted)
				break


static func _boost(u: GroupUnit, boosted: Dictionary[UnitMods, UnitMods]) -> void:
	if not boosted.has(u.mods):
		boosted[u.mods] = u.mods.scaled(1.0 + FieldObject.COMM_BOOST)
	u.mods = boosted[u.mods]


## Infantry within reach of a blueprint of its side, standing still, free and
## not fighting, works on it: the quickest FieldObject.MAX_BUILDERS each add
## their share this tick (their group's works speed counts too).
static func _build(sim: Simulation, blueprints: Array[SimUnit]) -> void:
	var reach: float = reach_cells(sim.map) * Simulation.SUBCELL
	var reach2: float = reach * reach
	var diggers: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if u.type.can_dig() and u.on_map() and u.is_alive() and not u.routing and not u.is_moving() \
				and u.work == SimUnit.Work.NONE:
			diggers.append(u)
	var squads: Array[Squad] = []
	if sim.soldier_world != null:
		for sq: Squad in sim.soldier_world.squads:
			if sq.type.can_dig() and sq.riding == null and sq.housed == null and not sq.in_contact and not sq.moving and not sq.needs_path \
					and not sq.is_wiped_out() and not sim.squad_works.busy(sq.id):
				squads.append(sq)
	for b: SimUnit in blueprints:
		var paces: Array[float] = []
		var wire: bool = b.type.object_id == &"obj_wire"
		for e: SimUnit in diggers:
			if e.side == b.side and float((e.pos - b.pos).length_squared()) <= reach2:
				paces.append(_pace(e, wire))
		for sq: Squad in squads:
			if sq.side == b.side and sim.world_cells(sq).distance_to(Vector2(b.pos) / Simulation.SUBCELL) <= reach / Simulation.SUBCELL \
					and _free_for(sim, sq, b):
				paces.append(_pace(sq, wire))
				sim.build_queue.at_work[sq.id] = b.id
		if paces.is_empty():
			continue
		paces.sort()
		var pace: float = 0.0
		for p: float in paces.slice(-FieldObject.MAX_BUILDERS):
			pace += p
		var work: float = minf(pace, b.build_left)
		b.build_left -= work
		b.hp += b.type.max_hp * (1.0 - FieldObject.BLUEPRINT_HP_SHARE) * work / FieldObject.BUILD_TICKS
		if b.build_left <= 0.0:
			b.build_left = 0.0
			b.hp = minf(b.hp, b.type.max_hp)
			_on_built(sim, b)


## A squad told to build one blueprint after another does the one in hand
## first; one with nothing to build helps wherever it stands.
static func _free_for(sim: Simulation, sq: Squad, b: SimUnit) -> bool:
	var own: SimUnit = sim.build_queue.current(sq.id)
	return own == null or own == b


static func _pace(e: GroupUnit, wire: bool) -> float:
	var bonus: float = e.mods.total(UnitMods.Stat.WORKS_SPEED)
	if wire:
		bonus += e.mods.total(UnitMods.Stat.TRENCH_WIRE_SPEED)
	return maxf(UnitMods.MIN_MULT, 1.0 + bonus)


static func _on_built(sim: Simulation, u: SimUnit) -> void:
	match u.type.object_id:
		&"obj_camp":
			sim.supply.mark_dirty()
		&"obj_wire":
			var cells: Array[Vector2i] = []
			var k: int = FieldObject.WIRE_REACH_CELLS
			for y: int in range(-k, k + 1):
				for x: int in range(-k, k + 1):
					var c: Vector2i = u.cell() + Vector2i(x, y)
					if FieldWorks.can_build(sim.map, c):
						cells.append(c)
			sim.change_cells(cells, Simulation.KEEP, Works.Type.WIRE)
			u.dismantled = true
	sim.mark_vision_dirty()


## 野戰醫院: own infantry nearby, left alone for a while, regains strength.
static func _heal(sim: Simulation, hospitals: Array[SimUnit]) -> void:
	var r: float = sim.map.meters_to_cells(FieldObject.HOSPITAL_RADIUS_M) * Simulation.SUBCELL
	var r2: float = r * r
	var calm: int = roundi(FieldObject.HOSPITAL_CALM_SEC * Simulation.TICK_RATE)
	for u: SimUnit in sim.units:
		if u.type.kind != UnitType.Kind.INFANTRY or u.type.structure or not u.on_map() or not u.is_alive() \
				or u.hp >= u.type.max_hp:
			continue
		if u.attacked_tick >= 0 and sim.tick - u.attacked_tick < calm:
			continue
		if u.last_hit_tick >= 0 and sim.tick - u.last_hit_tick < calm:
			continue
		for h: SimUnit in hospitals:
			if h.side == u.side and float((u.pos - h.pos).length_squared()) <= r2:
				u.hp = minf(u.type.max_hp, u.hp + u.type.max_hp * FieldObject.HOSPITAL_HEAL_PER_SEC)
				break


## 野戰醫院 for squads: every man on his feet near one heals, and one of the
## squad's wounded gets back up every HOSPITAL_RAISE_SEC. The dead stay dead.
static func heal_squads(sim: Simulation, hospitals: Array[SimUnit]) -> void:
	var w: SoldierWorld = sim.soldier_world
	if w == null:
		return
	var reach: float = sim.map.meters_to_cells(FieldObject.HOSPITAL_RADIUS_M)
	var calm: int = roundi(FieldObject.HOSPITAL_CALM_SEC * Simulation.TICK_RATE)
	var raising: bool = sim.tick % roundi(FieldObject.HOSPITAL_RAISE_SEC * Simulation.TICK_RATE) == 0
	for sq: Squad in w.squads:
		if sq.riding != null or sq.is_wiped_out() or sq.in_contact \
				or (sq.last_hurt_tick >= 0 and w.tick - sq.last_hurt_tick < calm):
			continue
		var at: Vector2 = sim.world_cells(sq)
		if not hospitals.any(func(h: SimUnit) -> bool:
				return h.side == sq.side and at.distance_to(Vector2(h.pos) / Simulation.SUBCELL) <= reach):
			continue
		var up: bool = raising
		for s: Soldier in sq.soldiers:
			if s.is_ok():
				s.hp = minf(s.max_hp(), s.hp + s.max_hp() * FieldObject.HOSPITAL_HEAL_PER_SEC)
			elif up and s.state == Soldier.State.WOUNDED:
				w.revive(s)
				up = false
