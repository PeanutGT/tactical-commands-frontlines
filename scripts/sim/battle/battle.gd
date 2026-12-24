class_name Battle
extends RefCounted
## Match phases and the battle index (docs/core_redesign.md sections 2-3),
## worked out once a second from the simulation's state. Deploy: both HQs
## shielded and the index held at 0. Engage: the index counts. Decisive:
## shields drop. Losses and supply trucks count only from the end of
## deployment. Numbers are in BattleRules.

enum Phase { DEPLOY, ENGAGE, DECISIVE }
enum SiteKind { BRIDGE, HIGH_GROUND }


## A bridge or a point of interest on high ground.
class KeySite:
	var kind: SiteKind = SiteKind.BRIDGE
	## Middle of the site, in cells.
	var center: Vector2 = Vector2.ZERO
	var cells: Array[Vector2i] = []
	## For HIGH_GROUND: index in map.pois.
	var poi: int = -1


var index: BattleIndex = BattleIndex.new()
## Ticks of deployment and the tick shields drop at the latest; settable for tests.
var deploy_ticks: int = roundi(BattleRules.DEPLOY_SEC * Simulation.TICK_RATE)
var decisive_ticks: int = roundi(BattleRules.DECISIVE_SEC * Simulation.TICK_RATE)
## Tick enemies near an HQ had stayed HQ_APPROACH_HOLD_SEC after deployment, or -1.
var approached_tick: int = -1
var sites: Array[KeySite] = []
## Side holding each site now, or BattleIndex.NO_SIDE.
var site_holder: Array[int] = []
## Newest last, at most BattleRules.EVENTS_KEPT.
var events: Array[BattleEvent] = []
## The index over the match and all its events, for the results screen.
var timeline: BattleTimeline = BattleTimeline.new()
## Supply trucks each side has lost since deployment ended.
var trucks_lost: Array[int] = [0, 0]
## GameMap.Side that has held ±WIN_INDEX long enough, or NO_SIDE.
var won: int = BattleIndex.NO_SIDE
## Fuzzy control level the panel shows, −3..3 from the player's side (0:
## level; 1..3: 略優, 優勢, 大優). See next_control_level.
var control_level: int = 0

## Soldier value each side has had killed, all match (units gone).
var _gone_value: Array[float] = [0.0, 0.0]
## Each side's lost value when deployment ended.
var _lost_at_start: Array[float] = [0.0, 0.0]
var _counting: bool = false
var _decisive_told: bool = false
var _map_value: float = 0.0
var _next_sample: int = 0
## Seconds on end some enemy has been near an HQ during engagement.
var _near_hq_sec: int = 0


func _init(map: GameMap) -> void:
	for g: CellGroup in map.bridges:
		var s: KeySite = KeySite.new()
		s.kind = SiteKind.BRIDGE
		s.center = g.center
		s.cells = g.cells
		sites.append(s)
	for i: int in map.pois.size():
		var g: CellGroup = map.pois[i]
		if map.elevation_at(Vector2i(g.center.floor())) < BattleRules.HIGH_GROUND_LEVEL:
			continue
		var s: KeySite = KeySite.new()
		s.kind = SiteKind.HIGH_GROUND
		s.center = g.center
		s.cells = g.cells
		s.poi = i
		sites.append(s)
	for s: KeySite in sites:
		site_holder.append(BattleIndex.NO_SIDE)


func phase(tick: int) -> Phase:
	if tick < deploy_ticks:
		return Phase.DEPLOY
	if tick >= decisive_ticks or approached_tick >= 0:
		return Phase.DECISIVE
	return Phase.ENGAGE


func shielded(tick: int) -> bool:
	return phase(tick) != Phase.DECISIVE


## What one card's unit is worth: its card's cost (the unit type's for
## units that came without a card).
static func unit_value(u: SimUnit) -> float:
	return float(Card.cost(u.card) if u.card != &"" else u.type.cost)


## What one of `u`'s soldiers (or vehicles) is worth for the war part: the
## card's value shared over its figures, after its general's casualty trait
## (祁雲舒: −30%).
static func soldier_value(u: SimUnit) -> float:
	return unit_value(u) / float(maxi(1, u.type.figures)) * u.mods.mult(UnitMods.Stat.CASUALTY_LOSS)


