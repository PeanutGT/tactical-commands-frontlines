extends TestCase
## The 編成 picks (Loadout, SkillCard, DeckStore.repaired): docs/core_redesign.md
## section 2 and section 7's skill cards.

const TOTAL: int = 40
const SIZE: int = 8


func _catalog() -> GeneralCatalog:
	return GeneralCatalog.shared()


## Catalog ids of generals with / without engineers.
func _ids(engineers: bool) -> Array[StringName]:
	var out: Array[StringName] = []
	for g: General in _catalog().generals:
		if g.has_engineers() == engineers:
			out.append(g.id)
	return out


func _picked(ids: Array[StringName]) -> Loadout:
	var l: Loadout = Loadout.new()
	for id: StringName in ids:
		l.toggle_general(id, TOTAL)
	return l


func test_starter_loadout_can_start_every_map_size() -> void:
	var l: Loadout = Loadout.starter(SIZE, TOTAL, _catalog())
	check_eq(l.problem(SIZE, TOTAL, _catalog()), "", "starter is legal")
	check_eq(l.skills.size(), SkillCard.SKILLS_PER_SIDE, "three skill cards")
	check_eq(Loadout.starter(SIZE, 30, _catalog()).problem(SIZE, 30, _catalog()), "", "smaller cap")


func test_five_generals_at_most_and_any_mix() -> void:
	var no_eng: Array[StringName] = _ids(false)
	var l: Loadout = _picked(no_eng.slice(0, 5))
	check_eq(l.generals.size(), 5, "five picked")
	check(not l.toggle_general(no_eng[5], TOTAL), "a sixth is refused")
	check_eq(l.generals.size(), 5, "still five")
	check(l.toggle_general(no_eng[0], TOTAL), "clicking a picked one takes it out")
	check_eq(l.generals, no_eng.slice(1, 5), "the rest keep their order")
	check_eq(l.caps.size(), 4, "its cap goes with it")
	var armour: Array[StringName] = []
	for g: General in _catalog().generals:
		if g.specialty == General.Specialty.ARMOR:
			armour.append(g.id)
	var same: Loadout = _picked(armour + _ids(true).slice(0, 2))
	check_eq(same.army_problem(TOTAL, _catalog()), "", "three of one specialty is fine")


func test_needs_a_general_with_engineers() -> void:
	var l: Loadout = _picked(_ids(false).slice(0, 5))
	check_eq(l.army_problem(TOTAL, _catalog()), "至少要有一位將領帶工兵", "no engineers")
	l.toggle_general(l.generals[4], TOTAL)
	l.toggle_general(_ids(true)[0], TOTAL)
	check_eq(l.army_problem(TOTAL, _catalog()), "", "one engineer general is enough")
	check(l.has_engineers(_catalog()), "has engineers")
	check_eq(_picked(_ids(true).slice(0, 3)).army_problem(TOTAL, _catalog()), "將領要 5 位，目前 3 位", "count first")


func test_new_general_gets_an_even_share_cut_to_what_is_left() -> void:
	var ids: Array[StringName] = _ids(true).slice(0, 5)
	var l: Loadout = _picked(ids)
	check_eq(Array(l.caps), [8, 8, 8, 8, 8], "even share of 40")
	l.toggle_general(ids[4], TOTAL)
	check_eq(l.set_cap(0, 30, TOTAL), 16, "cut to what the other three leave")
	l.toggle_general(ids[4], TOTAL)
	check_eq(l.caps[4], 0, "nothing left for the new one")
	check_eq(l.allocated(), TOTAL, "full")


func test_caps_never_go_over_the_map_or_below_zero() -> void:
	var l: Loadout = _picked(_ids(true).slice(0, 5))
	check_eq(l.set_cap(1, -3, TOTAL), 0, "not below zero")
	check_eq(l.set_cap(0, 99, TOTAL), 16, "up to what the others leave (40 - 24)")
	check_eq(l.allocated(), TOTAL, "at the map cap")
	check_eq(l.army_problem(TOTAL, _catalog()), "", "legal")
	l.set_cap(0, 4, TOTAL)
	check_eq(l.allocated(), 28, "may leave some unassigned")
	check_eq(l.army_problem(TOTAL, _catalog()), "", "still legal")
	l.caps[2] = 30
	check_eq(l.army_problem(TOTAL, _catalog()), "編組上限加總 50，超過地圖上限 40", "over the total refused")
	l.spread_caps(TOTAL)
	check_eq(Array(l.caps), [8, 8, 8, 8, 8], "spread evenly")


