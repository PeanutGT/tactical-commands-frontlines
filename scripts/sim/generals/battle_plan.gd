class_name BattlePlan
extends RefCounted
## 作戰計畫 (docs/core_redesign.md section 6): each group may switch plans
## at any time; a switch takes GeneralRules.PLAN_TRANSITION_SEC, with no plan
## in effect meanwhile.

enum Plan { NONE, ASSAULT, HOLD, FLANK, SUPPLY }

const PLAN_COUNT: int = 5
const NAMES: Array[String] = ["無", "突擊", "堅守", "迂迴", "補給"]


## Effects of `plan` on the group's units.
static func effects(plan: Plan) -> Array[GeneralEffect]:
	match plan:
		Plan.ASSAULT:
			return [GeneralEffect.make(UnitMods.Stat.SPEED, GeneralRules.PLAN_ASSAULT_SPEED),
				GeneralEffect.make(UnitMods.Stat.DAMAGE_VS_STRUCTURE, GeneralRules.PLAN_ASSAULT_VS_STRUCTURE)]
		Plan.HOLD:
			return [GeneralEffect.make(UnitMods.Stat.DAMAGE_TAKEN, GeneralRules.PLAN_HOLD_DAMAGE_TAKEN),
				GeneralEffect.make(UnitMods.Stat.SPEED, GeneralRules.PLAN_HOLD_SPEED)]
		Plan.FLANK:
			return [GeneralEffect.make(UnitMods.Stat.VISION, GeneralRules.PLAN_FLANK_VISION),
				GeneralEffect.make(UnitMods.Stat.FIREPOWER, GeneralRules.PLAN_FLANK_FIREPOWER)]
		Plan.SUPPLY:
			return [GeneralEffect.make(UnitMods.Stat.SUPPLY_RANGE, GeneralRules.PLAN_SUPPLY_RANGE),
				GeneralEffect.make(UnitMods.Stat.SPEED, GeneralRules.PLAN_SUPPLY_SPEED)]
	return []
