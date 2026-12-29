extends TestCase
## Field objects and blueprints (docs/core_redesign.md section 7): infantry
## is told to build one, for supply and without a card; the blueprint goes
## down in the side's own zone, infantry on the spot build it, an unfinished
## one does nothing and breaks easily, and a finished one is an influence
## source with its own effect.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"pppppp........................",
	"pppppp........................",
	"pppppp........................",
	"pppppp........................",
	"..............................",
	"..............................",
	"..............................",
	"..........................eeee",
	"..........................eeee",
	"..........................eeee",
]
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin"]


func _sim(rows: Array[String] = ROWS) -> Simulation:
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.supply_cap = 30
	var sim: Simulation = Simulation.new(map, 3)
	sim.setup_side(P, DeckStore.starter(8))
	sim.setup_side(E, DeckStore.ai_deck(8))
	return sim


func _run(sim: Simulation, ticks: int) -> void:
	for i: int in ticks:
		sim.step()


func _sec(s: float) -> int:
	return roundi(s * Simulation.TICK_RATE)


## A blueprint of the player's at `cell`, with nobody sent to it.
func _place(sim: Simulation, id: StringName, cell: Vector2i) -> SimUnit:
	return ObjectWorks.place(sim, P, id, cell)


func _order(sim: Simulation, ids: Array[int], id: StringName, cell: Vector2i) -> void:
	sim.issue(SimCommand.build_object(P, PackedInt32Array(ids), id, cell))
	sim.step()


## An object of `side` at `cell`, already built.
func _built(sim: Simulation, card: StringName, cell: Vector2i, side: int = P) -> SimUnit:
	var u: SimUnit = ObjectWorks.place(sim, side, card, cell)
	ObjectWorks.finish(sim, u)
	return u


func _infantry(sim: Simulation, cell: Vector2i, side: int = P) -> SimUnit:
	return sim.spawn(UnitType.of(&"infantry"), side, cell)


func _near(actual: float, expected: float, eps: float, msg: String) -> void:
	check(absf(actual - expected) <= eps, "%s: got %s, want %s" % [msg, actual, expected])


func _objects(sim: Simulation) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if u.type.is_object():
			out.append(u)
	return out


# --- Orders ---------------------------------------------------------------------

func test_objects_are_no_cards() -> void:
	var ids: Array[StringName] = FieldObject.ids()
	check_eq(ids.size(), 7, "seven objects")
	for id: StringName in ids:
		check(not Card.pool().has(id), "no card for %s" % id)
		check(FieldObject.cost(id) >= 1 and FieldObject.cost(id) <= 4, "%s costs 1-4" % id)
		check(FieldObject.display_name(id) != "", "%s has a name" % id)
	for id: StringName in [&"obj_camp", &"obj_mg", &"obj_at_gun", &"obj_obs_post", &"obj_hospital", &"obj_wire", &"obj_comm"]:
		check(ids.has(id), "has %s" % id)
	check(not DeckStore.starter(12).any(FieldObject.is_object) and not DeckStore.ai_deck(12).any(FieldObject.is_object), "none in the ready decks")


func test_a_saved_deck_with_object_cards_keeps_its_other_cards() -> void:
	var old: Array[StringName] = [&"obj_camp", &"smoke", &"deploy_heavy", &"obj_mg", &"artillery", &"deploy_light", &"barrage", &"field_mend"]
	var now: Array[StringName] = DeckStore.mended(old, 8)
	check_eq(Card.validate_deck(now, 8), "", "legal again")
	for id: StringName in old:
		check(Card.is_support(id) == now.has(id), "%s" % id)
	check_eq(DeckStore.mended(now, 8), now, "a legal deck stays as it is")


