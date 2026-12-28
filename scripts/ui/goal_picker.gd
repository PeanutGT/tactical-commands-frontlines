class_name GoalPicker
extends HBoxContainer
## The ways to win (VictoryScore.Goal) as check boxes, any number of them but
## at least one: the last one ticked stays ticked. Built in code.

## The user changed what is ticked.
signal changed(goals: int)

var goals: int = VictoryScore.DEFAULT_GOALS
var boxes: Array[CheckBox] = []


func _init() -> void:
	add_theme_constant_override("separation", 6)
	for g: int in BattleText.GOAL_NAMES.size():
		var b: CheckBox = CheckBox.new()
		b.text = BattleText.GOAL_NAMES[g]
		b.custom_minimum_size.y = 40.0
		b.toggled.connect(func(on: bool) -> void: _on_toggled(g, on))
		add_child(b)
		boxes.append(b)
	show_goals(goals)


## Ticks `p_goals` without telling anyone.
func show_goals(p_goals: int) -> void:
	goals = VictoryScore.valid_goals(p_goals)
	for g: int in boxes.size():
		boxes[g].set_pressed_no_signal(goals & (1 << g) != 0)
		boxes[g].tooltip_text = BattleText.GOAL_HINTS[g] + ("\n至少要選一項" if goals == 1 << g else "")


func _on_toggled(g: int, on: bool) -> void:
	var now: int = goals | (1 << g) if on else goals & ~(1 << g)
	var differs: bool = now != 0
	show_goals(now if differs else goals)
	if differs:
		changed.emit(goals)
