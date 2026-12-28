class_name LossTable
extends Control
## Results: losses by unit type, the player's side on the left and the
## enemy's mirrored on the right: destroyed, lost, sent in, and a bar whose
## bright part is the share lost. A click on a row opens what destroyed them.

const HEAD_H: float = 30.0
const ROW_H: float = 32.0
const MORE_H: float = 28.0
const COLUMN_W: float = 60.0
const MIDDLE_W: float = 180.0
const BAR_H: float = 12.0
const HEADERS: Array[String] = ["擊毀", "損失", "投入"]

var rows: Array[ResultSummary.LossRow] = []
## Index of the open row, or -1.
var opened: int = -1
var _hover: int = -1


func _init() -> void:
	mouse_exited.connect(func() -> void:
		_hover = -1
		queue_redraw())


func show_rows(p_rows: Array[ResultSummary.LossRow]) -> void:
	rows = p_rows
	open(-1)


func open(i: int) -> void:
	opened = i
	custom_minimum_size.y = HEAD_H + ROW_H * (rows.size() + 1) + (MORE_H if opened >= 0 else 0.0)
	queue_redraw()


## Row at height `y`, or -1.
func row_at(y: float) -> int:
	for i: int in rows.size():
		if y >= _top(i) and y < _top(i) + ROW_H:
			return i
	return -1


func _top(i: int) -> float:
	return HEAD_H + ROW_H * i + (MORE_H if opened >= 0 and i > opened else 0.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var h: int = row_at((event as InputEventMouseMotion).position.y)
		if h != _hover:
			_hover = h
			queue_redraw()
	elif event is InputEventMouseButton and event.is_pressed() and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var i: int = row_at((event as InputEventMouseButton).position.y)
		if i >= 0:
			open(-1 if i == opened else i)
			accept_event()


func _draw() -> void:
	for side: int in 2:
		for k: int in HEADERS.size():
			_cell(side, k, 21.0, HEADERS[k], UiTheme.text_font(), 14, UiTheme.TEXT_DIM)
	var most: int = 1
	var sum: ResultSummary.LossRow = ResultSummary.LossRow.new()
	for r: ResultSummary.LossRow in rows:
		for side: int in 2:
			most = maxi(most, r.deployed[side])
			sum.deployed[side] += r.deployed[side]
			sum.lost[side] += r.lost[side]
			sum.kills[side] += r.kills[side]
	for i: int in rows.size():
		_row(i, most)
	var y: float = _top(rows.size())
	draw_line(Vector2(0.0, y), Vector2(size.x, y), UiTheme.EDGE, 1.0)
	_numbers(sum, y)
	draw_string(UiTheme.text_font(), Vector2(0.0, y + 21.0), "合計", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, UiTheme.TEXT)


func _row(i: int, most: int) -> void:
	var r: ResultSummary.LossRow = rows[i]
	var y: float = _top(i)
	if i == opened or i == _hover:
		draw_rect(Rect2(0.0, y, size.x, ROW_H), UiTheme.GRAPHITE_LIGHT)
	draw_line(Vector2(0.0, y), Vector2(size.x, y), Color(UiTheme.EDGE, 0.6), 1.0)
	_numbers(r, y)
	var mid: float = size.x * 0.5
	var ratings: UnitRatings = UnitRatings.of(r.type_id) if r.type_id != MatchStats.OTHER else null
	if ratings != null:
		UnitGlyph.draw_role(self, ratings.role, Vector2(mid - MIDDLE_W * 0.5 + 20.0, y + ROW_H * 0.5), 18.0, UiTheme.TEXT)
	draw_string(UiTheme.text_font(), Vector2(mid - MIDDLE_W * 0.5 + 40.0, y + 21.0), r.name, HORIZONTAL_ALIGNMENT_LEFT, MIDDLE_W - 44.0, 15, UiTheme.TEXT)
	var room: float = mid - MIDDLE_W * 0.5 - COLUMN_W * HEADERS.size() - 12.0
	for side: int in 2:
		var col: Color = UiTheme.side_color(side)
		var all: float = room * r.deployed[side] / most
		var gone: float = room * mini(r.lost[side], r.deployed[side]) / most
		var at: float = y + (ROW_H - BAR_H) * 0.5
		var x: float = mid + (MIDDLE_W * 0.5 if side == GameMap.Side.ENEMY else -MIDDLE_W * 0.5)
		draw_rect(Rect2(x if side == GameMap.Side.ENEMY else x - all, at, all, BAR_H), Color(col, 0.28))
		draw_rect(Rect2(x if side == GameMap.Side.ENEMY else x - gone, at, gone, BAR_H), col)
	if i != opened:
		return
	draw_rect(Rect2(0.0, y + ROW_H, size.x, MORE_H), Color(UiTheme.GRAPHITE_LIGHT, 0.6))
	for side: int in 2:
		draw_string(UiTheme.text_font(), Vector2(14.0 if side == 0 else mid + 14.0, y + ROW_H + 19.0), lost_to_text(r, side), HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT, mid - 28.0, 14, UiTheme.TEXT_DIM.lightened(0.2))


## "被誰擊毀：坦克 4　反坦克組 2".
static func lost_to_text(r: ResultSummary.LossRow, side: int) -> String:
	if r.lost_to[side].is_empty():
		return "沒有損失"
	var bits: PackedStringArray = PackedStringArray()
	for k: Array in r.lost_to[side]:
		bits.append("%s %d" % k)
	return "被誰擊毀：" + "　".join(bits)


func _numbers(r: ResultSummary.LossRow, y: float) -> void:
	for side: int in 2:
		_cell(side, 0, y + 23.0, str(r.kills[side]), UiTheme.stencil(700), 20, UiTheme.TEXT)
		_cell(side, 1, y + 23.0, str(r.lost[side]), UiTheme.stencil(700), 20, UiTheme.side_color(side))
		_cell(side, 2, y + 23.0, str(r.deployed[side]), UiTheme.stencil(700), 20, UiTheme.TEXT_DIM)


## Column `k` from the outer edge on that side.
func _cell(side: int, k: int, y: float, text: String, font: Font, px: int, col: Color) -> void:
	var x: float = COLUMN_W * k if side == GameMap.Side.PLAYER else size.x - COLUMN_W * (k + 1)
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_CENTER, COLUMN_W, px, col)
