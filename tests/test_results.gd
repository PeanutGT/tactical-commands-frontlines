extends TestCase
## The results screen: both sides' numbers over time, losses by unit type
## and by what, what is marked on the chart, each group's record (kills,
## losses, control time, supply cuts), why the match was won, and the world
## names from docs/world_story.md.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const SEC: int = Simulation.TICK_RATE
const Orders = preload("res://tests/test_group_orders.gd")
const Battles = preload("res://tests/test_battle.gd")


## Influence that says every cell is the player's.
class PlayerGround:
	extends InfluenceMap

	func update(_sources: Array[InfluenceSource]) -> void:
		pass

	func controller_at(_cell: Vector2i) -> int:
		return GameMap.Side.PLAYER


func _battle_sim() -> Simulation:
	var sim: Simulation = Simulation.new(map_from_rows(Battles.ROWS), 4)
	sim.battle.deploy_ticks = 10 * SEC
	return sim


func _ev(tick: int, kind: BattleEvent.Kind, side: int, delta: float) -> BattleEvent:
	return BattleEvent.make(tick, kind, side, delta)


# --- Timeline -------------------------------------------------------------

func test_timeline_samples_both_sides_every_few_seconds() -> void:
	var sim: Simulation = _battle_sim()
	sim.poi_owner[0] = P
	Orders.run(sim, 10.0 + BattleRules.TIMELINE_SEC * 3)
	var t: BattleTimeline = sim.battle.timeline
	check(t.size() >= 5, "from the start, deployment included: %d" % t.size())
	check_eq(t.ticks[1] - t.ticks[0], BattleRules.TIMELINE_SEC * SEC, "evenly spaced")
	for m: int in BattleTimeline.Metric.size():
		for side: int in 2:
			check_eq(t.series(m as BattleTimeline.Metric, side).size(), t.size(), "metric %d side %d" % [m, side])
	check_eq(t.series(BattleTimeline.Metric.SHARE, P)[-1], 50.0, "one of two points")


func test_army_value_follows_the_men_left() -> void:
	var sim: Simulation = Orders.make_sim(true)
	check_eq(Battle.army_value(sim, P), 0.0, "nobody yet")
	var sq: Squad = sim.spawn_squad(UnitType.infantry(), P, Vector2i(20, 20))
	var cost: float = float(Card.cost(sq.type.id))
	check(absf(Battle.army_value(sim, P) - cost) < 0.01, "a whole squad is worth its card: %f" % Battle.army_value(sim, P))
	sim.soldier_world.kill(sq.soldiers[0])
	check(absf(Battle.army_value(sim, P) - cost * (sq.soldiers.size() - 1) / sq.soldiers.size()) < 0.01, "one man less")
	sim.dispose()


func test_timeline_closes_with_the_match() -> void:
	var sim: Simulation = _battle_sim()
	Orders.run(sim, 13.0)
	sim.hq[E].hp = 0.0
	Orders.run(sim, 0.1)
	check(sim.winner == P, "the enemy HQ fell")
	var t: BattleTimeline = sim.battle.timeline
	check_eq(t.ticks[t.size() - 1], sim.tick, "a last sample at the tick the match ended")


func test_the_whole_match_keeps_its_events() -> void:
	var b: Battle = Battle.new(map_from_rows(Battles.ROWS))
	for i: int in BattleRules.EVENTS_KEPT + 10:
		b._add(_ev(i, BattleEvent.Kind.TRUCK_LOST, P, -1.0))
	check_eq(b.events.size(), BattleRules.EVENTS_KEPT, "the panel still shows the newest few")
	check_eq(b.timeline.events.size(), BattleRules.EVENTS_KEPT + 10, "the results screen gets all of them")


# --- Objects count as losses --------------------------------------------

func test_a_destroyed_object_counts_its_card_value() -> void:
	var sim: Simulation = Orders.make_sim(true)
	sim.battle.deploy_ticks = 2 * SEC
	Orders.run(sim, 3.0)
	var o: SimUnit = ObjectWorks.place(sim, P, &"obj_mg", Vector2i(10, 10))
	ObjectWorks.finish(sim, o)
	o.hp = 0.0
	Orders.run(sim, 0.1)
	check_eq(sim.battle.lost_value(sim, P), float(FieldObject.cost(&"obj_mg")), "a built object is worth its cost")
	var seen: bool = false
	for e: BattleEvent in sim.battle.timeline.events:
		seen = seen or (e.kind == BattleEvent.Kind.OBJECT_LOST and e.side == P)
	check(seen, "an event says the object was lost")


