extends TestCase
## The simulation keeps an influence map (docs/core_redesign.md section 4) fed
## by units (by strength and weight), HQs, held points, supply trucks and
## manned field works; the same seed gives the same map.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const PLAIN: Array[String] = [
	"..............................",
	"..............................",
	"..............................",
	"..............................",
	"..............................",
	"..............................",
	"..............................",
	"..............................",
	"..............................",
	"..............................",
]
## A point at x 4..5, y 2..3, nothing else.
const POINT_ONLY: Array[String] = [
	"..............................",
	"..............................",
	"....yy........................",
	"....yy........................",
	"..............................",
]
## The same point; HQs next to each spawn corner.
const WITH_POINT: Array[String] = [
	"..............................",
	"..............................",
	"....yy........................",
	"....yy........................",
	"..............................",
	"..............................",
	"..............................",
	"..............................",
	"hh..........................hh",
	"p............................e",
]


func _steps(sim: Simulation, ticks: int) -> void:
	for t: int in ticks:
		sim.step()


func test_a_unit_gives_its_side_influence_around_it() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(PLAIN), 3)
	sim.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	_steps(sim, InfluenceRules.UPDATE_TICKS)
	check(sim.influence.influence_at(P, Vector2i(5, 5)) > 0.0, "player influence on the unit")
	check_eq(sim.influence.influence_at(E, Vector2i(5, 5)), 0.0, "no enemy influence")
	check_eq(sim.influence.influence_at(P, Vector2i(25, 5)), 0.0, "400 m away: none (300 m reach)")


func test_a_worn_down_unit_gives_less_than_a_fresh_one() -> void:
	var fresh: Simulation = Simulation.new(map_from_rows(PLAIN), 3)
	fresh.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	var worn: Simulation = Simulation.new(map_from_rows(PLAIN), 3)
	var u: SimUnit = worn.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	u.hp = u.type.max_hp * 0.3
	_steps(fresh, InfluenceRules.UPDATE_TICKS)
	_steps(worn, InfluenceRules.UPDATE_TICKS)
	var a: float = fresh.influence.influence_at(P, Vector2i(5, 5))
	var b: float = worn.influence.influence_at(P, Vector2i(5, 5))
	check(b > 0.0 and b < a * 0.5, "30%% health: %f vs %f fresh" % [b, a])


func test_a_heavier_unit_gives_more() -> void:
	var inf: Simulation = Simulation.new(map_from_rows(PLAIN), 3)
	inf.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	var tank: Simulation = Simulation.new(map_from_rows(PLAIN), 3)
	tank.spawn(UnitType.tank(), P, Vector2i(5, 5))
	_steps(inf, InfluenceRules.UPDATE_TICKS)
	_steps(tank, InfluenceRules.UPDATE_TICKS)
	check(tank.influence.influence_at(P, Vector2i(5, 5)) > inf.influence.influence_at(P, Vector2i(5, 5)), "tank outweighs a squad")


func test_a_held_point_gives_its_holder_influence() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(POINT_ONLY), 3)
	sim.poi_owner[0] = E
	_steps(sim, InfluenceRules.UPDATE_TICKS)
	check(sim.influence.influence_at(E, Vector2i(4, 2)) > 0.0, "enemy-held point")
	var free: Simulation = Simulation.new(map_from_rows(POINT_ONLY), 3)
	free.poi_owner[0] = CellGroup.NO_OWNER
	_steps(free, InfluenceRules.UPDATE_TICKS)
	check_eq(free.influence.influence_at(E, Vector2i(4, 2)), 0.0, "nobody's point gives nothing to the enemy")
	check_eq(free.influence.influence_at(P, Vector2i(4, 2)), 0.0, "nor to the player")


func test_each_hq_controls_the_ground_around_it_after_20_seconds() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(WITH_POINT), 3)
	_steps(sim, 20 * Simulation.TICK_RATE)
	check_eq(sim.influence.controller_at(Vector2i(1, 8)), P, "player HQ")
	check_eq(sim.influence.controller_at(Vector2i(28, 8)), E, "enemy HQ")
	check(sim.influence.controlled_cells(P) > 0 and sim.influence.controlled_cells(E) > 0, "both control some ground")


func test_a_supply_truck_gives_influence() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(PLAIN), 3)
	sim.spawn(UnitType.supply_truck(), P, Vector2i(5, 5))
	_steps(sim, InfluenceRules.UPDATE_TICKS)
	check(sim.influence.influence_at(P, Vector2i(5, 5)) > 0.0, "truck")


func test_a_manned_trench_adds_to_its_side() -> void:
	var bare: Simulation = Simulation.new(map_from_rows(PLAIN), 3)
	bare.spawn(UnitType.infantry(), P, Vector2i(10, 5))
	var dug: Simulation = Simulation.new(map_from_rows(PLAIN), 3)
	dug.spawn(UnitType.infantry(), P, Vector2i(10, 5))
	dug.map.works[dug.map.index_of(Vector2i(10, 6))] = Works.Type.TRENCH
	_steps(bare, InfluenceRules.UPDATE_TICKS)
	_steps(dug, InfluenceRules.UPDATE_TICKS)
	var a: float = bare.influence.influence_at(P, Vector2i(10, 6))
	var b: float = dug.influence.influence_at(P, Vector2i(10, 6))
	check(b > a, "trench next to the squad: %f > %f" % [b, a])


func test_an_empty_trench_gives_nobody_influence() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(PLAIN), 3)
	sim.map.works[sim.map.index_of(Vector2i(10, 6))] = Works.Type.TRENCH
	_steps(sim, InfluenceRules.UPDATE_TICKS)
	check_eq(sim.influence.influence_at(P, Vector2i(10, 6)), 0.0, "player none")
	check_eq(sim.influence.influence_at(E, Vector2i(10, 6)), 0.0, "enemy none")


func _battle(seed_value: int) -> Simulation:
	var sim: Simulation = Simulation.new(map_from_rows(WITH_POINT), seed_value)
	for k: int in 3:
		sim.spawn(UnitType.infantry(), P, Vector2i(6 + k, 4))
		sim.spawn(UnitType.infantry(), E, Vector2i(20 + k, 4))
	var ids: PackedInt32Array = PackedInt32Array()
	for u: SimUnit in sim.units:
		if u.side == P and not u.type.structure:
			ids.append(u.id)
	sim.issue(SimCommand.move(P, ids, Vector2i(14, 4)))
	return sim


func test_same_seed_same_influence() -> void:
	var a: Simulation = _battle(11)
	var b: Simulation = _battle(11)
	_steps(a, 30 * Simulation.TICK_RATE)
	_steps(b, 30 * Simulation.TICK_RATE)
	check_eq(a.influence.hash_parts(), b.influence.hash_parts(), "leaders and timers")
	check_eq(a.influence.influence, b.influence.influence, "influence values")
	check_eq(a.influence.controlled_cells(P), b.influence.controlled_cells(P), "player control")
	check_eq(a.influence.controlled_value(E), b.influence.controlled_value(E), "enemy control value")
	check_eq(a.state_hash(), b.state_hash(), "state hash")


func test_point_and_high_ground_cells_are_worth_more() -> void:
	var map: GameMap = map_from_rows(WITH_POINT)
	var values: PackedFloat32Array = InfluenceFeed.cell_values(map)
	check_eq(values[map.index_of(Vector2i(10, 5))], InfluenceRules.VALUE_BASE, "plain cell")
	check_eq(values[map.index_of(Vector2i(4, 2))], InfluenceRules.VALUE_POINT, "point cell")
