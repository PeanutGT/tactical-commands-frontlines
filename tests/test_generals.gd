extends TestCase
## The 12 land generals (docs/generals_roster.md) in data/generals.json:
## specialty passive and command skill (docs/core_redesign.md section 5), two
## fixed traits, and the establishment that decides who carries engineers.

const ROSTER: Dictionary = {
	"裝甲": ["賀蘭策", "瓦萊里安・索恩", "蘇霽月"],
	"游擊": ["卡西米爾・勒羅", "岑無咎", "伊蓮娜・維斯"],
	"後勤": ["穆爾塔・哈德", "祁雲舒", "奧古斯塔・布萊克"],
	"偵察／破譯": ["嚴懷瑾", "朵拉・凡恩", "塞巴斯蒂安・洛克伍德"],
}

var cat: GeneralCatalog = GeneralCatalog.load_file(GeneralCatalog.PATH)


func _g(id: StringName) -> General:
	return cat.find(id)


func test_roster_has_the_twelve_land_generals() -> void:
	check_eq(cat.errors, [] as Array[String], "the data file parses cleanly")
	check_eq(cat.generals.size(), 12, "12 generals")
	for spec: String in ROSTER:
		var names: Array = []
		for g: General in cat.generals:
			if g.specialty_name == spec:
				names.append(g.display_name)
		check_eq(names, ROSTER[spec], "%s generals, in roster order" % spec)


func test_every_general_has_an_upside_then_a_trade_off() -> void:
	for g: General in cat.generals:
		check_eq(g.traits.size(), 2, "%s has two traits" % g.display_name)
		check_eq(g.traits[0].kind, GeneralTrait.Kind.UPSIDE, "%s: upside first" % g.display_name)
		check_eq(g.traits[1].kind, GeneralTrait.Kind.TRADE_OFF, "%s: trade-off second" % g.display_name)
		for t: GeneralTrait in g.traits:
			check(not g.display_name.contains(t.display_name), "%s: the name does not give away %s" % [g.display_name, t.display_name])


func test_specialty_passives_and_command_skills() -> void:
	var tank: UnitType = UnitType.tank()
	var inf: UnitType = UnitType.infantry()
	var armor: General = _g(&"valerian_thorne")
	check_eq(armor.passive.size(), 2, "armour passive: speed and damage against infantry")
	check(is_equal_approx(_passive(armor, UnitMods.Stat.SPEED, tank), 0.10), "armour units +10% speed")
	check(is_equal_approx(_passive(armor, UnitMods.Stat.DAMAGE_VS_INFANTRY, tank), 0.10), "armour units +10% against infantry")
	check_eq(_passive(armor, UnitMods.Stat.SPEED, inf), 0.0, "infantry in an armour group gets neither")
	check(is_equal_approx(_passive(_g(&"cen_wujiu"), UnitMods.Stat.SPOTTED_IN_COVER, inf), -0.30), "guerrilla: −30% spotted in cover")
	check(is_equal_approx(_passive(_g(&"qi_yunshu"), UnitMods.Stat.SUPPLY_RANGE, inf), 0.30), "logistics: supply range +30%")
	check(is_equal_approx(_passive(_g(&"qi_yunshu"), UnitMods.Stat.ORG_REGEN, inf), 0.20), "logistics: organization +20%")
	check(is_equal_approx(_passive(_g(&"dora_vane"), UnitMods.Stat.VISION, inf), 0.20), "recon: sight +20%")
	var skills: Dictionary = {&"helan_ce": [&"breakthrough", 90.0], &"casimir_lerot": [&"ambush", 80.0],
		&"murtagh_hard": [&"airdrop_supply", 100.0], &"yan_huaijin": [&"decrypt", 120.0]}
	for id: StringName in skills:
		check_eq(_g(id).skill.id, skills[id][0], "%s command skill" % id)
		check_eq(_g(id).skill.cooldown_sec, skills[id][1], "%s cooldown" % id)
	check(is_equal_approx(_g(&"helan_ce").skill.effects[0].amount, 0.40), "突破: +40% speed")
	check_eq(_g(&"helan_ce").skill.duration_sec, 10.0, "突破 lasts 10 s")


func _passive(g: General, stat: UnitMods.Stat, type: UnitType) -> float:
	var m: UnitMods = UnitMods.new()
	for e: GeneralEffect in g.passive:
		e.apply(m, type)
	return m.total(stat)


