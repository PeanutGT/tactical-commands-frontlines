extends TestCase
## Watching two AIs fight: whose eyes the picture uses, the words for the two
## sides, and what the status panels say about each of them.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const Orders = preload("res://tests/test_group_orders.gd")
const Battles = preload("res://tests/test_battle.gd")
const FAR: Vector2i = Vector2i(60, 40)


## A side's unit nobody on the other side can see.
func _with_hidden_foe() -> Array:
	var sim: Simulation = Orders.make_sim(true)
	var foe: SimUnit = sim.spawn(UnitType.infantry(), E, FAR)
	sim.vision.seen[P] = {}
	sim.vision.fog[P].fill(Vision.Fog.EXPLORED)
	return [sim, foe]


# --- Whose eyes ---------------------------------------------------------------

func test_one_side_sees_only_what_its_vision_does() -> void:
	var set_up: Array = _with_hidden_foe()
	var v: Vision = (set_up[0] as Simulation).vision
	check(not Viewer.sees(v, P, set_up[1]), "hidden from blue")
	check(not Viewer.sees_id(v, P, 99, E), "a squad too")
	check(not Viewer.cell_visible(v, P, FAR), "and its ground")
	check_eq(Viewer.fog(v, P), v.fog[P], "blue's own fog")


func test_the_whole_view_sees_everything() -> void:
	var set_up: Array = _with_hidden_foe()
	var v: Vision = (set_up[0] as Simulation).vision
	check(Viewer.sees(v, Viewer.ALL, set_up[1]), "the unit")
	check(Viewer.sees_id(v, Viewer.ALL, 99, E) and Viewer.sees_id(v, Viewer.ALL, 98, P), "squads of both")
	check(Viewer.cell_visible(v, Viewer.ALL, FAR), "the ground")
	var fog: PackedByteArray = Viewer.fog(v, Viewer.ALL)
	check_eq(fog.size(), v.map.width * v.map.height, "one value per cell")
	check_eq(fog.count(Vision.Fog.VISIBLE), fog.size(), "no fog anywhere")


func test_the_whole_view_gives_neither_ai_anything() -> void:
	var set_up: Array = _with_hidden_foe()
	var sim: Simulation = set_up[0]
	var before: int = sim.state_hash()
	Viewer.fog(sim.vision, Viewer.ALL)
	check_eq(sim.state_hash(), before, "the match is untouched")
	check(not sim.vision.sees(P, set_up[1]), "blue still does not see it")


func test_drones_of_both_sides_show_in_the_whole_view() -> void:
	var sim: Simulation = Orders.make_sim(true)
	sim.vision.add_drone(P, Vector2(5, 5), 3.0)
	sim.vision.add_drone(E, Vector2(50, 5), 3.0)
	check_eq(Viewer.drones(sim.vision, P).size(), 1, "own only")
	check_eq(Viewer.drones(sim.vision, Viewer.ALL).size(), 2, "both")


# --- Words --------------------------------------------------------------------

func test_words_name_the_sides_by_colour_while_watching() -> void:
	SideNames.watching = true
	var none: PackedStringArray = PackedStringArray()
	var names: PackedStringArray = PackedStringArray(["北村"])
	var taken: BattleEvent = BattleEvent.make(0, BattleEvent.Kind.POINT, E, -3.0)
	taken.point = 0
	taken.was = P
	var lost: BattleEvent = BattleEvent.make(0, BattleEvent.Kind.POINT, VictoryScore.NO_SIDE, -3.0)
	lost.point = 0
	lost.was = P
	var got: Array[String] = [
		BattleText.event_text(taken, names), BattleText.event_text(lost, names),
		BattleText.event_text(BattleEvent.make(0, BattleEvent.Kind.TRUCK_LOST, E, 2.0), none),
		BattleText.event_text(BattleEvent.make(0, BattleEvent.Kind.HOLD_STARTED, E), none),
		BattleText.event_text(BattleEvent.make(0, BattleEvent.Kind.HOLD_BROKEN, P), none),
		ResultText.reason(Simulation.End.HQ_DESTROYED, P),
	]
	SideNames.watching = false
	check_eq(got, ["紅軍奪下北村", "藍軍失去北村", "紅軍補給車被擊毀", "紅軍據點過線，開始倒數",
		"藍軍據點跌回線下，倒數回退", "紅軍總部被摧毀"] as Array[String], "no 我方 or 敵方")
	check_eq(SideNames.of(P), "我方", "back to the player's words")


func test_result_lists_the_groups_of_both_sides_while_watching() -> void:
	var sim: Simulation = Simulation.new(map_from_rows(Battles.ROWS), 4)
	for side: int in 2:
		AiPlayer.setup(sim, side, 5 + side)
		for g: int in BattleSetup.START_GROUPS:
			sim.armies[side].assign(sim.spawn(UnitType.infantry(), side, Vector2i(2 + g, 2 + side)), g, 0)
	var n: int = BattleSetup.START_GROUPS
	check_eq(ResultSummary.from_sim(sim, Simulation.End.TIME, P).group_rows.size(), n, "a player sees his own")
	SideNames.watching = true
	var both: ResultSummary = ResultSummary.from_sim(sim, Simulation.End.TIME, P)
	SideNames.watching = false
	check_eq(both.group_rows.size(), 2 * n, "a viewer sees both")
	check_eq([both.group_sides[0], both.group_sides[n]], [P, E], "blue first, then red")


# --- The screens --------------------------------------------------------------

