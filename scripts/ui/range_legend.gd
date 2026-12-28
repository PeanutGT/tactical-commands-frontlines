class_name RangeLegend
extends PanelContainer
## What the colours and lines of the L overlay mean (supply range and the
## border of the own control zone), shown while the overlay is on.

const ZONE_LINE: Color = Color.WHITE
const ROWS: Array[String] = ["補給內", "補給外：組織度不恢復、火力 -20%", "白線＝控制區邊界，線內可以建造"]


## A sample of one row: a tinted square, or the border line.
class Swatch extends Control:
	var row: int = 0

	func _draw() -> void:
		var mid: float = size.y * 0.5
		match row:
			0:
				draw_rect(Rect2(2.0, mid - 6.0, 20.0, 12.0), Color(0.25, 0.55, 1.0, 0.8))
			1:
				draw_rect(Rect2(2.0, mid - 6.0, 20.0, 12.0), Color(0.95, 0.25, 0.15, 0.6))
			_:
				draw_line(Vector2(0.0, mid), Vector2(24.0, mid), Color(0.0, 0.0, 0.0), 6.0)
				draw_line(Vector2(0.0, mid), Vector2(24.0, mid), ZONE_LINE, 3.0)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: HBoxContainer = HBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	for i: int in ROWS.size():
		var line: HBoxContainer = HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var s: Swatch = Swatch.new()
		s.row = i
		s.custom_minimum_size = Vector2(24.0, 18.0)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(s)
		var text: Label = Label.new()
		text.text = ROWS[i]
		text.add_theme_font_size_override("font_size", 14)
		line.add_child(text)
		box.add_child(line)
