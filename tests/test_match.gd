extends TestCase
## HQs, the ways a match ends (docs/core_redesign.md section 2; winning on
## the battle index is in test_battle.gd) and the points each side starts
## with (pacing decisions in progress.md).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const SEC_TICKS: int = Simulation.TICK_RATE
## Two HQs, two spawn zones, two 3×3 points centred (6.5, 2.5) and (33.5, 2.5).
const ROWS: Array[String] = [
	"hhh..................................hhh",
	"hhh..yyy........................yyy..hhh",
	"hhh..yyy........................yyy..hhh",
	"ppp..yyy........................yyy..eee",
	"ppp..................................eee",
	"ppp..................................eee",
]


func _sim(start_points: int = 0) -> Simulation:
	var map: GameMap = map_from_rows(ROWS)
	map.config.start_points = start_points
	return Simulation.new(map, 4)


func _run(sim: Simulation, ticks: int) -> void:
	for i: int in ticks:
		sim.step()


func _dummy(hp: float = 10000.0) -> UnitType:
	var t: UnitType = UnitType.new(&"dummy", "dummy", UnitType.Kind.INFANTRY, 0.0)
	t.max_hp = hp
	return t


func test_each_side_gets_an_hq_building() -> void:
	var sim: Simulation = _sim()
	check(sim.hq[P] != null and sim.hq[E] != null, "both HQs")
	check_eq(sim.hq_hp(P), UnitType.HQ_HP, "%d health" % UnitType.HQ_HP)
	check(sim.hq[P].type.structure and not sim.hq[P].can_move(), "a building that never moves")
	check_eq(sim.field_weight(P), 0, "weighs nothing")
	check(sim.vision.sees(E, sim.hq[P]), "always known to the enemy")
	sim.issue(SimCommand.move(P, PackedInt32Array([sim.hq[P].id]), Vector2i(10, 4)))
	_run(sim, 10)
	check_eq(sim.hq[P].pos, Vector2i(roundi(1.5 * Simulation.SUBCELL), roundi(1.5 * Simulation.SUBCELL)), "takes no orders")


func test_hq_gun_shoots_nearby_enemies() -> void:
	var sim: Simulation = _sim()
	var foe: SimUnit = sim.spawn(_dummy(), E, Vector2i(6, 1))
	var far: SimUnit = sim.spawn(_dummy(), E, Vector2i(14, 1))
	sim.step()
	check(absf(foe.type.max_hp - foe.hp - 30.0 * Simulation.DAMAGE_SCALE) < 0.001, "30 × 0.7 at 4.5 cells, lost %f" % (foe.type.max_hp - foe.hp))
	check_eq(far.hp, far.type.max_hp, "12.5 cells is beyond its 8")


func test_units_can_shoot_the_hq() -> void:
	var sim: Simulation = _sim()
	# Shields are down only in the decisive phase.
	sim.battle.deploy_ticks = 0
	sim.battle.decisive_ticks = 0
	var tank: SimUnit = sim.spawn(UnitType.tank(), E, Vector2i(9, 1))
	tank.hp = 100000.0
	sim.step()
	# Deep in enemy ground the tank is out of supply range: 80% firepower.
	var supply: float = 1.0 if sim.unit_supplied(tank) else Simulation.UNSUPPLIED_FIREPOWER
	check(absf(sim.hq_hp(P) - (UnitType.HQ_HP - 50.0 * Simulation.DAMAGE_SCALE * supply)) < 0.001, "tank shell through the HQ's own block, hp %f" % sim.hq_hp(P))


func test_destroying_the_hq_wins() -> void:
	var sim: Simulation = _sim()
	sim.hq[E].hp = 0.0
	sim.step()
	check_eq(sim.winner, P, "player wins")
	check_eq(sim.end_reason, Simulation.End.HQ_DESTROYED, "by HQ")
	var t: int = sim.tick
	sim.step()
	check_eq(sim.tick, t, "nothing runs after the end")


func test_no_map_ends_on_time() -> void:
	for dir: String in DirAccess.get_directories_at("res://maps"):
		var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://maps/%s/map.json" % dir))
		check_eq(int(config.get("timeLimitSec", 0)), 0, "%s has no time limit" % dir)
	var sim: Simulation = _sim()
	sim.tick = 3 * 3600 * SEC_TICKS
	sim.step()
	check_eq(sim.winner, Simulation.NO_WINNER, "still on after three hours")


func test_time_runs_out() -> void:
	var sim: Simulation = _sim()
	sim.map.config.time_limit_sec = 2
	sim.hq[E].hp -= 100.0
	_run(sim, Simulation.TICK_RATE * 2)
	check_eq(sim.winner, P, "index level: more HQ health left wins")
	check_eq(sim.end_reason, Simulation.End.TIME, "by time")
	var level: Simulation = _sim()
	level.map.config.time_limit_sec = 1
	_run(level, Simulation.TICK_RATE)
	check_eq(level.winner, Simulation.DRAW, "all level: draw")
	check_eq(level.time_left_sec(), 0.0, "clock at zero")


func test_time_runs_out_on_the_index() -> void:
	var sim: Simulation = _sim()
	sim.battle.deploy_ticks = SEC_TICKS
	sim.map.config.time_limit_sec = 30
	sim.poi_owner[0] = E
	sim.poi_owner[1] = E
	sim.hq[E].hp -= 100.0
	_run(sim, Simulation.TICK_RATE * 30)
	check(sim.battle.index.total < 0.0, "the enemy leads on the index: %f" % sim.battle.index.total)
	check_eq(sim.winner, E, "the index decides before HQ health")
	check_eq(sim.end_reason, Simulation.End.TIME, "by time")


func test_sides_start_with_the_points_nearest_home() -> void:
	var sim: Simulation = _sim(1)
	check_eq(sim.poi_owner, [P, E] as Array[int], "one each")
	check_eq(_sim(0).poi_owner, [CellGroup.NO_OWNER, CellGroup.NO_OWNER] as Array[int], "none by default")


func test_held_points_give_sight() -> void:
	var rows: Array[String] = []
	for r: String in ROWS:
		rows.append(r.replace("h", "."))
	var sim: Simulation = Simulation.new(map_from_rows(rows), 4)
	var foe: SimUnit = sim.spawn(_dummy(), E, Vector2i(14, 2))
	sim.step()
	check(not sim.vision.sees(P, foe), "nobody near")
	sim.poi_owner[0] = P
	_run(sim, Simulation.VISION_TICKS)
	check(sim.vision.sees(P, foe), "7.5 cells from a held point, inside its 10")


func test_hecheng_start_points() -> void:
	var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/hecheng"), 1)
	var mine: Array[float] = []
	for i: int in sim.map.pois.size():
		if sim.poi_owner[i] == P:
			mine.append(sim.map.elevation_at(Vector2i(sim.map.pois[i].center.floor())))
	mine.sort()
	check_eq(mine, [1.0, 3.0] as Array[float], "player: the square (1) and the high ground (3)")
	check_eq(sim.points_held(E), 2, "enemy: two as well")
	check_eq(sim.map.config.weight_cap, 100, "weight cap 100")


func test_starting_points_are_held_with_nobody_on_them() -> void:
	var sim: Simulation = _sim(1)
	for side: int in 2:
		check_eq(sim.points_held(side), 1, "holds its starting point")
		check_eq(sim.squads_of(side).size(), 0, "no free squads")
		check_eq(sim.field_weight(side), 0, "the whole setup weight is free")
	_run(sim, 5 * Simulation.TICK_RATE)
	check_eq(sim.points_held(P), 1, "and keeps it")
