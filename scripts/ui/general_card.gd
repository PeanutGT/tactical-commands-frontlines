class_name GeneralCard
extends Button
## One general's card in the bottom bar (HOI4-style army card): the general's
## number, name and specialty, the order and plan, and two bars along the
## bottom: weight against the group's cap, and the members' strength.
## Right-click asks for the selected units to be put under this general.

## Right mouse button on the card.
signal assign_requested

const BAR_H: float = 4.0
const SPECIALTY_COLORS: Array[Color] = [Color("d8b040"), Color("7fc070"), Color("70a8e0"), Color("c890e0")]

## 0..1 of the cap used, and 0..1 of the members' full strength.
var weight_share: float = 0.0
var strength_share: float = 0.0
var specialty: int = 0


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		assign_requested.emit()
		accept_event()


func set_bars(weight: float, strength: float) -> void:
	if is_equal_approx(weight, weight_share) and is_equal_approx(strength, strength_share):
		return
	weight_share = weight
	strength_share = strength
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	draw_rect(Rect2(0.0, 0.0, 4.0, size.y), SPECIALTY_COLORS[clampi(specialty, 0, SPECIALTY_COLORS.size() - 1)])
	var y: float = size.y - BAR_H * 2.0 - 4.0
	draw_rect(Rect2(8.0, y, w - 14.0, BAR_H), Color(UiTheme.TEXT_DIM, 0.25))
	draw_rect(Rect2(8.0, y, (w - 14.0) * clampf(weight_share, 0.0, 1.0), BAR_H), UiTheme.FRIEND)
	y += BAR_H + 2.0
	draw_rect(Rect2(8.0, y, w - 14.0, BAR_H), Color(UiTheme.TEXT_DIM, 0.25))
	draw_rect(Rect2(8.0, y, (w - 14.0) * clampf(strength_share, 0.0, 1.0), BAR_H), UiTheme.GOOD)
