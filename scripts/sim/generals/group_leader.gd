class_name GroupLeader
extends RefCounted
## A general carrying out its group's order (docs/core_redesign.md section 6).
## Part of the simulation: deterministic, and it drives units straight through
## Simulation's lead_* calls, not through commands, so it never counts as the
## player taking a unit over.
##
## The general places its units in a line (armour and infantry in
## front, artillery and recon behind), sends units that drifted off their spot
## back once they have nothing to do, pulls back units low on organization
## until they recover, and on standby walks idle units out of supply back to
## the nearest own point or the HQ. Units the player took over are left alone.
## Once a second it also writes the group's reports (GroupReport).

## 迂迴 needs at least this many cells of room to one side; with less on both
## sides the group attacks the target straight.
const FLANK_MIN_CELLS: float = 2.0

## Carries out group `g`'s new order at once.
static func dispatch(sim: Simulation, army: Army, g: int) -> void:
	var order: GroupOrder = army.orders[g]
	var units: Array[SimUnit] = _active(sim, army, g)
	if order.is_route():
		_go_leg(sim, army, order, units, _centre(units, Vector2(order.target)), 0)
		return
	match order.kind:
		GroupOrder.Kind.STANDBY:
			for u: SimUnit in units:
				sim.lead_stop(u)
		GroupOrder.Kind.ATTACK:
			order.forward = _facing(_centre(units, Vector2(order.target)), Vector2(order.target), sim, army.side)
			_send_all(sim, units, _spots(sim, units, order.target, order.forward, GeneralRules.LINE_SPACING_M), true, true)
		GroupOrder.Kind.DEFEND, GroupOrder.Kind.SCREEN:
			order.forward = order.line_forward(_facing(Vector2(order.target), sim.home_centre(1 - army.side), sim, army.side))
			_send_all(sim, units, _spots(sim, units, order.target, order.forward, _spacing(order.kind)), true, false)
		GroupOrder.Kind.FLANK:
			var from: Vector2 = _centre(units, Vector2(order.target))
			order.waypoint = flank_waypoint(sim, army.side, from, order.target)
			order.turned = false
			order.forward = _facing(from, Vector2(order.waypoint), sim, army.side)
			_send_all(sim, units, _spots(sim, units, order.waypoint, order.forward, GeneralRules.LINE_SPACING_M), false, true)


## Sends the units on to point `leg` of the arrow drawn for the group.
static func _go_leg(sim: Simulation, army: Army, order: GroupOrder, units: Array[SimUnit], from: Vector2, leg: int) -> void:
	order.leg = leg
	order.turned = order.on_last_leg()
	order.forward = _facing(from, Vector2(order.goal()), sim, army.side)
	_send_all(sim, units, _spots(sim, units, order.goal(), order.forward, GeneralRules.LINE_SPACING_M), _shoots(order), true)


static func _shoots(order: GroupOrder) -> bool:
	return order.kind == GroupOrder.Kind.ATTACK or order.on_last_leg()


## On a drawn arrow. The squads and vehicles set the pace (SquadLeader);
## a group without any goes on once most of it is at this point.
static func _follow(sim: Simulation, army: Army, g: int, units: Array[SimUnit], arrive: float) -> void:
	var order: GroupOrder = army.orders[g]
	var spots: Dictionary[int, Vector2i] = _spots(sim, units, order.goal(), order.forward, GeneralRules.LINE_SPACING_M)
	if not order.on_last_leg() and not units.is_empty() and sim.world_members(army.side, g).is_empty():
		var there: int = 0
		var all_idle: bool = true
		for u: SimUnit in units:
			if _at(u, spots[u.id], arrive):
				there += 1
			all_idle = all_idle and idle(u)
		if there >= GeneralRules.FLANK_ARRIVED_SHARE * units.size() or all_idle:
			_go_leg(sim, army, order, units, Vector2(order.goal()), order.leg + 1)
			return
	_regroup(sim, units, spots, arrive, _shoots(order))


## Once a second for every group: fall-backs, stragglers, digging in, the
## flank's turn, standby supply, and reports.
static func think(sim: Simulation, army: Army) -> void:
	for g: int in army.group_count():
		_lead(sim, army, g)
		_report(sim, army, g)


