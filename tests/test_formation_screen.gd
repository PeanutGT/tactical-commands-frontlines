extends TestCase
## The 編成 screen (FormationScreen) and starting a side from its Loadout
## (docs/core_redesign.md section 2).

const P: int = GameMap.Side.PLAYER
const SIZE: int = 8


func _screen(initial: Loadout) -> FormationScreen:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var s: FormationScreen = (load("res://scenes/ui/formation_screen.tscn") as PackedScene).instantiate() as FormationScreen
	root.add_child(s)
	s.setup(initial, SIZE)
	return s


func _press(b: Button) -> void:
	b.button_pressed = not b.button_pressed


func _general_button(s: FormationScreen, id: StringName) -> Button:
	return s._general_buttons[id]


## The generals of specialty `spec`.
func _of(spec: General.Specialty) -> Array[StringName]:
	var out: Array[StringName] = []
	for g: General in GeneralCatalog.shared().generals:
		if g.specialty == spec:
			out.append(g.id)
	return out


func test_roster_shows_every_general_with_specialty_and_traits() -> void:
	var s: FormationScreen = _screen(Loadout.new())
	var catalog: GeneralCatalog = GeneralCatalog.shared()
	check_eq(s._general_buttons.size(), catalog.generals.size(), "a button per general")
	check_eq(s.get_node("%Roster").get_child_count(), General.Specialty.size(), "a column per specialty")
	var helan: General = catalog.find(&"helan_ce")
	check_eq(FormationScreen.general_text(helan), "賀蘭策\n優點 冒進：速度 +15%\n取捨 冒進的代價：受傷 +10%", "name then both traits")
	check(FormationScreen.general_details(helan).begins_with("專長：裝甲\n被動："), "tooltip has specialty and passive")
	check(FormationScreen.general_details(helan).contains("指揮技：突破"), "and the command skill")
	for g: General in catalog.generals:
		for t: GeneralTrait in g.traits:
			check(not g.display_name.contains(t.display_name), "%s's name does not give away %s" % [g.display_name, t.display_name])
	s.free()


func test_pick_one_general_of_each_specialty() -> void:
	var start: Loadout = Loadout.starter(SIZE, GeneralCatalog.shared())
	start.generals.clear()
	var s: FormationScreen = _screen(start)
	var start_button: Button = s.get_node("%Start")
	check(start_button.disabled, "no generals, no start")
	check(s.problem_text().begins_with("四種專長各要一位將領"), "says why: %s" % s.problem_text())
	var rows: Node = s.get_node("%GroupRows")
	check_eq(rows.get_child_count(), 4, "a row per specialty")
	check((rows.get_child(0) as Label).text.ends_with("尚未選擇"), "empty so far")
	var armour: Array[StringName] = _of(General.Specialty.ARMOR)
	_press(_general_button(s, armour[0]))
	_press(_general_button(s, armour[1]))
	check_eq(s.loadout.generals, [armour[1]] as Array[StringName], "another armour general takes his place")
	check(not _general_button(s, armour[0]).button_pressed, "shown out")
	check(not s.problem_text().contains("裝甲"), "armour is filled: %s" % s.problem_text())
	for spec: General.Specialty in [General.Specialty.RECON, General.Specialty.LOGISTICS, General.Specialty.GUERRILLA]:
		check(start_button.disabled, "not yet")
		_press(_general_button(s, _of(spec)[2]))
	check_eq(s.problem_text(), "", "four specialties")
	check(not start_button.disabled, "start on")
	check((rows.get_child(0) as Label).text.contains(GeneralCatalog.shared().find(armour[1]).display_name), "row names him")
	s.free()


