class_name SkillPlay
extends RefCounted
## What the skill cards do in a match (docs/core_redesign.md section 7;
## SkillCard has the data). Part of the simulation: Simulation runs
## SKILL_PICK and SKILL_USE through pick and use. Skills score nothing by
## themselves; they only change the battle.

## Why a pick or a use was refused.
enum Use {
	OK,
	## No such skill slot, or the side has not picked a skill yet.
	NO_SKILL,
	## The card exists but is not ready yet (SkillCard.is_ready).
	NOT_READY,
	## Still switching to the active skill (SkillCard.SWITCH_SEC).
	SWITCHING,
	## This card's own cooldown runs.
	COOLING,
	NO_SUPPLY,
	## Not a cell the side can see, or not one of the side's groups.
	BAD_TARGET,
	## 空降增援: the squads would go over the map's weight cap.
	OVER_WEIGHT,
}

## 線狀砲擊: line length (300 m) and its shells (as 彈幕射擊's, heavier).
const LINE_LENGTH: float = 15.0
const LINE_DELAY_SEC: float = 4.0
const LINE_DAMAGE: float = 100.0
## 緊急撤退: speed +40% (Support.ASSAULT_SPEED) for this long.
const WITHDRAW_BOOST_SEC: float = 10.0
## 空降增援: this many infantry squads, idle.
const AIRBORNE_SQUADS: int = 2
const AIRBORNE_UNIT: StringName = &"infantry"


## SKILL_PICK: slot `slot` becomes the active skill (SideState.pick_skill).
static func pick(sim: Simulation, side: int, slot: int) -> Use:
	var s: SideState = sim.sides[side]
	if slot < 0 or slot >= s.skills.size():
		return Use.NO_SKILL
	if not SkillCard.is_ready(s.skills[slot]):
		return Use.NOT_READY
	if slot != s.active_skill and s.skill_switch > 0:
		return Use.SWITCHING
	s.pick_skill(slot, roundi(SkillCard.SWITCH_SEC * Simulation.TICK_RATE))
	return Use.OK


## Whether `side` could fire its active skill now at `cell` / for `group`.
static func can_use(sim: Simulation, side: int, cell: Vector2i, group: int) -> Use:
	var s: SideState = sim.sides[side]
	var id: StringName = s.active_skill_id()
	if id == &"":
		return Use.NO_SKILL
	if not SkillCard.is_ready(id):
		return Use.NOT_READY
	if s.skill_switch > 0:
		return Use.SWITCHING
	if s.skill_cooldowns[s.active_skill] > 0:
		return Use.COOLING
	if s.supply < SkillCard.cost(id):
		return Use.NO_SUPPLY
	match SkillCard.target(id):
		SkillCard.Target.GROUP:
			var a: Army = sim.armies[side]
			if a == null or not a.valid_group(group):
				return Use.BAD_TARGET
		SkillCard.Target.SEEN_CELL:
			if not sim.map.in_bounds(cell) or not sim.vision.cell_visible(side, cell):
				return Use.BAD_TARGET
	if id == &"airborne_reinforce":
		if airborne_cells(sim, cell).size() < AIRBORNE_SQUADS:
			return Use.BAD_TARGET
		var w: int = UnitType.of(AIRBORNE_UNIT).weight * AIRBORNE_SQUADS
		if sim.committed_weight(side) + w > sim.map.config.weight_cap:
			return Use.OVER_WEIGHT
	return Use.OK


## SKILL_USE: pays, starts the card's cooldown and fires it.
static func use(sim: Simulation, side: int, cell: Vector2i, group: int) -> Use:
	var r: Use = can_use(sim, side, cell, group)
	if r != Use.OK:
		return r
	var s: SideState = sim.sides[side]
	var id: StringName = s.active_skill_id()
	s.supply -= SkillCard.cost(id)
	s.skill_cooldowns[s.active_skill] = roundi(SkillCard.cooldown_sec(id) * Simulation.TICK_RATE)
	sim.stats[side].supply_spent += SkillCard.cost(id)
	match id:
		&"line_barrage":
			_line_barrage(sim, side, cell)
		&"emergency_withdraw":
			_withdraw(sim, side, group)
		&"airborne_reinforce":
			for c: Vector2i in airborne_cells(sim, cell).slice(0, AIRBORNE_SQUADS):
				sim.field_card(AIRBORNE_UNIT, side, c)
	return Use.OK


## 線狀砲擊: like 彈幕射擊 laid across the line from the side's home to
## `cell`, LINE_LENGTH long; a running effect that lands after the delay.
static func _line_barrage(sim: Simulation, side: int, cell: Vector2i) -> void:
	var e: SupportEffect = SupportEffect.new()
	e.card = &"line_barrage"
	e.skill = true
	e.side = side
	e.cell = cell
	e.delay = roundi(LINE_DELAY_SEC * Simulation.TICK_RATE)
	e.at = Vector2(cell) + Vector2(0.5, 0.5)
	e.dir = Support.barrage_dir(sim, side, cell)
	e.half = sim.std_cells(LINE_LENGTH) * 0.5
	sim.effects.append(e)


## 緊急撤退: the group goes on standby (its general then keeps walking
## members out of supply back in), every member is handed back to the
## general and runs faster for a while; those out of supply head for the
## nearest point the side holds, or home, at once.
static func _withdraw(sim: Simulation, side: int, g: int) -> void:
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
