class_name GroupText
extends RefCounted
## Words for the group bar and the report feed (docs/core_redesign.md
## section 6). A report says only who and roughly where, never how many or
## what the enemy has.


## "第 1 組在西北遭遇敵軍" and the like.
static func report_text(r: GroupReport, army: Army, map: GameMap) -> String:
	var who: String = Army.group_name(r.group) if army.valid_group(r.group) else "某組"
	var where: String = BattleText.compass(r.at, map)
	if where == "中":
		where = "中央"
	match r.kind:
		GroupReport.Kind.CONTACT:
			return "%s在%s遭遇敵軍" % [who, where]
		GroupReport.Kind.PINNED:
			return "%s在%s受困" % [who, where]
		_:
			return "%s在%s補給中斷" % [who, where]


## The plan, or "→迂迴 7秒" while switching to it.
static func plan_text(army: Army, g: int, tick: int) -> String:
	var chosen: int = army.plans[g]
	var left: float = army.plan_transition_left(g, tick)
	if left > 0.0:
		return "→%s %d秒" % [BattlePlan.NAMES[chosen], ceili(left)]
	return "計畫：" + BattlePlan.NAMES[chosen]
