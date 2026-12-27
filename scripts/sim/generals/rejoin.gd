class_name Rejoin
extends RefCounted
## Units the player ordered directly go back to their group by themselves
## (Peanut, 2026-12-27): once what they were told is done and the fighting
## round them is over, or as soon as their group gets a new order. Only for
## sides with Army.auto_rejoin (the player's; the AI hands its own back).
##
## These stay with the player until H, or the group's next order: units told
## to stop or hold (Army.staying), squads put in a house, and whoever carries
## or rides. A job under way (digging, building, a bridge, boarding) and a
## retreat are never cut short.

## Done this long before it goes back.
const AFTER_TICKS: int = 2 * Simulation.TICK_RATE


## Once a second.
static func update(sim: Simulation, army: Army) -> void:
	if not army.auto_rejoin:
		return
	for id: int in army.manual.keys():
		var e: GroupUnit = sim.any_unit(id)
		if e == null or army.staying.has(id) or not _done(sim, e):
			army.done_since.erase(id)
		elif not army.done_since.has(id):
			army.done_since[id] = sim.tick
		elif sim.tick - army.done_since[id] >= AFTER_TICKS:
			army.release(id)


## Group `g` gets a new order: everyone free to go takes part.
static func recall(sim: Simulation, army: Army, g: int) -> void:
	if not army.auto_rejoin or not army.valid_group(g):
		return
	for id: int in army.manual.keys():
		if army.group(id) == g and follows(sim, army, id):
			army.release(id)


## Whether unit `id` would carry out an order its group got now.
static func follows(sim: Simulation, army: Army, id: int) -> bool:
	if army.under_orders(id):
		return true
	var e: GroupUnit = sim.any_unit(id)
	return army.auto_rejoin and e != null and not _at_work(sim, e)


static func _at_work(sim: Simulation, e: GroupUnit) -> bool:
	if e is SimUnit:
		var u: SimUnit = e
		return u.retreating or u.board_id != 0 or u.unload_ticks > 0 or u.work != SimUnit.Work.NONE or not u.works_queue.is_empty()
	if sim.world_orders.retreating(e.id) or sim.squad_works.busy(e.id) or sim.build_queue.busy(e.id):
		return true
	if e is Squad:
		var sq: Squad = e
		return sq.board_target != null or _building(sim, sq)
	return _awaited(sim, e as CombatVehicle)


## Nothing left to do of what the player said, and nobody to fight.
static func _done(sim: Simulation, e: GroupUnit) -> bool:
	if _at_work(sim, e):
		return false
	if e is SimUnit:
		return (e as SimUnit).on_map() and GroupLeader.idle(e as SimUnit)
	if not SquadLeader.idle(e) or e.get(&"in_contact") or sim.world_orders.goal(e.id) != Vector2.INF:
		return false
	return (e as Squad).housed == null if e is Squad else (e as CombatVehicle).passengers == null


## On its way to a blueprint of its side, or at work on one.
static func _building(sim: Simulation, sq: Squad) -> bool:
	if not sq.type.can_dig():
		return false
	var reach: float = ObjectWorks.reach_cells(sim.map)
	var goal: Vector2 = (sq.target if sq.moving or sq.needs_path else sq.anchor) / sim.map.config.meters_per_cell
	for b: SimUnit in sim.units:
		if b.side == sq.side and b.is_blueprint() and b.is_alive() and goal.distance_to(Vision.at_of(b)) <= reach:
			return true
	return false


## A squad is on its way to board `v`.
static func _awaited(sim: Simulation, v: CombatVehicle) -> bool:
	for sq: Squad in sim.squads_of(v.side):
		if sq.board_target == v:
			return true
	return false
