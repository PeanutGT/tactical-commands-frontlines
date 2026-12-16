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
## Tick an enemy first came near an HQ after deployment, or -1.
var approached_tick: int = -1
var sites: Array[KeySite] = []
## Side holding each site now, or BattleIndex.NO_SIDE.
var site_holder: Array[int] = []
## Newest last, at most BattleRules.EVENTS_KEPT.
var events: Array[BattleEvent] = []
## Supply trucks each side has lost since deployment ended.
var trucks_lost: Array[int] = [0, 0]
## GameMap.Side that has held ±WIN_INDEX long enough, or NO_SIDE.
var won: int = BattleIndex.NO_SIDE

## Card cost of units each side has had killed or driven off hurt, all match.
var _gone_value: Array[float] = [0.0, 0.0]
## Each side's lost value when deployment ended.
var _lost_at_start: Array[float] = [0.0, 0.0]
var _counting: bool = false
var _decisive_told: bool = false
var _map_value: float = 0.0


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


## `u` leaves the field: killed (`dead`), or driven off with the damage it took.
func note_gone(u: SimUnit, dead: bool, tick: int) -> void:
	if u.type.structure:
		return
	_gone_value[u.side] += unit_value(u) * (1.0 if dead else _damage_share(u))
	if dead and u.is_convoy() and _counting:
		trucks_lost[u.side] += 1
		var step: float = BattleRules.CAPS[BattleIndex.Part.SUPPLY] * BattleRules.SUPPLY_TRUCK_WEIGHT / BattleRules.SUPPLY_TRUCK_FULL
		_add(BattleEvent.make(tick, BattleEvent.Kind.TRUCK_LOST, u.side, step if u.side == GameMap.Side.ENEMY else -step))


## Card value each side has lost since deployment ended: units gone, and
## the strength missing from those still in the field.
func lost_value(sim: Simulation, side: int) -> float:
	return _lost_total(sim, side) - _lost_at_start[side]


## Once a second: phase changes, key sites, the index and its hold.
func update(sim: Simulation) -> void:
	var tick: int = sim.tick
	_update_sites(sim, tick)
	var ph: Phase = phase(tick)
	if ph == Phase.DEPLOY:
		index.reset()
		return
	if not _counting:
		_counting = true
		_map_value = sim.influence.total_value()
		for s: int in 2:
			_lost_at_start[s] = _lost_total(sim, s)
		_add(BattleEvent.make(tick, BattleEvent.Kind.DEPLOY_OVER))
	if ph == Phase.ENGAGE and _enemy_near_hq(sim):
		approached_tick = tick
	if phase(tick) == Phase.DECISIVE and not _decisive_told:
		_decisive_told = true
		_add(BattleEvent.make(tick, BattleEvent.Kind.DECISIVE))
	index.evaluate(measure(sim))
	var before: int = index.leader
	won = index.advance(Simulation.TICK_RATE)
	if index.leader != before:
		if before != BattleIndex.NO_SIDE:
			_add(BattleEvent.make(tick, BattleEvent.Kind.HOLD_BROKEN, before))
		if index.leader != BattleIndex.NO_SIDE:
			_add(BattleEvent.make(tick, BattleEvent.Kind.HOLD_STARTED, index.leader))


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
		var w: float = maxf(1.0, float(u.type.weight)) * u.hp / u.type.max_hp
		all += w
		if sim.unit_supplied(u):
			inside += w
	return inside / all if all > 0.0 else 1.0


func hash_parts() -> Array:
	return [index.hash_parts(), approached_tick, site_holder, trucks_lost, won, _gone_value]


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
			v += unit_value(u) * _damage_share(u)
	return v


static func _damage_share(u: SimUnit) -> float:
	return clampf(1.0 - u.hp / u.type.max_hp, 0.0, 1.0)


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
	return false


static func _side_sign(side: int) -> float:
	if side == GameMap.Side.PLAYER:
		return 1.0
	if side == GameMap.Side.ENEMY:
		return -1.0
	return 0.0


func _add(e: BattleEvent) -> void:
	events.append(e)
	if events.size() > BattleRules.EVENTS_KEPT:
		events.pop_front()
