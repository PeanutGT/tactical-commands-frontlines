extends TestCase
## The rule-based opponent (section 12).

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
## Two HQs, two points centred (6.5, 2.5) and (33.5, 2.5).
const ROWS: Array[String] = [
	"hhh..................................hhh",
	"hhh..yyy........................yyy..hhh",
	"hhh..yyy........................yyy..hhh",
	"ppp..yyy........................yyy..eee",
	"ppp..................................eee",
	"ppp..................................eee",
]
const DECK: Array[StringName] = [
	&"infantry", &"apc", &"tank", &"scout_car", &"javelin", &"bazooka", &"mortar", &"supply_convoy",
]


func _sim(seed_value: int = 2, rows: Array[String] = ROWS) -> Simulation:
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 40
	map.config.hand_size = 4
	map.config.start_supply = 5
	map.config.supply_cap = 10
	var sim: Simulation = Simulation.new(map, seed_value)
	sim.economy_points = 13  # As on 河谷; two points alone would starve both sides.
	sim.setup_side(P, DECK)
	sim.setup_side(E, DECK)
	return sim


## ROWS with 30 more open columns in the middle, for sight checks that must
## reach past the 800 m HQ sight.
static func _wide_rows() -> Array[String]:
	var out: Array[String] = []
	for r: String in ROWS:
		out.append(r.substr(0, 20) + ".".repeat(30) + r.substr(20))
	return out


func _play(sim: Simulation, ai: AiPlayer, ticks: int) -> void:
	for i: int in ticks:
		sim.step()
		ai.update()


func test_plays_cards_and_takes_points() -> void:
	var sim: Simulation = _sim()
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
	_play(sim, ai, 160 * Simulation.TICK_RATE + 2 * CapturePoints.CAPTURE_TICKS)
	check(sim.field_weight(E) > 0, "has units on the field")
	check_eq(sim.poi_owner, [E, E] as Array[int], "took both points from an empty field")
	for c: SimCommand in sim.command_log:
		check_eq(c.side, E, "orders only its own side")


func test_pushes_for_the_hq_when_the_points_are_its() -> void:
	var sim: Simulation = _sim()
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
	_play(sim, ai, 240 * Simulation.TICK_RATE)
	check(sim.hq_hp(P) < UnitType.HQ_HP or sim.winner == E, "the player's HQ came under fire")


func test_easy_answers_later_than_hard() -> void:
	var first_deploy: Array[int] = []
	for d: AiPlayer.Difficulty in [AiPlayer.Difficulty.HARD, AiPlayer.Difficulty.EASY]:
		var sim: Simulation = _sim()
		var ai: AiPlayer = AiPlayer.new(sim, E, d, 2)
		_play(sim, ai, 5 * Simulation.TICK_RATE)
		first_deploy.append(sim.command_log[0].tick if not sim.command_log.is_empty() else 1 << 30)
	check(first_deploy[0] < first_deploy[1], "hard %d before easy %d" % first_deploy)


func test_ai_matches_replay() -> void:
	var hashes: Array[int] = []
	for run: int in 2:
		var sim: Simulation = _sim(11)
		var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.NORMAL, 11)
		_play(sim, ai, 60 * Simulation.TICK_RATE)
		hashes.append(sim.state_hash())
	check_eq(hashes[0], hashes[1], "same seed, same match")


func test_does_not_see_through_fog() -> void:
	var sim: Simulation = _sim(2, _wide_rows())
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
	var hidden: SimUnit = sim.spawn(UnitType.tank(), P, Vector2i(25, 4))
	sim.step()
	check(not sim.vision.sees(E, hidden), "out of the AI's sight")
	check(not ai._seen_enemies().has(hidden), "so the AI does not know about it")


