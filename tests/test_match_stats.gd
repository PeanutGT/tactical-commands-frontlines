extends TestCase
## Phase 1 (c): post-match tallies.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


func test_kills_losses_and_damage_are_counted() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(["............"], [], 20.0), 3)
	sim.spawn(UnitType.tank(), P, Vector2i(0, 0))
	var ft: UnitType = UnitType.new(&"dummy", "dummy", UnitType.Kind.INFANTRY, 0.0)
	ft.max_hp = 50.0
	var foe: SimUnit = sim.spawn(ft, E, Vector2i(5, 0))
	for i: int in 60 * Simulation.TICK_RATE:
		sim.step()
		if sim.unit(foe.id) == null:
			break
	check(sim.unit(foe.id) == null, "the target is destroyed")
	check_eq(sim.stats[P].kills, 1, "one kill")
	check_eq(sim.stats[E].lost, 1, "one loss")
	check(sim.stats[P].damage >= foe.type.max_hp - 0.01, "all its health counted, %f" % sim.stats[P].damage)
	check_eq(sim.stats[E].kills, 0, "the target killed nothing")


func test_cards_and_supply_are_counted() -> void:
	var map: GameMap = map_from_rows(["ppp......."])
	map.config.supply_cap = 20
	map.config.weight_cap = 30
	var sim: Simulation = Simulation.new(map, 3)
	var s: SideState = sim.sides[P]
	s.hand = [&"infantry", &"smoke"] as Array[StringName]
	s.deck = []
	s.supply = 10.0
	sim.issue(SimCommand.deploy(P, 0, &"infantry", Vector2i(1, 0)))
	sim.issue(SimCommand.deploy(P, 1, &"smoke", Vector2i(6, 0)))
	sim.step()
	check_eq(sim.stats[P].cards_played, 2, "two cards")
	check_eq(sim.stats[P].deployed, 1, "one unit")
	check_eq(sim.stats[P].supply_spent, float(Card.cost(&"infantry") + Card.cost(&"smoke")), "their cost")
