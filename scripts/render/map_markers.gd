class_name MapMarkers
extends Node2D
## Points of interest (rings: yellow while nobody holds them, else the
## holder's colour, with an arc filling up while a side takes one), HQs
## (side-coloured blocks with a health bar), bridge durability, and support
## cards on the ground: smoke for everyone, the viewing side's own drones and
## cards about to begin, and enemy shells about to land in sight.

const SMOKE: Color = Color(0.82, 0.84, 0.8, 0.55)
const DRONE: Color = Color(0.55, 0.85, 1.0, 0.7)
const INCOMING: Color = Color(1.0, 0.5, 0.25, 0.8)
## Where the enemy's shells or missile come down.
const HOSTILE_INCOMING: Color = Color(1.0, 0.2, 0.15, 0.9)
const STRIKES: Array[StringName] = [&"artillery", &"barrage", &"line_barrage", &"precision_missile"]
## Ring of a waiting card with no radius of its own (standard cells).
const WAIT_CELLS: float = 1.5
const BAR_BG: Color = Color(0, 0, 0, 0.65)
const BAR_OK: Color = Color("7be05a")
const BAR_LOW: Color = Color("f0b43c")
const FUSE: Color = Color("ff5040")
## Longest durability bar of a bridge (cells).
const BRIDGE_BAR_MAX_CELLS: float = 4.0

## Set once a match starts; until then points are drawn unheld.
var sim: Simulation
var view_side: int = GameMap.Side.PLAYER
## Points and HQs; off in the 3D view, which has its own signs for them
## (PointSigns, HqSigns).
var places_shown: bool = true
## Turn of the 3D camera (radians); bars and dials stay upright on screen.
var yaw: float = 0.0

var _map: GameMap
var _style: StylePack


func setup(map: GameMap, style: StylePack) -> void:
	_map = map
	_style = style
	queue_redraw()


func _process(_delta: float) -> void:
	if sim != null:
		queue_redraw()


func _draw() -> void:
	if _map == null:
		return
	var s: float = _style.cell_px
	for i: int in _map.pois.size() if places_shown else 0:
		var poi: CellGroup = _map.pois[i]
		var r: float = (sqrt(float(poi.cells.size())) / 2.0 + 0.6) * s
		var c: Vector2 = poi.center * s
		var ring: Color = _style.poi_ring
		if sim != null and sim.poi_owner[i] != CellGroup.NO_OWNER:
			ring = _style.hq_colors[sim.poi_owner[i]]
		var fill: Color = ring
		fill.a = 0.35
		draw_circle(c, r, fill)
		draw_arc(c, r, 0.0, TAU, 64, ring, 3.0, true)
		if sim != null and sim.points.taker[i] != CellGroup.NO_OWNER:
			var a: float = TAU * sim.points.share(i)
			draw_arc(c, r + 4.0, -PI / 2.0 - yaw, -PI / 2.0 - yaw + a, 48, _style.hq_colors[sim.points.taker[i]], 4.0, true)
	for hq: CellGroup in _map.hqs if places_shown else ([] as Array[CellGroup]):
		for c: Vector2i in hq.cells:
			draw_rect(Rect2(Vector2(c) * s, Vector2(s, s)), _style.hq_colors[hq.owner], true)
		var rect: Rect2 = Rect2((hq.center - Vector2(1.0, 1.0)) * s, Vector2(2.0, 2.0) * s)
		draw_rect(rect, _style.hq_colors[hq.owner], true)
		draw_rect(rect, Color(0.07, 0.07, 0.07), false, 3.0)
		draw_rect(rect.grow(-5.0), Color(1, 1, 1, 0.9), false, 2.0)
		if sim != null and sim.hq[hq.owner] != null:
			var h: SimUnit = sim.hq[hq.owner]
			var above: float = ViewMath3D.turned_extent(rect.size, yaw).y * 0.5 + 10.0
			_bar(rect.get_center(), above, rect.size.x, h.hp / h.max_hp())
	if sim == null:
		return
	_draw_bridges(s)
	_draw_effects(s)
	if places_shown:
		_draw_training(s)


