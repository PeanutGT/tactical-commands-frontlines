class_name SquadLeader
extends RefCounted
## A general leading its group's squads and single vehicles in the soldier
## world (docs/core_redesign.md sections 6 and 10). GroupLeader does the same
## for the older card units; the orders, plans and reports live in Army for
## both.
##
## The general sets every squad and vehicle it leads a spot in a line through
## the target (armour and infantry in front, recon and artillery
## GROUP_REAR_RANK_M behind), squads side by side GROUP_LINE_SPACING_M apart
## (掩護 wider), each ordered left to right the way they already stand so
## nobody crosses. Squads attack in a wedge, defend and screen in a line,
## flank in a column and turn to a wedge for the attack; on 防守 they go
## prone once in place. Once a second it sends idle ones that drifted off
## their spot back, faces the ones in place towards the enemy, pulls shaken
## squads back to recover, and writes the group's reports. Squads and
## vehicles the player took over are left alone.
##
## Deterministic: everything comes from the world's state and the order.

## Cells around a wanted spot, nearest first (worked out once).
static var _offsets: Array[Vector2i] = []


## Carries out group `g`'s new order at once.
static func dispatch(world: SoldierWorld, army: Army, g: int) -> void:
	var order: GroupOrder = army.orders[g]
	var elems: Array[GroupUnit] = _active(world, army, g, world.group_units())
	var target: Vector2 = _cell_m(world, order.target)
	if order.is_route():
		_go_leg(world, army, order, elems, _centre(elems, target), 0)
		return
	match order.kind:
		GroupOrder.Kind.STANDBY:
			for e: GroupUnit in elems:
				world.order_halt(e)
				_shape(e, Squad.Shape.WEDGE, Squad.Posture.AUTO)
		GroupOrder.Kind.ATTACK:
			order.forward = _facing(world, army.side, _centre(elems, target), target)
			_send_all(world, elems, _spots(world, elems, target, order.forward, SoldierRules.GROUP_LINE_SPACING_M), Squad.Shape.WEDGE)
		GroupOrder.Kind.DEFEND, GroupOrder.Kind.SCREEN:
			order.forward = order.line_forward(_facing(world, army.side, target, world.home_m(1 - army.side)))
			_send_all(world, elems, _held_spots(world, elems, order, target), Squad.Shape.LINE)
		GroupOrder.Kind.FLANK:
			var from: Vector2 = _centre(elems, target)
			var way: Vector2 = flank_waypoint(world, army.side, from, target)
			order.waypoint = world.map.cell_of_m(way)
			order.turned = false
			order.forward = _facing(world, army.side, from, way)
			_send_all(world, elems, _spots(world, elems, _cell_m(world, order.waypoint), order.forward,
				SoldierRules.GROUP_LINE_SPACING_M), Squad.Shape.COLUMN)


## Sends the group on to point `leg` of the arrow drawn for it: a column on
## the way round of a 迂迴, a wedge everywhere else.
static func _go_leg(world: SoldierWorld, army: Army, order: GroupOrder, elems: Array[GroupUnit], from: Vector2, leg: int) -> void:
	order.leg = leg
	order.turned = order.on_last_leg()
	var to: Vector2 = _cell_m(world, order.goal())
	order.forward = _facing(world, army.side, from, to)
	_send_all(world, elems, _spots(world, elems, to, order.forward, SoldierRules.GROUP_LINE_SPACING_M), _leg_shape(order))


static func _leg_shape(order: GroupOrder) -> Squad.Shape:
	return Squad.Shape.COLUMN if order.kind == GroupOrder.Kind.FLANK and not order.on_last_leg() else Squad.Shape.WEDGE


## On a drawn arrow: on to the next point once most of the group is near this one.
static func _follow(world: SoldierWorld, army: Army, order: GroupOrder, elems: Array[GroupUnit]) -> void:
	var at: Vector2 = _cell_m(world, order.goal())
	var spots: Dictionary[int, Vector2] = _spots(world, elems, at, order.forward, SoldierRules.GROUP_LINE_SPACING_M)
	if not order.on_last_leg():
		var near: int = 0
		var all_idle: bool = true
		for e: GroupUnit in elems:
			if pos_of(e).distance_to(spots[e.id]) <= SoldierRules.GROUP_LINE_SPACING_M:
				near += 1
			all_idle = all_idle and idle(e)
		if near >= GeneralRules.FLANK_ARRIVED_SHARE * elems.size() or all_idle:
			_go_leg(world, army, order, elems, at, order.leg + 1)
			return
	_regroup(world, elems, spots, order.forward, _leg_shape(order), false)


