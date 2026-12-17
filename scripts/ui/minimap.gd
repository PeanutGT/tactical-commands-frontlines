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
const POI_PX: float = 5.0
const HQ_PX: float = 6.0
## Extra darkening per Vision.Fog value (unexplored, explored, visible).
const FOG_DIM: Array[float] = [0.8, 0.45, 0.0]
## Darkening of ground outside the playable area.
const OUTSIDE_DIM: float = 0.6

var view_side: int = GameMap.Side.PLAYER

var _sim: Simulation
var _units: UnitLayer
var _view: WorldView
var _style: StylePack
var _ground: Image
var _img: Image
var _tex: ImageTexture
var _fog_revision: int = -1
var _map_revision: int = -1
## Terrain and heights the ground image was drawn from; works-only changes
## (trenches, wire) do not show on the minimap and skip the redraw.
var _terrain_copy: PackedByteArray = PackedByteArray()
var _elevation_copy: PackedByteArray = PackedByteArray()
var _dragging: bool = false
## Part of the map shown (cells): the playable ground and its edge.
var _bounds: Rect2 = Rect2()
## Alert pings: [cell (Vector2), age (s)].
var _pings: Array = []

const PING_SEC: float = 2.4
const PING_RINGS: int = 3
const PING_PX: float = 16.0
const PING: Color = Color("ff5a4a")
## Longest the map picture may be across / down (px); a wide map gets a wide
## minimap instead of a thin strip in a square box.
const MAX_W_PX: float = 360.0
const MAX_H_PX: float = 200.0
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
	_img = Image.create_empty(sim.map.width, sim.map.height, false, Image.FORMAT_RGB8)
	_tex = ImageTexture.create_from_image(_img)
	_bounds = sim.map.play_bounds_cells(GameMap.VIEW_EDGE_M)
	_fit_box(_bounds.size)
	visible = true


## Sizes the panel to the map's shape and keeps it in the bottom-right corner.
func _fit_box(cells: Vector2) -> void:
	var k: float = minf(MAX_W_PX / cells.x, MAX_H_PX / cells.y)
	var box: Vector2 = (cells * k).round() + Vector2.ONE * BORDER_PX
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
		if _sim.map.terrain != _terrain_copy or _sim.map.elevation != _elevation_copy:
			_terrain_copy = _sim.map.terrain.duplicate()
			_elevation_copy = _sim.map.elevation.duplicate()
			_build_ground()
			_fog_revision = -1
	if _sim.vision.revision != _fog_revision:
		_fog_revision = _sim.vision.revision
		_apply_fog()
	queue_redraw()


func _build_ground() -> void:
	var m: GameMap = _sim.map
	_ground = Image.create_empty(m.width, m.height, false, Image.FORMAT_RGB8)
	for y: int in m.height:
		for x: int in m.width:
			var c: Vector2i = Vector2i(x, y)
			var col: Color = _style.terrain_colors[m.terrain_at(c)]
			col = StylePack.shade(col, _style.height_shade[clampi(m.elevation_at(c), 0, _style.height_shade.size() - 1)])
			_ground.set_pixel(x, y, col if m.is_playable(c) else col.darkened(OUTSIDE_DIM))


func _apply_fog() -> void:
	var m: GameMap = _sim.map
	var f: PackedByteArray = _sim.vision.fog[view_side]
	for y: int in m.height:
		for x: int in m.width:
			_img.set_pixel(x, y, _ground.get_pixel(x, y).darkened(FOG_DIM[f[y * m.width + x]]))
	_tex.update(_img)


func _draw() -> void:
	if _sim == null:
		return
	var box: Rect2 = Rect2(Vector2.ZERO, size)
	draw_style_box(UiTheme.panel(UiTheme.GRAPHITE, UiTheme.EDGE, 1), box)
	var area: Rect2 = _map_rect()
	draw_texture_rect_region(_tex, area, _bounds)
	var k: float = area.size.x / _bounds.size.x
	var origin: Vector2 = area.position - _bounds.position * k
	for i: int in _sim.map.pois.size():
		var own: int = _sim.points.owner[i]
		var col: Color = UiTheme.side_color(own) if own >= 0 else UiTheme.UNKNOWN
		var c: Vector2 = origin + _sim.map.pois[i].center * k
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -POI_PX), c + Vector2(POI_PX, 0), c + Vector2(0, POI_PX), c + Vector2(-POI_PX, 0)]), col)
		draw_polyline(PackedVector2Array([c + Vector2(0, -POI_PX), c + Vector2(POI_PX, 0), c + Vector2(0, POI_PX), c + Vector2(-POI_PX, 0), c + Vector2(0, -POI_PX)]), UiTheme.GRAPHITE, 1.0)
	for side: int in 2:
		var hq: SimUnit = _sim.hq[side]
		if hq != null:
			var hp: Vector2 = origin + _cell_of(hq) * k
			draw_rect(Rect2(hp - Vector2.ONE * HQ_PX * 0.5, Vector2.ONE * HQ_PX), UiTheme.side_color(side))
			draw_rect(Rect2(hp - Vector2.ONE * HQ_PX * 0.5, Vector2.ONE * HQ_PX), UiTheme.GRAPHITE, false, 1.0)
	for u: SimUnit in _sim.units:
		if u.type.structure or u.carrier_id != 0 or not _units.shows(u):
			continue
		var p: Vector2 = origin + _cell_of(u) * k
		if not area.has_point(p):
			continue
		var col: Color = UiTheme.side_color(u.side)
		if _units.selected.has(u.id):
			col = UiTheme.TEXT
		draw_rect(Rect2(p - Vector2.ONE * DOT_PX * 0.5, Vector2.ONE * DOT_PX), col)
	# Camera view.
	# Camera view: the ground under the four screen corners.
	var view: Vector2 = get_viewport_rect().size
	var frame: PackedVector2Array = PackedVector2Array()
	for corner: Vector2 in [Vector2.ZERO, Vector2(view.x, 0.0), view, Vector2(0.0, view.y), Vector2.ZERO]:
		var c: Vector2 = _view.screen_to_world(corner) / float(_style.cell_px)
		frame.append((origin + c * k).clamp(area.position, area.end))
	draw_polyline(frame, FRAME, 1.0)
	for p: Array in _pings:
		var at: Vector2 = origin + (p[0] as Vector2) * k
		for r: int in PING_RINGS:
			var f: float = fposmod(float(p[1]) * 1.6 - r * 0.33, 1.0)
			draw_arc(at, 2.0 + f * PING_PX, 0.0, TAU, 24, Color(PING, (1.0 - f) * (1.0 - float(p[1]) / PING_SEC)), 2.0, true)
		draw_circle(at, 2.5, PING)


## Shown part of the map inside the panel's border.
func _map_rect() -> Rect2:
	var inner: Vector2 = size - Vector2(8, 8)
	var k: float = minf(inner.x / _bounds.size.x, inner.y / _bounds.size.y)
	var s: Vector2 = _bounds.size * k
	return Rect2((size - s) * 0.5, s)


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
	var area: Rect2 = _map_rect()
	var cell: Vector2 = _bounds.position + (local - area.position) / (area.size.x / _bounds.size.x)
	focus_requested.emit(cell * float(_style.cell_px))
