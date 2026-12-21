extends TestCase
## Squads of individual soldiers in a real match (core_redesign.md section
## 10): infantry deploy orders bring in a squad in the match's SoldierWorld,
## which joins the general's group, counts against the weight cap and is
## stepped (and hashed) with the match.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"pppp..........................",
	"pppp..........................",
	"pppp..........................",
	"..............................",
	"..............................",
	"..............................",
	"..........................eeee",
	"..........................eeee",
]
## 岑無咎 (guerrilla) carries engineers and infantry.
const LINEUP: Array[StringName] = [&"helan_ce", &"cen_wujiu", &"qi_yunshu", &"yan_huaijin", &"su_jiyue"]
const CAPS: PackedInt32Array = [12, 8, 8, 8, 4]
const CEN: int = 1


func _sim() -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.supply_cap = 30
	var sim: Simulation = Simulation.new(map, 5)
	sim.setup_side(P, DeckStore.starter(8))
	sim.setup_side(E, DeckStore.ai_deck(8))
	check_eq(sim.setup_army(P, LINEUP, CAPS), Army.Setup.OK, "line-up accepted")
	return sim


func _deploy(sim: Simulation, unit_type: StringName, g: int, cell: Vector2i = Vector2i(1, 1)) -> void:
	var s: SideState = sim.sides[P]
	s.hand = [&"deploy_light", SideState.EMPTY] as Array[StringName]
	s.deck = []
	s.supply = 20.0
	sim.issue(SimCommand.deploy_order(P, 0, &"deploy_light", cell, unit_type, g))
	sim.step()


func test_infantry_order_brings_in_a_squad_of_soldiers() -> void:
	var sim: Simulation = _sim()
	check(sim.soldier_world == null, "no soldiers' world before a squad")
	_deploy(sim, &"infantry", CEN)
	check_eq(sim.last_deploy[P], Simulation.Deploy.OK, "played")
	check(sim.soldier_world != null, "made with the first squad")
	var squads: Array[Squad] = sim.squads_of(P)
	check_eq(squads.size(), 1, "one squad")
	var sq: Squad = squads[0]
	check_eq(sq.soldiers.size(), UnitType.of(&"infantry").figures, "one soldier per figure")
	check_eq(sq.type.id, &"infantry", "from the infantry card")
	check_eq(sim.armies[P].group(sq.id), CEN, "joins the named group")
	check(sq.id >= Simulation.SQUAD_FIRST_ID, "ids clear of the card units'")
	for u: SimUnit in sim.units:
		check(u.type.id != &"infantry" or u.side != P, "no card unit for it")


func test_squads_count_against_the_weight_cap() -> void:
	var sim: Simulation = _sim()
	var before: int = sim.field_weight(P)
	_deploy(sim, &"infantry", Army.IDLE)
	check_eq(sim.field_weight(P), before + UnitType.of(&"infantry").weight, "the card's weight")
	check(sim.group_units().has(sim.squads_of(P)[0]), "a group unit of the match")


func test_vehicles_stay_card_units() -> void:
	check(not Simulation.is_squad_card(&"tank"), "tanks")
	check(not Simulation.is_squad_card(&"sniper"), "small teams stay card units for now")
	check(Simulation.is_squad_card(&"engineer"), "engineers are squads")


func test_squads_step_with_the_match_and_replay() -> void:
	var hashes: Array[int] = []
	for i: int in 2:
		var sim: Simulation = _sim()
		_deploy(sim, &"infantry", Army.IDLE)
		var sq: Squad = sim.squads_of(P)[0]
		var start: Vector2 = sq.anchor
		sim.soldier_world.order_move(sq, sq.anchor + Vector2(200, 0))
		for t: int in 200:
			sim.step()
		check(sq.anchor.x > start.x + 10.0, "walked east (10 s at walking pace): %s" % sq.anchor)
		hashes.append(sim.state_hash())
	check_eq(hashes[0], hashes[1], "same seed, same orders, same match")