## Soldiers (or vehicles) of `u` down so far; a scratch costs none.
static func soldiers_lost(u: SimUnit) -> int:
	return u.type.figures - u.figures() if u.hp > 0.0 else maxi(1, u.type.figures)


## `u` leaves the field: killed (`dead`: all its soldiers), or driven off
## with the soldiers it has lost. A destroyed object counts its card's cost
## (a blueprint BLUEPRINT_VALUE_SHARE of it); other buildings count nothing.
func note_gone(u: SimUnit, dead: bool, tick: int) -> void:
	if u.type.is_object() and dead:
		var v: float = object_value(u)
		_gone_value[u.side] += v
		if _counting:
			var d: float = BattleRules.CAPS[BattleIndex.Part.WAR] * v / BattleRules.WAR_FULL_VALUE
			var ev: BattleEvent = BattleEvent.make(tick, BattleEvent.Kind.OBJECT_LOST, u.side, d if u.side == GameMap.Side.ENEMY else -d)
			ev.card = u.type.object_card
			_add(ev)
		return
	if u.type.structure:
		return
	var down: int = maxi(1, u.type.figures) if dead else soldiers_lost(u)
	_gone_value[u.side] += soldier_value(u) * down
	if dead and u.is_convoy() and _counting:
		trucks_lost[u.side] += 1
		var step: float = BattleRules.CAPS[BattleIndex.Part.SUPPLY] * BattleRules.SUPPLY_TRUCK_WEIGHT / BattleRules.SUPPLY_TRUCK_FULL
		_add(BattleEvent.make(tick, BattleEvent.Kind.TRUCK_LOST, u.side, step if u.side == GameMap.Side.ENEMY else -step))


## A squad that retreated off the field: its dead still count.
func note_squad_left(sq: Squad) -> void:
	for s: Soldier in sq.soldiers:
		if s.state == Soldier.State.DEAD:
			_gone_value[sq.side] += world_figure_value(sq)


## What a destroyed object `u` is worth for the war part.
static func object_value(u: SimUnit) -> float:
	var v: float = float(Card.cost(u.card)) if u.card != &"" else float(u.type.cost)
	return v * BattleRules.BLUEPRINT_VALUE_SHARE if u.is_blueprint() else v


## Soldier value each side has lost since deployment ended: units gone, and
## the soldiers down in those still in the field.
func lost_value(sim: Simulation, side: int) -> float:
	return _lost_total(sim, side) - _lost_at_start[side]


## Once a second: phase changes, key sites, the index and its hold.
func update(sim: Simulation) -> void:
	var tick: int = sim.tick
	_update_sites(sim, tick)
	var ph: Phase = phase(tick)
	if ph == Phase.DEPLOY:
		index.reset()
		control_level = 0
		return
	if not _counting:
		_counting = true
		_map_value = sim.influence.total_value()
		for s: int in 2:
			_lost_at_start[s] = _lost_total(sim, s)
		_add(BattleEvent.make(tick, BattleEvent.Kind.DEPLOY_OVER))
	if ph == Phase.ENGAGE:
		_near_hq_sec = _near_hq_sec + 1 if _enemy_near_hq(sim) else 0
		if _near_hq_sec >= BattleRules.HQ_APPROACH_HOLD_SEC:
			approached_tick = tick
	if phase(tick) == Phase.DECISIVE and not _decisive_told:
		_decisive_told = true
		_add(BattleEvent.make(tick, BattleEvent.Kind.DECISIVE))
	index.evaluate(measure(sim))
	if tick >= _next_sample:
		timeline.record(tick, index)
		_next_sample = tick + BattleRules.TIMELINE_SEC * Simulation.TICK_RATE
	var level: int = next_control_level(index.parts[BattleIndex.Part.CONTROL], control_level)
	if level != control_level:
		control_level = level
		var ev: BattleEvent = BattleEvent.make(tick, BattleEvent.Kind.CONTROL_LEVEL, _level_side(level))
		ev.level = level
		_add(ev)
	var before: int = index.leader
	won = index.advance(Simulation.TICK_RATE)
	if index.leader != before:
		if before != BattleIndex.NO_SIDE:
			_add(BattleEvent.make(tick, BattleEvent.Kind.HOLD_BROKEN, before))
		if index.leader != BattleIndex.NO_SIDE:
			_add(BattleEvent.make(tick, BattleEvent.Kind.HOLD_STARTED, index.leader))