func test_a_squad_builds_on_order_for_supply_without_a_card() -> void:
	for id: StringName in FieldObject.ids():
		var sim: Simulation = _sim()
		var s: SideState = sim.sides[P]
		var hand: Array[StringName] = s.hand.duplicate()
		var sq: Squad = sim.field_card(&"infantry", P, Vector2i(1, 1)) as Squad
		sim.step()
		s.supply = 10.0
		_order(sim, [sq.id], id, Vector2i(5, 3))
		check_eq(_objects(sim).size(), 1, "%s blueprint placed" % id)
		if _objects(sim).is_empty():
			continue
		var u: SimUnit = _objects(sim)[0]
		check(u.is_blueprint() and u.side == P and u.cell() == Vector2i(5, 3), "own blueprint on the spot")
		check(u.hp < u.type.max_hp * 0.5, "a blueprint has little health")
		_near(s.supply, 10.0 - FieldObject.cost(id) + sim.supply_rate(P) * Simulation.TICK_SEC, 0.01, "%s paid" % id)
		check_eq(s.hand, hand, "the hand is untouched")
		_run(sim, _sec(45.0))
		check(not u.is_blueprint(), "the squad walked over and built %s" % id)
		check_eq(s.hand, hand, "and no card came back")


func test_building_needs_infantry_supply_and_room() -> void:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(1, 1)) as Squad
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(3, 1)) as CombatVehicle
	var foe: Squad = sim.field_card(&"infantry", E, Vector2i(27, 8)) as Squad
	sim.step()
	var s: SideState = sim.sides[P]
	s.supply = 10.0
	var ask: Callable = func(id: int, object: StringName, cell: Vector2i) -> Simulation.Deploy:
		return ObjectWorks.can_order(sim, P, PackedInt32Array([id]), object, cell)
	check_eq(ask.call(sq.id, &"obj_mg", Vector2i(2, 2)), Simulation.Deploy.OK, "own spawn zone")
	check_eq(ask.call(sq.id, &"obj_mg", Vector2i(15, 5)), Simulation.Deploy.BAD_PLACE, "no man's land")
	check_eq(ask.call(sq.id, &"obj_mg", Vector2i(27, 8)), Simulation.Deploy.BAD_PLACE, "enemy spawn")
	check_eq(ask.call(tank.id, &"obj_mg", Vector2i(2, 2)), Simulation.Deploy.BAD_UNIT, "tanks do not build")
	check_eq(ask.call(foe.id, &"obj_mg", Vector2i(2, 2)), Simulation.Deploy.BAD_UNIT, "nor the enemy's infantry")
	_order(sim, [tank.id], &"obj_mg", Vector2i(2, 2))
	check(_objects(sim).is_empty(), "refused orders place nothing")
	s.supply = 1.0
	check_eq(ask.call(sq.id, &"obj_camp", Vector2i(2, 2)), Simulation.Deploy.NO_SUPPLY, "short of supply")
	_order(sim, [sq.id], &"obj_camp", Vector2i(2, 2))
	check(_objects(sim).is_empty() and s.supply >= 1.0, "and cost nothing")
	s.supply = 10.0
	_built(sim, &"obj_obs_post", Vector2i(2, 2))
	check_eq(ask.call(sq.id, &"obj_camp", Vector2i(3, 2)), Simulation.Deploy.BAD_PLACE, "too close to another object")
	check_eq(ask.call(sq.id, &"obj_camp", Vector2i(5, 0)), Simulation.Deploy.OK, "far enough away")


func test_the_nearest_two_squads_go_and_the_rest_stay() -> void:
	var sim: Simulation = _sim()
	var ids: Array[int] = []
	for x: int in [0, 1, 2]:
		ids.append((sim.field_card(&"infantry", P, Vector2i(x * 2, 0)) as Squad).id)
	sim.step()
	sim.sides[P].supply = 10.0
	var crew: PackedInt32Array = ObjectWorks.builders(sim, P, PackedInt32Array(ids), Vector2i(5, 3))
	check_eq(crew, PackedInt32Array([ids[2], ids[1]]), "the nearest two")
	var stood: Vector2 = sim.world_cells(sim.squad(ids[0]))
	_order(sim, ids, &"obj_mg", Vector2i(5, 3))
	_run(sim, _sec(30.0))
	check(not _objects(sim)[0].is_blueprint(), "built")
	check(sim.world_cells(sim.squad(ids[0])).distance_to(stood) < 1.0, "the third stayed")


