class_name SoldierCombat
extends RefCounted
## Pure fire rules: hit chance and damage. No line of fire or penetration
## (soldiers_supply.md: cover, suppression and sight only).


static func hit_chance(w: SoldierWeapon, dist_m: float, shooter_suppression: float, target_stance: int, target_cover: float, target_moving: bool) -> float:
	if dist_m > w.range_m:
		return 0.0
	var p: float = lerpf(w.hit_near, w.hit_far, clampf(dist_m / w.range_m, 0.0, 1.0))
	p *= 1.0 - SoldierRules.SUPPRESS_ACCURACY * clampf(shooter_suppression, 0.0, SoldierRules.SUPPRESS_MAX) / SoldierRules.SUPPRESS_MAX
	p *= SoldierRules.STANCE_HIT[target_stance]
	p *= 1.0 - clampf(target_cover, 0.0, 1.0)
	if target_moving:
		p *= SoldierRules.MOVING_HIT
	return p


static func damage(w: SoldierWeapon, vs_vehicle: bool) -> float:
	return w.damage * SoldierRules.VEHICLE_ARMOR if vs_vehicle else w.damage
