class_name BattlePlan
extends RefCounted
## 作戰計畫 (docs/core_redesign.md section 6): each general may switch plans
## at any time; a switch takes GeneralRules.PLAN_TRANSITION_SEC, with no plan
## in effect meanwhile. A plan matching the general's specialty has its
## upsides PLAN_SPECIALTY_BONUS stronger; its downside stays as it is.

enum Plan { NONE, ASSAULT, HOLD, FLANK, SUPPLY }

const PLAN_COUNT: int = 5
const NAMES: Array[String] = ["無", "突擊", "堅守", "迂迴", "補給"]
## Specialty each plan matches (NONE matches nothing).
const MATCHES: Dictionary[Plan, General.Specialty] = {
	Plan.ASSAULT: General.Specialty.ARMOR,
	Plan.HOLD: General.Specialty.GUERRILLA,
	Plan.FLANK: General.Specialty.RECON,
	Plan.SUPPLY: General.Specialty.LOGISTICS,
}


static func matches(plan: Plan, specialty: General.Specialty) -> bool:
	return MATCHES.has(plan) and MATCHES[plan] == specialty


## Effects of `plan` for a group led by a general of `specialty`.
static func effects(plan: Plan, specialty: General.Specialty) -> Array[GeneralEffect]:
	var up: float = 1.0 + (GeneralRules.PLAN_SPECIALTY_BONUS if matches(plan, specialty) else 0.0)
	match plan:
		Plan.ASSAULT:
			return [GeneralEffect.make(UnitMods.Stat.SPEED, GeneralRules.PLAN_ASSAULT_SPEED * up),
				GeneralEffect.make(UnitMods.Stat.DAMAGE_VS_STRUCTURE, GeneralRules.PLAN_ASSAULT_VS_STRUCTURE * up)]
		Plan.HOLD:
			return [GeneralEffect.make(UnitMods.Stat.DAMAGE_TAKEN, GeneralRules.PLAN_HOLD_DAMAGE_TAKEN * up),
				GeneralEffect.make(UnitMods.Stat.SPEED, GeneralRules.PLAN_HOLD_SPEED)]
		Plan.FLANK:
			return [GeneralEffect.make(UnitMods.Stat.VISION, GeneralRules.PLAN_FLANK_VISION * up),
				GeneralEffect.make(UnitMods.Stat.FIREPOWER, GeneralRules.PLAN_FLANK_FIREPOWER)]
		Plan.SUPPLY:
			return [GeneralEffect.make(UnitMods.Stat.SUPPLY_RANGE, GeneralRules.PLAN_SUPPLY_RANGE * up),
				GeneralEffect.make(UnitMods.Stat.SPEED, GeneralRules.PLAN_SUPPLY_SPEED)]
	return []