func test_a_squad_in_a_house_comes_out_to_build() -> void:
	var rows: Array[String] = ROWS.duplicate()
	rows[1] = "p#pppp........................"
	var sim: Simulation = _sim(rows)
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(2, 2)) as Squad
	sim.step()
	sim.issue(SimCommand.garrison(P, PackedInt32Array([sq.id]), Vector2i(1, 1)))
	_run(sim, _sec(20.0))
	check(sq.housed != null, "inside first")
	sim.sides[P].supply = 10.0
	_order(sim, [sq.id], &"obj_mg", Vector2i(3, 2))
	_run(sim, _sec(30.0))
	check(sq.housed == null and not _objects(sim)[0].is_blueprint(), "came out and built it")


# --- Blueprints -------------------------------------------------------------------

func test_blueprint_without_infantry_stays_unbuilt_and_does_nothing() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _place(sim, &"obj_mg", Vector2i(5, 3))
	var foe: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(8, 3))
	foe.stance = SimUnit.Stance.HOLD_FIRE
	var full: float = foe.hp
	_run(sim, _sec(12.0))
	check(u.is_blueprint(), "nobody builds it")
	check_eq(foe.hp, full, "an unfinished nest does not fire")
	check(not ObjectWorks.sources(sim).any(func(src: InfluenceSource) -> bool: return src.side == P and src.strength == InfluenceRules.OBJECT_STRENGTH),
		"an unfinished object pushes no influence")


func test_infantry_on_the_spot_builds_it_in_eight_seconds() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _place(sim, &"obj_obs_post", Vector2i(3, 3))
	_infantry(sim, Vector2i(4, 3))
	_run(sim, _sec(FieldObject.BUILD_SEC) - 5)
	check(u.is_blueprint(), "not done before 8 s")
	_run(sim, 10)
	check(not u.is_blueprint(), "done after 8 s")
	_near(u.hp, u.type.max_hp, 0.01, "full health once built")


func test_two_infantry_build_twice_as_fast() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _place(sim, &"obj_obs_post", Vector2i(3, 3))
	_infantry(sim, Vector2i(4, 3))
	_infantry(sim, Vector2i(2, 3))
	_run(sim, _sec(FieldObject.BUILD_SEC * 0.5) + 2)
	check(not u.is_blueprint(), "two infantry take half the time")


func test_far_infantry_does_not_build() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _place(sim, &"obj_obs_post", Vector2i(1, 1))
	_infantry(sim, Vector2i(5, 3))
	_run(sim, _sec(FieldObject.BUILD_SEC) + 10)
	check(u.is_blueprint(), "a squad 100 m off does not build")


func test_blueprint_breaks_easily() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _place(sim, &"obj_camp", Vector2i(3, 3))
	_near(sim.damage_taken(u), FieldObject.BLUEPRINT_DAMAGE_TAKEN, 0.001, "a blueprint takes double damage")
	sim.support_strike(E, u, u.hp * 2.0, 99, 0.0, false, Vector2i(10, 3))
	sim.step()
	check(not sim.units.has(u), "destroyed")


func test_destroyed_object_leaves_the_cards_alone() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[P]
	var deck: Array[StringName] = s.deck.duplicate()
	var u: SimUnit = _built(sim, &"obj_mg", Vector2i(3, 3))
	_near(sim.damage_taken(u), 1.0, 0.001, "a built object takes normal damage")
	u.hp = 0.0
	sim.step()
	check(not sim.units.has(u), "gone")
	check_eq(s.deck, deck, "nothing added to the deck")


# --- Effects ------------------------------------------------------------------------

