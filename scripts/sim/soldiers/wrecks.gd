class_name Wrecks
extends RefCounted
## What becomes of lost vehicles in the SoldierWorld. A wreck stands where it
## was hit, gives cover and stops shots and men. A vehicle with no room to go
## round it shoves it along, slowly, the heavier the easier. Against a wall,
## or after CRUSH_SEC of pushing, it is crushed. Shells break it up too, and
## what is left falls to pieces LAST_SEC after it was lost. From then on it is
## scrap on the ground (CombatVehicle.flat): in nobody's way, no cover.
##
## Static and deterministic.

const LAST_SEC: float = 240.0
const CRUSH_SEC: float = 4.0
## Shells that do this many times a vehicle's health break its wreck up.
const WORN: float = 1.0


## Called with Traffic.update.
static func update(world: SoldierWorld) -> void:
	for v: CombatVehicle in world.vehicles:
		if v.dead and not v.flat and (world.tick - v.dead_tick > LAST_SEC * SoldierRules.TICK_RATE or v.worn >= v.max_hp * WORN):
			v.flat = true


## `car` drives against `wreck`, `by` metres deep, `way` from it to the wreck.
## True when the wreck gives way, or is crushed.
static func press(world: SoldierWorld, car: CombatVehicle, wreck: CombatVehicle, way: Vector2, by: float) -> bool:
	wreck.pressed += 1
	if wreck.pressed * SoldierRules.VEHICLE_PUSH_TICKS >= CRUSH_SEC * SoldierRules.TICK_RATE:
		wreck.flat = true
		return true
	var mine: float = car.half.x * car.half.y
	var share: float = mine / (mine + wreck.half.x * wreck.half.y)
	if not world.shove(wreck, way * by * share):
		return false
	world.shove(car, -way * by * (1.0 - share) * 0.5)
	return true


## A shell of `damage` hits the wreck.
static func wear(v: CombatVehicle, damage: float) -> void:
	v.worn += damage
