class_name Traffic
extends RefCounted
## Keeps friends out of each other's way in the SoldierWorld: a spot of its
## own for everyone sent to the same place, vehicles that steer round parked
## and oncoming ones, queue behind the one ahead and stay clear of house
## walls, and parked ones that make way. A vehicle that still gets nowhere for
## STUCK_SEC slips through the others until it is clear, so no jam lasts.
##
## Static and deterministic: everything comes from the world's state, worked
## out for all vehicles together every SoldierRules.VEHICLE_PUSH_TICKS ticks
## (Traffic.update) in order of their x position.

## Half the length and width in metres of each vehicle as drawn (UnitModels at
## Soldiers3D.CAR_SCALE), so what looks like touching is touching.
const HALF_SIZE: Dictionary[StringName, Vector2] = {
	&"scout_car": Vector2(10.4, 5.3), &"apc": Vector2(15.2, 6.6), &"tank": Vector2(15.0, 8.1),
	&"spg": Vector2(15.0, 7.7), &"aa_vehicle": Vector2(13.6, 7.2), &"ifv": Vector2(14.1, 7.2),
	&"heavy_tank": Vector2(16.7, 9.2), &"mrl": Vector2(16.0, 6.4), &"light_tank": Vector2(11.9, 6.3),
	&"tank_destroyer": Vector2(14.5, 7.4), &"mortar": Vector2(11.9, 6.8), &"breakthrough_tank": Vector2(18.9, 10.5),
}
## Spots handed out to those sent to one place: side by side and one behind
## the other, seen along the way they come.
const CAR_SPOT_M: Vector2 = Vector2(30.0, 38.0)
const SQUAD_SPOT_M: Vector2 = Vector2(40.0, 25.0)
## Tried at half that spacing, out to this many half steps.
const SPOT_STEPS: int = 8
## Somebody ordered to where he stands (this close) stays put.
const STAY_M: float = 5.0
## How far ahead of its bumper a vehicle looks, how far to the side it goes
## to get round something, and the room it leaves.
const LOOK_M: float = 45.0
const SIDE_MAX_M: float = 60.0
const ROOM_M: float = 1.5
## Going right costs this much less than going left, going on the way it
## already leans KEEP_M less.
const RIGHT_M: float = 5.0
const KEEP_M: float = 30.0
## Two meeting head on both keep right, or both left when the other is already
## this far over to the right; the other side costs MEET_COST_M more.
const MEET_LEFT_M: float = 10.0
const MEET_COST_M: float = 60.0
## Closer than this it slows down behind the one ahead, or lets a crossing
## one with a lower id go first.
const FOLLOW_M: float = 6.0
const FOLLOW_SPEED: float = 0.3
const CROSS_M: float = 12.0
## Most a vehicle is pushed in one update.
const PUSH_MAX_M: float = 1.6
const WALL_PUSH_M: float = 1.0
## Vehicles off their line go on to the next waypoint once this close.
const CUT_M: float = 30.0
## A vehicle's straight legs keep this far off house corners (at most this
## share of a cell).
const LEG_SIDE_M: float = 7.0
const LEG_SIDE_CELLS: float = 0.35
## No nearer to the next waypoint by GAIN_M for STUCK_SEC: slips through for
## SLIP_SEC, and on until it stands in nobody.
const STUCK_SEC: float = 5.0
const GAIN_M: float = 3.0
const SLIP_SEC: float = 4.0

## Off its line it need not point its way first; it crawls at no less
## than this share of its speed until the hull has turned.
const CRAB: float = 0.3

## Spots round a place as (across, back) steps, nearest first, for cars and squads.
static var _rings: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]


## Works out the tables now rather than on the first order.
static func prepare() -> void:
	_ring_offsets(true)
	_ring_offsets(false)


static func half_size(card: StringName) -> Vector2:
	return HALF_SIZE.get(card, HALF_SIZE[&"apc"])


# --- Spots ---

