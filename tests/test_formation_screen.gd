extends TestCase
## The 編成 screen (FormationScreen) and starting a side from its Loadout
## (docs/core_redesign.md section 2).

const P: int = GameMap.Side.PLAYER
const SIZE: int = 8
const TOTAL: int = 40


func _screen(initial: Loadout) -> FormationScreen:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var s: FormationScreen = (load("res://scenes/ui/formation_screen.tscn") as PackedScene).instantiate() as FormationScreen
	root.add_child(s)
	s.setup(initial, SIZE, TOTAL)
	return s


func _press(b: Button) -> void:
	b.button_pressed = not b.button_pressed


func _general_button(s: FormationScreen, id: StringName) -> Button:
	return s._general_buttons[id]


func _engineer_ids(engineers: bool) -> Array[StringName]:
	var out: Array[StringName] = []
	for g: General in GeneralCatalog.shared().generals:
		if g.has_engineers() == engineers:
			out.append(g.id)
	return out


func test_roster_shows_every_general_with_specialty_and_traits() -> void:
	var s: FormationScreen = _screen(Loadout.new())
	var catalog: GeneralCatalog = GeneralCatalog.shared()
	check_eq(s._general_buttons.size(), catalog.generals.size(), "a button per general")
	check_eq(s.get_node("%Roster").get_child_count(), General.Specialty.size(), "a column per specialty")
	var helan: General = catalog.find(&"helan_ce")
	check_eq(FormationScreen.general_text(helan), "賀蘭策\n優點 冒進：速度 +15%\n取捨 冒進的代價：受傷 +10%", "name then both traits")
	var cen: General = catalog.find(&"cen_wujiu")
	check(FormationScreen.general_text(cen).get_slice("\n", 0).ends_with("［帶工兵］"), "engineer tag")
	check(FormationScreen.general_details(helan).begins_with("專長：裝甲\n被動："), "tooltip has specialty and passive")
	check(FormationScreen.general_details(helan).contains("指揮技：突破"), "and the command skill")
	for g: General in catalog.generals:
		for t: GeneralTrait in g.traits:
			check(not g.display_name.contains(t.display_name), "%s's name does not give away %s" % [g.display_name, t.display_name])
	s.free()


func test_pick_five_generals_and_engineer_check() -> void:
	var start: Loadout = Loadout.starter(SIZE, TOTAL, GeneralCatalog.shared())
	start.generals.clear()
	start.caps.clear()
	var s: FormationScreen = _screen(start)
	var start_button: Button = s.get_node("%Start")
	check(start_button.disabled, "no generals, no start")
	check_eq(s.problem_text(), "將領要 5 位，目前 0 位", "says why")
	var no_eng: Array[StringName] = _engineer_ids(false)
	for id: StringName in no_eng.slice(0, 5):
		_press(_general_button(s, id))
	check_eq(s.loadout.generals, no_eng.slice(0, 5), "picked in click order")
	check(_general_button(s, no_eng[5]).disabled, "others greyed out at five")
	check_eq(s.problem_text(), "至少要有一位將領帶工兵", "engineer check")
	check(start_button.disabled, "still no start")
	_press(_general_button(s, no_eng[4]))
	check(not _general_button(s, no_eng[5]).disabled, "room again")
	_press(_general_button(s, _engineer_ids(true)[0]))
	check_eq(s.problem_text(), "", "legal")
	check(not start_button.disabled, "start on")
	check_eq(s.get_node("%CapRows").get_child_count(), 5, "a cap row per general")
	s.free()


func test_caps_step_within_the_map_cap() -> void:
	var s: FormationScreen = _screen(Loadout.starter(SIZE, TOTAL, GeneralCatalog.shared()))
	var allocated: Label = s.get_node("%Allocated")
	check_eq(allocated.text, "已分配 40 / 40", "starter caps fill the map")
	s.step_cap(0, 5)
	check_eq(s.loadout.caps[0], 8, "full: the step does nothing")
	s.step_cap(1, -5)
	check_eq(allocated.text, "已分配 35 / 40（未分配 5）", "unassigned shown")
	s.step_cap(0, 20)
	check_eq(s.loadout.caps[0], 13, "only up to what is left")
	var row: Node = s.get_node("%CapRows").get_child(0)
	check_eq((row.get_node("Cap") as Label).text, "13", "row shows it")
	(row.get_node("Less") as Button).pressed.emit()
	check_eq(s.loadout.caps[0], 12, "− steps down")
	(s.get_node("%Spread") as Button).pressed.emit()
	check_eq(Array(s.loadout.caps), [8, 8, 8, 8, 8], "平均分配")
	s.free()


