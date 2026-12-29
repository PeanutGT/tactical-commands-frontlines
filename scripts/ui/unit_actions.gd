class_name UnitActions
extends GridContainer
## The command panel: everything the selected squads and vehicles can be
## told, one large button each with its picture, name and key. A button that
## can do nothing now is greyed and its tooltip says why; one that is on
## (formation, posture, an order waiting for its click) is framed. 建造 turns
## to a second page with everything infantry can build and what it costs; B does
## too, and on that page 1-8 pick and Esc goes back. Shown
## while something is selected. Changes nothing itself: action_pressed goes
## to SelectionController.do_action, and state_of tells what to show.

signal action_pressed(action: StringName)
## Why the key just pressed did nothing.
signal refused(why: String)

const CELL: Vector2 = Vector2(76, 58)
const PAD: float = 8.0
## Height of a button showing only its picture and key.
const FOLDED_H: float = 40.0
## Seconds between looks at what the selection can do.
const REFRESH_SEC: float = 0.1

## [action, label, key, tooltip]
const BUTTONS: Array[Array] = [
	[&"move", "移動", "右鍵", "點目的地；按住拖一條線決定排法與朝向（或直接在地圖上用右鍵）。步兵右鍵點建築：進駐"],
	[&"attack_move", "攻擊移動", "F", "往目的地推進，遇敵停下開火"],
	[&"stop", "停止", "K", "停下"],
	[&"retreat", "撤退", "R", "退回出兵區離場，退回兵種費用的一半（不是部署令的價格）"],
	[&"line", "橫排", "", "步兵班排成橫排"],
	[&"wedge", "三角", "", "步兵班排成三角"],
	[&"column", "縱列", "", "步兵班排成縱列"],
	[&"stance", "姿勢", "N", "切換姿勢：自動、站、蹲、臥"],
	[&"unload", "下車", "U", "運兵車上的步兵下車；在建築裡的步兵出來"],
	[&"field_job", "炸橋", "", "步兵：在橋上或橋頭炸橋，斷橋旁修橋，其他地方剪身邊的鐵絲網"],
	[BUILD, "建造", "B", "步兵：蓋戰壕、陣地與野戰設施，不用卡牌"],
	[&"hand_back", "交還群組", "H", "馬上歸隊（命令做完也會自動歸隊；要留在原地按 K）；閒置的原地駐守"],
]

## The 建造 page: the trench, the field objects in this order with these
## short labels (cost and text come from FieldObject), and the way back.
const BUILD: StringName = &"build"
const BACK: StringName = &"back"
const TRENCH_BUTTON: Array = [&"trench", "戰壕", "T", "步兵：左鍵拖線挖戰壕，不用補給"]
const OBJECT_LABELS: Dictionary[StringName, String] = {
	&"obj_wire": "鐵絲網", &"obj_mg": "機槍陣地", &"obj_at_gun": "反坦克炮", &"obj_obs_post": "觀測哨",
	&"obj_camp": "野戰營地", &"obj_hospital": "野戰醫院", &"obj_comm": "通訊站",
}
const BACK_BUTTON: Array = [BACK, "返回", "Esc", "回到命令"]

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
	BUILD: [[4, 20, 14, 10], [10, 5, 15, 3, 21, 9, 19, 14, 10, 5]],
	BACK: [[20, 18, 20, 8, 5, 8], [10, 3, 5, 8, 10, 13]],
	&"obj_wire": [[2, 12, 22, 12], [5, 8, 9, 16], [9, 8, 5, 16], [15, 8, 19, 16], [19, 8, 15, 16]],
	&"obj_mg": [[3, 20, 21, 20, 18, 14, 6, 14, 3, 20], [8, 9, 22, 5], [10, 14, 10, 8]],
	&"obj_at_gun": [[3, 13, 22, 7], [8, 5, 8, 18], [4, 18, 8, 15, 12, 18, 8, 21, 4, 18]],
	&"obj_obs_post": [[7, 22, 9, 10], [17, 22, 15, 10], [6, 10, 18, 10, 18, 5, 6, 5, 6, 10], [8, 16, 16, 16]],
	&"obj_camp": [[2, 20, 12, 4, 22, 20, 2, 20], [9, 20, 12, 13, 15, 20]],
	&"obj_hospital": [[4, 4, 20, 4, 20, 20, 4, 20, 4, 4], [12, 8, 12, 16], [8, 12, 16, 12]],
	&"obj_comm": [[7, 22, 12, 9, 17, 22], [9, 17, 15, 17], [8, 9, 6, 6, 8, 3], [16, 9, 18, 6, 16, 3]],
	&"trench": [[2, 8, 7, 8, 9, 16, 15, 16, 17, 8, 22, 8]],
	# The groups' orders (GroupBar).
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
	## Number key on the 建造 page, drawn at the top left; 0 for none.
	var digit: int = 0
	var on: bool = false
	## On the 建造 page.
	var building: bool = false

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
		if size.y >= CELL.y:
			draw_string(font, Vector2(0, size.y - 8.0), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, c)
		if digit > 0:
			draw_string(font, Vector2(6, 15), str(digit), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, c)
		draw_string(font, Vector2(0, 13), key, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 5.0, 11, Color(UiTheme.UNKNOWN, 0.35 if disabled else 1.0))


