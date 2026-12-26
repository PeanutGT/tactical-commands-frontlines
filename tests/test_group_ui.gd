extends TestCase
## The player's default generals and the group bar / report feed
## (docs/core_redesign.md section 6).

const P: int = GameMap.Side.PLAYER
const Orders = preload("res://tests/test_group_orders.gd")
const MAPS: Array[String] = ["res://maps/gaotai", "res://maps/hecheng", "res://maps/hecheng192", "res://maps/hegu"]


func test_default_generals_fit_every_map() -> void:
	var catalog: GeneralCatalog = GeneralCatalog.shared()
	var lineup: Array[StringName] = Army.default_lineup(catalog)
	check_eq(lineup.size(), GeneralRules.GENERALS, "four generals")
	var specs: Dictionary = {}
	for id: StringName in lineup:
		specs[catalog.find(id).specialty] = true
	check_eq(specs.size(), lineup.size(), "each of another specialty")
	for dir: String in MAPS:
		var sim: Simulation = Simulation.new(MapLoader.load_map(dir), 1)
		check_eq(sim.setup_army(P, lineup), Army.Setup.OK, dir)


func test_group_row_shows_size_order_plan_and_takeover() -> void:
	var sim: Simulation = Orders.make_sim()
	var units: Array[SimUnit] = Orders.grouped(sim, [UnitType.infantry(), UnitType.infantry()], 0)
	var a: Army = sim.armies[P]
	check_eq(GroupBar.row_text(sim, a, 0), "第 1 組　2 支\n待命　計畫：無", "fresh group")
	sim.issue(SimCommand.group_order(P, 0, GroupOrder.Kind.DEFEND, Vector2i(20, 25)))
	sim.issue(SimCommand.set_plan(P, 0, BattlePlan.Plan.HOLD))
	sim.step()
	sim.issue(SimCommand.stop(P, PackedInt32Array([units[0].id])))
	sim.step()
	check_eq(GroupBar.row_text(sim, a, 0).get_slice("\n", 1), "防守　→堅守 10秒　手動 1", "order, switching plan, one taken over")


func test_report_feed_lists_newest_first() -> void:
	var a: Army = Orders.make_sim().armies[P]
	for i: int in 7:
		a.add_report(GroupReport.make(GroupReport.Kind.CONTACT, 0, i, Vector2.ZERO))
	var shown: Array[GroupReport] = ReportFeed.newest(a)
	check_eq(shown.size(), ReportFeed.SHOWN, "five shown")
	check_eq(shown[0].tick, 6, "newest on top")
	check_eq(shown[-1].tick, 2, "then older")


func test_bar_and_feed_build_in_a_scene() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var sim: Simulation = Orders.make_sim()
	for g: int in [0, 2, 3]:
		Orders.grouped(sim, [UnitType.infantry()], g, Vector2i(10, 10 + g * 3))
	var bar: GroupBar = (load("res://scenes/ui/group_bar.tscn") as PackedScene).instantiate() as GroupBar
	var feed: ReportFeed = (load("res://scenes/ui/report_feed.tscn") as PackedScene).instantiate() as ReportFeed
	root.add_child(bar)
	root.add_child(feed)
	bar.setup(sim)
	feed.setup(sim)
	bar._process(0.0)
	check(bar.visible and feed.visible, "shown with generals")
	check_eq(_cards(bar), [0, 2, 3] as Array[int], "a card per group in use")
	check_eq(bar.get_node("%Skills").get_child_count(), 4, "a skill button per general")
	check_eq(bar.get_node("%Orders").get_child_count(), 5, "five orders")
	check_eq(bar.get_node("%Plans").get_child_count(), 4, "four plans")
	var got: Array = []
	bar.order_pressed.connect(func(g: int, k: GroupOrder.Kind) -> void: got.append([g, k]))
	(bar.get_node("%Rows").get_child(2) as Button).pressed.emit()
	(bar.get_node("%Orders").get_child(0) as Button).pressed.emit()
	check_eq(got, [[2, GroupOrder.Kind.ATTACK]], "orders go to the picked group")
	var assigned: Array[int] = []
	bar.assign_pressed.connect(func(g: int) -> void: assigned.append(g))
	var right: InputEventMouseButton = InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	(bar.get_node("%Rows").get_child(3) as GroupCard)._gui_input(right)
	check_eq(assigned, [3] as Array[int], "right-click a card: put the selection in it")
	var card: String = (bar.get_node("%Rows").get_child(0) as GroupCard).text
	check_eq(card.get_slice("\n", 0), "第 1 組　1 支", "card: number and size first")
	var used: Array[int] = []
	bar.skill_pressed.connect(func(i: int) -> void: used.append(i))
	(bar.get_node("%Skills").get_child(1) as Button).pressed.emit()
	check_eq(used, [1] as Array[int], "a skill is asked for by its general")
	sim.armies[P].add_report(GroupReport.make(GroupReport.Kind.PINNED, 2, 0, Vector2(5, 5)))
	feed._process(0.0)
	var list: Node = feed.get_node("%List")
	check_eq(list.get_child_count(), 1, "one report")
	check((list.get_child(0) as Button).text.ends_with("受困"), "its line")
	var none: Simulation = Simulation.new(map_from_rows(Orders.rows(false)), 1)
	var bar2: GroupBar = (load("res://scenes/ui/group_bar.tscn") as PackedScene).instantiate() as GroupBar
	root.add_child(bar2)
	bar2.setup(none)
	check(not bar2.visible, "hidden without generals")
	for n: Node in [bar, feed, bar2]:
		n.free()


