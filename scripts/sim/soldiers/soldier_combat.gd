class_name SoldierCombat
extends RefCounted
## Pure fire rules: hit chance and damage. No line of fire or penetration
## (soldiers_supply.md: cover, suppression and sight only).


## `range_mult` and `accuracy` are the shooter's group bonuses (1 for none);
## the chance never goes above 1.
static func hit_chance(w: SoldierWeapon, dist_m: float, shooter_suppression: float, target_stance: int, target_cover: float, target_moving: bool,
		range_mult: float = 1.0, accuracy: float = 1.0) -> float:
	var reach: float = w.range_m * range_mult
	if dist_m > reach:
		return 0.0
	var p: float = lerpf(w.hit_near, w.hit_far, clampf(dist_m / reach, 0.0, 1.0)) * accuracy
	p *= 1.0 - SoldierRules.SUPPRESS_ACCURACY * clampf(shooter_suppression, 0.0, SoldierRules.SUPPRESS_MAX) / SoldierRules.SUPPRESS_MAX
	p *= SoldierRules.STANCE_HIT[target_stance]
	p *= 1.0 - clampf(target_cover, 0.0, 1.0)
	if target_moving:
		p *= SoldierRules.MOVING_HIT
	return minf(p, 1.0)


## Against a vehicle with card armour `armor` (-1: the prototype's flat
## VEHICLE_ARMOR), each point the weapon falls short cuts it by ARMOR_K.
static func damage(w: SoldierWeapon, vs_vehicle: bool, armor: int = -1) -> float:
	if not vs_vehicle:
		return w.damage
	if armor < 0:
		return w.damage * SoldierRules.VEHICLE_ARMOR
	return w.damage / (1.0 + maxi(0, armor - w.pierce) * SoldierRules.ARMOR_K)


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
