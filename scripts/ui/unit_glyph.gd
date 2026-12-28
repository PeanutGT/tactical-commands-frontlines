class_name UnitGlyph
extends Control
## Small pictures for the unit cards, drawn in code: what a unit is for
## (UnitRatings.Role), what it shoots at (UnitRatings.Target) and what its
## bars measure (Stat). Each fits a square `size` across. As a Control it
## shows one of them, for the legend and the tooltip.

enum Stat { TOUGH, RANGE, SIGHT, SPEED, WEIGHT, HEALTH, AMMO, MORALE }

const ROLE_COLORS: Array[Color] = [Color("ffd166"), Color("ff7f6e"), Color("80e0ff"), Color("ffa24a"),
	Color("9be870"), Color("7fb2ff"), Color("d59bff"), Color("c3c8bf")]

var _paint: Callable


static func role(r: UnitRatings.Role, px: float, tint: Color = Color.TRANSPARENT) -> UnitGlyph:
	return _make(px, func(c: CanvasItem) -> void: draw_role(c, r, Vector2(px, px) * 0.5, px, tint if tint.a > 0.0 else ROLE_COLORS[r]))


static func target(t: UnitRatings.Target, px: float, tint: Color) -> UnitGlyph:
	return _make(px, func(c: CanvasItem) -> void: draw_target(c, t, Vector2(px, px) * 0.5, px, tint))


static func stat(s: Stat, px: float, tint: Color) -> UnitGlyph:
	return _make(px, func(c: CanvasItem) -> void: draw_stat(c, s, Vector2(px, px) * 0.5, px, tint))


static func mark(up: bool, px: float) -> UnitGlyph:
	return _make(px, func(c: CanvasItem) -> void: draw_mark(c, up, Vector2(px, px) * 0.5, px))


static func _make(px: float, paint: Callable) -> UnitGlyph:
	var g: UnitGlyph = UnitGlyph.new()
	g._paint = paint
	g.custom_minimum_size = Vector2(px, px)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


func _draw() -> void:
	if _paint.is_valid():
		_paint.call(self)


