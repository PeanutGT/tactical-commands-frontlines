extends TestCase
## Supply spread (docs/core_redesign.md section 11): sources hand out supply
## that falls off with cost-weighted metres over the shared coarse cost map;
## at SupplyRules.IN_SUPPLY_MIN or more a cell is in supply range. Rivers,
## the edge of the playable area and ground the other side controls cut it;
## a broken bridge is worked out again. Units out of range regain no
## organization and fire at 80%.
##
## Numbers below: 20 m cells, 40 m coarse cells, plain ground costs 1 a
## metre and supply falls 0.1 a metre, so a point (30) is in range 200 m out
## (5 coarse steps) and reaches 300 m; the HQ / spawn zone (100) is in range
## 900 m out.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


## `w` x 6 cells of `fill`, the player's spawn on the left edge and the
## enemy's on the right one (they only switch the supply rules on here).
static func _rows(w: int, fill: String = ".") -> Array[String]:
	var out: Array[String] = []
	for y: int in 6:
		out.append("p" + fill.repeat(w - 2) + "e")
	return out


static func _src(side: int, cell: Vector2i, supply: float) -> Array[SupplySource]:
	var out: Array[SupplySource] = [SupplySource.make(side, cell, supply)]
	return out


## One full pass from `sources`.
static func _pass(net: SupplyNet, sources: Array[SupplySource], control: InfluenceMap = null) -> void:
	net.mark_dirty()
	net.update(func() -> Array[SupplySource]: return sources, control)
	net.finish()


func _net(rows: Array[String], mpc: float = 20.0) -> SupplyNet:
	return SupplyNet.new(map_from_rows(rows, [], mpc))


# --- Spread and decay ---------------------------------------------------------

func test_supply_falls_off_with_distance() -> void:
	var net: SupplyNet = _net(_rows(40))
	_pass(net, _src(P, Vector2i(2, 2), SupplyRules.POINT_SUPPLY))
	check(is_equal_approx(net.amount_at(P, Vector2i(2, 2)), 30.0), "full at the source: %f" % net.amount_at(P, Vector2i(2, 2)))
	check(is_equal_approx(net.amount_at(P, Vector2i(4, 2)), 26.0), "one coarse cell (40 m) on: %f" % net.amount_at(P, Vector2i(4, 2)))
	check(is_equal_approx(net.amount_at(P, Vector2i(12, 2)), 10.0), "200 m on: %f" % net.amount_at(P, Vector2i(12, 2)))
	check(net.in_supply(P, Vector2i(12, 2)), "10 is still in range")
	check(not net.in_supply(P, Vector2i(14, 2)), "240 m on: out of range")
	check(net.reaches(P, Vector2i(14, 2)), "but still linked to the net")
	check_eq(net.amount_at(P, Vector2i(18, 2)), 0.0, "320 m on: nothing")
	check(not net.reaches(P, Vector2i(18, 2)), "not linked")
	check_eq(net.amount_at(E, Vector2i(2, 2)), 0.0, "not the enemy's supply")


func test_reach_is_in_metres() -> void:
	# 10 m cells: the same 200 m are twice the cells.
	var net: SupplyNet = _net(_rows(60), 10.0)
	_pass(net, _src(P, Vector2i(4, 4), SupplyRules.POINT_SUPPLY))
	check(net.in_supply(P, Vector2i(25, 4)), "21 cells of 10 m")
	check(not net.in_supply(P, Vector2i(29, 4)), "25 cells of 10 m is out")


func test_the_strongest_source_wins() -> void:
	var net: SupplyNet = _net(_rows(40))
	var both: Array[SupplySource] = [
		SupplySource.make(P, Vector2i(2, 2), SupplyRules.POINT_SUPPLY),
		SupplySource.make(P, Vector2i(2, 2), SupplyRules.HQ_SUPPLY),
	]
	_pass(net, both)
	check(is_equal_approx(net.amount_at(P, Vector2i(2, 2)), 100.0), "the HQ's 100, not 130")
	check(net.in_supply(P, Vector2i(30, 2)), "and the HQ's reach")


func test_roads_carry_supply_further_and_woods_less() -> void:
	var road: SupplyNet = _net(_rows(40, "r"))
	var woods: SupplyNet = _net(_rows(40, "f"))
	_pass(road, _src(P, Vector2i(2, 2), SupplyRules.POINT_SUPPLY))
	_pass(woods, _src(P, Vector2i(2, 2), SupplyRules.POINT_SUPPLY))
	check(road.in_supply(P, Vector2i(22, 2)), "road: 400 m (half the cost)")
	check(not road.in_supply(P, Vector2i(24, 2)), "road: 440 m is out")
	check(woods.in_supply(P, Vector2i(6, 2)), "woods: 80 m")
	check(not woods.in_supply(P, Vector2i(8, 2)), "woods: 120 m is out (twice the cost)")


