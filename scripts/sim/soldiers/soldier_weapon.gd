class_name SoldierWeapon
extends RefCounted
## A soldier's or vehicle's gun. Values come from SoldierRules.

## How its rounds fly (RoundFlight): bullets, solid shot and shells on a flat
## path, rockets, missiles that steer and dive, and shells lobbed high.
enum Flight { BULLET, SHELL, ROCKET, GUIDED, LOB }

var name: StringName = &""
var flight: Flight = Flight.BULLET
var range_m: float = 0.0
var damage: float = 0.0
var cooldown_sec: float = 1.0
## Hit chance at point blank and at max range (linear in between).
var hit_near: float = 0.0
var hit_far: float = 0.0
var suppress: float = 0.0
## Armour it goes through at full damage (card weapons; small arms 0).
var pierce: int = 0
var vs_soldiers: bool = true
var vs_vehicles: bool = true
## Blast radius around a hit soldier; others in it take damage falling off
## to nothing at the edge (0: the hit man only).
var splash_m: float = 0.0
## Lobs over obstacles at whatever its side sees, halted only, and not at
## targets closer than min_range_m.
var indirect: bool = false
var min_range_m: float = 0.0
## Rounds carried when full (Peanut 2026-12-21, 3B: shots use ammunition,
## supply refills it); 0 for never running out (the prototype).
var max_ammo: int = 0
var ammo: int = 0


## Fills up with `rounds` and keeps count from now on.
func arm(rounds: int) -> void:
	max_ammo = rounds
	ammo = rounds


func can_fire() -> bool:
	return max_ammo <= 0 or ammo > 0


func spend() -> void:
	if max_ammo > 0:
		ammo = maxi(0, ammo - 1)


## Share of a full load left (1 for unlimited).
func ammo_share() -> float:
	return float(ammo) / max_ammo if max_ammo > 0 else 1.0


## Takes `rounds` more, up to a full load.
func refill(rounds: int) -> void:
	if max_ammo > 0:
		ammo = mini(max_ammo, ammo + rounds)


## A card vehicle's main gun on the soldiers' scale (SoldierRules CARD_*).
static func from_card(w: Weapon) -> SoldierWeapon:
	var out: SoldierWeapon = make(&"main", w.range_m * SoldierRules.CARD_RANGE_SCALE, w.damage * SoldierRules.CARD_DAMAGE_SCALE,
		w.cooldown_sec, SoldierRules.MAIN_GUN_HIT_NEAR, SoldierRules.MAIN_GUN_HIT_FAR, w.suppression)
	out.pierce = w.penetration
	out.splash_m = w.splash_m * SoldierRules.CARD_RANGE_SCALE
	if w.indirect:
		# Its misses burst too, so the blast keeps the card's own size.
		out.indirect = true
		out.min_range_m = SoldierRules.INDIRECT_MIN_M
		out.splash_m = w.splash_m
	if w.indirect:
		out.flight = Flight.LOB
	elif w.penetration >= SoldierWorld.MG_FROM_PIERCE or w.splash_m > 0.0:
		out.flight = Flight.SHELL
	out.vs_soldiers = w.targets == Weapon.Targets.GROUND or w.targets == Weapon.Targets.INFANTRY_ONLY
	out.vs_vehicles = w.targets == Weapon.Targets.GROUND or w.targets == Weapon.Targets.ARMOR_ONLY
	return out


static func make(p_name: StringName, p_range: float, p_damage: float, p_cooldown: float, p_near: float, p_far: float, p_suppress: float) -> SoldierWeapon:
	var w: SoldierWeapon = SoldierWeapon.new()
	w.name = p_name
	w.range_m = p_range
	w.damage = p_damage
	w.cooldown_sec = p_cooldown
	w.hit_near = p_near
	w.hit_far = p_far
	w.suppress = p_suppress
	return w


## Empty hands (villagers).
static func none() -> SoldierWeapon:
	var w: SoldierWeapon = make(&"none", 0.0, 0.0, 1.0, 0.0, 0.0, 0.0)
	w.vs_soldiers = false
	w.vs_vehicles = false
	return w


static func rifle() -> SoldierWeapon:
	return make(&"rifle", SoldierRules.RIFLE_RANGE_M, SoldierRules.RIFLE_DAMAGE, SoldierRules.RIFLE_COOLDOWN_SEC,
		SoldierRules.RIFLE_HIT_NEAR, SoldierRules.RIFLE_HIT_FAR, SoldierRules.RIFLE_SUPPRESS)


static func machine_gun() -> SoldierWeapon:
	return make(&"mg", SoldierRules.MG_RANGE_M, SoldierRules.MG_DAMAGE, SoldierRules.MG_COOLDOWN_SEC,
		SoldierRules.MG_HIT_NEAR, SoldierRules.MG_HIT_FAR, SoldierRules.MG_SUPPRESS)


static func vehicle_mg() -> SoldierWeapon:
	return make(&"vehicle_mg", SoldierRules.VEHICLE_MG_RANGE_M, SoldierRules.VEHICLE_MG_DAMAGE, SoldierRules.VEHICLE_MG_COOLDOWN_SEC,
		SoldierRules.VEHICLE_MG_HIT_NEAR, SoldierRules.VEHICLE_MG_HIT_FAR, SoldierRules.VEHICLE_MG_SUPPRESS)
