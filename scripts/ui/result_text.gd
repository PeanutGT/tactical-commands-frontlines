class_name ResultText
extends RefCounted
## Words for the results screen (docs/core_redesign.md section 9), from the
## player's side: why the match ended and which of its events mattered.

## Full names of the four parts, in BattleIndex.Part order.
const PART_FULL_NAMES: Array[String] = ["控制區域", "戰果", "補給與戰線", "目標"]
## Kinds the results screen lists; the first three always make the list.
const ALWAYS: Array[BattleEvent.Kind] = [BattleEvent.Kind.DECISIVE, BattleEvent.Kind.HOLD_STARTED, BattleEvent.Kind.HOLD_BROKEN]
const SWINGS: Array[BattleEvent.Kind] = [BattleEvent.Kind.SITE, BattleEvent.Kind.TRUCK_LOST, BattleEvent.Kind.OBJECT_LOST]
## Parts named as where the lead came from, at most.
const TOP_PARTS: int = 2


## Why the match ended with `winner` (a GameMap.Side or Simulation.DRAW).
static func reason(end: Simulation.End, winner: int, battle: Battle) -> String:
	var idx: BattleIndex = battle.index
	var who: String = _side_word(winner)
	match end:
		Simulation.End.INDEX:
			var line: String = "%s戰局指數達%s%d並維持%d秒" % [who, "+" if winner == GameMap.Side.PLAYER else BattleText.MINUS,
				roundi(BattleRules.WIN_INDEX), roundi(BattleRules.WIN_HOLD_SEC)]
			var start: BattleEvent = _last(battle.timeline, BattleEvent.Kind.HOLD_STARTED, winner)
			if start != null:
				line += "（%s起）" % BattleText.clock(float(start.tick) / Simulation.TICK_RATE)
			line += _lead_parts(idx, winner)
			var broken: int = _count(battle.timeline, BattleEvent.Kind.HOLD_BROKEN, winner)
			if broken > 0:
				line += "；之前被扳回%d次" % broken
			return line + "。"
		Simulation.End.HQ_DESTROYED:
			if winner == Simulation.DRAW:
				return "雙方總部同時被摧毀，平手。"
			return "%s總部在護盾解除後被摧毀。" % _side_word(1 - winner)
		Simulation.End.TIME:
			if idx.total == 0.0:
				return "時間到，戰局指數持平，" + ("以總部剩餘耐久判定。" if winner != Simulation.DRAW else "雙方平手。")
			return "時間到，戰局指數%s，%s領先%s。" % [BattleText.signed(idx.total), who, _lead_parts(idx, winner)]
	return ""


## Up to `n` events worth a line: the shield drop and every hold won or
## broken, then the biggest swings of the index (key sites, supply trucks,
## objects); oldest first.
static func key_events(timeline: BattleTimeline, n: int) -> Array[BattleEvent]:
	var keep: Array[BattleEvent] = []
	var swings: Array[BattleEvent] = []
	for e: BattleEvent in timeline.events:
		if ALWAYS.has(e.kind):
			keep.append(e)
		elif SWINGS.has(e.kind) and e.delta != 0.0:
			swings.append(e)
	swings.sort_custom(func(a: BattleEvent, b: BattleEvent) -> bool:
		return absf(a.delta) > absf(b.delta) or (absf(a.delta) == absf(b.delta) and a.tick < b.tick))
	if keep.size() > n:
		keep = keep.slice(keep.size() - n)
	for e: BattleEvent in swings:
		if keep.size() >= n:
			break
		keep.append(e)
	keep.sort_custom(func(a: BattleEvent, b: BattleEvent) -> bool: return a.tick < b.tick)
	return keep


## "4:05　東橋失守−3".
static func event_line(e: BattleEvent, names: PackedStringArray) -> String:
	return BattleText.clock(float(e.tick) / Simulation.TICK_RATE) + "　" + BattleText.event_text(e, names)


## "，主要來自控制區域+35、戰果+20": the parts in the winner's favour, biggest first.
static func _lead_parts(idx: BattleIndex, winner: int) -> String:
	if winner != GameMap.Side.PLAYER and winner != GameMap.Side.ENEMY:
		return ""
	var sign: float = 1.0 if winner == GameMap.Side.PLAYER else -1.0
	var order: Array[int] = [0, 1, 2, 3]
	order.sort_custom(func(a: int, b: int) -> bool: return idx.parts[a] * sign > idx.parts[b] * sign)
	var bits: PackedStringArray = PackedStringArray()
	for i: int in order:
		if bits.size() >= TOP_PARTS or roundi(idx.parts[i] * sign) <= 0:
			break
		bits.append(PART_FULL_NAMES[i] + BattleText.signed(idx.parts[i]))
	return "，主要來自" + "、".join(bits) if not bits.is_empty() else ""


static func _side_word(side: int) -> String:
	if side == GameMap.Side.PLAYER:
		return "我方"
	if side == GameMap.Side.ENEMY:
		return "敵方"
	return "雙方"


static func _last(timeline: BattleTimeline, kind: BattleEvent.Kind, side: int) -> BattleEvent:
	for i: int in range(timeline.events.size() - 1, -1, -1):
		var e: BattleEvent = timeline.events[i]
		if e.kind == kind and e.side == side:
			return e
	return null


static func _count(timeline: BattleTimeline, kind: BattleEvent.Kind, side: int) -> int:
	var n: int = 0
	for e: BattleEvent in timeline.events:
		if e.kind == kind and e.side == side:
			n += 1
	return n
