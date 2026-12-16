class_name FormationBonus
extends RefCounted
## Formation bonuses (編制加成, docs/core_redesign.md section 6): a group
## with the right mix of settled units gets about +10% for all its settled
## units. Each unit has one role, so a scout car is recon, not armour, and an
## engineer is not counted as infantry.

enum Kind { ASSAULT, DEFENSE, ARTILLERY }
enum Role { NONE, INFANTRY, ARMOR, ENGINEER, ARTILLERY, RECON }

const ROLE_COUNT: int = 6
const RECON_UNITS: Array[StringName] = [&"scout_car", &"sf_recon"]
const NAMES: Array[String] = ["突擊", "守備", "砲兵"]


static func role_of(type: UnitType) -> Role:
	if type.id == &"engineer":
		return Role.ENGINEER
	if type.structure or type.weapon == null:
		return Role.NONE
	if RECON_UNITS.has(type.id):
		return Role.RECON
	if type.weapon.indirect or UnitType.INDIRECT_FIRE.has(type.id):
		return Role.ARTILLERY
	match type.kind:
		UnitType.Kind.INFANTRY:
			return Role.INFANTRY
		UnitType.Kind.ARMOR:
			return Role.ARMOR
	return Role.NONE


## Bonuses a group with `counts` units per Role (ROLE_COUNT entries) earns.
static func active(counts: PackedInt32Array) -> Array[Kind]:
	var out: Array[Kind] = []
	if counts[Role.ARMOR] >= GeneralRules.ASSAULT_ARMOR and counts[Role.INFANTRY] >= GeneralRules.ASSAULT_INFANTRY:
		out.append(Kind.ASSAULT)
	if counts[Role.INFANTRY] >= GeneralRules.DEFENSE_INFANTRY and counts[Role.ENGINEER] >= GeneralRules.DEFENSE_ENGINEERS:
		out.append(Kind.DEFENSE)
	if counts[Role.ARTILLERY] >= GeneralRules.ARTILLERY_GUNS and counts[Role.RECON] >= GeneralRules.ARTILLERY_RECON:
		out.append(Kind.ARTILLERY)
	return out


## 突擊 speed; 守備 field works speed and damage taken −10%; 砲兵 range and hit chance.
static func effects(kind: Kind) -> Array[GeneralEffect]:
	var b: float = GeneralRules.FORMATION_BONUS
	match kind:
		Kind.ASSAULT:
			return [GeneralEffect.make(UnitMods.Stat.SPEED, b)]
		Kind.DEFENSE:
			return [GeneralEffect.make(UnitMods.Stat.WORKS_SPEED, b), GeneralEffect.make(UnitMods.Stat.DAMAGE_TAKEN, -b)]
		Kind.ARTILLERY:
			return [GeneralEffect.make(UnitMods.Stat.RANGE, b), GeneralEffect.make(UnitMods.Stat.ACCURACY, b)]
	return []
