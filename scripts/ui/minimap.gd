class_name Minimap
extends Control
## Whole-map overview in a corner: terrain in flat colours under the viewing
## side's fog, points of interest by owner, HQs, units as dots (enemies only
## while seen), and the camera's view as a frame. Click or drag on it to move
## the camera there. On a map with a playable-area mask it shows only the
## playable ground and a little edge, the ground out of play darkened.
## Reads the simulation and the views, never changes them.

signal focus_requested(world: Vector2)

const FRAME: Color = Color(0.9, 0.92, 0.88, 0.9)
const DOT_PX: float = 3.0
## Squads and vehicles, outlined so they show on ground of their own colour.
const WORLD_DOT_PX: float = 4.0
const HQ_PX: float = 6.0
const HEADING_PX: float = 7.0
## Darkness of ground never seen and seen before.
const FOG_UNEXPLORED: float = 0.8
const FOG_EXPLORED: float = 0.45
const SHADER: Shader = preload("res://shaders/minimap.gdshader")
## Darkening of ground outside the playable area.
const OUTSIDE_DIM: float = 0.6
const MOUNTAIN: Color = Color(0.40, 0.33, 0.29)

## GameMap.Side, or Viewer.ALL for no fog at all.
var view_side: int = GameMap.Side.PLAYER:
	set(side):
		view_side = side
		_fog_revision = -1

## Draws the points' districts, here as on the ground.
var point_signs: PointSigns

var _sim: Simulation
var _units: UnitLayer
var _view: WorldView
var _style: StylePack
var _ground: Image
var _tex: ImageTexture
## The ground under its fog, drawn behind this control's own marks.
var _picture: Control
var _fog_img: Image
var _fog_tex: ImageTexture
var _fog_revision: int = -1
var _map_revision: int = -1
## Terrain and heights the ground image was drawn from; works-only changes
## (trenches, wire) do not show on the minimap and skip the redraw.
var _terrain_copy: PackedByteArray = PackedByteArray()
var _elevation_copy: PackedByteArray = PackedByteArray()
var _dragging: bool = false
## Only a border: the ground is drawn behind it.
var _frame_box: StyleBoxFlat
## Part of the map shown (cells): the playable ground and its edge.
var _bounds: Rect2 = Rect2()
## Turn of the picture, radians.
var _turn: float = 0.0
## Alert pings: [cell (Vector2), age (s)].
var _pings: Array = []

const PING_SEC: float = 2.4
const PING_RINGS: int = 3
const PING_PX: float = 16.0
const PING: Color = Color("ff5a4a")
## Longest the map picture may be along its long and its short side (px); a
## long map gets a long minimap instead of a thin strip in a square box.
const MAX_LONG_PX: float = 360.0
const MAX_SHORT_PX: float = 200.0
const BORDER_PX: float = 8.0
const MARGIN_PX: float = 12.0


## Flashes expanding rings at `cell` (under-attack alerts).
func ping(cell: Vector2) -> void:
	_pings.append([cell, 0.0])


func setup(sim: Simulation, units: UnitLayer, view: WorldView, style: StylePack) -> void:
	_sim = sim
	_units = units
	_view = view
	_style = style
	_build_ground()
	_fog_img = Image.create_empty(sim.map.width, sim.map.height, false, Image.FORMAT_L8)
	_fog_tex = ImageTexture.create_from_image(_fog_img)
	_make_picture()
	_bounds = sim.map.play_bounds_cells(GameMap.VIEW_EDGE_M)
	_turn = ViewMath3D.home_yaw_of(sim.map)
	_fit_box(shown_cells())
	visible = true


## Cells across and down the picture, the map turned as the match opens.
func shown_cells() -> Vector2:
	return ViewMath3D.turned_extent(_bounds.size, _turn).round()


## Panel size (px) for a picture of `cells`.
static func box_size(cells: Vector2) -> Vector2:
	var k: float = minf(MAX_LONG_PX / maxf(cells.x, cells.y), MAX_SHORT_PX / minf(cells.x, cells.y))
	return (cells * k).round() + Vector2.ONE * BORDER_PX


## Sizes the panel to the map's shape and keeps it in the bottom-right corner.
func _fit_box(cells: Vector2) -> void:
	var box: Vector2 = box_size(cells)
	offset_left = -box.x - MARGIN_PX
	offset_top = -box.y - MARGIN_PX
	offset_right = -MARGIN_PX
	offset_bottom = -MARGIN_PX


func _process(delta: float) -> void:
	if _sim == null:
		return
	for p: Array in _pings:
		p[1] += delta
	_pings = _pings.filter(func(p: Array) -> bool: return float(p[1]) < PING_SEC)
	if _sim.map_revision != _map_revision:
		_map_revision = _sim.map_revision
		_refresh_ground()
	if _sim.vision.revision != _fog_revision:
		_fog_revision = _sim.vision.revision
		_fog_img.set_data(_sim.map.width, _sim.map.height, false, Image.FORMAT_L8, Viewer.fog(_sim.vision, view_side))
		_fog_tex.update(_fog_img)
	queue_redraw()


