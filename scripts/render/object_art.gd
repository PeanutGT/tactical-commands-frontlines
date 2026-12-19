class_name ObjectArt
extends RefCounted
## Map symbol of an object (object cards, FieldObject), drawn by both views:
## a square in the side's colour with the object's letter; a blueprint is a
## faint dashed square with a ring that fills as engineers build it. A
## damaged object shows its health bar. Sizes are in pixels of one unit
## cell (`s`, already UnitLayer.UNIT_SCALE times a map cell).

const BOX: float = 0.62
const BLUEPRINT_ALPHA: float = 0.35
const DASHES: int = 4
const BAR: Vector2 = Vector2(0.9, 0.1)


static func draw(c: CanvasItem, u: SimUnit, p: Vector2, fill: Color, s: float) -> void:
	var half: float = BOX * 0.5 * s
	var rect: Rect2 = Rect2(p - Vector2(half, half), Vector2(half, half) * 2.0)
	var letter: String = FieldObject.letter(u.type.object_card)
	var font: Font = UiTheme.text_font()
	var fs: int = maxi(roundi(s * 0.42), 8)
	if u.is_blueprint():
		c.draw_rect(rect, Color(fill, BLUEPRINT_ALPHA * 0.5))
		_dashed_rect(c, rect, Color(fill, 0.9), 1.5)
		var done: float = 1.0 - u.build_left / FieldObject.BUILD_TICKS
		if done > 0.0:
			c.draw_arc(p, half * 1.5, -PI * 0.5, -PI * 0.5 + TAU * done, 32, UnitLayer.WORK, 2.0, true)
		_letter(c, font, fs, p, letter, Color(UiTheme.TEXT, 0.6))
	else:
		c.draw_rect(rect, Color(0.08, 0.09, 0.1, 0.85))
		c.draw_rect(rect, fill, false, 2.0)
		_letter(c, font, fs, p, letter, fill.lightened(0.3))
	if u.hp < u.type.max_hp and not u.is_blueprint():
		var size: Vector2 = BAR * s
		var top: Vector2 = p + Vector2(-size.x * 0.5, -half - size.y - 3.0)
		c.draw_rect(Rect2(top - Vector2.ONE, size + Vector2(2, 2)), UnitLayer.HP_BG)
		var f: float = clampf(u.hp / u.type.max_hp, 0.0, 1.0)
		c.draw_rect(Rect2(top, Vector2(size.x * f, size.y)), UnitLayer.HP_GOOD if f > UnitLayer.HP_MID_AT else UnitLayer.HP_BAD)


static func _letter(c: CanvasItem, font: Font, fs: int, p: Vector2, text: String, col: Color) -> void:
	var w: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	c.draw_string(font, p + Vector2(-w.x * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


static func _dashed_rect(c: CanvasItem, r: Rect2, col: Color, width: float) -> void:
	var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i: int in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		for k: int in DASHES:
			c.draw_line(a.lerp(b, float(k) / DASHES), a.lerp(b, (k + 0.5) / DASHES), col, width)
