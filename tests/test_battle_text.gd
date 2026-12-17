extends TestCase
## How the battle panel words the battle (docs/core_redesign.md section 3):
## the fuzzy control level, its trend, key site names and recent events.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const NONE: int = BattleIndex.NO_SIDE


func test_control_level_is_fuzzy() -> void:
	check_eq(BattleText.control_level(0), "均勢", "level at 0")
	check_eq(BattleText.control_level(1), "我方略優", "slight edge")
	check_eq(BattleText.control_level(-2), "敵方優勢", "enemy ahead")
	check_eq(BattleText.control_level(3), "我方大優", "large lead")


func test_control_level_events_name_the_level_only() -> void:
	var up: BattleEvent = BattleEvent.make(0, BattleEvent.Kind.CONTROL_LEVEL, P)
	up.level = 2
	check_eq(BattleText.event_text(up, PackedStringArray()), "控制區域：我方優勢", "no number, no place")
	var even: BattleEvent = BattleEvent.make(0, BattleEvent.Kind.CONTROL_LEVEL)
	check_eq(BattleText.event_text(even, PackedStringArray()), "控制區域：均勢", "back to level")


func test_result_line_lists_the_four_parts() -> void:
	var idx: BattleIndex = BattleIndex.new()
	idx.evaluate(PackedFloat32Array([0.5, -0.2, 0.25, 1.0]))
	check_eq(BattleText.result_parts(idx), "控制+18　戰果−5　補給+5　目標+20", "each part, rounded")


func test_trend_arrow_compares_with_a_while_ago() -> void:
	check_eq(BattleText.trend(10.0, 8.0), "↑", "rising for the player")
	check_eq(BattleText.trend(8.0, 10.0), "↓", "falling")
	check_eq(BattleText.trend(10.0, 10.5), "→", "steady")


func test_sites_are_named_by_compass_and_kind() -> void:
	var map: GameMap = map_from_rows([
		"........................~~bb",
		"............................",
		"............................",
		"............................",
		"............................",
		"............................",
		"bb..........................",
		"~~..........................",
		"............................",
	] as Array[String], [] as Array[String])
	var battle: Battle = Battle.new(map)
	var names: PackedStringArray = BattleText.site_names(battle, map)
	check_eq(names, PackedStringArray(["東北橋", "西南橋"]), "two bridges")


func test_repeated_names_get_numbers() -> void:
	var map: GameMap = map_from_rows([
		"bb.......",
		"~~.......",
		"bb.......",
		"~~.......",
		".........",
	] as Array[String], [] as Array[String])
	check_eq(BattleText.site_names(Battle.new(map), map), PackedStringArray(["西北橋", "西橋"]), "different rows")
	var twin: GameMap = map_from_rows([
		"bb.bb..........",
		"~~.~~..........",
		"...............",
		"...............",
		"...............",
	] as Array[String], [] as Array[String])
	check_eq(BattleText.site_names(Battle.new(twin), twin), PackedStringArray(["西北橋1", "西北橋2"]), "same spot")


func test_site_events_read_from_the_players_side() -> void:
	var names: PackedStringArray = PackedStringArray(["東橋"])
	check_eq(BattleText.event_text(_site(E, P, -3.3), names), "東橋失守−3", "lost")
	check_eq(BattleText.event_text(_site(P, NONE, 3.3), names), "奪下東橋+3", "taken")
	check_eq(BattleText.event_text(_site(E, NONE, -3.3), names), "東橋被敵方佔領−3", "enemy took it")
	check_eq(BattleText.event_text(_site(NONE, P, -3.3), names), "東橋陷入爭奪−3", "contested")
	check_eq(BattleText.event_text(_site(NONE, E, 3.3), names), "敵方失去東橋+3", "enemy lost it")
	check_eq(BattleText.event_text(_site(P, E, 6.7), names), "奪下東橋+7", "rounded")


func test_other_events() -> void:
	var none: PackedStringArray = PackedStringArray()
	check_eq(BattleText.event_text(BattleEvent.make(0, BattleEvent.Kind.TRUCK_LOST, E, 2.0), none), "擊毀敵方補給車+2", "enemy truck")
	check_eq(BattleText.event_text(BattleEvent.make(0, BattleEvent.Kind.TRUCK_LOST, P, -2.0), none), "我方補給車被擊毀−2", "own truck")
	check_eq(BattleText.event_text(BattleEvent.make(0, BattleEvent.Kind.DEPLOY_OVER), none), "展開期結束，戰局指數開始計算", "deploy over")
	check_eq(BattleText.event_text(BattleEvent.make(0, BattleEvent.Kind.DECISIVE), none), "總部護盾解除，進入決戰", "decisive")
	check_eq(BattleText.event_text(BattleEvent.make(0, BattleEvent.Kind.HOLD_STARTED, P), none), "我方達+80，維持60秒即獲勝", "player holding")
	check_eq(BattleText.event_text(BattleEvent.make(0, BattleEvent.Kind.HOLD_STARTED, E), none), "敵方達−80，60秒內要扳回", "enemy holding")
	check_eq(BattleText.event_text(BattleEvent.make(0, BattleEvent.Kind.HOLD_BROKEN, P), none), "我方優勢被扳回", "player pulled back")
	check_eq(BattleText.event_text(BattleEvent.make(0, BattleEvent.Kind.HOLD_BROKEN, E), none), "扳回敵方優勢", "enemy pulled back")


func test_phase_line() -> void:
	check_eq(BattleText.phase_line(Battle.Phase.DEPLOY, 42.0), "展開期　剩0:42｜總部護盾", "deploying")
	check_eq(BattleText.phase_line(Battle.Phase.ENGAGE, 0.0), "交戰｜總部護盾", "engaging")
	check_eq(BattleText.phase_line(Battle.Phase.DECISIVE, 0.0), "決戰｜護盾解除", "decisive")


func _site(side: int, was: int, delta: float) -> BattleEvent:
	var e: BattleEvent = BattleEvent.make(0, BattleEvent.Kind.SITE, side, delta)
	e.was = was
	e.site = 0
	return e