## Spots for 防守 and 掩護: along the line drawn, or round the target.
static func _held_spots(world: SoldierWorld, elems: Array[GroupUnit], order: GroupOrder, target: Vector2) -> Dictionary[int, Vector2]:
	if not order.is_drawn_line():
		return _spots(world, elems, target, order.forward, _spacing(order.kind))
	var out: Dictionary[int, Vector2] = {}
	var taken: Dictionary = {}
	var shares: Dictionary[int, float] = _shares(elems, order)
	for e: GroupUnit in elems:
		var at: Vector2 = order.along(shares[e.id]) * world.map.config.meters_per_cell
		if GroupLeader.is_rear(e.type):
			at -= order.normal_at(shares[e.id], order.forward) * SoldierRules.GROUP_REAR_RANK_M
		out[e.id] = _spot_near(world, at, e is CombatVehicle, taken)
	return out


## How far along the drawn line each of `elems` stands (0..1): each rank
## spread from end to end, in the order they already stand.
static func _shares(elems: Array[GroupUnit], order: GroupOrder) -> Dictionary[int, float]:
	var way: Vector2 = Vector2(order.path.back() - order.path[0])
	var out: Dictionary[int, float] = {}
	for rear: bool in [false, true]:
		var rank: Array[GroupUnit] = []
		for e: GroupUnit in elems:
			if GroupLeader.is_rear(e.type) == rear:
				rank.append(e)
		rank.sort_custom(func(a: GroupUnit, b: GroupUnit) -> bool:
			var da: float = pos_of(a).dot(way)
			var db: float = pos_of(b).dot(way)
			return da < db or (da == db and a.id < b.id))
		for i: int in rank.size():
			out[rank[i].id] = 0.5 if rank.size() == 1 else float(i) / (rank.size() - 1)
	return out


## Once a second for every group of `army`: fall-backs, stragglers, digging
## in, the flank's turn, and reports.
static func think(world: SoldierWorld, army: Army) -> void:
	var units: Array[GroupUnit] = world.group_units()
	for g: int in army.group_count():
		var members: Array[GroupUnit] = army.members(g, units)
		# In a match the card units' leader reports for groups with none here.
		if world.hosted and members.is_empty():
			continue
		_lead(world, army, g, members)
		_report(world, army, g, members)


static func _lead(world: SoldierWorld, army: Army, g: int, members: Array[GroupUnit]) -> void:
	var order: GroupOrder = army.orders[g]
	var elems: Array[GroupUnit] = []
	for e: GroupUnit in _controlled(army, members):
		if e is CombatVehicle and world.tick < (e as CombatVehicle).hide_until:
			continue
		if not _fall_back(world, army, e):
			elems.append(e)
	_fight(world, army.side, order, elems)
	if order.kind == GroupOrder.Kind.STANDBY or elems.is_empty():
		return
	if order.is_route():
		_follow(world, army, order, elems)
		return
	var target: Vector2 = _cell_m(world, order.target)
	match order.kind:
		GroupOrder.Kind.ATTACK:
			_regroup(world, elems, _spots(world, elems, target, order.forward, SoldierRules.GROUP_LINE_SPACING_M),
				order.forward, Squad.Shape.WEDGE, false)
		GroupOrder.Kind.DEFEND, GroupOrder.Kind.SCREEN:
			var faces: Dictionary[int, Vector2] = {}
			if order.is_drawn_line():
				var shares: Dictionary[int, float] = _shares(elems, order)
				for id: int in shares:
					faces[id] = order.normal_at(shares[id], order.forward)
			var held: Dictionary[int, Vector2] = _held_spots(world, elems, order, target)
			if world.tactics[army.side] and order.kind == GroupOrder.Kind.DEFEND:
				elems = Garrison.man_houses(world, order, elems, held)
				Tactics.dig_in_spots(world, order, elems, held, faces)
			_regroup(world, elems, held,
				order.forward, Squad.Shape.LINE, order.kind == GroupOrder.Kind.DEFEND, faces)
		GroupOrder.Kind.FLANK:
			if order.turned:
				_regroup(world, elems, _spots(world, elems, target, order.forward, SoldierRules.GROUP_LINE_SPACING_M),
					order.forward, Squad.Shape.WEDGE, false)
				return
			var way: Vector2 = _cell_m(world, order.waypoint)
			var spots: Dictionary[int, Vector2] = _spots(world, elems, way, order.forward, SoldierRules.GROUP_LINE_SPACING_M)
			var there: int = 0
			var all_idle: bool = true
			for e: GroupUnit in elems:
				if _at(e, spots[e.id]):
					there += 1
				all_idle = all_idle and idle(e)
			if there >= GeneralRules.FLANK_ARRIVED_SHARE * elems.size() or all_idle:
				order.turned = true
				order.forward = _facing(world, army.side, way, target)
				_send_all(world, elems, _spots(world, elems, target, order.forward, SoldierRules.GROUP_LINE_SPACING_M), Squad.Shape.WEDGE)
			else:
				_regroup(world, elems, spots, order.forward, Squad.Shape.COLUMN, false)


