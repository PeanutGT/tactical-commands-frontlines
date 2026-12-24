class_name PointSigns
extends Control
## The points' signs of the 3D view, drawn on screen over the ground and
## under the unit marks, so they stay upright however the camera turns.
## Three looks to choose from (`look`); the edge on the ground is
## PointAreas3D, the minimap uses draw_mini().

## LINE: a name set into the area's edge. FLAG: a flag that is hauled down and
## raised as the point changes hands. PLATE: a plotting-board plate.
enum Look { LINE, FLAG, PLATE }

const INK: Color = Color("14181c")
## Above this many screen pixels per cell the signs show their details.
const NEAR_PPC: float = 20.0

## The look in use; `--points=line|flag|plate` picks another at the start.
static var look: Look = Look.LINE

var _sim: Simulation
var _view: View3D
var _areas: PointAreas3D
var _time: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--points="):
			look = maxi(["line", "flag", "plate"].find(arg.trim_prefix("--points=")), 0) as Look


func start_match(sim: Simulation, view: View3D, areas: PointAreas3D) -> void:
	_sim = sim
	_view = view
	_areas = areas


func _process(delta: float) -> void:
	_time += delta
	if _sim == null or not is_visible_in_tree():
		return
	for i: int in _sim.map.pois.size():
		_areas.show_state(i, PointState.of(_sim, i), look, _view.camera)
	queue_redraw()


func _draw() -> void:
	if _sim == null:
		return
	var ppc: float = _view.camera.px_per_cell
	var r: float = _sim.points.radius_cells
	var up: Vector2 = ViewMath3D.screen_to_ground(Vector2.UP, _view.camera.yaw)
	var seen: Rect2 = get_viewport_rect().grow(r * ppc + 60.0)
	for i: int in _sim.map.pois.size():
		var c: Vector2 = _sim.map.pois[i].center
		var mid: Vector2 = _screen(c)
		if not seen.has_point(mid):
			continue
		var top: Vector2 = _screen(c + up * r)
		var s: PointState = PointState.of(_sim, i)
		match look:
			Look.LINE:
				_draw_line_name(top, s, ppc)
			Look.FLAG:
				_draw_flag(mid, s, ppc)
			Look.PLATE:
				_draw_plate(top, s, ppc)


func _screen(cells: Vector2) -> Vector2:
	return _view.world_to_screen(cells * float(_view.cell_px))


## Name in the middle of the edge's top, on a graphite tab with the holder's
## sign in front.
func _draw_line_name(top: Vector2, s: PointState, ppc: float) -> void:
	var size: int = 15 if ppc >= NEAR_PPC else 13
	var text: String = _name(s)
	if ppc >= NEAR_PPC and (s.contested or s.taker != PointState.NOBODY):
		text += "　" + _doing(s)
	var w: float = _width(text, size) + 24.0
	var tab: Rect2 = Rect2(top - Vector2(w, size + 5.0) * 0.5, Vector2(w, size + 5.0))
	draw_rect(tab, Color(UiTheme.GRAPHITE, 0.86))
	draw_glyph(self, Vector2(tab.position.x + 10.0, top.y), 4.5, _shown_side(s))
	_text(Vector2(tab.position.x + 19.0, top.y + size * 0.36), text, size, UiTheme.TEXT)


