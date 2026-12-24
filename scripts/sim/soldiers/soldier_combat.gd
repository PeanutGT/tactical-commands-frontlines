class_name SoldierCombat
extends RefCounted
## Pure fire rules: how good the shooter's aim is, and damage. Where the
## round then goes and what it meets is RoundFlight's and Gunnery's.


## `range_mult` and `accuracy` are the shooter's group bonuses (1 for none);
## the chance never goes above 1. `on_move`: the shooter is walking or
## driving. `levels`: elevation levels it stands above the target (negative
## below); high ground works as for card units (Simulation.HIGH_GROUND_*).
static func hit_chance(w: SoldierWeapon, dist_m: float, shooter_suppression: float, target_stance: int, target_cover: float, target_moving: bool,
		range_mult: float = 1.0, accuracy: float = 1.0, on_move: bool = false, levels: int = 0) -> float:
	var reach: float = w.range_m * range_mult
	if dist_m > reach + height_reach(levels):
		return 0.0
	var p: float = lerpf(w.hit_near, w.hit_far, clampf(dist_m / reach, 0.0, 1.0)) * accuracy
	p *= 1.0 - SoldierRules.SUPPRESS_ACCURACY * clampf(shooter_suppression, 0.0, SoldierRules.SUPPRESS_MAX) / SoldierRules.SUPPRESS_MAX
	p *= SoldierRules.STANCE_HIT[target_stance]
	p *= 1.0 - clampf(target_cover, 0.0, 1.0)
	if target_moving:
		p *= SoldierRules.MOVING_HIT
	if on_move:
		p *= SoldierRules.FIRE_ON_MOVE
	if levels > 0:
		p *= 1.0 + Simulation.HIGH_GROUND_DAMAGE_PER_LEVEL * mini(levels, Simulation.HIGH_GROUND_MAX_LEVELS)
	elif levels < 0:
		p *= Simulation.LOW_GROUND_DAMAGE
	return minf(p, 1.0)


## Metres of extra range from standing `levels` above the target.
static func height_reach(levels: int) -> float:
	return clampi(levels, 0, Simulation.HIGH_GROUND_MAX_LEVELS) * Simulation.HIGH_GROUND_RANGE_M


## Against a vehicle with card armour `armor` (-1: the prototype's flat
## VEHICLE_ARMOR), each point the weapon falls short cuts it by ARMOR_K.
static func damage(w: SoldierWeapon, vs_vehicle: bool, armor: int = -1) -> float:
	if not vs_vehicle:
		return w.damage
	if armor < 0:
		return w.damage * SoldierRules.VEHICLE_ARMOR
	return w.damage / (1.0 + maxi(0, armor - w.pierce) * SoldierRules.ARMOR_K)


## Armour a shot from direction `to_shooter` meets on a vehicle heading
## `facing` (unit vectors); -1 (the prototype's flat armour) stays.
static func armor_towards(armor: int, facing: Vector2, to_shooter: Vector2) -> int:
	if armor < 0:
		return armor
	var d: float = facing.dot(to_shooter)
	if d >= SoldierRules.FRONT_DOT:
		return armor
	return roundi(armor * (SoldierRules.REAR_ARMOR if d <= -SoldierRules.FRONT_DOT else SoldierRules.SIDE_ARMOR))


static func side_damage(facing: Vector2, to_shooter: Vector2) -> float:
	var d: float = facing.dot(to_shooter)
	if d >= SoldierRules.FRONT_DOT:
		return 1.0
	return SoldierRules.REAR_DAMAGE if d <= -SoldierRules.FRONT_DOT else SoldierRules.SIDE_DAMAGE


## `from` turned towards `to` by at most the angle whose (cosine, sine) is
## `step` (unit vectors).
static func turn(from: Vector2, to: Vector2, step: Vector2) -> Vector2:
	if from.dot(to) >= step.x:
		return to
	var s: float = step.y if from.cross(to) >= 0.0 else -step.y
	return Vector2(from.x * step.x - from.y * s, from.x * s + from.y * step.x).normalized()


## Damage of one hit after group bonuses: the shooter's firepower (and
## damage against infantry when the target is a soldier), the target's damage
## taken, and damage taken in the open when it has no cover.
static func shot_damage(w: SoldierWeapon, shooter: UnitMods, target: UnitMods, target_cover: float, vs_vehicle: bool,
		armor: int = -1) -> float:
	var amount: float = damage(w, vs_vehicle, armor) * shooter.mult(UnitMods.Stat.FIREPOWER)
	if not vs_vehicle:
		amount *= shooter.mult(UnitMods.Stat.DAMAGE_VS_INFANTRY)
	amount *= target.mult(UnitMods.Stat.DAMAGE_TAKEN)
	if target_cover <= 0.0:
		amount *= target.mult(UnitMods.Stat.DAMAGE_TAKEN_OPEN)
	return amount
