extends TestCase
## The 編成 picks (Loadout, SkillCard, DeckStore.repaired): docs/core_redesign.md
## section 2 and section 7's skill cards.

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
	check_eq(l.skills.size(), SkillCard.SKILLS_PER_SIDE, "three skill cards")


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


func test_deck_and_skill_cards() -> void:
	var l: Loadout = Loadout.starter(SIZE, _catalog())
	var extra: StringName = &""
	for id: StringName in Card.pool():
		if not l.deck.has(id):
			extra = id
			break
	check(not l.toggle_card(extra, SIZE), "deck full")
	l.toggle_card(l.deck[0], SIZE)
	check_eq(l.problem(SIZE, _catalog()), "牌組要 8 張，目前 7 張", "deck short")
	check(l.toggle_card(extra, SIZE), "room again")
	check_eq(l.problem(SIZE, _catalog()), "", "full deck")
	var other: StringName = SkillCard.ids()[SkillCard.SKILLS_PER_SIDE]
	check(not l.toggle_skill(other), "three skill cards at most")
	l.toggle_skill(l.skills[0])
	check_eq(l.problem(SIZE, _catalog()), "技能牌要 3 張，目前 2 張", "skill short")
	check(l.toggle_skill(other), "swap one in")
	check_eq(l.problem(SIZE, _catalog()), "", "legal again")


func test_skill_card_data() -> void:
	check_eq(SkillCard.ids().size(), 6, "the six from section 7")
	for id: StringName in SkillCard.ids():
		check(SkillCard.cost(id) >= 4 and SkillCard.cost(id) <= 7, "%s cost in 4–7" % id)
		check(SkillCard.display_name(id) != "" and SkillCard.text(id) != "", "%s has a name and text" % id)
	var dup: Array[StringName] = [&"blockade", &"blockade", &"surprise_attack"]
	check_eq(SkillCard.validate(dup), "封鎖 重複", "duplicate refused")
	check(SkillCard.validate([&"blockade", &"nope", &"surprise_attack"] as Array[StringName]) != "", "unknown refused")


func test_save_round_trip_and_repair() -> void:
	var l: Loadout = _picked(_ids(true).slice(0, 3))
	l.deck = DeckStore.starter(SIZE)
	l.skills = [&"blockade", &"surprise_attack", &"intel_decrypt"]
	var back: Loadout = Loadout.from_dict(JSON.parse_string(JSON.stringify(l.to_dict())))
	check_eq(back.to_dict(), l.to_dict(), "round trip")
	check_eq(DeckStore.repaired(back, SIZE, _catalog()).to_dict(), l.to_dict(), "a legal one is kept")
	var old: Dictionary = l.to_dict()
	old["generals"] = _ids(true).slice(0, 5)
	old["caps"] = [20, 20, 20, 20, 20]
	check_eq(DeckStore.repaired(Loadout.from_dict(old), SIZE, _catalog()).to_dict(), l.to_dict(), "a save from when a side had five keeps the first three")
	var broken: Loadout = Loadout.from_dict({"generals": ["nobody"], "deck": ["tank"], "skills": []})
	var fixed: Loadout = DeckStore.repaired(broken, SIZE, _catalog())
	check_eq(fixed.problem(SIZE, _catalog()), "", "broken save repaired")
	check_eq(fixed.generals, Army.default_lineup(_catalog()), "default line-up")
	check_eq(fixed.skills, Loadout.default_skills(), "default skill cards")


func test_move_group_up_swaps_generals() -> void:
	var l: Loadout = Loadout.starter(SIZE, _catalog())
	var before: Array[StringName] = l.generals.duplicate()
	check(l.move_up(2), "moved")
	check_eq(l.generals, [before[0], before[2], before[1]] as Array[StringName], "swapped with the one above")
	check(not l.move_up(0), "the first stays first")
	check(not l.move_up(3), "out of range")
