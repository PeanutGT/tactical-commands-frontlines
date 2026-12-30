class_name VehicleRide
extends RefCounted
## How one vehicle's model sits and moves in the 3D view, worked out from
## where it is drawn from frame to frame: how far its wheels or tracks have
## turned, the steering, the lie of the ground under it, and the body dipping
## when it brakes and leaning in a bend. Only the picture.

## Model metres of running gear in one cycle of vehicle_model.gdshader: two
## track links, or once round a tyre.
const TRACK_CYCLE_M: float = 0.9
const TYRE_CYCLE_M: float = 3.4
## Tracks lie this far out, tyres and tracks touch the ground this far to the
## front and back, as shares of half its width and length.
const GAUGE: float = 0.8
const REACH: float = 0.7
## Steepest it is drawn on (rise per run), and how fast it settles on new ground.
const STEEPEST: float = 0.7
const SETTLE: float = 9.0
## Front wheels' largest angle (radians) and how fast they get there.
const STEER_ANGLE: float = 0.55
const STEER_RATE: float = 7.0
## Dip and lean (rise per run) for each m/s² drawn, the most, and how quickly
## they follow.
const DIP: float = 0.006
const LEAN: float = 0.004
const SWAY_MAX: float = 0.045
const SWAY_RATE: float = 6.0

## Turned so far, 0..1 of a cycle, and the steering angle.
var left: float = 0.0
var right: float = 0.0
var steer: float = 0.0
## Up of the ground under it, as (rise ahead, rise to the right) per run.
var slope: Vector2 = Vector2.ZERO
var lift: float = 0.0
## The body's own (dip, lean).
var sway: Vector2 = Vector2.ZERO

var _at: Vector2 = Vector2.INF
var _way: Vector2 = Vector2.RIGHT
var _speed: float = 0.0
## Where the ground was last looked at, and what it was like there.
var _felt_at: Vector2 = Vector2.INF
var _felt_way: Vector2 = Vector2.ZERO
var _ground: Vector2 = Vector2.ZERO
var _ground_lift: float = 0.0


## Drawn at `at` (metres) along `way` now; `half` its half size in metres,
## `scale` how much bigger than life its model is, `lock` -1..1 the wheels'
## turn, `mpc` metres a cell.
func update(at: Vector2, way: Vector2, half: Vector2, tyres: bool, lock: float, scale: float, field: HeightField, mpc: float, delta: float) -> void:
	var new: bool = _at == Vector2.INF or _at.distance_squared_to(at) > Soldiers3D.GLIDE_MAX_M * Soldiers3D.GLIDE_MAX_M
	if not new:
		var on: float = (at - _at).dot(way)
		var turn: float = _way.angle_to(way)
		var cycle: float = (TYRE_CYCLE_M if tyres else TRACK_CYCLE_M) * scale
		var differ: float = turn * half.y * GAUGE
		left = fposmod(left + (on + differ) / cycle, 1.0)
		right = fposmod(right + (on - differ) / cycle, 1.0)
		if delta > 0.0:
			var speed: float = lerpf(_speed, on / delta, 1.0 - exp(-12.0 * delta))
			var push: Vector2 = Vector2((speed - _speed) / delta * DIP, turn / delta * speed * LEAN)
			sway = sway.lerp(push.clampf(-SWAY_MAX, SWAY_MAX), 1.0 - exp(-SWAY_RATE * delta))
			_speed = speed
			steer = lerpf(steer, lock * STEER_ANGLE, 1.0 - exp(-STEER_RATE * delta))
	_at = at
	_way = way
	if _felt_at.distance_squared_to(at) > 0.01 or _felt_way.dot(way) < 0.9999 or _felt_at == Vector2.INF:
		_felt_at = at
		_felt_way = way
		_feel(at / mpc, way, half * REACH / mpc, field)
	var settle: float = 1.0 if new else 1.0 - exp(-SETTLE * delta)
	slope = slope.lerp(_ground, settle)
	lift = lerpf(lift, _ground_lift, settle)


## The ground under its four corners, in cells.
func _feel(c: Vector2, way: Vector2, reach: Vector2, field: HeightField) -> void:
	var side: Vector2 = Vector2(-way.y, way.x)
	var here: float = field.stand_at(c)
	var most: Vector2 = reach * STEEPEST
	var ahead: float = clampf(field.stand_at(c + way * reach.x) - here, -most.x, most.x)
	var back: float = clampf(field.stand_at(c - way * reach.x) - here, -most.x, most.x)
	var off: float = clampf(field.stand_at(c + side * reach.y) - here, -most.y, most.y)
	var near: float = clampf(field.stand_at(c - side * reach.y) - here, -most.y, most.y)
	_ground = Vector2((ahead - back) / (2.0 * reach.x), (off - near) / (2.0 * reach.y))
	# Across a dip it rides on its ends, over a crest on its middle.
	_ground_lift = maxf(0.0, (ahead + back) * 0.5)


## Up of its body, in the 3D view.
func up() -> Vector3:
	var s: Vector2 = slope + sway
	return Vector3(-_way.x * s.x + _way.y * s.y, 1.0, -_way.y * s.x - _way.x * s.y).normalized()


## A shot along `gun` rocks it back by `amount` (rise per run).
func kick(gun: Vector2, amount: float) -> void:
	sway += Vector2(gun.dot(_way), gun.dot(_way.orthogonal() * -1.0)) * amount


## INSTANCE_CUSTOM of vehicle_model.gdshader; `side` 0 own, 1 enemy, 2 wreck.
func custom(side: int) -> Color:
	return Color(left, right, steer, side)