func test_built_mg_position_fires_at_enemies() -> void:
	var sim: Simulation = _sim()
	_built(sim, &"obj_mg", Vector2i(5, 3))
	var foe: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(9, 3))
	foe.stance = SimUnit.Stance.HOLD_FIRE
	var full: float = foe.hp
	_run(sim, _sec(5.0))
	check(foe.hp < full, "the nest shoots")


func test_built_at_gun_hits_armour_only() -> void:
	var t: UnitType = FieldObject.type_of(&"obj_at_gun")
	check(t.weapon != null and t.weapon.targets == Weapon.Targets.ARMOR_ONLY, "anti-tank gun")
	check(t.weapon.penetration >= 18, "goes through tank armour")


func test_observation_post_sees_far() -> void:
	var sim: Simulation = _sim()
	var post: SimUnit = _built(sim, &"obj_obs_post", Vector2i(5, 3))
	var foe: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(5 + 14, 3))
	foe.stance = SimUnit.Stance.HOLD_FIRE
	_run(sim, 8)
	check(sim.vision.sees(P, foe), "a built post spots an enemy 280 m off")
	var sim2: Simulation = _sim()
	ObjectWorks.place(sim2, P, &"obj_obs_post", Vector2i(5, 3))
	var foe2: SimUnit = sim2.spawn(UnitType.infantry(), E, Vector2i(5 + 14, 3))
	_run(sim2, 8)
	check(not sim2.vision.sees(P, foe2), "a blueprint sees nothing")
	check(post.type.vision_m > UnitType.infantry().vision_m * 2.0, "sees much further than infantry")


func test_enemy_objects_are_hidden_by_fog() -> void:
	var sim: Simulation = _sim()
	var nest: SimUnit = _built(sim, &"obj_mg", Vector2i(27, 8), E)
	_run(sim, 8)
	check(not sim.vision.sees(P, nest), "an enemy object nobody sees stays hidden")
	check(sim.vision.sees(E, nest), "its own side knows it")


func test_field_camp_is_a_supply_source_and_deploy_point() -> void:
	var rows: Array[String] = widen_rows(ROWS, 15, 50)
	var sim: Simulation = _sim(rows)
	var far: Vector2i = Vector2i(55, 5)
	_run(sim, _sec(4.0))
	check(not sim.supply.in_supply(P, far), "far out of supply at first")
	check(not sim.deploy_cell_ok(P, far + Vector2i(1, 0), false), "no deploying out there")
	var camp: SimUnit = _built(sim, &"obj_camp", far)
	_run(sim, _sec(4.0))
	check(sim.supply.in_supply(P, far + Vector2i(3, 0)), "the camp hands out supply")
	check(sim.deploy_cell_ok(P, far + Vector2i(1, 0), false), "units may deploy next to the camp")
	check(not sim.deploy_cell_ok(P, far + Vector2i(12, 0), false), "but not 240 m away")
	camp.hp = 0.0
	_run(sim, _sec(4.0))
	check(not sim.supply.in_supply(P, far + Vector2i(3, 0)), "supply goes with it")


func test_field_hospital_heals_infantry_nearby() -> void:
	var sim: Simulation = _sim()
	_built(sim, &"obj_hospital", Vector2i(3, 3))
	var near: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 3))
	var far: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(20, 3))
	near.hp = 50.0
	far.hp = 50.0
	_run(sim, _sec(5.0))
	check(near.hp > 50.0 + 5.0, "heals 2%% a second nearby")
	check_eq(far.hp, 50.0, "not far away")
	var sim2: Simulation = _sim()
	ObjectWorks.place(sim2, P, &"obj_hospital", Vector2i(3, 3))
	var hurt: SimUnit = sim2.spawn(UnitType.infantry(), P, Vector2i(5, 3))
	hurt.hp = 50.0
	_run(sim2, _sec(5.0))
	check_eq(hurt.hp, 50.0, "an unfinished hospital heals nobody")


func _mean_hp(sq: Squad) -> float:
	var sum: float = 0.0
	for s: Soldier in sq.soldiers:
		sum += s.hp
	return sum / sq.soldiers.size()


