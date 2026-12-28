class_name PointSigns
extends Control
## Points of interest in the 3D view as districts of the map: the ground of
## each in its holder's colour (point_regions.gdshader over the ground's own
## material) and a flag with its name on the point, upright however the camera
## turns. Close up the flags go, as the unit marks do (WorldMarks.opacity),
## the borders turn faint, and the name moves off the units to the top of the
## capture area with the holder's sign before it.
## Each HQ has a district too, in its side's colour for as long as it stands;
## HqSigns names it.
## The minimap draws the same districts with draw_mini().

const SHADER: Shader = preload("res://shaders/point_regions.gdshader")
const INK: Color = Color("14181c")
const MOST: int = 32
## Above this many screen pixels per cell the names are bigger and the corner
## marks of the capture area show.
const NEAR_PPC: float = 20.0
## Height of a flagpole and size of a point's sign on the minimap (pixels).
const FLAG_PX: float = 62.0
const MINI_PX: float = 4.8
## How solid the borders stay close up.
const NEAR_LINES: float = 0.18
## An HQ's district in the shader's `owners`: held, and tinted this many times
## as strongly as a point's.
const HQ_HELD: float = 2.0

var regions: PointRegions
var _sim: Simulation
var _view: View3D
var _time: float = 0.0
var _mat: ShaderMaterial = ShaderMaterial.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_mat.shader = SHADER
	_mat.render_priority = 1


## `ground`: the material of the terrain, which gets the districts on top.
func start_match(sim: Simulation, view: View3D, ground: Material) -> void:
	_sim = sim
	_view = view
	ground.next_pass = _mat
	regions = PointRegions.new(sim.map, sim.points.radius_cells)
	_mat.set_shader_parameter("regions", regions.texture)
	_mat.set_shader_parameter("radius", _sim.points.radius_cells)
	_mat.set_shader_parameter("side_a", _vec(UiTheme.FRIEND))
	_mat.set_shader_parameter("side_b", _vec(UiTheme.HOSTILE))


func _process(delta: float) -> void:
	_time += delta
	if _sim == null or not is_visible_in_tree():
		return
	_paint()
	queue_redraw()


func _paint() -> void:
	var owners: PackedVector4Array = PackedVector4Array()
	var takers: PackedVector4Array = PackedVector4Array()
	var places: PackedVector4Array = PackedVector4Array()
	for i: int in mini(_sim.map.pois.size(), MOST):
		var s: PointState = PointState.of(_sim, i)
		var o: Color = PointState.color_of(s.owner)
		var t: Color = PointState.color_of(s.taker)
		var c: Vector2 = _sim.map.pois[i].center
		owners.append(Vector4(o.r, o.g, o.b, 0.0 if s.owner == PointState.NOBODY else 1.0))
		takers.append(Vector4(t.r, t.g, t.b, s.share))
		places.append(Vector4(c.x, c.y, regions.depth[i], 1.0 if s.contested else 0.0))
	for k: int in mini(_sim.map.hqs.size(), MOST - owners.size()):
		var side: int = _sim.map.hqs[k].owner
		var o: Color = PointState.color_of(side)
		owners.append(Vector4(o.r, o.g, o.b, HQ_HELD if _sim.hq_hp(side) > 0.0 else 0.0))
		takers.append(Vector4.ZERO)
		# Nothing is taken there: its corner marks go where nobody sees them.
		places.append(Vector4(-1000.0, -1000.0, 1.0, 0.0))
	for list: PackedVector4Array in [owners, takers, places]:
		list.resize(MOST)
	var cam: CameraRig3D = _view.camera
	var near: float = smoothstep(NEAR_PPC * 0.7, NEAR_PPC * 1.3, cam.px_per_cell)
	_mat.set_shader_parameter("owners", owners)
	_mat.set_shader_parameter("takers", takers)
	_mat.set_shader_parameter("places", places)
	_mat.set_shader_parameter("cells_per_px", 1.0 / cam.px_per_cell)
	_mat.set_shader_parameter("up", ViewMath3D.screen_to_ground(Vector2.UP, cam.yaw))
	_mat.set_shader_parameter("right", ViewMath3D.screen_to_ground(Vector2.RIGHT, cam.yaw))
	_mat.set_shader_parameter("fill", lerpf(0.11, 0.05, near))
	_mat.set_shader_parameter("marks", near)
	_mat.set_shader_parameter("lines", lerpf(NEAR_LINES, 1.0, WorldMarks.opacity(cam.px_per_cell * _sim.std_cells(1.0))))


