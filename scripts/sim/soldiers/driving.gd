class_name Driving
extends RefCounted
## How vehicles of the SoldierWorld move: along their hull, never sideways.
## They gather speed and brake. Tracked ones turn on the spot when the way is
## far off their nose, and in a curve when it is not. Wheeled ones only turn
## while rolling, no tighter than their turning circle: they go round in a
## curve where there is room, else back up and go forward by turns.
##
## Which way to go comes from the path and from Traffic (steer, pace). Only a
## vehicle that finds no way to drive there for ASSIST_AFTER_SEC slides, so
## none is stuck at a wall for good.
##
## Static and deterministic; no trigonometry.

## Wheeled vehicles: turning circle (radius) and how far the rear axles, which
## the hull turns about, are behind the middle. Metres, on the drawn size.
const WHEELED: Dictionary[StringName, Vector2] = {
	&"scout_car": Vector2(17.0, 6.6), &"apc": Vector2(20.0, 7.5), &"mrl": Vector2(22.0, 9.5),
}
## Seconds to full speed; braking is BRAKE times as hard.
const START_SEC: float = 0.9
const HEAVY_START_SEC: float = 1.4
const HEAVY: Array[StringName] = [&"tank", &"heavy_tank", &"breakthrough_tank", &"spg", &"recovery_vehicle", &"bridge_layer"]
const BRAKE: float = 2.0
## Aims at a place on its path this far ahead (wheeled: this share of the
## turning circle), so that it cuts into a bend instead of overshooting it.
const LOOK_M: float = 9.0
const LOOK_CIRCLE: float = 1.0
## Next waypoint once this near.
const PASS_M: float = 4.0
## Sideways help towards its line, as a share of the way rolled: too little to
## see, enough to end up exactly there.
const DRIFT: float = 0.12
## Slowest share of its speed in a bend: wheeled, and tracked, which turn on
## the spot when the way is further off their nose than PIVOT_DOT (cosine).
const BEND: float = 0.5
const CREEP: float = 0.2
const PIVOT_DOT: float = 0.35
## Wheeled: the way is behind it below this cosine; it has turned round enough
## above the other. Legs of a turn in tight space, as shares of the circle.
const BEHIND_DOT: float = 0.0
const ROUND_DOT: float = 0.75
const LEG: float = 0.9
const MANOEUVRE_SPEED: float = 0.6
## Goes the whole way backwards when its spot is behind it and this near.
const BACK_IN_M: float = 45.0
const BACK_IN_DOT: float = -0.9
const BACK_IN_OFF_M: float = 8.0
## Turning round counts as getting on for so long (Traffic.STUCK_SEC).
const TURN_ROUND_SEC: float = 14.0
const ASSIST_AFTER_SEC: float = 2.0
const ASSIST_SEC: float = 1.5
const ASSIST_SPEED: float = 0.35
## Wheeled vehicles turning to face something shuffle at this speed, m/s.
const SHUFFLE_MPS: float = 6.0
const SHUFFLE_LEG_M: float = 7.0


## Turning circle and rear axles of `card`; zero for tracked vehicles.
static func wheels_of(card: StringName) -> Vector2:
	return WHEELED.get(card, Vector2.ZERO)


## One tick on the way.
static func advance(world: SoldierWorld, v: CombatVehicle, dt: float) -> void:
	var map: GameMap = world.map
	var at: Vector2 = v.ground_pos()
	var last: int = v.path.size() - 1
	var final: bool = v.path_index == last
	var left: float = at.distance_to(v.path[v.path_index])
	var aim: Vector2 = v.steer
	if aim == Vector2.ZERO:
		aim = _aim_point(map, v, at, left) - at
		if aim.length_squared() < 0.0001:
			_pass(v)
			return
		aim = aim.normalized()
	# The end that leads, and how much it points the way.
	var end: float = -1.0 if v.reversing or v.backs_in else 1.0
	var f: float = v.facing.dot(aim) * end
	if v.wheels.x > 0.0 and end > 0.0 and final and v.steer == Vector2.ZERO and left < BACK_IN_M and f < BACK_IN_DOT and v.gear > 0.0:
		v.backs_in = true
		end = -1.0

	if v.backs_in:
		# Its rear axles lead and are what it steers by.
		var to_spot: Vector2 = v.path[v.path_index] - at
		if to_spot.dot(v.facing) >= 0.0:
			if left < BACK_IN_OFF_M:
				_pass(v)
				return
			v.backs_in = false
			end = 1.0
		else:
			aim = (to_spot + (aim + v.facing) * v.wheels.y).normalized()
		f = v.facing.dot(aim) * end

	var top: float = v.pace_mps() * world.ground_speed(map.cell_of_m(at), true) * world.boost(v)
	if v.reversing:
		top *= Tactics.BACK_OFF_SPEED
	var want: float = top * v.pace
	if v.backs_in:
		want *= MANOEUVRE_SPEED
	elif v.wheels.x > 0.0:
		want *= _gear(world, v, at, aim, end, f, left)
	elif f < PIVOT_DOT:
		want = 0.0
	else:
		want *= lerpf(CREEP, 1.0, clampf(inverse_lerp(PIVOT_DOT, 0.97, f), 0.0, 1.0))
	var rate: float = v.top_mps() / (HEAVY_START_SEC if HEAVY.has(v.type.id) else START_SEC)
	if final and v.gear > 0.0 and v.steer == Vector2.ZERO:
		want = minf(want, sqrt(2.0 * rate * BRAKE * left) + 1.0)
	want *= end * v.gear
	v.speed = _towards(v.speed, want, rate * dt, rate * BRAKE * dt)

	var step: float = v.speed * dt
	if v.assist_until > world.tick:
		_slide(world, v, aim, top * ASSIST_SPEED * dt, end)
	elif not _roll(world, v, aim * end, step):
		v.speed = 0.0
		_blocked(world, v)
	elif step != 0.0:
		v.blocked = maxf(0.0, v.blocked - dt * 0.5)
	# At its spot, or as near as it gets.
	at = v.ground_pos()
	var to: Vector2 = v.path[v.path_index] - at
	if v.steer != Vector2.ZERO:
		return
	if to.length() <= maxf(absf(step) * 0.6, 0.05) and v.gear > 0.0:
		_place(world, v, v.path[v.path_index])
		_pass(v)
	elif not final and to.length() < maxf(PASS_M, _look(v)):
		# Past the line across the bend: on to the next leg.
		var on: Vector2 = (v.path[v.path_index + 1] - v.path[v.path_index]).normalized()
		if (to.length() < PASS_M or to.dot(aim + on) < 0.0) and Traffic.line_ok(map, at, v.path[v.path_index + 1], true):
			_pass(v)
			v.strayed = true


