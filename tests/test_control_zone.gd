extends TestCase
## Control zones (docs/core_redesign.md section 11): a side controls a coarse
## cell after leading it by the influence threshold for 20 s while its supply
## reaches the cell; the lead is harder to take than to keep (hysteresis);
## an enclave cut off from supply drops back to contested; seen from a side
## there are three zones (own, contested, enemy). Units deploy, and object
## blueprints go, only in the side's own zone or spawn zone.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


func _at(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 0.5) * 20.0, (cell.y + 0.5) * 20.0, 0.0)


func _two(p: float, e: float, cell: Vector2i = Vector2i(10, 10)) -> Array[InfluenceSource]:
	var out: Array[InfluenceSource] = [
		InfluenceSource.make(P, _at(cell), p, 200.0),
		InfluenceSource.make(E, _at(cell), e, 200.0),
	]
	return out


func _run(m: InfluenceMap, sources: Array[InfluenceSource], ticks: int) -> void:
	for t: int in ticks:
		m.update(sources)


# --- Hysteresis and zones -------------------------------------------------------

func test_a_lead_is_harder_to_take_than_to_keep() -> void:
	var m: InfluenceMap = InfluenceMap.new(30, 30, 20.0, 1, 1)
	var c: Vector2i = Vector2i(10, 10)
	_run(m, _two(10.5, 10.0), 1)
	check_eq(m.leader_at(c), InfluenceMap.NO_SIDE, "0.5 ahead does not take the lead")
	_run(m, _two(11.0, 10.0), InfluenceRules.CONTROL_TICKS)
	check_eq(m.controller_at(c), P, "1.0 ahead for 20 s: controlled")
	_run(m, _two(10.5, 10.0), 5 * Simulation.TICK_RATE)
	check_eq(m.controller_at(c), P, "0.5 ahead keeps it")
	_run(m, _two(10.3, 10.0), 1)
	check_eq(m.leader_at(c), InfluenceMap.NO_SIDE, "0.3 ahead loses it")
	check_eq(m.state_at(c), InfluenceMap.State.NEUTRAL, "neutral again")


func test_three_zones_seen_from_each_side() -> void:
	var m: InfluenceMap = InfluenceMap.new(40, 10, 20.0, 1, 1)
	var s: Array[InfluenceSource] = [
		InfluenceSource.make(P, _at(Vector2i(5, 5)), 10.0, 100.0),
		InfluenceSource.make(E, _at(Vector2i(34, 5)), 10.0, 100.0),
	]
	_run(m, s, InfluenceRules.CONTROL_TICKS)
	check_eq(m.zone_at(P, Vector2i(5, 5)), InfluenceMap.Zone.OWN, "player's own")
	check_eq(m.zone_at(E, Vector2i(5, 5)), InfluenceMap.Zone.ENEMY, "the enemy sees it as the player's")
	check_eq(m.zone_at(P, Vector2i(34, 5)), InfluenceMap.Zone.ENEMY, "enemy ground")
	check_eq(m.zone_at(P, Vector2i(20, 5)), InfluenceMap.Zone.CONTESTED, "nobody's ground counts as contested")
	check_eq(m.zone_at(E, Vector2i(20, 5)), InfluenceMap.Zone.CONTESTED, "for both sides")


func test_cells_outside_the_playable_area_are_never_controlled() -> void:
	var map: GameMap = map_from_rows([".......", "......."])
	for y: int in 2:
		for x: int in 4:
			map.playable[map.index_of(Vector2i(x, y))] = 0
	var m: InfluenceMap = InfluenceMap.new(map.width, map.height, 20.0, 2, 1)
	m.set_playable(map.playable)
	_run(m, [InfluenceSource.make(P, _at(Vector2i(3, 1)), 50.0, 1000.0)] as Array[InfluenceSource], InfluenceRules.CONTROL_TICKS)
	check_eq(m.controller_at(Vector2i(0, 0)), InfluenceMap.NO_SIDE, "outside: nobody's")
	check_eq(m.controller_at(Vector2i(5, 0)), P, "inside: the player's")
	check_eq(m.controlled_cells(P), 6, "only the 6 playable cells count")
	check(is_equal_approx(m.total_value(), 6.0 * 400.0), "the map is worth its playable cells only")


# --- Linked to supply -----------------------------------------------------------

## 60 x 6 cells (coarse 30 x 3); spawn cells only switch supply rules on.
func _rows() -> Array[String]:
	var out: Array[String] = []
	for y: int in 6:
		out.append("p" + ".".repeat(58) + "e")
	return out


func _supplied(sources: Array[SupplySource]) -> Array:
	var map: GameMap = map_from_rows(_rows())
	var net: SupplyNet = SupplyNet.new(map)
	net.update(func() -> Array[SupplySource]: return sources, null)
	var m: InfluenceMap = InfluenceMap.new(map.width, map.height, 20.0, net.costs.factor, 1)
	m.supply = net
	return [net, m]


