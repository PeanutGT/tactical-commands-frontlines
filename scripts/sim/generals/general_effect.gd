class_name GeneralEffect
extends RefCounted
## One stat change from a general's passive, trait, command skill or a
## formation bonus: `amount` is a fraction (0.10 = +10%) or, for flat stats,
## an amount (UnitMods).

## Which units of the group it touches.
enum Scope { ALL, ARMOR }

var stat: UnitMods.Stat = UnitMods.Stat.SPEED
var amount: float = 0.0
var scope: Scope = Scope.ALL


static func make(p_stat: UnitMods.Stat, p_amount: float, p_scope: Scope = Scope.ALL) -> GeneralEffect:
	var e: GeneralEffect = GeneralEffect.new()
	e.stat = p_stat
	e.amount = p_amount
	e.scope = p_scope
	return e


func applies_to(type: UnitType) -> bool:
	return scope == Scope.ALL or type.kind == UnitType.Kind.ARMOR


func apply(mods: UnitMods, type: UnitType) -> void:
	if applies_to(type):
		mods.add(stat, amount)
