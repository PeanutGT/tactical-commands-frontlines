class_name UnitReadout
extends RefCounted
## The parts the selected unit's panel (SelectionPanel) and the enemy's
## (EnemyPanel) are drawn from, so both read alike: head, one figure per man
## or vehicle, bars with a sign instead of words, and what the type beats and
## fears. Draws only; `c` is the panel.

const FIGURE: float = 17.0
const FIGURE_COLORS: Dictionary[EnemySighting.Body, Color] = {
	EnemySighting.Body.FIT: Color("e6e8e3"), EnemySighting.Body.WOUNDED: Color("ff8a3d"),
	EnemySighting.Body.LOST: Color("4a4f55"), EnemySighting.Body.UNSEEN: Color("a9aea6"),
}


## Symbol, name, the sign of its job and the big number at the right.
static func head(c: CanvasItem, x: float, w: float, type: UnitType, side: int, number: String) -> void:
	UnitSymbol.draw(c, Vector2(x + 14.0, 19.0), 17.0, type.id, side)
	var font: Font = UiTheme.text_font()
	var at: float = x + 36.0
	c.draw_string(font, Vector2(at, 25.0), type.display_name, HORIZONTAL_ALIGNMENT_LEFT, w * 0.55, 17, UiTheme.TEXT)
	var r: UnitRatings = UnitRatings.of(type.id)
	if r != null:
		at += minf(font.get_string_size(type.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x, w * 0.55) + 15.0
		UnitGlyph.draw_role(c, r.role, Vector2(at, 19.0), 16.0, UnitGlyph.ROLE_COLORS[r.role])
	c.draw_string(UiTheme.stencil(700), Vector2(x, 26.0), number, HORIZONTAL_ALIGNMENT_RIGHT, w, 19, UiTheme.TEXT)


## One figure per man or vehicle, `at` the row's left middle. `cars`: 0..1 of
## each vehicle's health, drawn under it; empty for men. `framed`: the one
## picked out, -1 for none.
static func figures(c: CanvasItem, at: Vector2, w: float, target: UnitRatings.Target, colors: Array[Color], cars: PackedFloat32Array, framed: int = -1) -> void:
	var step: float = minf(FIGURE + (13.0 if not cars.is_empty() else 4.0), w / maxi(1, colors.size()))
	var px: float = minf(FIGURE, step - 2.0)
	for i: int in colors.size():
		var mid: Vector2 = at + Vector2(step * i + px * 0.5, 0.0)
		if cars.is_empty():
			UnitGlyph.draw_target(c, target, mid, px, colors[i])
		else:
			px = minf(22.0, step - 4.0)
			mid.x = at.x + step * i + px * 0.5
			UnitGlyph.draw_target(c, target, mid - Vector2(0, 3.0), px, colors[i])
			bar(c, Rect2(mid.x - px * 0.5, mid.y + 7.0, px, 3.0), cars[i], MemberStatus.strength_color(cars[i]))
		if i == framed:
			c.draw_rect(Rect2(mid - Vector2(px, px) * 0.5, Vector2(px, px)).grow(2.0), Soldiers3D.RING_FOCUS, false, 1.5)


## A sign, a bar and its number; `top_left` of a row 16 high.
static func gauge(c: CanvasItem, top_left: Vector2, w: float, sign: UnitGlyph.Stat, share: float, col: Color, number: String = "") -> void:
	UnitGlyph.draw_stat(c, sign, top_left + Vector2(6.0, 8.0), 12.0, UiTheme.TEXT_DIM)
	var room: float = 28.0 if number != "" else 0.0
	bar(c, Rect2(top_left + Vector2(17.0, 5.0), Vector2(w - 17.0 - room, 7.0)), share, col)
	if number != "":
		c.draw_string(UiTheme.stencil(600), top_left + Vector2(0, 13.0), number, HORIZONTAL_ALIGNMENT_RIGHT, w, 13, UiTheme.TEXT)


static func bar(c: CanvasItem, r: Rect2, share: float, col: Color) -> void:
	c.draw_rect(r, Color(0, 0, 0, 0.5))
	c.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(share, 0.0, 1.0), r.size.y)), col)


## Left: ▲ what it beats, ▼ what beats it. Right: armour and range.
static func traits(c: CanvasItem, x: float, y: float, w: float, id: StringName) -> void:
	var r: UnitRatings = UnitRatings.of(id)
	if r == null:
		return
	var at: float = x
	if r.good.max() > 0:
		UnitGlyph.draw_mark(c, true, Vector2(at + 5.0, y), 10.0)
		at += 14.0
		for t: int in r.good.size():
			if r.good[t] > 0:
				UnitGlyph.draw_target(c, t as UnitRatings.Target, Vector2(at + 8.0, y), 16.0, UiTheme.GOOD)
				at += 20.0
		at += 6.0
	if not r.weak_to.is_empty():
		UnitGlyph.draw_mark(c, false, Vector2(at + 5.0, y), 10.0)
		at += 14.0
		for kind: UnitRatings.Role in r.weak_to:
			UnitGlyph.draw_role(c, kind, Vector2(at + 8.0, y), 16.0, UiTheme.BAD)
			at += 20.0
	var right: float = x + w
	for s: Array in [[UnitGlyph.Stat.RANGE, "%d m" % r.range_m if r.range_m > 0.0 else "—"], [UnitGlyph.Stat.TOUGH, str(r.armor)]]:
		var font: Font = UiTheme.stencil(600)
		var wide: float = font.get_string_size(s[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		c.draw_string(font, Vector2(right - wide, y + 5.0), s[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiTheme.TEXT)
		UnitGlyph.draw_stat(c, s[0], Vector2(right - wide - 11.0, y), 12.0, UiTheme.TEXT_DIM)
		right -= wide + 30.0


## The effects' icons, right-aligned at `right`; returns where they begin.
static func effects(c: CanvasItem, right: float, y: float, kinds: Array[SkillMarks.Kind]) -> float:
	for k: SkillMarks.Kind in kinds:
		SkillMarks.draw_icon(c, Vector2(right - 10.0, y), k)
		right -= 23.0
	return right
