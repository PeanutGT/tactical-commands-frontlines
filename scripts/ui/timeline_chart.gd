class_name TimelineChart
extends Control
## One number of both sides over the match (BattleTimeline.Metric), for the
## results screen, with marks for points taken, big battles and objects
## destroyed (ResultSummary.Mark). Under the pointer it reads out the time,
## both values and the marks there. Draws only.

const LEFT: float = 52.0
const RIGHT: float = 14.0
const TOP: float = 26.0
const BOTTOM: float = 26.0
const GRID: int = 4
## Steps the time axis may use, in minutes.
const TIME_STEPS: Array[int] = [1, 2, 5, 10, 15, 30, 60]
const TIME_LABELS: int = 8
const MARK_PX: float = 14.0
const MARK_NEAR: float = 8.0

var summary: ResultSummary
var metric: BattleTimeline.Metric = BattleTimeline.Metric.ARMY
## Per ResultSummary.MarkKind.
var shown: Array[bool] = [true, true, true]
var _pointer: float = -1.0


func _init() -> void:
	mouse_exited.connect(func() -> void:
		_pointer = -1.0
		queue_redraw())


func show_summary(s: ResultSummary) -> void:
	summary = s
	queue_redraw()


func show_metric(m: BattleTimeline.Metric) -> void:
	metric = m
	queue_redraw()


func show_marks(kind: ResultSummary.MarkKind, on: bool) -> void:
	shown[kind] = on
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer = (event as InputEventMouseMotion).position.x
		queue_redraw()


## Top of the scale: the highest value rounded up to 1, 2, 4 or 5 × 10^n per
## grid line; fixed for shares and morale.
func top_value() -> float:
	if metric == BattleTimeline.Metric.SHARE:
		return 100.0
	if metric == BattleTimeline.Metric.MORALE:
		return BattleRules.MORALE_START
	var most: float = 0.0
	for side: int in 2:
		for v: float in summary.timeline.series(metric, side):
			most = maxf(most, v)
	var step: float = maxf(1.0, most / GRID)
	var unit: float = pow(10.0, floorf(log(step) / log(10.0)))
	for m: float in [1.0, 2.0, 4.0, 5.0, 10.0]:
		if m * unit >= step - 0.0001:
			return m * unit * GRID
	return most


func point(tick: float, value: float) -> Vector2:
	var a: Rect2 = _plot()
	return Vector2(a.position.x + a.size.x * clampf(tick / maxf(1.0, summary.end_tick), 0.0, 1.0),
		a.end.y - a.size.y * clampf(value / top_value(), 0.0, 1.0))


func _plot() -> Rect2:
	return Rect2(LEFT, TOP, size.x - LEFT - RIGHT, size.y - TOP - BOTTOM)


func _draw() -> void:
	if summary == null or summary.timeline.size() == 0:
		return
	var a: Rect2 = _plot()
	var top: float = top_value()
	for i: int in GRID + 1:
		var v: float = top * i / GRID
		var y: float = point(0.0, v).y
		draw_line(Vector2(a.position.x, y), Vector2(a.end.x, y), UiTheme.EDGE, 1.0)
		draw_string(UiTheme.text_font(), Vector2(0.0, y + 5.0), str(roundi(v)) + ("%" if metric == BattleTimeline.Metric.SHARE else ""), HORIZONTAL_ALIGNMENT_RIGHT, LEFT - 8.0, 13, UiTheme.TEXT_DIM)
	_time_axis(a)
	if metric == BattleTimeline.Metric.SHARE and summary.goals & (1 << VictoryScore.Goal.FRONT) != 0:
		var line: float = point(0.0, BattleRules.WIN_SHARE * 100.0).y
		draw_dashed_line(Vector2(a.position.x, line), Vector2(a.end.x, line), UiTheme.UNKNOWN, 1.0, 6.0)
	for side: int in [1, 0]:
		_line(side)
	for m: ResultSummary.Mark in summary.marks:
		if shown[m.kind]:
			draw_mark(self, m.kind, mark_at(m), MARK_PX, UiTheme.side_color(m.side))
	if _pointer >= a.position.x and _pointer <= a.end.x:
		_readout(a)


