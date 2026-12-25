class_name ObjectWorks
extends RefCounted
## Rules of object blueprints (docs/core_redesign.md section 7 物件牌, task 8):
## where one may go down, infantry building it, and what a finished object
## does each tick. Objects are SimUnits (FieldObject.type_of) in
## Simulation.units; static helpers keep their rules out of Simulation.


## Whether `side` may put object card `card` down at `cell` (supply aside):
## open ground in its own control or spawn zone (Simulation.blueprint_cell_ok)
## that foot units can stand on, not a bridge, ford or marsh, and at least
## FieldObject.GAP_M from every other object.
static func can_place(sim: Simulation, side: int, card: StringName, cell: Vector2i) -> bool:
	if not FieldObject.is_object(card) or not sim.blueprint_cell_ok(side, cell):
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


## Puts down a blueprint of `card` for `side` at `cell` (no checks, no cost).
static func place(sim: Simulation, side: int, card: StringName, cell: Vector2i) -> SimUnit:
	var u: SimUnit = sim.spawn(FieldObject.type_of(card), side, cell)
	u.card = card
	u.build_left = FieldObject.BUILD_TICKS
	u.hp = u.type.max_hp * FieldObject.BLUEPRINT_HP_SHARE
	return u


## Finishes a blueprint at once: full health (less what it lost), and its
## effect starts (a camp feeds supply, wire is laid).
static func finish(sim: Simulation, u: SimUnit) -> void:
	if not u.is_blueprint():
		return
	u.hp += u.type.max_hp * (1.0 - FieldObject.BLUEPRINT_HP_SHARE) * u.build_left / FieldObject.BUILD_TICKS
	u.build_left = 0.0
	_on_built(sim, u)


## Once per tick: infantry builds blueprints, hospitals heal (once a second).
static func update(sim: Simulation) -> void:
	var blueprints: Array[SimUnit] = []
	var hospitals: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if not u.type.is_object() or not u.is_alive():
			continue
		if u.is_blueprint():
			blueprints.append(u)
		elif u.type.object_card == &"obj_hospital":
			hospitals.append(u)
	if not blueprints.is_empty():
		_build(sim, blueprints)
	if not hospitals.is_empty() and sim.tick % Simulation.TICK_RATE == 0:
		_heal(sim, hospitals)
		heal_squads(sim, hospitals)


## Built objects of `side` from card `card` (alive).
static func built(sim: Simulation, side: int, card: StringName) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if u.side == side and u.type.object_card == card and u.is_alive() and not u.is_blueprint():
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
		if u.type.object_card == &"obj_camp" and u.is_alive() and not u.is_blueprint():
			out.append(SupplySource.make(u.side, u.cell(), SupplyRules.CAMP_SUPPLY))
	return out


## Influence of built objects (blueprints push none).
static func sources(sim: Simulation) -> Array[InfluenceSource]:
	var out: Array[InfluenceSource] = []
	var tile_m: float = sim.map.config.meters_per_cell
	for u: SimUnit in sim.units:
		if u.type.is_object() and u.is_alive() and not u.is_blueprint():
			var camp: bool = u.type.object_card == &"obj_camp"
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
		if u.type.object_card == &"obj_comm" and u.is_alive() and not u.is_blueprint():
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
	var reach: float = sim.map.meters_to_cells(FieldObject.BUILD_REACH_M) * Simulation.SUBCELL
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
	var reach_cells: float = reach / Simulation.SUBCELL
	for b: SimUnit in blueprints:
		var paces: Array[float] = []
		for e: SimUnit in diggers:
			if e.side == b.side and float((e.pos - b.pos).length_squared()) <= reach2:
				paces.append(maxf(UnitMods.MIN_MULT, 1.0 + e.mods.total(UnitMods.Stat.WORKS_SPEED)))
		for sq: Squad in squads:
			if sq.side == b.side and sim.world_cells(sq).distance_to(Vector2(b.pos) / Simulation.SUBCELL) <= reach_cells:
				paces.append(maxf(UnitMods.MIN_MULT, 1.0 + sq.mods.total(UnitMods.Stat.WORKS_SPEED)))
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


static func _on_built(sim: Simulation, u: SimUnit) -> void:
	match u.type.object_card:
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
	var healed: float = SoldierRules.SOLDIER_HP * FieldObject.HOSPITAL_HEAL_PER_SEC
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
				s.hp = minf(SoldierRules.SOLDIER_HP, s.hp + healed)
			elif up and s.state == Soldier.State.WOUNDED:
				w.revive(s, SoldierRules.REVIVED_HP)
				up = false