static func _pass(v: CombatVehicle) -> void:
	v.path_index += 1
	v.moving = v.path_index < v.path.size()
	if not v.moving:
		v.speed = 0.0


static func _look(v: CombatVehicle) -> float:
	return v.wheels.x * LOOK_CIRCLE if v.wheels.x > 0.0 else LOOK_M


## The place on its path to head for: ahead of a bend already on the leg
## after it, when nothing is in between.
static func _aim_point(map: GameMap, v: CombatVehicle, at: Vector2, left: float) -> Vector2:
	var to: Vector2 = v.path[v.path_index]
	var over: float = _look(v) - left
	if over <= 0.0 or v.path_index >= v.path.size() - 1:
		return to
	var ahead: Vector2 = to.move_toward(v.path[v.path_index + 1], over)
	return ahead if Traffic.line_ok(map, at, ahead, true) else to


## Wheeled: picks forward or back (`gear`) for this tick; the share of its speed.
static func _gear(world: SoldierWorld, v: CombatVehicle, at: Vector2, aim: Vector2, end: float, f: float, left: float) -> float:
	var circle: float = v.wheels.x
	v.leg_left -= absf(v.speed) * SoldierRules.TICK_SEC
	if v.gear < 0.0:
		if f > ROUND_DOT or v.leg_left <= 0.0:
			v.gear = 1.0
			v.leg_left = circle * LEG
	elif v.leg_left <= 0.0:
		if (f < BEHIND_DOT and not _room(world.map, v, at, aim, end)) or _too_tight(v, at, end, left):
			v.gear = -1.0
			v.leg_left = circle * LEG
			v.round_since = world.tick if world.tick - v.round_since > TURN_ROUND_SEC * 2.0 * SoldierRules.TICK_RATE else v.round_since
	if f < ROUND_DOT and world.tick - v.round_since < TURN_ROUND_SEC * SoldierRules.TICK_RATE:
		v.gain_tick = world.tick
	if v.gear < 0.0 or f < BEHIND_DOT:
		return MANOEUVRE_SPEED
	return lerpf(BEND, 1.0, clampf(f / 0.97, 0.0, 1.0))


## Whether its waypoint is inside its turning circle: no curve leads there.
static func _too_tight(v: CombatVehicle, at: Vector2, end: float, left: float) -> bool:
	var circle: float = v.wheels.x
	if v.steer != Vector2.ZERO or left <= PASS_M or left > circle * 2.0:
		return false
	var to: Vector2 = v.path[v.path_index] - at
	var x: float = to.dot(v.facing) * end
	var y: float = absf(to.cross(v.facing)) - circle
	return x * x + y * y < circle * circle * 0.8


## Whether it can swing round to `aim` in one forward curve.
static func _room(map: GameMap, v: CombatVehicle, at: Vector2, aim: Vector2, end: float) -> bool:
	var nose: Vector2 = v.facing * end
	var side: Vector2 = nose.orthogonal()
	if side.dot(aim) < 0.0:
		side = -side
	var r: float = v.wheels.x
	var a: Vector2 = at + (nose + side) * r
	var b: Vector2 = at + side * r * 2.0
	return Traffic.line_ok(map, at, at + nose * r, true) and Traffic.line_ok(map, at + nose * r, a, true) and Traffic.line_ok(map, a, b, true)


