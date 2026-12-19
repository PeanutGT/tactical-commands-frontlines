class_name SkillText
extends RefCounted
## Words for the skill cards on screen (SkillBar, the notes over the hand).
## Pure text, no nodes, so it is easy to test.


## Why firing or picking a skill was refused, or "" for SkillPlay.Use.OK.
## `id` is the active skill card; `s` its side, for the seconds left.
static func refusal(r: SkillPlay.Use, id: StringName, s: SideState) -> String:
	match r:
		SkillPlay.Use.OK:
			return ""
		SkillPlay.Use.NO_SKILL:
			return "先按 F5～F7 選技能"
		SkillPlay.Use.NOT_READY:
			return "%s還沒開放" % SkillCard.display_name(id)
		SkillPlay.Use.SWITCHING:
			return "切換技能中，還要 %d 秒" % _sec(s.skill_switch)
		SkillPlay.Use.COOLING:
			return "%s冷卻中，還要 %d 秒" % [SkillCard.display_name(id), _sec(s.skill_cooldowns[s.active_skill])]
		SkillPlay.Use.NO_SUPPLY:
			return "補給不足（%s要 %d）" % [SkillCard.display_name(id), SkillCard.cost(id)]
		SkillPlay.Use.BAD_TARGET:
			return "要選一個將領編組" if SkillCard.target(id) == SkillCard.Target.GROUP else "要點在己方看得到的地方"
		SkillPlay.Use.OVER_WEIGHT:
			return "超過權重上限"
	return ""


## One skill slot's state: 未開放, 切換中 n 秒, 冷卻 n 秒, 可發動 or 待命
## (not the active one).
static func state(s: SideState, slot: int) -> String:
	var id: StringName = s.skills[slot]
	if not SkillCard.is_ready(id):
		return "未開放"
	if slot == s.active_skill and s.skill_switch > 0:
		return "切換中 %d 秒" % _sec(s.skill_switch)
	if s.skill_cooldowns[slot] > 0:
		return "冷卻 %d 秒" % _sec(s.skill_cooldowns[slot])
	return "可發動" if slot == s.active_skill else "未啟用"


## What Space does next for the active skill.
static func fire_prompt(id: StringName) -> String:
	if SkillCard.target(id) == SkillCard.Target.GROUP:
		return "%s：對目前的將領編組發動" % SkillCard.display_name(id)
	return "%s：點地圖指定位置（右鍵或 Esc 取消）" % SkillCard.display_name(id)


static func _sec(ticks: int) -> int:
	return ceili(float(ticks) / Simulation.TICK_RATE)
