extends TestCase
## How the battle panel words the battle: point names and recent events.

const P: int = GameMap.Side.PLAYER
const E: int = GameMap.Side.ENEMY
const NONE: int = VictoryScore.NO_SIDE


func test_points_without_a_name_get_a_compass_one() -> void:
	var map: GameMap = map_from_rows([
		"yyy......................yyy",
		"yyy......................yyy",
		"yyy......................yyy",
		"............................",
		"............................",
		"............................",
		"............................",
		"............................",
		"............................",
	] as Array[String], [] as Array[String])
	check_eq(BattleText.point_names(map), PackedStringArray(["西北據點", "東北據點"]), "by compass")
	map.poi_name[0] = "北村"
	map.poi_name[1] = "北村"
	check_eq(BattleText.point_names(map), PackedStringArray(["北村1", "北村2"]), "the map's own, numbered when alike")


func test_point_events_read_from_the_players_side() -> void:
	var names: PackedStringArray = PackedStringArray(["北村"])
	check_eq(BattleText.event_text(_point(E, P), names), "北村失守", "lost")
	check_eq(BattleText.event_text(_point(P, NONE), names), "奪下北村", "taken")
	check_eq(BattleText.event_text(_point(E, NONE), names), "北村被敵方佔領", "enemy took it")
	check_eq(BattleText.event_text(_point(NONE, E), names), "敵方失去北村", "enemy lost it")


func test_other_events() -> void:
	var want: Dictionary[BattleEvent.Kind, Array] = {
		BattleEvent.Kind.TRUCK_LOST: ["我方補給車被擊毀", "擊毀敵方補給車"],
		BattleEvent.Kind.HOLD_STARTED: ["我方據點過線，開始倒數", "敵方據點過線，開始倒數"],
		BattleEvent.Kind.HOLD_BROKEN: ["我方據點跌回線下，倒數回退", "敵方據點跌回線下，倒數回退"],
		BattleEvent.Kind.MORALE_LOW: ["我方士氣快要崩潰", "敵方士氣快要崩潰"],
	}
	for kind: BattleEvent.Kind in want:
		for side: int in 2:
			check_eq(BattleText.event_text(BattleEvent.make(0, kind, side), PackedStringArray()), want[kind][side], "kind %d side %d" % [kind, side])


func test_phase_line() -> void:
	check_eq(BattleText.phase_line(Battle.Phase.DEPLOY, 42.0), "展開期　剩0:42｜總部護盾", "deploying")
	check_eq(BattleText.phase_line(Battle.Phase.ENGAGE, 0.0), "交戰｜總部護盾", "engaging")
	check_eq(BattleText.phase_line(Battle.Phase.DECISIVE, 0.0), "決戰｜護盾解除", "decisive")


func _point(side: int, was: int) -> BattleEvent:
	var e: BattleEvent = BattleEvent.make(0, BattleEvent.Kind.POINT, side)
	e.was = was
	e.point = 0
	return e
