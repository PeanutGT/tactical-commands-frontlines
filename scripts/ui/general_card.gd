class_name GeneralCard
extends Button
## One general's card in the bottom bar (HOI4-style army card): his number
## and name, how many units he leads of the most he can, the order and plan, a symbol
## with a strength bar for every squad, section or card unit under him, and
## two bars along the bottom: places taken, and the members' strength. `text`
## holds the same as words (GroupBar.card_text_for) but is not drawn.
## Right-click asks for the selected units to be put under this general.

## Right mouse button on the card.
signal assign_requested

const BAR_H: float = 4.0
const SPECIALTY_COLORS: Array[Color] = [Color("d8b040"), Color("7fc070"), Color("70a8e0"), Color("c890e0")]
const SYMBOL_H: float = 10.0
## Members in one row, and the space each takes (less on a narrow card).
const PER_ROW: int = 10
const CELL: Vector2 = Vector2(16.0, 18.0)

## General `g`'s own colour, on his card and for his orders on the map: his
## specialty's, turned a little for a second or third general of that kind.
static func colour_of(army: Army, g: int) -> Color:
	var kind: int = clampi(army.generals[g].specialty, 0, SPECIALTY_COLORS.size() - 1)
	var c: Color = SPECIALTY_COLORS[kind]
	var before: int = 0
	for i: int in g:
		before += 1 if army.generals[i].specialty == kind else 0
	return Color.from_hsv(fposmod(c.h - 0.065 * before, 1.0), minf(c.s + 0.1 * before, 1.0), c.v)


## 0..1 of his places taken, and 0..1 of the members' full strength.
var count_share: float = 0.0
var strength_share: float = 0.0
var colour: Color = SPECIALTY_COLORS[0]
var number: int = 0
var general_name: String = ""
## "3/10" and "攻擊　計畫：突擊".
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


func set_bars(count: float, strength: float) -> void:
	if is_equal_approx(count, count_share) and is_equal_approx(strength, strength_share):
		return
	count_share = count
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
	# A long name gets smaller letters rather than being cut off.
	var name_size: int = 14
	while name_size > 10 and font.get_string_size(general_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x > w - 74.0:
		name_size -= 1
	draw_string(font, Vector2(26, 20), general_name, HORIZONTAL_ALIGNMENT_LEFT, w - 74.0, name_size, UiTheme.TEXT)
	draw_string(UiTheme.stencil(700), Vector2(0, 20), count_text, HORIZONTAL_ALIGNMENT_RIGHT, w - 7.0, 15, UiTheme.TEXT)
	draw_string(font, Vector2(10, 37), order_text, HORIZONTAL_ALIGNMENT_LEFT, w - 14.0, 12, UiTheme.TEXT_DIM.lightened(0.25))
	var step: float = minf(CELL.x, (w - 18.0) / PER_ROW)
	for i: int in mini(members.size(), PER_ROW):
		var m: MemberStatus = members[i]
		var at: Vector2 = Vector2(10.0 + (i + 0.5) * step, 52.0)
		UnitSymbol.draw(self, at, SYMBOL_H, m.type.id, m.side)
		var bar: Rect2 = Rect2(at + Vector2(1.0 - step * 0.5, 8.0), Vector2(step - 2.0, 3))
		draw_rect(bar, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(bar.position, Vector2((step - 2.0) * clampf(m.strength, 0.0, 1.0), 3)), MemberStatus.strength_color(m.strength))
		if m.doing in [MemberStatus.Doing.PINNED, MemberStatus.Doing.FIGHTING, MemberStatus.Doing.ROUTING]:
			draw_rect(Rect2(at + Vector2(1.0 - step * 0.5, -8.5), Vector2(step - 2.0, 2)), MemberStatus.DOING_COLORS[m.doing])
	if members.is_empty():
		draw_string(font, Vector2(10, 57), "沒有單位", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiTheme.TEXT_DIM)
	var y: float = size.y - BAR_H * 2.0 - 5.0
	draw_rect(Rect2(8.0, y, w - 14.0, BAR_H), Color(UiTheme.TEXT_DIM, 0.25))
	draw_rect(Rect2(8.0, y, (w - 14.0) * clampf(count_share, 0.0, 1.0), BAR_H), UiTheme.FRIEND)
	y += BAR_H + 2.0
	draw_rect(Rect2(8.0, y, w - 14.0, BAR_H), Color(UiTheme.TEXT_DIM, 0.25))
	draw_rect(Rect2(8.0, y, (w - 14.0) * clampf(strength_share, 0.0, 1.0), BAR_H), UiTheme.GOOD)
