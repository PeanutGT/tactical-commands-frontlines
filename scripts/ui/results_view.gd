class_name ResultsView
extends VBoxContainer
## The body of the results screen in three pages: 總覽 (totals side by side
## and each group's record), 戰損 (LossTable) and 曲線 (TimelineChart with a
## number to pick and marks to switch). Built in code from a ResultSummary.

## A tab, the number picked or a mark switched, for the click sound.
signal button_pressed

enum Page { TOTALS, LOSSES, CHART }

const PAGE_NAMES: Array[String] = ["總覽", "戰損", "曲線"]
const PAGE_H: float = 440.0
const GROUP_HEADERS: Array[String] = ["群組", "擊毀", "損失", "控制", "補給斷"]
const METRIC_NAMES: Dictionary[BattleTimeline.Metric, String] = {
	BattleTimeline.Metric.SHARE: "據點占比", BattleTimeline.Metric.MORALE: "士氣",
	BattleTimeline.Metric.ARMY: "兵力價值", BattleTimeline.Metric.LOST: "累計損失",
	BattleTimeline.Metric.SPENT: "花費補給",
}
const MARK_NAMES: Array[String] = ["佔點", "大戰", "設施被毀"]

var totals: ResultTotals = ResultTotals.new()
var losses: LossTable = LossTable.new()
var chart: TimelineChart = TimelineChart.new()
var tabs: Array[Button] = []
var _title: Label
var _reason: Label
var _pages: Array[Control] = []
var _groups: GridContainer
var _metric: OptionButton
var _metrics: Array[BattleTimeline.Metric] = []


func _init() -> void:
	add_theme_constant_override("separation", 14)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	add_child(head)
	_title = _label(head, "", 40, UiTheme.TEXT)
	_title.add_theme_font_override("font", UiTheme.stencil(800))
	_reason = _label(head, "", 18, UiTheme.TEXT_DIM.lightened(0.2))
	_reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reason.mouse_filter = Control.MOUSE_FILTER_PASS
	var strip: HBoxContainer = HBoxContainer.new()
	strip.add_theme_constant_override("separation", 0)
	strip.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(strip)
	var group: ButtonGroup = ButtonGroup.new()
	for p: int in Page.size():
		tabs.append(_tab(strip, PAGE_NAMES[p], group))
		tabs[p].pressed.connect(func() -> void:
			button_pressed.emit()
			show_page(p))
	_build_totals()
	_build_losses()
	_build_chart()


func show_result(title: String, colour: Color, s: ResultSummary) -> void:
	_title.text = title
	_title.add_theme_color_override("font_color", colour)
	_reason.text = "%s　%s" % [s.reason, BattleText.clock(floorf(float(s.end_tick) / Simulation.TICK_RATE))]
	_reason.tooltip_text = s.world
	totals.show_totals(s.totals)
	_show_groups(s)
	losses.show_rows(s.losses)
	chart.show_summary(s)
	_metrics = [BattleTimeline.Metric.SHARE, BattleTimeline.Metric.ARMY, BattleTimeline.Metric.LOST, BattleTimeline.Metric.SPENT]
	if s.goals & (1 << VictoryScore.Goal.MORALE) != 0:
		# First, unless the points decide too.
		_metrics.insert(1 if s.goals & (1 << VictoryScore.Goal.FRONT) != 0 else 0, BattleTimeline.Metric.MORALE)
	_metric.clear()
	for m: BattleTimeline.Metric in _metrics:
		_metric.add_item(METRIC_NAMES[m])
	pick_metric(0)
	show_page(Page.TOTALS)


func show_page(p: Page) -> void:
	for i: int in _pages.size():
		_pages[i].visible = i == p
		tabs[i].set_pressed_no_signal(i == p)


## The `i`-th number of the list.
func pick_metric(i: int) -> void:
	_metric.select(i)
	chart.show_metric(_metrics[i])


## Group rows listed (headers not counted).
func group_rows() -> int:
	return _groups.get_child_count() / _groups.columns - 1


func _build_totals() -> void:
	var box: VBoxContainer = _page()
	box.add_child(totals)
	_groups = GridContainer.new()
	_groups.columns = GROUP_HEADERS.size()
	_groups.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_groups.add_theme_constant_override("h_separation", 44)
	_groups.add_theme_constant_override("v_separation", 2)
	box.add_child(_groups)


func _build_losses() -> void:
	losses.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page().add_child(losses)


func _build_chart() -> void:
	var box: VBoxContainer = VBoxContainer.new()
	box.custom_minimum_size.y = PAGE_H
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_pages.append(box)
	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 18)
	box.add_child(bar)
	_metric = OptionButton.new()
	_metric.custom_minimum_size = Vector2(150, 34)
	_metric.item_selected.connect(func(i: int) -> void:
		button_pressed.emit()
		pick_metric(i))
	bar.add_child(_metric)
	var gap: Control = Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(gap)
	for kind: int in MARK_NAMES.size():
		var sign: Control = Control.new()
		sign.custom_minimum_size = Vector2(18, 34)
		sign.draw.connect(func() -> void: TimelineChart.draw_mark(sign, kind as ResultSummary.MarkKind, sign.size * 0.5, 15.0, UiTheme.TEXT))
		var on: CheckBox = CheckBox.new()
		on.text = MARK_NAMES[kind]
		on.button_pressed = true
		on.focus_mode = Control.FOCUS_NONE
		on.toggled.connect(func(yes: bool) -> void:
			button_pressed.emit()
			chart.show_marks(kind as ResultSummary.MarkKind, yes))
		bar.add_child(sign)
		bar.add_child(on)
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(chart)


## A page that scrolls when it is longer than PAGE_H.
func _page() -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size.y = PAGE_H
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_pages.append(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	return box


func _show_groups(s: ResultSummary) -> void:
	for c: Node in _groups.get_children():
		_groups.remove_child(c)
		c.queue_free()
	for h: String in GROUP_HEADERS:
		_label(_groups, h, 13, UiTheme.TEXT_DIM)
	for k: int in s.group_rows.size():
		for i: int in s.group_rows[k].size():
			_label(_groups, str(s.group_rows[k][i]), 14, UiTheme.side_color(s.group_sides[k]) if i == 0 else UiTheme.TEXT)
	_groups.visible = not s.group_rows.is_empty()


static func _tab(parent: Control, text: String, group: ButtonGroup) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = group
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(92, 38)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var on: bool = state.ends_with("pressed")
		var box: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE_LIGHT if state.begins_with("hover") else Color.TRANSPARENT, UiTheme.UNKNOWN if on else UiTheme.EDGE)
		box.border_width_bottom = 3
		b.add_theme_stylebox_override(state, box)
	parent.add_child(b)
	return b


static func _label(parent: Control, text: String, px: int, colour: Color) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", colour)
	parent.add_child(l)
	return l