func test_deck_and_skill_pages() -> void:
	var start: Loadout = Loadout.starter(SIZE, TOTAL, GeneralCatalog.shared())
	var s: FormationScreen = _screen(start)
	var steps: HBoxContainer = s.get_node("%Steps")
	check_eq((steps.get_child(1) as Button).text, "2 牌組 8/8", "deck step count")
	check_eq((steps.get_child(2) as Button).text, "3 技能牌 3/3", "skill step count")
	(steps.get_child(2) as Button).pressed.emit()
	check(s.get_node("%SkillPage").visible and not s.get_node("%GeneralsPage").visible, "skill page shown alone")
	check_eq(s.get_node("%Skills").get_child_count(), SkillCard.ids().size(), "a button per skill card")
	var first: StringName = start.skills[0]
	_press(s._skill_buttons[first])
	check_eq(s.problem_text(), "技能牌要 3 張，目前 2 張", "one short")
	var other: StringName = SkillCard.ids()[5]
	_press(s._skill_buttons[other])
	check(s.loadout.skills.has(other) and not s.loadout.skills.has(first), "swapped")
	_press(s._card_buttons[start.deck[0]])
	check_eq(s.problem_text(), "牌組要 8 張，目前 7 張", "deck short")
	check(not s._card_buttons[start.deck[0]].button_pressed, "card shown out")
	s.free()


func test_start_hands_over_the_picks() -> void:
	var s: FormationScreen = _screen(Loadout.starter(SIZE, TOTAL, GeneralCatalog.shared()))
	s.step_cap(0, -3)
	var got: Array = []
	s.formation_confirmed.connect(func(l: Loadout, d: AiPlayer.Difficulty) -> void: got.append([l, d]))
	(s.get_node("%Start") as Button).pressed.emit()
	check_eq(got.size(), 1, "confirmed once")
	var l: Loadout = got[0][0]
	check_eq(l.caps[0], 5, "with the edited cap")
	check(not s.visible, "screen closes")
	s.free()


func test_start_side_uses_the_picks() -> void:
	var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/gaotai"), 1)
	var l: Loadout = Loadout.starter(sim.map.config.deck_size, sim.map.config.weight_cap, GeneralCatalog.shared())
	l.toggle_general(l.generals[0], sim.map.config.weight_cap)
	l.toggle_general(_engineer_ids(true)[2], sim.map.config.weight_cap)
	l.set_cap(0, 3, sim.map.config.weight_cap)
	l.skills = [&"blockade", &"surprise_attack", &"intel_decrypt"]
	check_eq(l.start_side(sim, P), [] as Array[String], "nothing refused")
	var a: Army = sim.armies[P]
	check_eq(a.generals.map(func(g: General) -> StringName: return g.id), Array(l.generals), "the picked generals, in order")
	check_eq(a.caps, l.caps, "the picked caps")
	check_eq(sim.sides[P].skills, l.skills, "skill cards kept on the side")
	var deck: Array[StringName] = sim.sides[P].deck + sim.sides[P].hand
	deck.sort()
	var want: Array[StringName] = l.deck.duplicate()
	want.sort()
	check_eq(deck, want, "the picked deck")


func test_start_side_falls_back_when_the_picks_do_not_fit() -> void:
	var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/gaotai"), 1)
	var l: Loadout = Loadout.new()
	l.generals = _engineer_ids(false).slice(0, 5)
	l.caps = Army.even_caps(sim.map.config.weight_cap, 5)
	var refused: Array[String] = l.start_side(sim, P)
	check_eq(refused, ["至少要有一位將領帶工兵"] as Array[String], "says what was refused")
	check(sim.armies[P] != null, "the side still gets generals")
	check_eq(Array(sim.armies[P].generals.map(func(g: General) -> StringName: return g.id)),
			Array(Army.default_lineup(GeneralCatalog.shared())), "the default line-up")
	check_eq(sim.sides[P].skills, Loadout.default_skills(), "default skill cards")


