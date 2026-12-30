class_name SkillPlay
extends RefCounted
## The skill cards that do more than a plain effect: 攔阻砲擊, 緊急撤退 and
## 空降增援. Part of the simulation: Support.play runs them.

## 攔阻砲擊: line length (300 m) and its shells (as 彈幕射擊's, heavier).
const LINE_LENGTH: float = 15.0
const LINE_DAMAGE: float = 180.0
## 緊急撤退: speed (Support.ASSAULT_SPEED) for this long.
const WITHDRAW_BOOST_SEC: float = 20.0
## 空降增援: this many infantry squads, idle.
const AIRBORNE_SQUADS: int = 4
const AIRBORNE_UNIT: StringName = &"infantry"


## 攔阻砲擊: like 彈幕射擊 laid across the line from the side's home to the
## effect's cell, LINE_LENGTH long.
static func aim_line(sim: Simulation, e: SupportEffect) -> void:
	e.at = Vector2(e.cell) + Vector2(0.5, 0.5)
	e.dir = Support.barrage_dir(sim, e.side, e.cell)
	e.half = sim.std_cells(LINE_LENGTH) * 0.5


## 緊急撤退: the group goes on standby (its general then keeps walking
## members out of supply back in), every member is handed back to the
## general and runs faster for a while; those out of supply head for the
## nearest point the side holds, or home, at once.
static func withdraw(sim: Simulation, side: int, g: int) -> void:
	var a: Army = sim.armies[side]
	a.set_order(g, GroupOrder.Kind.STANDBY, GroupOrder.NO_CELL, sim.tick)
	var boost: int = roundi(WITHDRAW_BOOST_SEC * Simulation.TICK_RATE)
	for u: SimUnit in sim.group_members(side, g):
		if not u.on_map() or u.retreating:
			continue
		a.release(u.id)
		u.boost_ticks = maxi(u.boost_ticks, boost)
		if u.routing:
			continue
		if sim.unit_supplied(u):
			sim.lead_stop(u)
		else:
			sim.lead_move(u, GroupLeader.nearest_supply(sim, u), false)
	var mpc: float = sim.map.config.meters_per_cell
	for e: GroupUnit in sim.world_members(side, g):
		a.release(e.id)
		e.boost_until = maxi(e.boost_until, sim.tick + boost)
		var at: Vector2 = sim.world_cells(e)
		if sim.world_supplied(e):
			sim.soldier_world.order_halt(e)
			continue
		var best: Vector2 = sim.home_centre(side)
		for i: int in sim.map.pois.size():
			if sim.poi_owner[i] == side and at.distance_to(sim.map.pois[i].center) < at.distance_to(best):
				best = sim.map.pois[i].center
		# Still the general's: moved, not taken over.
		if e is Squad:
			sim.soldier_world.order_move(e as Squad, best * mpc)
		else:
			sim.soldier_world.order_vehicle_move(e as CombatVehicle, best * mpc)


## The group a card dropped at `cell` is for: that of the side's nearest unit
## some general leads, within Support.BUFF_RADIUS; Army.IDLE for none.
static func group_at(sim: Simulation, side: int, cell: Vector2i) -> int:
	var a: Army = sim.armies[side]
	if a == null:
		return Army.IDLE
	var at: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
	var best: int = Army.IDLE
	var best_d: float = INF
	var near: Array[GroupUnit] = []
	near.append_array(Support.own_units_within(sim, side, cell, Support.BUFF_RADIUS))
	near.append_array(Support.world_within(sim, side, cell, Support.BUFF_RADIUS, false))
	for u: GroupUnit in near:
		var g: int = a.group(u.id)
		var p: Vector2 = Vector2((u as SimUnit).pos) / Simulation.SUBCELL if u is SimUnit else sim.world_cells(u)
		if g != Army.IDLE and p.distance_to(at) < best_d:
			best = g
			best_d = p.distance_to(at)
	return best


## Weight of `side`'s paratroopers on their way (空降增援 played, not down yet).
static func pending_weight(sim: Simulation, side: int) -> int:
	var w: int = 0
	for e: SupportEffect in sim.effects:
		if e.side == side and e.card == &"airborne_reinforce" and e.delay > 0:
			w += airborne_weight()
	return w


## Weight 空降增援 adds.
static func airborne_weight() -> int:
	return UnitType.of(AIRBORNE_UNIT).weight * AIRBORNE_SQUADS


static func drop_squads(sim: Simulation, side: int, cell: Vector2i) -> void:
	for c: Vector2i in airborne_cells(sim, cell):
		sim.field_card(AIRBORNE_UNIT, side, c)
		sim.stats[side].note_deployed(AIRBORNE_UNIT)


## Foot cells for the paradrop around `cell`, nearest first (up to 40 tried).
static func airborne_cells(sim: Simulation, cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for off: Vector2i in Simulation.slot_offsets(40):
		var c: Vector2i = cell + off
		if sim.map.in_bounds(c) and Movement.passable(sim.map, c, false) and not out.has(c):
			out.append(c)
			if out.size() >= AIRBORNE_SQUADS:
				break
	return out
