extends TestCase
## Field works (blend plan phase 1): infantry dig trenches and lay barbed
## wire; trenches shelter infantry, wire slows it, tanks and infantry clear
## wire, artillery wears works down.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const ROWS: Array[String] = [
	"pp..................",
	"pp..................",
	"....................",
	"....................",
	"....................",
	"....................",
	"....................",
	"....................",
	"..................ee",
	"..................ee",
]


func _sim() -> Simulation:
	return Simulation.new(map_from_rows(ROWS), 3)


func _run(sim: Simulation, ticks: int) -> void:
	for i: int in ticks:
		sim.step()


func _ids(u: SimUnit) -> PackedInt32Array:
	return PackedInt32Array([u.id])


func test_works_line_is_connected_and_capped() -> void:
	var sim: Simulation = _sim()
	var line: Array[Vector2i] = sim.works_line(Vector2i(2, 2), Vector2i(6, 4))
	check_eq(line.front(), Vector2i(2, 2), "starts at the first click")
	check_eq(line.back(), Vector2i(6, 4), "ends at the second")
	for i: int in range(1, line.size()):
		var d: Vector2i = (line[i] - line[i - 1]).abs()
		check(maxi(d.x, d.y) == 1, "each cell touches the one before")
	var long: Array[Vector2i] = sim.works_line(Vector2i(0, 5), Vector2i(19, 5))
	var cap: int = floori(sim.map.meters_to_cells(FieldWorks.LINE_MAX_M)) + 1
	check_eq(long.size(), cap, "a line is cut off at its maximum length")


func test_infantry_digs_a_trench_in_about_six_seconds_per_cell() -> void:
	var sim: Simulation = _sim()
	var eng: SimUnit = sim.spawn(UnitType.of(&"infantry"), P, Vector2i(5, 5))
	sim.issue(SimCommand.build(P, _ids(eng), Vector2i(5, 5), Vector2i(6, 5), Works.Type.TRENCH))
	_run(sim, roundi(FieldWorks.TRENCH_SEC * Simulation.TICK_RATE) - 5)
	check_eq(sim.map.works_at(Vector2i(5, 5)), Works.Type.NONE, "not done before 6 s")
	_run(sim, 10)
	check_eq(sim.map.works_at(Vector2i(5, 5)), Works.Type.TRENCH, "first cell dug after 6 s")
	var rev: int = sim.map_revision
	_run(sim, roundi(FieldWorks.TRENCH_SEC * Simulation.TICK_RATE) + 60)
	check_eq(sim.map.works_at(Vector2i(6, 5)), Works.Type.TRENCH, "walks over and digs the next")
	check(sim.map_revision > rev, "the view is told the ground changed")
	check_eq(eng.works_queue.size(), 0, "nothing left to dig")


func test_vehicles_do_not_dig() -> void:
	var sim: Simulation = _sim()
	var tank: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(5, 5))
	sim.issue(SimCommand.build(P, _ids(tank), Vector2i(5, 5), Vector2i(5, 5), Works.Type.TRENCH))
	_run(sim, 200)
	check_eq(sim.map.works_at(Vector2i(5, 5)), Works.Type.NONE, "a tank cannot dig")


func test_a_hit_calls_digging_off() -> void:
	var sim: Simulation = _sim()
	var eng: SimUnit = sim.spawn(UnitType.of(&"infantry"), P, Vector2i(5, 5))
	sim.issue(SimCommand.build(P, _ids(eng), Vector2i(5, 5), Vector2i(5, 5), Works.Type.TRENCH))
	_run(sim, 20)
	check_eq(eng.work, SimUnit.Work.BUILD, "digging")
	eng.last_hit_tick = sim.tick
	_run(sim, 200)
	check_eq(sim.map.works_at(Vector2i(5, 5)), Works.Type.NONE, "stopped under fire")
	check_eq(eng.work, SimUnit.Work.NONE, "work called off")


func test_wire_slows_infantry_and_paths_go_round_it() -> void:
	var sim: Simulation = _sim()
	var cells: Array[Vector2i] = []
	for y: int in range(3, 8):
		cells.append(Vector2i(10, y))
	sim.change_cells(cells, Simulation.KEEP, Works.Type.WIRE)
	check(is_equal_approx(Movement.terrain_speed(sim.map, Vector2i(10, 5), false), 0.2), "infantry at a fifth of its speed on wire")
	check(is_equal_approx(Movement.terrain_speed(sim.map, Vector2i(10, 5), true), 1.0), "vehicles not slowed")
	var path: Array[Vector2i] = sim.find_path(Vector2i(7, 5), Vector2i(13, 5), false)
	check_eq(path.back(), Vector2i(13, 5), "a long wire line is crossed, slowly")
	var cost_wire: float = sim._pathfinder.path_cost(Vector2i(7, 5), path, false)
	check(cost_wire > 7.0, "crossing costs the slow-down")
	sim.change_cells(cells, Simulation.KEEP, Works.Type.NONE)
	sim.change_cells([Vector2i(10, 5)] as Array[Vector2i], Simulation.KEEP, Works.Type.WIRE)
	path = sim.find_path(Vector2i(7, 5), Vector2i(13, 5), false)
	check(not path.has(Vector2i(10, 5)), "a short detour beats crossing a single wire cell")


