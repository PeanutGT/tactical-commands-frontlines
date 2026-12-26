class_name General
extends RefCounted
## A land general (docs/core_redesign.md section 5, docs/generals_roster.md):
## specialty with its passive and command skill, two fixed traits, and the
## unit types of units his group usually has. Loaded by GeneralCatalog.

enum Specialty { ARMOR, GUERRILLA, LOGISTICS, RECON }

var id: StringName = &""
var display_name: String = ""
var specialty: Specialty = Specialty.ARMOR
var specialty_name: String = ""
var passive_text: String = ""
## Specialty passive, for the whole army.
var passive: Array[GeneralEffect] = []
var skill: CommandSkill
## Upside first, then the trade-off.
var traits: Array[GeneralTrait] = []
## Unit card ids his group usually has: what the AI sets up under him. Any
## type may join any group.
var units: Array[StringName] = []
## Answers of bonus() so far, by stat and unit type.
var _bonuses: Dictionary[Vector2i, float] = {}


## Passive and trait effects, in that order.
func effects() -> Array[GeneralEffect]:
	var out: Array[GeneralEffect] = passive.duplicate()
	for t: GeneralTrait in traits:
		out.append_array(t.effects)
	return out


## Adds the passive and traits to `mods` for a unit of `type`.
func apply(mods: UnitMods, type: UnitType) -> void:
	for e: GeneralEffect in effects():
		e.apply(mods, type)


## Total of `stat` from passive and traits for a unit of `type`. A general's
## effects never change in a match, so each answer is kept.
func bonus(stat: UnitMods.Stat, type: UnitType) -> float:
	var key: Vector2i = Vector2i(stat, type.get_instance_id())
	if not _bonuses.has(key):
		var m: UnitMods = UnitMods.new()
		apply(m, type)
		_bonuses[key] = m.total(stat)
	return _bonuses[key]


## Total of `stat` from passive and traits whatever unit it is on (for
## stats that are not about one unit, such as artillery cards).
func side_bonus(stat: UnitMods.Stat) -> float:
	var sum: float = 0.0
	for e: GeneralEffect in effects():
		if e.stat == stat:
			sum += e.amount
	return sum


## Command skill cooldown after the traits (朵拉・凡恩: −25%).
func skill_cooldown_sec() -> float:
	var m: UnitMods = UnitMods.new()
	for t: GeneralTrait in traits:
		for e: GeneralEffect in t.effects:
			m.add(e.stat, e.amount)
	return skill.cooldown_sec * m.mult(UnitMods.Stat.SKILL_COOLDOWN)


## Supply added to each deploy order and buff card.
func card_cost_delta() -> int:
	var m: UnitMods = UnitMods.new()
	for e: GeneralEffect in effects():
		m.add(e.stat, e.amount)
	return m.flat(UnitMods.Stat.CARD_COST)
