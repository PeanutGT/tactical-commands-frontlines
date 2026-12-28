class_name Battle
extends RefCounted
## Match phases and the score (VictoryScore; docs/core_redesign.md sections 2-3),
## worked out once a second from the simulation's state. Deploy: both HQs
## shielded and the score stands still. Engage: it counts. Decisive:
## shields drop. Losses count only from the end of deployment. Numbers are in BattleRules.

enum Phase { DEPLOY, ENGAGE, DECISIVE }


## A bridge: worth nothing itself, but the AI heads for it.
class Crossing:
	## Middle of it, in cells.
	var center: Vector2 = Vector2.ZERO
	var cells: Array[Vector2i] = []


var score: VictoryScore = VictoryScore.new()
## Ticks of deployment and the tick shields drop at the latest; settable for tests.
var deploy_ticks: int = roundi(BattleRules.DEPLOY_SEC * Simulation.TICK_RATE)
var decisive_ticks: int = roundi(BattleRules.DECISIVE_SEC * Simulation.TICK_RATE)
## Tick enemies near an HQ had stayed HQ_APPROACH_HOLD_SEC after deployment, or -1.
var approached_tick: int = -1
var crossings: Array[Crossing] = []
## Side controlling most of each crossing now, or VictoryScore.NO_SIDE.
var crossing_holder: Array[int] = []
## What each point (map.pois order) counts for in VictoryScore.share: the
## map's value for it, or 1 each on a map that gives none.
var point_worth: PackedFloat32Array = PackedFloat32Array()
## Newest last, at most BattleRules.EVENTS_KEPT.
var events: Array[BattleEvent] = []
## The match over time and all its events, for the results screen.
var timeline: BattleTimeline = BattleTimeline.new()
## GameMap.Side that has won on the score, Simulation.DRAW, or NO_SIDE.
var won: int = VictoryScore.NO_SIDE

## Soldier value each side has had killed, all match (units gone).
var _gone_value: Array[float] = [0.0, 0.0]
## Each side's lost value when deployment ended.
var _lost_at_start: Array[float] = [0.0, 0.0]
var _counting: bool = false
var _decisive_told: bool = false
var _next_sample: int = 0
## Seconds on end some enemy has been near an HQ during engagement.
var _near_hq_sec: int = 0
## Point owners last second, and which sides have been told their morale is low.
var _owners: Array[int] = []
var _low_told: Array[bool] = [false, false]


func _init(map: GameMap) -> void:
	for g: CellGroup in map.bridges:
		var c: Crossing = Crossing.new()
		c.center = g.center
		c.cells = g.cells
		crossings.append(c)
		crossing_holder.append(VictoryScore.NO_SIDE)
	var valued: bool = false
	for v: float in map.poi_value:
		valued = valued or v > 0.0
	for i: int in map.pois.size():
		point_worth.append(map.poi_value[i] if valued and i < map.poi_value.size() else 1.0)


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


## What one of `u`'s soldiers (or vehicles) is worth: the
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
			var ev: BattleEvent = BattleEvent.make(tick, BattleEvent.Kind.OBJECT_LOST, u.side, -_side_sign(u.side) * v)
			ev.card = u.type.object_id
			_add(ev)
		return
	if u.type.structure:
		return
	var down: int = maxi(1, u.type.figures) if dead else soldiers_lost(u)
	_gone_value[u.side] += soldier_value(u) * down
	if dead and u.is_convoy() and _counting:
		_add(BattleEvent.make(tick, BattleEvent.Kind.TRUCK_LOST, u.side, -_side_sign(u.side) * unit_value(u)))


## A squad that retreated off the field: its dead still count.
func note_squad_left(sq: Squad) -> void:
	for s: Soldier in sq.soldiers:
		if s.state == Soldier.State.DEAD:
			_gone_value[sq.side] += world_figure_value(sq)


## What a destroyed object `u` is worth.
static func object_value(u: SimUnit) -> float:
	var v: float = float(Card.cost(u.card)) if u.card != &"" else float(u.type.cost)
	return v * BattleRules.BLUEPRINT_VALUE_SHARE if u.is_blueprint() else v


## Soldier value each side has lost since deployment ended: units gone, and
## the soldiers down in those still in the field.
func lost_value(sim: Simulation, side: int) -> float:
	return _lost_total(sim, side) - _lost_at_start[side]


## Once a second: phase changes, who holds what, and the score.
func update(sim: Simulation) -> void:
	var tick: int = sim.tick
	_update_crossings(sim)
	_update_points(sim, tick)
	var ph: Phase = phase(tick)
	if ph != Phase.DEPLOY:
		_update_score(sim, tick, ph)
	if tick >= _next_sample:
		timeline.record(tick, sample(sim))
		_next_sample = tick + BattleRules.TIMELINE_SEC * Simulation.TICK_RATE