func _build_ground() -> void:
	_ground = ground_image(_sim.map, _style)
	_tex = ImageTexture.create_from_image(_ground)
	_keep_copy()


## `map` from above, one pixel per cell, ground out of play darkened.
static func ground_image(map: GameMap, style: StylePack) -> Image:
	var img: Image = Image.create_empty(map.width, map.height, false, Image.FORMAT_RGB8)
	for y: int in map.height:
		for x: int in map.width:
			img.set_pixel(x, y, _ground_color(map, style, Vector2i(x, y)))
	return img


static func _ground_color(map: GameMap, style: StylePack, c: Vector2i) -> Color:
	var col: Color = style.terrain_colors[map.terrain_at(c)]
	col = StylePack.shade(col, style.height_shade[clampi(map.elevation_at(c), 0, style.height_shade.size() - 1)])
	if map.is_mountain(c):
		# Striped, so that it reads as closed ground.
		return MOUNTAIN if (c.x + c.y) % 6 < 4 else MOUNTAIN.darkened(0.35)
	return col if map.is_playable(c) else col.darkened(OUTSIDE_DIM)


## Repaints the cells whose terrain or height changed.
func _refresh_ground() -> void:
	var m: GameMap = _sim.map
	var changed: Array[Vector2i] = ViewMath3D.changed_cells(_terrain_copy, m.terrain, m.width)
	changed.append_array(ViewMath3D.changed_cells(_elevation_copy, m.elevation, m.width))
	if changed.is_empty():
		return
	for c: Vector2i in changed:
		_ground.set_pixel(c.x, c.y, _ground_color(m, _style, c))
	_tex.update(_ground)
	_keep_copy()


func _keep_copy() -> void:
	_terrain_copy = _sim.map.terrain.duplicate()
	_elevation_copy = _sim.map.elevation.duplicate()


## The ground's own control: it needs a shader, the marks over it do not.
func _make_picture() -> void:
	if _picture == null:
		_picture = Control.new()
		_picture.name = "Ground"
		_picture.show_behind_parent = true
		_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		_picture.draw.connect(_draw_picture)
		add_child(_picture)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("fog", _fog_tex)
	mat.set_shader_parameter("fog_unexplored", FOG_UNEXPLORED)
	mat.set_shader_parameter("fog_explored", FOG_EXPLORED)
	_picture.material = mat
	_picture.queue_redraw()


func _draw_picture() -> void:
	_picture.draw_set_transform_matrix(placing())
	_picture.draw_texture_rect_region(_tex, _bounds, _bounds)


func _draw() -> void:
	if _sim == null:
		return
	if _frame_box == null:
		_frame_box = UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1)
		_frame_box.draw_center = false
	var box: Rect2 = Rect2(Vector2.ZERO, size)
	draw_style_box(_frame_box, box)
	var area: Rect2 = _map_rect()
	var place: Transform2D = placing()
	if point_signs != null:
		point_signs.draw_mini(self, place)
	for side: int in 2:
		var hq: SimUnit = _sim.hq[side]
		if hq != null:
			var hp: Vector2 = place * _cell_of(hq)
			draw_rect(Rect2(hp - Vector2.ONE * HQ_PX * 0.5, Vector2.ONE * HQ_PX), UiTheme.side_color(side))
			draw_rect(Rect2(hp - Vector2.ONE * HQ_PX * 0.5, Vector2.ONE * HQ_PX), UiTheme.GRAPHITE, false, 1.0)
	for u: SimUnit in _sim.units:
		if u.type.structure or u.carrier_id != 0 or not _units.shows(u):
			continue
		var p: Vector2 = place * _cell_of(u)
		if not area.has_point(p):
			continue
		var col: Color = UiTheme.side_color(u.side)
		if _units.selected.has(u.id):
			col = UiTheme.TEXT
		draw_rect(Rect2(p - Vector2.ONE * DOT_PX * 0.5, Vector2.ONE * DOT_PX), col)
	for m: Sightings.Mark in SightingMarks.shown(_sim, view_side):
		var p: Vector2 = place * m.at
		if area.has_point(p):
			draw_rect(Rect2(p - Vector2.ONE * WORLD_DOT_PX * 0.5, Vector2.ONE * WORLD_DOT_PX), Color(UiTheme.side_color(m.side), SightingMarks.alpha(_sim, m)), false, 1.0)
	for d: Array in world_dots(_sim, view_side):
		var p: Vector2 = place * (d[1] as Vector2)
		if not area.has_point(p):
			continue
		var col: Color = UiTheme.TEXT if _units.selected.has(d[0]) else UiTheme.side_color(d[2])
		draw_rect(Rect2(p - Vector2.ONE * (WORLD_DOT_PX * 0.5 + 1.0), Vector2.ONE * (WORLD_DOT_PX + 2.0)), UiTheme.GRAPHITE)
		draw_rect(Rect2(p - Vector2.ONE * WORLD_DOT_PX * 0.5, Vector2.ONE * WORLD_DOT_PX), col)
	# Camera view: the ground under the four screen corners, cut to the map.
	var view: Vector2 = get_viewport_rect().size
	var frame: PackedVector2Array = PackedVector2Array()
	for corner: Vector2 in [Vector2.ZERO, Vector2(view.x, 0.0), view, Vector2(0.0, view.y)]:
		var c: Vector2 = _view.screen_to_world(corner) / float(_style.cell_px)
		frame.append(place * c)
	for part: PackedVector2Array in clip_frame(frame, area):
		part.append(part[0])
		draw_polyline(part, FRAME, 1.0)
	_draw_heading(frame, area)
	for p: Array in _pings:
		var at: Vector2 = place * (p[0] as Vector2)
		for r: int in PING_RINGS:
			var f: float = fposmod(float(p[1]) * 1.6 - r * 0.33, 1.0)
			draw_arc(at, 2.0 + f * PING_PX, 0.0, TAU, 24, Color(PING, (1.0 - f) * (1.0 - float(p[1]) / PING_SEC)), 2.0, true)
		draw_circle(at, 2.5, PING)