const PREFS: String = "user://test_watch_prefs.cfg"


func test_the_start_screen_offers_playing_watching_and_leaving() -> void:
	var menu: StartMenu = StartMenu.new()
	menu._ready()
	var got: Array[String] = []
	menu.play_requested.connect(func() -> void: got.append("play"))
	menu.watch_requested.connect(func() -> void: got.append("watch"))
	menu.quit_requested.connect(func() -> void: got.append("quit"))
	for b: Node in menu.find_children("*", "Button", true, false):
		(b as Button).pressed.emit()
	check_eq(got, ["play", "watch", "quit"] as Array[String], "top to bottom")
	menu.free()


func test_a_plan_is_kept_for_next_time() -> void:
	var p: WatchPlan = WatchPlan.new()
	p.difficulty = [AiPlayer.Difficulty.EASY, AiPlayer.Difficulty.HARD]
	p.lineup = [41, 7]
	p.goals = VictoryScore.of([VictoryScore.Goal.FRONT, VictoryScore.Goal.MORALE])
	p.save(PREFS)
	var back: WatchPlan = WatchPlan.load_saved(PREFS)
	DirAccess.remove_absolute(PREFS)
	check_eq(back.difficulty, p.difficulty, "difficulties")
	check_eq(back.lineup, p.lineup, "line-ups")
	check_eq(back.goals, p.goals, "ways to win")
	check_eq(WatchPlan.load_saved(PREFS).difficulty, [AiPlayer.Difficulty.NORMAL, AiPlayer.Difficulty.NORMAL] as Array[int], "both normal the first time")


func _setup_screen() -> WatchSetup:
	var s: WatchSetup = WatchSetup.new()
	s._ready()
	var map: GameMap = map_from_rows(Battles.ROWS)
	map.config.weight_cap = 40
	map.config.deck_size = 8
	s.setup(WatchPlan.new(), MapCatalog.list(), "res://maps/gaotai", map, StylePack.nato())
	return s


func test_the_setup_screen_sets_each_side_on_its_own() -> void:
	var s: WatchSetup = _setup_screen()
	s.set_difficulty(E, AiPlayer.Difficulty.HARD)
	check_eq(s.plan.difficulty, [AiPlayer.Difficulty.NORMAL, AiPlayer.Difficulty.HARD] as Array[int], "only red")
	var blue: PackedStringArray = s.general_names(P)
	var red: PackedStringArray = s.general_names(E)
	s.reroll(P)
	check(s.general_names(P) != blue, "other generals for blue")
	check_eq(s.general_names(E), red, "red keeps his")
	check_eq(blue.size(), GeneralRules.GENERALS, "all listed")
	s._goals.boxes[VictoryScore.Goal.HQ].button_pressed = false
	var sim: Simulation = Simulation.new(s._map, 9)
	s.plan.start(sim)
	check_eq(sim.battle.score.goals, VictoryScore.of([VictoryScore.Goal.FRONT]), "the ticked ways to win go to the match")
	s.free()


func test_the_match_gets_the_generals_the_screen_showed() -> void:
	var s: WatchSetup = _setup_screen()
	var sim: Simulation = Simulation.new(s._map, 9)
	var ais: Array[AiPlayer] = s.plan.start(sim)
	check_eq([ais[0].side, ais[1].side], [P, E], "an AI for each side")
	for side: int in 2:
		var names: PackedStringArray = PackedStringArray()
		for g: General in sim.armies[side].generals:
			names.append(g.display_name)
		check_eq(names, s.general_names(side), "side %d" % side)
	s.free()


func test_status_counts_what_can_still_fight() -> void:
	var sim: Simulation = Orders.make_sim(true)
	var sq: Squad = sim.spawn_squad(UnitType.infantry(), E, Vector2i(50, 25))
	var n: int = sq.soldiers.size()
	sim.spawn_section(UnitType.of(&"tank"), P, Vector2i(8, 25))[0].dead = true
	var red: Dictionary = SideStatus.numbers(sim, E)
	check_eq([red["士兵"], red["車輛"]], [n, 0], "red's squad")
	var blue: Dictionary = SideStatus.numbers(sim, P)
	check_eq([blue["士兵"], blue["車輛"]], [0, 3], "a platoon of four; the wreck does not count")
	check_eq([red["擊毀"], blue["擊毀"]], [1, 0], "the wreck is a kill for red")
	sim.dispose()


func test_fights_are_listed_biggest_first() -> void:
	var at: Array[Vector2] = [Vector2(100, 10), Vector2(10, 10), Vector2(12, 10), Vector2(14, 10)]
	check_eq(WatchHud.clusters(at), [Vector2(12, 10), Vector2(100, 10)] as Array[Vector2], "three together, then one")
	check_eq(WatchHud.clusters([] as Array[Vector2]), [] as Array[Vector2], "no fight")


func test_bar_shows_only_the_picked_view_and_speed() -> void:
	var sim: Simulation = Orders.make_sim(true)
	var bar: WatchHud = WatchHud.new()
	bar.setup(sim, ["普通", "困難"] as Array[String], [0.5, 1.0, 2.0, 3.0] as Array[float])
	bar.show_view(Viewer.ALL)
	bar.show_view(E)
	bar.show_clock(false, 1)
	bar.show_clock(true, 3)
	check_eq(bar.shown(), ["3 紅軍", "暫停 P", "3.0×"] as Array[String], "lit buttons")
	bar.free()
	sim.dispose()
