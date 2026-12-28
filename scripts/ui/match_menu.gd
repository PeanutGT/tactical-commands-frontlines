class_name MatchMenu
extends Control
## Full-screen menu over the match: the Esc / pause menu (resume, restart,
## back to the deck screen, quit) and, once the match is over, the results
## (ResultsView) with rematch / menu / quit. Built in code.

signal resume_requested
signal rematch_requested
signal menu_requested
signal start_screen_requested
signal quit_requested
## Any of its buttons, for the click sound.
signal button_pressed

const WIDTH: float = 560.0
const RESULT_WIDTH: float = 1120.0

var _panel: PanelContainer
var _title: Label
var _subtitle: Label
var _resume: Button
var _again: Button
var _back: Button
## The results, shown instead of the title once the match is over.
var results: ResultsView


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
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	box.add_child(_subtitle)
	results = ResultsView.new()
	results.button_pressed.connect(button_pressed.emit)
	box.add_child(results)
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


## Buttons for a campaign level: from the bridge break, or from the start.
func set_level() -> void:
	_again.text = "從斷橋重來"
	_back.text = "整關重來"


## The end of a campaign level: what happened, in words.
func show_level_result(title: String, text: String, color: Color) -> void:
	_title.text = title
	_title.add_theme_color_override("font_color", color)
	_subtitle.text = text
	_subtitle.add_theme_color_override("font_color", UiTheme.TEXT)
	_panel.add_theme_stylebox_override("panel", _panel_box(color))
	results.visible = false
	_resume.visible = false
	visible = true


## The pause menu; `speed` is the current game speed shown under the title.
func show_pause(speed: String) -> void:
	_title.text = "選單"
	_title.add_theme_color_override("font_color", UiTheme.TEXT)
	_subtitle.text = "遊戲速度 %s｜P 暫停（%s）、－／＋ 調速度" % [speed, "可看地圖" if SideNames.watching else "可看地圖、下命令"]
	_panel.add_theme_stylebox_override("panel", _panel_box(UiTheme.EDGE))
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	_title.visible = true
	_subtitle.visible = true
	results.visible = false
	_resume.visible = true
	visible = true


## The end screen: `title` (勝利 / 敗北 / 平手) in `color` and what `summary`
## read from the match.
func show_result(title: String, summary: ResultSummary, color: Color) -> void:
	_title.visible = false
	_subtitle.visible = false
	_panel.add_theme_stylebox_override("panel", _panel_box(color))
	_panel.custom_minimum_size = Vector2(RESULT_WIDTH, 0)
	results.show_result(title, color, summary)
	results.visible = true
	_resume.visible = false
	visible = true


func close() -> void:
	visible = false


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
