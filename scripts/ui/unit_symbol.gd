class_name UnitSymbol
extends RefCounted
## APP-6 style map symbols of unit types, drawn in code: a rectangle for the
## player's side or a diamond for the enemy's, with the arm's sign inside
## (crossed lines for infantry, an oval for armour...). Used on the map
## (WorldMarks) and in the UI, so a unit looks the same everywhere.

## Signs that make up a symbol, drawn over each other.
enum Sign { CROSS, OVAL, SLASH, DOT, ENGINEER, ARROW_UP, DOME, CHEVRON, ROCKET, WHEELS, BRIDGE, WRENCH, SUPPLY, SCOPE, HQ }

const SIGNS: Dictionary[StringName, Array] = {
	&"infantry": [Sign.CROSS], &"conscripts": [Sign.CROSS], &"mech_infantry": [Sign.CROSS, Sign.OVAL],
	&"engineer": [Sign.ENGINEER], &"sf_recon": [Sign.SLASH], &"sniper": [Sign.SCOPE],
	&"javelin": [Sign.CHEVRON], &"bazooka": [Sign.CHEVRON], &"loitering": [Sign.CHEVRON, Sign.DOT],
	&"thermobaric": [Sign.CROSS, Sign.ROCKET],
	&"scout_car": [Sign.SLASH, Sign.WHEELS], &"apc": [Sign.CROSS, Sign.WHEELS], &"ifv": [Sign.CROSS, Sign.OVAL],
	&"light_tank": [Sign.OVAL], &"tank": [Sign.OVAL], &"heavy_tank": [Sign.OVAL], &"breakthrough_tank": [Sign.OVAL],
	&"tank_destroyer": [Sign.OVAL, Sign.CHEVRON], &"spg": [Sign.OVAL, Sign.DOT], &"mortar": [Sign.ARROW_UP],
	&"mrl": [Sign.DOT, Sign.ROCKET], &"aa_vehicle": [Sign.DOME], &"bridge_layer": [Sign.BRIDGE],
	&"recovery_vehicle": [Sign.WRENCH], &"supply_truck": [Sign.SUPPLY], &"hq": [Sign.HQ],
	&"attack_heli": [Sign.CHEVRON, Sign.DOME], &"transport_heli": [Sign.SUPPLY, Sign.DOME],
}
## Letter beside the sign for the weight class of tanks and militia.
const LETTERS: Dictionary[StringName, String] = {
	&"light_tank": "L", &"heavy_tank": "H", &"breakthrough_tank": "B", &"conscripts": "M",
}
## Width over height of the frame.
const RATIO: float = 1.5
const INK: Color = Color("14181c")
## A diamond is this much bigger, so the sign inside keeps its size.
const DIAMOND: float = 1.32