## Where squad or vehicle `e`, sent to `want`, should stop: there, or the
## nearest place next to it that no friend stands on or is bound for.
static func spot_for(world: SoldierWorld, e: GroupUnit, want: Vector2) -> Vector2:
	var from: Vector2 = SquadLeader.pos_of(e)
	if from.distance_to(want) <= STAY_M:
		return want
	var car: bool = e is CombatVehicle
	var map: GameMap = world.map
	var here: Vector2i = map.cell_of_m(from)
	var cell: Vector2i = world.reachable_near(here, map.cell_of_m(want), car)
	if cell != map.cell_of_m(want):
		want = (Vector2(cell) + Vector2(0.5, 0.5)) * map.config.meters_per_cell
	var room: Vector2 = CAR_SPOT_M if car else SQUAD_SPOT_M
	var reach: float = room[room.max_axis_index()] * (SPOT_STEPS * 0.5 + 1.0)
	var claims: PackedVector2Array = _claims(world, e, want, reach)
	if car:
		want = _off_walls(world, want, (e as CombatVehicle).half.y)
	if claims.is_empty():
		return want
	var ahead: Vector2 = (want - from).normalized()
	var across: Vector2 = ahead.orthogonal()
	# In a full street, behind the next house will do.
	var behind: Vector2 = Vector2.INF
	for off: Vector2 in _ring_offsets(car):
		var p: Vector2 = want + across * off.x - ahead * off.y
		if not _clear_of(p, claims, ahead, across, room):
			continue
		var c: Vector2i = map.cell_of_m(p)
		if not map.in_bounds(c) or not Movement.passable(map, c, car):
			continue
		if off == Vector2.ZERO or line_ok(map, want, p, car):
			return _off_walls(world, p, (e as CombatVehicle).half.y) if car else p
		if behind == Vector2.INF and world.reachable_near(here, c, car) == c:
			behind = p
	if behind == Vector2.INF:
		return want
	return _off_walls(world, behind, (e as CombatVehicle).half.y) if car else behind