func test_holds_the_high_ground_of_a_point() -> void:
	var rows: Array[String] = ["..........", "..........", "..........", "....y.....", "..........", ".........."]
	var heights: Array[String] = ["0000000000", "0000000000", "0000020000", "0000000000", "0000000000", "0000000000"]
	var map: GameMap = map_from_rows(rows, heights)
	var sim: Simulation = Simulation.new(map, 1)
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 1)
	var stand: Vector2i = ai.stand_cell(Vector2i(4, 3), false)
	check_eq(map.elevation_at(stand), map.elevation_at(Vector2i(5, 2)), "picks the hill cell, got %s" % stand)


func test_barrage_line_follows_the_enemy_spread() -> void:
	var sim: Simulation = _sim()
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
	var line_of: Array[SimUnit] = []
	for x: int in [14, 16, 18, 20]:
		line_of.append(sim.spawn(UnitType.infantry(), P, Vector2i(x, 4)))
	var ends: Array[Vector2i] = ai.barrage_line_for(line_of, line_of[1])
	check_eq(ends[0].y, ends[1].y, "runs along the row: %s" % [ends])
	check(absi(ends[1].x - ends[0].x) >= 6, "covers the spread: %s" % [ends])


func test_infantry_dig_in_at_the_front_point() -> void:
	var sim: Simulation = _sim()
	sim.poi_owner[1] = E
	sim.points.owner[1] = E
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
	var eng: SimUnit = sim.spawn(UnitType.of(&"infantry"), E, Vector2i(33, 4))
	# With supply it would build an object first (AiObjects).
	sim.sides[E].supply = 0.0
	var start: int = AiPlayer.DIG_EVERY_TICKS - sim.tick % AiPlayer.DIG_EVERY_TICKS
	for i: int in start + 1:
		sim.step()
		ai.update()
	sim.step()
	check(not eng.works_queue.is_empty() or eng.work != SimUnit.Work.NONE, "the squad got works to build")
	check_eq(eng.works_kind, Works.Type.TRENCH, "a trench first")


func test_cut_off_units_fall_back_into_supply() -> void:
	# Widened so the enemy's home supply (900 m) does not reach x 20.
	var sim: Simulation = _sim(2, widen_rows(ROWS, 20, 50))
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
	var u: SimUnit = sim.spawn(UnitType.tank(), E, Vector2i(20, 5))
	for i: int in 3 * Simulation.TICK_RATE:
		sim.step()
		ai.update()
	check(not sim.supply.in_supply(E, Vector2i(20, 5)), "the spot is out of supply")
	check(u.is_moving() or sim.supply.in_supply(E, u.cell()), "it heads back")


func test_the_final_push_goes_as_an_attack_arrow() -> void:
	var sim: Simulation = _sim()
	# On the front, holding every point is winning already and it would stay.
	sim.battle.score.goals = VictoryScore.of([VictoryScore.Goal.MORALE, VictoryScore.Goal.HQ])
	sim.battle.deploy_ticks = 0
	sim.poi_owner[0] = E
	sim.poi_owner[1] = E
	sim.points.owner[0] = E
	sim.points.owner[1] = E
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
	for y: int in [3, 4, 5]:
		sim.spawn(UnitType.tank(), E, Vector2i(34, y))
	sim.spawn(UnitType.tank(), E, Vector2i(32, 4))
	var arrow: bool = false
	for i: int in 3 * Simulation.TICK_RATE:
		sim.step()
		ai.update()
		for u: SimUnit in sim.units:
			arrow = arrow or (u.side == E and u.arrow_group != 0)
	check(arrow, "its units advance as one arrow")


## Enemy army at 70%+ of the cap with both points, ready to push.
func _ready_to_push() -> Array:
	var sim: Simulation = _sim()
	for i: int in 2:
		sim.poi_owner[i] = E
		sim.points.owner[i] = E
	for y: int in [3, 4, 5]:
		sim.spawn(UnitType.tank(), E, Vector2i(34, y))
	sim.spawn(UnitType.tank(), E, Vector2i(32, 4))
	return [sim, AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)]