## The match ended at `tick`: a last sample of the index for the timeline
## (none if it ended while deploying).
func close(tick: int) -> void:
	if _counting:
		timeline.record(tick, index)


## Each part's lead as a share of what maxes it out (BattleIndex.evaluate).
func measure(sim: Simulation) -> PackedFloat32Array:
	var p: int = GameMap.Side.PLAYER
	var e: int = GameMap.Side.ENEMY
	var raw: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	if _map_value > 0.0:
		raw[BattleIndex.Part.CONTROL] = (sim.influence.controlled_value(p) - sim.influence.controlled_value(e)) \
			/ (BattleRules.CONTROL_FULL_SHARE * _map_value)
	raw[BattleIndex.Part.WAR] = (lost_value(sim, e) - lost_value(sim, p)) / BattleRules.WAR_FULL_VALUE
	var trucks: float = clampf(float(trucks_lost[e] - trucks_lost[p]) / BattleRules.SUPPLY_TRUCK_FULL, -1.0, 1.0)
	raw[BattleIndex.Part.SUPPLY] = BattleRules.SUPPLY_RATIO_WEIGHT * (supplied_share(sim, p) - supplied_share(sim, e)) \
		+ BattleRules.SUPPLY_LINK_WEIGHT * (linked_share(sim, p) - linked_share(sim, e)) \
		+ BattleRules.SUPPLY_TRUCK_WEIGHT * trucks
	if not sites.is_empty():
		var held: float = 0.0
		for h: int in site_holder:
			held += _side_sign(h)
		raw[BattleIndex.Part.OBJECTIVE] = held / sites.size()
	return raw


## Share of `side`'s fighting strength (weight x strength left) standing in
## its supply range; 1 with nobody in the field.
static func supplied_share(sim: Simulation, side: int) -> float:
	var all: float = 0.0
	var inside: float = 0.0
	for u: SimUnit in sim.units:
		if u.side != side or not u.on_map() or not u.is_alive() or u.type.structure or u.is_convoy():
			continue
		var w: float = maxf(1.0, float(u.type.weight)) * u.hp / u.max_hp()
		all += w
		if sim.unit_supplied(u):
			inside += w
	for e: GroupUnit in _world_units(sim, side):
		var ew: float = maxf(1.0, float(e.base_weight())) * e.strength()
		all += ew
		if sim.world_supplied(e):
			inside += ew
	return inside / all if all > 0.0 else 1.0


## Squads and vehicles of `side` still fighting.
static func _world_units(sim: Simulation, side: int) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	out.append_array(sim.squads_of(side))
	out.append_array(sim.vehicles_of(side))
	return out


## What one soldier or vehicle of a squad or section is worth: its card's
## cost over its figures, after its general's casualty trait.
static func world_figure_value(e: GroupUnit) -> float:
	return float(Card.cost(e.type.id)) / float(maxi(1, e.type.figures)) * e.mods.mult(UnitMods.Stat.CASUALTY_LOSS)


## Soldiers killed and vehicles destroyed of `side`, by value (they stay in
## the soldiers' world, so this counts them all every time).
static func world_lost_value(sim: Simulation, side: int) -> float:
	var v: float = 0.0
	if sim.soldier_world == null:
		return v
	for sq: Squad in sim.soldier_world.squads:
		if sq.side != side:
			continue
		var dead: int = 0
		for s: Soldier in sq.soldiers:
			if s.state == Soldier.State.DEAD:
				dead += 1
		v += world_figure_value(sq) * dead
	for c: CombatVehicle in sim.soldier_world.vehicles:
		if c.side == side and c.dead:
			v += world_figure_value(c)
	return v


## Share of the points `side` holds that link back to its rear over ground
## the other side does not control (SupplyNet.linked_to_rear); 1 when it
## holds none, so only a cut-off point counts against it.
static func linked_share(sim: Simulation, side: int) -> float:
	var held: Array[Vector2i] = []
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == side:
			held.append(Vector2i(sim.map.pois[i].center.floor()))
	if held.is_empty():
		return 1.0
	var n: int = 0
	for ok: bool in sim.supply.linked_to_rear(side, sim.rear_cells(side), held):
		if ok:
			n += 1
	return float(n) / held.size()


