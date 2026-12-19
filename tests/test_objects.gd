extends TestCase
## Object cards and blueprints (docs/core_redesign.md section 7, task 8):
## a blueprint goes down in the side's own zone, engineers on the spot build
## it, an unfinished one does nothing and breaks easily, a finished one is an
## influence source with its own effect, and a destroyed one sends its card
## to the bottom of the deck.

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
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]
const CAPS: PackedInt32Array = [20, 5, 5, 5, 5]


func _sim(rows: Array[String] = ROWS) -> Simulation:
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.supply_cap = 30
	var sim: Simulation = Simulation.new(map, 3)
	sim.setup_side(P, DeckStore.starter(8))
	sim.setup_side(E, DeckStore.ai_deck(8))
	return sim


func _hand(sim: Simulation, card: StringName, supply: float = 20.0) -> SideState:
	var s: SideState = sim.sides[P]
	s.hand = [card, SideState.EMPTY] as Array[StringName]
	s.deck = []
	s.supply = supply
	return s


func _run(sim: Simulation, ticks: int) -> void:
	for i: int in ticks:
		sim.step()


func _sec(s: float) -> int:
	return roundi(s * Simulation.TICK_RATE)


## Plays `card` from hand slot 0 at `cell`; the object placed, or null.
func _place(sim: Simulation, card: StringName, cell: Vector2i, supply: float = 20.0) -> SimUnit:
	_hand(sim, card, supply)
	sim.issue(SimCommand.deploy(P, 0, card, cell))
	sim.step()
	for u: SimUnit in sim.units:
		if u.type.object_card == card and u.cell() == cell:
			return u
	return null


## An object of `side` at `cell`, already built.
func _built(sim: Simulation, card: StringName, cell: Vector2i, side: int = P) -> SimUnit:
	var u: SimUnit = ObjectWorks.place(sim, side, card, cell)
	ObjectWorks.finish(sim, u)
	return u


func _engineer(sim: Simulation, cell: Vector2i, side: int = P) -> SimUnit:
	return sim.spawn(UnitType.of(&"engineer"), side, cell)


func _near(actual: float, expected: float, eps: float, msg: String) -> void:
	check(absf(actual - expected) <= eps, "%s: got %s, want %s" % [msg, actual, expected])


func _objects(sim: Simulation) -> Array[SimUnit]:
	var out: Array[SimUnit] = []
	for u: SimUnit in sim.units:
		if u.type.is_object():
			out.append(u)
	return out


# --- Cards ----------------------------------------------------------------------

func test_pool_holds_seven_object_cards() -> void:
	var ids: Array[StringName] = FieldObject.ids()
	check_eq(ids.size(), 7, "seven objects")
	for id: StringName in ids:
		check(Card.pool().has(id), "pool has %s" % id)
		check_eq(Card.kind(id), Card.Kind.OBJECT, "%s is an object card" % id)
		check(Card.cost(id) >= 2 and Card.cost(id) <= 4, "%s costs 2-4" % id)
		check_eq(Card.faction(id), &"common", "%s is common" % id)
		check_eq(Card.max_copies(id), 1, "one copy of %s" % id)
		check(Card.display_name(id) != "", "%s has a name" % id)
	for id: StringName in [&"obj_camp", &"obj_mg", &"obj_at_gun", &"obj_obs_post", &"obj_hospital", &"obj_wire", &"obj_comm"]:
		check(ids.has(id), "has %s" % id)


# --- Blueprints -------------------------------------------------------------------

func test_blueprint_goes_down_in_own_zone_and_costs_supply() -> void:
	var sim: Simulation = _sim()
	var s: SideState = _hand(sim, &"obj_mg", 10.0)
	check_eq(sim.can_deploy(P, 0, &"obj_mg", Vector2i(2, 2)), Simulation.Deploy.OK, "own spawn zone")
	check_eq(sim.can_deploy(P, 0, &"obj_mg", Vector2i(15, 5)), Simulation.Deploy.BAD_PLACE, "no man's land")
	check_eq(sim.can_deploy(P, 0, &"obj_mg", Vector2i(27, 8)), Simulation.Deploy.BAD_PLACE, "enemy spawn")
	var u: SimUnit = _place(sim, &"obj_mg", Vector2i(2, 2), 10.0)
	check(u != null, "blueprint placed")
	if u == null:
		return
	check(u.is_blueprint(), "starts as a blueprint")
	check_eq(u.side, P, "own side")
	_near(s.supply, 10.0 - Card.cost(&"obj_mg") + sim.supply_rate(P) * Simulation.TICK_SEC, 0.01, "paid")
	check(not s.hand.has(&"obj_mg") and not s.deck.has(&"obj_mg"), "card is out on the field")
	check(u.hp < u.type.max_hp * 0.5, "a blueprint has little health")


