class_name ViewToggles
extends HBoxContainer
## The two advanced options (ViewOptions) as small buttons in the corner of a
## unit's panel: aiming lines and the ways of its rounds.

const CELL: float = 24.0
const WIDTH: float = CELL * 2.0 + 4.0
const TIPS: Array[String] = ["瞄準線：每把武器正在瞄準誰", "彈道：子彈和砲彈飛過的路線"]


class Toggle:
	extends Button
	var option: ViewOptions.Option

	func _draw() -> void:
		var on: bool = ViewOptions.is_on(option)
		var col: Color = UiTheme.UNKNOWN if on else UiTheme.TEXT_DIM
		var mid: Vector2 = size * 0.5
		draw_rect(Rect2(Vector2.ZERO, size), Color(UiTheme.UNKNOWN, 0.16) if on else UiTheme.GRAPHITE_LIGHT)
		draw_rect(Rect2(Vector2.ZERO, size), col if on else UiTheme.EDGE, false, 1.0)
		if option == ViewOptions.Option.AIM:
			draw_dashed_line(mid + Vector2(-8, 6), mid + Vector2(2, -1), col, 1.5, 3.0)
			draw_arc(mid + Vector2(5, -3), 3.5, 0.0, TAU, 14, col, 1.5, true)
		else:
			draw_arc(mid + Vector2(0, 6), 8.0, -PI, -PI * 0.12, 14, col, 1.5, true)
			draw_circle(mid + Vector2(7.5, 3), 2.2, col)


func _init() -> void:
	add_theme_constant_override("separation", 4)
	for o: int in ViewOptions.KEYS.size():
		var b: Toggle = Toggle.new()
		b.option = o as ViewOptions.Option
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(CELL, CELL)
		b.tooltip_text = TIPS[o]
		b.pressed.connect(func() -> void:
			ViewOptions.set_on(b.option, not ViewOptions.is_on(b.option)))
		add_child(b)


func _process(_delta: float) -> void:
	for b: Node in get_children():
		(b as Toggle).queue_redraw()
