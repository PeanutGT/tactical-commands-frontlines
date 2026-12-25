class_name BattleText
extends RefCounted
## Words for the battle panel (docs/core_redesign.md section 3), always from
## the player's side: the fuzzy control level and its trend, key site names
## by compass direction, and the recent events.

## Names of control levels 1..3 (Battle.control_level).
const LEVEL_NAMES: Array[String] = ["略優", "優勢", "大優"]
## Short names of the four parts, in BattleIndex.Part order.
const PART_NAMES: Array[String] = ["控制", "戰果", "補給", "目標"]
## The control part has to move this much to show a rising or falling arrow.
const TREND_STEP: float = 1.0
## Seconds back the trend compares with.
const TREND_SEC: int = 10
const MINUS: String = "−"
## Events whose words say which side they favour.
const _WATCHED: Array[BattleEvent.Kind] = [BattleEvent.Kind.SITE, BattleEvent.Kind.TRUCK_LOST,
	BattleEvent.Kind.OBJECT_LOST, BattleEvent.Kind.HOLD_STARTED, BattleEvent.Kind.HOLD_BROKEN]


## "均勢", or which side leads and how much (Battle.control_level, −3..3),
## without the number.
static func control_level(level: int) -> String:
	if level == 0:
		return "均勢"
	return SideNames.of(GameMap.Side.PLAYER if level > 0 else GameMap.Side.ENEMY) + LEVEL_NAMES[mini(absi(level), LEVEL_NAMES.size()) - 1]


## The four parts for the results screen: "控制+18　戰果−5　補給+5　目標+20".
static func result_parts(index: BattleIndex) -> String:
	var bits: PackedStringArray = PackedStringArray()
	for i: int in PART_NAMES.size():
		bits.append(PART_NAMES[i] + signed(index.parts[i]))
	return "　".join(bits)


## Arrow for the control part now against TREND_SEC ago.
static func trend(now: float, before: float) -> String:
	if now - before >= TREND_STEP:
		return "↑"
	if before - now >= TREND_STEP:
		return "↓"
	return "→"


## One name per Battle.sites entry: compass third of the map, then the kind
## ("東橋", "西北高地"), numbered where two read the same.
static func site_names(battle: Battle, map: GameMap) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for s: Battle.KeySite in battle.sites:
		names.append(compass(s.center, map) + ("橋" if s.kind == Battle.SiteKind.BRIDGE else "高地"))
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
	if SideNames.watching and _WATCHED.has(e.kind):
		return _watched_text(e, names)
	var p: int = GameMap.Side.PLAYER
	match e.kind:
		BattleEvent.Kind.DEPLOY_OVER:
			return "展開期結束，戰局指數開始計算"
		BattleEvent.Kind.DECISIVE:
			return "總部護盾解除，進入決戰"
		BattleEvent.Kind.SITE:
			var site: String = _site(e, names)
			var words: String
			if e.side == p:
				words = "奪下" + site
			elif e.side == GameMap.Side.ENEMY:
				words = site + ("失守" if e.was == p else "被敵方佔領")
			else:
				words = site + "陷入爭奪" if e.was == p else "敵方失去" + site
			return words + signed(e.delta)
		BattleEvent.Kind.TRUCK_LOST:
			return ("我方補給車被擊毀" if e.side == p else "擊毀敵方補給車") + signed(e.delta)
		BattleEvent.Kind.OBJECT_LOST:
			var what: String = _object(e)
			return ("我方%s被摧毀" % what if e.side == p else "摧毀敵方" + what) + signed(e.delta)
		BattleEvent.Kind.HOLD_STARTED:
			if e.side == p:
				return "我方達+%d，維持%d秒即獲勝" % [BattleRules.WIN_INDEX, BattleRules.WIN_HOLD_SEC]
			return "敵方達%s%d，%d秒內要扳回" % [MINUS, BattleRules.WIN_INDEX, BattleRules.WIN_HOLD_SEC]
		BattleEvent.Kind.HOLD_BROKEN:
			return "我方優勢被扳回" if e.side == p else "扳回敵方優勢"
		BattleEvent.Kind.CONTROL_LEVEL:
			return "控制區域：" + control_level(e.level)
	return ""


## The same for somebody watching: each side by its name, neither one "ours".
static func _watched_text(e: BattleEvent, names: PackedStringArray) -> String:
	match e.kind:
		BattleEvent.Kind.SITE:
			if e.side == BattleIndex.NO_SIDE:
				return SideNames.of(e.was) + "失去" + _site(e, names) + signed(e.delta)
			return SideNames.of(e.side) + "奪下" + _site(e, names) + signed(e.delta)
		BattleEvent.Kind.TRUCK_LOST:
			return SideNames.of(e.side) + "補給車被擊毀" + signed(e.delta)
		BattleEvent.Kind.OBJECT_LOST:
			return "%s%s被摧毀%s" % [SideNames.of(e.side), _object(e), signed(e.delta)]
		BattleEvent.Kind.HOLD_STARTED:
			return "%s達%s%d，維持%d秒即獲勝" % [SideNames.of(e.side), "+" if e.side == GameMap.Side.PLAYER else MINUS,
				BattleRules.WIN_INDEX, BattleRules.WIN_HOLD_SEC]
	return SideNames.of(e.side) + "優勢被扳回"


static func _site(e: BattleEvent, names: PackedStringArray) -> String:
	return names[e.site] if e.site >= 0 and e.site < names.size() else "要地"


static func _object(e: BattleEvent) -> String:
	return FieldObject.display_name(e.card) if e.card != &"" else "物件"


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


## Whole number with its sign ("+3", "−3", "0").
static func signed(v: float) -> String:
	var n: int = roundi(v)
	if n > 0:
		return "+%d" % n
	if n < 0:
		return MINUS + str(-n)
	return "0"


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