static func _lead(sim: Simulation, army: Army, g: int) -> void:
	var order: GroupOrder = army.orders[g]
	var units: Array[SimUnit] = []
	for u: SimUnit in _controlled(sim, army, g):
		if not _fall_back(sim, army, u):
			units.append(u)
	var arrive: float = _cells(sim, GeneralRules.ARRIVE_M)
	if order.is_route():
		_follow(sim, army, g, units, arrive)
		return
	match order.kind:
		GroupOrder.Kind.STANDBY:
			for u: SimUnit in units:
				if idle(u) and not sim.unit_supplied(u):
					sim.lead_move(u, nearest_supply(sim, u), false)
		GroupOrder.Kind.ATTACK:
			_regroup(sim, units, _spots(sim, units, order.target, order.forward, GeneralRules.LINE_SPACING_M), arrive, true)
		GroupOrder.Kind.DEFEND, GroupOrder.Kind.SCREEN:
			var spots: Dictionary[int, Vector2i] = _spots(sim, units, order.target, order.forward, _spacing(order.kind))
			_regroup(sim, units, spots, arrive, true)
			if order.kind == GroupOrder.Kind.DEFEND:
				for u: SimUnit in units:
					if idle(u) and _at(u, spots[u.id], arrive) and u.type.can_hold() and u.hold == SimUnit.Hold.NONE:
						sim.lead_hold(u)
		GroupOrder.Kind.FLANK:
			if order.turned:
				_regroup(sim, units, _spots(sim, units, order.target, order.forward, GeneralRules.LINE_SPACING_M), arrive, true)
				return
			var spots: Dictionary[int, Vector2i] = _spots(sim, units, order.waypoint, order.forward, GeneralRules.LINE_SPACING_M)
			var there: int = 0
			var all_idle: bool = true
			for u: SimUnit in units:
				if _at(u, spots[u.id], arrive):
					there += 1
				all_idle = all_idle and idle(u)
			if not units.is_empty() and (there >= GeneralRules.FLANK_ARRIVED_SHARE * units.size() or all_idle):
				order.turned = true
				order.forward = _facing(Vector2(order.waypoint), Vector2(order.target), sim, army.side)
				_send_all(sim, units, _spots(sim, units, order.target, order.forward, GeneralRules.LINE_SPACING_M), true, true)
			else:
				_regroup(sim, units, spots, arrive, false)


## Pulls `u` back while its organization is low; true while it is falling
## back (the general gives it nothing else).
static func _fall_back(sim: Simulation, army: Army, u: SimUnit) -> bool:
	if army.falling_back.has(u.id):
		if u.org >= u.max_org() * GeneralRules.REJOIN_ORG:
			army.falling_back.erase(u.id)
			return false
		return true
	if u.org >= u.max_org() * GeneralRules.FALLBACK_ORG:
		return false
	army.falling_back[u.id] = true
	var at: Vector2 = Vector2(u.pos) / Simulation.SUBCELL
	var home: Vector2 = sim.home_centre(u.side)
	var back: Vector2 = at
	if home != at:
		back = at + (home - at).normalized() * minf(_cells(sim, GeneralRules.FALLBACK_M), at.distance_to(home))
	sim.lead_move(u, _passable_near(sim, Vector2i(back.round()), u.type.vehicle, {}), false)
	return true


## Group members the general leads: not taken over, on the map, not routing
## or retreating.
static func _controlled(sim: Simulation, army: Army, g: int) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in sim.group_members(army.side, g):
		if army.under_orders(u.id) and u.on_map() and not u.routing and not u.retreating:
			out.append(u)
	return out


## Controlled members not falling back.
static func _active(sim: Simulation, army: Army, g: int) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in _controlled(sim, army, g):
		if not army.falling_back.has(u.id):
			out.append(u)
	return out


## Nothing to do: not moving, no queued or forced orders, not digging in or
## out, not working, boarding or unloading.
static func idle(u: SimUnit) -> bool:
	return (not u.is_moving() and u.waypoints.is_empty() and not u.forced_target
		and u.hold != SimUnit.Hold.ENTERING and u.hold != SimUnit.Hold.LEAVING
		and u.work == SimUnit.Work.NONE and u.works_queue.is_empty() and u.board_id == 0
		and u.unload_ticks == 0 and u.pending_dest == Vector2i(-1, -1))


static func _send_all(sim: Simulation, units: Array[SimUnit], spots: Dictionary[int, Vector2i], attack: bool, together: bool) -> void:
	for u: SimUnit in units:
		sim.lead_move(u, spots[u.id], attack)
	if together:
		sim.lead_together(units)


