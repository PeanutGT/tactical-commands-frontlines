class_name SquadLoadout
extends RefCounted
## What each soldier of an infantry card carries (Peanut 2026-12-21, 2B:
## every infantry card has its own weapons). Rifle cards have riflemen, a
## machine gunner from three men and a medic from four (SoldierWorld
## add_squad); a weapon team's leader keeps a rifle and everyone else
## carries the card's weapon, scaled to the soldiers' world
## (SoldierWeapon.from_card). Some cards also shoot better or worse. Every
## weapon carries SoldierRules ammunition.

## Cards whose men are riflemen (the card weapon is the rifle itself).
const RIFLE_CARDS: Array[StringName] = [&"infantry", &"conscripts", &"mech_infantry", &"sf_recon"]
## Weapon teams where every man carries the card weapon, leader included.
const ALL_CARRY: Array[StringName] = [&"sniper"]
## Hit chance multiplier of the whole squad (both ends of the range).
const ACCURACY: Dictionary[StringName, float] = {&"conscripts": 0.7, &"sf_recon": 1.3, &"sniper": 1.0}

## Weapon teams whose rounds are rockets or missiles.
const FLIGHT: Dictionary[StringName, SoldierWeapon.Flight] = {&"javelin": SoldierWeapon.Flight.GUIDED,
	&"loitering": SoldierWeapon.Flight.GUIDED, &"bazooka": SoldierWeapon.Flight.ROCKET, &"thermobaric": SoldierWeapon.Flight.ROCKET}


static func is_rifle_card(card: StringName) -> bool:
	return RIFLE_CARDS.has(card)


## Gives `sq`'s soldiers their card's weapons.
static func apply(sq: Squad) -> void:
	var card: StringName = sq.type.id
	if card == UnitType.VILLAGERS:
		for s: Soldier in sq.soldiers:
			s.weapon = SoldierWeapon.none()
		return
	var acc: float = ACCURACY.get(card, 1.0)
	var special: bool = not is_rifle_card(card) and sq.type.weapon != null
	for s: Soldier in sq.soldiers:
		if special and (s.slot > 0 or ALL_CARRY.has(card)):
			s.weapon = SoldierWeapon.from_card(sq.type.weapon)
			s.weapon.flight = FLIGHT.get(card, s.weapon.flight)
			s.role = Soldier.Role.RIFLE
		var rounds: int = SoldierRules.CARD_AMMO.get(card, SoldierRules.CARD_AMMO_DEFAULT) if s.weapon.name == &"main" \
			else SoldierRules.AMMO.get(s.weapon.name, SoldierRules.CARD_AMMO_DEFAULT)
		s.weapon.arm(rounds)
		if acc != 1.0:
			s.weapon.hit_near = minf(1.0, s.weapon.hit_near * acc)
			s.weapon.hit_far = minf(1.0, s.weapon.hit_far * acc)