func _update_score(sim: Simulation, tick: int, ph: Phase) -> void:
	if not _counting:
		_counting = true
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
	var before: int = score.leader
	won = score.advance(Simulation.TICK_RATE, [lost_value(sim, 0), lost_value(sim, 1)])
	if score.leader != before:
		if before != VictoryScore.NO_SIDE:
			_add(BattleEvent.make(tick, BattleEvent.Kind.HOLD_BROKEN, before))
		if score.leader != VictoryScore.NO_SIDE:
			_add(BattleEvent.make(tick, BattleEvent.Kind.HOLD_STARTED, score.leader))
	for s: int in 2:
		if not _low_told[s] and score.morale[s] <= BattleRules.MORALE_LOW:
			_low_told[s] = true
			_add(BattleEvent.make(tick, BattleEvent.Kind.MORALE_LOW, s))


## The match ended: a last sample for the timeline.
func close(sim: Simulation) -> void:
	timeline.record(sim.tick, sample(sim))


## Both sides' numbers now, per BattleTimeline.Metric.
func sample(sim: Simulation) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	out.resize(BattleTimeline.Metric.size())
	out[BattleTimeline.Metric.SHARE] = PackedFloat32Array([score.share[0] * 100.0, score.share[1] * 100.0])
	out[BattleTimeline.Metric.MORALE] = PackedFloat32Array([score.morale[0], score.morale[1]])
	out[BattleTimeline.Metric.ARMY] = PackedFloat32Array([army_value(sim, 0), army_value(sim, 1)])
	out[BattleTimeline.Metric.LOST] = PackedFloat32Array([lost_value(sim, 0), lost_value(sim, 1)] if _counting else [0.0, 0.0])
	out[BattleTimeline.Metric.SPENT] = PackedFloat32Array([sim.stats[0].supply_spent, sim.stats[1].supply_spent])
	return out


## What `side`'s troops in the field are worth, each unit by the soldiers or
## vehicles it has left (supply trucks and buildings not counted).
static func army_value(sim: Simulation, side: int) -> float:
	var v: float = 0.0
	for u: SimUnit in sim.units:
		if u.side == side and u.is_alive() and not u.type.structure and not u.is_convoy():
			v += unit_value(u) * u.figures() / maxi(1, u.type.figures)
	if sim.soldier_world == null:
		return v
	for sq: Squad in sim.soldier_world.squads:
		if sq.side != side:
			continue
		var up: int = 0
		for s: Soldier in sq.soldiers:
			if s.state != Soldier.State.DEAD:
				up += 1
		v += float(Card.cost(sq.type.id)) * up / maxi(1, sq.type.figures)
	for c: CombatVehicle in sim.soldier_world.vehicles:
		if c.side == side and not c.dead:
			v += float(Card.cost(c.type.id)) / maxi(1, c.type.figures)
	return v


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


func hash_parts() -> Array:
	return [score.hash_parts(), approached_tick, crossing_holder, won, _gone_value, _near_hq_sec]


func _update_crossings(sim: Simulation) -> void:
	for i: int in crossings.size():
		var n: Array[int] = [0, 0]
		for c: Vector2i in crossings[i].cells:
			var ctl: int = sim.influence.controller_at(c)
			if ctl != InfluenceMap.NO_SIDE:
				n[ctl] += 1
		crossing_holder[i] = VictoryScore.NO_SIDE
		for side: int in 2:
			if n[side] * 2 > crossings[i].cells.size():
				crossing_holder[i] = side


## Each side's share of the points, and an event for each that changed hands.
func _update_points(sim: Simulation, tick: int) -> void:
	var held: Array[float] = [0.0, 0.0]
	var all: float = 0.0
	for i: int in point_worth.size():
		all += point_worth[i]
		if sim.poi_owner[i] != CellGroup.NO_OWNER:
			held[sim.poi_owner[i]] += point_worth[i]
	for side: int in 2:
		score.share[side] = held[side] / all if all > 0.0 else 0.0
	if _owners.size() == sim.poi_owner.size() and phase(tick) != Phase.DEPLOY:
		for i: int in _owners.size():
			var now: int = sim.poi_owner[i]
			if now == _owners[i]:
				continue
			var e: BattleEvent = BattleEvent.make(tick, BattleEvent.Kind.POINT, now if now != CellGroup.NO_OWNER else VictoryScore.NO_SIDE,
				(_side_sign(now) - _side_sign(_owners[i])) * point_worth[i] / all * 100.0)
			e.was = _owners[i] if _owners[i] != CellGroup.NO_OWNER else VictoryScore.NO_SIDE
			e.point = i
			_add(e)
	_owners = sim.poi_owner.duplicate()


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
