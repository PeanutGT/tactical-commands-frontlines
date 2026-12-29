class_name Crowd
extends RefCounted
## Keeps every man of the SoldierWorld a body of his own: men standing in
## each other are parted, those in the way of a driving vehicle step aside,
## and nobody stands in a parked vehicle or a wreck but walks round it.
##
## Bodies: a man is a circle of MAN_M, a vehicle the box it is drawn as
## (Traffic.HALF_SIZE). Men are moved, never held: one squeezed in from all
## sides always gets on, so a full street slows people but never locks them.
##
## Static and deterministic: worked out for all men together every TICKS
## ticks from where they stand, in the order of the world's lists.

const TICKS: int = 3
## Half the width of a man as drawn (Soldiers3D.MAN_SCALE).
const MAN_M: float = 1.7
## A bucket holds this much ground; must be at least 2 * MAN_M.
const BIN_M: float = 4.0
## How easily men give way: walking, standing, and pinned or fighting from
## cover.
const WALKS: float = 1.0
## Everyone makes room for one on his way to help a man.
const HELPS: float = 0.1
## At their places, side by side (shoulder to shoulder behind a wall), this much
## from middle to middle will do.
const SHOULDER_M: float = SoldierRules.COVER_ELBOW_M
const STANDS: float = 0.35
const FIGHTS: float = 0.12
## Two walking into each other also go this share of it to the right.
const RIGHT: float = 0.6
## Most a man is moved at a time.
const PUSH_MAX_M: float = 1.2
## One pushed off his place waits this long before he tries again, if he is
## this near.
const WAIT_SEC: float = 2.0
const WAIT_AGAIN_SEC: float = 8.0
const HOLD_M: float = 3.0
## The same for one who had to jump out of a vehicle's way.
const HOLD_DODGE_M: float = 25.0
## Men leave the way of a vehicle this far ahead of its bumper.
const AHEAD_M: float = 14.0
const DODGE_M: float = 1.1
## Walkers stop this far from the side of a passing vehicle to let it by.
const LET_BY_M: float = 3.0
## Corners of a hull are passed with this much room.
const CORNER_M: float = 0.6

static var _head: PackedInt32Array = PackedInt32Array()


static func update(world: SoldierWorld) -> void:
	var men: Array[Soldier] = []
	for sq: Squad in world.manned():
		if sq.riding != null or sq.housed != null:
			continue
		for s: Soldier in sq.soldiers:
			if s.state == Soldier.State.OK and not s.mounted:
				men.append(s)
				if world.tick >= s.wait_until:
					s.wait_m = HOLD_M
	var n: int = men.size()
	if n == 0:
		return
	var at: PackedVector2Array = PackedVector2Array()
	var push: PackedVector2Array = PackedVector2Array()
	var next: PackedInt32Array = PackedInt32Array()
	var bin: PackedInt32Array = PackedInt32Array()
	at.resize(n)
	push.resize(n)
	next.resize(n)
	bin.resize(n)
	var mpc: float = world.map.config.meters_per_cell
	var cols: int = ceili(world.map.width * mpc / BIN_M) + 2
	var size: int = cols * (ceili(world.map.height * mpc / BIN_M) + 2)
	if _head.size() != size:
		_head.resize(size)
		_head.fill(-1)
	var near2: float = 4.0 * MAN_M * MAN_M
	for i: int in n:
		var p: Vector2 = men[i].ground_pos()
		at[i] = p
		var b: int = (int(p.y / BIN_M) + 1) * cols + int(p.x / BIN_M) + 1
		bin[i] = b
		# Those already in the buckets round it: every pair once.
		for k: int in [b, b - 1, b + 1, b - cols, b - cols - 1, b - cols + 1, b + cols, b + cols - 1, b + cols + 1]:
			var j: int = _head[k]
			while j >= 0:
				var d: Vector2 = p - at[j]
				var l2: float = d.length_squared()
				if l2 < near2:
					_part(men[j], men[i], d, l2, push, j, i)
				j = next[j]
		next[i] = _head[b]
		_head[b] = i
	for i: int in n:
		_head[bin[i]] = -1
	_hulls(world, men, at, push)
	for i: int in n:
		if push[i] != Vector2.ZERO:
			var by: Vector2 = push[i].limit_length(PUSH_MAX_M)
			var s: Soldier = men[i]
			var was: bool = s.moving
			world.nudge(s, by)
			s.moving = was
			if not s.climbs and not s.squad.under_way():
				# His place is still taken: no use trying every moment.
				var again: bool = s.wait_until > 0 and world.tick - s.wait_until < SoldierRules.TICK_RATE * 2
				s.wait_until = maxi(s.wait_until, world.tick + roundi((WAIT_AGAIN_SEC if again and s.wait_m == HOLD_M else WAIT_SEC) * SoldierRules.TICK_RATE))