func _draw() -> void:
	if _sim == null:
		return
	var ppc: float = _view.camera.px_per_cell
	var far: float = WorldMarks.opacity(ppc)
	var up: Vector2 = ViewMath3D.screen_to_ground(Vector2.UP, _view.camera.yaw) * _sim.points.radius_cells
	var seen: Rect2 = get_viewport_rect().grow(100.0 + _sim.points.radius_cells * ppc)
	for i: int in _sim.map.pois.size():
		var foot: Vector2 = _view.world_to_screen(_sim.map.pois[i].center * float(_view.cell_px))
		if seen.has_point(foot):
			var s: PointState = PointState.of(_sim, i)
			if far > 0.0:
				_draw_flag(foot, s, FLAG_PX, far)
			var top: Vector2 = _view.world_to_screen((_sim.map.pois[i].center + up) * float(_view.cell_px))
			_draw_name((top - Vector2(0.0, 30.0)).lerp(foot + Vector2(0.0, 18.0), far), s, ppc >= NEAR_PPC, 1.0 - far)


## A pole `h` pixels high, `alpha` solid. The holder's flag comes down over the first half of
## the capture and the taker's goes up over the second; both fly at half-mast
## while the point is contested.
func _draw_flag(foot: Vector2, s: PointState, h: float, alpha: float) -> void:
	var flag: Vector2 = Vector2(h * 0.52, h * 0.34)
	var top: Vector2 = foot - Vector2(0.0, h)
	draw_circle(foot, 4.0, Color(INK, alpha))
	draw_line(foot, top, Color(INK, alpha), 4.0)
	draw_line(foot, top, Color(UiTheme.TEXT, alpha), 1.6)
	draw_circle(top, 2.6, Color(INK, alpha))
	var low: float = h - flag.y - 6.0
	if s.contested:
		_cloth(top + Vector2(2.0, low * 0.3), flag, GameMap.Side.PLAYER, alpha)
		_cloth(top + Vector2(-2.0, low * 0.3), Vector2(-flag.x, flag.y), GameMap.Side.ENEMY, alpha)
	elif s.taker == PointState.NOBODY:
		_cloth(top + Vector2(2.0, 2.0), flag, s.owner, alpha)
	elif s.share < 0.5:
		_cloth(top + Vector2(2.0, lerpf(2.0, low, s.share * 2.0)), flag, s.owner, alpha)
	else:
		_cloth(top + Vector2(2.0, lerpf(low, 2.0, s.share * 2.0 - 1.0)), flag, s.taker, alpha)


## A flag flying from `at`, to the left when size.x < 0.
func _cloth(at: Vector2, size: Vector2, side: int, alpha: float) -> void:
	var edge: PackedVector2Array = PackedVector2Array()
	var steps: int = 6
	for k: int in steps + 1:
		edge.append(at + Vector2(size.x * k / steps, sin(_time * 3.0 + k * 0.9) * 0.05 * size.y * k / 2.0))
	for k: int in range(steps, -1, -1):
		edge.append(edge[k] + Vector2(0.0, size.y))
	draw_colored_polygon(edge, Color(PointState.color_of(side), alpha))
	edge.append(edge[0])
	draw_polyline(edge, Color(INK, alpha), 1.8, true)
	draw_glyph(self, at + size * 0.5, size.y * 0.24, side, Color(INK, alpha))