## Where the friends of `e` (squads for a squad, vehicles and wrecks for a
## vehicle) within `reach` of `at` stand or are bound for.
static func _claims(world: SoldierWorld, e: GroupUnit, at: Vector2, reach: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if e is CombatVehicle:
		for v: CombatVehicle in world.vehicles:
			if v == e or (v.side != e.side and not v.dead):
				continue
			if v.needs_path and not v.has_spot and not v.dead:
				continue
			var p: Vector2 = v.target if (v.moving or v.needs_path) and not v.dead else v.ground_pos()
			if p.distance_squared_to(at) < reach * reach:
				out.append(p)
		return out
	for sq: Squad in world.squads:
		if sq == e or sq.side != e.side or sq.riding != null or (sq.needs_path and not sq.has_spot) or sq.is_wiped_out():
			continue
		var p: Vector2 = sq.target if sq.moving or sq.needs_path else sq.anchor
		if p.distance_squared_to(at) < reach * reach:
			out.append(p)
	return out


static func _clear_of(p: Vector2, claims: PackedVector2Array, ahead: Vector2, across: Vector2, room: Vector2) -> bool:
	for q: Vector2 in claims:
		var d: Vector2 = q - p
		if absf(d.dot(across)) < room.x - 2.0 and absf(d.dot(ahead)) < room.y - 2.0:
			return false
	return true


static func _ring_offsets(car: bool) -> PackedVector2Array:
	var k: int = 0 if car else 1
	if _rings[k].is_empty():
		var room: Vector2 = CAR_SPOT_M if car else SQUAD_SPOT_M
		var all: Array[Vector2] = []
		for y: int in range(-SPOT_STEPS, SPOT_STEPS + 1):
			for x: int in range(-SPOT_STEPS, SPOT_STEPS + 1):
				all.append(Vector2(x, y) * room * 0.5)
		all.sort_custom(func(a: Vector2, b: Vector2) -> bool:
			var da: float = a.length_squared()
			var db: float = b.length_squared()
			return da < db or (da == db and (a.y > b.y or (a.y == b.y and a.x > b.x))))
		_rings[k] = PackedVector2Array(all)
	return _rings[k]


# --- Vehicles on the move ---

## Every VEHICLE_PUSH_TICKS ticks: parts vehicles standing in each other and
## sets each moving one's way for the next ticks (steer, pace).
static func update(world: SoldierWorld) -> void:
	var cars: Array[CombatVehicle] = world.vehicles
	var n: int = cars.size()
	var order: PackedVector2Array = PackedVector2Array()
	order.resize(n)
	var heads: PackedVector2Array = PackedVector2Array()
	heads.resize(n)
	var near: Array = []
	near.resize(n)
	for i: int in n:
		var v: CombatVehicle = cars[i]
		order[i] = Vector2(v.pos.x, i)
		if v.overwatch:
			v.gain_tick = world.tick
		if v.under_way() and not v.dead:
			_follow_line(world, v)
			if v.moving:
				heads[i] = (v.path[v.path_index] - v.ground_pos()).normalized()
				near[i] = [] as Array[int]
	order.sort()
	var reach: float = LOOK_M + 38.0
	for a: int in n:
		var i: int = int(order[a].y)
		var vi: CombatVehicle = cars[i]
		var i_goes: bool = near[i] != null
		for b: int in range(a + 1, n):
			if order[b].x - order[a].x > reach:
				break
			var j: int = int(order[b].y)
			var vj: CombatVehicle = cars[j]
			var dy: float = vj.pos.y - vi.pos.y
			if dy > reach or dy < -reach:
				continue
			if i_goes:
				near[i].append(j)
			if near[j] != null:
				near[j].append(i)
			if order[b].x - order[a].x < 38.0 and dy < 38.0 and dy > -38.0 and not (vi.dead and vj.dead):
				_part(world, vi, vj, heads[i], heads[j])
	for i: int in n:
		if near[i] != null:
			_steer(world, cars, i, heads, near[i])


## Keeps a vehicle that left its line (pushed, or going round someone) on a
## way it can drive, moves on to the next waypoint once near, notices when it
## gets nowhere, and holds it off walls.
static func _follow_line(world: SoldierWorld, v: CombatVehicle) -> void:
	if v.path_index >= v.path.size():
		return
	var at: Vector2 = v.ground_pos()
	var map: GameMap = world.map
	var last: int = v.path.size() - 1
	if v.strayed:
		if v.path_index < last and at.distance_to(v.path[v.path_index]) < CUT_M and wide_ok(map, at, v.path[v.path_index + 1]):
			v.path_index += 1
			v.line_cell = map.cell_of_m(at)
			v.line_index = v.path_index
		var c: Vector2i = map.cell_of_m(at)
		if c != v.line_cell or v.path_index != v.line_index:
			v.line_cell = c
			v.line_index = v.path_index
			if not line_ok(map, at, v.path[v.path_index], true):
				var middle: Vector2 = (Vector2(c) + Vector2(0.5, 0.5)) * map.config.meters_per_cell
				if at.distance_to(middle) > 1.0 and line_ok(map, middle, v.path[v.path_index], true):
					v.path.insert(v.path_index, middle)
					v.line_index = -1
				else:
					world.repath(v)
					return
	var left: float = at.distance_to(v.path[v.path_index])
	if v.gain_index != v.path_index or left < v.gain_left - GAIN_M:
		v.gain_index = v.path_index
		v.gain_left = left
		v.gain_tick = world.tick
		v.slipped = false
	elif world.tick - v.gain_tick > STUCK_SEC * SoldierRules.TICK_RATE:
		# Slipping through did not help either: look for another way.
		if v.slipped:
			v.slipped = false
			world.repath(v)
			return
		v.slipped = true
		v.gain_left = left
		v.gain_tick = world.tick
		v.slip_until = world.tick + roundi(SLIP_SEC * SoldierRules.TICK_RATE)
		v.strayed = true
		v.line_cell = Vector2i(-1, -1)
	if v.path_index < last or left > CUT_M * 0.5:
		var off: Vector2 = _off_walls(world, at, v.half.y) - at
		if off != Vector2.ZERO:
			world.shove(v, off.limit_length(WALL_PUSH_M))


## `at` moved within its cell so that `half` metres to each side stay clear of
## ground vehicles cannot enter (the middle when both sides are walls).
static func _off_walls(world: SoldierWorld, at: Vector2, half: float) -> Vector2:
	var map: GameMap = world.map
	var c: Vector2i = map.cell_of_m(at)
	if not map.in_bounds(c):
		return at
	var open: int = world.vehicle_steps(c)
	if open == 255 or open == 0:
		return at
	var mpc: float = map.config.meters_per_cell
	var r: float = minf(half, mpc * 0.5)
	var p: Vector2 = at - Vector2(c) * mpc
	if open & 1 == 0:
		p.x = minf(p.x, mpc - r)
	if open & 2 == 0:
		p.x = maxf(p.x, r)
	if open & 4 == 0:
		p.y = minf(p.y, mpc - r)
	if open & 8 == 0:
		p.y = maxf(p.y, r)
	if open & 15 == 15:
		for k: int in range(4, 8):
			if open & (1 << k) == 0:
				var corner: Vector2 = Vector2(Pathfinder.DIRS[k].max(Vector2i.ZERO)) * mpc
				var d: Vector2 = p - corner
				var l: float = d.length()
				if l < r and l > 0.01:
					p = (corner + d / l * r).clamp(Vector2(0.01, 0.01), Vector2.ONE * (mpc - 0.01))
	return Vector2(c) * mpc + p


## Pushes two vehicles that stand in each other apart: each is two circles as
## wide as its hull, fore and aft. Wrecks stay put; a parked one gives way
## sideways to one driving through.
static func _part(world: SoldierWorld, a: CombatVehicle, b: CombatVehicle, head_a: Vector2, head_b: Vector2) -> void:
	var pa: Vector2 = a.ground_pos()
	var pb: Vector2 = b.ground_pos()
	var gap: float = a.half.y + b.half.y + ROOM_M
	if pa.distance_to(pb) >= a.half.x + b.half.x + ROOM_M:
		return
	var ea: Vector2 = a.facing * (a.half.x - a.half.y)
	var eb: Vector2 = b.facing * (b.half.x - b.half.y)
	var best: float = gap * gap
	var d: Vector2 = Vector2.ZERO
	for sa: float in [-1.0, 1.0]:
		for sb: float in [-1.0, 1.0]:
			var e: Vector2 = pb + eb * sb - pa - ea * sa
			var l2: float = e.length_squared()
			if l2 < best:
				best = l2
				d = e
	if best >= gap * gap:
		return
	var a_slips: bool = world.tick < a.slip_until and a.under_way()
	var b_slips: bool = world.tick < b.slip_until and b.under_way()
	if a_slips or b_slips:
		var on: int = world.tick + SoldierRules.VEHICLE_PUSH_TICKS * 2
		if a_slips:
			a.slip_until = maxi(a.slip_until, on)
		if b_slips:
			b.slip_until = maxi(b.slip_until, on)
		return
	var l: float = sqrt(best)
	var way: Vector2 = d / l if l > 0.01 else Vector2(0.0, 1.0)
	# Deep in each other the nearest ends may be the wrong ones.
	if way.dot(pb - pa) < 0.0:
		way = -way
	var share_a: float = 0.0 if a.dead else (1.0 if b.dead else 0.5)
	if not a.dead and not b.dead and a.under_way() != b.under_way():
		var head: Vector2 = head_a if a.under_way() else head_b
		var side: Vector2 = head.orthogonal()
		if side.dot(way) < 0.0:
			side = -side
		way = (way + side).normalized()
		share_a = 0.3 if a.under_way() else 0.7
	var by: float = minf(gap - l, PUSH_MAX_M * 2.0)
	if share_a > 0.0:
		_push(world, a, -way * by * share_a, not b.under_way())
	if share_a < 1.0:
		_push(world, b, way * by * (1.0 - share_a), not a.under_way())


## `parked`: the other one stands still, so if `v` is nearly at its spot,
## someone is on it and close by will do.
static func _push(world: SoldierWorld, v: CombatVehicle, by: Vector2, parked: bool) -> void:
	# Against a wall it goes along it.
	if not world.shove(v, by):
		world.shove(v, by.orthogonal())
	if parked and v.moving and v.path_index >= v.path.size() - 1 and v.ground_pos().distance_to(v.target) < v.half.x:
		v.moving = false


## Picks the way of vehicle `i` for the next ticks: straight on, or past what
## is in its lane by the side that takes it the least out of its way.
static func _steer(world: SoldierWorld, cars: Array[CombatVehicle], i: int, heads: PackedVector2Array, near: Array[int]) -> void:
	var v: CombatVehicle = cars[i]
	v.steer = Vector2.ZERO
	v.pace = 1.0
	if not v.moving or world.tick < v.slip_until:
		return
	var at: Vector2 = v.ground_pos()
	var h: Vector2 = heads[i]
	var right: Vector2 = Vector2(-h.y, h.x)
	var left_m: float = INF
	if v.path_index >= v.path.size() - 1:
		left_m = at.distance_to(v.path[v.path_index]) + v.half.x
	var lo: PackedFloat64Array = PackedFloat64Array()
	var hi: PackedFloat64Array = PackedFloat64Array()
	var ahead: float = INF
	var blocked: bool = false
	# The side to pass the nearest oncoming one by: 1 right, -1 left.
	var meet: float = 0.0
	var meet_at: float = INF
	for j: int in near:
		var o: CombatVehicle = cars[j]
		var d: Vector2 = o.ground_pos() - at
		var f: float = d.dot(h)
		if f <= 0.0:
			continue
		var along: float = absf(o.facing.dot(h))
		var aside: float = absf(o.facing.dot(right))
		var nose: float = f - along * o.half.x - aside * o.half.y
		var gap: float = nose - v.half.x
		if gap > LOOK_M or nose > left_m:
			continue
		var l: float = d.dot(right)
		var wide: float = aside * o.half.x + along * o.half.y + v.half.y + ROOM_M
		if heads[j] != Vector2.ZERO:
			var same: float = heads[j].dot(h)
			if same > 0.5:
				if absf(l) < wide - ROOM_M and gap < FOLLOW_M:
					v.pace = FOLLOW_SPEED
				continue
			if same > -0.5:
				if absf(l) < wide and gap < CROSS_M and o.id < v.id:
					v.pace = FOLLOW_SPEED
				continue
			if f < meet_at:
				# Measured along the line both share, so both choose alike.
				var line: Vector2 = (h - heads[j]).normalized()
				meet_at = f
				meet = 1.0 if d.dot(Vector2(-line.y, line.x)) <= MEET_LEFT_M else -1.0
		blocked = blocked or (absf(l) < wide and gap < FOLLOW_M)
		lo.append(l - wide)
		hi.append(l + wide)
		ahead = minf(ahead, f)
	if _free_lane(0.0, lo, hi):
		v.lean = 0.0
		return
	var best: Array[Vector2] = []
	for x: float in lo + hi:
		if absf(x) <= SIDE_MAX_M and _free_lane(x, lo, hi):
			var cost: float = absf(x)
			if meet != 0.0:
				cost += MEET_COST_M if x * meet < 0.0 else 0.0
			else:
				cost += (RIGHT_M if x < 0.0 else 0.0) - (KEEP_M if x * v.lean > 0.0 else 0.0)
			best.append(Vector2(cost, x))
	best.sort()
	for b: Vector2 in best:
		var by: Vector2 = h * maxf(ahead - v.half.x, v.half.y) + right * b.y
		if line_ok(world.map, at, at + by, true):
			v.lean = signf(b.y)
			v.steer = by.normalized()
			v.strayed = true
			return
	# At the bumper of one there is no room to pass: no use waiting.
	if blocked:
		v.slip_until = world.tick + roundi(SLIP_SEC * SoldierRules.TICK_RATE)


static func _free_lane(x: float, lo: PackedFloat64Array, hi: PackedFloat64Array) -> bool:
	for k: int in lo.size():
		if x > lo[k] + 0.01 and x < hi[k] - 0.01:
			return false
	return true


## Movement.smooth for vehicles, which are nearly as wide as a cell: a leg
## that only just clears a corner is no use to them.
static func smooth(map: GameMap, from: Vector2i, path: Array[Vector2i]) -> Array[Vector2i]:
	if path.size() < 2:
		return path
	var mpc: float = map.config.meters_per_cell
	var half: Vector2 = Vector2(0.5, 0.5)
	var out: Array[Vector2i] = []
	var anchor: Vector2i = from
	var anchor_i: int = -1
	var slowest: float = Movement.terrain_speed(map, from, true)
	var i: int = 0
	# Up to here the path runs dead straight from the anchor: no need to look.
	var straight: bool = true
	while i < path.size():
		var s: float = minf(slowest, Movement.terrain_speed(map, path[i], true))
		var n: int = i - anchor_i
		if n > 1:
			straight = straight and path[i] - path[i - 1] == path[anchor_i + 1] - anchor
		if n <= 1 or (n <= Movement.MAX_LEG and (straight or wide_ok(map, (Vector2(anchor) + half) * mpc, (Vector2(path[i]) + half) * mpc, s))):
			slowest = s
			i += 1
			continue
		anchor = path[i - 1]
		anchor_i = i - 1
		straight = true
		out.append(anchor)
		slowest = minf(Movement.terrain_speed(map, anchor, true), Movement.terrain_speed(map, path[i], true))
	out.append(path[path.size() - 1])
	return out


## line_ok for a vehicle, with room on both sides.
static func wide_ok(map: GameMap, a: Vector2, b: Vector2, min_speed: float = 0.0) -> bool:
	var side: Vector2 = (b - a).normalized().orthogonal() * minf(LEG_SIDE_M, map.config.meters_per_cell * LEG_SIDE_CELLS)
	return line_ok(map, a + side, b + side, true, min_speed) and line_ok(map, a - side, b - side, true, min_speed)


## Whether one can go straight from `a` to `b` (metres) over legal steps, on
## ground no slower than `min_speed`.
static func line_ok(map: GameMap, a: Vector2, b: Vector2, vehicle: bool, min_speed: float = 0.0) -> bool:
	var mpc: float = map.config.meters_per_cell
	var d: Vector2 = (b - a) / mpc
	var from: Vector2 = a / mpc
	var n: int = ceili(d.length() * 4.0)
	var prev: Vector2i = Vector2i(from)
	var step: Vector2 = d / maxf(n, 1.0)
	for k: int in n:
		from += step
		var c: Vector2i = Vector2i(from)
		if c != prev:
			if not Movement.can_step(map, prev, c, vehicle) or (min_speed > 0.0 and Movement.terrain_speed(map, c, vehicle) < min_speed):
				return false
			prev = c
	return true


# --- Soldiers beside parked vehicles ---

## Remembers the standing vehicles near `sq` as (place, heading, half size)
## triples, for beside().
static func note_parked(world: SoldierWorld, sq: Squad) -> void:
	sq.parked.clear()
	for v: CombatVehicle in world.vehicles:
		if not v.moving and v.ground_pos().distance_squared_to(sq.center) < 3600.0:
			sq.parked.append(v.ground_pos())
			sq.parked.append(v.facing)
			sq.parked.append(v.half)


## `p`, or when that is inside a standing vehicle the place next to it on the
## nearer side a soldier can stand on.
static func beside(map: GameMap, sq: Squad, p: Vector2) -> Vector2:
	for k: int in range(0, sq.parked.size(), 3):
		var d: Vector2 = p - sq.parked[k]
		var f: Vector2 = sq.parked[k + 1]
		var half: Vector2 = sq.parked[k + 2]
		var side: Vector2 = Vector2(-f.y, f.x)
		var x: float = d.dot(side)
		if absf(x) >= half.y + 1.0 or absf(d.dot(f)) >= half.x + 1.0:
			continue
		var s: float = 1.0 if x >= 0.0 else -1.0
		for way: float in [s, -s]:
			var q: Vector2 = p + side * (way * (half.y + ROOM_M) - x)
			if Movement.passable(map, map.cell_of_m(q), false):
				return q
	return p
