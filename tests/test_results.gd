extends TestCase
## The results screen (docs/core_redesign.md section 9): the battle index
## over time with its key events, each group's record (kills, losses,
## control time, supply cuts), why the match was won, and the world names
## from docs/world_story.md.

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

func test_timeline_is_empty_while_deploying() -> void:
	var sim: Simulation = _battle_sim()
	Orders.run(sim, 9.0)
	check_eq(sim.battle.timeline.size(), 0, "nothing sampled before the index counts")


func test_timeline_samples_the_index_every_few_seconds() -> void:
	var sim: Simulation = _battle_sim()
	sim.poi_owner[0] = P
	Orders.run(sim, 10.0 + BattleRules.TIMELINE_SEC * 3)
	var t: BattleTimeline = sim.battle.timeline
	check_eq(t.size(), 4, "one at the end of deployment, then every %d s" % BattleRules.TIMELINE_SEC)
	check_eq(t.ticks[1] - t.ticks[0], BattleRules.TIMELINE_SEC * SEC, "evenly spaced")
	check_eq(t.totals[t.size() - 1], sim.battle.index.total, "the newest sample is the index now")
	for i: int in 4:
		check_eq(t.parts[i][t.size() - 1], sim.battle.index.parts[i], "part %d too" % i)


func test_timeline_closes_with_the_final_index() -> void:
	var sim: Simulation = _battle_sim()
	sim.battle.decisive_ticks = 12 * SEC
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


# --- Objects count toward 戰果 --------------------------------------------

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

func test_index_win_names_the_hold_and_the_biggest_part() -> void:
	var b: Battle = Battle.new(map_from_rows(Battles.ROWS))
	b.index.evaluate(PackedFloat32Array([1.0, 0.8, 0.5, 0.5]))
	b._add(_ev(600 * SEC, BattleEvent.Kind.HOLD_STARTED, P, 0.0))
	var text: String = ResultText.reason(Simulation.End.INDEX, P, b)
	check(text.contains("+80") and text.contains("60秒"), "says how it was won: " + text)
	check(text.contains("10:00"), "when the hold started: " + text)
	check(text.contains("控制區域"), "the part that gave most: " + text)


func test_index_loss_reads_from_the_players_side() -> void:
	var b: Battle = Battle.new(map_from_rows(Battles.ROWS))
	b.index.evaluate(PackedFloat32Array([-1.0, -1.0, -0.5, -0.5]))
	var text: String = ResultText.reason(Simulation.End.INDEX, E, b)
	check(text.begins_with("敵方"), "the enemy held it: " + text)
	check(text.contains("戰果"), "names the enemy's biggest lead too: " + text)


func test_hq_and_time_reasons() -> void:
	var b: Battle = Battle.new(map_from_rows(Battles.ROWS))
	check(ResultText.reason(Simulation.End.HQ_DESTROYED, P, b).contains("敵方總部"), "enemy HQ destroyed")
	check(ResultText.reason(Simulation.End.HQ_DESTROYED, E, b).contains("我方總部"), "own HQ destroyed")
	b.index.evaluate(PackedFloat32Array([0.2, 0.0, 0.0, 0.0]))
	var t: String = ResultText.reason(Simulation.End.TIME, P, b)
	check(t.contains("時間到") and t.contains("+7"), "time, decided by the index: " + t)


func test_hold_broken_count_is_mentioned() -> void:
	var b: Battle = Battle.new(map_from_rows(Battles.ROWS))
	b.index.evaluate(PackedFloat32Array([1.0, 1.0, 1.0, 1.0]))
	b._add(_ev(100, BattleEvent.Kind.HOLD_STARTED, P, 0.0))
	b._add(_ev(200, BattleEvent.Kind.HOLD_BROKEN, P, 0.0))
	b._add(_ev(300, BattleEvent.Kind.HOLD_STARTED, P, 0.0))
	check(ResultText.reason(Simulation.End.INDEX, P, b).contains("被扳回1次"), "one hold broken")


func test_key_events_are_the_biggest_moves_in_time_order() -> void:
	var b: Battle = Battle.new(map_from_rows(Battles.ROWS))
	b._add(_ev(10, BattleEvent.Kind.DEPLOY_OVER, -1, 0.0))
	b._add(_ev(20, BattleEvent.Kind.TRUCK_LOST, P, -2.0))
	b._add(_ev(30, BattleEvent.Kind.CONTROL_LEVEL, P, 0.0))
	b._add(_ev(40, BattleEvent.Kind.SITE, P, 5.0))
	b._add(_ev(50, BattleEvent.Kind.TRUCK_LOST, E, 1.0))
	b._add(_ev(60, BattleEvent.Kind.DECISIVE, -1, 0.0))
	var picked: Array[BattleEvent] = ResultText.key_events(b.timeline, 3)
	var ticks: Array[int] = []
	for e: BattleEvent in picked:
		ticks.append(e.tick)
	check_eq(ticks, [20, 40, 60], "the shield drop always, then the two biggest swings, oldest first")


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

func test_results_screen_shows_the_chart_events_and_groups() -> void:
	var sim: Simulation = Orders.make_sim(true)
	sim.battle.deploy_ticks = 2 * SEC
	Orders.grouped(sim, [UnitType.infantry()], 0)
	Orders.grouped(sim, [UnitType.infantry()], 4, Vector2i(8, 30))
	Orders.run(sim, 20.0)
	var menu: MatchMenu = MatchMenu.new()
	menu._ready()
	menu.show_result("勝利", ResultSummary.from_sim(sim, Simulation.End.INDEX, P), UiTheme.FRIEND, sim.stats)
	check(menu.visible, "shown")
	check(menu.chart.timeline.size() > 0, "the chart has the timeline")
	check_eq(menu.group_rows(), 2, "a row per group that was used")
	menu.free()
