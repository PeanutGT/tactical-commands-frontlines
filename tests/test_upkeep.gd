extends TestCase
## Upkeep (Upkeep, AiUpkeep): what units cost to keep, income less upkeep,
## what stops when a side cannot pay, and that the AI minds it.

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


func _sim() -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.config.weight_cap = 200
	map.config.hand_size = 4
	map.config.supply_cap = 15
	return Simulation.new(map, 5)


func _run(sim: Simulation, sec: float) -> void:
	for i: int in roundi(sec * Simulation.TICK_RATE):
		sim.step()


func _near(a: float, b: float, what: String) -> void:
	check(absf(a - b) < 0.001, "%s: %.4f, wanted %.4f" % [what, a, b])


## Enough heavy tanks to cost `side` more than it earns.
func _too_many(sim: Simulation, side: int) -> void:
	while sim.supply_rate(side) >= 0.0:
		sim.field_card(&"breakthrough_tank", side, Vector2i(2, 1) if side == P else Vector2i(27, 6))


func test_every_card_has_an_upkeep_and_dearer_ones_cost_no_less() -> void:
	var rows: Array[UnitType] = []
	for id: StringName in UnitType.ids():
		check(Upkeep.PER_MINUTE.has(id), "%s has an upkeep" % id)
		rows.append(UnitType.of(id))
	check_eq(Upkeep.of_card(&"conscripts"), 0.0, "the lightest are free")
	for a: UnitType in rows:
		for b: UnitType in rows:
			if a.cost < b.cost:
				check(Upkeep.of_card(a.id) <= Upkeep.of_card(b.id), "%s no more than %s" % [a.id, b.id])


func test_net_is_income_less_the_upkeep_of_what_is_on_the_field() -> void:
	var sim: Simulation = _sim()
	_near(sim.supply_rate(P), Simulation.SUPPLY_BASE, "nobody there")
	sim.field_card(&"infantry", P, Vector2i(1, 1))
	var tank: CombatVehicle = sim.field_card(&"tank", P, Vector2i(2, 5)) as CombatVehicle
	var whole: float = Upkeep.of_card(&"tank")
	_near(Upkeep.of_side(sim, P), Upkeep.of_card(&"infantry") + whole, "a squad and a platoon")
	_near(sim.supply_rate(P) * 60.0, sim.supply_income(P) * 60.0 - Upkeep.of_side(sim, P), "net")
	tank.dead = true
	_near(Upkeep.of_side(sim, P), Upkeep.of_card(&"infantry") + whole * 0.75, "a lost tank is not paid for")
	_near(Upkeep.of_side(sim, E), 0.0, "the other side pays its own")
	sim.dispose()


func test_supply_runs_down_to_nothing_and_no_further() -> void:
	var sim: Simulation = _sim()
	_too_many(sim, P)
	sim.sides[P].supply = 0.001
	check(not sim.is_broke(P), "still something in store")
	_run(sim, 5.0)
	check_eq(sim.sides[P].supply, 0.0, "stops at nothing")
	check(sim.is_broke(P) and not sim.is_broke(E), "only the side with too much is broke")
	check(sim.vehicles_of(P).size() > 0, "nobody is disbanded")
	sim.dispose()


func test_a_broke_side_gets_no_ammunition() -> void:
	var sim: Simulation = _sim()
	var own: Squad = sim.field_card(&"infantry", P, Vector2i(1, 1)) as Squad
	var foe: Squad = sim.field_card(&"infantry", E, Vector2i(28, 7)) as Squad
	_too_many(sim, P)
	sim.sides[P].supply = 0.0
	for sq: Squad in [own, foe]:
		sq.soldiers[0].weapon.ammo = 0
	_run(sim, 3.0)
	check_eq(own.soldiers[0].weapon.ammo, 0, "none for the broke side")
	check(foe.soldiers[0].weapon.ammo > 0, "the other side is supplied")
	sim.sides[P].supply = 5.0
	_run(sim, 3.0)
	check(own.soldiers[0].weapon.ammo > 0, "back once there is supply")
	sim.dispose()


func test_a_broke_sides_hospital_stops() -> void:
	var sim: Simulation = _sim()
	ObjectWorks.finish(sim, ObjectWorks.place(sim, P, &"obj_hospital", Vector2i(3, 3)))
	var sq: Squad = sim.field_card(&"infantry", P, Vector2i(5, 3)) as Squad
	sq.soldiers[0].hp = 40.0
	_too_many(sim, P)
	sim.sides[P].supply = 0.0
	_run(sim, 3.0)
	_near(sq.soldiers[0].hp, 40.0, "nobody heals")
	sim.sides[P].supply = 5.0
	_run(sim, 3.0)
	check(sq.soldiers[0].hp > 40.0, "back once there is supply")
	sim.dispose()


func test_the_ai_keeps_some_income_for_losses() -> void:
	var sim: Simulation = _sim()
	var left: float = AiUpkeep.net(sim, E)
	_near(left, Simulation.SUPPLY_BASE * 60.0, "nothing to pay yet")
	check(AiUpkeep.can_keep(&"tank", left), "affords a tank")
	var tight: float = AiUpkeep.NET_FLOOR + Upkeep.of_card(&"infantry")
	check(AiUpkeep.can_keep(&"infantry", tight), "still a squad")
	check(not AiUpkeep.can_keep(&"tank", tight), "but no tank")
	check(AiUpkeep.can_keep(&"conscripts", -5.0), "what costs nothing it can always keep")
	var t: Training = Training.new()
	t.side = E
	t.unit_type = &"tank"
	sim.trainings.append(t)
	_near(AiUpkeep.net(sim, E), left - Upkeep.of_card(&"tank"), "training counts")
	sim.dispose()


func test_the_gauge_says_what_comes_in_and_what_it_costs() -> void:
	check_eq(SupplyGauge.net_text(19.8, 8.2), "補給 +11.6/分", "a gain")
	check_eq(SupplyGauge.net_text(9.0, 10.5), "補給 -1.5/分", "a loss")
	check_eq(SupplyGauge.detail_text(19.8, 8.2, false), "收入 19.8 － 維護費 8.2", "both parts")
	check(SupplyGauge.detail_text(9.0, 10.5, true).contains("停止"), "says what stopped")
	check_eq(Upkeep.text(&"conscripts"), "免費", "free")