func test_tank_crushes_wire() -> void:
	var sim: Simulation = _sim()
	sim.change_cells([Vector2i(8, 5)] as Array[Vector2i], Simulation.KEEP, Works.Type.WIRE)
	var tank: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(6, 5))
	sim.issue(SimCommand.move(P, _ids(tank), Vector2i(11, 5)))
	_run(sim, 400)
	check_eq(sim.map.works_at(Vector2i(8, 5)), Works.Type.NONE, "the tank drove the wire flat")


func test_scout_car_does_not_crush_wire() -> void:
	var sim: Simulation = _sim()
	sim.change_cells([Vector2i(8, 5)] as Array[Vector2i], Simulation.KEEP, Works.Type.WIRE)
	var car: SimUnit = sim.spawn(UnitType.scout_car(), P, Vector2i(6, 5))
	sim.issue(SimCommand.move(P, _ids(car), Vector2i(11, 5)))
	_run(sim, 300)
	check_eq(sim.map.works_at(Vector2i(8, 5)), Works.Type.WIRE, "light vehicles leave it")


## Drives a vehicle card of a real match over wire on (8, 5); what is left there.
func _wire_after(card: StringName) -> Works.Type:
	var sim: Simulation = _sim()
	var column: Array[Vector2i] = []
	for y: int in sim.map.height:
		column.append(Vector2i(8, y))
	sim.change_cells(column, Simulation.KEEP, Works.Type.WIRE)
	var v: CombatVehicle = sim.field_card(card, P, Vector2i(5, 5)) as CombatVehicle
	sim.step()
	check_eq(sim.map.works_at(Vector2i(8, 5)), Works.Type.WIRE, "still there before %s crosses" % card)
	sim.issue(SimCommand.move(P, PackedInt32Array([v.id]), Vector2i(12, 5)))
	_run(sim, 500)
	check(sim.world_cells(v).x > 10.0, "%s crossed" % card)
	for c: Vector2i in column:
		if sim.map.works_at(c) == Works.Type.NONE:
			return Works.Type.NONE
	return Works.Type.WIRE


func test_vehicles_of_a_match_flatten_wire_from_light_tanks_up() -> void:
	check_eq(_wire_after(&"light_tank"), Works.Type.NONE, "a light tank flattens it")
	check_eq(_wire_after(&"tank"), Works.Type.NONE, "so does a main battle tank")
	check_eq(_wire_after(&"scout_car"), Works.Type.WIRE, "a scout car leaves it")


func test_infantry_clears_wire_next_to_it() -> void:
	var sim: Simulation = _sim()
	sim.change_cells([Vector2i(6, 5), Vector2i(6, 6)] as Array[Vector2i], Simulation.KEEP, Works.Type.WIRE)
	var eng: SimUnit = sim.spawn(UnitType.of(&"infantry"), P, Vector2i(5, 5))
	sim.issue(SimCommand.field_job(P, _ids(eng)))
	_run(sim, roundi(2.0 * FieldWorks.WIRE_CLEAR_SEC * Simulation.TICK_RATE) + 80)
	check_eq(sim.map.works_at(Vector2i(6, 5)), Works.Type.NONE, "cut")
	check_eq(sim.map.works_at(Vector2i(6, 6)), Works.Type.NONE, "both cells cut")


func test_infantry_in_trench_takes_less_damage() -> void:
	var sim: Simulation = _sim()
	var a: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	var tank: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(6, 6))
	check(is_equal_approx(sim.damage_taken(a), 1.0), "in the open")
	sim.change_cells([Vector2i(5, 5), Vector2i(6, 6)] as Array[Vector2i], Simulation.KEEP, Works.Type.TRENCH)
	check(is_equal_approx(sim.damage_taken(a), FieldWorks.TRENCH_DAMAGE_TAKEN), "in a trench: -40%")
	check(is_equal_approx(sim.damage_taken(tank), 1.0), "vehicles get nothing from it")
	a.hold = SimUnit.Hold.HELD
	check(is_equal_approx(sim.damage_taken(a), FieldWorks.TRENCH_DAMAGE_TAKEN), "holding in a trench does not stack")


func test_infantry_in_trench_is_seen_from_closer() -> void:
	var sim: Simulation = _sim()
	var spotter: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(2, 5))
	var sight: float = sim.vision.sight_cells(spotter)
	# Just inside full sight, outside 70% of it.
	var far: int = 2 + floori(sight * 0.85)
	var target: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(far, 5))
	sim.vision.update(sim.units)
	check(sim.vision.sees(E, target), "seen in the open")
	sim.change_cells([Vector2i(far, 5)] as Array[Vector2i], Simulation.KEEP, Works.Type.TRENCH)
	sim.vision.update(sim.units)
	check(not sim.vision.sees(E, target), "hidden in a trench at 85% of sight")
	target.pos = Simulation.cell_center(Vector2i(2 + floori(sight * 0.6), 5))
	sim.change_cells([target.cell()] as Array[Vector2i], Simulation.KEEP, Works.Type.TRENCH)
	sim.vision.update(sim.units)
	check(sim.vision.sees(E, target), "seen in a trench at 60% of sight")