func test_field_hospital_heals_the_men_of_a_squad() -> void:
	var sim: Simulation = _sim()
	_built(sim, &"obj_hospital", Vector2i(3, 3))
	var near: Squad = sim.field_card(&"infantry", P, Vector2i(5, 3)) as Squad
	var far: Squad = sim.field_card(&"infantry", P, Vector2i(20, 3)) as Squad
	var enemy: Squad = sim.field_card(&"infantry", E, Vector2i(3, 5)) as Squad
	enemy.soldiers[0].hp = 40.0
	for sq: Squad in [near, far]:
		for s: Soldier in sq.soldiers:
			s.hp = 40.0
	near.soldiers[0].hp = SoldierRules.SOLDIER_HP - 0.5
	ObjectWorks.heal_squads(sim, ObjectWorks.built(sim, P, &"obj_hospital"))
	_near(near.soldiers[1].hp, 42.0, 0.001, "2% of full health a second")
	_near(near.soldiers[0].hp, SoldierRules.SOLDIER_HP, 0.001, "never past full")
	_near(_mean_hp(far), 40.0, 0.001, "not far away")
	_near(enemy.soldiers[0].hp, 40.0, 0.001, "not the enemy")


func test_field_hospital_heals_squads_as_the_match_runs() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = ObjectWorks.place(sim, P, &"obj_hospital", Vector2i(3, 3))
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(8, 3)) as Squad
	for s: Soldier in sq.soldiers:
		s.hp = 40.0
	u.build_left = 1000000.0
	_run(sim, _sec(3.0))
	_near(_mean_hp(sq), 40.0, 0.001, "an unfinished hospital heals nobody")
	ObjectWorks.finish(sim, u)
	_run(sim, _sec(10.0))
	_near(_mean_hp(sq), 60.0, 2.1, "ten seconds, a fifth of full health")


func test_field_hospital_gets_the_wounded_up_but_not_the_dead() -> void:
	var sim: Simulation = _sim()
	_built(sim, &"obj_hospital", Vector2i(3, 3))
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(5, 3)) as Squad
	for s: Soldier in sq.soldiers:
		if s.role == Soldier.Role.MEDIC:
			sim.soldier_world.kill(s)
	var men: Array[Soldier] = []
	for s: Soldier in sq.soldiers:
		if s.is_ok():
			men.append(s)
	sim.soldier_world.kill(men[0])
	for i: int in range(1, 4):
		sim.soldier_world.wound(men[i])
	_run(sim, _sec(FieldObject.HOSPITAL_RAISE_SEC * 3.0) + 1)
	for i: int in range(1, 4):
		check(men[i].is_ok(), "wounded man %d is up" % i)
	check_eq(men[0].state, Soldier.State.DEAD, "the dead stay dead")


func test_field_hospital_waits_until_the_squad_is_left_alone() -> void:
	var sim: Simulation = _sim()
	_built(sim, &"obj_hospital", Vector2i(3, 3))
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(5, 3)) as Squad
	sim.soldier_world.damage(sq.soldiers[0], 50.0)
	_run(sim, _sec(FieldObject.HOSPITAL_CALM_SEC) - 1)
	_near(sq.soldiers[0].hp, SoldierRules.SOLDIER_HP - 50.0, 0.001, "just hit")
	_run(sim, _sec(3.0))
	check(sq.soldiers[0].hp > SoldierRules.SOLDIER_HP - 50.0, "heals once left alone")