## Man `a` and man `b`, `d` from a to b.
static func _part(a: Soldier, b: Soldier, d: Vector2, l2: float, push: PackedVector2Array, i: int, j: int) -> void:
	var l: float = sqrt(l2)
	var way: Vector2 = d / l if l > 0.01 else Vector2.from_angle(a.id * 2.4)
	var deep: float = (2.0 * MAN_M if (a.moving and a.lag > HOLD_M) or (b.moving and b.lag > HOLD_M) else SHOULDER_M) - l
	if deep <= 0.0:
		return
	var wa: float = _gives(a)
	var wb: float = _gives(b)
	if a.moving and b.moving and a.facing.dot(b.facing) < -0.3:
		way = (way - way.orthogonal() * RIGHT * signf(a.facing.dot(way))).normalized()
	elif a.moving != b.moving and not a.climbs and not b.climbs:
		# A walker slides past one who stands.
		var walker: Soldier = a if a.moving else b
		var side: Vector2 = Vector2(-walker.facing.y, walker.facing.x)
		var to_other: Vector2 = way if a.moving else -way
		var lean: float = -1.0 if side.dot(to_other) > 0.05 else 1.0
		var slide: Vector2 = side * lean * deep * RIGHT
		if a.moving:
			push[i] += slide
		else:
			push[j] += slide
	var share: float = wa / (wa + wb)
	push[i] -= way * deep * share
	push[j] += way * deep * (1.0 - share)


static func _gives(s: Soldier) -> float:
	if s.climbs:
		return HELPS
	if s.moving:
		return WALKS
	return FIGHTS if s.aim != Vector2.ZERO or s.suppression >= SoldierRules.PINNED_AT else STANDS


## Men in or before hulls. Those of a squad on its way into a vehicle may
## touch it, and one with no other way climbs over.
static func _hulls(world: SoldierWorld, men: Array[Soldier], at: PackedVector2Array, push: PackedVector2Array) -> void:
	var order: PackedVector2Array = PackedVector2Array()
	order.resize(men.size())
	for i: int in men.size():
		order[i] = Vector2(at[i].x, i)
	order.sort()
	for v: CombatVehicle in world.standing():
		if v.flat:
			continue
		var mid: Vector2 = v.ground_pos()
		var goes: bool = v.under_way() and not v.dead
		var front: Vector2 = v.facing if v.speed >= 0.0 else -v.facing
		var half: Vector2 = v.half + Vector2(MAN_M, MAN_M)
		var reach: float = half.x + (AHEAD_M if goes else 0.0)
		var rolls: bool = goes and absf(v.speed) > 1.0
		var wide: float = half.y + (LET_BY_M if rolls else 0.0)
		var reach2: float = reach * reach + wide * wide
		var k: int = order.bsearch(Vector2(mid.x - reach, -1.0))
		while k < order.size() and order[k].x < mid.x + reach:
			var i: int = int(order[k].y)
			k += 1
			var d: Vector2 = at[i] - mid
			if d.length_squared() > reach2:
				continue
			var s: Soldier = men[i]
			if s.climbs or s.squad.board_target == v:
				continue
			var f: float = d.dot(front)
			var side: Vector2 = Vector2(-front.y, front.x)
			var x: float = d.dot(side)
			if absf(x) >= wide or f <= -half.x or f >= reach:
				continue
			var way: float = 1.0 if x >= 0.0 else -1.0
			var out: float = half.y - absf(x)
			if rolls and s.moving:
				if s.facing.dot(side) * way < -0.3:
					if f > half.x and absf(x) < half.y * 0.5:
						way = -way  # Nearly over: on he goes.
						out = half.y + absf(x)
					else:
						s.halt_until = world.tick + TICKS + 1
				if absf(x) >= half.y:
					continue
			elif out <= 0.0:
				continue
			if goes:
				if not world.can_nudge(s, side * way * minf(out, half.y)):
					way = -way
				push[i] = side * way * minf(out, DODGE_M if f > half.x else PUSH_MAX_M)
				s.wait_m = HOLD_DODGE_M
			elif half.x - absf(f) < out:
				push[i] = front * (half.x - absf(f)) * (1.0 if f >= 0.0 else -1.0)
			else:
				push[i] = side * way * out