func test_specialty_column_lists_its_establishment() -> void:
	var s: FormationScreen = _screen(Loadout.new())
	var helan: General = GeneralCatalog.shared().find(&"helan_ce")
	var header: String = FormationScreen.specialty_header(helan)
	check(header.begins_with("被動：裝甲單位速度 +10%、對步兵傷害 +10%\n指揮技：突破（冷卻 90 秒）\n編制："), "passive, skill, then 編制: %s" % header)
	for id: StringName in helan.units:
		check(header.contains(UnitType.of(id).display_name), "編制 names %s" % id)
	var column: Node = s.get_node("%Roster").get_child(0)
	check_eq((column.get_child(1) as Label).text, header, "the armour column shows it")
	s.free()


func test_groups_move_up_to_change_their_number_key() -> void:
	var s: FormationScreen = _screen(Loadout.starter(SIZE, TOTAL, GeneralCatalog.shared()))
	s.step_cap(2, -3)
	var before: Array[StringName] = s.loadout.generals.duplicate()
	var rows: VBoxContainer = s.get_node("%CapRows")
	check(not (rows.get_child(0).get_node("Up") as Button).visible, "the first group cannot go up")
	(rows.get_child(2).get_node("Up") as Button).pressed.emit()
	check_eq(s.loadout.generals[1], before[2], "third general is now group 2")
	check_eq(s.loadout.generals[2], before[1], "and the second one group 3")
	check_eq(Array(s.loadout.caps), [8, 5, 8, 8, 8], "caps move with their general")
	var label: Label = s.get_node("%CapRows").get_child(1).get_child(0)
	check(label.text.begins_with("2 %s" % GeneralCatalog.shared().find(before[2]).display_name), "row 2 shows the moved general: %s" % label.text)
	s.free()


func test_deck_columns_keep_cards_without_a_known_faction() -> void:
	var ids: Array[StringName] = [&"a", &"b", &"c", &"d"]
	var factions: Dictionary = {&"a": &"alliance", &"b": &"", &"c": &"common", &"d": &"new_kind"}
	var cols: Array = FormationScreen.deck_columns(ids, func(id: StringName) -> StringName: return factions[id])
	check_eq(cols, [[&"common", [&"c"]], [&"alliance", [&"a"]], [&"other", [&"b", &"d"]]], "known factions in order, the rest under 其他, empty columns left out")
	var s: FormationScreen = _screen(Loadout.new())
	check_eq(s._card_buttons.size(), Card.pool().size(), "every card in the pool gets a button")
	s.free()


func test_deck_takes_a_second_and_third_copy_of_a_deploy_order() -> void:
	var start: Loadout = Loadout.starter(SIZE, TOTAL, GeneralCatalog.shared())
	start.deck = [&"deploy_light"] as Array[StringName]
	var s: FormationScreen = _screen(start)
	var plus: Button = s._plus_buttons[&"deploy_light"]
	var minus: Button = s._minus_buttons[&"deploy_light"]
	plus.pressed.emit()
	check_eq(s.loadout.deck.count(&"deploy_light"), 2, "+ adds a second copy")
	plus.pressed.emit()
	check_eq(s.loadout.deck.count(&"deploy_light"), 3, "+ adds a third copy")
	check(plus.disabled, "no fourth copy")
	plus.pressed.emit()
	check_eq(s.loadout.deck.count(&"deploy_light"), 3, "still three")
	check(s._card_buttons[&"deploy_light"].text.contains("×3"), "the button shows the count")
	minus.pressed.emit()
	check_eq(s.loadout.deck.count(&"deploy_light"), 2, "− takes one out")
	check(not s._plus_buttons.has(&"smoke"), "single-copy cards have no + or −")
	s.free()


func test_card_details_by_kind() -> void:
	check(FormationScreen.card_details(&"deploy_light").contains("冷卻"), "deploy order cools down")
	check(not FormationScreen.card_details(&"deploy_light").contains("效果結束"), "and has no effect to end")
	check(FormationScreen.card_details(&"obj_camp").contains("工兵"), "object needs engineers")
	check(FormationScreen.card_details(&"obj_camp").contains("被毀"), "and comes back when destroyed")
	check(FormationScreen.card_button_text(&"obj_mg", 0).contains("物件"), "object button says object")
	check(FormationScreen.card_button_text(&"deploy_heavy", 0).contains("部署令"), "deploy button says deploy order")
	check(FormationScreen.card_button_text(&"forced_march", 0).contains("增益"), "buff button says buff")
	check(FormationScreen.card_button_text(&"deploy_heavy", 2).contains("×2"), "count shown")
