class_name UnitActions
extends GridContainer
## The command panel: everything the selected squads and vehicles can be
## told, one large button each with its picture, name and key. A button that
## can do nothing now is greyed and its tooltip says why; one that is on
## (formation, posture, an order waiting for its click) is framed. Shown
## while something is selected. Changes nothing itself: action_pressed goes
## to SelectionController.do_action, and state_of tells what to show.

signal action_pressed(action: StringName)

const CELL: Vector2 = Vector2(76, 58)
const PAD: float = 8.0
## Seconds between looks at what the selection can do.
const REFRESH_SEC: float = 0.1

## [action, label, key, tooltip]
const BUTTONS: Array[Array] = [
	[&"move", "移動", "右鍵", "點目的地；按住拖一條線決定排法與朝向（或直接在地圖上用右鍵）。步兵右鍵點建築：進駐"],
	[&"attack_move", "攻擊移動", "Q", "往目的地推進，遇敵停下開火"],
	[&"stop", "停止", "K", "停下"],
	[&"retreat", "撤退", "R", "退回出兵區離場，退回一半費用"],
	[&"line", "橫排", "", "步兵班排成橫排"],
	[&"wedge", "三角", "", "步兵班排成三角"],
	[&"column", "縱列", "", "步兵班排成縱列"],
	[&"stance", "姿勢", "E", "切換姿勢：自動、站、蹲、臥"],
	[&"unload", "下車", "U", "運兵車上的步兵下車；在建築裡的步兵出來"],
	[&"field_job", "炸橋", "", "步兵：在橋上或橋頭炸橋，斷橋旁修橋，其他地方剪身邊的鐵絲網"],
	[&"trench", "戰壕", "T", "步兵：左鍵拖線挖戰壕"],
	[&"hand_back", "交還將領", "H", "編組裡的交還將領指揮；閒置的原地駐守"],
]

## Pictures as strokes in a 24 x 24 box.
const ICONS: Dictionary[StringName, Array] = {
	&"move": [[3, 12, 20, 12], [14, 6, 20, 12, 14, 18]],
	&"attack_move": [[12, 2, 12, 22], [2, 12, 22, 12], [12, 6, 18, 12, 12, 18, 6, 12, 12, 6]],
	&"stop": [[6, 6, 18, 6, 18, 18, 6, 18, 6, 6]],
	&"retreat": [[21, 12, 4, 12], [10, 6, 4, 12, 10, 18]],
	&"line": [[2, 12, 6, 12], [10, 12, 14, 12], [18, 12, 22, 12]],
	&"wedge": [[4, 18, 12, 6, 20, 18]],
	&"column": [[12, 2, 12, 6], [12, 10, 12, 14], [12, 18, 12, 22]],
	&"stance": [[12, 3, 12, 14], [12, 14, 7, 21], [12, 14, 17, 21], [6, 9, 18, 9]],
	&"unload": [[4, 4, 20, 4, 20, 10, 4, 10, 4, 4], [12, 11, 12, 21], [8, 17, 12, 21, 16, 17]],
	&"field_job": [[2, 14, 9, 14, 11, 10], [22, 14, 15, 14, 13, 18], [5, 14, 5, 20], [19, 14, 19, 20]],
	&"trench": [[2, 8, 7, 8, 9, 16, 15, 16, 17, 8, 22, 8]],
	# The generals' orders (GroupBar).
	&"order_attack": [[3, 21, 17, 7], [9, 5, 19, 5, 19, 15]],
	&"order_defend": [[12, 2, 20, 5, 20, 12, 12, 22, 4, 12, 4, 5, 12, 2]],
	&"order_screen": [[2, 12, 7, 6, 17, 6, 22, 12, 17, 18, 7, 18, 2, 12], [10, 10, 14, 10, 14, 14, 10, 14, 10, 10]],
	&"order_flank": [[4, 21, 4, 12, 8, 7, 19, 7], [14, 2, 19, 7, 14, 12]],
	&"order_standby": [[6, 6, 18, 6, 18, 18, 6, 18, 6, 6]],
	&"hand_back": [[4, 13, 10, 19, 20, 6]],
}


class Cell:
	extends Button
	var action: StringName
	var usual: String = ""
	var title: String = ""
	var key: String = ""
	var help: String = ""
	var on: bool = false

	func _draw() -> void:
		var c: Color = Color(UiTheme.TEXT_DIM, 0.4) if disabled else (UiTheme.FRIEND if on else UiTheme.TEXT)
		if on:
			draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2.0), UiTheme.FRIEND, false, 2.0)
		var at: Vector2 = Vector2(size.x * 0.5 - 12.0, 9.0 + maxf(size.y - CELL.y, 0.0) * 0.5)
		for stroke: Array in UnitActions.ICONS[action]:
			var pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(0, stroke.size(), 2):
				pts.append(at + Vector2(stroke[i], stroke[i + 1]))
			draw_polyline(pts, c, 2.0, true)
		var font: Font = UiTheme.text_font()
		draw_string(font, Vector2(0, size.y - 8.0), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, c)
		draw_string(font, Vector2(0, 13), key, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 5.0, 11, Color(UiTheme.UNKNOWN, 0.35 if disabled else 1.0))


## Callable(action) -> [why not ("" when it can), on, label or ""].
var state_of: Callable
var _cells: Array[Cell] = []
var _wait: float = 0.0


func _ready() -> void:
	columns = 4
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_constant_override("h_separation", 4)
	add_theme_constant_override("v_separation", 4)
	for b: Array in BUTTONS:
		var cell: Cell = Cell.new()
		cell.action = b[0]
		cell.usual = b[1]
		cell.title = b[1]
		cell.key = b[2]
		cell.help = b[3]
		cell.tooltip_text = b[3]
		cell.theme_type_variation = &"SmallButton"
		cell.custom_minimum_size = CELL
		cell.focus_mode = Control.FOCUS_NONE
		cell.pressed.connect(func() -> void: action_pressed.emit(cell.action))
		add_child(cell)
		_cells.append(cell)


func _draw() -> void:
	draw_style_box(UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1), Rect2(Vector2.ZERO, size).grow(PAD))


func set_selection(count: int) -> void:
	visible = count > 0
	refresh()


func _process(delta: float) -> void:
	_wait -= delta
	if visible and _wait <= 0.0:
		refresh()


## Greys, frames and names the buttons after what the selection can do.
func refresh() -> void:
	_wait = REFRESH_SEC
	if not visible or not state_of.is_valid():
		return
	for cell: Cell in _cells:
		var s: Array = state_of.call(cell.action)
		var title: String = s[2] if s[2] != "" else cell.usual
		if cell.disabled == (s[0] != "") and cell.on == s[1] and cell.title == title and (s[0] == "" or cell.tooltip_text == s[0]):
			continue
		cell.disabled = s[0] != ""
		cell.on = s[1]
		cell.title = title
		cell.tooltip_text = s[0] if s[0] != "" else cell.help
		cell.queue_redraw()
