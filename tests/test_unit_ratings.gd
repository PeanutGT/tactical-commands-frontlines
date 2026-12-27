extends TestCase
## What the unit cards say about each type (UnitRatings) follows the numbers
## the match uses.

const R: Dictionary = {&"infantry": UnitRatings.Role.ANTI_INFANTRY, &"javelin": UnitRatings.Role.ANTI_ARMOR,
	&"tank": UnitRatings.Role.ASSAULT, &"mortar": UnitRatings.Role.ARTILLERY, &"scout_car": UnitRatings.Role.RECON,
	&"apc": UnitRatings.Role.TRANSPORT, &"aa_vehicle": UnitRatings.Role.ANTI_AIR, &"bridge_layer": UnitRatings.Role.ENGINEER}


func test_every_ground_type_is_rated() -> void:
	for order: StringName in Card.deploy_ids():
		for id: StringName in DeployOrder.class_types(order):
			var r: UnitRatings = UnitRatings.of(id)
			check(r != null, "%s rated" % id)
			check(r.weak_to.size() <= UnitRatings.MAX_WEAK, "%s: few weak signs" % id)
			var armed: bool = r.attack.max() > 0.0
			check_eq(r.good.max() > 0, armed, "%s: an armed type is good at something" % id)
	check(UnitRatings.of(&"attack_heli") == null, "no aircraft")


func test_roles() -> void:
	for id: StringName in R:
		check_eq(UnitRatings.of(id).role, R[id], "role of %s" % id)


func test_counters() -> void:
	check(UnitRatings.of(&"javelin").good[UnitRatings.Target.HEAVY] == 2, "missiles beat heavy armour")
	check(UnitRatings.of(&"tank").weak_to.has(UnitRatings.Role.ANTI_ARMOR), "and tanks fear them")
	check_eq(UnitRatings.of(&"sniper").attack[UnitRatings.Target.HEAVY], 0.0, "a sniper cannot shoot at tanks")
	check_eq(UnitRatings.of(&"aa_vehicle").attack.max(), 0.0, "nor an anti-air vehicle at the ground")


func test_guns_and_numbers_are_the_match_s() -> void:
	var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/gaotai"), 1)
	for id: StringName in [&"infantry", &"conscripts", &"sniper", &"javelin"]:
		var t: UnitType = UnitType.of(id)
		var got: Array = UnitRatings.weapons(t).map(_gun)
		var want: Array = sim.spawn_squad(t, 0, Vector2i(10, 10)).soldiers.map(func(s: Soldier) -> Array: return _gun(s.weapon))
		check_eq(got, want, "guns of %s" % id)
	for id: StringName in [&"tank", &"ifv", &"mortar"]:
		var v: CombatVehicle = sim.squad_world().add_section(0, Vector2(300, 300), id)[0]
		var r: UnitRatings = UnitRatings.of(id)
		check_eq(r.speed_mps, v.speed_mps, "speed of %s" % id)
		check(absf(r.health - v.max_hp * UnitType.of(id).figures) < 0.1, "health of %s" % id)
		var want: Array = [_gun(v.weapon)] + ([_gun(v.mg)] if v.mg != null else [])
		check_eq(UnitRatings.weapons(UnitType.of(id)).slice(0, want.size()).map(_gun), want, "guns of %s" % id)


func _gun(w: SoldierWeapon) -> Array:
	return [w.name, w.range_m, w.damage, w.hit_near, w.hit_far, w.pierce]


func test_tooltip_builds_for_every_type() -> void:
	for order: StringName in Card.deploy_ids():
		for id: StringName in DeployOrder.class_types(order):
			var tip: UnitTip = UnitTip.make(id, 1)
			check(tip.get_child_count() >= 9, "%s has its bars" % id)
			tip.free()
