extends TestCase
## Match phases and the score in the simulation (docs/core_redesign.md
## sections 2-3): deployment shields the HQs and the score stands still, the
## decisive phase drops the shields, points and losses feed VictoryScore.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const SEC: int = Simulation.TICK_RATE
## Two HQs, two spawn zones, two 3×3 points centred (6.5, 2.5) and (33.5, 2.5).
const ROWS: Array[String] = [
	"hhh..................................hhh",
	"hhh..yyy........................yyy..hhh",
	"hhh..yyy........................yyy..hhh",
	"ppp..yyy........................yyy..eee",
	"ppp..................................eee",
	"ppp..................................eee",
]
## A river with a 2×3 bridge in the middle; no HQs or points.
const BRIDGE_ROWS: Array[String] = [
	"...................~~...................",
	"...................~~...................",
	"...................bb...................",
	"...................bb...................",
	"...................bb...................",
	"...................~~...................",
	"...................~~...................",
]


func _sim(rows: Array[String] = ROWS, heights: Array[String] = []) -> Simulation:
	return Simulation.new(map_from_rows(rows, heights), 4)


func _run(sim: Simulation, ticks: int) -> void:
	for i: int in ticks:
		sim.step()


## A unit that cannot shoot or move, worth `cost`, weighing `weight`, of
## `figures` soldiers.
func _dummy(cost: int = 0, weight: int = 1, hp: float = 10000.0, figures: int = 1) -> UnitType:
	var t: UnitType = UnitType.new(&"dummy", "dummy", UnitType.Kind.INFANTRY, 0.0)
	t.figures = figures
	t.max_hp = hp
	t.cost = cost
	t.weight = weight
	return t


func _has_event(sim: Simulation, kind: BattleEvent.Kind) -> bool:
	for e: BattleEvent in sim.battle.events:
		if e.kind == kind:
			return true
	return false


func test_deployment_shields_hqs_and_keeps_the_score_still() -> void:
	var sim: Simulation = _sim()
	check_eq(sim.battle.deploy_ticks, 180 * SEC, "3 minutes by default")
	sim.battle.deploy_ticks = 40 * SEC
	sim.poi_owner[0] = P
	sim.poi_owner[1] = P
	_run(sim, 39 * SEC)
	check_eq(sim.phase(), Battle.Phase.DEPLOY, "still deploying")
	check(sim.hq_shielded(), "HQs shielded")
	check_eq(sim.battle.score.share, [1.0, 0.0] as Array[float], "the shares show already")
	check_eq(sim.battle.score.hold_ticks, [0, 0] as Array[int], "but nothing counts")
	_run(sim, 2 * SEC)
	check_eq(sim.phase(), Battle.Phase.ENGAGE, "engagement after 40 s")
	check(sim.hq_shielded(), "shields stay up while engaging")
	check(sim.battle.score.hold_ticks[P] > 0, "now it counts")
	check(_has_event(sim, BattleEvent.Kind.DEPLOY_OVER), "end of deployment is an event")
	check(_has_event(sim, BattleEvent.Kind.HOLD_STARTED), "so is going over the line")


func test_shielded_hq_takes_no_damage() -> void:
	var sim: Simulation = _sim()
	# Tanks next to the HQ (they fall back once the HQ's guns break them).
	var tank: SimUnit = sim.spawn(UnitType.tank(), E, Vector2i(9, 1))
	tank.hp = 100000.0
	_run(sim, SEC)
	check_eq(sim.hq_hp(P), UnitType.HQ_HP, "untouched while shielded")
	check(tank.target_id != sim.hq[P].id, "no unit picks a shielded HQ")
	sim.battle.deploy_ticks = sim.tick
	sim.battle.decisive_ticks = sim.tick
	var second: SimUnit = sim.spawn(UnitType.tank(), E, Vector2i(8, 1))
	second.hp = 100000.0
	_run(sim, SEC)
	check_eq(sim.phase(), Battle.Phase.DECISIVE, "decisive")
	check(not sim.hq_shielded(), "shields down")
	check(sim.hq_hp(P) < UnitType.HQ_HP, "now it takes damage: %f" % sim.hq_hp(P))


func test_shields_drop_at_twenty_four_minutes() -> void:
	var sim: Simulation = _sim()
	check_eq(sim.battle.decisive_ticks, 1440 * SEC, "24 minutes by default")
	sim.battle.deploy_ticks = 1 * SEC
	sim.battle.decisive_ticks = 3 * SEC
	_run(sim, 2 * SEC)
	check_eq(sim.phase(), Battle.Phase.ENGAGE, "engaging at 2 s")
	_run(sim, SEC)
	check_eq(sim.phase(), Battle.Phase.DECISIVE, "decisive at 3 s")
	check(_has_event(sim, BattleEvent.Kind.DECISIVE), "told as an event")


