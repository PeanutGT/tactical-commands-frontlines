class_name MatchMenu
extends Control
## Full-screen menu over the match: the Esc / pause menu (resume, restart,
## back to the deck screen, quit) and, once the match is over, the results
## (docs/core_redesign.md section 9): why it ended, the world line, the
## battle index over time with its key events, each group's record, both
## sides' tallies (MatchStats), and rematch / menu / quit.
## Built in code; it only reads what the match left (ResultSummary).

signal resume_requested
signal rematch_requested
signal menu_requested
signal start_screen_requested
signal quit_requested
## Any of its buttons, for the click sound.
signal button_pressed

const WIDTH: float = 560.0
const RESULT_WIDTH: float = 1120.0
const CHART_HEIGHT: float = 226.0
const GROUP_HEADERS: Array[String] = ["群組", "殺傷", "損失", "控制", "補給斷"]
const STAT_ROWS: Array = [
	["出場單位", "deployed"],
	["擊毀敵軍", "kills"],
	["損失單位", "lost"],
	["造成傷害", "damage"],
	["出牌張數", "cards_played"],
	["花費補給", "supply_spent"],
	["最多同時佔領據點", "peak_points"],
	["最高戰局指數", "peak_index"],
]

var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _stats: GridContainer
var _resume: Button
var _again: Button
var _back: Button
var _world: Label
var _details: VBoxContainer
var _events: VBoxContainer
var _groups: GridContainer
## The battle index over time (results only).
var chart: TimelineChart


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var centre: CenterContainer = CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	_panel.add_theme_stylebox_override("panel", _panel_box(UiTheme.UNKNOWN))
	centre.add_child(_panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_panel.add_child(box)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", UiTheme.stencil(800))
	_title.add_theme_font_size_override("font_size", 44)
	box.add_child(_title)
	_world = Label.new()
	_world.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_world.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_world.add_theme_font_size_override("font_size", 13)
	box.add_child(_world)
	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	box.add_child(_subtitle)
	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 12)
	box.add_child(_details)
	chart = TimelineChart.new()
	chart.custom_minimum_size = Vector2(0, CHART_HEIGHT)
	_details.add_child(chart)
	var cols: HBoxContainer = HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	_details.add_child(cols)
	_events = VBoxContainer.new()
	_events.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_events.add_theme_constant_override("separation", 2)
	cols.add_child(_events)
	_groups = GridContainer.new()
	_groups.columns = GROUP_HEADERS.size()
	_groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_groups.add_theme_constant_override("h_separation", 14)
	_groups.add_theme_constant_override("v_separation", 4)
	cols.add_child(_groups)
	_stats = GridContainer.new()
	_stats.columns = 3
	_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats.add_theme_constant_override("h_separation", 18)
	_stats.add_theme_constant_override("v_separation", 4)
	cols.add_child(_stats)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	_resume = _button(buttons, "繼續（Esc）", resume_requested)
	_again = _button(buttons, "再來一局", rematch_requested)
	_back = _button(buttons, "回組牌畫面", menu_requested)
	_button(buttons, "回主選單", start_screen_requested)
	_button(buttons, "離開遊戲", quit_requested)


## Buttons and hints for somebody watching two AIs.
func set_watching() -> void:
	_again.text = "再看一場"
	_back.text = "回觀戰設定"


## The pause menu; `speed` is the current game speed shown under the title.
func show_pause(speed: String) -> void:
	_title.text = "選單"
	_title.add_theme_color_override("font_color", UiTheme.TEXT)
	_subtitle.text = "遊戲速度 %s｜P 暫停（%s）、－／＋ 調速度" % [speed, "可看地圖" if SideNames.watching else "可看地圖、下命令"]
	_panel.add_theme_stylebox_override("panel", _panel_box(UiTheme.EDGE))
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	_world.visible = false
	_details.visible = false
	_resume.visible = true
	visible = true


## The end screen: `title` (勝利 / 敗北 / 平手) in `color`, what `summary`
## read from the match, and both sides' tallies.
func show_result(title: String, summary: ResultSummary, color: Color, stats: Array[MatchStats]) -> void:
	_title.text = title
	_title.add_theme_color_override("font_color", color)
	_subtitle.text = summary.reason
	_world.text = summary.world
	_panel.add_theme_stylebox_override("panel", _panel_box(color))
	_panel.custom_minimum_size = Vector2(RESULT_WIDTH, 0)
	chart.show_summary(summary)
	_clear(_events)
	_label(_events, "關鍵事件", UiTheme.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	for line: String in summary.event_lines:
		_label(_events, line, UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	if summary.event_lines.is_empty():
		_label(_events, "（無）", UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	_clear(_groups)
	for h: String in GROUP_HEADERS:
		_label(_groups, h, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_LEFT if h == GROUP_HEADERS[0] else HORIZONTAL_ALIGNMENT_RIGHT)
	for k: int in summary.group_rows.size():
		var row: Array = summary.group_rows[k]
		for i: int in row.size():
			_label(_groups, str(row[i]), UiTheme.side_color(summary.group_sides[k]) if i == 0 else UiTheme.TEXT, HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT)
	_groups.visible = not summary.group_rows.is_empty()
	_clear(_stats)
	_cell("", UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	_cell(SideNames.of(0), UiTheme.FRIEND, HORIZONTAL_ALIGNMENT_RIGHT)
	_cell(SideNames.of(1), UiTheme.HOSTILE, HORIZONTAL_ALIGNMENT_RIGHT)
	for row: Array in STAT_ROWS:
		_cell(row[0], UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
		for side: int in 2:
			var v: Variant = stats[side].get(row[1])
			_cell(str(roundi(v)) if v is float else str(v), UiTheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_world.visible = true
	_details.visible = true
	_resume.visible = false
	visible = true


## Group rows on the results screen (headers not counted).
func group_rows() -> int:
	return _groups.get_child_count() / _groups.columns - 1


func close() -> void:
	visible = false


func _cell(text: String, color: Color, align: HorizontalAlignment) -> void:
	_label(_stats, text, color, align)


func _label(parent: Control, text: String, color: Color, align: HorizontalAlignment) -> void:
	var l: Label = Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", 14)
	parent.add_child(l)


## Removes `parent`'s children now, so counts read right at once.
static func _clear(parent: Control) -> void:
	for c: Node in parent.get_children():
		parent.remove_child(c)
		c.queue_free()


func _button(parent: Control, text: String, sig: Signal) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(120, 40)
	b.pressed.connect(func() -> void:
		button_pressed.emit()
		sig.emit())
	parent.add_child(b)
	return b


static func _panel_box(border: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE, border, 2)
	box.content_margin_left = 28
	box.content_margin_right = 28
	box.content_margin_top = 22
	box.content_margin_bottom = 22
	box.border_width_top = 6
	return box