## Marks sit just over the line of the side they were good for.
func mark_at(m: ResultSummary.Mark) -> Vector2:
	var i: int = sample_at(m.tick)
	return point(m.tick, summary.timeline.series(metric, m.side)[i]) - Vector2(0.0, MARK_PX)


## Index of the last sample at or before `tick`.
func sample_at(tick: float) -> int:
	return maxi(0, summary.timeline.ticks.bsearch(int(tick), false) - 1)


func _line(side: int) -> void:
	var t: BattleTimeline = summary.timeline
	var s: PackedFloat32Array = t.series(metric, side)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in s.size():
		pts.append(point(t.ticks[i], s[i]))
	if pts.size() >= 2:
		draw_polyline(pts, UiTheme.side_color(side), 2.5, true)


func _time_axis(a: Rect2) -> void:
	var minutes: float = summary.end_tick / (60.0 * Simulation.TICK_RATE)
	var step: int = TIME_STEPS[-1]
	for s: int in TIME_STEPS:
		if minutes / s <= TIME_LABELS:
			step = s
			break
	for m: int in range(0, floori(minutes) + 1, step):
		var x: float = point(m * 60.0 * Simulation.TICK_RATE, 0.0).x
		draw_string(UiTheme.text_font(), Vector2(x - 30.0, a.end.y + 18.0), "%d:00" % m, HORIZONTAL_ALIGNMENT_CENTER, 60.0, 13, UiTheme.TEXT_DIM)


func _readout(a: Rect2) -> void:
	var tick: float = (_pointer - a.position.x) / a.size.x * summary.end_tick
	var i: int = sample_at(tick)
	draw_line(Vector2(_pointer, a.position.y), Vector2(_pointer, a.end.y), UiTheme.TEXT_DIM, 1.0)
	var lines: Array[Array] = [[BattleText.clock(tick / Simulation.TICK_RATE), UiTheme.TEXT]]
	for side: int in 2:
		lines.append(["%s　%d" % [SideNames.of(side), roundi(summary.timeline.series(metric, side)[i])], UiTheme.side_color(side)])
	for m: ResultSummary.Mark in summary.marks:
		if shown[m.kind] and absf(point(m.tick, 0.0).x - _pointer) <= MARK_NEAR:
			lines.append([m.text, UiTheme.side_color(m.side)])
	var w: float = 0.0
	for l: Array in lines:
		w = maxf(w, UiTheme.text_font().get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
	var box: Rect2 = Rect2(_pointer + 10.0, a.position.y, w + 16.0, lines.size() * 19.0 + 8.0)
	if box.end.x > size.x:
		box.position.x = _pointer - 10.0 - box.size.x
	draw_style_box(UiTheme.panel(Color(UiTheme.GRAPHITE, 0.97), UiTheme.EDGE, 1), box)
	for k: int in lines.size():
		draw_string(UiTheme.text_font(), box.position + Vector2(8.0, 18.0 + k * 19.0), lines[k][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, lines[k][1])


## The sign of a kind of mark, `h` pixels high centred on `c`.
static func draw_mark(on: CanvasItem, kind: ResultSummary.MarkKind, c: Vector2, h: float, col: Color) -> void:
	var r: float = h * 0.42
	match kind:
		ResultSummary.MarkKind.POINT:
			BattlePanel.draw_flag(on, c, h, col)
		ResultSummary.MarkKind.BATTLE:
			# Two swords: thin blades, a guard across each near the hilt.
			for s: float in [-1.0, 1.0]:
				on.draw_line(c + Vector2(-s * r, r), c + Vector2(s * r, -r), col, 1.6, true)
				var hilt: Vector2 = c + Vector2(-s * r * 0.55, r * 0.55)
				on.draw_line(hilt + Vector2(-s, -1.0) * r * 0.4, hilt + Vector2(s, 1.0) * r * 0.4, col, 1.6, true)
		ResultSummary.MarkKind.OBJECT:
			on.draw_line(c - Vector2(r, r), c + Vector2(r, r), col, 3.5, true)
			on.draw_line(c + Vector2(-r, r), c + Vector2(r, -r), col, 3.5, true)