## Fire and movement between the squads and vehicles of a group attacking;
## on any other order nobody waits.
static func _fight(world: SoldierWorld, side: int, order: GroupOrder, elems: Array[GroupUnit]) -> void:
	var attacking: bool = order.kind == GroupOrder.Kind.ATTACK or (order.kind == GroupOrder.Kind.FLANK and order.turned)
	if not world.tactics[side] or not attacking:
		Tactics.release(elems)
		return
	Tactics.lead_attack(world, order, elems)
	var squads: Array[Squad] = []
	for e: GroupUnit in elems:
		if e is Squad:
			squads.append(e as Squad)
	for e: GroupUnit in elems:
		if e is CombatVehicle:
			Tactics.lead_vehicle(world, e as CombatVehicle, squads)


## Pulls a shaken squad back towards home; true while it is falling back
## (the general gives it nothing else). It rejoins once it has stopped and
## its morale is back up. Vehicles never fall back.
static func _fall_back(world: SoldierWorld, army: Army, e: GroupUnit) -> bool:
	if not (e is Squad):
		return false
	var sq: Squad = e
	var morale: float = average_morale(sq)
	if army.falling_back.has(sq.id):
		if idle(sq) and morale >= SoldierRules.GROUP_REJOIN_MORALE:
			army.falling_back.erase(sq.id)
			return false
		return true
	if morale >= SoldierRules.GROUP_FALLBACK_MORALE:
		return false
	if world.tactics[sq.side] and Tactics.holds_on(world, sq):
		return false
	army.falling_back[sq.id] = true
	var home: Vector2 = world.home_m(sq.side)
	var back: Vector2 = sq.anchor
	if home != back:
		back += (home - back).normalized() * minf(GeneralRules.FALLBACK_M, back.distance_to(home))
	_shape(sq, Squad.Shape.COLUMN, Squad.Posture.AUTO)
	world.order_move(sq, _spot_near(world, back, false, {}))
	return true


## Average morale of the squad's standing soldiers (full when none stand).
static func average_morale(sq: Squad) -> float:
	var sum: float = 0.0
	var n: int = 0
	for s: Soldier in sq.soldiers:
		if s.is_ok():
			sum += s.morale
			n += 1
	return sum / n if n > 0 else SoldierRules.MORALE_START


## Of `members`, the ones the general leads: not taken over, not riding.
static func _controlled(army: Army, members: Array[GroupUnit]) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	for e: GroupUnit in members:
		if army.under_general(e.id) and not (e is Squad and (e as Squad).riding != null):
			out.append(e)
	return out


## Controlled members of group `g` not falling back.
static func _active(world: SoldierWorld, army: Army, g: int, units: Array[GroupUnit]) -> Array[GroupUnit]:
	var out: Array[GroupUnit] = []
	for e: GroupUnit in _controlled(army, army.members(g, units)):
		if not army.falling_back.has(e.id):
			out.append(e)
	return out


## Nothing to do: not walking, not waiting for a path, not boarding.
static func idle(e: GroupUnit) -> bool:
	if e is Squad:
		var sq: Squad = e
		return not sq.moving and not sq.needs_path and sq.board_target == null and sq.house_target == null and sq.riding == null \
			and sq.digging_for == null
	var v: CombatVehicle = e
	return not v.moving and not v.needs_path