func test_a_destroyed_blueprint_counts_half() -> void:
	var sim: Simulation = Orders.make_sim(true)
	sim.battle.deploy_ticks = 2 * SEC
	Orders.run(sim, 3.0)
	var o: SimUnit = ObjectWorks.place(sim, P, &"obj_mg", Vector2i(10, 10))
	o.hp = 0.0
	Orders.run(sim, 0.1)
	check_eq(sim.battle.lost_value(sim, P), FieldObject.cost(&"obj_mg") * BattleRules.BLUEPRINT_VALUE_SHARE, "half for a blueprint")


# --- Group records ----------------------------------------------------------

func test_a_kill_and_a_loss_go_to_the_groups() -> void:
	var sim: Simulation = Orders.make_sim(true)
	var shooter: SimUnit = Orders.grouped(sim, [UnitType.infantry()], 1)[0]
	var victim: SimUnit = Orders.grouped(sim, [UnitType.infantry()], 3, Vector2i(20, 10))[0]
	var foe: SimUnit = sim.spawn(UnitType.infantry(), E, Vector2i(60, 40))
	foe.hp = 0.0
	foe.attacker_id = shooter.id
	victim.hp = 0.0
	# Deaths are cleared in the same tick they happen, before groups refresh.
	sim._remove_gone()
	var r: Array[GroupRecord] = sim.armies[P].records
	check_eq(r[1].kills, 1, "the shooter's group gets the kill")
	check_eq(r[3].losses, 1, "the victim's group the loss")
	check_eq(r[0].kills + r[0].losses + r[2].kills + r[4].losses, 0, "nobody else")


## Squads and platoons are one unit each, as in 出場單位.
func test_a_squad_shot_down_counts_once_for_both_sides() -> void:
	var sim: Simulation = Orders.make_sim(true)
	var mine: Array[CombatVehicle] = sim.spawn_section(UnitType.of(&"tank"), P, Vector2i(20, 20))
	for v: CombatVehicle in mine:
		sim.armies[P].group_of[v.id] = 1
		sim.armies[P].joined_tick[v.id] = 0
	sim.setup_army(E, Orders.LINEUP)
	var foe: Squad = sim.spawn_squad(UnitType.infantry(), E, Vector2i(26, 20))
	sim.armies[E].group_of[foe.id] = 2
	sim.armies[E].joined_tick[foe.id] = 0
	for i: int in 180 * SEC:
		sim.step()
		if not foe.is_alive():
			break
	check(not foe.is_alive(), "the squad is down")
	Orders.run(sim, 2.0)
	check_eq([sim.stats[P].kills, sim.stats[E].lost], [1, 1], "one unit for each side's tally")
	check_eq([sim.stats[E].kills, sim.stats[P].lost], [0, 0], "nothing the other way")
	check_eq(sim.armies[P].records[1].kills, 1, "the general whose tanks did it")
	check_eq(sim.stats[P].by_type[&"tank"].kills, 1, "the tanks' line in the loss table")
	check_eq(sim.stats[E].by_type[&"infantry"].lost_to, {&"tank": 1} as Dictionary[StringName, int], "and what the squad fell to")
	check_eq(sim.armies[E].records[2].losses, 1, "the general who lost it")
	sim.dispose()


func test_a_platoon_is_lost_with_its_last_vehicle() -> void:
	var sim: Simulation = Orders.make_sim(true)
	var cars: Array[CombatVehicle] = sim.spawn_section(UnitType.of(&"tank"), P, Vector2i(20, 20))
	for v: CombatVehicle in cars:
		sim.armies[P].group_of[v.id] = 3
		sim.armies[P].joined_tick[v.id] = 0
	for i: int in cars.size():
		check_eq(sim.stats[P].lost, 0, "%d wrecks are not a platoon" % i)
		sim.soldier_world.damage_vehicle(cars[i], 1.0e6)
		# In the same tick, before groups refresh.
		sim._record_world_kills()
	check_eq([sim.stats[P].lost, sim.stats[E].kills], [1, 1], "the last one")
	check_eq(sim.armies[P].records[3].losses, 1, "its general")
	sim.dispose()


func test_a_platoon_whose_rest_went_home_is_not_lost() -> void:
	var sim: Simulation = Orders.make_sim(true)
	var cars: Array[CombatVehicle] = sim.spawn_section(UnitType.of(&"tank"), P, Vector2i(20, 20))
	sim.soldier_world.damage_vehicle(cars[0], 1.0e6)
	sim.step()
	for i: int in range(1, cars.size()):
		sim.soldier_world.remove_vehicle(cars[i])
	Orders.run(sim, 1.0)
	check_eq(sim.stats[P].lost, 0, "the rest got away")
	sim.dispose()


