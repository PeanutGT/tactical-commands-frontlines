class_name ObjectArt
extends RefCounted
## Map symbol of an object (FieldObject). The 3D view has models, so there
## only a pennant in the side's colour and bars go with one (draw_mark). In the
## 2D view: a square in the side's colour with the object's letter; a blueprint is a
## faint dashed square with a ring that fills as infantry builds it. A
## damaged object shows its health bar. Sizes are in pixels of one unit
## cell (`s`, already UnitLayer.UNIT_SCALE times a map cell).

const BOX: float = 0.62
const BLUEPRINT_ALPHA: float = 0.35
const DASHES: int = 4
const BAR: Vector2 = Vector2(0.9, 0.1)
const PENNANT: float = 0.32
## The bar over a model is this much of the usual one.
const MARK_BAR: float = 0.75


static func draw(c: CanvasItem, u: SimUnit, p: Vector2, fill: Color, s: float) -> void:
	var half: float = BOX * 0.5 * s
	var rect: Rect2 = Rect2(p - Vector2(half, half), Vector2(half, half) * 2.0)
	var letter: String = FieldObject.letter(u.type.object_id)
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
		_health(c, u, p - Vector2(0.0, half + 3.0), s)


## Above the model of `u`, at `p`: a pennant that says whose it is, on the
## left end of a bar for how far a blueprint is or the health of a damaged one.
static func draw_mark(c: CanvasItem, u: SimUnit, p: Vector2, fill: Color, s: float) -> void:
	var high: float = maxf(PENNANT * s, 9.0)
	var foot: Vector2 = p
	if u.is_blueprint():
		_bar(c, p, s * MARK_BAR, ObjectWorks.done_share(u), UnitLayer.WORK)
	elif u.hp < u.type.max_hp:
		_health(c, u, p, s * MARK_BAR)
	if u.is_blueprint() or u.hp < u.type.max_hp:
		foot += Vector2(-BAR.x * 0.5 * s * MARK_BAR, -maxf(BAR.y * s * MARK_BAR, 3.0))
	var top: Vector2 = foot - Vector2(0.0, high)
	c.draw_line(foot, top, UnitLayer.HP_BG, 2.0)
	c.draw_colored_polygon(PackedVector2Array([top, top + Vector2(high * 0.8, high * 0.27), top + Vector2(0.0, high * 0.55)]), fill)


static func _health(c: CanvasItem, u: SimUnit, foot: Vector2, s: float) -> void:
	var f: float = clampf(u.hp / u.type.max_hp, 0.0, 1.0)
	_bar(c, foot, s, f, UnitLayer.HP_GOOD if f > UnitLayer.HP_MID_AT else UnitLayer.HP_BAD)


## A bar `share` full, the middle of its lower edge at `foot`.
static func _bar(c: CanvasItem, foot: Vector2, s: float, share: float, color: Color) -> void:
	var size: Vector2 = Vector2(BAR.x * s, maxf(BAR.y * s, 3.0))
	var top: Vector2 = foot - Vector2(size.x * 0.5, size.y)
	c.draw_rect(Rect2(top - Vector2.ONE, size + Vector2(2, 2)), UnitLayer.HP_BG)
	c.draw_rect(Rect2(top, Vector2(size.x * share, size.y)), color)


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