## Where a squad's formation stands, or the vehicle.
static func pos_of(e: GroupUnit) -> Vector2:
	return (e as Squad).anchor if e is Squad else (e as CombatVehicle).ground_pos()


static func _send(world: SoldierWorld, e: GroupUnit, to: Vector2) -> void:
	if e is Squad:
		world.order_move(e as Squad, to)
	else:
		world.order_vehicle_move(e as CombatVehicle, to)


static func _shape(e: GroupUnit, shape: Squad.Shape, posture: Squad.Posture) -> void:
	if e is Squad:
		var sq: Squad = e
		if sq.formation != shape:
			sq.set_formation(shape)
		sq.posture = posture


static func _send_all(world: SoldierWorld, elems: Array[GroupUnit], spots: Dictionary[int, Vector2], shape: Squad.Shape) -> void:
	for e: GroupUnit in elems:
		_shape(e, shape, Squad.Posture.AUTO)
		_send(world, e, spots[e.id])


## Sends idle members that are off their spot back to it; the ones in place
## face `forward` (or their own way in `faces`), and on 防守 (`dig_in`) go prone.
static func _regroup(world: SoldierWorld, elems: Array[GroupUnit], spots: Dictionary[int, Vector2], forward: Vector2,
		shape: Squad.Shape, dig_in: bool, faces: Dictionary[int, Vector2] = {}) -> void:
	for e: GroupUnit in elems:
		if not idle(e):
			continue
		if dig_in and world.tactics[e.side] and e is Squad and Tactics.holds_on(world, e as Squad):
			continue
		if not _at(e, spots[e.id]):
			_shape(e, shape, Squad.Posture.AUTO)
			_send(world, e, spots[e.id])
		elif e is Squad:
			var sq: Squad = e
			sq.facing = faces.get(sq.id, forward)
			if sq.formation != shape:
				sq.set_formation(shape)
			if dig_in:
				sq.posture = Squad.Posture.PRONE


## In place: on its spot, or on the one next to it that it was given because
## a friend had that one.
static func _at(e: GroupUnit, spot: Vector2) -> bool:
	if pos_of(e).distance_to(spot) <= SoldierRules.GROUP_ARRIVE_M:
		return true
	return e.has_spot and e.goal.distance_to(spot) < 1.0 and pos_of(e).distance_to(e.get(&"target")) <= SoldierRules.GROUP_ARRIVE_M


static func _spacing(kind: GroupOrder.Kind) -> float:
	return SoldierRules.GROUP_SCREEN_SPACING_M if kind == GroupOrder.Kind.SCREEN else SoldierRules.GROUP_LINE_SPACING_M