func test_deck_and_skill_cards() -> void:
	var l: Loadout = Loadout.starter(SIZE, TOTAL, _catalog())
	var extra: StringName = &""
	for id: StringName in Card.pool():
		if not l.deck.has(id):
			extra = id
			break
	check(not l.toggle_card(extra, SIZE), "deck full")
	l.toggle_card(l.deck[0], SIZE)
	check_eq(l.problem(SIZE, TOTAL, _catalog()), "牌組要 8 張，目前 7 張", "deck short")
	check(l.toggle_card(extra, SIZE), "room again")
	check_eq(l.problem(SIZE, TOTAL, _catalog()), "", "full deck")
	var other: StringName = SkillCard.ids()[SkillCard.SKILLS_PER_SIDE]
	check(not l.toggle_skill(other), "three skill cards at most")
	l.toggle_skill(l.skills[0])
	check_eq(l.problem(SIZE, TOTAL, _catalog()), "技能牌要 3 張，目前 2 張", "skill short")
	check(l.toggle_skill(other), "swap one in")
	check_eq(l.problem(SIZE, TOTAL, _catalog()), "", "legal again")


func test_skill_card_data() -> void:
	check_eq(SkillCard.ids().size(), 6, "the six from section 7")
	for id: StringName in SkillCard.ids():
		check(SkillCard.cost(id) >= 4 and SkillCard.cost(id) <= 7, "%s cost in 4–7" % id)
		check(SkillCard.display_name(id) != "" and SkillCard.text(id) != "", "%s has a name and text" % id)
	var dup: Array[StringName] = [&"blockade", &"blockade", &"surprise_attack"]
	check_eq(SkillCard.validate(dup), "封鎖 重複", "duplicate refused")
	check(SkillCard.validate([&"blockade", &"nope", &"surprise_attack"] as Array[StringName]) != "", "unknown refused")


func test_save_round_trip_and_repair() -> void:
	var l: Loadout = _picked(_ids(true).slice(0, 5))
	l.set_cap(0, 4, TOTAL)
	l.deck = DeckStore.starter(SIZE)
	l.skills = [&"blockade", &"surprise_attack", &"intel_decrypt"]
	var back: Loadout = Loadout.from_dict(JSON.parse_string(JSON.stringify(l.to_dict())))
	check_eq(back.to_dict(), l.to_dict(), "round trip")
	check_eq(DeckStore.repaired(back, SIZE, TOTAL, _catalog()).to_dict(), l.to_dict(), "a legal one is kept")
	var small: Loadout = DeckStore.repaired(back, SIZE, 20, _catalog())
	check_eq(small.generals, l.generals, "same generals on a smaller map")
	check_eq(Array(small.caps), [4, 4, 4, 4, 4], "caps spread over the smaller cap")
	var broken: Loadout = Loadout.from_dict({"generals": ["nobody"], "deck": ["tank"], "skills": []})
	var fixed: Loadout = DeckStore.repaired(broken, SIZE, TOTAL, _catalog())
	check_eq(fixed.problem(SIZE, TOTAL, _catalog()), "", "broken save repaired")
	check_eq(fixed.generals, Army.default_lineup(_catalog()), "default line-up")
	check_eq(fixed.skills, Loadout.default_skills(), "default skill cards")


func test_move_group_up_swaps_general_and_cap() -> void:
	var l: Loadout = Loadout.starter(SIZE, TOTAL, _catalog())
	l.set_cap(3, 5, TOTAL)
	var before: Array[StringName] = l.generals.duplicate()
	check(l.move_up(3), "moved")
	check_eq(l.generals[2], before[3], "now group 3")
	check_eq(l.generals[3], before[2], "swapped with the one above")
	check_eq(Array(l.caps), [8, 8, 5, 8, 8], "cap moved along")
	check(not l.move_up(0), "the first stays first")
	check(not l.move_up(5), "out of range")
	check_eq(l.generals.size(), 5, "nothing lost")
