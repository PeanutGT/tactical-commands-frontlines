class_name GeneralTrait
extends RefCounted
## One of a general's two fixed traits (generals_roster.md): an upside or a
## trade-off. Hidden from the general's name.

enum Kind { UPSIDE, TRADE_OFF }

var id: StringName = &""
var display_name: String = ""
var kind: Kind = Kind.UPSIDE
var text: String = ""
## Empty for a trait with nothing to compute (例：無自衛加成).
var effects: Array[GeneralEffect] = []
