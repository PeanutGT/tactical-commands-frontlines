class_name CommandSkill
extends RefCounted
## A general's command skill (指揮技, section 5), used with
## SimCommand.general_skill (GeneralSkills). `effects` hold what it does to
## the group while it runs, where that is a plain stat change.

var id: StringName = &""
var display_name: String = ""
var text: String = ""
var cooldown_sec: float = 0.0
## 0 for a one-off effect.
var duration_sec: float = 0.0
var effects: Array[GeneralEffect] = []