## The fuzzy control level for control part `part`, coming from `prev`
## (both −3..3 from the player's side; BattleRules.CONTROL_LEVEL_FROM).
## Rising or swinging across shows at once; dropping back toward level
## takes CONTROL_LEVEL_SLACK more.
static func next_control_level(part: float, prev: int) -> int:
	var raw: int = _raw_level(part)
	if absi(raw) < absi(prev) and (raw == 0 or signi(raw) == signi(prev)):
		return _raw_level(part + signf(prev) * BattleRules.CONTROL_LEVEL_SLACK)
	return raw


static func _raw_level(part: float) -> int:
	var level: int = 0
	for i: int in BattleRules.CONTROL_LEVEL_FROM.size():
		if absf(part) >= BattleRules.CONTROL_LEVEL_FROM[i]:
			level = i + 1
	return level if part >= 0.0 else -level


static func _level_side(level: int) -> int:
	if level > 0:
		return GameMap.Side.PLAYER
	if level < 0:
		return GameMap.Side.ENEMY
	return BattleIndex.NO_SIDE


func hash_parts() -> Array:
	return [index.hash_parts(), approached_tick, site_holder, trucks_lost, won, _gone_value, control_level, _near_hq_sec]


func _update_sites(sim: Simulation, tick: int) -> void:
	var step: float = BattleRules.CAPS[BattleIndex.Part.OBJECTIVE] / maxf(1.0, float(sites.size()))
	for i: int in sites.size():
		var s: KeySite = sites[i]
		var h: int = BattleIndex.NO_SIDE
		if s.kind == SiteKind.HIGH_GROUND:
			var o: int = sim.poi_owner[s.poi]
			h = o if o != CellGroup.NO_OWNER else BattleIndex.NO_SIDE
		else:
			var n: Array[int] = [0, 0]
			for c: Vector2i in s.cells:
				var ctl: int = sim.influence.controller_at(c)
				if ctl != InfluenceMap.NO_SIDE:
					n[ctl] += 1
			for side: int in 2:
				if n[side] * 2 > s.cells.size():
					h = side
		var was: int = site_holder[i]
		if h == was:
			continue
		site_holder[i] = h
		if phase(tick) == Phase.DEPLOY:
			continue
		var ev: BattleEvent = BattleEvent.make(tick, BattleEvent.Kind.SITE, h, (_side_sign(h) - _side_sign(was)) * step)
		ev.was = was
		ev.site = i
		_add(ev)


func _lost_total(sim: Simulation, side: int) -> float:
	var v: float = _gone_value[side]
	for u: SimUnit in sim.units:
		if u.side == side and u.is_alive() and not u.type.structure:
			v += soldier_value(u) * soldiers_lost(u)
	return v + world_lost_value(sim, side)


## Some fighting unit of one side within HQ_APPROACH_M of the other's HQ.
static func _enemy_near_hq(sim: Simulation) -> bool:
	var r: float = MapScale.meters_to_cells(BattleRules.HQ_APPROACH_M, sim.map.config.meters_per_cell) * Simulation.SUBCELL
	for side: int in 2:
		var h: SimUnit = sim.hq[side]
		if h == null:
			continue
		for u: SimUnit in sim.units:
			if u.side != side and u.on_map() and u.is_alive() and not u.type.structure and not u.is_convoy() \
					and Vector2(u.pos - h.pos).length_squared() <= r * r:
				return true
		var at: Vector2 = Vector2(h.pos) / Simulation.SUBCELL
		for e: GroupUnit in _world_units(sim, 1 - side):
			if sim.world_cells(e).distance_squared_to(at) * Simulation.SUBCELL * Simulation.SUBCELL <= r * r:
				return true
	return false


static func _side_sign(side: int) -> float:
	if side == GameMap.Side.PLAYER:
		return 1.0
	if side == GameMap.Side.ENEMY:
		return -1.0
	return 0.0


func _add(e: BattleEvent) -> void:
	timeline.add_event(e)
	events.append(e)
	if events.size() > BattleRules.EVENTS_KEPT:
		events.pop_front()
