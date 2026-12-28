class_name CrossingHud
extends Control
## What a campaign level shows over the battle: the objective with its hints
## and the time to the flood at the top, the latest news under it, and the
## names of places on the map. Built in code; it only reads the level.

const WIDTH: float = 620.0
const TOP: float = 12.0
const NEWS_SEC: float = 8.0
const HURRY_SEC: float = 60.0
const SIGN_SIZE: int = 16

var _level: CrossingLevel
var _view: WorldView
var _cell_px: float = 1.0
var _clock: Label
var _objective: Label
var _box: PanelContainer
var _hints: Label
var _news: Label
var _news_left: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(level: CrossingLevel, view: WorldView, cell_px: int) -> void:
	_level = level
	_view = view
	_cell_px = float(cell_px)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.offset_top = TOP
	column.custom_minimum_size.x = WIDTH
	add_child(column)
	var box: PanelContainer = PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back: StyleBoxFlat = UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1)
	back.set_content_margin_all(10.0)
	box.add_theme_stylebox_override("panel", back)
	column.add_child(box)
	_box = box
	var lines: VBoxContainer = VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 3)
	box.add_child(lines)
	_clock = _label(lines, 26, UiTheme.UNKNOWN)
	_objective = _label(lines, 19, UiTheme.TEXT)
	_hints = _label(lines, 14, UiTheme.TEXT_DIM)
	_news = _label(column, 17, UiTheme.UNKNOWN)
	_news.add_theme_constant_override("outline_size", 6)
	_news.add_theme_color_override("font_outline_color", Color.BLACK)


## Shows `text` for a while in place of the last news.
func tell(text: String, bad: bool = false) -> void:
	_news.text = text
	_news.add_theme_color_override("font_color", UiTheme.BAD if bad else UiTheme.UNKNOWN)
	_news_left = NEWS_SEC


func _process(delta: float) -> void:
	if _level == null:
		return
	if not _level.news.is_empty():
		tell("\n".join(_level.news))
		_level.news.clear()
	_news_left -= delta
	_box.visible = _level.phase != CrossingLevel.Phase.OVER
	_news.visible = _news_left > 0.0 and _box.visible
	var left: int = ceili(_level.flood_left())
	_clock.visible = _level.phase == CrossingLevel.Phase.CROSS
	_clock.text = "洪水 %d:%02d" % [left / 60, left % 60]
	_clock.add_theme_color_override("font_color", UiTheme.BAD if left <= HURRY_SEC else UiTheme.UNKNOWN)
	_objective.text = _level.objective()
	_hints.text = "\n".join(_level.hints())
	_hints.visible = _hints.text != ""
	queue_redraw()


func _draw() -> void:
	if _level == null or _level.phase == CrossingLevel.Phase.OVER:
		return
	var font: Font = UiTheme.text_font()
	for s: Array in _level.signs():
		var at: Vector2 = _view.world_to_screen((s[0] as Vector2) * _cell_px)
		var text: String = s[1]
		var colour: Color = UiTheme.GOOD if s[2] else UiTheme.TEXT
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIGN_SIZE).x
		var box: Rect2 = Rect2(at + Vector2(-w * 0.5 - 7.0, -50.0), Vector2(w + 14.0, 24.0))
		draw_line(at, Vector2(at.x, box.end.y), colour, 2.0)
		draw_rect(box, UiTheme.GRAPHITE)
		draw_rect(box, colour, false, 1.0)
		draw_string(font, box.position + Vector2(7.0, 17.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIGN_SIZE, colour)


static func _label(parent: Control, font_size: int, colour: Color) -> Label:
	var l: Label = Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", colour)
	parent.add_child(l)
	return l