static func _cell_m(world: SoldierWorld, cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * world.map.config.meters_per_cell


static func _centre(elems: Array[GroupUnit], fallback: Vector2) -> Vector2:
	if elems.is_empty():
		return fallback
	var sum: Vector2 = Vector2.ZERO
	for e: GroupUnit in elems:
		sum += pos_of(e)
	return sum / elems.size()


## Unit direction from `from` to `to`; towards the enemy's home when they meet.
static func _facing(world: SoldierWorld, side: int, from: Vector2, to: Vector2) -> Vector2:
	var d: Vector2 = to - from
	if d.length() < 0.01:
		d = world.home_m(1 - side) - world.home_m(side)
	return d.normalized() if d.length() >= 0.01 else Vector2.RIGHT


## Each member's spot in a line through `centre` facing `forward`.
static func _spots(world: SoldierWorld, elems: Array[GroupUnit], centre: Vector2, forward: Vector2,
		spacing: float) -> Dictionary[int, Vector2]:
	var right: Vector2 = Vector2(-forward.y, forward.x)
	var front: Array[GroupUnit] = []
	var rear: Array[GroupUnit] = []
	for e: GroupUnit in elems:
		(rear if GroupLeader.is_rear(e.type) else front).append(e)
	var out: Dictionary[int, Vector2] = {}
	var taken: Dictionary = {}
	_place_rank(world, front, centre, right, spacing, out, taken)
	_place_rank(world, rear, centre - forward * SoldierRules.GROUP_REAR_RANK_M, right, spacing, out, taken)
	return out


static func _place_rank(world: SoldierWorld, rank: Array[GroupUnit], centre: Vector2, right: Vector2, gap: float,
		out: Dictionary[int, Vector2], taken: Dictionary) -> void:
	rank.sort_custom(func(a: GroupUnit, b: GroupUnit) -> bool:
		var da: float = pos_of(a).dot(right)
		var db: float = pos_of(b).dot(right)
		return da < db or (da == db and a.id < b.id))
	var n: int = rank.size()
	for i: int in n:
		var e: GroupUnit = rank[i]
		out[e.id] = _spot_near(world, centre + right * gap * (i - (n - 1) * 0.5), e is CombatVehicle, taken)


## `want` when it can stand there and no other spot took its cell; otherwise
## the centre of the nearest such cell.
static func _spot_near(world: SoldierWorld, want: Vector2, vehicle: bool, taken: Dictionary) -> Vector2:
	var map: GameMap = world.map
	var mpc: float = map.config.meters_per_cell
	var size_m: Vector2 = Vector2(map.width, map.height) * mpc
	want = want.clamp(Vector2(1, 1), size_m - Vector2(1, 1))
	var c: Vector2i = map.cell_of_m(want)
	if not taken.has(c) and Movement.passable(map, c, vehicle):
		taken[c] = true
		return want
	if _offsets.is_empty():
		_offsets = Simulation.slot_offsets(24)
	for off: Vector2i in _offsets:
		var n: Vector2i = c + off
		if map.in_bounds(n) and not taken.has(n) and Movement.passable(map, n, vehicle):
			taken[n] = true
			return (Vector2(n) + Vector2(0.5, 0.5)) * mpc
	return want


## 迂迴's waypoint: FLANK_OFFSET_M to one side of `target`, square to the
## line from `from`: the side with fewer enemy squads and vehicles near it,
## then the nearer one, then the right-hand one. (The soldier world has no
## fog yet, so the general counts every enemy.)
static func flank_waypoint(world: SoldierWorld, side: int, from: Vector2, target: Vector2) -> Vector2:
	var fwd: Vector2 = _facing(world, side, from, target)
	var right: Vector2 = Vector2(-fwd.y, fwd.x)
	var off: float = GeneralRules.FLANK_OFFSET_M
	var best: Vector2 = target
	var best_key: Vector2 = Vector2(INF, INF)
	for s: float in [1.0, -1.0]:
		var p: Vector2 = _spot_near(world, target + right * off * s, false, {})
		var key: Vector2 = Vector2(_enemies_near(world, side, p, off), p.distance_to(from))
		if key.x < best_key.x or (key.x == best_key.x and key.y < best_key.y):
			best = p
			best_key = key
	return best


static func _enemies_near(world: SoldierWorld, side: int, at: Vector2, r: float) -> int:
	var n: int = 0
	for e: GroupUnit in world.group_units():
		if e.side != side and e.is_alive() and pos_of(e).distance_to(at) <= r:
			n += 1
	return n


# --- Reports ----------------------------------------------------------------

## Contact (a member sees and can hit an enemy) and pinned down (at least
## PINNED_SHARE of the members pinned). Counts every member, taken over or
## not. The soldier world has no supply yet, so no 補給中斷 here.
static func _report(world: SoldierWorld, army: Army, g: int, members: Array[GroupUnit]) -> void:
	var held: Array[bool] = [false, false, false]
	if not members.is_empty():
		var pinned: int = 0
		for e: GroupUnit in members:
			if e.get(&"in_contact"):
				held[GroupReport.Kind.CONTACT] = true
			if e is Squad and is_pinned(e as Squad):
				pinned += 1
		held[GroupReport.Kind.PINNED] = pinned >= GeneralRules.PINNED_SHARE * members.size()
	var mpc: float = world.map.config.meters_per_cell
	army.note_reports(g, held, world.tick, _centre(members, Vector2.ZERO) / mpc)


## At least GROUP_PINNED_SOLDIERS of the standing soldiers are down from
## suppression or broken.
static func is_pinned(sq: Squad) -> bool:
	var down: int = 0
	var n: int = 0
	for s: Soldier in sq.soldiers:
		if not s.is_ok() or s.mounted:
			continue
		n += 1
		if s.suppression >= SoldierRules.PRONE_AT or s.morale < SoldierRules.MORALE_BREAK:
			down += 1
	return n > 0 and down >= SoldierRules.GROUP_PINNED_SOLDIERS * n