func test_an_enemy_near_an_hq_after_deployment_drops_the_shields() -> void:
	var sim: Simulation = _sim()
	sim.battle.deploy_ticks = 2 * SEC
	# 5.5 cells (110 m) from the player's HQ centre, inside 150 m.
	sim.spawn(_dummy(), E, Vector2i(7, 1))
	_run(sim, SEC)
	check_eq(sim.phase(), Battle.Phase.DEPLOY, "not while deploying")
	_run(sim, (BattleRules.HQ_APPROACH_HOLD_SEC - 1) * SEC)
	check_eq(sim.phase(), Battle.Phase.ENGAGE, "a raid has to stay a while")
	_run(sim, 2 * SEC)
	check_eq(sim.phase(), Battle.Phase.DECISIVE, "decisive once it has stayed %d s" % BattleRules.HQ_APPROACH_HOLD_SEC)
	var far: Simulation = _sim()
	far.battle.deploy_ticks = 2 * SEC
	# 8.5 cells (170 m) away.
	far.spawn(_dummy(), E, Vector2i(10, 1))
	_run(far, (BattleRules.HQ_APPROACH_HOLD_SEC + 5) * SEC)
	check_eq(far.phase(), Battle.Phase.ENGAGE, "170 m is not near")


func test_a_raid_that_leaves_starts_the_count_again() -> void:
	var sim: Simulation = _sim()
	sim.battle.deploy_ticks = 2 * SEC
	var u: SimUnit = sim.spawn(_dummy(), E, Vector2i(7, 1))
	_run(sim, (BattleRules.HQ_APPROACH_HOLD_SEC - 5) * SEC)
	u.pos = Vector2i(22, 1) * Simulation.SUBCELL
	_run(sim, 2 * SEC)
	u.pos = Vector2i(7, 1) * Simulation.SUBCELL
	_run(sim, (BattleRules.HQ_APPROACH_HOLD_SEC - 5) * SEC)
	check_eq(sim.phase(), Battle.Phase.ENGAGE, "two short visits do not add up")


func test_soldier_value_splits_the_card_over_its_soldiers() -> void:
	var sim: Simulation = _sim()
	var u: SimUnit = sim.spawn(_dummy(8, 1, 100.0, 4), E, Vector2i(20, 4))
	check_eq(Battle.soldier_value(u), 2.0, "8 over 4 soldiers")
	check_eq(Battle.soldiers_lost(u), 0, "none lost at full strength")
	u.hp = 99.0
	check_eq(Battle.soldiers_lost(u), 0, "a scratch costs no soldier")
	u.hp = 50.0
	check_eq(Battle.soldiers_lost(u), 2, "half strength: 2 of 4 down")


func test_soldier_value_lost_counts_after_deployment() -> void:
	var sim: Simulation = _sim()
	sim.battle.score.mode = VictoryScore.Mode.MORALE
	sim.battle.deploy_ticks = 2 * SEC
	var early: SimUnit = sim.spawn(_dummy(10), E, Vector2i(20, 4))
	var late: SimUnit = sim.spawn(_dummy(8, 1, 10000.0, 4), E, Vector2i(20, 3))
	var hurt: SimUnit = sim.spawn(_dummy(4, 1, 100.0, 4), E, Vector2i(21, 3))
	var scratched: SimUnit = sim.spawn(_dummy(6, 1, 100.0, 3), E, Vector2i(21, 4))
	early.hp = 0.0
	_run(sim, 3 * SEC)
	check_eq(sim.battle.score.morale[E], 1000.0, "a loss while deploying does not count")
	late.hp = 0.0
	hurt.hp = 50.0
	scratched.hp = 90.0
	_run(sim, SEC)
	# 4 soldiers × 2 + 2 soldiers × 1.
	check_eq(sim.battle.lost_value(sim, E), 10.0, "soldier value lost")
	check_eq(sim.battle.lost_value(sim, P), 0.0, "player lost nothing")
	check_eq(sim.battle.score.morale, [1000.0, 980.0] as Array[float], "2 morale each")


func test_a_unit_driven_off_counts_only_its_soldiers_down() -> void:
	var sim: Simulation = _sim()
	sim.battle.deploy_ticks = SEC
	_run(sim, 2 * SEC)
	var u: SimUnit = sim.spawn(_dummy(9, 1, 90.0, 9), E, Vector2i(20, 4))
	u.hp = 30.0
	sim.battle.note_gone(u, false, sim.tick)
	sim.units.erase(u)
	check_eq(sim.battle.lost_value(sim, E), 6.0, "6 of 9 soldiers down, 1 each")


func test_a_friendly_kill_is_an_own_loss() -> void:
	var sim: Simulation = _sim(["..........", ".........."])
	sim.battle.deploy_ticks = SEC
	_run(sim, SEC)
	var m: SimUnit = sim.spawn(UnitType.infantry(), P, Vector2i(0, 0))
	var f: SimUnit = sim.spawn(_dummy(6, 1, 7.0), P, Vector2i(3, 0))
	sim.issue(SimCommand.attack(P, PackedInt32Array([m.id]), f.id))
	sim.step()
	check(sim.unit(f.id) == null, "force-attacked friend killed")
	check_eq(sim.battle.lost_value(sim, P), 6.0, "its card value counts against the player")