func test_control_time_counts_squads() -> void:
	var sim: Simulation = Orders.make_sim(true)
	sim.influence = PlayerGround.new(sim.map.width, sim.map.height, sim.map.config.meters_per_cell)
	sim.battle.deploy_ticks = 5 * SEC
	var sq: Squad = sim.spawn_squad(UnitType.infantry(), P, Vector2i(20, 20))
	sim.armies[P].group_of[sq.id] = 0
	sim.armies[P].joined_tick[sq.id] = 0
	Orders.run(sim, 15.0)
	var sec: int = sim.armies[P].records[0].control_sec
	check(sec >= 9 and sec <= 11, "about 10 s after deployment: %d" % sec)
	sim.dispose()


func test_supply_cut_reports_are_counted_per_group() -> void:
	var sim: Simulation = Orders.make_sim(true)
	Orders.grouped(sim, [UnitType.infantry()], 2, Vector2i(60, 5))
	Orders.run(sim, 1.5)
	check_eq(sim.armies[P].records[2].supply_cuts, 1, "one cut so far")


func test_control_time_counts_seconds_on_own_ground_after_deployment() -> void:
	var sim: Simulation = Orders.make_sim(true)
	sim.influence = PlayerGround.new(sim.map.width, sim.map.height, sim.map.config.meters_per_cell)
	sim.battle.deploy_ticks = 5 * SEC
	Orders.grouped(sim, [UnitType.infantry()], 0)
	Orders.run(sim, 15.0)
	var r: Array[GroupRecord] = sim.armies[P].records
	check(r[0].control_sec >= 9 and r[0].control_sec <= 11, "about 10 s after deployment: %d" % r[0].control_sec)
	check_eq(r[1].control_sec, 0, "an empty group holds nothing")


# --- Why it ended -----------------------------------------------------------

func test_reasons_are_one_short_line() -> void:
	check_eq(ResultText.reason(Simulation.End.POINTS, E), "敵方守住據點 5 分鐘", "on points")
	check_eq(ResultText.reason(Simulation.End.MORALE, E), "我方士氣歸零", "the loser's morale")
	check_eq(ResultText.reason(Simulation.End.HQ_DESTROYED, P), "敵方總部被摧毀", "HQ")
	check_eq(ResultText.reason(Simulation.End.TIME, P), "時間到，我方領先", "time")


# --- Loss table and marks -----------------------------------------------------

func _stats() -> Array[MatchStats]:
	var own: MatchStats = MatchStats.new()
	var enemy: MatchStats = MatchStats.new()
	own.note_deployed(&"tank", 3)
	own.note_deployed(&"infantry", 5)
	enemy.note_deployed(&"infantry", 4)
	for killer: StringName in [&"infantry", &"infantry", MatchStats.OTHER] as Array[StringName]:
		own.note_lost(&"infantry", killer)
		enemy.note_kill(killer)
	return [own, enemy]


func test_loss_rows_line_up_both_sides() -> void:
	var rows: Array[ResultSummary.LossRow] = ResultSummary.loss_rows(_stats())
	check_eq(rows.map(func(r: ResultSummary.LossRow) -> StringName: return r.type_id), [&"infantry", &"tank", MatchStats.OTHER], "most deployed first, the rest last")
	check_eq([rows[0].deployed, rows[0].lost, rows[0].kills], [[5, 4], [3, 0], [0, 2]], "infantry")
	check_eq(rows[0].lost_to[P], [["步兵班", 2], ["支援火力等", 1]], "what destroyed them")
	check(LossTable.lost_to_text(rows[0], P).ends_with("步兵班 2　支援火力等 1"), "in words")
	check_eq(LossTable.lost_to_text(rows[0], E), "沒有損失", "none on the other side")


func test_kills_add_up_to_the_other_sides_losses() -> void:
	var kills: Array[int] = [0, 0]
	var lost: Array[int] = [0, 0]
	for r: ResultSummary.LossRow in ResultSummary.loss_rows(_stats()):
		for side: int in 2:
			kills[side] += r.kills[side]
			lost[side] += r.lost[side]
	check_eq(kills, [lost[1], lost[0]] as Array[int], "each loss is somebody's kill")