## A pole on the point's centre. The holder's flag comes down over the first
## half of the capture and the taker's goes up over the second; both fly at
## half-mast while the point is contested.
func _draw_flag(foot: Vector2, s: PointState, ppc: float) -> void:
	var h: float = clampf(ppc * 1.9, 36.0, 78.0)
	var flag: Vector2 = Vector2(h * 0.52, h * 0.34)
	var top: Vector2 = foot - Vector2(0.0, h)
	draw_circle(foot, 4.0, INK)
	draw_line(foot, top, INK, 4.0)
	draw_line(foot, top, UiTheme.TEXT, 1.6)
	draw_circle(top, 2.6, INK)
	var low: float = h - flag.y - 6.0
	if s.contested:
		_cloth(top + Vector2(2.0, low * 0.3), flag, GameMap.Side.PLAYER)
		_cloth(top + Vector2(-2.0, low * 0.3), Vector2(-flag.x, flag.y), GameMap.Side.ENEMY)
	elif s.taker == PointState.NOBODY:
		_cloth(top + Vector2(2.0, 2.0), flag, s.owner)
	elif s.share < 0.5:
		_cloth(top + Vector2(2.0, lerpf(2.0, low, s.share * 2.0)), flag, s.owner)
	else:
		_cloth(top + Vector2(2.0, lerpf(low, 2.0, s.share * 2.0 - 1.0)), flag, s.taker)
	var size: int = 14 if ppc >= NEAR_PPC else 12
	var text: String = _name(s)
	var at: Vector2 = foot + Vector2(-_width(text, size) * 0.5, size + 6.0)
	draw_string_outline(UiTheme.text_font(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, INK)
	_text(at, text, size, UiTheme.TEXT)


## A flag flying from `at`, to the left when size.x < 0.
func _cloth(at: Vector2, size: Vector2, side: int) -> void:
	var edge: PackedVector2Array = PackedVector2Array()
	var steps: int = 6
	for k: int in steps + 1:
		edge.append(at + Vector2(size.x * k / steps, sin(_time * 3.0 + k * 0.9) * 0.05 * size.y * k / 2.0))
	for k: int in range(steps, -1, -1):
		edge.append(edge[k] + Vector2(0.0, size.y))
	draw_colored_polygon(edge, PointState.color_of(side))
	edge.append(edge[0])
	draw_polyline(edge, INK, 1.8, true)
	draw_glyph(self, at + size * 0.5, size.y * 0.24, side, true)


## A plate above the area with the holder's colour and sign, the name, and
## while something happens what it is and how far along; zoomed out only the
## sign, the name and the bar are left.
func _draw_plate(top: Vector2, s: PointState, ppc: float) -> void:
	var near: bool = ppc >= NEAR_PPC
	var size: int = 16 if near else 13
	var h: float = 40.0 if near else 20.0
	var text: String = _name(s)
	var line: String = _doing(s)
	var w: float = h + 16.0 + maxf(_width(text, size), _width(line, 12) if near else 0.0)
	var box: Rect2 = Rect2(top - Vector2(w * 0.5, h + 9.0), Vector2(w, h))
	draw_line(top, Vector2(top.x, box.end.y), INK, 4.0)
	draw_line(top, Vector2(top.x, box.end.y), UiTheme.TEXT, 1.5)
	draw_rect(box.grow(1.5), INK)
	draw_rect(box, UiTheme.GRAPHITE)
	var field: Rect2 = Rect2(box.position, Vector2(h, h))
	if s.contested:
		draw_rect(Rect2(field.position, Vector2(h * 0.5, h)), UiTheme.FRIEND)
		draw_rect(Rect2(field.position + Vector2(h * 0.5, 0), Vector2(h * 0.5, h)), UiTheme.HOSTILE)
		draw_line(field.position + Vector2(h * 0.25, h * 0.25), field.end - Vector2(h * 0.25, h * 0.25), INK, h * 0.1, true)
		draw_line(field.position + Vector2(h * 0.75, h * 0.25), field.position + Vector2(h * 0.25, h * 0.75), INK, h * 0.1, true)
	else:
		draw_rect(field, PointState.color_of(s.owner))
		if s.share > 0.0:
			draw_rect(Rect2(field.position + Vector2(0, h * (1.0 - s.share)), Vector2(h, h * s.share)), PointState.color_of(s.taker))
		draw_glyph(self, field.get_center(), h * 0.24, _shown_side(s), true)
	var x: float = field.end.x + 8.0
	if near:
		_text(Vector2(x, box.position.y + 18.0), text, size, UiTheme.TEXT)
		_text(Vector2(x, box.position.y + 34.0), line, 12, PointState.color_of(_shown_side(s)) if not s.contested else UiTheme.TEXT)
	else:
		_text(Vector2(x, box.position.y + 15.0), text, size, UiTheme.TEXT)
	if s.share > 0.0:
		var bar: Rect2 = Rect2(Vector2(field.end.x, box.end.y - 3.0), Vector2(w - h, 3.0))
		draw_rect(bar, INK)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * s.share, 3.0)), PointState.color_of(s.taker))


