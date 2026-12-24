class_name UnitButton
extends Button
## A button naming a unit type, with the type's map symbol before its name.

const SYMBOL_H: float = 13.0

var unit_type: StringName = &""


static func make(id: StringName, label: String) -> UnitButton:
	var b: UnitButton = UnitButton.new()
	b.unit_type = id
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b


func _ready() -> void:
	for state: String in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		var from: String = "pressed" if state == "hover_pressed" else state
		var box: StyleBox = get_theme_stylebox(from).duplicate() as StyleBox
		box.content_margin_left = SYMBOL_H * UnitSymbol.RATIO + 13.0
		add_theme_stylebox_override(state, box)


func _draw() -> void:
	UnitSymbol.draw(self, Vector2(6.0 + SYMBOL_H * UnitSymbol.RATIO * 0.5, size.y * 0.5), SYMBOL_H, unit_type, GameMap.Side.PLAYER, 0.35 if disabled else 1.0)
