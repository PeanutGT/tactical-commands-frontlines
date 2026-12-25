extends TestCase
## Match phases and the battle index in the simulation
## (docs/core_redesign.md sections 2-3): deployment shields the HQs and
## keeps the index at 0, the decisive phase drops the shields, and each of
## the four parts reads the battle.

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
## The player's point (left) on high ground, the other one low.
const HEIGHTS: Array[String] = [
	"0000000000000000000000000000000000000000",
	"0000011100000000000000000000000000000000",
	"0000011100000000000000000000000000000000",
	"0000011100000000000000000000000000000000",
	"0000000000000000000000000000000000000000",
	"0000000000000000000000000000000000000000",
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


func test_deployment_shields_hqs_and_keeps_the_index_at_zero() -> void:
	var sim: Simulation = _sim()
	check_eq(sim.battle.deploy_ticks, 180 * SEC, "3 minutes by default")
	sim.battle.deploy_ticks = 40 * SEC
	sim.poi_owner[0] = P
	sim.poi_owner[1] = P
	_run(sim, 39 * SEC)
	check(sim.influence.controlled_value(P) > sim.influence.controlled_value(E), "the player already controls more ground")
	check_eq(sim.phase(), Battle.Phase.DEPLOY, "still deploying")
	check(sim.hq_shielded(), "HQs shielded")
	check_eq(sim.battle.index.total, 0.0, "index stays at 0")
	check_eq(sim.battle.index.parts, PackedFloat32Array([0.0, 0.0, 0.0, 0.0]), "no part counts")
	_run(sim, 2 * SEC)
	check_eq(sim.phase(), Battle.Phase.ENGAGE, "engagement after 40 s")
	check(sim.hq_shielded(), "shields stay up while engaging")
	check(sim.battle.index.parts[BattleIndex.Part.CONTROL] > 0.0, "control counts now: %f" % sim.battle.index.parts[0])
	check(_has_event(sim, BattleEvent.Kind.DEPLOY_OVER), "end of deployment is an event")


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


func test_war_counts_soldier_value_lost_after_deployment() -> void:
	var sim: Simulation = _sim()
	sim.battle.deploy_ticks = 2 * SEC
	var early: SimUnit = sim.spawn(_dummy(10), E, Vector2i(20, 4))
	var late: SimUnit = sim.spawn(_dummy(8, 1, 10000.0, 4), E, Vector2i(20, 3))
	var hurt: SimUnit = sim.spawn(_dummy(4, 1, 100.0, 4), E, Vector2i(21, 3))
	var scratched: SimUnit = sim.spawn(_dummy(6, 1, 100.0, 3), E, Vector2i(21, 4))
	early.hp = 0.0
	_run(sim, 3 * SEC)
	check_eq(sim.battle.index.parts[BattleIndex.Part.WAR], 0.0, "a loss while deploying does not count")
	late.hp = 0.0
	hurt.hp = 50.0
	scratched.hp = 90.0
	_run(sim, SEC)
	# 4 soldiers × 2 + 2 soldiers × 1 = 10 of the 40 that maxes the part: 25 × 10 / 40.
	check(absf(sim.battle.index.parts[BattleIndex.Part.WAR] - 6.25) < 0.001, "war +6.25, got %f" % sim.battle.index.parts[1])
	check_eq(sim.battle.lost_value(sim, E), 10.0, "soldier value lost")
	check_eq(sim.battle.lost_value(sim, P), 0.0, "player lost nothing")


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


func test_supply_part_reads_supply_range_and_trucks() -> void:
	# Widened so the enemy's home supply (900 m) does not reach x 20.
	var sim: Simulation = _sim(widen_rows(ROWS, 20, 50))
	sim.battle.deploy_ticks = SEC
	sim.poi_owner[0] = P
	# In the player's supply (next to its point); the enemy's unit far from
	# anything the enemy holds.
	sim.spawn(_dummy(), P, Vector2i(9, 4))
	sim.spawn(_dummy(), E, Vector2i(20, 4))
	_run(sim, 2 * SEC)
	check_eq(Battle.supplied_share(sim, P), 1.0, "all player strength supplied")
	check_eq(Battle.supplied_share(sim, E), 0.0, "enemy cut off")
	check(absf(sim.battle.index.parts[BattleIndex.Part.SUPPLY] - 10.0) < 0.001, "0.5 × 20, got %f" % sim.battle.index.parts[2])
	var truck: SimUnit = sim.spawn(UnitType.supply_truck(), E, Vector2i(30, 4))
	truck.card = &"supply_convoy"
	truck.convoy_goal = SimUnit.GOAL_HQ
	truck.hp = 0.0
	_run(sim, SEC)
	check_eq(sim.battle.trucks_lost[E], 1, "a truck lost")
	check(absf(sim.battle.index.parts[BattleIndex.Part.SUPPLY] - 12.0) < 0.001, "+0.3 × 20 / 3, got %f" % sim.battle.index.parts[2])
	check(_has_event(sim, BattleEvent.Kind.TRUCK_LOST), "told as an event")
	check(absf(sim.battle.index.parts[BattleIndex.Part.WAR] - 25.0 / 40.0) < 0.001, "the truck's card counts as war value too")


func test_supply_part_reads_points_cut_off_from_the_rear() -> void:
	var sim: Simulation = _sim()
	sim.battle.deploy_ticks = SEC
	# The enemy holds the point next to the player's HQ; a band of player
	# strength across the whole map stands between it and the enemy's rear.
	sim.poi_owner[0] = E
	for y: int in [0, 2, 4]:
		sim.spawn(_dummy(0, 10), P, Vector2i(20, y))
	_run(sim, 2 * SEC)
	check_eq(Battle.linked_share(sim, E), 1.0, "linked while the band is not yet controlled")
	check_eq(Battle.linked_share(sim, P), 1.0, "holding nothing: nothing cut off")
	_run(sim, 25 * SEC)
	for y: int in 6:
		check_eq(sim.influence.controller_at(Vector2i(20, y)), P, "band controlled at row %d" % y)
	check_eq(Battle.linked_share(sim, E), 0.0, "the enemy's point is cut off from its rear")
	check(absf(sim.battle.index.parts[BattleIndex.Part.SUPPLY] - 4.0) < 0.001, "0.2 × 20 for the cut-off point, got %f" % sim.battle.index.parts[2])


func test_control_level_changes_are_events() -> void:
	var sim: Simulation = _sim()
	sim.battle.deploy_ticks = 40 * SEC
	sim.poi_owner[0] = P
	sim.poi_owner[1] = P
	_run(sim, 39 * SEC)
	check_eq(sim.battle.control_level, 0, "no level while deploying")
	_run(sim, 3 * SEC)
	check(sim.battle.control_level > 0, "the player leads on control: %d (part %f)" % [sim.battle.control_level, sim.battle.index.parts[0]])
	var found: bool = false
	for e: BattleEvent in sim.battle.events:
		if e.kind == BattleEvent.Kind.CONTROL_LEVEL:
			found = e.side == P and e.level == sim.battle.control_level
	check(found, "the new level is an event")


func test_control_level_holds_near_its_threshold() -> void:
	check_eq(Battle.next_control_level(4.9, 0), 0, "under 5: level")
	check_eq(Battle.next_control_level(6.0, 0), 1, "slight edge")
	check_eq(Battle.next_control_level(4.5, 1), 1, "just under 5 keeps it")
	check_eq(Battle.next_control_level(3.9, 1), 0, "a point under drops it")
	check_eq(Battle.next_control_level(16.0, 1), 2, "rising is at once")
	check_eq(Battle.next_control_level(14.5, 2), 2, "kept")
	check_eq(Battle.next_control_level(13.9, 2), 1, "dropped one level")
	check_eq(Battle.next_control_level(-6.0, 1), -1, "swung to the enemy")
	check_eq(Battle.next_control_level(-30.0, 0), -3, "enemy large lead")


func test_objective_counts_high_ground_points() -> void:
	var sim: Simulation = _sim(ROWS, HEIGHTS)
	check_eq(sim.battle.sites.size(), 1, "only the high point is a key site")
	sim.battle.deploy_ticks = SEC
	sim.poi_owner[0] = P
	_run(sim, 2 * SEC)
	check_eq(sim.battle.index.parts[BattleIndex.Part.OBJECTIVE], 20.0, "the one key site: +20")
	sim.poi_owner[0] = E
	_run(sim, SEC)
	check_eq(sim.battle.index.parts[BattleIndex.Part.OBJECTIVE], -20.0, "lost to the enemy: −20")
	var last: BattleEvent = sim.battle.events[sim.battle.events.size() - 1]
	check_eq([last.kind, last.side, last.was, last.site], [BattleEvent.Kind.SITE, E, P, 0], "site event")
	check_eq(last.delta, -40.0, "swing of 40")


func test_objective_counts_bridges_by_control() -> void:
	var sim: Simulation = _sim(BRIDGE_ROWS)
	check_eq(sim.battle.sites.size(), 1, "the bridge is a key site")
	sim.battle.deploy_ticks = SEC
	sim.spawn(_dummy(0, 5), P, Vector2i(17, 3))
	_run(sim, 10 * SEC)
	check_eq(sim.battle.site_holder[0], BattleIndex.NO_SIDE, "contested for the first 20 s")
	_run(sim, 15 * SEC)
	check_eq(sim.battle.site_holder[0], P, "controlled")
	check_eq(sim.battle.index.parts[BattleIndex.Part.OBJECTIVE], 20.0, "+20")


func test_holding_80_for_60_seconds_wins_the_match() -> void:
	var sim: Simulation = _sim(ROWS, HEIGHTS)
	sim.battle.deploy_ticks = 25 * SEC
	sim.poi_owner[0] = P
	sim.poi_owner[1] = P
	# Player strength well forward but short of the enemy HQ's own ground (a
	# unit inside the enemy's control zone would be cut off from supply).
	sim.spawn(_dummy(0, 10), P, Vector2i(24, 4))
	# An enemy squad cut off in the middle, and 40 of value about to be lost
	# (weightless, so they hold no ground).
	sim.spawn(_dummy(0, 0), E, Vector2i(20, 4))
	var doomed: SimUnit = sim.spawn(_dummy(40, 0), E, Vector2i(20, 3))
	_run(sim, 26 * SEC)
	doomed.hp = 0.0
	for i: int in 3:
		var t: SimUnit = sim.spawn(UnitType.supply_truck(), E, Vector2i(18 + i, 5))
		t.convoy_goal = SimUnit.GOAL_HQ
		t.hp = 0.0
	_run(sim, SEC)
	check(sim.battle.index.total >= 80.0, "index past +80: %s" % str(sim.battle.index.parts))
	_run(sim, 58 * SEC)
	check_eq(sim.winner, Simulation.NO_WINNER, "59 s held: not yet")
	_run(sim, SEC)
	check_eq(sim.winner, P, "60 s held: the player wins")
	check_eq(sim.end_reason, Simulation.End.INDEX, "by the battle index")
	check(sim.stats[P].peak_index >= 80, "peak index kept for the results: %d" % sim.stats[P].peak_index)
