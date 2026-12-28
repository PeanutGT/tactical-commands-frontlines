extends TestCase
## The ways to win on the score (VictoryScore), as pure numbers:
## 據點戰線 counts while a side is over the line and runs back slowly below
## it; 雙方士氣 falls with losses and with holding fewer points.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const SEC: int = Simulation.TICK_RATE
const NONE: int = VictoryScore.NO_SIDE


func _score(own: float, enemy: float, mode: VictoryScore.Goal = VictoryScore.Goal.FRONT) -> VictoryScore:
	var s: VictoryScore = VictoryScore.new()
	s.goals = VictoryScore.of([mode])
	s.share = [own, enemy]
	return s


## `seconds` once-a-second updates; who won at the last.
func _run(s: VictoryScore, seconds: int, lost: Array[float] = [0.0, 0.0]) -> int:
	var won: int = NONE
	for i: int in seconds:
		won = s.advance(SEC, lost)
	return won


func test_the_line_held_for_five_minutes_wins() -> void:
	var s: VictoryScore = _score(0.8, 0.2)
	check_eq(_run(s, 299), NONE, "4:59 is not enough")
	check_eq(s.leader, P, "the player is over the line")
	check_eq(s.hold_left_sec(P), 1.0, "one second left")
	check_eq(s.advance(SEC, [0.0, 0.0]), P, "5:00 wins")


func test_the_enemy_wins_the_same_way() -> void:
	check_eq(_run(_score(0.1, 0.9), 300), E, "over the line from the other side")


func test_short_of_the_line_never_counts() -> void:
	var s: VictoryScore = _score(0.79, 0.0)
	check_eq(_run(s, 3600), NONE, "79% for an hour")
	check_eq(s.hold_ticks, [0, 0] as Array[int], "no count")


func test_the_count_runs_back_slowly_below_the_line() -> void:
	var s: VictoryScore = _score(0.85, 0.15)
	_run(s, 200)
	s.share = [0.7, 0.3]
	check_eq(_run(s, 60), NONE, "below the line")
	check_eq(s.leader, NONE, "nobody over it")
	check_eq(s.hold_ticks[P], 170 * SEC, "a minute below costs half a minute")
	s.share = [0.85, 0.15]
	check_eq(_run(s, 129), NONE, "129 s more")
	check_eq(s.advance(SEC, [0.0, 0.0]), P, "170 + 130 = 300 s")
	s.share = [0.0, 0.0]
	_run(s, 3600)
	check_eq(s.hold_ticks[P], 0, "never below nothing")


func test_losses_do_not_matter_on_the_front() -> void:
	check_eq(_run(_score(0.5, 0.5), 60, [5000.0, 0.0]), NONE, "only points do")


func test_morale_falls_with_value_lost() -> void:
	var s: VictoryScore = _score(0.5, 0.5, VictoryScore.Goal.MORALE)
	check_eq(_run(s, 60, [100.0, 0.0]), NONE, "still on")
	check_eq(s.morale, [800.0, 1000.0] as Array[float], "2 for each supply of value lost, no drain when level")
	check_eq(s.advance(SEC, [500.0, 10.0]), E, "none left: the other side wins")


func test_holding_fewer_points_drains_morale() -> void:
	var s: VictoryScore = _score(0.25, 0.75, VictoryScore.Goal.MORALE)
	check_eq(s.drain_per_min(P), 10.0, "half of the map behind: 10 a minute")
	check_eq(s.drain_per_min(E), 0.0, "the side ahead loses nothing")
	_run(s, 120)
	check(absf(s.morale[P] - 980.0) < 0.01, "2 minutes: %f" % s.morale[P])
	check_eq(s.morale[E], 1000.0, "untouched")


func test_both_out_of_morale_at_once() -> void:
	check_eq(_run(_score(0.5, 0.5, VictoryScore.Goal.MORALE), 1, [900.0, 700.0]), Simulation.DRAW, "a draw")


func test_holding_the_whole_map_does_not_win_on_morale_at_once() -> void:
	check_eq(_run(_score(1.0, 0.0, VictoryScore.Goal.MORALE), 600), NONE, "ten minutes of all points is not a win yet")


func test_lead_reads_the_mode() -> void:
	var s: VictoryScore = _score(0.6, 0.2)
	check(absf(s.lead(P) - 0.4) < 0.001 and absf(s.lead(E) + 0.4) < 0.001, "points held")
	s.goals = VictoryScore.of([VictoryScore.Goal.MORALE])
	s.morale = [400.0, 900.0]
	check_eq(s.lead(P), -0.5, "morale left")


func test_with_both_scores_the_first_reached_wins() -> void:
	var s: VictoryScore = _score(0.85, 0.15)
	s.goals = VictoryScore.of([VictoryScore.Goal.FRONT, VictoryScore.Goal.MORALE])
	check_eq(_run(s, 10, [500.0, 0.0]), E, "the player held the line, but its morale ran out first")
	check_eq(s.won_by, VictoryScore.Goal.MORALE, "by morale")
	s = _score(0.85, 0.15)
	s.goals = VictoryScore.of([VictoryScore.Goal.FRONT, VictoryScore.Goal.MORALE])
	check_eq(_run(s, 300), P, "nobody lost: the line held for five minutes")
	check_eq(s.won_by, VictoryScore.Goal.FRONT, "by points")


func test_only_the_hq_leaves_the_score_alone() -> void:
	var s: VictoryScore = _score(1.0, 0.0)
	s.goals = VictoryScore.of([VictoryScore.Goal.HQ])
	check_eq(_run(s, 3600, [0.0, 900.0]), NONE, "an hour of everything wins nothing")
	check_eq(s.lead(P), 0.0, "and leads by nothing")


func test_saved_goals() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	check_eq(VictoryScore.load_goals(cfg, "match"), VictoryScore.DEFAULT_GOALS, "the line and the HQ the first time")
	cfg.set_value("match", "victory", 1)
	check_eq(VictoryScore.load_goals(cfg, "match"), VictoryScore.of([VictoryScore.Goal.MORALE, VictoryScore.Goal.HQ]), "an old pick keeps the HQ")
	cfg.set_value("match", "goals", VictoryScore.of([VictoryScore.Goal.MORALE]))
	check_eq(VictoryScore.load_goals(cfg, "match"), VictoryScore.of([VictoryScore.Goal.MORALE]), "a new one is taken as it is")
	cfg.set_value("match", "goals", 0)
	check_eq(VictoryScore.load_goals(cfg, "match"), VictoryScore.DEFAULT_GOALS, "never none")
