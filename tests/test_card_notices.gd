extends TestCase
## Notices of the enemy's cards, and the wait before every skill card works.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY


## The two sides' ground is far apart: neither sees the other's.
func _sim() -> Simulation:
	var rows: Array[String] = []
	for y: int in 8:
		rows.append("pppp" + ".".repeat(112) + "eeee")
	var map: GameMap = map_from_rows(rows)
	map.config.weight_cap = 60
	map.config.supply_cap = 30
	return Simulation.new(map, 3)


func _play(sim: Simulation, side: int, card: StringName, at: Vector2i) -> void:
	sim.sides[side].hand = [card] as Array[StringName]
	sim.sides[side].supply = 20.0
	sim.issue(SimCommand.deploy(side, 0, card, at))
	sim.step()
	check_eq(sim.last_deploy[side], Simulation.Deploy.OK, "%s played" % card)


func _notices(sim: Simulation) -> CardNotices:
	var n: CardNotices = CardNotices.new()
	n.setup(sim)
	return n


func _cards(n: CardNotices) -> Array:
	return n._notices.map(func(x: CardNotices.Notice) -> StringName: return x.play.card)


func test_every_skill_card_but_the_convoy_waits_and_says_so() -> void:
	for id: StringName in Card.pool():
		if id == &"supply_convoy":
			check_eq(Card.wait_sec(id), 0.0, "the truck drives instead")
			continue
		check(Card.wait_sec(id) >= 2.0, "%s waits" % id)
		check(Card.text(id).contains("%d 秒後" % roundi(Card.wait_sec(id))), "%s: the text gives the wait: %s" % [id, Card.text(id)])
	for id: StringName in Card.deploy_ids():
		check_eq(Card.wait_sec(id), 0.0, "deploy orders have their training time")


func test_only_the_enemys_cards_are_news() -> void:
	var sim: Simulation = _sim()
	var n: CardNotices = _notices(sim)
	_play(sim, P, &"smoke", Vector2i(10, 4))
	_play(sim, E, &"smoke", Vector2i(100, 4))
	n.refresh()
	check_eq(_cards(n), [&"smoke"], "one of the two")
	check_eq(n._notices[0].play.side, E, "the enemy's")
	check(not CardNotices.is_news(Viewer.ALL, E), "nobody's enemy when both sides are watched")
	n.free()


func test_a_refused_card_is_no_news() -> void:
	var sim: Simulation = _sim()
	sim.sides[E].hand = [&"smoke"] as Array[StringName]
	sim.sides[E].supply = 0.0
	sim.issue(SimCommand.deploy(E, 0, &"smoke", Vector2i(100, 4)))
	sim.step()
	check(sim.card_plays.is_empty(), "never played")


func test_notice_counts_down_to_the_effect_then_goes() -> void:
	var sim: Simulation = _sim()
	var n: CardNotices = _notices(sim)
	_play(sim, E, &"smoke", Vector2i(100, 4))
	var p: CardPlay = sim.card_plays[0]
	while sim.vision.smoke_zones.is_empty():
		sim.step()
	check_eq(sim.tick, p.start_tick, "the smoke is there when the count is over")
	for i: int in roundi(CardNotices.STAY_SEC * Simulation.TICK_RATE):
		sim.step()
	n.refresh()
	check_eq(n._notices.size(), 1, "still up")
	sim.step()
	n.refresh()
	check(n._notices.is_empty(), "gone")
	n.free()


func test_opened_notice_shows_the_effect_and_stays() -> void:
	var sim: Simulation = _sim()
	var n: CardNotices = _notices(sim)
	_play(sim, E, &"smoke", Vector2i(100, 4))
	n.refresh()
	n._notices[0].button_pressed = true
	n._on_pressed(n._notices[0])
	check(n._detail.visible and n._detail_text.text == Card.text(&"smoke"), "its effect")
	sim.tick += 10000
	n.refresh()
	check_eq(n._notices.size(), 1, "stays while it is read")
	check(n.close(), "closed")
	check(not n.close(), "only once")
	n.refresh()
	check(n._notices.is_empty(), "then it goes")
	n.free()


func test_deploy_orders_share_a_notice_that_tells_no_unit() -> void:
	var sim: Simulation = _sim()
	var n: CardNotices = _notices(sim)
	sim.sides[E].supply = 20.0
	for i: int in 2:
		sim.issue(SimCommand.deploy_order(E, -1, &"deploy_light", Vector2i(118, 4), &"infantry", Army.IDLE))
		sim.step()
	n.refresh()
	check_eq(n._notices.size(), 1, "one notice")
	check_eq(n._notices[0].count, 2, "for two orders")
	check(not CardNotices.effect_text(&"deploy_light").contains(UnitType.infantry().display_name), "no unit type")
	n.free()


func test_enemy_shells_are_marked_only_on_ground_in_sight() -> void:
	var sim: Simulation = _sim()
	sim.spawn(UnitType.infantry(), P, Vector2i(10, 4))
	sim.step()
	var m: MapMarkers = MapMarkers.new()
	m.sim = sim
	check(m.shows_wait(Support.play(sim, E, &"artillery", Vector2i(10, 4))), "on our men: marked")
	check(not m.shows_wait(Support.play(sim, E, &"artillery", Vector2i(110, 4))), "out of our sight: not")
	check(not m.shows_wait(Support.play(sim, E, &"smoke", Vector2i(10, 4))), "other enemy cards never")
	check(m.shows_wait(Support.play(sim, P, &"smoke", Vector2i(110, 4))), "our own always")
	m.free()


func test_missile_follows_its_target_and_loses_it_out_of_sight() -> void:
	for lost: bool in [false, true]:
		var sim: Simulation = _sim()
		sim.spawn(UnitType.infantry(), P, Vector2i(30, 4))
		var foe: SimUnit = sim.spawn(UnitType.tank(), E, Vector2i(36, 4))
		foe.stance = SimUnit.Stance.HOLD_FIRE
		sim.step()
		var e: SupportEffect = Support.play(sim, P, &"precision_missile", Vector2i(36, 4))
		check_eq(e.unit_id, foe.id, "locked on")
		foe.pos = Simulation.cell_center(Vector2i(39, 4))
		Support.update(sim, e)
		check_eq(e.cell, Vector2i(39, 4), "follows it")
		if lost:
			sim.vision.seen[P].clear()
			foe.pos = Simulation.cell_center(Vector2i(60, 4))
		while not Support.update(sim, e):
			pass
		check_eq(e.cell, Vector2i(39, 4), "comes down there")
		check_eq(foe.hp < foe.type.max_hp, not lost, "hits it only while it is seen")