func test_blueprint_needs_supply_and_room() -> void:
	var sim: Simulation = _sim()
	_hand(sim, &"obj_camp", 1.0)
	check_eq(sim.can_deploy(P, 0, &"obj_camp", Vector2i(2, 2)), Simulation.Deploy.NO_SUPPLY, "short of supply")
	_built(sim, &"obj_obs_post", Vector2i(2, 2))
	_hand(sim, &"obj_camp", 10.0)
	check_eq(sim.can_deploy(P, 0, &"obj_camp", Vector2i(3, 2)), Simulation.Deploy.BAD_PLACE, "too close to another object")
	check_eq(sim.can_deploy(P, 0, &"obj_camp", Vector2i(5, 0)), Simulation.Deploy.OK, "far enough away")


func test_blueprint_without_engineer_stays_unbuilt_and_does_nothing() -> void:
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


func test_engineer_on_the_spot_builds_it_in_eight_seconds() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _place(sim, &"obj_obs_post", Vector2i(3, 3))
	_engineer(sim, Vector2i(4, 3))
	_run(sim, _sec(FieldObject.BUILD_SEC) - 5)
	check(u.is_blueprint(), "not done before 8 s")
	_run(sim, 10)
	check(not u.is_blueprint(), "done after 8 s")
	_near(u.hp, u.type.max_hp, 0.01, "full health once built")


func test_two_engineers_build_twice_as_fast() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _place(sim, &"obj_obs_post", Vector2i(3, 3))
	_engineer(sim, Vector2i(4, 3))
	_engineer(sim, Vector2i(2, 3))
	_run(sim, _sec(FieldObject.BUILD_SEC * 0.5) + 2)
	check(not u.is_blueprint(), "two engineers take half the time")


func test_far_engineer_does_not_build() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _place(sim, &"obj_obs_post", Vector2i(1, 1))
	_engineer(sim, Vector2i(5, 3))
	_run(sim, _sec(FieldObject.BUILD_SEC) + 10)
	check(u.is_blueprint(), "an engineer 100 m off does not build")


func test_blueprint_breaks_easily_and_its_card_goes_back() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = _place(sim, &"obj_camp", Vector2i(3, 3))
	_near(sim.damage_taken(u), FieldObject.BLUEPRINT_DAMAGE_TAKEN, 0.001, "a blueprint takes double damage")
	sim.support_strike(E, u, u.hp * 2.0, 99, 0.0, false, Vector2i(10, 3))
	sim.step()
	check(not sim.units.has(u), "destroyed")
	var s: SideState = sim.sides[P]
	check(s.deck.has(&"obj_camp") or s.hand.has(&"obj_camp"), "its card is back in the cycle")


func test_destroyed_object_card_goes_to_the_bottom_of_the_deck() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[P]
	s.deck = [&"forced_march"] as Array[StringName]
	var u: SimUnit = _built(sim, &"obj_mg", Vector2i(3, 3))
	_near(sim.damage_taken(u), 1.0, 0.001, "a built object takes normal damage")
	u.hp = 0.0
	sim.step()
	check(not sim.units.has(u), "gone")
	check_eq(s.deck.back(), &"obj_mg", "card at the bottom")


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


func test_wire_lays_a_patch_of_wire_and_returns_its_card() -> void:
	var sim: Simulation = _sim()
	var s: SideState = sim.sides[P]
	var u: SimUnit = _place(sim, &"obj_wire", Vector2i(3, 3))
	_engineer(sim, Vector2i(5, 3))
	_run(sim, _sec(FieldObject.BUILD_SEC) + 10)
	check(not sim.units.has(u), "the blueprint is gone once laid")
	var wire: int = 0
	for y: int in range(2, 5):
		for x: int in range(2, 5):
			if sim.map.works_at(Vector2i(x, y)) == Works.Type.WIRE:
				wire += 1
	check(wire >= 8, "wire on the 3×3 patch (%d)" % wire)
	check(s.deck.has(&"obj_wire") or s.hand.has(&"obj_wire"), "card back in the cycle")


func test_comm_station_strengthens_group_bonuses_nearby() -> void:
	var sim: Simulation = _sim()
	check_eq(sim.setup_army(P, LINEUP, CAPS), Army.Setup.OK, "line-up")
	var tank: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(4, 3))
	var a: Army = sim.armies[P]
	a.assign(tank, 0, sim.tick, sim.group_units())
	_run(sim, _sec(6.0))
	var before: float = tank.mods.total(UnitMods.Stat.SPEED)
	check(before > 0.0, "armour general speeds tanks up")
	_built(sim, &"obj_comm", Vector2i(3, 3))
	_run(sim, 2)
	_near(tank.mods.total(UnitMods.Stat.SPEED), before * (1.0 + FieldObject.COMM_BOOST), 0.0001, "+10% near the station")
	var other: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(28, 0))
	a.assign(other, 0, sim.tick, sim.group_units())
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
		_engineer(sim, Vector2i(5, 2))
		sim.spawn(UnitType.infantry(), E, Vector2i(10, 3))
		_run(sim, _sec(15.0))
		hashes.append(sim.state_hash())
	check_eq(hashes[0], hashes[1], "replay matches")