func test_control_needs_the_side_s_supply_to_reach() -> void:
	# The supply point at x 2 reaches 300 m; influence at x 30 lies past it.
	var pair: Array = _supplied([SupplySource.make(P, Vector2i(2, 2), SupplyRules.POINT_SUPPLY)] as Array[SupplySource])
	var m: InfluenceMap = pair[1]
	var s: Array[InfluenceSource] = [
		InfluenceSource.make(P, _at(Vector2i(4, 2)), 10.0, 100.0),
		InfluenceSource.make(P, _at(Vector2i(30, 2)), 10.0, 100.0),
	]
	_run(m, s, InfluenceRules.CONTROL_TICKS + 20)
	check_eq(m.controller_at(Vector2i(4, 2)), P, "supplied: controlled")
	check_eq(m.leader_at(Vector2i(30, 2)), P, "ahead out there")
	check_eq(m.controller_at(Vector2i(30, 2)), InfluenceMap.NO_SIDE, "but not linked to supply: not controlled")
	check_eq(m.state_at(Vector2i(30, 2)), InfluenceMap.State.CONTESTED, "contested")


func test_an_isolated_enclave_drops_to_contested() -> void:
	var supply: Array[SupplySource] = [SupplySource.make(P, Vector2i(30, 2), SupplyRules.POINT_SUPPLY)]
	var pair: Array = _supplied(supply)
	var net: SupplyNet = pair[0]
	var m: InfluenceMap = pair[1]
	var s: Array[InfluenceSource] = [InfluenceSource.make(P, _at(Vector2i(30, 2)), 10.0, 100.0)]
	_run(m, s, InfluenceRules.CONTROL_TICKS)
	check_eq(m.controller_at(Vector2i(30, 2)), P, "held while supplied")
	var gather: Callable = func() -> Array[SupplySource]: return supply
	supply.clear()
	net.mark_dirty()
	net.update(gather, null)
	net.finish()
	_run(m, s, 1)
	check_eq(m.controller_at(Vector2i(30, 2)), InfluenceMap.NO_SIDE, "cut off: no longer controlled")
	check_eq(m.zone_at(P, Vector2i(30, 2)), InfluenceMap.Zone.CONTESTED, "contested")
	supply.append(SupplySource.make(P, Vector2i(30, 2), SupplyRules.POINT_SUPPLY))
	net.mark_dirty()
	net.update(gather, null)
	net.finish()
	_run(m, s, InfluenceRules.CONTROL_TICKS - 1)
	check_eq(m.controller_at(Vector2i(30, 2)), InfluenceMap.NO_SIDE, "linked again: 20 s more first")
	_run(m, s, 1)
	check_eq(m.controller_at(Vector2i(30, 2)), P, "then held again")


# --- In the simulation: deploying and blueprints -------------------------------

func test_deploying_follows_the_control_zone() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(_rows()), 3)
	sim.spawn(UnitType.infantry(), P, Vector2i(20, 2))
	sim.step()
	check(sim.deploy_cell_ok(P, Vector2i(0, 2), false), "the spawn zone is always fine")
	check(not sim.deploy_cell_ok(P, Vector2i(20, 4), false), "next to the squad, not yet held 20 s")
	for t: int in 22 * Simulation.TICK_RATE:
		sim.step()
	check(sim.in_own_zone(P, Vector2i(20, 4)), "held after 20 s")
	check(sim.deploy_cell_ok(P, Vector2i(20, 4), false), "so units may deploy there")
	check(not sim.deploy_cell_ok(P, Vector2i(50, 2), false), "not out where nobody holds the ground")
	check(not sim.deploy_cell_ok(E, Vector2i(20, 4), false), "never in the other side's zone")


func test_blueprints_go_in_the_own_zone_inside_the_playable_area() -> void:
	var map: GameMap = map_from_rows(_rows())
	map.playable[map.index_of(Vector2i(20, 5))] = 0
	var sim: Simulation = Simulation.new(map, 3)
	sim.spawn(UnitType.infantry(), P, Vector2i(20, 2))
	for t: int in 22 * Simulation.TICK_RATE:
		sim.step()
	check(sim.blueprint_cell_ok(P, Vector2i(21, 3)), "own zone")
	check(sim.blueprint_cell_ok(P, Vector2i(0, 3)), "own spawn zone")
	check(not sim.blueprint_cell_ok(P, Vector2i(20, 5)), "not outside the playable area")
	check(not sim.blueprint_cell_ok(P, Vector2i(50, 3)), "not where nobody holds the ground")
	check(not sim.blueprint_cell_ok(E, Vector2i(21, 3)), "not in the other side's zone")


func test_the_drawn_border_encloses_the_ground_one_may_build_on() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(_rows()), 3)
	sim.spawn(UnitType.infantry(), P, Vector2i(20, 2))
	sim.spawn(UnitType.infantry(), E, Vector2i(45, 2))
	var before: int = ZoneImage.revision(sim)
	for t: int in 22 * Simulation.TICK_RATE:
		sim.step()
	check(ZoneImage.revision(sim) > before, "asks to be drawn again as time passes")
	var hash_before: int = sim.state_hash()
	for side: int in [P, E] as Array[int]:
		var img: Image = ZoneImage.new().draw(sim, side)
		check_eq(img.get_size(), Vector2i(sim.map.width, sim.map.height), "one texel per cell")
		var wrong: int = 0
		for y: int in sim.map.height:
			for x: int in sim.map.width:
				var c: Vector2i = Vector2i(x, y)
				if sim.map.playable[sim.map.index_of(c)] == 1 and (img.get_pixel(x, y).r > 0.5) != sim.blueprint_cell_ok(side, c):
					wrong += 1
		check_eq(wrong, 0, "inside exactly where a blueprint may go")
	check_eq(sim.state_hash(), hash_before, "drawing changes nothing")