## The district's name in spaced letters, like a town on a map; under it what
## is going on and a bar with the count. `sign_alpha`: how solid the holder's
## sign before it is, while no flag shows who holds it.
func _draw_name(at: Vector2, s: PointState, near: bool, sign_alpha: float) -> void:
	var size: int = 22 if near else 18
	var gap: float = size * 0.25
	var font: Font = UiTheme.text_font()
	var text: String = s.name if s.name != "" else "據點"
	var w: float = -gap
	for ch: String in text:
		w += _width(ch, size) + gap
	if sign_alpha > 0.0:
		var mark: Vector2 = at + Vector2(-w * 0.5 - size * 0.8, -size * 0.36)
		draw_glyph(self, mark, size * 0.36 + 1.5, s.owner, Color(INK, sign_alpha))
		draw_glyph(self, mark, size * 0.36, s.owner, Color(PointState.color_of(s.owner), sign_alpha))
	# Outlines first, so none covers the letter before it.
	for pass_: int in 2:
		var x: float = at.x - w * 0.5
		for ch: String in text:
			if pass_ == 0:
				draw_string_outline(font, Vector2(x, at.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(INK, 0.9))
			else:
				draw_string(font, Vector2(x, at.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, UiTheme.TEXT)
			x += _width(ch, size) + gap
	var busy: String = _doing(s)
	if busy == "":
		return
	var foot: Vector2 = Vector2(at.x - _width(busy, 13) * 0.5, at.y + 17.0)
	draw_string_outline(font, foot, busy, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, INK)
	draw_string(font, foot, busy, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiTheme.TEXT if s.contested else PointState.color_of(s.taker))
	if s.share > 0.0:
		var bar: Rect2 = Rect2(at.x - 30.0, at.y + 22.0, 60.0, 4.0)
		draw_rect(bar.grow(1.0), INK)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * s.share, bar.size.y)), PointState.color_of(s.taker))


## The districts on the minimap, `place` turning cells into its pixels. Those being taken or fought over blink between the sides.
func draw_mini(c: CanvasItem, place: Transform2D) -> void:
	if regions == null:
		return
	for i: int in _sim.map.pois.size():
		var s: PointState = PointState.of(_sim, i)
		var side: int = s.owner
		if (s.contested or s.taker != PointState.NOBODY) and Time.get_ticks_msec() % 800 < 400:
			side = s.taker if s.taker != PointState.NOBODY else 1 - s.owner
		var box: Rect2 = Rect2(regions.boxes[i])
		c.draw_set_transform_matrix(place)
		c.draw_texture_rect(regions.shapes[i], box, false, Color(PointState.color_of(side), 0.3 if side == PointState.NOBODY else 0.6))
		c.draw_set_transform_matrix(Transform2D.IDENTITY)
		var at: Vector2 = place * _sim.map.pois[i].center
		draw_glyph(c, at, MINI_PX + 1.4, side, INK)
		draw_glyph(c, at, MINI_PX, side, PointState.color_of(side))
	for k: int in _sim.map.hqs.size():
		var side: int = _sim.map.hqs[k].owner
		if _sim.hq_hp(side) > 0.0:
			var i: int = _sim.map.pois.size() + k
			c.draw_set_transform_matrix(place)
			c.draw_texture_rect(regions.shapes[i], Rect2(regions.boxes[i]), false, Color(PointState.color_of(side), 0.9))
	c.draw_set_transform_matrix(Transform2D.IDENTITY)


## The side's sign: a box for the player, a diamond for the enemy (APP-6
## frames), an open ring for nobody.
static func draw_glyph(c: CanvasItem, at: Vector2, r: float, side: int, col: Color) -> void:
	match side:
		GameMap.Side.PLAYER:
			c.draw_rect(Rect2(at - Vector2(r * 1.2, r * 0.8), Vector2(r * 2.4, r * 1.6)), col)
		GameMap.Side.ENEMY:
			var d: float = r * 1.25
			c.draw_colored_polygon(PackedVector2Array([at - Vector2(0, d), at + Vector2(d, 0), at + Vector2(0, d), at - Vector2(d, 0)]), col)
		_:
			c.draw_circle(at, r, col)


## Who is taking a point, in front of 佔領中: a player's own men go unnamed.
static func taker_name(side: int) -> String:
	if SideNames.watching:
		return SideNames.of(side)
	return "" if side == GameMap.Side.PLAYER else "敵軍"


static func _doing(s: PointState) -> String:
	if s.contested:
		return "爭奪中"
	if s.taker != PointState.NOBODY:
		return "%s佔領中 %d 秒" % [taker_name(s.taker), s.seconds_left()]
	return ""


static func _width(text: String, size: int) -> float:
	return UiTheme.text_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


static func _vec(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)
