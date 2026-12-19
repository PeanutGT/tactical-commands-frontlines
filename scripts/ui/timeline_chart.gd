class_name TimelineChart
extends Control
## The battle index over the match for the results screen: the total as a
## thick line, the four parts as thin ones, the ±WIN_INDEX lines, the
## moment the shields dropped and a tick for each key event. Reads a
## BattleTimeline; draws only.

const TOTAL_COLOR: Color = UiTheme.TEXT
## One per BattleIndex.Part.
const PART_COLORS: Array[Color] = [Color("7fc8a9"), Color("e8a05c"), Color("8aa9e8"), Color("d6c35a")]
const PAD: float = 8.0
const LEGEND_H: float = 20.0
## Room under the plot for the time labels.
const AXIS_H: float = 16.0
## Time labels along the bottom, at most.
const TIME_LABELS: int = 6

var timeline: BattleTimeline = BattleTimeline.new()
var start_tick: int = 0
var end_tick: int = 1
var decisive_tick: int = -1
var event_ticks: PackedInt32Array = PackedInt32Array()


func show_summary(s: ResultSummary) -> void:
	timeline = s.timeline
	start_tick = s.deploy_tick
	end_tick = maxi(s.end_tick, start_tick + 1)
	decisive_tick = s.decisive_tick
	event_ticks = s.event_ticks
	queue_redraw()


## Where (tick, value) sits in the chart, value −100..+100 bottom to top.
func point(tick: int, value: float) -> Vector2:
	var area: Rect2 = _plot()
	var x: float = area.position.x + area.size.x * clampf(float(tick - start_tick) / float(end_tick - start_tick), 0.0, 1.0)
	var y: float = area.position.y + area.size.y * (0.5 - value / (2.0 * BattleRules.MAX_INDEX))
	return Vector2(x, y)


func _plot() -> Rect2:
	return Rect2(Vector2(PAD, PAD + LEGEND_H), size - Vector2(2.0 * PAD, 2.0 * PAD + LEGEND_H + AXIS_H))


func _draw() -> void:
	var area: Rect2 = _plot()
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.GRAPHITE_LIGHT)
	draw_line(point(start_tick, 0.0), point(end_tick, 0.0), UiTheme.EDGE, 1.0)
	for v: float in [BattleRules.WIN_INDEX, -BattleRules.WIN_INDEX]:
		draw_dashed_line(point(start_tick, v), point(end_tick, v), UiTheme.FRIEND if v > 0.0 else UiTheme.HOSTILE, 1.0, 6.0)
	if decisive_tick >= start_tick:
		draw_line(Vector2(point(decisive_tick, 0.0).x, area.position.y), Vector2(point(decisive_tick, 0.0).x, area.end.y), UiTheme.UNKNOWN, 1.0)
	for t: int in event_ticks:
		var x: float = point(t, 0.0).x
		draw_line(Vector2(x, area.end.y - 6.0), Vector2(x, area.end.y), UiTheme.TEXT_DIM, 2.0)
	if timeline.size() > 0:
		for i: int in timeline.parts.size():
			_polyline(timeline.parts[i], PART_COLORS[i], 1.5)
		_polyline(timeline.totals, TOTAL_COLOR, 3.0)
	_legend()
	_time_axis(area)


## Match clock under the plot: start, end and even steps between.
func _time_axis(area: Rect2) -> void:
	var font: Font = get_theme_default_font()
	var fs: int = 12
	for i: int in TIME_LABELS:
		var t: int = start_tick + (end_tick - start_tick) * i / (TIME_LABELS - 1)
		var text: String = BattleText.clock(float(t) / Simulation.TICK_RATE)
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x: float = clampf(point(t, 0.0).x - w / 2.0, area.position.x, area.end.x - w)
		draw_string(font, Vector2(x, area.end.y + AXIS_H - 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)


func _polyline(values: PackedFloat32Array, color: Color, width: float) -> void:
	if values.size() < 2:
		if values.size() == 1:
			draw_circle(point(timeline.ticks[0], values[0]), width, color)
		return
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in values.size():
		pts.append(point(timeline.ticks[i], values[i]))
	draw_polyline(pts, color, width, true)


func _legend() -> void:
	var font: Font = get_theme_default_font()
	var fs: int = 13
	var x: float = PAD
	var labels: Array[String] = ["總分"]
	labels.append_array(ResultText.PART_FULL_NAMES)
	labels.append("±%d" % roundi(BattleRules.WIN_INDEX))
	for i: int in labels.size():
		var c: Color = TOTAL_COLOR if i == 0 else (PART_COLORS[i - 1] if i <= PART_COLORS.size() else UiTheme.TEXT_DIM)
		draw_rect(Rect2(x, PAD + 5.0, 12.0, 4.0), c)
		x += 16.0
		draw_string(font, Vector2(x, PAD + 12.0), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)
		x += font.get_string_size(labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 14.0
	draw_string(font, Vector2(size.x - PAD - 140.0, PAD + 12.0), "黃線：總部護盾解除", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT_DIM)