## Callable(action) -> [why not ("" when it can), on, label or ""].
var state_of: Callable
var _cells: Array[Cell] = []
## Whether the 建造 page is up.
var _build_page: bool = false
var _wait: float = 0.0
var _folded: bool = false


func _ready() -> void:
	columns = 4
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_constant_override("h_separation", 4)
	add_theme_constant_override("v_separation", 4)
	for b: Array in BUTTONS + build_buttons():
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
		cell.building = _cells.size() >= BUTTONS.size()
		cell.visible = not cell.building
		if cell.building and cell.action != BACK:
			cell.digit = _cells.size() - BUTTONS.size() + 1
		cell.pressed.connect(_on_pressed.bind(cell.action))
		add_child(cell)
		_cells.append(cell)


## Rows like BUTTONS for the 建造 page.
static func build_buttons() -> Array[Array]:
	var out: Array[Array] = [TRENCH_BUTTON]
	for id: StringName in OBJECT_LABELS:
		out.append([id, OBJECT_LABELS[id], "補給 %d" % FieldObject.cost(id),
			"%s：%s\n最近的兩班走過去蓋（一班 %d 秒，兩班減半），沒蓋完沒有效果" % [
				FieldObject.display_name(id), FieldObject.text(id), roundi(FieldObject.BUILD_SEC)]])
	out.append(BACK_BUTTON)
	return out


func _on_pressed(action: StringName) -> void:
	if action == BUILD or action == BACK:
		show_build(action == BUILD)
	else:
		action_pressed.emit(action)


## Before SelectionController, which reads the same number keys for groups.
func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and take_key(key):
		get_viewport().set_input_as_handled()


## B turns the page; on it the plain number keys pick what to build and Esc
## goes back, once nothing waits for its place any more. True when used.
func take_key(key: InputEventKey) -> bool:
	if not state_of.is_valid() or SideNames.watching or key.is_command_or_control_pressed() or key.shift_pressed or key.alt_pressed:
		return false
	var code: Key = key.physical_keycode
	if code == Hotkeys.BUILD_PAGE_KEY:
		if visible and (_build_page or state_of.call(BUILD)[0] == ""):
			show_build(not _build_page)
		else:
			action_pressed.emit(BUILD)
		return true
	if not visible or not _build_page:
		return false
	if code == KEY_ESCAPE:
		for cell: Cell in _cells:
			if cell.building and state_of.call(cell.action)[1]:
				return false
		show_build(false)
		return true
	for cell: Cell in _cells:
		if cell.digit > 0 and cell.digit == Hotkeys.group(code) + 1:
			var why: String = state_of.call(cell.action)[0]
			if why == "":
				_on_pressed(cell.action)
			else:
				refused.emit("%s：%s" % [cell.usual, why])
			return true
	return false


## Turns to the 建造 page, or back to the orders.
func show_build(on: bool) -> void:
	_build_page = on
	_fit_cells()
	for cell: Cell in _cells:
		cell.visible = cell.building == on
	refresh()


## Folded, the orders have no names; the 建造 page keeps its own.
func set_folded(on: bool) -> void:
	_folded = on
	_fit_cells()


func _fit_cells() -> void:
	for cell: Cell in _cells:
		cell.custom_minimum_size.y = FOLDED_H if _folded and not _build_page else CELL.y
		cell.queue_redraw()


func _draw() -> void:
	draw_style_box(UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1), Rect2(Vector2.ZERO, size).grow(PAD))


func set_selection(count: int) -> void:
	visible = count > 0
	show_build(false)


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
		if not cell.visible:
			continue
		var s: Array = state_of.call(cell.action)
		var title: String = s[2] if s[2] != "" else cell.usual
		if cell.disabled == (s[0] != "") and cell.on == s[1] and cell.title == title and (s[0] == "" or cell.tooltip_text == s[0]):
			continue
		cell.disabled = s[0] != ""
		cell.on = s[1]
		cell.title = title
		cell.tooltip_text = s[0] if s[0] != "" else cell.help
		cell.queue_redraw()
