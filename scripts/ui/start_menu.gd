class_name StartMenu
extends Control
## The screen the game opens with: the title and what to do next, on a
## graphite panel over the live map. Along the top and right edges run the
## map sheet's own marks, one every MARK_M metres, which slide as the map
## drifts by (main.gd moves the camera). Built in code; it only sends signals.

signal play_requested
signal watch_requested
signal campaign_requested
signal quit_requested
## Any of its buttons, for the click sound.
signal button_pressed

const PANEL_W: float = 470.0
const PAD: float = 40.0
const ROW_H: float = 78.0
const MARK_M: float = 200.0
const EDGE_H: float = 26.0
const EDGE_W: float = 44.0
const TITLE: Array = [["TACTICAL COMMANDS", 49], ["FRONTLINES", 83]]

var _view: WorldView
var _map: GameMap
var _cell_px: float = 1.0
var _place: Label
var _first: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.custom_minimum_size.x = PANEL_W
	var back: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE)
	back.set_corner_radius_all(0)
	back.border_color = UiTheme.EDGE
	back.border_width_right = 1
	back.content_margin_left = 0.0
	back.content_margin_right = 0.0
	back.content_margin_top = PAD + 8.0
	back.content_margin_bottom = PAD - 12.0
	panel.add_theme_stylebox_override("panel", back)
	add_child(panel)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	panel.add_child(box)
	for line: Array in TITLE:
		var l: Label = _label(box, line[0], line[1], UiTheme.TEXT)
		l.add_theme_font_override("font", UiTheme.stencil(800))
		l.add_theme_constant_override("line_spacing", 0)
	_space(box, 72.0)
	_first = _row(box, "開始作戰", "選四位將領、排牌組，指揮藍軍對抗 AI", UiTheme.FRIEND, play_requested)
	_row(box, "觀看 AI 對戰", "挑地圖與雙方難度，看兩個 AI 交手", UiTheme.UNKNOWN, watch_requested)
	_row(box, "戰役：渡河（粗版）", "洪水來之前，帶三車村民到對岸", UiTheme.GOOD, campaign_requested)
	_row(box, "離開遊戲", "回到桌面", UiTheme.HOSTILE, quit_requested)
	var gap: Control = Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(gap)
	_place = _label(box, "", 13, UiTheme.TEXT_DIM)
	_place.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_space(box, 10.0)
	_label(box, "↑↓ 選擇　Enter 確認", 13, UiTheme.TEXT_DIM)


## The map behind the menu, named at the bottom and measured along the edges.
func setup(map: GameMap, view: WorldView, cell_px: int) -> void:
	_map = map
	_view = view
	_cell_px = float(cell_px)
	_place.text = WorldNames.map_line(map.config.name)


func open() -> void:
	visible = true
	if is_inside_tree():
		_first.grab_focus()


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if _view == null:
		return
	draw_rect(Rect2(PANEL_W, 0.0, size.x - PANEL_W, EDGE_H), Color(UiTheme.GRAPHITE, 0.78))
	draw_rect(Rect2(size.x - EDGE_W, EDGE_H, EDGE_W, size.y - EDGE_H), Color(UiTheme.GRAPHITE, 0.78))
	var step: float = _map.meters_to_cells(MARK_M)
	var mid: Vector2 = _view.screen_to_world(size * 0.5) / _cell_px
	for i: int in ceili(_map.width / step) + 1:
		var x: float = _view.world_to_screen(Vector2(i * step, mid.y) * _cell_px).x
		if x > PANEL_W + 14.0 and x < size.x - EDGE_W - 14.0:
			draw_line(Vector2(x, EDGE_H - 7.0), Vector2(x, EDGE_H), UiTheme.TEXT_DIM, 1.0)
			_mark(Vector2(x - 20.0, 16.0), i)
	for i: int in ceili(_map.height / step) + 1:
		var y: float = _view.world_to_screen(Vector2(mid.x, i * step) * _cell_px).y
		if y > EDGE_H + 14.0 and y < size.y - 14.0:
			draw_line(Vector2(size.x - EDGE_W, y), Vector2(size.x - EDGE_W + 7.0, y), UiTheme.TEXT_DIM, 1.0)
			_mark(Vector2(size.x - EDGE_W + 3.0, y + 5.0), i)


func _mark(at: Vector2, i: int) -> void:
	draw_string(UiTheme.stencil(600), at, "%02d" % (i * int(MARK_M / 100.0)), HORIZONTAL_ALIGNMENT_CENTER, 40.0, 14, UiTheme.TEXT_DIM)


## One choice: its name, a line on what it does, and a bar in `colour` on the
## left while it is the one picked (by mouse or keyboard).
func _row(parent: Control, title: String, about: String, colour: Color, sig: Signal) -> Button:
	var b: Button = Button.new()
	b.name = title.replace(" ", "")
	b.custom_minimum_size.y = ROW_H
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var on: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE_LIGHT, colour)
	on.set_corner_radius_all(0)
	on.border_width_left = 6
	for state: String in ["hover", "focus", "pressed"]:
		b.add_theme_stylebox_override(state, on)
	b.mouse_entered.connect(b.grab_focus)
	b.pressed.connect(func() -> void:
		button_pressed.emit()
		sig.emit())
	parent.add_child(b)
	var words: VBoxContainer = VBoxContainer.new()
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(words)
	_label(words, title, 26, UiTheme.TEXT)
	_label(words, about, 14, UiTheme.TEXT_DIM)
	return b


func _label(parent: Control, text: String, font_size: int, colour: Color) -> Label:
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", int(PAD))
	margin.add_theme_constant_override("margin_right", int(PAD) - 16)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(margin)
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", colour)
	margin.add_child(l)
	return l


static func _space(parent: Control, h: float) -> void:
	var c: Control = Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