func test_a_truck_lost_is_an_event_and_a_loss() -> void:
	var sim: Simulation = _sim()
	sim.battle.deploy_ticks = SEC
	_run(sim, 2 * SEC)
	var truck: SimUnit = sim.spawn(UnitType.supply_truck(), E, Vector2i(30, 4))
	truck.card = &"supply_convoy"
	truck.convoy_goal = SimUnit.GOAL_HQ
	truck.hp = 0.0
	_run(sim, SEC)
	check(_has_event(sim, BattleEvent.Kind.TRUCK_LOST), "told as an event")
	check_eq(sim.battle.lost_value(sim, E), float(Card.cost(&"supply_convoy")), "its card's value")


func test_points_changing_hands_are_events() -> void:
	var sim: Simulation = _sim()
	sim.battle.deploy_ticks = SEC
	sim.poi_owner[0] = P
	_run(sim, 2 * SEC)
	check(not _has_event(sim, BattleEvent.Kind.POINT), "not those held since deployment")
	sim.poi_owner[0] = E
	_run(sim, SEC)
	var last: BattleEvent = sim.battle.events.back()
	check_eq([last.kind, last.side, last.was, last.point], [BattleEvent.Kind.POINT, E, P, 0], "taken by the enemy")
	check_eq(last.delta, -100.0, "half of the map from one side to the other")


func test_points_count_what_the_map_says_they_are_worth() -> void:
	var map: GameMap = map_from_rows(ROWS)
	map.poi_value[0] = 1.0
	map.poi_value[1] = 4.0
	var sim: Simulation = Simulation.new(map, 4)
	sim.poi_owner[1] = P
	_run(sim, SEC)
	check(absf(sim.battle.score.share[P] - 0.8) < 0.001, "4 of 5: %f" % sim.battle.score.share[P])
	check(sim.battle.score.over_line(P), "which is over the line")


func test_every_map_needs_an_enemy_point_to_win_on_points() -> void:
	for dir: String in ["hegu288", "heyi", "hegu", "hewan"]:
		var map: GameMap = MapLoader.load_map("res://maps/" + dir)
		var battle: Battle = Battle.new(map)
		var all: float = 0.0
		var home: Array[float] = [0.0, 0.0]
		for i: int in battle.point_worth.size():
			all += battle.point_worth[i]
			if map.poi_home[i] >= 0:
				home[map.poi_home[i]] += battle.point_worth[i]
		for side: int in 2:
			var most: float = (all - home[1 - side]) / all
			check(most < BattleRules.WIN_SHARE and most > 0.6, "%s side %d: %.2f without the enemy's own" % [dir, side, most])


func test_bridges_are_held_by_control() -> void:
	var sim: Simulation = _sim(BRIDGE_ROWS)
	check_eq(sim.battle.crossings.size(), 1, "one bridge")
	sim.battle.deploy_ticks = SEC
	sim.spawn(_dummy(0, 5), P, Vector2i(17, 3))
	_run(sim, 10 * SEC)
	check_eq(sim.battle.crossing_holder[0], VictoryScore.NO_SIDE, "contested for the first 20 s")
	_run(sim, 15 * SEC)
	check_eq(sim.battle.crossing_holder[0], P, "controlled")


func test_holding_the_points_for_five_minutes_wins_the_match() -> void:
	var sim: Simulation = _sim()
	sim.battle.deploy_ticks = SEC
	sim.poi_owner[0] = P
	sim.poi_owner[1] = P
	_run(sim, 299 * SEC)
	check_eq(sim.winner, Simulation.NO_WINNER, "not yet")
	_run(sim, 2 * SEC)
	check_eq(sim.winner, P, "300 s: the player wins")
	check_eq(sim.end_reason, Simulation.End.POINTS, "on points")


func test_running_out_of_morale_loses_the_match() -> void:
	var sim: Simulation = _sim()
	sim.battle.score.mode = VictoryScore.Mode.MORALE
	sim.battle.deploy_ticks = SEC
	var a: SimUnit = sim.spawn(_dummy(400), P, Vector2i(20, 4))
	var b: SimUnit = sim.spawn(_dummy(100), P, Vector2i(20, 3))
	_run(sim, 2 * SEC)
	a.hp = 0.0
	_run(sim, SEC)
	check_eq(sim.winner, Simulation.NO_WINNER, "200 left")
	check(_has_event(sim, BattleEvent.Kind.MORALE_LOW), "a warning")
	b.hp = 0.0
	_run(sim, SEC)
	check_eq(sim.winner, E, "none left")
	check_eq(sim.end_reason, Simulation.End.MORALE, "by morale")