## The point on the minimap at `at`, in the look in use.
static func draw_mini(c: CanvasItem, at: Vector2, s: PointState, seconds: float) -> void:
	var col: Color = PointState.color_of(s.owner)
	# Being taken or fought over: blinks between the two sides.
	if (s.contested or s.taker != PointState.NOBODY) and fposmod(seconds, 0.8) < 0.4:
		col = PointState.color_of(s.taker if s.taker != PointState.NOBODY else 1 - s.owner)
	match look:
		Look.LINE:
			c.draw_arc(at, 4.5, 0.0, TAU, 20, INK, 4.0, true)
			if s.owner == PointState.NOBODY:
				for k: int in 4:
					c.draw_arc(at, 4.5, TAU * k / 4.0, TAU * (k + 0.6) / 4.0, 5, col, 2.0, true)
			else:
				c.draw_arc(at, 4.5, 0.0, TAU, 20, col, 2.0, true)
		Look.FLAG:
			var top: Vector2 = at - Vector2(0.0, 11.0)
			c.draw_line(at, top, INK, 3.0)
			c.draw_rect(Rect2(top, Vector2(9.0, 6.0)).grow(1.0), INK)
			c.draw_rect(Rect2(top, Vector2(9.0, 6.0)), col)
			c.draw_line(at, top, UiTheme.TEXT, 1.0)
		Look.PLATE:
			c.draw_rect(Rect2(at - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), INK)
			c.draw_rect(Rect2(at - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), col)
			draw_glyph(c, at, 2.2, s.owner, true)


## The side's sign: a box for the player, a diamond for the enemy (APP-6
## frames), an open ring for nobody. `inked` draws it dark, to go on the
## side's colour.
static func draw_glyph(c: CanvasItem, at: Vector2, r: float, side: int, inked: bool = false) -> void:
	var col: Color = INK if inked else PointState.color_of(side)
	match side:
		GameMap.Side.PLAYER:
			c.draw_rect(Rect2(at - Vector2(r * 1.2, r * 0.8), Vector2(r * 2.4, r * 1.6)), col)
		GameMap.Side.ENEMY:
			var d: float = r * 1.25
			c.draw_colored_polygon(PackedVector2Array([at - Vector2(0, d), at + Vector2(d, 0), at + Vector2(0, d), at - Vector2(d, 0)]), col)
		_:
			c.draw_arc(at, r * 0.9, 0.0, TAU, 20, col, maxf(r * 0.4, 1.2), true)


## The side whose sign stands for the point now.
static func _shown_side(s: PointState) -> int:
	return s.taker if s.taker != PointState.NOBODY and s.share >= 0.5 else s.owner


static func _name(s: PointState) -> String:
	return s.name if s.name != "" else "據點"


static func _doing(s: PointState) -> String:
	if s.contested:
		return "爭奪中"
	if s.taker != PointState.NOBODY:
		return "%s %d 秒" % ["佔領中" if s.taker == GameMap.Side.PLAYER else "敵軍佔領中", s.seconds_left()]
	return ["我方據點", "敵方據點"][s.owner] if s.owner >= 0 else "無人佔領"


static func _width(text: String, size: int) -> float:
	return UiTheme.text_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _text(at: Vector2, text: String, size: int, col: Color) -> void:
	draw_string(UiTheme.text_font(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