## Units in training at their points, upright and as big on screen at any zoom.
func _draw_training(s: float) -> void:
	var k: float = 1.0 / maxf(get_canvas_transform().get_scale().x, 0.01)
	var place: Transform2D = Transform2D(-yaw, Vector2.ONE * k, 0.0, Vector2.ZERO)
	draw_set_transform_matrix(place)
	var back: Transform2D = place.affine_inverse()
	var to_place: Callable = func(cells: Vector2) -> Vector2: return back * (cells * s)
	SightingMarks.draw_all(self, sim, view_side, to_place)
	TrainingMarks.draw_all(self, sim, view_side, to_place, TrainingMarks.BELOW_2D)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## A bar `width` long, its top `above` over `centre` as seen on screen.
func _bar(centre: Vector2, above: float, width: float, share: float) -> void:
	var f: float = clampf(share, 0.0, 1.0)
	var at: Vector2 = Vector2(-width * 0.5, -above)
	draw_set_transform(centre, -yaw)
	draw_rect(Rect2(at, Vector2(width, 6.0)), BAR_BG)
	draw_rect(Rect2(at, Vector2(width * f, 6.0)), BAR_OK if f > 0.5 else BAR_LOW)
	draw_set_transform(Vector2.ZERO)


## Length (cells) of the bar of a bridge covering `size` cells, with the
## picture turned by `turn`: as wide as the bridge looks on screen, but short
## enough on a long one not to hide the fight.
static func bridge_bar_width(size: Vector2, turn: float) -> float:
	return minf(ViewMath3D.turned_extent(size, turn).x, BRIDGE_BAR_MAX_CELLS)


## A durability bar over each damaged standing bridge; a red outline while a
## charge is burning on it.
func _draw_bridges(s: float) -> void:
	var b: Bridges = sim.bridges
	for i: int in _map.bridges.size():
		var r: Rect2i = _map.bridges[i].bounds()
		var rect: Rect2 = Rect2(Vector2(r.position) * s, Vector2(r.size) * s)
		if not b.broken[i] and b.hp[i] < b.max_hp[i]:
			_bar(rect.get_center(), 3.0, bridge_bar_width(Vector2(r.size), yaw) * s, b.hp[i] / b.max_hp[i])
		for f: Array in b.fuses:
			if f[0] == i:
				draw_rect(rect, FUSE, false, 3.0)


func _draw_effects(s: float) -> void:
	for z: Vector3 in sim.vision.smoke_zones:
		draw_circle(Vector2(z.x, z.y) * s, z.z * s, SMOKE)
	for d: Vector3 in Viewer.drones(sim.vision, view_side):
		draw_arc(Vector2(d.x, d.y) * s, d.z * s, 0.0, TAU, 64, DRONE, 2.0, true)
	for e: SupportEffect in sim.effects:
		if e.delay > 0 and shows_wait(e):
			_draw_wait(e, s)


## Whether the viewing side sees where card `e` is about to work: always its
## own; the enemy's only where shells or a missile come down on ground it can
## see now, never where the enemy's own troops are helped.
func shows_wait(e: SupportEffect) -> bool:
	if Viewer.owns(view_side, e.side):
		return true
	return STRIKES.has(e.card) and sim.vision.cell_visible(view_side, _wait_cell(e))


## The middle of where `e` will work.
static func _wait_cell(e: SupportEffect) -> Vector2i:
	return Vector2i(e.at.floor()) if e.half > 0.0 else e.cell


## Outline of where a played card will work, with a thick part that grows
## until it does.
func _draw_wait(e: SupportEffect, s: float) -> void:
	var col: Color = INCOMING if Viewer.owns(view_side, e.side) else HOSTILE_INCOMING
	var done: float = 1.0 - float(e.delay) / (Card.wait_sec(e.card) * Simulation.TICK_RATE)
	if e.half > 0.0:
		var from: Vector2 = (e.at - e.dir * e.half) * s
		var to: Vector2 = (e.at + e.dir * e.half) * s
		draw_line(from, to, Color(col, 0.25), sim.std_cells(Support.LINE_HALF_WIDTH) * 2.0 * s)
		draw_line(from, to, col, 2.0)
		draw_line(from, from.lerp(to, done), col, 5.0)
		return
	var at: Vector2 = (Vector2(e.cell) + Vector2(0.5, 0.5)) * s
	var r: float = sim.std_cells(DeployOverlay.RADIUS.get(e.card, WAIT_CELLS)) * s
	draw_arc(at, r, 0.0, TAU, 64, col, 2.0, true)
	draw_arc(at, r, -PI / 2.0 - yaw, -PI / 2.0 - yaw + TAU * done, 64, col, 5.0, true)