## Sends idle units that are off their spot back to it.
static func _regroup(sim: Simulation, units: Array[SimUnit], spots: Dictionary[int, Vector2i], arrive: float, attack: bool) -> void:
	for u: SimUnit in units:
		if idle(u) and not _at(u, spots[u.id], arrive):
			sim.lead_move(u, spots[u.id], attack)


static func _at(u: SimUnit, cell: Vector2i, arrive: float) -> bool:
	return (Vector2(u.pos) / Simulation.SUBCELL).distance_to(Vector2(cell) + Vector2(0.5, 0.5)) <= arrive


static func _spacing(kind: GroupOrder.Kind) -> float:
	return GeneralRules.SCREEN_SPACING_M if kind == GroupOrder.Kind.SCREEN else GeneralRules.LINE_SPACING_M


static func _cells(sim: Simulation, meters: float) -> float:
	return MapScale.meters_to_cells(meters, sim.map.config.meters_per_cell)


static func _centre(units: Array[SimUnit], fallback: Vector2) -> Vector2:
	if units.is_empty():
		return fallback
	var sum: Vector2 = Vector2.ZERO
	for u: SimUnit in units:
		sum += Vector2(u.pos) / Simulation.SUBCELL
	return sum / units.size()


## Unit direction from `from` to `to`; towards the enemy HQ when they meet.
static func _facing(from: Vector2, to: Vector2, sim: Simulation, side: int) -> Vector2:
	var d: Vector2 = to - from
	if d.length() < 0.01:
		d = sim.home_centre(1 - side) - sim.home_centre(side)
	return d.normalized() if d.length() >= 0.01 else Vector2.RIGHT


## Rear rank: artillery, recon and whatever has no gun.
static func is_rear(type: UnitType) -> bool:
	if type.weapon == null:
		return true
	var r: FormationBonus.Role = FormationBonus.role_of(type)
	return r == FormationBonus.Role.ARTILLERY or r == FormationBonus.Role.RECON


## Each unit's spot in a line through `centre` facing `forward`: the front
## rank on the line, the rear rank REAR_RANK_M behind, each rank ordered
## left to right the way the units already stand so they do not cross.
static func _spots(sim: Simulation, units: Array[SimUnit], centre: Vector2i, forward: Vector2, spacing_m: float) -> Dictionary[int, Vector2i]:
	var right: Vector2 = Vector2(-forward.y, forward.x)
	var front: Array[SimUnit] = []
	var rear: Array[SimUnit] = []
	for u: SimUnit in units:
		(rear if is_rear(u.type) else front).append(u)
	var out: Dictionary[int, Vector2i] = {}
	var taken: Dictionary = {}
	var gap: float = _cells(sim, spacing_m)
	var c: Vector2 = Vector2(centre)
	_place_rank(sim, front, c, right, gap, out, taken)
	_place_rank(sim, rear, c - forward * _cells(sim, GeneralRules.REAR_RANK_M), right, gap, out, taken)
	return out


static func _place_rank(sim: Simulation, rank: Array[SimUnit], centre: Vector2, right: Vector2, gap: float,
		out: Dictionary[int, Vector2i], taken: Dictionary) -> void:
	rank.sort_custom(func(a: SimUnit, b: SimUnit) -> bool:
		var da: float = Vector2(a.pos).dot(right)
		var db: float = Vector2(b.pos).dot(right)
		return da < db or (da == db and a.id < b.id))
	var n: int = rank.size()
	for i: int in n:
		var u: SimUnit = rank[i]
		var p: Vector2 = centre + right * gap * (i - (n - 1) * 0.5)
		var want: Vector2i = Vector2i(p.round()).clamp(Vector2i.ZERO, Vector2i(sim.map.width - 1, sim.map.height - 1))
		out[u.id] = _passable_near(sim, want, u.type.vehicle, taken)
		taken[out[u.id]] = true


## The nearest cell to `want` the unit can stand on that no other spot took.
static func _passable_near(sim: Simulation, want: Vector2i, vehicle: bool, taken: Dictionary) -> Vector2i:
	for off: Vector2i in Simulation.slot_offsets(24):
		var c: Vector2i = want + off
		if sim.map.in_bounds(c) and not taken.has(c) and Movement.passable(sim.map, c, vehicle):
			return c
	return want