func test_unit_and_skill_pages() -> void:
	var start: Loadout = Loadout.starter(SIZE, GeneralCatalog.shared())
	var s: FormationScreen = _screen(start)
	var steps: HBoxContainer = s.get_node("%Steps")
	check_eq((steps.get_child(1) as Button).text, "2 部署令 12/12", "unit step count")
	check_eq((steps.get_child(2) as Button).text, "3 技能牌 8/8", "skill step count")
	(steps.get_child(1) as Button).pressed.emit()
	check(s.get_node("%UnitPage").visible and not s.get_node("%GeneralsPage").visible, "unit page shown alone")
	(steps.get_child(2) as Button).pressed.emit()
	check(s.get_node("%SkillPage").visible and not s.get_node("%UnitPage").visible, "skill page shown alone")
	var types: int = 0
	for order: StringName in Card.deploy_ids():
		types += DeployOrder.class_types(order).size()
	check_eq(s._unit_buttons.size(), types, "a button per unit type")
	check(s._unit_buttons[&"sniper"].pale, "types left at home are paler")
	s._unit_buttons[&"apc"].pressed.emit()
	check_eq([s._menu_equip.text, s._menu_details.text], ["卸下", "詳情"], "a click asks what to do")
	check(s.is_equipped(&"apc"), "and changes nothing yet")
	s._menu_equip.pressed.emit()
	check_eq(s.problem_text(), "輕型部署令要帶 4 種兵種，目前 3 種", "one short")
	check((s.get_node("%Start") as Button).disabled, "no start")
	s._unit_buttons[&"sniper"].pressed.emit()
	check_eq(s._menu_equip.text, "裝備", "one left at home can be taken")
	s._menu_equip.pressed.emit()
	check(s.loadout.roster[&"deploy_light"].has(&"sniper") and not s.loadout.roster[&"deploy_light"].has(&"apc"), "swapped")
	check_eq(s.problem_text(), "", "legal again")
	_press(s._card_buttons[start.deck[0]])
	check_eq(s.problem_text(), "技能牌要 8 張，目前 7 張", "deck short")
	check(not s._card_buttons[start.deck[0]].button_pressed, "card shown out")
	s.free()


func test_a_fifth_type_replaces_one() -> void:
	var s: FormationScreen = _screen(Loadout.starter(SIZE, GeneralCatalog.shared()))
	s.show_page(FormationScreen.Page.UNITS)
	s.equip(&"sniper")
	check_eq(s.swapping, &"sniper", "no place left: it waits")
	check(not s.is_equipped(&"sniper"), "not in yet")
	s._unit_buttons[&"apc"].pressed.emit()
	check(s.is_equipped(&"sniper") and not s.is_equipped(&"apc"), "the clicked one makes room")
	check_eq(s.swapping, &"", "done")
	check_eq(s.problem_text(), "", "still four")
	s.equip(&"apc")
	s._unit_buttons[&"tank"].pressed.emit()
	check(s.is_equipped(&"tank") and not s.is_equipped(&"apc"), "one of another order does not")
	s.free()


func test_details_open_and_close() -> void:
	var s: FormationScreen = _screen(Loadout.starter(SIZE, GeneralCatalog.shared()))
	s._unit_buttons[&"tank"].pressed.emit()
	s._menu_details.pressed.emit()
	check(s._details.visible and s._details.unit_type == &"tank", "details of the clicked type")
	s._details.close()
	check(not s._details.visible, "closed")
	s.free()


func test_start_hands_over_the_picks() -> void:
	var s: FormationScreen = _screen(Loadout.starter(SIZE, GeneralCatalog.shared()))
	var got: Array = []
	s.formation_confirmed.connect(func(l: Loadout, d: AiPlayer.Difficulty, m: int) -> void: got.append([l, d, m]))
	check_eq(s._victory.goals, VictoryScore.DEFAULT_GOALS, "據點戰線 and 摧毀總部 unless picked otherwise")
	s._victory.boxes[VictoryScore.Goal.MORALE].button_pressed = true
	s._victory.boxes[VictoryScore.Goal.HQ].button_pressed = false
	s._victory.boxes[VictoryScore.Goal.FRONT].button_pressed = false
	s._victory.boxes[VictoryScore.Goal.MORALE].button_pressed = false
	check(s._victory.boxes[VictoryScore.Goal.MORALE].button_pressed, "the last one stays")
	(s.get_node("%Start") as Button).pressed.emit()
	check_eq(got.size(), 1, "confirmed once")
	var l: Loadout = got[0][0]
	check_eq(l.generals, s.loadout.generals, "with the picked generals")
	check_eq(got[0][2], VictoryScore.of([VictoryScore.Goal.MORALE]), "and the ways to win")
	check(not s.visible, "screen closes")
	s.free()