## Where man `s` at `here` heads first on his way to `goal` (and from there to
## `last`): there, or the corner of the standing vehicle or wreck in between.
## Sets `climbs` when it shuts his way.
static func way_round(world: SoldierWorld, s: Soldier, here: Vector2, goal: Vector2, last: Vector2) -> Vector2:
	var parked: PackedVector2Array = s.squad.parked
	var first: int = -1
	var enter: float = 2.0
	var leg: float = here.distance_to(goal) + 0.1
	for k: int in range(0, parked.size(), 3):
		var half: Vector2 = parked[k + 2] + Vector2(MAN_M - 0.2, MAN_M - 0.2)
		var off: float = parked[k].distance_squared_to(here)
		var room: float = leg + half.x + half.y
		# Too far off for the way to touch it.
		if off > 3600.0 or off > room * room:
			continue
		var f: float = RoundFlight.box_crossed(here, goal, parked[k], parked[k + 1], half)
		if f >= 0.0 and f < enter:
			enter = f
			first = k
	if first < 0:
		return goal
	var mid: Vector2 = parked[first]
	var along: Vector2 = parked[first + 1]
	var inner: Vector2 = parked[first + 2] + Vector2(MAN_M - 0.2, MAN_M - 0.2)
	if RoundFlight.box_crossed(goal, goal, mid, along, inner) >= 0.0:
		goal = last
	var outer: Vector2 = parked[first + 2] + Vector2(MAN_M + CORNER_M, MAN_M + CORNER_M)
	var across: Vector2 = Vector2(-along.y, along.x)
	var best: Vector2 = Vector2.INF
	var least: float = INF
	var inside: bool = RoundFlight.box_crossed(here, here, mid, along, inner) >= 0.0
	for c: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var p: Vector2 = mid + along * outer.x * c.x + across * outer.y * c.y
		var rest: float = p.distance_to(goal)
		if RoundFlight.box_crossed(p, goal, mid, along, inner) >= 0.0:
			# On from there by the next corner.
			var q: Vector2 = mid + along * outer.x * c.x - across * outer.y * c.y
			var o: Vector2 = mid - along * outer.x * c.x + across * outer.y * c.y
			rest = minf(p.distance_to(q) + q.distance_to(goal), p.distance_to(o) + o.distance_to(goal)) + 0.5
		var total: float = here.distance_to(p) + rest
		if total >= least or not Movement.passable(world.map, world.map.cell_of_m(p), false):
			continue
		if not inside and RoundFlight.box_crossed(here, p, mid, along, inner) >= 0.0:
			continue
		if _in_hull(parked, first, p) or not Traffic.line_ok(world.map, here, p, false) or not Traffic.line_ok(world.map, p, goal.move_toward(p, maxf(0.0, p.distance_to(goal) - 30.0)), false):
			continue
		least = total
		best = p
	if best == Vector2.INF:
		s.climbs = true
		return goal
	if inside:
		# Jostled into it: out by the nearest side, not on through it.
		var out: Vector2 = beside(world.map, s.squad, here)
		if out != here:
			return out
	return best


static func _in_hull(parked: PackedVector2Array, but: int, p: Vector2) -> bool:
	for k: int in range(0, parked.size(), 3):
		if k != but and RoundFlight.box_crossed(p, p, parked[k], parked[k + 1], parked[k + 2] + Vector2(MAN_M, MAN_M) * 0.5) >= 0.0:
			return true
	return false


## `p`, or when that is inside a standing vehicle the nearest place next to
## it a man can stand on.
static func beside(map: GameMap, sq: Squad, p: Vector2) -> Vector2:
	for k: int in range(0, sq.parked.size(), 3):
		var d: Vector2 = p - sq.parked[k]
		var f: Vector2 = sq.parked[k + 1]
		var half: Vector2 = sq.parked[k + 2] + Vector2(MAN_M, MAN_M)
		var side: Vector2 = Vector2(-f.y, f.x)
		var x: float = d.dot(side)
		var y: float = d.dot(f)
		if absf(x) >= half.y or absf(y) >= half.x:
			continue
		half += Vector2(0.1, 0.1)
		var s: float = 1.0 if x >= 0.0 else -1.0
		var e: float = 1.0 if y >= 0.0 else -1.0
		for q: Vector2 in [p + side * (s * half.y - x), p + side * (-s * half.y - x), p + f * (e * half.x - y), p + f * (-e * half.x - y)]:
			if Movement.passable(map, map.cell_of_m(q), false) and not _in_hull(sq.parked, k, q):
				return q
	return p


## How far from its middle the edge of a hull is along `way` (unit vector).
static func edge(v: CombatVehicle, way: Vector2) -> float:
	var f: float = absf(way.dot(v.facing))
	var x: float = absf(way.cross(v.facing))
	return minf(v.half.x / maxf(f, 0.001), v.half.y / maxf(x, 0.001))