func test_a_river_cuts_supply() -> void:
	var rows: Array[String] = []
	for y: int in 6:
		rows.append("p.....~~.......................e")
	var net: SupplyNet = _net(rows)
	_pass(net, _src(P, Vector2i(2, 2), SupplyRules.POINT_SUPPLY))
	check(net.in_supply(P, Vector2i(4, 2)), "this bank")
	check(not net.reaches(P, Vector2i(8, 2)), "the far bank, 120 m off, is cut")


func test_outside_the_playable_area_cuts_supply() -> void:
	var map: GameMap = map_from_rows(_rows(40))
	for y: int in 6:
		map.playable[map.index_of(Vector2i(6, y))] = 0
		map.playable[map.index_of(Vector2i(7, y))] = 0
	var net: SupplyNet = SupplyNet.new(map)
	_pass(net, _src(P, Vector2i(2, 2), SupplyRules.POINT_SUPPLY))
	check(net.in_supply(P, Vector2i(4, 2)), "inside")
	check_eq(net.amount_at(P, Vector2i(6, 2)), 0.0, "none outside the area")
	check(not net.reaches(P, Vector2i(8, 2)), "nor past it")


func test_ground_the_enemy_controls_cuts_supply() -> void:
	var map: GameMap = map_from_rows(_rows(60))
	var net: SupplyNet = SupplyNet.new(map)
	var control: InfluenceMap = InfluenceMap.new(map.width, map.height, 20.0, net.costs.factor, 1)
	var enemy: Array[InfluenceSource] = [InfluenceSource.make(E, Vector3(420.0, 60.0, 0.0), 50.0, 100.0)]
	for t: int in InfluenceRules.CONTROL_TICKS:
		control.update(enemy)
	check_eq(control.controller_at(Vector2i(20, 0)), E, "the enemy holds a band across the map")
	var hq: Array[SupplySource] = _src(P, Vector2i(0, 2), SupplyRules.HQ_SUPPLY)
	_pass(net, hq)
	check(net.in_supply(P, Vector2i(40, 2)), "800 m out, nothing in the way")
	_pass(net, hq, control)
	check(net.in_supply(P, Vector2i(10, 2)), "this side of the band")
	check_eq(net.amount_at(P, Vector2i(40, 2)), 0.0, "cut off behind it")


# --- When it is worked out ----------------------------------------------------

func test_first_pass_at_once_then_every_two_seconds() -> void:
	var net: SupplyNet = _net(_rows(40))
	var src: Array[SupplySource] = _src(P, Vector2i(2, 2), SupplyRules.POINT_SUPPLY)
	var gather: Callable = func() -> Array[SupplySource]: return src
	net.update(gather, null)
	check_eq(net.rebuilds, 1, "first pass at once")
	check(net.in_supply(P, Vector2i(4, 2)), "ready on the first tick")
	for t: int in SupplyRules.PERIOD_TICKS - 1:
		net.update(gather, null)
	check_eq(net.rebuilds, 1, "nothing again before 2 s")
	net.update(gather, null)
	check_eq(net.rebuilds, 2, "again after 2 s")


func test_a_pass_is_spread_over_ticks_and_published_whole() -> void:
	# 3000 coarse cells: more than one tick's share.
	var rows: Array[String] = []
	for y: int in 100:
		rows.append(("p" if y == 0 else ".") + ".".repeat(118) + ("e" if y == 0 else "."))
	var net: SupplyNet = SupplyNet.new(map_from_rows(rows))
	var src: Array[SupplySource] = _src(P, Vector2i(60, 50), SupplyRules.HQ_SUPPLY)
	var gather: Callable = func() -> Array[SupplySource]: return src
	net.update(gather, null)
	check(net.in_supply(P, Vector2i(60, 50)), "first pass")
	# The lambda holds the same array: change it in place.
	src[0] = SupplySource.make(P, Vector2i(70, 50), SupplyRules.HQ_SUPPLY)
	net.mark_dirty()
	net.update(gather, null)
	check_eq(net.rebuilds, 1, "the new pass is not done in one tick")
	check(is_equal_approx(net.amount_at(P, Vector2i(60, 50)), 100.0), "readers still see the whole old pass")
	var ticks: int = 1
	while net.rebuilds < 2 and ticks < 20:
		net.update(gather, null)
		ticks += 1
	check_eq(net.rebuilds, 2, "done within a few ticks (%d)" % ticks)
	check(is_equal_approx(net.amount_at(P, Vector2i(70, 50)), 100.0), "the new source")
	check(is_equal_approx(net.amount_at(P, Vector2i(60, 50)), 80.0), "200 m from it now: %f" % net.amount_at(P, Vector2i(60, 50)))


func test_same_sources_same_supply() -> void:
	var a: SupplyNet = _net(_rows(40, "f"))
	var b: SupplyNet = _net(_rows(40, "f"))
	var src: Array[SupplySource] = [
		SupplySource.make(P, Vector2i(2, 2), SupplyRules.HQ_SUPPLY),
		SupplySource.make(E, Vector2i(37, 3), SupplyRules.POINT_SUPPLY),
		SupplySource.make(P, Vector2i(20, 5), SupplyRules.TRUCK_SUPPLY),
	]
	_pass(a, src)
	_pass(b, src)
	check_eq(a.hash_parts(), b.hash_parts(), "same distances")


