class_name GroupCard
extends Button
## One group's card in the bottom bar (HOI4-style army card): its number, how
## many units it has, the order and plan, a symbol with a strength bar for
## every squad, section or card unit in it (the last place says how many more
## there are when they do not all fit), and a bar along the bottom for the
## members' strength. `text` holds the same as words (GroupBar.card_text_for)
## but is not drawn. Right-click asks for the selected units to be put in.

## Right mouse button on the card.
signal assign_requested

const BAR_H: float = 4.0
## Lower than this only the number, the count and the strength bar fit.
const FULL_H: float = 70.0
## Each group's own colour, on its card and for its orders on the map.
const COLOURS: Array[Color] = [
	Color("d8b040"), Color("7fc070"), Color("70a8e0"), Color("c890e0"), Color("e08a58"),
	Color("58c8c0"), Color("e07a90"), Color("b8c850"), Color("a0a8c0"),
]
const SYMBOL_H: float = 10.0
## Members in one row, and the space each takes (less on a narrow card).
const PER_ROW: int = 10
const CELL: Vector2 = Vector2(16.0, 18.0)

static func colour_of(g: int) -> Color:
	return COLOURS[clampi(g, 0, COLOURS.size() - 1)]


## 0..1 of the members' full strength.
var strength_share: float = 0.0
var colour: Color = COLOURS[0]
var number: int = 0
## "3 支" and "攻擊　計畫：突擊".
var count_text: String = ""
var order_text: String = ""
var members: Array[MemberStatus] = []


func _init() -> void:
	# The words are laid out in _draw; the button's own text stays unseen.
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		add_theme_color_override(c, Color.TRANSPARENT)


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		assign_requested.emit()
		accept_event()


func set_strength(strength: float) -> void:
	if is_equal_approx(strength, strength_share):
		return
	strength_share = strength
	queue_redraw()


func set_words(p_count: String, p_order: String) -> void:
	if p_count == count_text and p_order == order_text:
		return
	count_text = p_count
	order_text = p_order
	queue_redraw()


func set_members(list: Array[MemberStatus]) -> void:
	members = list
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var col: Color = colour
	var font: Font = UiTheme.text_font()
	draw_rect(Rect2(0.0, 0.0, 4.0, size.y), col)
	draw_string(UiTheme.stencil(800), Vector2(10, 22), str(number), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, col)
	draw_string(font, Vector2(28, 20), "群組", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiTheme.TEXT_DIM.lightened(0.25))
	draw_string(UiTheme.stencil(700), Vector2(0, 20), count_text, HORIZONTAL_ALIGNMENT_RIGHT, w - 7.0, 15, UiTheme.TEXT)
	if size.y < FULL_H:
		_draw_strength()
		return
	draw_string(font, Vector2(10, 37), order_text, HORIZONTAL_ALIGNMENT_LEFT, w - 14.0, 12, UiTheme.TEXT_DIM.lightened(0.25))
	var step: float = minf(CELL.x, (w - 18.0) / PER_ROW)
	var shown: int = members.size() if members.size() <= PER_ROW else PER_ROW - 1
	if members.size() > shown:
		draw_string(font, Vector2(9.0 + shown * step, 57.0), "+%d" % (members.size() - shown), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiTheme.TEXT)
	for i: int in shown:
		var m: MemberStatus = members[i]
		var at: Vector2 = Vector2(10.0 + (i + 0.5) * step, 52.0)
		UnitSymbol.draw(self, at, SYMBOL_H, m.type.id, m.side)
		var bar: Rect2 = Rect2(at + Vector2(1.0 - step * 0.5, 8.0), Vector2(step - 2.0, 3))
		draw_rect(bar, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(bar.position, Vector2((step - 2.0) * clampf(m.strength, 0.0, 1.0), 3)), MemberStatus.strength_color(m.strength))
		if m.doing in [MemberStatus.Doing.PINNED, MemberStatus.Doing.FIGHTING, MemberStatus.Doing.ROUTING]:
			draw_rect(Rect2(at + Vector2(1.0 - step * 0.5, -8.5), Vector2(step - 2.0, 2)), MemberStatus.DOING_COLORS[m.doing])
	if members.is_empty():
		draw_string(font, Vector2(10, 57), "沒有部隊", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiTheme.TEXT_DIM)
	_draw_strength()


func _draw_strength() -> void:
	var w: float = size.x
	var y: float = size.y - BAR_H - 6.0
	draw_rect(Rect2(8.0, y, w - 14.0, BAR_H), Color(UiTheme.TEXT_DIM, 0.25))
	draw_rect(Rect2(8.0, y, (w - 14.0) * clampf(strength_share, 0.0, 1.0), BAR_H), UiTheme.GOOD)
