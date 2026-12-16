extends TestCase
## Supply range (blend plan phase 1): cells within 150 m of a point the side
## holds (or its HQ / spawn zone) and within 60 m of a supply convoy's route
## are in supply; units outside regain no organization and fire at 80%.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
## 40 cells wide: point 0 at x 2..3, a river at x 30, point 1 at x 33..34,
## a spawn cell for each side in the bottom corners.
const ROWS: Array[String] = [
	"..............................~.........",
	"..yy..........................~..yy.....",
	"..yy..........................~..yy.....",
	"..............................~.........",
	"..............................~.........",
	"p.............................~........e",
]


func _sim(mpc: float = 20.0) -> Simulation:
	var sim: Simulation = Simulation.new(map_from_rows(ROWS, [], mpc), 5)
	sim.poi_owner[0] = P
	return sim


func test_cells_near_an_own_point_are_in_supply() -> void:
	var sim: Simulation = _sim()
	sim.step()
	check(sim.supply.in_supply(P, Vector2i(4, 2)), "next to the point")
	check(sim.supply.in_supply(P, Vector2i(10, 2)), "7 cells (140 m) from its edge")
	check(not sim.supply.in_supply(P, Vector2i(13, 2)), "10 cells (200 m) out")
	check(not sim.supply.in_supply(E, Vector2i(4, 2)), "not the enemy's supply")
	check(sim.supply.in_supply(P, Vector2i(1, 5)), "home is in supply")


func test_radius_is_in_metres() -> void:
	var sim: Simulation = _sim(10.0)
	sim.step()
	check(sim.supply.in_supply(P, Vector2i(17, 2)), "14 cells of 10 m from the point")
	check(not sim.supply.in_supply(P, Vector2i(22, 2)), "19 cells of 10 m is out")


func test_water_cuts_supply() -> void:
	var sim: Simulation = _sim()
	sim.poi_owner[0] = CellGroup.NO_OWNER
	sim.poi_owner[1] = P
	sim.step()
	check(sim.supply.in_supply(P, Vector2i(37, 2)), "near the point")
	check(not sim.supply.in_supply(P, Vector2i(28, 2)), "5 cells away but across the river")


func test_recomputed_only_when_owners_change() -> void:
	var sim: Simulation = _sim()
	sim.step()
	var rev: int = sim.supply.revision
	for i: int in 40:
		sim.step()
	check_eq(sim.supply.revision, rev, "nothing changed, nothing recomputed")
	sim.poi_owner[0] = E
	sim.step()
	check(sim.supply.revision > rev, "the point changed hands")
	check(not sim.supply.in_supply(P, Vector2i(9, 1)), "lost with the point")
	check(sim.supply.in_supply(E, Vector2i(9, 1)), "the enemy's now")


func test_out_of_supply_units_fire_weaker_and_do_not_recover() -> void:
	var sim: Simulation = _sim()
	var near: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 2))
	var far: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(18, 2))
	var target: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(10, 4))
	sim.step()
	check(sim.unit_supplied(near), "near unit supplied")
	check(not sim.unit_supplied(far), "far unit cut off")
	check(is_equal_approx(sim.shot_damage(far, target), sim.shot_damage(near, target) * Simulation.UNSUPPLIED_FIREPOWER), "80% firepower")
	near.org = 10.0
	far.org = 10.0
	near.last_hit_tick = -1000
	far.last_hit_tick = -1000
	target.hp = 0.0
	for i: int in 40:
		sim.step()
	check(near.org > 10.0, "supplied: recovers")
	check(is_equal_approx(far.org, 10.0), "cut off: no recovery")


func test_convoy_route_carries_supply_until_the_truck_is_lost() -> void:
	var sim: Simulation = _sim()
	sim.poi_owner[0] = CellGroup.NO_OWNER
	sim.poi_owner[1] = P
	var truck: SimUnit = sim.spawn(UnitType.supply_truck(), P, Vector2i(2, 2))
	truck.convoy_goal = 1
	truck.convoy_route = [Vector2i(2, 2), Vector2i(20, 2)] as Array[Vector2i]
	sim.supply.mark_dirty()
	sim.step()
	check(sim.supply.in_supply(P, Vector2i(12, 4)), "within 60 m of the route")
	check(sim.supply.in_supply(P, Vector2i(12, 0)), "on both sides of the road")
	check(not sim.supply.in_supply(P, Vector2i(26, 2)), "past the end of the route")
	truck.hp = 0.0
	sim.step()
	sim.step()
	check(not sim.supply.in_supply(P, Vector2i(12, 4)), "route cut with the truck")


func test_convoy_route_follows_its_plan() -> void:
	var sim: Simulation = _sim()
	sim.poi_owner[0] = CellGroup.NO_OWNER
	sim.poi_owner[1] = P
	var truck: SimUnit = sim.spawn(UnitType.supply_truck(), P, Vector2i(2, 2))
	truck.convoy_goal = 1
	sim._plan_convoy(truck, Vector2i(18, 3))
	check_eq(truck.convoy_route.front(), Vector2i(2, 2), "starts where the truck is")
	check_eq(truck.convoy_route.back(), Vector2i(18, 3), "ends at its goal")
	sim.step()
	check(sim.supply.in_supply(P, Vector2i(15, 2)), "along the planned road")


func test_maps_without_spawn_zones_are_all_in_supply() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(["......", "......"]), 1)
	sim.step()
	check(sim.supply.in_supply(GameMap.Side.PLAYER, Vector2i(5, 1)), "bare scenario: no supply rules")
