class_name ResultTotals
extends Control
## Results: each total as one bar split between the sides by their share of
## it, a star by the better one.

const ROW_H: float = 48.0
const NUMBER_W: float = 130.0
const BAR_H: float = 12.0

var totals: Array[ResultSummary.Total] = []


func show_totals(p_totals: Array[ResultSummary.Total]) -> void:
	totals = p_totals
	custom_minimum_size.y = ROW_H * totals.size()
	queue_redraw()


func _draw() -> void:
	var w: float = size.x - 2.0 * NUMBER_W
	for i: int in totals.size():
		var t: ResultSummary.Total = totals[i]
		var y: float = i * ROW_H
		var sum: float = t.values[0] + t.values[1]
		var split: float = w * (t.values[0] / sum if sum > 0.0 else 0.5)
		var faint: float = 1.0 if sum > 0.0 else 0.25
		draw_rect(Rect2(NUMBER_W, y + 8.0, maxf(0.0, split - 2.0), BAR_H), Color(UiTheme.FRIEND, faint))
		draw_rect(Rect2(NUMBER_W + split + 2.0, y + 8.0, maxf(0.0, w - split - 2.0), BAR_H), Color(UiTheme.HOSTILE, faint))
		draw_string(UiTheme.text_font(), Vector2(0.0, y + 37.0), t.name, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, UiTheme.TEXT_DIM.lightened(0.2))
		for side: int in 2:
			var text: String = "%d%%" % floori(t.values[side] + 0.1) if t.percent else str(roundi(t.values[side]))
			var x: float = 0.0 if side == 0 else size.x - NUMBER_W + 12.0
			draw_string(UiTheme.stencil(800), Vector2(x, y + 23.0), text, HORIZONTAL_ALIGNMENT_RIGHT if side == 0 else HORIZONTAL_ALIGNMENT_LEFT, NUMBER_W - 12.0, 24, UiTheme.side_color(side))
			if t.better() == side:
				var tw: float = UiTheme.stencil(800).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
				_star(Vector2(NUMBER_W - 12.0 - tw - 14.0 if side == 0 else x + tw + 14.0, y + 15.0), 7.0)


func _star(c: Vector2, r: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for k: int in 10:
		pts.append(c + Vector2.UP.rotated(TAU * k / 10.0) * (r if k % 2 == 0 else r * 0.42))
	draw_colored_polygon(pts, UiTheme.UNKNOWN)