func test_comm_station_strengthens_squads_and_vehicles() -> void:
	var sim: Simulation = _sim()
	check_eq(sim.setup_army(P, LINEUP), Army.Setup.OK, "line-up")
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(4, 3), 0) as CombatVehicle
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(5, 1), 1) as Squad
	_run(sim, _sec(6.0))
	var speed: float = tank.mods.total(UnitMods.Stat.SPEED)
	check(speed > 0.0, "armour general speeds tanks up")
	var before: PackedFloat32Array = PackedFloat32Array()
	for i: int in UnitMods.STAT_COUNT:
		before.append(sq.mods.total(i as UnitMods.Stat))
	check(not sq.mods.is_empty(), "the squad has a bonus too")
	_built(sim, &"obj_comm", Vector2i(3, 3))
	_run(sim, 3)
	_near(tank.mods.total(UnitMods.Stat.SPEED), speed * (1.0 + FieldObject.COMM_BOOST), 0.0001, "tank +10%, not stacking")
	for i: int in UnitMods.STAT_COUNT:
		var f: float = 1.0 if UnitMods.FLAT.has(i) else 1.0 + FieldObject.COMM_BOOST
		_near(sq.mods.total(i as UnitMods.Stat), before[i] * f, 0.0001, "squad bonus %d" % i)


func test_wire_lays_a_patch_of_wire() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _place(sim, &"obj_wire", Vector2i(3, 3))
	_infantry(sim, Vector2i(5, 3))
	_run(sim, _sec(FieldObject.BUILD_SEC) + 10)
	check(not sim.units.has(u), "the blueprint is gone once laid")
	var wire: int = 0
	for y: int in range(2, 5):
		for x: int in range(2, 5):
			if sim.map.works_at(Vector2i(x, y)) == Works.Type.WIRE:
				wire += 1
	check(wire >= 8, "wire on the 3×3 patch (%d)" % wire)


## Seconds a squad takes from x 7 to x 15 along a map with wire on x 9 to 11
## over its whole height (`wire`), or none.
func _crossing_sec(wire: bool) -> float:
	var sim: Simulation = _sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(7, 5)) as Squad
	var cells: Array[Vector2i] = []
	for y: int in 10:
		for x: int in range(9, 12):
			cells.append(Vector2i(x, y))
	if wire:
		sim.change_cells(cells, Simulation.KEEP, Works.Type.WIRE)
	sim.step()
	sim.issue(SimCommand.move(P, PackedInt32Array([sq.id]), Vector2i(17, 5)))
	for i: int in _sec(200.0):
		sim.step()
		if sim.world_cells(sq).x >= 15.0:
			return i * Simulation.TICK_SEC
	return INF


func test_wire_holds_a_squad_up_and_costs_one() -> void:
	check_eq(FieldObject.cost(&"obj_wire"), 1, "costs 1")
	var open: float = _crossing_sec(false)
	var wired: float = _crossing_sec(true)
	# 60 m of wire at a fifth of the walking speed: four times the open walk on top.
	var extra: float = 60.0 / UnitType.of(&"infantry").field_mps() * (1.0 / FieldWorks.WIRE_INFANTRY_SPEED - 1.0)
	check(absf(wired - open - extra) < extra * 0.3, "wire costs about %.0f s more (%.0f s, %.0f s)" % [extra, open, wired])


func test_comm_station_strengthens_group_bonuses_nearby() -> void:
	var sim: Simulation = _sim()
	check_eq(sim.setup_army(P, LINEUP), Army.Setup.OK, "line-up")
	var tank: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(4, 3))
	var a: Army = sim.armies[P]
	a.assign(tank, 0, sim.tick)
	_run(sim, _sec(6.0))
	var before: float = tank.mods.total(UnitMods.Stat.SPEED)
	check(before > 0.0, "armour general speeds tanks up")
	_built(sim, &"obj_comm", Vector2i(3, 3))
	_run(sim, 2)
	_near(tank.mods.total(UnitMods.Stat.SPEED), before * (1.0 + FieldObject.COMM_BOOST), 0.0001, "+10% near the station")
	var other: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(28, 0))
	a.assign(other, 0, sim.tick)
	_run(sim, _sec(6.0))
	_near(other.mods.total(UnitMods.Stat.SPEED), before, 0.0001, "unchanged far away")


