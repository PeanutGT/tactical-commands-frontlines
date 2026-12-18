class_name UnitActions
extends GridContainer
## Buttons beside the selection readout (docs/core_redesign.md section 12:
## formations and engineer work on screen buttons, now that Z/X/C/V/B give
## generals' orders): stop, retreat, unload, line / wedge / column, the
## engineers' bridge or wire job and the four field works. Shown while
## something is selected. Changes nothing itself: action_pressed goes to
## SelectionController.do_action.

signal action_pressed(action: StringName)

## [action, label, tooltip]
const BUTTONS: Array[Array] = [
	[&"stop", "停止", "停下（K）"],
	[&"retreat", "撤退", "退回出兵區，退回一半費用（R）"],
	[&"unload", "下車", "運兵車上的步兵下車（U）"],
	[&"line", "橫排", "之後移動排成橫排（再按一次取消）"],
	[&"wedge", "三角", "之後移動排成三角（再按一次取消）"],
	[&"column", "縱列", "之後移動排成縱列（再按一次取消）"],
	[&"engineer", "炸橋", "工兵炸橋或修橋；橋外剪鐵絲網"],
	[&"trench", "戰壕", "工兵：左鍵拖線挖戰壕（T）"],
	[&"wire", "鐵絲網", "工兵：左鍵拖線拉鐵絲網（Y）"],
	[&"mg_nest", "機槍巢", "工兵：點一格築機槍巢（N）"],
	[&"obs_post", "觀測所", "工兵：點一格搭觀測所（O）"],
]


func _ready() -> void:
	columns = 4
	for b: Array in BUTTONS:
		var button: Button = Button.new()
		button.text = b[1]
		button.tooltip_text = b[2]
		button.theme_type_variation = &"SmallButton"
		button.focus_mode = Control.FOCUS_NONE
		var action: StringName = b[0]
		button.pressed.connect(func() -> void: action_pressed.emit(action))
		add_child(button)


func set_selection(count: int) -> void:
	visible = count > 0
