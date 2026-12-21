class_name UnitMods
extends RefCounted
## Bonuses on one unit from its general and its group's formation
## (docs/core_redesign.md sections 5 and 6). Percentages of the same stat add
## up (+10% and +15% make +25%) and turn into one multiplier; WEIGHT and
## CARD_COST are flat amounts. A unit in the idle slot has none.
##
## Applied by the simulation: SPEED, FIREPOWER, DAMAGE_VS_INFANTRY,
## DAMAGE_VS_ROUTING, DAMAGE_TAKEN, DAMAGE_TAKEN_OPEN, VISION, VISION_STILL,
## VISION_FOREST, SPOTTED_IN_COVER, ORG_REGEN, RANGE, ACCURACY, WORKS_SPEED,
## TRENCH_WIRE_SPEED, REPAIR_SPEED, SUPPLY_RANGE, DAMAGE_VS_STRUCTURE, WEIGHT,
## MAX_HP and MAX_ORG (SimUnit.max_hp), CASUALTY_LOSS (Battle.loss_value),
## ARTILLERY_CARD (Support.artillery_mult), CARD_COST (deploy orders),
## SKILL_COOLDOWN and DECRYPT_SELF_VISION (command skills).

enum Stat {
	SPEED,
	## Damage and suppression of the unit's shots.
	FIREPOWER,
	DAMAGE_VS_INFANTRY,
	## Damage against routing enemies.
	DAMAGE_VS_ROUTING,
	DAMAGE_TAKEN,
	## Damage taken in the open: not in forest, next to a building or on field works.
	DAMAGE_TAKEN_OPEN,
	VISION,
	## Sight while not moving.
	VISION_STILL,
	## Sight while standing in forest (no night yet).
	VISION_FOREST,
	## How close enemies must be to pick the unit out in forest or on field works.
	SPOTTED_IN_COVER,
	ORG_REGEN,
	MAX_ORG,
	MAX_HP,
	RANGE,
	## Hit chance of direct shots (capped at 100%).
	ACCURACY,
	## Building any field works.
	WORKS_SPEED,
	## Digging trenches and laying wire, on top of WORKS_SPEED.
	TRENCH_WIRE_SPEED,
	## Repairing (rebuilding) bridges.
	REPAIR_SPEED,
	SUPPLY_RANGE,
	## Share of the group's losses the battle index counts.
	CASUALTY_LOSS,
	## Cooldown of the general's command skill.
	SKILL_COOLDOWN,
	## Effect of artillery cards (needs a recon unit's sight).
	ARTILLERY_CARD,
	## Own sight while the decrypt skill runs.
	DECRYPT_SELF_VISION,
	## Flat: deployment weight added to each unit in the group.
	WEIGHT,
	## Flat: supply added to each card played into the group.
	CARD_COST,
	## Damage against buildings (the HQ).
	DAMAGE_VS_STRUCTURE,
}

const STAT_COUNT: int = 26
## Flat stats are amounts, every other stat is a fraction (+0.10 = +10%).
const FLAT: Array[Stat] = [Stat.WEIGHT, Stat.CARD_COST]
## A stack of maluses never takes a stat below this multiplier.
const MIN_MULT: float = 0.1
## Names used by data/generals.json, in Stat order.
const NAMES: Array[String] = [
	"speed", "firepower", "damage_vs_infantry", "damage_vs_routing", "damage_taken", "damage_taken_open",
	"vision", "vision_still", "vision_forest", "spotted_in_cover", "org_regen", "max_org", "max_hp", "range",
	"accuracy", "works_speed", "trench_wire_speed", "repair_speed", "supply_range", "casualty_loss",
	"skill_cooldown", "artillery_card", "decrypt_self_vision", "weight", "card_cost", "damage_vs_structure",
]

var _sum: PackedFloat64Array = PackedFloat64Array()


func _init() -> void:
	_sum.resize(STAT_COUNT)


## Stat for a data-file name, or -1.
static func stat_named(stat_name: String) -> int:
	return NAMES.find(stat_name)


func add(stat: Stat, amount: float) -> void:
	_sum[stat] += amount


## Sum of everything added to `stat` (a fraction, or an amount for flat stats).
func total(stat: Stat) -> float:
	return _sum[stat]


## Multiplier for a percentage stat: 1 + the sum, never below MIN_MULT.
func mult(stat: Stat) -> float:
	return maxf(MIN_MULT, 1.0 + _sum[stat])


func flat(stat: Stat) -> int:
	return roundi(_sum[stat])


## A copy with every percentage stat `f` times as strong (flat stats kept);
## 通訊站 (FieldObject.COMM_BOOST) uses it.
func scaled(f: float) -> UnitMods:
	var m: UnitMods = UnitMods.new()
	for i: int in STAT_COUNT:
		m._sum[i] = _sum[i] if FLAT.has(i) else _sum[i] * f
	return m


func is_empty() -> bool:
	for v: float in _sum:
		if v != 0.0:
			return false
	return true


func hash_parts() -> Array:
	return [_sum]