func test_start_side_uses_the_picks() -> void:
	var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/gaotai"), 1)
	var l: Loadout = Loadout.starter(sim.map.config.deck_size, GeneralCatalog.shared())
	l.toggle_general(_of(General.Specialty.LOGISTICS)[2])
	check_eq(l.generals.size(), 4, "swapped in")
	l.toggle_unit(&"apc")
	l.toggle_unit(&"sniper")
	check_eq(l.start_side(sim, P), [] as Array[String], "nothing refused")
	var a: Army = sim.armies[P]
	check_eq(a.generals.map(func(g: General) -> StringName: return g.id), Array(l.generals), "the picked generals, in order")
	check_eq(sim.sides[P].roster, l.roster, "unit types kept on the side")
	var deck: Array[StringName] = sim.sides[P].deck + sim.sides[P].hand
	deck.sort()
	var want: Array[StringName] = l.deck.duplicate()
	want.sort()
	check_eq(deck, want, "the picked deck")


func test_start_side_falls_back_when_the_picks_do_not_fit() -> void:
	var sim: Simulation = Simulation.new(MapLoader.load_map("res://maps/gaotai"), 1)
	var l: Loadout = Loadout.new()
	l.generals = [_of(General.Specialty.ARMOR)[0]]
	var refused: Array[String] = l.start_side(sim, P)
	check(refused.size() == 1 and refused[0].begins_with("四種專長各要一位將領"), "says what was refused: %s" % [refused])
	check(sim.armies[P] != null, "the side still gets generals")
	check_eq(Array(sim.armies[P].generals.map(func(g: General) -> StringName: return g.id)),
			Array(Army.default_lineup(GeneralCatalog.shared())), "the default line-up")
	check_eq(sim.sides[P].roster, DeployOrder.default_roster(), "default unit types")


func test_specialty_column_says_passive_and_skill() -> void:
	var s: FormationScreen = _screen(Loadout.new())
	var helan: General = GeneralCatalog.shared().find(&"helan_ce")
	var header: String = FormationScreen.specialty_header(helan)
	check_eq(header, "被動：裝甲單位速度 +10%、對步兵傷害 +10%\n指揮技：突破（冷卻 90 秒）", "passive, then skill")
	var column: Node = s.get_node("%Roster").get_child(0)
	check_eq((column.get_child(1) as Label).text, header, "the armour column shows it")
	s.free()


func test_deck_columns_keep_cards_without_a_known_faction() -> void:
	var ids: Array[StringName] = [&"a", &"b", &"c", &"d"]
	var factions: Dictionary = {&"a": &"alliance", &"b": &"", &"c": &"common", &"d": &"new_kind"}
	var cols: Array = FormationScreen.deck_columns(ids, func(id: StringName) -> StringName: return factions[id])
	check_eq(cols, [[&"common", [&"c"]], [&"alliance", [&"a"]], [&"other", [&"b", &"d"]]], "known factions in order, the rest under 其他, empty columns left out")
	var s: FormationScreen = _screen(Loadout.new())
	check_eq(s._card_buttons.size(), Card.pool().size(), "every card in the pool gets a button")
	s.free()


func test_card_details_by_kind() -> void:
	check(FormationScreen.card_details(&"forced_march").contains("回牌庫"), "skill cards say when they come back")
	check_eq(Card.STORY.size(), Card.pool().size(), "a story for the skill cards only")
	for id: StringName in Card.pool():
		check(Card.story(id) != "", "%s has a story" % id)
		check(FormationScreen.card_details(id).begins_with(Card.text(id)), "%s: the effect comes first" % id)
		check(FormationScreen.card_details(id).ends_with(Card.story(id)), "%s: the story comes last" % id)
		check(not FormationScreen.card_button_text(id).contains(Card.story(id)), "%s: no story on the card itself" % id)
	check(FormationScreen.card_details(&"deploy_light").contains("一直可用"), "deploy orders are always there")
	for id: StringName in Card.pool():
		check(FormationScreen.card_button_text(id).contains(Card.display_name(id)), "%s named" % id)