func test_a_row_opens_and_closes() -> void:
	var t: LossTable = LossTable.new()
	t.show_rows(ResultSummary.loss_rows(_stats()))
	var closed: float = t.custom_minimum_size.y
	t.open(0)
	check_eq(t.custom_minimum_size.y - closed, LossTable.MORE_H, "room for one more line")
	check_eq(t.row_at(LossTable.HEAD_H + LossTable.ROW_H + LossTable.MORE_H + 1.0), 1, "rows below move down")
	check_eq(t.row_at(LossTable.HEAD_H + LossTable.ROW_H + 1.0), -1, "the line itself is no row")
	t.free()


func test_the_heaviest_minute_is_marked_as_a_battle() -> void:
	var t: BattleTimeline = BattleTimeline.new()
	for i: int in 60:
		var own: float = 0.0 if i < 30 else 30.0
		var enemy: float = 0.0 if i < 30 else 10.0
		var all: Array[PackedFloat32Array] = []
		for m: int in BattleTimeline.Metric.size():
			all.append(PackedFloat32Array([own, enemy]))
		t.record(i * BattleRules.TIMELINE_SEC * SEC, all)
	t.add_event(_ev(100, BattleEvent.Kind.POINT, P, 5.0))
	t.add_event(_ev(200, BattleEvent.Kind.TRUCK_LOST, P, -5.0))
	t.add_event(_ev(300, BattleEvent.Kind.OBJECT_LOST, P, -2.0))
	var marks: Array[ResultSummary.Mark] = ResultSummary.marks_of(t, PackedStringArray())
	check_eq(marks.map(func(m: ResultSummary.Mark) -> Array: return [m.kind, m.side]),
		[[ResultSummary.MarkKind.POINT, P], [ResultSummary.MarkKind.OBJECT, E], [ResultSummary.MarkKind.BATTLE, E]], "one battle, for the side that lost less")
	check(marks[2].tick >= 120 * SEC and marks[2].tick <= 180 * SEC, "about when it was: %d" % marks[2].tick)


func test_totals_star_the_better_side() -> void:
	var sim: Simulation = _battle_sim()
	sim.stats[P].lost = 3
	sim.stats[E].lost = 5
	var by_name: Dictionary[String, int] = {}
	for t: ResultSummary.Total in ResultSummary.from_sim(sim, Simulation.End.TIME, P).totals:
		by_name[t.name] = t.better()
	check_eq(by_name["損失"], P, "fewer losses is better")
	check_eq(by_name["擊毀"], -1, "level: nobody")
	check(by_name.has("據點占比"), "the front's own number first")
	sim.battle.score.goals = VictoryScore.of([VictoryScore.Goal.MORALE, VictoryScore.Goal.HQ])
	check_eq(ResultSummary.from_sim(sim, Simulation.End.TIME, P).totals[0].name, "剩餘士氣", "morale in the other mode")


# --- World names ------------------------------------------------------------

func test_world_terms_pair_chinese_and_english() -> void:
	check_eq(WorldNames.term("瀾洲"), "瀾洲 The Riverlands", "from the naming table")
	check_eq(WorldNames.term("斷河之變"), "斷河之變 The Riverbreak", "events too")
	check_eq(WorldNames.term("沒有這個"), "沒有這個", "unknown names stay as they are")


func test_map_lines_tie_the_map_to_the_story() -> void:
	check(WorldNames.map_line("河谷").contains("大壩下游"), "河谷's line")
	check(WorldNames.map_line("河城（大）").contains("斷河之變"), "河城, any size")
	check(WorldNames.map_line("高台").contains("指揮院"), "高台's line")
	check(WorldNames.map_line("試驗場").begins_with("瀾洲 The Riverlands"), "an unknown map still sits in 瀾洲")


# --- The screen -------------------------------------------------------------

func test_results_screen_has_three_pages() -> void:
	var sim: Simulation = Orders.make_sim(true)
	sim.battle.deploy_ticks = 2 * SEC
	Orders.grouped(sim, [UnitType.infantry()], 0)
	Orders.grouped(sim, [UnitType.infantry()], 4, Vector2i(8, 30))
	Orders.run(sim, 20.0)
	var menu: MatchMenu = MatchMenu.new()
	menu._ready()
	menu.show_result("勝利", ResultSummary.from_sim(sim, Simulation.End.POINTS, P), UiTheme.FRIEND)
	check(menu.visible and menu.results.visible, "shown")
	check(menu.results.chart.summary.timeline.size() > 0, "the chart has the timeline")
	check_eq(menu.results.chart.metric, BattleTimeline.Metric.SHARE, "opens on what decided it")
	check_eq(menu.results.group_rows(), 2, "a row per group that was used")
	menu.results.show_page(ResultsView.Page.LOSSES)
	check(menu.results.tabs[ResultsView.Page.LOSSES].button_pressed, "the tab follows")
	menu.free()