## 迂迴's waypoint: up to FLANK_OFFSET_M to one side of `target`, square to
## the line from `from`, stopping short of the map edge and of water or
## other ground infantry cannot cross on the way out from `target` (so the
## group does not swing round a river or off the map). The side that reaches
## out at least FLANK_MIN_SHARE of the offset, then the one with fewer
## enemies the side can see near it, then the nearer one, then the
## right-hand one; `target` itself when neither side has room.
static func flank_waypoint(sim: Simulation, side: int, from: Vector2, target: Vector2i) -> Vector2i:
	var t: Vector2 = Vector2(target)
	var fwd: Vector2 = _facing(from, t, sim, side)
	var right: Vector2 = Vector2(-fwd.y, fwd.x)
	var off: float = _cells(sim, GeneralRules.FLANK_OFFSET_M)
	var best: Vector2i = target
	var best_key: Vector3 = Vector3(INF, INF, INF)
	for s: float in [1.0, -1.0]:
		var cell: Vector2i = _flank_reach(sim, t, right * s, off)
		var reach: float = Vector2(cell).distance_to(t)
		if reach < FLANK_MIN_CELLS:
			continue
		var short: float = 0.0 if reach >= off * GeneralRules.FLANK_MIN_SHARE else 1.0
		var key: Vector3 = Vector3(short, _enemies_near(sim, side, Vector2(cell), off), Vector2(cell).distance_to(from))
		if key < best_key:
			best = cell
			best_key = key
	return best


## Furthest cell from `t` along `dir`, at most `off` cells out, with every
## cell on the way on the map and passable on foot.
static func _flank_reach(sim: Simulation, t: Vector2, dir: Vector2, off: float) -> Vector2i:
	var last: Vector2i = Vector2i(t.round())
	for k: int in range(1, floori(off) + 1):
		var c: Vector2i = Vector2i((t + dir * k).round())
		if not Movement.passable(sim.map, c, false):
			break
		last = c
	return last


static func _enemies_near(sim: Simulation, side: int, at: Vector2, r: float) -> int:
	var n: int = 0
	for e: SimUnit in sim.units:
		if e.side != side and e.is_alive() and e.on_map() and not e.type.structure and sim.vision.sees(side, e) \
				and (Vector2(e.pos) / Simulation.SUBCELL).distance_to(at) <= r:
			n += 1
	return n


## Centre of the nearest point `u`'s side holds, or its home.
static func nearest_supply(sim: Simulation, u: SimUnit) -> Vector2i:
	var at: Vector2 = Vector2(u.pos) / Simulation.SUBCELL
	var best: Vector2 = sim.home_centre(u.side)
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == u.side and at.distance_to(sim.map.pois[i].center) < at.distance_to(best):
			best = sim.map.pois[i].center
	return _passable_near(sim, Vector2i(best.floor()), u.type.vehicle, {})


# --- Reports ----------------------------------------------------------------

## Contact, pinned down and supply cut, each when it starts (and not again for
## the same group within REPORT_COOLDOWN_SEC). Counts every member, taken
## over or not.
static func _report(sim: Simulation, army: Army, g: int) -> void:
	var members: Array[SimUnit] = []
	for u: SimUnit in sim.group_members(army.side, g):
		if u.on_map():
			members.append(u)
	var held: Array[bool] = [false, false, false]
	if not members.is_empty():
		held[GroupReport.Kind.CONTACT] = _in_contact(sim, army.side, members)
		var pinned: int = 0
		var cut: int = 0
		for u: SimUnit in members:
			if u.routing or u.is_suppressed():
				pinned += 1
			if not sim.unit_supplied(u):
				cut += 1
		held[GroupReport.Kind.PINNED] = pinned >= GeneralRules.PINNED_SHARE * members.size()
		held[GroupReport.Kind.SUPPLY_CUT] = cut >= GeneralRules.CUT_SHARE * members.size()
	army.note_reports(g, held, sim.tick, _centre(members, Vector2.ZERO))


## Shot at since the last check, or an enemy the side sees within CONTACT_M.
static func _in_contact(sim: Simulation, side: int, members: Array[SimUnit]) -> bool:
	for u: SimUnit in members:
		if u.attacked_tick >= 0 and u.attacked_tick > sim.tick - GeneralRules.LEADER_TICKS:
			return true
	var r: float = _cells(sim, GeneralRules.CONTACT_M)
	for e: SimUnit in sim.units:
		if e.side == side or not e.is_alive() or not e.on_map() or e.type.structure or not sim.vision.sees(side, e):
			continue
		var at: Vector2 = Vector2(e.pos) / Simulation.SUBCELL
		for u: SimUnit in members:
			if (Vector2(u.pos) / Simulation.SUBCELL).distance_to(at) <= r:
				return true
	return false