func test_built_object_pushes_influence() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = ObjectWorks.place(sim, P, &"obj_obs_post", Vector2i(5, 3))
	var count: Callable = func() -> int:
		return ObjectWorks.sources(sim).size()
	check_eq(count.call(), 0, "blueprints push nothing")
	ObjectWorks.finish(sim, u)
	check_eq(count.call(), 1, "a built object is an influence source")


func test_objects_stay_out_of_groups_and_orders() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _built(sim, &"obj_mg", Vector2i(3, 3))
	check(not u.can_join_group(), "no group")
	check(not u.can_move(), "never moves")
	sim.issue(SimCommand.move(P, PackedInt32Array([u.id]), Vector2i(10, 3)))
	_run(sim, 20)
	check_eq(u.cell(), Vector2i(3, 3), "ignores move orders")


func test_same_seed_same_objects() -> void:
	var hashes: Array[int] = []
	for k: int in 2:
		var sim: Simulation = _sim()
		_place(sim, &"obj_mg", Vector2i(4, 2))
		_infantry(sim, Vector2i(5, 2))
		sim.spawn(UnitType.infantry(), E, Vector2i(10, 3))
		_run(sim, _sec(15.0))
		hashes.append(sim.state_hash())
	check_eq(hashes[0], hashes[1], "replay matches")


# --- Orders carried out to the end ----------------------------------------------

## Open ground in cells of 30 m, as on the maps with sizeScale 1.5.
func _wide_sim() -> Simulation:
	var rows: Array[String] = []
	for y: int in 24:
		rows.append("p".repeat(20) + ".".repeat(16) + "e".repeat(4))
	var map: GameMap = map_from_rows(rows, [], 30.0)
	map.config.weight_cap = 200
	map.config.supply_cap = 100
	var sim: Simulation = Simulation.new(map, 3)
	sim.setup_side(P, DeckStore.starter(8))
	sim.setup_side(E, DeckStore.ai_deck(8))
	sim.sides[P].supply = 100.0
	return sim


func _open_blueprints(sim: Simulation) -> int:
	return _objects(sim).filter(func(u: SimUnit) -> bool: return u.is_blueprint()).size()


func test_a_squad_builds_from_every_side_on_large_cells() -> void:
	for from: Vector2i in [Vector2i(3, 3), Vector2i(10, 3), Vector2i(17, 3), Vector2i(3, 10), Vector2i(17, 10), Vector2i(3, 17), Vector2i(10, 17), Vector2i(17, 17)]:
		var sim: Simulation = _wide_sim()
		var sq: Squad = sim.field_card(&"infantry", P, from) as Squad
		sim.step()
		_order(sim, [sq.id], &"obj_mg", Vector2i(10, 10))
		_run(sim, _sec(100.0))
		check_eq(_open_blueprints(sim), 0, "built coming from %s, it stands %.2f cells off" % [from, sim.world_cells(sq).distance_to(Vector2(10.5, 10.5))])


func test_a_squad_builds_among_friends() -> void:
	var sim: Simulation = _wide_sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(2, 2)) as Squad
	for y: int in range(-1, 2):
		for x: int in range(-1, 2):
			sim.field_card(&"infantry", P, Vector2i(10 + x, 10 + y))
	sim.step()
	_order(sim, [sq.id], &"obj_mg", Vector2i(10, 10))
	_run(sim, _sec(70.0))
	check(sim.world_cells(sq).distance_to(Vector2(10.5, 10.5)) <= ObjectWorks.reach_cells(sim.map), "nobody's spot kept it away")
	check_eq(_open_blueprints(sim), 0, "built")


func test_blueprints_put_down_one_after_another_all_get_built() -> void:
	var sim: Simulation = _wide_sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(8, 8)) as Squad
	sim.step()
	for c: Vector2i in [Vector2i(10, 10), Vector2i(14, 10), Vector2i(14, 14)]:
		_order(sim, [sq.id], &"obj_mg", c)
	check_eq(sim.build_queue.count(sq.id), 3, "three to build")
	_run(sim, _sec(25.0))
	check(not _objects(sim)[0].is_blueprint() and _objects(sim)[2].is_blueprint(), "the first one first")
	_run(sim, _sec(75.0))
	check_eq(_open_blueprints(sim), 0, "and then the others")
	check(not sim.build_queue.busy(sq.id), "nothing left to do")