## Points given in a box from -1 to 1.
static func _at(at: Vector2, h: float, pts: Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in range(0, pts.size(), 2):
		out.append(at + Vector2(pts[i], pts[i + 1]) * h)
	return out


static func draw_role(c: CanvasItem, r: UnitRatings.Role, at: Vector2, px: float, col: Color) -> void:
	var h: float = px * 0.5
	var w: float = maxf(1.5, px * 0.1)
	match r:
		UnitRatings.Role.ANTI_INFANTRY:  # three rounds
			for x: float in [-0.6, 0.0, 0.6]:
				c.draw_colored_polygon(_at(at, h, [x - 0.2, 0.8, x - 0.2, -0.3, x, -0.85, x + 0.2, -0.3, x + 0.2, 0.8]), col)
		UnitRatings.Role.ANTI_ARMOR:  # an arrow through a plate
			c.draw_line(at + Vector2(-0.95, 0) * h, at + Vector2(0.4, 0) * h, col, w * 1.3)
			c.draw_colored_polygon(_at(at, h, [0.3, -0.5, 1.0, 0.0, 0.3, 0.5]), col)
			c.draw_line(at + Vector2(0.0, -0.95) * h, at + Vector2(0.0, -0.3) * h, col, w * 1.6)
			c.draw_line(at + Vector2(0.0, 0.3) * h, at + Vector2(0.0, 0.95) * h, col, w * 1.6)
		UnitRatings.Role.ASSAULT:
			_tank(c, at, h, col)
		UnitRatings.Role.ARTILLERY:  # a shell's arc onto a burst
			c.draw_arc(at + Vector2(-0.1, 0.55) * h, h * 0.8, -PI, -PI * 0.12, 16, col, w, true)
			for i: int in 8:
				var d: Vector2 = Vector2.from_angle(TAU * i / 8.0) * h
				c.draw_line(at + Vector2(0.58, 0.5) * h + d * 0.12, at + Vector2(0.58, 0.5) * h + d * 0.42, col, w * 0.8, true)
		UnitRatings.Role.RECON:
			_eye(c, at, h, col, w)
		UnitRatings.Role.TRANSPORT:  # a lorry
			c.draw_colored_polygon(_at(at, h, [-1.0, -0.6, 0.3, -0.6, 0.3, 0.4, -1.0, 0.4]), col)
			c.draw_colored_polygon(_at(at, h, [0.42, -0.25, 0.75, -0.25, 1.0, 0.1, 1.0, 0.4, 0.42, 0.4]), col)
			for x: float in [-0.6, 0.65]:
				c.draw_circle(at + Vector2(x, 0.55) * h, h * 0.24, col)
		UnitRatings.Role.ANTI_AIR:  # arrows up
			for y: float in [-0.75, -0.1]:
				c.draw_polyline(_at(at, h, [-0.65, y + 0.6, 0.0, y, 0.65, y + 0.6]), col, w * 1.3, true)
			c.draw_line(at + Vector2(-0.8, 0.9) * h, at + Vector2(0.8, 0.9) * h, col, w)
		UnitRatings.Role.ENGINEER:  # a spanner
			c.draw_line(at + Vector2(-0.45, 0.45) * h, at + Vector2(0.4, -0.4) * h, col, w * 2.0, true)
			c.draw_arc(at + Vector2(0.58, -0.58) * h, h * 0.34, -PI * 0.05, PI * 1.55, 14, col, w * 1.5, true)
			c.draw_circle(at + Vector2(-0.58, 0.58) * h, h * 0.28, col)


static func draw_target(c: CanvasItem, t: UnitRatings.Target, at: Vector2, px: float, col: Color) -> void:
	var h: float = px * 0.5
	match t:
		UnitRatings.Target.INFANTRY:
			c.draw_circle(at + Vector2(0, -0.6) * h, h * 0.32, col)
			c.draw_colored_polygon(_at(at, h, [-0.55, 0.95, -0.55, 0.15, -0.3, -0.15, 0.3, -0.15, 0.55, 0.15, 0.55, 0.95]), col)
		UnitRatings.Target.LIGHT:  # an armoured car on wheels
			c.draw_colored_polygon(_at(at, h, [-1.0, 0.35, -0.75, -0.25, 0.6, -0.25, 1.0, 0.1, 1.0, 0.35]), col)
			c.draw_rect(Rect2(at + Vector2(-0.35, -0.6) * h, Vector2(0.55, 0.3) * h), col)
			for x: float in [-0.6, 0.0, 0.6]:
				c.draw_circle(at + Vector2(x, 0.5) * h, h * 0.24, col)
		UnitRatings.Target.HEAVY:
			_tank(c, at, h, col)


static func draw_stat(c: CanvasItem, s: Stat, at: Vector2, px: float, col: Color) -> void:
	var h: float = px * 0.5
	var w: float = maxf(1.2, px * 0.1)
	match s:
		Stat.TOUGH:  # a shield
			c.draw_colored_polygon(_at(at, h, [-0.75, -0.8, 0.75, -0.8, 0.75, 0.1, 0.0, 0.95, -0.75, 0.1]), col)
		Stat.RANGE:  # a sight
			c.draw_arc(at, h * 0.6, 0.0, TAU, 20, col, w, true)
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				c.draw_line(at + d * h * 0.35, at + d * h, col, w)
		Stat.SIGHT:
			_eye(c, at, h, col, w)
		Stat.SPEED:
			for x: float in [-0.75, 0.0]:
				c.draw_polyline(_at(at, h, [x, -0.7, x + 0.7, 0.0, x, 0.7]), col, w * 1.3, true)
		Stat.WEIGHT:  # a kettle weight
			c.draw_arc(at + Vector2(0, -0.5) * h, h * 0.3, 0.0, TAU, 14, col, w, true)
			c.draw_colored_polygon(_at(at, h, [-0.5, -0.25, 0.5, -0.25, 0.85, 0.85, -0.85, 0.85]), col)
		Stat.HEALTH:  # a cross
			c.draw_rect(Rect2(at + Vector2(-0.3, -0.9) * h, Vector2(0.6, 1.8) * h), col)
			c.draw_rect(Rect2(at + Vector2(-0.9, -0.3) * h, Vector2(1.8, 0.6) * h), col)
		Stat.AMMO:  # two rounds
			for x: float in [-0.45, 0.45]:
				c.draw_colored_polygon(_at(at, h, [x - 0.3, 0.9, x - 0.3, -0.3, x, -0.95, x + 0.3, -0.3, x + 0.3, 0.9]), col)
		Stat.MORALE:  # a flag
			c.draw_line(at + Vector2(-0.65, -0.95) * h, at + Vector2(-0.65, 0.95) * h, col, w)
			c.draw_colored_polygon(_at(at, h, [-0.55, -0.9, 0.95, -0.4, -0.55, 0.15]), col)


## Green and pointing up for what it beats, red and down for what beats it.
static func draw_mark(c: CanvasItem, up: bool, at: Vector2, px: float) -> void:
	var y: float = -1.0 if up else 1.0
	c.draw_colored_polygon(_at(at, px * 0.5, [-0.8, -0.55 * y, 0.8, -0.55 * y, 0.0, 0.7 * y]), UiTheme.GOOD if up else UiTheme.BAD)


static func _tank(c: CanvasItem, at: Vector2, h: float, col: Color) -> void:
	c.draw_colored_polygon(_at(at, h, [-1.0, 0.1, 0.85, 0.1, 1.0, 0.35, 0.7, 0.75, -0.75, 0.75, -1.0, 0.45]), col)
	c.draw_colored_polygon(_at(at, h, [-0.55, 0.0, -0.4, -0.5, 0.2, -0.5, 0.35, 0.0]), col)
	c.draw_line(at + Vector2(0.2, -0.28) * h, at + Vector2(1.0, -0.28) * h, col, maxf(1.5, h * 0.18))


static func _eye(c: CanvasItem, at: Vector2, h: float, col: Color, w: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in 13:
		var x: float = -1.0 + i / 6.0
		pts.append(at + Vector2(x, -0.62 * (1.0 - x * x)) * h)
	for i: int in 13:
		var x: float = 1.0 - i / 6.0
		pts.append(at + Vector2(x, 0.62 * (1.0 - x * x)) * h)
	c.draw_polyline(pts, col, w, true)
	c.draw_circle(at, h * 0.3, col)
