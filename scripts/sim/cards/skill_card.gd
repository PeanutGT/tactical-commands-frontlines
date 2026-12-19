class_name SkillCard
extends RefCounted
## The skill cards (docs/core_redesign.md section 7): kept outside the hand,
## each side picks SKILLS_PER_SIDE of them on the 編成 screen. One of them is
## active at a time (F5–F7); switching to another takes SWITCH_SEC, during
## which the new one cannot fire and nothing else can be switched to. Firing
## (Space) spends supply shared with the hand, then that card cools down on
## its own. Static data only; Simulation plays them (SkillPlay).

## Skill cards each side picks.
const SKILLS_PER_SIDE: int = 3
## Switching the active skill card.
const SWITCH_SEC: float = 15.0
## What firing a skill needs: a group (the selection's or the current
## general's), or a cell the side can see.
enum Target { GROUP, SEEN_CELL }
## Columns: id, name, cost (supply), effect text, cooldown s, Target, ready.
## Costs and cooldowns are starting values (costs inside the design's 4–7).
## Cards not ready yet cannot be made active (TODO: 封鎖, 奇襲, 破譯情報).
const SKILLS: Array = [
	[&"line_barrage", "線狀砲擊", 6, "4 秒後沿一條 300 m 的線落彈（橫過己方到目標的方向），壓制整段敵軍", 90.0, Target.SEEN_CELL, true],
	[&"emergency_withdraw", "緊急撤退", 4, "指定編組改為待命、速度 +40% 10 秒，補給範圍外的成員撤回最近的己方據點或總部", 60.0, Target.GROUP, true],
	[&"airborne_reinforce", "空降增援", 7, "在己方視野內空降兩個步兵班（進閒置欄位，受權重上限限制）", 120.0, Target.SEEN_CELL, true],
	[&"blockade", "封鎖", 5, "封住一個區域，敵軍通過變慢（還沒開放）", 90.0, Target.SEEN_CELL, false],
	[&"surprise_attack", "奇襲", 5, "指定編組下一次攻擊傷害提高（還沒開放）", 90.0, Target.GROUP, false],
	[&"intel_decrypt", "破譯情報", 4, "短時間揭露敵方位置（還沒開放）", 90.0, Target.SEEN_CELL, false],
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


static func cooldown_sec(id: StringName) -> float:
	var row: Variant = _row(id)
	return 0.0 if row == null else row[4]


static func target(id: StringName) -> Target:
	var row: Variant = _row(id)
	return Target.GROUP if row == null else row[5]


## Implemented: may be picked and fired.
static func is_ready(id: StringName) -> bool:
	var row: Variant = _row(id)
	return row != null and row[6]


## The skill cards that may be picked now.
static func ready_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for row: Array in SKILLS:
		if row[6]:
			out.append(row[0])
	return out


## "" when `picks` is exactly SKILLS_PER_SIDE known skill cards, each once,
## else why not. Cards not ready yet may be picked but do nothing in a match
## (SkillPlay refuses them), so the 編成 screen should grey them out.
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
