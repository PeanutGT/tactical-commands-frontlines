extends TestCase
## The 編成 picks (Loadout, DeckStore.repaired): docs/core_redesign.md
## section 2 and section 7.

const SIZE: int = 8


func _catalog() -> GeneralCatalog:
	return GeneralCatalog.shared()


## Catalog ids of the guerrilla and logistics generals, or of the others.
func _ids(rear: bool) -> Array[StringName]:
	var out: Array[StringName] = []
	for g: General in _catalog().generals:
		if (g.specialty in [General.Specialty.GUERRILLA, General.Specialty.LOGISTICS]) == rear:
			out.append(g.id)
	return out


func _picked(ids: Array[StringName]) -> Loadout:
	var l: Loadout = Loadout.new()
	for id: StringName in ids:
		l.toggle_general(id)
	return l


func test_starter_loadout_can_start_every_map_size() -> void:
	var l: Loadout = Loadout.starter(SIZE, _catalog())
	check_eq(l.problem(SIZE, _catalog()), "", "starter is legal")
	check_eq(l.roster.size(), 3, "unit types for three orders")


func test_three_generals_at_most_and_any_mix() -> void:
	var picks: Array[StringName] = _ids(false)
	var l: Loadout = _picked(picks.slice(0, 3))
	check_eq(l.generals.size(), 3, "three picked")
	check(not l.toggle_general(picks[3]), "a fourth is refused")
	check_eq(l.generals.size(), 3, "still three")
	check(l.toggle_general(picks[0]), "clicking a picked one takes it out")
	check_eq(l.generals, picks.slice(1, 3), "the rest keep their order")
	check_eq(l.army_problem(_catalog()), "將領要 3 位，目前 2 位", "one short")
	var armour: Array[StringName] = []
	for g: General in _catalog().generals:
		if g.specialty == General.Specialty.ARMOR:
			armour.append(g.id)
	check_eq(_picked(armour).army_problem(_catalog()), "", "three of one specialty is fine")


func test_unit_types_and_skill_cards() -> void:
	var l: Loadout = Loadout.starter(SIZE, _catalog())
	var extra: StringName = &""
	for id: StringName in Card.pool():
		if not l.deck.has(id):
			extra = id
			break
	check(not l.toggle_card(extra, SIZE), "deck full")
	l.toggle_card(l.deck[0], SIZE)
	check_eq(l.problem(SIZE, _catalog()), "技能牌要 8 張，目前 7 張", "deck short")
	check(l.toggle_card(extra, SIZE), "room again")
	check_eq(l.problem(SIZE, _catalog()), "", "full deck")
	check(not l.toggle_unit(&"sniper"), "four light types at most")
	check(l.toggle_unit(&"apc"), "one stays at home")
	check_eq(l.problem(SIZE, _catalog()), "輕型部署令要帶 4 種兵種，目前 3 種", "one short")
	check(l.toggle_unit(&"sniper"), "another comes along")
	check_eq(l.problem(SIZE, _catalog()), "", "legal again")
	check(not l.toggle_unit(&"attack_heli"), "no order fields helicopters")
	check(Loadout.starter(SIZE, _catalog()).roster[&"deploy_light"].has(&"apc"), "the defaults are not touched")


func test_save_round_trip_and_repair() -> void:
	var l: Loadout = _picked(_ids(true).slice(0, 3))
	l.deck = DeckStore.starter(SIZE)
	l.roster = DeployOrder.default_roster()
	l.toggle_unit(&"apc")
	l.toggle_unit(&"sniper")
	var back: Loadout = Loadout.from_dict(JSON.parse_string(JSON.stringify(l.to_dict())))
	check_eq(back.to_dict(), l.to_dict(), "round trip")
	check_eq(DeckStore.repaired(back, SIZE, _catalog()).to_dict(), l.to_dict(), "a legal one is kept")
	var old: Dictionary = l.to_dict()
	old["generals"] = _ids(true).slice(0, 5)
	old["caps"] = [20, 20, 20, 20, 20]
	check_eq(DeckStore.repaired(Loadout.from_dict(old), SIZE, _catalog()).to_dict(), l.to_dict(), "a save from when a side had five keeps the first three")
	var broken: Loadout = Loadout.from_dict({"generals": ["nobody"], "deck": ["tank"], "roster": {"deploy_light": ["tank", "infantry"], "x": 3}})
	var fixed: Loadout = DeckStore.repaired(broken, SIZE, _catalog())
	check_eq(fixed.problem(SIZE, _catalog()), "", "broken save repaired")
	check_eq(fixed.generals, Army.default_lineup(_catalog()), "default line-up")
	check(fixed.roster[&"deploy_light"].has(&"infantry") and not fixed.roster[&"deploy_light"].has(&"tank"), "keeps what was legal")


func test_a_save_from_before_the_three_orders_is_converted() -> void:
	var generals: Array[StringName] = _ids(false).slice(0, 3)
	var old: Dictionary = {
		"generals": generals,
		"deck": ["deploy_light", "deploy_light", "deploy_medium", "deploy_heavy", "smoke", "artillery", "barrage", "field_mend"],
		"skills": ["line_barrage", "blockade", "airborne_reinforce"],
	}
	var l: Loadout = DeckStore.repaired(Loadout.from_dict(JSON.parse_string(JSON.stringify(old))), SIZE, _catalog())
	check_eq(l.problem(SIZE, _catalog()), "", "it can start")
	check_eq(l.generals, generals, "same generals")
	for id: StringName in [&"line_barrage", &"airborne_reinforce", &"smoke", &"artillery", &"barrage", &"field_mend"]:
		check(l.deck.has(id), "%s kept" % id)
	check_eq(l.roster, DeployOrder.default_roster(), "default unit types")


func test_move_group_up_swaps_generals() -> void:
	var l: Loadout = Loadout.starter(SIZE, _catalog())
	var before: Array[StringName] = l.generals.duplicate()
	check(l.move_up(2), "moved")
	check_eq(l.generals, [before[0], before[2], before[1]] as Array[StringName], "swapped with the one above")
	check(not l.move_up(0), "the first stays first")
	check(not l.move_up(3), "out of range")
