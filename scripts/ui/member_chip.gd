class_name MemberChip
extends Button
## One squad, vehicle section or card unit of the picked group, in the panel
## over the generals' cards: its symbol, how many are left, what it is doing,
## and bars for strength and ammunition. Clicking it selects that unit.

const CHIP_SIZE: Vector2 = Vector2(84, 42)

var status: MemberStatus
var manual: bool = false


func _init() -> void:
	theme_type_variation = &"SmallButton"
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = CHIP_SIZE


func show_member(m: MemberStatus, p_manual: bool) -> void:
	status = m
	manual = p_manual
	tooltip_text = m.text() + ("　手動" if manual else "")
	queue_redraw()


func _draw() -> void:
	if status == null:
		return
	UnitSymbol.draw(self, Vector2(17, 13), 14.0, status.type.id, status.side)
	var font: Font = UiTheme.text_font()
	draw_string(UiTheme.stencil(700), Vector2(32, 18), "%d/%d" % [status.count, status.full], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.TEXT)
	draw_string(font, Vector2(6, 33), MemberStatus.DOING_NAMES[status.doing], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, MemberStatus.DOING_COLORS[status.doing])
	if manual:
		draw_string(font, Vector2(0, 18), "手", HORIZONTAL_ALIGNMENT_RIGHT, size.x - 5.0, 11, UiTheme.UNKNOWN)
	var bar: Rect2 = Rect2(32, 25, size.x - 38.0, 4)
	draw_rect(bar, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(status.strength, 0.0, 1.0), 4)), MemberStatus.strength_color(status.strength))
	if status.ammo >= 0.0:
		bar.position.y += 6.0
		draw_rect(Rect2(bar.position, Vector2(bar.size.x, 2)), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(status.ammo, 0.0, 1.0), 2)), SelectionPanel.AMMO_COLOR)
