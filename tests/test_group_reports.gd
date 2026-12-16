extends TestCase
## 戰報 (docs/core_redesign.md section 6): a general reports contact, being
## pinned down and supply cut, once when it starts; the text stays vague.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const Orders = preload("res://tests/test_group_orders.gd")
## Next to the spawn zone, in supply.
const HOME: Vector2i = Vector2i(5, 25)


func _kinds(sim: Simulation) -> Array[int]:
	var out: Array[int] = []
	for r: GroupReport in sim.armies[P].reports:
		out.append(r.kind)
	return out


func _supplied_group(sim: Simulation) -> Array[SimUnit]:
	var types: Array[UnitType] = [UnitType.infantry(), UnitType.infantry()]
	return Orders.grouped(sim, types, 1, HOME)


func test_quiet_group_in_supply_reports_nothing() -> void:
	var sim: Simulation = Orders.make_sim(true)
	_supplied_group(sim)
	Orders.run(sim, 5.0)
	check_eq(_kinds(sim), [], "nothing to report")


func test_seeing_an_enemy_reports_contact_once() -> void:
	var sim: Simulation = Orders.make_sim(true)
	_supplied_group(sim)
	Orders.run(sim, 1.5)
	sim.spawn(UnitType.infantry(), E, HOME + Vector2i(8, 0))
	Orders.run(sim, 1.5)
	check_eq(_kinds(sim), [GroupReport.Kind.CONTACT], "contact reported")
	var r: GroupReport = sim.armies[P].reports[0]
	check_eq(r.group, 1, "by the group's general")
	check(r.at.distance_to(Vector2(HOME)) < 3.0, "where the group is")
	Orders.run(sim, 5.0)
	check_eq(_kinds(sim).count(GroupReport.Kind.CONTACT), 1, "not again while it lasts")
	check(sim.armies[E] == null, "the enemy has no generals here, so nobody reports for it")


func test_contact_again_only_after_the_cooldown() -> void:
	var sim: Simulation = Orders.make_sim(true)
	_supplied_group(sim)
	var e: SimUnit = sim.spawn(UnitType.infantry(), E, HOME + Vector2i(8, 0))
	Orders.run(sim, 1.5)
	check_eq(_kinds(sim).count(GroupReport.Kind.CONTACT), 1, "first contact")
	e.hp = 0.0
	Orders.run(sim, 2.0)
	sim.spawn(UnitType.infantry(), E, HOME + Vector2i(8, 0))
	Orders.run(sim, 2.0)
	check_eq(_kinds(sim).count(GroupReport.Kind.CONTACT), 1, "too soon: no second report")
	for u: SimUnit in sim.units:
		if u.side == E:
			u.hp = 0.0
	Orders.run(sim, 30.0)
	sim.spawn(UnitType.infantry(), E, HOME + Vector2i(8, 0))
	Orders.run(sim, 1.5)
	check_eq(_kinds(sim).count(GroupReport.Kind.CONTACT), 2, "after 30 s it reports again")


func test_half_the_group_shaken_reports_pinned() -> void:
	var sim: Simulation = Orders.make_sim(true)
	var units: Array[SimUnit] = _supplied_group(sim)
	Orders.run(sim, 1.5)
	units[0].routing = true
	Orders.run(sim, 1.5)
	check_eq(_kinds(sim), [GroupReport.Kind.PINNED], "pinned down")


func test_out_of_supply_reports_supply_cut() -> void:
	var sim: Simulation = Orders.make_sim(true)
	Orders.grouped(sim, [UnitType.infantry()], 2, Vector2i(30, 10))
	Orders.run(sim, 1.5)
	check_eq(_kinds(sim), [GroupReport.Kind.SUPPLY_CUT], "far from any point")
	check_eq(sim.armies[P].reports[0].group, 2, "by the group's general")


func test_only_the_newest_reports_are_kept() -> void:
	var a: Army = Orders.make_sim().armies[P]
	for i: int in GeneralRules.REPORTS_KEPT + 5:
		a.add_report(GroupReport.make(GroupReport.Kind.CONTACT, 0, i, Vector2.ZERO))
	check_eq(a.reports.size(), GeneralRules.REPORTS_KEPT, "capped")
	check_eq(a.reports[-1].tick, GeneralRules.REPORTS_KEPT + 4, "newest last")
	check_eq(a.reports[0].tick, 5, "oldest dropped")


func test_report_text_names_the_general_and_a_rough_place_only() -> void:
	var sim: Simulation = Orders.make_sim()
	var a: Army = sim.armies[P]
	var name: String = a.generals[0].display_name
	var nw: String = GroupText.report_text(GroupReport.make(GroupReport.Kind.CONTACT, 0, 0, Vector2(3, 3)), a, sim.map)
	check_eq(nw, name + "部在西北遭遇敵軍", "contact")
	var mid: String = GroupText.report_text(GroupReport.make(GroupReport.Kind.PINNED, 0, 0, Vector2(35, 25)), a, sim.map)
	check_eq(mid, name + "部在中央受困", "pinned")
	var se: String = GroupText.report_text(GroupReport.make(GroupReport.Kind.SUPPLY_CUT, 0, 0, Vector2(65, 45)), a, sim.map)
	check_eq(se, name + "部在東南補給中斷", "supply cut")
	var digits: RegEx = RegEx.create_from_string("[0-9]")
	for s: String in [nw, mid, se]:
		check(digits.search(s) == null, "no numbers in: " + s)


func test_plan_text_shows_the_switch() -> void:
	var sim: Simulation = Orders.make_sim()
	var a: Army = sim.armies[P]
	check_eq(GroupText.plan_text(a, 0, sim.tick), "計畫：無", "no plan at the start")
	sim.issue(SimCommand.set_plan(P, 0, BattlePlan.Plan.HOLD))
	Orders.run(sim, 3.5)
	check_eq(GroupText.plan_text(a, 0, sim.tick), "→堅守 7秒", "switching")
	Orders.run(sim, 8.0)
	check_eq(GroupText.plan_text(a, 0, sim.tick), "計畫：堅守", "in effect")