func test_no_push_on_the_hq_while_deploying() -> void:
	var r: Array = _ready_to_push()
	var sim: Simulation = r[0]
	var ai: AiPlayer = r[1]
	check(sim.field_weight(E) >= sim.map.config.weight_cap * AiPlayer.ATTACK_AT, "army big enough")
	check(not ai.pushes_for_hq(), "nothing counts yet")
	sim.battle.deploy_ticks = 0
	check(ai.pushes_for_hq(), "after deployment it pushes")


func test_holds_its_lead_instead_of_pushing() -> void:
	var r: Array = _ready_to_push()
	var sim: Simulation = r[0]
	var ai: AiPlayer = r[1]
	sim.battle.deploy_ticks = 0
	sim.battle.score.share = [0.2, 0.8]
	check(not ai.pushes_for_hq(), "over the line it holds what it has")
	sim.battle.score.share = [0.25, 0.75]
	check(ai.pushes_for_hq(), "below it pushes")
	sim.battle.score.goals = VictoryScore.of([VictoryScore.Goal.MORALE, VictoryScore.Goal.HQ])
	sim.battle.score.morale = [200.0, 600.0]
	check(not ai.pushes_for_hq(), "the player's morale nearly gone: hold too")


func test_takes_a_point_back_when_the_player_is_over_the_line() -> void:
	var r: Array = _ready_to_push()
	var sim: Simulation = r[0]
	var ai: AiPlayer = r[1]
	sim.battle.deploy_ticks = 0
	sim.battle.score.share = [0.85, 0.15]
	check(ai.must_retake(), "the count is running against it")
	check(not ai.pushes_for_hq(), "a point is nearer than the HQ")
	var hq: Vector2i = ai.enemy_hq_cell()
	check(not ai.strike._places([Vector2i(6, 2)] as Array[Vector2i]).has(hq), "nor does a strike go there")
	check(ai.strike._should_start(AiStrike.MIN_GROUPS + AiStrike.MIN_LEFT), "a strike starts at once")
	sim.battle.score.share = [0.5, 0.5]
	check(ai.strike._places([] as Array[Vector2i]).has(hq), "with both points it may go for the HQ")
	sim.poi_owner[0] = P
	sim.points.owner[0] = P
	check(not ai.strike._places([] as Array[Vector2i]).has(hq), "not with only half of them")
	check(not ai.strike._should_start(AiStrike.MIN_GROUPS + AiStrike.MIN_LEFT), "otherwise only on a locked front")


func test_goes_for_the_hq_when_its_morale_is_nearly_gone() -> void:
	var sim: Simulation = _sim()
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
	sim.battle.deploy_ticks = 0
	sim.battle.score.goals = VictoryScore.of([VictoryScore.Goal.MORALE, VictoryScore.Goal.HQ])
	sim.battle.score.morale = [700.0, 200.0]
	check(ai.pushes_for_hq(), "nearly out: all in on the HQ")
	sim.battle.score.morale = [700.0, 700.0]
	check(not ai.pushes_for_hq(), "a small army when level does not")


func test_leaves_the_hq_alone_when_it_does_not_win() -> void:
	var r: Array = _ready_to_push()
	var sim: Simulation = r[0]
	var ai: AiPlayer = r[1]
	var hq: Vector2i = ai.enemy_hq_cell()
	sim.battle.deploy_ticks = 0
	sim.battle.score.goals = VictoryScore.of([VictoryScore.Goal.FRONT])
	check(not ai.pushes_for_hq(), "no push")
	check(not ai.strike._places([] as Array[Vector2i]).has(hq), "no strike")
	check(ai.targets_or_hq()[0] != hq, "with every point it stays at its foremost one")
	sim.battle.score.goals = VictoryScore.of([VictoryScore.Goal.MORALE])
	sim.battle.score.morale = [700.0, 200.0]
	check(not ai.must_attack() and not ai.pushes_for_hq(), "nor with its morale nearly gone")
	check_eq(ai.targets_or_hq()[0], hq, "but that is where the player's men come in")


