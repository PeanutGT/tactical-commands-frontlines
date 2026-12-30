class_name VehicleTop
extends RefCounted
## What is seen moving on one vehicle's turret: the barrel running back at
## every shot of the main gun, the commander's hatch and the man in it, the
## roof gun turning to its target, and what becomes of the turret when the
## vehicle is lost. Only the picture; the parts are those of the detailed
## models (tools/blender/make_cars.py).

## The barrel is back after this many seconds and home again after so many more.
const BACK_SEC: float = 0.05
const HOME_SEC: float = 0.55
## The same for guns that fire bullets, which come one after the other.
const LIGHT_BACK_SEC: float = 0.02
const LIGHT_HOME_SEC: float = 0.13
## How far the hull rocks at a shot (rise per run, VehicleRide.sway).
const ROCK: float = 0.05
## The hatch opens when nothing has happened for this long, and moves so fast
## (shares a second).
const CALM_SEC: float = 6.0
const LID_RATE: float = 1.4
const LID_SHUT_RATE: float = 3.5
## Roof guns turn at most this fast, radians a second.
const PIVOT_RATE: float = 2.6
## One in so many lost vehicles throws its turret off; the others only have it
## lifted (TurretFlight).
const THROWN_ONE_IN: int = 3

## Types whose main gun throws rockets high up.
const ROCKET_CARS: Array[StringName] = [&"mrl"]

## How its turret goes once it is lost; null until then.
var flight: TurretFlight = null
var _lost_sec: float = 0.0
var recoil: float = 0.0
var open: float = 0.0
var pivot: float = 0.0
## Where the muzzles of the main gun and the roof gun were drawn (INF: not
## known), and in which frame.
var gun_at: Vector3 = Vector3.INF
var mg_at: Vector3 = Vector3.INF
var _drawn: int = -10

## Whether what it fires are rockets, with fire and smoke behind them.
var rockets: bool = false
## Whether the next shot, or the last while the gun runs back, is of the
## second muzzle of a vehicle that has two; whether this one has.
var _second: bool = false
var _twin: bool = false
var _fired: int = -1
var _since: float = INF
var _new: bool = true


## `turret`: which way it is drawn, `tick` the world's; returns whether the
## main gun has just fired a shot that rocks the vehicle.
func update(v: CombatVehicle, turret: Vector2, tick: int, delta: float) -> bool:
	var shot: bool = not _new and v.gun_tick != _fired
	var heavy: bool = kicks(v)
	if shot:
		_second = not _second
	_fired = v.gun_tick
	rockets = ROCKET_CARS.has(v.type.id)
	_since = 0.0 if shot else _since + delta
	recoil = back(_since) if heavy else back(_since, LIGHT_BACK_SEC, LIGHT_HOME_SEC)
	var calm: bool = is_calm(v, tick)
	var turn: float = turret.angle_to(v.mg_way) if v.mg != null and not v.dead and not calm else 0.0
	if _new:
		open = 1.0 if calm else 0.0
		pivot = turn
	else:
		open = move_toward(open, 1.0 if calm else 0.0, (LID_RATE if calm else LID_SHUT_RATE) * delta)
		pivot = rotate_toward(pivot, turn, PIVOT_RATE * delta)
	_new = false
	return shot and heavy


## How far back the barrel is, 0..1, `sec` after the shot.
static func back(sec: float, back_sec: float = BACK_SEC, home_sec: float = HOME_SEC) -> float:
	if sec < back_sec:
		return sec / back_sec
	var f: float = clampf((sec - back_sec) / home_sec, 0.0, 1.0)
	return 1.0 - f * f * (3.0 - 2.0 * f)


## Whether its main gun is one that rocks the vehicle.
static func kicks(v: CombatVehicle) -> bool:
	return v.weapon != null and (v.weapon.flight == SoldierWeapon.Flight.SHELL or v.weapon.flight == SoldierWeapon.Flight.LOB)


static func is_calm(v: CombatVehicle, tick: int) -> bool:
	var quiet: int = tick - ceili(CALM_SEC / SoldierRules.TICK_SEC)
	return not v.dead and not v.in_contact and not v.near_enemy and v.gun_tick < quiet and v.hurt_tick < quiet and v.aim_until <= tick


static func is_thrown(id: int) -> bool:
	return id % THROWN_ONE_IN == 0


## Where the turret of the lost `v` is in the space of its hull, `sec` after it
## was lost by the world's clock, which goes in ticks; `delta` of match time
## has passed since the last call. It stood at `start`.
func lost(v: CombatVehicle, model: UnitModels.Car, start: Transform3D, sec: float, delta: float) -> Transform3D:
	if flight == null:
		flight = TurretFlight.new(v.id, is_thrown(v.id), model, start)
		_lost_sec = sec - SoldierRules.TICK_SEC
	_lost_sec = clampf(_lost_sec + delta, sec - SoldierRules.TICK_SEC, sec)
	flight.run_to(_lost_sec)
	return flight.pose


## Its turret is drawn at `top` as `model`.
func draw(model: UnitModels.Car, top: Transform3D) -> void:
	_drawn = Engine.get_process_frames()
	_twin = model.gun2 != Vector3.ZERO
	gun_at = top * (model.gun2 if _twin and _second else model.gun) if model.gun != Vector3.ZERO else Vector3.INF
	# The shader turns to the right, a Basis to the left.
	mg_at = top * (model.mg + (model.mg_end - model.mg).rotated(Vector3.UP, -pivot)) if model.mg != Vector3.ZERO else gun_at


## Where a round leaves it, from the roof gun (the main one where there is
## none) or the main one; INF when it is not drawn in detail just now.
func muzzle(roof: bool) -> Vector3:
	if Engine.get_process_frames() - _drawn > 1:
		return Vector3.INF
	return mg_at if roof else gun_at


## INSTANCE_CUSTOM of vehicle_model.gdshader for a turret.
func custom(side: int) -> Color:
	return Color(-recoil if _twin and _second else recoil, open, pivot, side)
