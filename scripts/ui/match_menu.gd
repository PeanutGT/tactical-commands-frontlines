class_name MatchMenu
extends Control
## Full-screen menu over the match: the Esc / pause menu (resume, restart,
## back to the deck screen, quit) and, once the match is over, the result
## with both sides' tallies (MatchStats) and rematch / menu / quit.
## Built in code; it only reads the simulation.

signal resume_requested
signal rematch_requested
signal menu_requested
signal quit_requested
## Any of its buttons, for the click sound.
signal button_pressed

const WIDTH: float = 560.0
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
	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	box.add_child(_subtitle)
	_stats = GridContainer.new()
	_stats.columns = 3
	_stats.add_theme_constant_override("h_separation", 24)
	_stats.add_theme_constant_override("v_separation", 6)
	box.add_child(_stats)
	var buttons: HBoxContainer = HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	_resume = _button(buttons, "繼續（Esc）", resume_requested)
	_button(buttons, "再來一局", rematch_requested)
	_button(buttons, "回組牌畫面", menu_requested)
	_button(buttons, "離開遊戲", quit_requested)


## The pause menu; `speed` is the current game speed shown under the title.
func show_pause(speed: String) -> void:
	_title.text = "暫停"
	_title.add_theme_color_override("font_color", UiTheme.TEXT)
	_subtitle.text = "遊戲速度 %s｜P 暫停、－／＋ 調速度" % speed
	_panel.add_theme_stylebox_override("panel", _panel_box(UiTheme.EDGE))
	_stats.visible = false
	_resume.visible = true
	visible = true


## The end screen: `title` (勝利 / 敗北 / 平手) in `color`, the reason and
## final battle index in `reason`, and both sides' tallies.
func show_result(title: String, reason: String, color: Color, stats: Array[MatchStats]) -> void:
	_title.text = title
	_title.add_theme_color_override("font_color", color)
	_subtitle.text = reason
	_panel.add_theme_stylebox_override("panel", _panel_box(color))
	for c: Node in _stats.get_children():
		c.queue_free()
	_cell("", UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	_cell("我方", UiTheme.FRIEND, HORIZONTAL_ALIGNMENT_RIGHT)
	_cell("敵方", UiTheme.HOSTILE, HORIZONTAL_ALIGNMENT_RIGHT)
	for row: Array in STAT_ROWS:
		_cell(row[0], UiTheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
		for side: int in 2:
			var v: Variant = stats[side].get(row[1])
			_cell(str(roundi(v)) if v is float else str(v), UiTheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_stats.visible = true
	_resume.visible = false
	visible = true


func close() -> void:
	visible = false


func _cell(text: String, color: Color, align: HorizontalAlignment) -> void:
	var l: Label = Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", color)
	_stats.add_child(l)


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