func test_all_goals_together() -> void:
	var r: Array = _ready_to_push()
	var sim: Simulation = r[0]
	var ai: AiPlayer = r[1]
	sim.battle.deploy_ticks = 0
	sim.battle.score.goals = VictoryScore.of([VictoryScore.Goal.FRONT, VictoryScore.Goal.MORALE, VictoryScore.Goal.HQ])
	sim.battle.score.morale = [700.0, 200.0]
	sim.battle.score.share = [0.5, 0.5]
	check(ai.pushes_for_hq(), "nearly out of morale: the HQ")
	sim.battle.score.share = [0.85, 0.15]
	check(ai.must_retake() and not ai.pushes_for_hq(), "the player over the line as well: a point first")


## ROWS with a river down the middle and a 2×2 bridge.
const BRIDGE_ROWS: Array[String] = [
	"hhh................~~................hhh",
	"hhh..yyy...........~~...........yyy..hhh",
	"hhh..yyy...........bb...........yyy..hhh",
	"ppp..yyy...........bb...........yyy..eee",
	"ppp................~~................eee",
	"ppp................~~................eee",
]


func test_heads_for_bridges_it_does_not_control() -> void:
	var sim: Simulation = _sim(2, BRIDGE_ROWS)
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
	check_eq(sim.battle.crossings.size(), 1, "one bridge")
	var bridge: Vector2i = Vector2i(sim.battle.crossings[0].center.floor())
	check(ai.targets().has(bridge), "the bridge is a target: %s" % str(ai.targets()))
	sim.battle.crossing_holder[0] = E
	check(not ai.targets().has(bridge), "not once its ground is the AI's")
	sim.battle.crossing_holder[0] = VictoryScore.NO_SIDE
	sim.battle.score.share = [0.9, 0.1]
	check(not ai.targets().has(bridge), "nor while a point has to be taken back")


func test_a_bridge_it_stands_on_with_nobody_near_is_done() -> void:
	var sim: Simulation = _sim(2, BRIDGE_ROWS)
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
	var bridge: Vector2i = Vector2i(sim.battle.crossings[0].center.floor())
	ai.commander.look()
	check(ai.targets().has(bridge), "a target while nobody is there")
	var u: SimUnit = sim.spawn(UnitType.infantry(), E, bridge)
	ai.commander.look()
	check(not ai.targets().has(bridge), "its men are there and see nobody")
	u.hp = 0.0
	sim.step()
	ai.commander.look()
	check(not ai.targets().has(bridge), "nor do others come right after they left")
	sim.tick += roundi(AiCommander.BRIDGE_SEC * Simulation.TICK_RATE) + 1
	check(ai.targets().has(bridge), "but later again")
	sim.spawn(UnitType.infantry(), E, bridge)
	sim.spawn(UnitType.infantry(), P, bridge + Vector2i(-4, 1))
	sim.step()
	ai.commander.look()
	check(ai.targets().has(bridge), "and as long as the enemy is near")


func test_trailing_pulls_towards_points_worth_more() -> void:
	var sim: Simulation = _sim(2, BRIDGE_ROWS)
	var ai: AiPlayer = AiPlayer.new(sim, E, AiPlayer.Difficulty.HARD, 2)
	var from: Vector2 = Vector2(30.0, 4.0)
	var rich: Vector2i = Vector2i(sim.map.pois[0].center.floor())
	var poor: Vector2i = Vector2i(sim.map.pois[1].center.floor())
	sim.battle.point_worth = PackedFloat32Array([3.0, 1.0])
	sim.battle.score.share = [0.4, 0.6]
	check_eq(ai.target_distance(from, rich), from.distance_to(Vector2(rich)), "leading: plain distance")
	sim.battle.score.share = [0.6, 0.4]
	check(absf(ai.target_distance(from, rich) - from.distance_to(Vector2(rich)) * 2.0 / 3.0) < 0.001, "trailing: mean 2 over its 3")
	check_eq(ai.target_distance(from, poor), from.distance_to(Vector2(poor)), "one worth less is no nearer")