## [id, cell, side] of every squad and vehicle `viewer` can see, squads first.
static func world_dots(sim: Simulation, viewer: int) -> Array[Array]:
	var out: Array[Array] = []
	if sim.soldier_world == null:
		return out
	var mpc: float = sim.map.config.meters_per_cell
	for sq: Squad in sim.soldier_world.squads:
		if sq.is_alive() and sq.riding == null and Viewer.sees_id(sim.vision, viewer, sq.id, sq.side):
			out.append([sq.id, sq.center / mpc, sq.side])
	for v: CombatVehicle in sim.soldier_world.vehicles:
		if not v.dead and Viewer.sees_id(sim.vision, viewer, v.id, v.side):
			out.append([v.id, v.ground_pos() / mpc, v.side])
	return out


## The camera's view (four corners, minimap pixels) cut to the map picture.
static func clip_frame(frame: PackedVector2Array, area: Rect2) -> Array[PackedVector2Array]:
	return Geometry2D.intersect_polygons(frame, PackedVector2Array([
		area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]))


## With the camera turned away from how the minimap lies, an arrow in the middle of its view points where
## the top of the screen looks.
func _draw_heading(frame: PackedVector2Array, area: Rect2) -> void:
	var ahead: Vector2 = (frame[0] + frame[1] - frame[2] - frame[3]).normalized()
	if absf(ahead.angle_to(Vector2.UP)) < 0.02:
		return
	var at: Vector2 = ((frame[0] + frame[1] + frame[2] + frame[3]) * 0.25).clamp(area.position, area.end)
	var side: Vector2 = ahead.orthogonal() * HEADING_PX * 0.6
	draw_colored_polygon(PackedVector2Array([at + ahead * HEADING_PX, at - ahead * HEADING_PX * 0.6 + side, at - ahead * HEADING_PX * 0.6 - side]), FRAME)


## Shown part of the map inside the panel's border.
func _map_rect() -> Rect2:
	var inner: Vector2 = size - Vector2(8, 8)
	var cells: Vector2 = shown_cells()
	var s: Vector2 = cells * minf(inner.x / cells.x, inner.y / cells.y)
	return Rect2((size - s) * 0.5, s)


## Cells to this control's pixels: scaled, and turned like the view a match
## opens with.
func placing() -> Transform2D:
	return placed(_bounds, _turn, _map_rect())


## Lays the map's `bounds` (cells), turned by `yaw`, over `area`.
static func placed(bounds: Rect2, yaw: float, area: Rect2) -> Transform2D:
	var k: float = area.size.x / ViewMath3D.turned_extent(bounds.size, yaw).x
	var t: Transform2D = Transform2D(yaw, Vector2.ONE * k, 0.0, Vector2.ZERO)
	t.origin = area.get_center() - t * bounds.get_center()
	return t


func _cell_of(u: SimUnit) -> Vector2:
	return _units.world_pos(u) / float(_style.cell_px)


func _gui_input(event: InputEvent) -> void:
	if _sim == null:
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed
		if mb.pressed:
			_focus(mb.position)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_focus((event as InputEventMouseMotion).position)
		accept_event()


func _focus(local: Vector2) -> void:
	focus_requested.emit(placing().affine_inverse() * local * float(_style.cell_px))