# --- In the simulation --------------------------------------------------------

## A river at x 20..23 with a bridge on rows 2..3.
const BRIDGE_ROWS: Array[String] = [
	"p...................~~~~...................................e",
	"p...................~~~~...................................e",
	"p...................bbbb...................................e",
	"p...................bbbb...................................e",
	"p...................~~~~...................................e",
	"p...................~~~~...................................e",
]


func test_breaking_the_bridge_cuts_supply_across_it() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(BRIDGE_ROWS), 5)
	sim.step()
	check(sim.supply.in_supply(P, Vector2i(30, 2)), "over the bridge")
	var rev: int = sim.supply.revision
	sim._break_bridge(0)
	sim.step()
	check(sim.supply.revision > rev, "worked out again at once")
	check(not sim.supply.reaches(P, Vector2i(30, 2)), "cut with the bridge")
	check(sim.supply.in_supply(P, Vector2i(10, 2)), "this bank still supplied")


## 80 cells: a point at x 50..51 out past the spawn zone's reach.
const FAR_POINT_ROWS: Array[String] = [
	"p..............................................................................e",
	"p.................................................yy...........................e",
	"p.................................................yy...........................e",
	"p..............................................................................e",
	"p..............................................................................e",
	"p..............................................................................e",
]


func test_held_points_hand_out_supply() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(FAR_POINT_ROWS), 5)
	sim.step()
	check(not sim.supply.in_supply(P, Vector2i(56, 2)), "nothing out there yet")
	sim.poi_owner[0] = P
	sim.step()
	check(sim.supply.in_supply(P, Vector2i(56, 2)), "around the held point at once")
	sim.poi_owner[0] = CellGroup.NO_OWNER
	sim.step()
	check(not sim.supply.in_supply(P, Vector2i(56, 2)), "lost with the point")


func test_out_of_supply_units_fire_weaker_and_do_not_recover() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(FAR_POINT_ROWS), 5)
	var near: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 2))
	var far: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(60, 2))
	var target: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(30, 5))
	sim.step()
	check(sim.unit_supplied(near), "near unit supplied")
	check(not sim.unit_supplied(far), "far unit cut off")
	check(sim.can_reinforce(near), "may be reinforced in range")
	check(not sim.can_reinforce(far), "not out of range")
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
	var sim: Simulation = Simulation.new(map_from_rows(FAR_POINT_ROWS), 5)
	sim.poi_owner[0] = P
	var truck: SimUnit = sim.spawn(UnitType.supply_truck(), P, Vector2i(2, 2))
	truck.convoy_goal = 0
	truck.convoy_route = [Vector2i(2, 4), Vector2i(76, 4)] as Array[Vector2i]
	sim.supply.mark_dirty()
	sim.step()
	check(sim.supply.in_supply(P, Vector2i(70, 5)), "next to the route, far from anything else")
	check(not sim.supply.in_supply(P, Vector2i(70, 0)), "80 m off the route is out")
	truck.hp = 0.0
	for i: int in SupplyRules.PERIOD_TICKS + 2:
		sim.step()
	check(not sim.supply.in_supply(P, Vector2i(70, 5)), "route cut with the truck")


func test_convoy_route_follows_its_plan() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(FAR_POINT_ROWS), 5)
	sim.poi_owner[0] = P
	var truck: SimUnit = sim.spawn(UnitType.supply_truck(), P, Vector2i(2, 2))
	truck.convoy_goal = 0
	sim._plan_convoy(truck, Vector2i(70, 3))
	check_eq(truck.convoy_route.front(), Vector2i(2, 2), "starts where the truck is")
	check_eq(truck.convoy_route.back(), Vector2i(70, 3), "ends at its goal")
	sim.step()
	check(sim.supply.in_supply(P, Vector2i(68, 3)), "along the planned road")


func test_maps_without_spawn_zones_are_all_in_supply() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(["......", "......"]), 1)
	sim.step()
	check(sim.supply.in_supply(GameMap.Side.PLAYER, Vector2i(5, 1)), "bare scenario: no supply rules")


func test_the_view_image_shows_the_range() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(FAR_POINT_ROWS), 5)
	sim.step()
	var img: Image = sim.supply.image(P)
	check_eq(img.get_size(), Vector2i(80, 6), "one texel per cell")
	check_eq(img.get_pixel(5, 2).r8, 255, "in range")
	check_eq(img.get_pixel(70, 2).r8, 0, "out of range")


func test_same_seed_same_supply() -> void:
	var hashes: Array = []
	for run: int in 2:
		var sim: Simulation = Simulation.new(map_from_rows(BRIDGE_ROWS), 7)
		var a: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 2))
		sim.spawn(UnitType.infantry(), E, Vector2i(50, 3))
		sim.issue(SimCommand.move(P, PackedInt32Array([a.id]), Vector2i(35, 2)))
		for i: int in 10 * Simulation.TICK_RATE:
			sim.step()
		hashes.append([sim.supply.hash_parts(), sim.state_hash()])
	check_eq(hashes[0], hashes[1], "same seed, same supply and state")