func test_artillery_wears_wire_down_but_never_a_trench() -> void:
	var sim: Simulation = _sim()
	sim.change_cells([Vector2i(10, 5)] as Array[Vector2i], Simulation.KEEP, Works.Type.WIRE)
	var start: int = sim.map.works_hp[sim.map.index_of(Vector2i(10, 5))]
	sim.damage_works_near(Vector2(10.5, 5.5), 1.0, 30.0)
	check_eq(sim.map.works_hp[sim.map.index_of(Vector2i(10, 5))], start - 30, "shelled")
	check_eq(sim.map.works_at(Vector2i(10, 5)), Works.Type.WIRE, "still there")
	sim.damage_works_near(Vector2(10.5, 5.5), 1.0, 500.0)
	check_eq(sim.map.works_at(Vector2i(10, 5)), Works.Type.NONE, "cut at 0")
	sim.change_cells([Vector2i(10, 5)] as Array[Vector2i], Simulation.KEEP, Works.Type.TRENCH)
	for i: int in 5:
		sim.damage_works_near(Vector2(10.5, 5.5), 1.0, 500.0)
	check_eq(sim.map.works_at(Vector2i(10, 5)), Works.Type.TRENCH, "a trench cannot be destroyed")


func test_indirect_fire_hits_works_under_the_shell() -> void:
	var sim: Simulation = _sim()
	var mortar: SimUnit = sim.spawn(UnitType.mortar(), P, Vector2i(2, 5))
	var target: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(9, 5))
	target.hp = 100000.0
	sim.change_cells([Vector2i(9, 5)] as Array[Vector2i], Simulation.KEEP, Works.Type.OBS_POST)
	var before: int = sim.map.works_hp[sim.map.index_of(Vector2i(9, 5))]
	sim.issue(SimCommand.attack(P, _ids(mortar), target.id))
	_run(sim, 200)
	check(sim.map.works_hp[sim.map.index_of(Vector2i(9, 5))] < before or sim.map.works_at(Vector2i(9, 5)) == Works.Type.NONE,
		"mortar shells wore the post down")


func test_build_order_survives_replay() -> void:
	var a: Simulation = _sim()
	var b: Simulation = _sim()
	for s: Simulation in [a, b]:
		var eng: SimUnit = s.spawn(UnitType.of(&"infantry"), P, Vector2i(4, 4))
		s.issue(SimCommand.build(P, _ids(eng), Vector2i(4, 4), Vector2i(7, 4), Works.Type.TRENCH))
		_run(s, 800)
	check_eq(a.state_hash(), b.state_hash(), "same seed, same orders, same result")
	check_eq(a.map.works_at(Vector2i(7, 4)), Works.Type.TRENCH, "trench dug to the end")


func test_observation_post_widens_sight() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	var base: float = sim.vision.sight_cells(u)
	sim.change_cells([Vector2i(5, 5)] as Array[Vector2i], Simulation.KEEP, Works.Type.OBS_POST)
	check(is_equal_approx(sim.vision.sight_cells(u), base * FieldWorks.OBS_POST_SIGHT), "+50% sight on the post")


func test_mg_nest_extends_infantry_range() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(5, 5))
	var tank: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(6, 6))
	var t: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(12, 5))
	var base: float = sim.range_cells(u, t)
	var tank_base: float = sim.range_cells(tank, t)
	sim.change_cells([Vector2i(5, 5), Vector2i(6, 6)] as Array[Vector2i], Simulation.KEEP, Works.Type.MG_NEST)
	check(is_equal_approx(sim.range_cells(u, t), base * FieldWorks.MG_NEST_RANGE), "+20% range in the nest")
	check(is_equal_approx(sim.range_cells(tank, t), tank_base), "only infantry mans it")


func test_plain_build_orders_dig_trenches_only() -> void:
	for kind: int in [Works.Type.WIRE, Works.Type.MG_NEST, Works.Type.OBS_POST]:
		var sim: Simulation = _sim()
		var eng: SimUnit = sim.spawn(UnitType.of(&"infantry"), P, Vector2i(5, 5))
		sim.issue(SimCommand.build(P, _ids(eng), Vector2i(6, 5), Vector2i(9, 5), kind))
		_run(sim, FieldWorks.work_ticks(kind) + 40)
		check_eq(sim.map.works_at(Vector2i(6, 5)), Works.Type.NONE, "%s needs its object card" % Works.Type.keys()[kind])


func test_free_works_orders_are_trenches_only() -> void:
	check(FieldWorks.is_buildable_kind(Works.Type.TRENCH), "trenches stay free")
	for kind: int in [Works.Type.WIRE, Works.Type.MG_NEST, Works.Type.OBS_POST]:
		check(not FieldWorks.is_buildable_kind(kind), "%s needs its object card (6A)" % Works.Type.keys()[kind])