func test_trait_values_follow_the_roster() -> void:
	var inf: UnitType = UnitType.infantry()
	var cases: Array = [
		[&"helan_ce", UnitMods.Stat.SPEED, 0.15], [&"helan_ce", UnitMods.Stat.DAMAGE_TAKEN, 0.10],
		[&"valerian_thorne", UnitMods.Stat.MAX_ORG, 0.20], [&"valerian_thorne", UnitMods.Stat.SPEED, -0.10],
		[&"su_jiyue", UnitMods.Stat.DAMAGE_VS_ROUTING, 0.30], [&"su_jiyue", UnitMods.Stat.VISION_STILL, -0.15],
		[&"casimir_lerot", UnitMods.Stat.VISION_FOREST, 0.20], [&"casimir_lerot", UnitMods.Stat.DAMAGE_TAKEN_OPEN, 0.10],
		[&"cen_wujiu", UnitMods.Stat.TRENCH_WIRE_SPEED, 0.50], [&"cen_wujiu", UnitMods.Stat.WEIGHT, 1.0],
		[&"elena_weiss", UnitMods.Stat.SPEED, 0.15], [&"elena_weiss", UnitMods.Stat.MAX_HP, -0.10],
		[&"murtagh_hard", UnitMods.Stat.SUPPLY_RANGE, 0.60], [&"murtagh_hard", UnitMods.Stat.FIREPOWER, -0.05],
		[&"qi_yunshu", UnitMods.Stat.CASUALTY_LOSS, -0.30], [&"qi_yunshu", UnitMods.Stat.CARD_COST, 1.0],
		[&"augusta_black", UnitMods.Stat.REPAIR_SPEED, 0.40],
		[&"yan_huaijin", UnitMods.Stat.VISION, 0.40], [&"yan_huaijin", UnitMods.Stat.MAX_HP, -0.10],
		[&"dora_vane", UnitMods.Stat.SKILL_COOLDOWN, -0.25], [&"dora_vane", UnitMods.Stat.DECRYPT_SELF_VISION, -0.10],
		[&"sebastian_lockwood", UnitMods.Stat.ARTILLERY_CARD, 0.15], [&"sebastian_lockwood", UnitMods.Stat.SPEED, -0.10],
	]
	for c: Array in cases:
		check(is_equal_approx(_g(c[0]).bonus(c[1], inf), c[2]), "%s %s = %s, got %s" % [c[0], UnitMods.NAMES[c[1]], c[2], _g(c[0]).bonus(c[1], inf)])
	check(_g(&"augusta_black").traits[1].effects.is_empty(), "無自衛加成 has nothing to compute")
	check_eq(_g(&"dora_vane").skill_cooldown_sec(), 90.0, "朵拉: 破譯 120 s −25% = 90 s")
	check_eq(_g(&"yan_huaijin").skill_cooldown_sec(), 120.0, "others keep 120 s")
	check_eq(_g(&"qi_yunshu").card_cost_delta(), 1, "祁雲舒: cards into the group cost +1")
	check_eq(_g(&"helan_ce").card_cost_delta(), 0, "others +0")


func test_guerrilla_and_logistics_generals_carry_engineers() -> void:
	for g: General in cat.generals:
		var expected: bool = g.specialty == General.Specialty.GUERRILLA or g.specialty == General.Specialty.LOGISTICS
		check_eq(g.has_engineers(), expected, "%s carries engineers" % g.display_name)
		check(not g.units.is_empty(), "%s has an establishment" % g.display_name)


func test_bad_data_is_reported_not_loaded() -> void:
	var spec: Dictionary = {"armor": {"name": "裝甲", "passive": {"effects": []},
		"skill": {"id": "x", "cooldownSec": 10}, "units": ["tank"]}}
	var traits: Array = [{"id": "a", "kind": "upside", "effects": [{"stat": "speed", "pct": 5}]},
		{"id": "b", "kind": "trade_off", "effects": [{"stat": "weight", "add": 1}]}]
	var good: GeneralCatalog = GeneralCatalog.from_dict({"specialties": spec,
		"generals": [{"id": "g", "name": "G", "specialty": "armor", "traits": traits}]})
	check_eq(good.errors, [] as Array[String], "a well-formed entry")
	check_eq(good.generals.size(), 1, "is loaded")
	var bad: GeneralCatalog = GeneralCatalog.from_dict({"specialties": spec, "generals": [
		{"id": "a", "name": "A", "specialty": "navy", "traits": traits},
		{"id": "b", "name": "B", "specialty": "armor", "traits": [traits[1], traits[0]]},
		{"id": "c", "name": "C", "specialty": "armor", "units": ["no_such_unit"],
			"traits": [{"id": "x", "kind": "upside", "effects": [{"stat": "luck", "pct": 5}, {"stat": "weight", "pct": 5}]}, traits[1]]},
	]})
	check_eq(bad.generals.size(), 1, "only the entry that still has a whole shape loads")
	check_eq(bad.errors.size(), 5, "unknown specialty, trait order, unknown stat, pct on a flat stat, unknown unit")
