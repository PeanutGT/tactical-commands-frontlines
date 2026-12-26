extends TestCase
## The 編成 picks (Loadout, DeckStore.repaired): docs/core_redesign.md
## section 2 and section 7.

const SIZE: int = 8


func _catalog() -> GeneralCatalog:
	return GeneralCatalog.shared()


## Catalog ids of the generals of specialty `spec`.
func _of(spec: General.Specialty) -> Array[StringName]:
	var out: Array[StringName] = []
	for g: General in _catalog().generals:
		if g.specialty == spec:
			out.append(g.id)
	return out


## The third general of each specialty.
func _last_of_each() -> Array[StringName]:
	var out: Array[StringName] = []
	for spec: int in General.Specialty.size():
		out.append(_of(spec as General.Specialty)[2])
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


func test_one_general_of_each_specialty() -> void:
	var armour: Array[StringName] = _of(General.Specialty.ARMOR)
	var l: Loadout = _picked(armour)
	check_eq(l.generals, [armour[2]] as Array[StringName], "the last armour general picked replaces the others")
	check(l.army_problem(_catalog()).begins_with("四種專長各要一位將領，還缺："), "three missing: %s" % l.army_problem(_catalog()))
	check(not l.army_problem(_catalog()).contains("裝甲"), "but not armour")
	check(not l.toggle_general(&"nobody"), "nobody by that name")
	check(l.toggle_general(armour[2]), "clicking a picked one takes it out")
	check(l.generals.is_empty(), "gone")
	var four: Array[StringName] = _last_of_each()
	var back: Array[StringName] = four.duplicate()
	back.reverse()
	l = _picked(back)
	check_eq(l.army_problem(_catalog()), "", "one of each")
	check_eq(l.generals, four, "in order of specialty")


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
	var l: Loadout = _picked(_last_of_each())
	l.deck = DeckStore.starter(SIZE)
	l.roster = DeployOrder.default_roster()
	l.toggle_unit(&"apc")
	l.toggle_unit(&"sniper")
	var back: Loadout = Loadout.from_dict(JSON.parse_string(JSON.stringify(l.to_dict())))
	check_eq(back.to_dict(), l.to_dict(), "round trip")
	check_eq(DeckStore.repaired(back, SIZE, _catalog()).to_dict(), l.to_dict(), "a legal one is kept")
	var broken: Loadout = Loadout.from_dict({"generals": ["nobody"], "deck": ["tank"], "roster": {"deploy_light": ["tank", "infantry"], "x": 3}})
	var fixed: Loadout = DeckStore.repaired(broken, SIZE, _catalog())
	check_eq(fixed.problem(SIZE, _catalog()), "", "broken save repaired")
	check_eq(fixed.generals, Army.default_lineup(_catalog()), "default line-up")
	check(fixed.roster[&"deploy_light"].has(&"infantry") and not fixed.roster[&"deploy_light"].has(&"tank"), "keeps what was legal")


func test_a_save_from_before_the_three_orders_is_converted() -> void:
	var generals: Array[StringName] = _last_of_each()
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


func test_an_older_line_up_keeps_one_of_each_and_leaves_gaps() -> void:
	var armour: Array[StringName] = _of(General.Specialty.ARMOR)
	var recon: Array[StringName] = _of(General.Specialty.RECON)
	var l: Loadout = Loadout.starter(SIZE, _catalog())
	l.generals = [recon[1], armour[1], armour[0], &"nobody"]
	l.drop_misfits(_catalog())
	check_eq(l.generals.size(), 2, "one armour, one recon, nobody filled in")
	check(l.generals.has(armour[1]) and l.generals.has(recon[1]), "the first of each")
	check(l.problem(SIZE, _catalog()) != "", "so the player has to pick the rest")
	check_eq(DeckStore.repaired(l, SIZE, _catalog()).problem(SIZE, _catalog()), "", "filled only where a match must start without asking")
