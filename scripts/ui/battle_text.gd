class_name BattleText
extends RefCounted
## Words for the battle panel and the results: the two ways to win, point
## names, and the recent events, from the player's side.

## Per VictoryScore.Mode.
const MODE_NAMES: Array[String] = ["據點戰線", "雙方士氣"]
const MODE_HINTS: Array[String] = [
	"占住 80% 的據點價值，守滿 5 分鐘就贏",
	"雙方士氣各 1000，陣亡和據點較少都會扣，先歸零就輸",
]
const MINUS: String = "−"


## One per map point: the map's own name, else its compass third
## ("西北據點"), numbered where two read the same.
static func point_names(map: GameMap) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for i: int in map.pois.size():
		var own: String = map.poi_name[i] if i < map.poi_name.size() else ""
		names.append(own if own != "" else compass(map.pois[i].center, map) + "據點")
	var out: PackedStringArray = names.duplicate()
	for i: int in names.size():
		if names.count(names[i]) < 2:
			continue
		var n: int = 1
		for j: int in i:
			if names[j] == names[i]:
				n += 1
		out[i] = names[i] + str(n)
	return out


static func event_text(e: BattleEvent, names: PackedStringArray) -> String:
	var own: bool = e.side == GameMap.Side.PLAYER
	var who: String = SideNames.of(e.side) if e.side != VictoryScore.NO_SIDE else ""
	match e.kind:
		BattleEvent.Kind.DEPLOY_OVER:
			return "展開期結束，開始計分"
		BattleEvent.Kind.DECISIVE:
			return "總部護盾解除，進入決戰"
		BattleEvent.Kind.POINT:
			var at: String = names[e.point] if e.point >= 0 and e.point < names.size() else "據點"
			if e.side == VictoryScore.NO_SIDE:
				return SideNames.of(e.was) + "失去" + at
			if SideNames.watching:
				return who + "奪下" + at
			if own:
				return "奪下" + at
			return at + ("失守" if e.was == GameMap.Side.PLAYER else "被敵方佔領")
		BattleEvent.Kind.TRUCK_LOST:
			return "擊毀敵方補給車" if not SideNames.watching and not own else who + "補給車被擊毀"
		BattleEvent.Kind.OBJECT_LOST:
			var what: String = FieldObject.display_name(e.card) if e.card != &"" else "物件"
			return "摧毀敵方" + what if not SideNames.watching and not own else "%s%s被摧毀" % [who, what]
		BattleEvent.Kind.HOLD_STARTED:
			return "%s據點過線，開始倒數" % who
		BattleEvent.Kind.HOLD_BROKEN:
			return "%s據點跌回線下，倒數回退" % who
		BattleEvent.Kind.MORALE_LOW:
			return "%s士氣快要崩潰" % who
	return ""


## Phase and shield state; `deploy_left` is the seconds of deployment left.
static func phase_line(phase: Battle.Phase, deploy_left: float) -> String:
	match phase:
		Battle.Phase.DEPLOY:
			return "展開期　剩%s｜總部護盾" % clock(deploy_left)
		Battle.Phase.ENGAGE:
			return "交戰｜總部護盾"
	return "決戰｜護盾解除"


## "m:ss", rounding up.
static func clock(sec: float) -> String:
	var s: int = ceili(maxf(0.0, sec))
	return "%d:%02d" % [s / 60, s % 60]


## Which third of the map `c` is in: 西北, 東, 中 and so on.
static func compass(c: Vector2, map: GameMap) -> String:
	var ew: String = ""
	if c.x < map.width / 3.0:
		ew = "西"
	elif c.x > map.width * 2.0 / 3.0:
		ew = "東"
	var ns: String = ""
	if c.y < map.height / 3.0:
		ns = "北"
	elif c.y > map.height * 2.0 / 3.0:
		ns = "南"
	var d: String = ew + ns
	return d if d != "" else "中"
