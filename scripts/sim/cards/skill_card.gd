class_name SkillCard
extends RefCounted
## The skill cards (docs/core_redesign.md section 7): kept outside the hand,
## each side picks SKILLS_PER_SIDE of them on the 編成 screen. Static data
## only; playing them (one active at a time, the 15 s switch, each card's own
## cooldown) comes with the card rework, so for now a pick is only carried
## into the match (SideState.skills).

## Skill cards each side picks.
const SKILLS_PER_SIDE: int = 3
## Columns: id, name, cost (supply), effect text. Costs are starting values
## inside the design's 4–7.
const SKILLS: Array = [
	[&"line_barrage", "線狀砲擊", 6, "沿一條線落下砲彈，壓制整段敵軍"],
	[&"emergency_withdraw", "緊急撤退", 4, "指定編組立即撤回補給範圍內"],
	[&"airborne_reinforce", "空降增援", 7, "在己方視野內空降一批步兵"],
	[&"blockade", "封鎖", 5, "封住一個區域，敵軍通過變慢"],
	[&"surprise_attack", "奇襲", 5, "指定編組下一次攻擊傷害提高"],
	[&"intel_decrypt", "破譯情報", 4, "短時間揭露敵方位置"],
]


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for row: Array in SKILLS:
		out.append(row[0])
	return out


static func exists(id: StringName) -> bool:
	return _row(id) != null


static func display_name(id: StringName) -> String:
	var row: Variant = _row(id)
	return "" if row == null else row[1]


static func cost(id: StringName) -> int:
	var row: Variant = _row(id)
	return 0 if row == null else row[2]


static func text(id: StringName) -> String:
	var row: Variant = _row(id)
	return "" if row == null else row[3]


## "" when `picks` is exactly SKILLS_PER_SIDE known skill cards, each once,
## else why not.
static func validate(picks: Array[StringName]) -> String:
	if picks.size() != SKILLS_PER_SIDE:
		return "技能牌要 %d 張，目前 %d 張" % [SKILLS_PER_SIDE, picks.size()]
	var seen: Dictionary[StringName, bool] = {}
	for id: StringName in picks:
		if not exists(id):
			return "沒有技能牌 %s" % id
		if seen.has(id):
			return "%s 重複" % display_name(id)
		seen[id] = true
	return ""


static func _row(id: StringName) -> Variant:
	for row: Array in SKILLS:
		if row[0] == id:
			return row
	return null