## Draws type `id` of `side` centred on `at`, `height` pixels high. `alpha`
## fades all of it.
static func draw(c: CanvasItem, at: Vector2, height: float, id: StringName, side: int, alpha: float = 1.0) -> void:
	var fill: Color = Color(UiTheme.side_color(side), alpha)
	var ink: Color = Color(INK, alpha)
	var half: Vector2 = Vector2(height * RATIO, height) * 0.5
	if side == GameMap.Side.PLAYER:
		var r: Rect2 = Rect2(at - half, half * 2.0)
		c.draw_rect(r.grow(1.0), ink)
		c.draw_rect(r, fill)
	else:
		var d: Vector2 = Vector2(half.x, half.y) * DIAMOND
		_diamond(c, at, d + Vector2(1.8, 1.8), ink)
		_diamond(c, at, d, fill)
		half *= 0.78
	var width: float = maxf(1.0, height * 0.1)
	for s: Sign in SIGNS.get(id, []):
		_sign(c, s, at, half, ink, width)
	if LETTERS.has(id):
		var size: int = maxi(7, roundi(half.y * 1.15))
		var font: Font = UiTheme.stencil(800)
		var w: float = font.get_string_size(LETTERS[id], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		c.draw_string(font, at + Vector2(-w * 0.5, size * 0.38), LETTERS[id], HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)


static func _diamond(c: CanvasItem, at: Vector2, d: Vector2, col: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([at - Vector2(0, d.y), at + Vector2(d.x, 0), at + Vector2(0, d.y), at - Vector2(d.x, 0)]), col)


static func _sign(c: CanvasItem, s: Sign, at: Vector2, h: Vector2, ink: Color, w: float) -> void:
	match s:
		Sign.CROSS:
			c.draw_line(at - h, at + h, ink, w, true)
			c.draw_line(at + Vector2(-h.x, h.y), at + Vector2(h.x, -h.y), ink, w, true)
		Sign.SLASH:
			c.draw_line(at + Vector2(-h.x, h.y), at + Vector2(h.x, -h.y), ink, w, true)
		Sign.OVAL:
			var pts: PackedVector2Array = PackedVector2Array()
			for i: int in 21:
				var a: float = TAU * i / 20.0
				pts.append(at + Vector2(cos(a) * h.x * 0.68, sin(a) * h.y * 0.62))
			c.draw_polyline(pts, ink, w, true)
		Sign.DOT:
			c.draw_circle(at, h.y * 0.26, ink)
		Sign.ENGINEER:
			for x: float in [-0.55, 0.0, 0.55]:
				c.draw_line(at + Vector2(x * h.x, -0.4 * h.y), at + Vector2(x * h.x, 0.45 * h.y), ink, w)
			c.draw_line(at + Vector2(-0.6, -0.4) * h, at + Vector2(0.6, -0.4) * h, ink, w)
		Sign.ARROW_UP:
			c.draw_line(at + Vector2(0, 0.35 * h.y), at + Vector2(0, -0.7 * h.y), ink, w)
			c.draw_polyline(PackedVector2Array([at + Vector2(-0.22 * h.x, -0.3 * h.y), at + Vector2(0, -0.7 * h.y), at + Vector2(0.22 * h.x, -0.3 * h.y)]), ink, w, true)
			c.draw_circle(at + Vector2(0, 0.5 * h.y), h.y * 0.22, ink)
		Sign.DOME:
			c.draw_arc(at + Vector2(0, h.y), h.y * 1.1, -PI * 0.88, -PI * 0.12, 14, ink, w, true)
		Sign.CHEVRON:
			c.draw_polyline(PackedVector2Array([at + Vector2(-h.x, h.y) * 0.9, at + Vector2(0, -h.y * 0.85), at + h * 0.9]), ink, w, true)
		Sign.ROCKET:
			for y: float in [-0.65, -0.35]:
				c.draw_polyline(PackedVector2Array([at + Vector2(-0.3 * h.x, (y + 0.25) * h.y), at + Vector2(0, y * h.y), at + Vector2(0.3 * h.x, (y + 0.25) * h.y)]), ink, w, true)
		Sign.WHEELS:
			for x: float in [-0.5, 0.0, 0.5]:
				c.draw_circle(at + Vector2(x * h.x, 0.74 * h.y), h.y * 0.15, ink)
		Sign.BRIDGE:
			for y: float in [-0.22, 0.22]:
				c.draw_polyline(PackedVector2Array([at + Vector2(-0.7 * h.x, y * 2.6 * h.y), at + Vector2(-0.45 * h.x, y * h.y), at + Vector2(0.45 * h.x, y * h.y), at + Vector2(0.7 * h.x, y * 2.6 * h.y)]), ink, w, true)
		Sign.WRENCH:
			c.draw_line(at + Vector2(-0.4 * h.x, 0), at + Vector2(0.4 * h.x, 0), ink, w)
			c.draw_arc(at + Vector2(-0.6 * h.x, 0), h.y * 0.32, -PI * 0.5, PI * 0.5, 10, ink, w, true)
			c.draw_arc(at + Vector2(0.6 * h.x, 0), h.y * 0.32, PI * 0.5, PI * 1.5, 10, ink, w, true)
		Sign.SUPPLY:
			c.draw_line(at + Vector2(-h.x, 0.45 * h.y), at + Vector2(h.x, 0.45 * h.y), ink, w)
		Sign.SCOPE:
			c.draw_arc(at, h.y * 0.5, 0.0, TAU, 16, ink, w, true)
			c.draw_line(at - Vector2(h.x * 0.6, 0), at + Vector2(h.x * 0.6, 0), ink, w)
			c.draw_line(at - Vector2(0, h.y * 0.8), at + Vector2(0, h.y * 0.8), ink, w)
		Sign.HQ:
			c.draw_rect(Rect2(at - h, Vector2(h.x * 2.0, h.y * 0.6)), ink)