## Rolls `step` metres along the hull (below 0: backwards) while it turns
## towards `way`; false when that is ground it cannot enter.
static func _roll(world: SoldierWorld, v: CombatVehicle, way: Vector2, step: float) -> bool:
	var was: Vector2 = v.facing
	var turn: Vector2 = SoldierRules.HULL_TURN
	var axle: float = v.wheels.y
	if v.wheels.x > 0.0:
		var a: float = absf(step) / v.wheels.x
		turn = Vector2(1.0 - a * a * 0.5, a)
	var facing: Vector2 = SoldierCombat.turn(was, way, turn)
	var at: Vector2 = v.ground_pos()
	# The hull turns about its rear axles, which follow the wheels.
	var to: Vector2 = at + (facing - was) * axle + facing * step
	if v.gear > 0.0 and step != 0.0:
		var ahead: Vector2 = way * signf(step)
		var off: Vector2 = Vector2(-facing.y, facing.x)
		to += off * clampf(ahead.dot(off), -1.0, 1.0) * absf(step) * DRIFT
	if v.wheels.x > 0.0:
		v.lock = clampf(was.cross(facing) / maxf(turn.y, 0.0001), -1.0, 1.0) * (1.0 if step >= 0.0 else -1.0) if step != 0.0 else v.lock
	if not _place(world, v, to):
		# Tracks still turn on the spot.
		if axle == 0.0:
			v.facing = facing
		return false
	v.facing = facing
	return true


## Moves it to `to` if it may step there.
static func _place(world: SoldierWorld, v: CombatVehicle, to: Vector2) -> bool:
	var c0: Vector2i = world.map.cell_of_m(v.ground_pos())
	var c1: Vector2i = world.map.cell_of_m(to)
	if c1 != c0:
		if not world.map.in_bounds(c1) or (Movement.passable(world.map, c0, true) and not Movement.can_step(world.map, c0, c1, true)):
			return false
	v.set_ground(to, world.ground_height(c1))
	v.strayed = true
	return true


## Something it cannot enter is before it: wheels try the other way, and after
## a while either gets help.
static func _blocked(world: SoldierWorld, v: CombatVehicle) -> void:
	v.blocked += SoldierRules.TICK_SEC
	v.line_cell = Vector2i(-1, -1)
	v.steer = Vector2.ZERO
	if v.wheels.x > 0.0:
		v.gear = -v.gear
		v.leg_left = v.wheels.x * LEG * 0.6
		v.blocked += ASSIST_AFTER_SEC * 0.3
	if v.blocked >= ASSIST_AFTER_SEC:
		v.blocked = 0.0
		v.gear = 1.0
		v.assist_until = world.tick + roundi(ASSIST_SEC * SoldierRules.TICK_RATE)


## Last resort: slowly straight towards its line whatever way it points, by
## the middle of its cell when a corner is in between.
static func _slide(world: SoldierWorld, v: CombatVehicle, aim: Vector2, step: float, end: float) -> void:
	v.speed = 0.0
	var at: Vector2 = v.ground_pos()
	if not Traffic.line_ok(world.map, at, v.path[v.path_index], true):
		var middle: Vector2 = (Vector2(world.map.cell_of_m(at)) + Vector2(0.5, 0.5)) * world.map.config.meters_per_cell
		if at.distance_to(middle) > step:
			aim = (middle - at).normalized()
	v.facing = SoldierCombat.turn(v.facing, aim * end, SoldierRules.HULL_TURN)
	_place(world, v, at + aim * step)


## Turns a standing vehicle to look along `way`; true once it does. Wheeled
## ones shuffle forward and back.
static func face(world: SoldierWorld, v: CombatVehicle, way: Vector2) -> bool:
	v.faced_tick = world.tick
	if v.wheels.x <= 0.0:
		v.facing = SoldierCombat.turn(v.facing, way, SoldierRules.HULL_TURN)
		return v.facing.is_equal_approx(way)
	if v.facing.is_equal_approx(way):
		v.speed = 0.0
		return true
	var dt: float = SoldierRules.TICK_SEC
	v.leg_left -= absf(v.speed) * dt
	if v.leg_left <= 0.0:
		v.gear = -v.gear
		v.leg_left = SHUFFLE_LEG_M
	v.speed = move_toward(v.speed, SHUFFLE_MPS * v.gear, SHUFFLE_MPS * 3.0 * dt)
	if not _roll(world, v, way, v.speed * dt):
		v.speed = 0.0
		v.gear = -v.gear
		v.leg_left = SHUFFLE_LEG_M
		v.blocked += dt
		if v.blocked >= 0.2:
			# Walled in on both ends.
			v.blocked = 0.0
			v.facing = SoldierCombat.turn(v.facing, way, SoldierRules.HULL_TURN)
	return v.facing.is_equal_approx(way)


## `from` moved towards `to`, by at most `up` when that is faster, `down` when slower.
static func _towards(from: float, to: float, up: float, down: float) -> float:
	return move_toward(from, to, up if absf(to) > absf(from) and from * to >= 0.0 else down)
