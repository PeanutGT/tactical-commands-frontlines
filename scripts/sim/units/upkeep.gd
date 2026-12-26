class_name Upkeep
extends RefCounted
## What a side pays to keep its army (Peanut, 2026-12-27, after 文明帝國 VI):
## every unit on the field has a fixed upkeep by type, taken from the side's
## income for as long as it lives. The lightest are free, the strongest cost
## the most. Units in training, supply trucks, objects and the HQ pay
## nothing, and generals' bonuses do not change it. The net may be negative;
## with none left in store the side then gets no ammunition and no wounded
## back on their feet (Simulation.is_broke), but nobody is disbanded.
## Static rules only.

## Supply per minute for a whole card: a squad, or a full vehicle section,
## each of whose vehicles pays its share (starting values).
const PER_MINUTE: Dictionary[StringName, float] = {
	&"conscripts": 0.0,
	&"infantry": 0.1, &"scout_car": 0.12,
	&"mech_infantry": 0.2, &"sf_recon": 0.2, &"sniper": 0.2, &"bazooka": 0.2,
	&"recovery_vehicle": 0.2, &"apc": 0.24,
	&"javelin": 0.3, &"loitering": 0.3, &"thermobaric": 0.3, &"bridge_layer": 0.3,
	&"aa_vehicle": 0.4, &"light_tank": 0.4, &"mortar": 0.4, &"transport_heli": 0.4,
	&"ifv": 0.6, &"tank_destroyer": 0.6, &"spg": 0.6,
	&"tank": 0.8, &"mrl": 0.8, &"attack_heli": 1.0,
	&"heavy_tank": 1.2, &"breakthrough_tank": 1.5,
}


## Per minute for one card of type `id`; 0 for what is not a unit card.
static func of_card(id: StringName) -> float:
	return PER_MINUTE.get(id, 0.0)


## Per minute for `u` as it stands: a vehicle pays its share of its section.
static func of_unit(u: GroupUnit) -> float:
	var whole: float = of_card(u.type.id)
	return whole / maxi(1, u.type.figures) if u is CombatVehicle else whole


## Per minute for everything `side` has on the field.
static func of_side(sim: Simulation, side: int) -> float:
	var sum: float = 0.0
	for u: SimUnit in sim.units:
		if u.side == side and u.is_alive():
			sum += of_unit(u)
	if sim.soldier_world == null:
		return sum
	for sq: Squad in sim.soldier_world.squads:
		if sq.side == side and sq.is_alive():
			sum += of_unit(sq)
	for v: CombatVehicle in sim.soldier_world.vehicles:
		if v.side == side and not v.dead:
			sum += of_unit(v)
	return sum


## Per minute for what `side` has in training, due once it comes in.
static func of_training(sim: Simulation, side: int) -> float:
	var sum: float = 0.0
	for t: Training in sim.trainings:
		if t.side == side:
			sum += of_card(t.unit_type)
	return sum


## "免費" or "0.8/分", for one card of type `id`.
static func text(id: StringName) -> String:
	var v: float = of_card(id)
	return "免費" if v <= 0.0 else "%s/分" % String.num(v, 2)