func test_builders_share_blueprints_out() -> void:
	var sim: Simulation = _wide_sim()
	var ids: PackedInt32Array = PackedInt32Array()
	for y: int in 4:
		ids.append((sim.field_card(&"infantry", P, Vector2i(6, 6 + y * 2)) as Squad).id)
	sim.step()
	var first: PackedInt32Array = ObjectWorks.builders(sim, P, ids, Vector2i(10, 10))
	sim.issue(SimCommand.build_object(P, first, &"obj_mg", Vector2i(10, 10)))
	sim.step()
	for id: int in ObjectWorks.builders(sim, P, ids, Vector2i(14, 10)):
		check(not first.has(id), "squad %d has none yet" % id)


func test_another_order_calls_building_off_and_a_queued_move_waits() -> void:
	var sim: Simulation = _wide_sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(8, 8)) as Squad
	sim.step()
	_order(sim, [sq.id], &"obj_mg", Vector2i(10, 10))
	var on: SimCommand = SimCommand.move(P, PackedInt32Array([sq.id]), Vector2i(3, 3))
	on.queued = true
	sim.issue(on)
	_run(sim, _sec(80.0))
	check_eq(_open_blueprints(sim), 0, "built before it walked on")
	check(sim.world_cells(sq).distance_to(Vector2(3.5, 3.5)) < 1.0, "then it did")
	_order(sim, [sq.id], &"obj_mg", Vector2i(14, 10))
	check(sim.build_queue.busy(sq.id), "on its way to build")
	sim.issue(SimCommand.move(P, PackedInt32Array([sq.id]), Vector2i(3, 14)))
	_run(sim, 2)
	check(not sim.build_queue.busy(sq.id), "called off")


func test_the_panel_says_what_a_builder_does() -> void:
	var sim: Simulation = _wide_sim()
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(4, 10)) as Squad
	sim.step()
	_order(sim, [sq.id], &"obj_mg", Vector2i(10, 10))
	check_eq(SelectionPanel.orders_text(sim, sq.id), ["前往建造機槍陣地"] as Array[String], "on its way")
	for i: int in _sec(60.0):
		sim.step()
		if sim.build_queue.at_work.has(sq.id):
			break
	check(SelectionPanel.orders_text(sim, sq.id)[0].begins_with("建造機槍陣地"), "at work")


## What squads are said to be building is still there after every tick (the 3D
## view looks its place up): finished wire goes off the field at once, and so
## does a blueprint shot up while they work on it.
func test_no_squad_is_at_work_on_something_gone() -> void:
	for shot_up: bool in [false, true]:
		var sim: Simulation = _wide_sim()
		var sq: Squad = sim.field_card(&"infantry", P, Vector2i(8, 8)) as Squad
		sim.step()
		_order(sim, [sq.id], &"obj_wire", Vector2i(10, 10))
		var worked: bool = false
		for i: int in _sec(100.0):
			sim.step()
			if shot_up and sim.build_queue.at_work.has(sq.id):
				# Hit later in the very tick they worked on it.
				sim.unit(sim.build_queue.at_work[sq.id]).hp = 0.0
				sim._remove_gone()
				worked = true
				check(not sim.build_queue.at_work.has(sq.id), "nothing left to work on")
			for id: int in sim.build_queue.at_work:
				worked = true
				check(sim.unit(sim.build_queue.at_work[id]) != null, "tick %d: at work on nothing" % sim.tick)
			if worked and _open_blueprints(sim) == 0:
				break
		check(worked, "it did build")
		check_eq(_open_blueprints(sim), 0, "nothing left open")