func test_bar_and_feed_also_read_the_soldier_world() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var rows: Array[String] = []
	for y: int in 20:
		rows.append(".".repeat(40))
	var map: GameMap = map_from_rows(rows, [], 20.0)
	map.config.weight_cap = 40
	var world: SoldierWorld = SoldierWorld.new(map, 3)
	world.setup_army(P, Army.default_lineup(GeneralCatalog.shared()))
	var sq: Squad = world.add_squad(P, Vector2(100, 200))
	world.assign(P, sq.id, 1)
	world.command_move(P, sq.id, Vector2(150, 200))
	var a: Army = world.armies[P]
	check_eq(GroupBar.card_text_for(a, world.group_units(), world.tick, 1).get_slice("\n", 1), "待命　計畫：無　手動 1", "a squad taken over")
	var bar: GroupBar = (load("res://scenes/ui/group_bar.tscn") as PackedScene).instantiate() as GroupBar
	var feed: ReportFeed = (load("res://scenes/ui/report_feed.tscn") as PackedScene).instantiate() as ReportFeed
	root.add_child(bar)
	root.add_child(feed)
	bar.setup_world(world)
	feed.setup_world(world)
	bar._process(0.0)
	check(bar.visible and feed.visible, "shown with generals")
	check_eq((bar.get_node("%Rows").get_child(1) as Button).text, GroupBar.card_text_for(a, world.group_units(), world.tick, 1), "card from the soldier world")
	a.add_report(GroupReport.make(GroupReport.Kind.CONTACT, 1, 0, Vector2(5, 5)))
	feed._process(0.0)
	check_eq(feed.get_node("%List").get_child_count(), 1, "one report")
	for n: Node in [bar, feed]:
		n.free()
	world.dispose()


func test_the_plus_card_makes_groups_until_all_are_used() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var sim: Simulation = Orders.make_sim()
	var bar: GroupBar = (load("res://scenes/ui/group_bar.tscn") as PackedScene).instantiate() as GroupBar
	root.add_child(bar)
	bar.setup(sim)
	bar._process(0.0)
	check_eq(_cards(bar), [] as Array[int], "no groups, no cards")
	check(not (bar.get_node("%Orders") as Control).visible, "nor orders")
	check((bar.get_node("%SkillLine") as Control).visible, "but the generals' skills")
	var asked: Array[bool] = []
	bar.new_group_pressed.connect(func() -> void: asked.append(true))
	bar._plus.pressed.emit()
	check_eq(asked.size(), 1, "asks for a group")
	check(not bar.get_node("%Rows").is_ancestor_of(bar._plus), "＋ does not scroll away")
	for g: int in GeneralRules.MAX_GROUPS:
		check(not bar._plus.disabled, "room for group %d" % g)
		Orders.grouped(sim, [UnitType.infantry()], g, Vector2i(5 + g * 2, 10))
		bar._process(0.0)
	check_eq(_cards(bar).size(), GeneralRules.MAX_GROUPS, "nine cards")
	check(bar._plus.disabled, "and no more")
	bar.free()


## Numbers of the cards on show.
func _cards(bar: GroupBar) -> Array[int]:
	var out: Array[int] = []
	for i: int in bar.get_node("%Rows").get_child_count():
		if (bar.get_node("%Rows").get_child(i) as Control).visible:
			out.append(i)
	return out


func test_cards_narrow_before_the_row_scrolls() -> void:
	check_eq(GroupBar.card_width(3, 1000.0), GroupBar.CARD_SIZE.x, "full width while there is room")
	check(GroupBar.card_width(6, 1000.0) < GroupBar.CARD_SIZE.x, "narrower")
	check_eq(GroupBar.card_width(20, 1000.0), GroupBar.MIN_CARD_W, "but still readable")
