class_name OrderMarks
extends Node2D
## Every group's order, kept on the map in its colour (GroupCard.colour_of):
## an arrow from his group along the way it will go for 攻擊 and 迂迴, a line
## with ticks towards the enemy for 防守 and 掩護 (dashed), each with a label
## such as "1 攻擊". The current group's is stronger than the others. Orders
## given while the clock stands still show too, and so does the stroke being
## drawn (`preview`). Reads the simulation, changes nothing; works in both
## views, since everything is placed through WorldView.

const WIDTH: float = 8.0
const HEAD: float = 24.0
const TICK: float = 13.0
const TICK_GAP: float = 30.0
const LABEL_SIZE: int = 14
const DARK: Color = Color(0.07, 0.08, 0.09)
## Points a curve gets between two corners.
const SMOOTH: int = 8
## A group this near its goal (cells) has arrived: the goal alone is shown.
const ARRIVED_CELLS: float = 3.0
## The arrow starts this far (cells) ahead of the middle of the group.
const START_CELLS: float = 2.0

var side: int = GameMap.Side.PLAYER
## The stroke being drawn and whose it is.
var preview: GroupOrder = null
var preview_group: int = 0

var _sim: Simulation
var _view: WorldView
var _selection: SelectionController
var _cell_px: float = 1.0
var _labels: Array[Rect2] = []


func setup(sim: Simulation, view: WorldView, style: StylePack, selection: SelectionController) -> void:
	_sim = sim
	_view = view
	_selection = selection
	_cell_px = float(style.cell_px)
	preview = null


func _process(_delta: float) -> void:
	if _sim != null and _sim.armies[side] != null:
		queue_redraw()


## Group `g`'s order as it will be once the waiting ones are in.
static func order_of(sim: Simulation, p_side: int, g: int) -> GroupOrder:
	return PendingOrders.group_orders(sim, p_side).get(g, sim.armies[p_side].orders[g])


## The middle of the units following group `g`'s orders, in cells; Vector2.INF
## when he leads none.
static func centre_of(sim: Simulation, p_side: int, g: int) -> Vector2:
	return _middle(places(sim, p_side, g))


static func _middle(at: Array[Vector2]) -> Vector2:
	var sum: Vector2 = Vector2.ZERO
	for p: Vector2 in at:
		sum += p
	return sum / at.size() if not at.is_empty() else Vector2.INF


## Where the units following group `g`'s orders are, in cells.
static func places(sim: Simulation, p_side: int, g: int) -> Array[Vector2]:
	var army: Army = sim.armies[p_side]
	return _places_of(sim, army, army.members(g, sim.group_units()))


static func _places_of(sim: Simulation, army: Army, members: Array[GroupUnit]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for e: GroupUnit in members:
		# Those the player took over count too when they will come along: a
		# group all taken over still shows its order and the stroke drawn.
		if not Rejoin.follows(sim, army, e.id):
			continue
		if e is SimUnit:
			if (e as SimUnit).on_map():
				out.append(Vector2((e as SimUnit).pos) / Simulation.SUBCELL)
		elif not (e is Squad and (e as Squad).riding != null):
			out.append(sim.world_cells(e))
	return out


## The way still ahead of a group at `from` (cells), the group first.
static func way(o: GroupOrder, from: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([from])
	if o.is_route():
		for i: int in range(o.leg, o.path.size()):
			out.append(Vector2(o.path[i]) + Vector2(0.5, 0.5))
		return out
	if o.kind == GroupOrder.Kind.FLANK and not o.turned and o.waypoint != GroupOrder.NO_CELL:
		out.append(Vector2(o.waypoint) + Vector2(0.5, 0.5))
	out.append(Vector2(o.target) + Vector2(0.5, 0.5))
	return out


## Which way a held line looks: as carried out, or towards the enemy's home.
static func ahead(sim: Simulation, p_side: int, o: GroupOrder) -> Vector2:
	if o.forward != Vector2.ZERO:
		return o.forward
	var d: Vector2 = sim.home_centre(1 - p_side) - Vector2(o.target)
	return o.line_forward(d.normalized() if d != Vector2.ZERO else Vector2.RIGHT)


## The line a group of `count` holds, in cells, end to end.
static func held_line(sim: Simulation, p_side: int, o: GroupOrder, count: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if o.is_drawn_line():
		for c: Vector2i in o.path:
			out.append(Vector2(c) + Vector2(0.5, 0.5))
		return out
	var gap: float = SoldierRules.GROUP_SCREEN_SPACING_M if o.kind == GroupOrder.Kind.SCREEN else SoldierRules.GROUP_LINE_SPACING_M
	var half: float = maxf(gap * (count - 1) * 0.5 / sim.map.config.meters_per_cell, 1.5)
	var right: Vector2 = ahead(sim, p_side, o).orthogonal()
	var mid: Vector2 = Vector2(o.target) + Vector2(0.5, 0.5)
	return PackedVector2Array([mid - right * half, mid + right * half])


## A curve through `pts` (Catmull-Rom).
static func smooth(pts: PackedVector2Array) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in pts.size() - 1:
		var before: Vector2 = pts[maxi(i - 1, 0)]
		var after: Vector2 = pts[mini(i + 2, pts.size() - 1)]
		for k: int in SMOOTH:
			out.append(pts[i].cubic_interpolate(pts[i + 1], before, after, float(k) / SMOOTH))
	out.append(pts[pts.size() - 1])
	return out


## Every group's units, sorted out once a frame.
var _groups: Array[Array] = []


func _draw() -> void:
	if _sim == null or _sim.armies[side] == null:
		return
	# Everything below is in screen pixels.
	draw_set_transform_matrix(get_canvas_transform().affine_inverse())
	_labels.clear()
	var active: int = _selection.active_group
	var army: Army = _sim.armies[side]
	_groups = army.by_group(_sim.group_units())
	for g: int in army.group_count():
		if g != active:
			_draw_order(army, g, order_of(_sim, side, g), 0.6)
	if preview == null or preview_group != active:
		_draw_order(army, active, order_of(_sim, side, active), 0.95)
	if preview != null:
		_draw_order(army, preview_group, preview, 0.95)


func _draw_order(army: Army, g: int, o: GroupOrder, alpha: float) -> void:
	if o.kind == GroupOrder.Kind.STANDBY:
		return
	var at: Array[Vector2] = _places_of(_sim, army, _groups[g])
	if at.is_empty():
		return
	var c: Color = Color(GroupCard.colour_of(g), alpha)
	var title: String = "%d %s" % [g + 1, GroupOrder.NAMES[o.kind]]
	if GroupOrder.is_line_kind(o.kind):
		_draw_line_kind(o, at.size(), c, title)
	else:
		_draw_arrow(o, _middle(at), c, title)


func _draw_line_kind(o: GroupOrder, count: int, c: Color, title: String) -> void:
	var face: Vector2 = ahead(_sim, side, o)
	var cells: PackedVector2Array = smooth(held_line(_sim, side, o, count))
	var pts: PackedVector2Array = _to_screen(cells)
	var dark: Color = Color(DARK, c.a * 0.8)
	var solid: bool = o.kind == GroupOrder.Kind.DEFEND
	for i: int in range(1, pts.size()):
		draw_line(pts[i - 1], pts[i], dark, WIDTH + 3.0, true)
	if solid:
		draw_polyline(pts, c, WIDTH - 2.0, true)
	# Ticks on the enemy's side, evenly spaced; 掩護 is broken between them.
	var wait: float = TICK_GAP * 0.5
	for i: int in range(1, pts.size()):
		var leg: Vector2 = pts[i] - pts[i - 1]
		if leg.length() < 0.01:
			continue
		var side_of: Vector2 = (cells[i] - cells[i - 1]).orthogonal().normalized()
		if side_of.dot(face) < 0.0:
			side_of = -side_of
		var out: Vector2 = (_px(cells[i] + side_of) - _px(cells[i])).normalized()
		var dir: Vector2 = leg.normalized()
		while wait <= leg.length():
			var p: Vector2 = pts[i - 1] + dir * wait
			draw_line(p, p + out * (TICK + 1.5), dark, 7.0, true)
			draw_line(p, p + out * TICK, c, 4.0, true)
			if not solid:
				draw_line(p - dir * TICK_GAP * 0.3, p + dir * TICK_GAP * 0.3, c, WIDTH - 2.0, true)
			wait += TICK_GAP
		wait -= leg.length()
	_draw_label(pts, c, title)


func _draw_arrow(o: GroupOrder, from: Vector2, c: Color, title: String) -> void:
	var cells: PackedVector2Array = way(o, from)
	var tip: Vector2 = _px(cells[cells.size() - 1])
	var dark: Color = Color(DARK, c.a * 0.8)
	if cells.size() == 2 and from.distance_to(cells[1]) <= ARRIVED_CELLS:
		draw_arc(tip, 11.0, 0.0, TAU, 28, dark, 7.0, true)
		draw_arc(tip, 11.0, 0.0, TAU, 28, c, 4.0, true)
		_draw_label(PackedVector2Array([tip]), c, title)
		return
	var pts: PackedVector2Array = _to_screen(smooth(cells))
	var full: float = _length(pts)
	pts = _cut(pts, minf(START_CELLS * _cell_px * _view.screen_scale(), full * 0.3))
	var head: float = minf(HEAD, full * 0.4)
	pts.reverse()
	pts = _cut(pts, head * 0.9)
	pts.reverse()
	var dir: Vector2 = (tip - pts[pts.size() - 1]).normalized()
	var neck: Vector2 = tip - dir * head
	var wing: Vector2 = dir.orthogonal() * head * 0.6
	draw_polyline(pts, dark, WIDTH + 3.0, true)
	draw_colored_polygon(PackedVector2Array([neck + wing * 1.2 - dir * 2.0, tip + dir * 3.0, neck - wing * 1.2 - dir * 2.0]), dark)
	draw_polyline(pts, c, WIDTH, true)
	draw_colored_polygon(PackedVector2Array([neck + wing, tip, neck - wing]), c)
	_draw_label(pts, c, title)


## The label halfway along the part of `pts` that is on screen, moved down
## when another one is there already.
func _draw_label(pts: PackedVector2Array, c: Color, title: String) -> void:
	var screen: Rect2 = Rect2(Vector2.ZERO, get_viewport_rect().size).grow(-20.0)
	var seen: PackedVector2Array = PackedVector2Array()
	for i: int in pts.size():
		# Long straight legs have no points of their own in between.
		var steps: int = 1 if i == 0 else 8
		for k: int in range(1, steps + 1):
			var p: Vector2 = pts[i] if i == 0 else pts[i - 1].lerp(pts[i], float(k) / steps)
			if screen.has_point(p):
				seen.append(p)
	if seen.is_empty():
		return
	var font: Font = UiTheme.text_font()
	var words: Vector2 = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE)
	var box: Rect2 = Rect2(seen[seen.size() / 2] - Vector2(words.x * 0.5 + 7.0, 11.0), Vector2(words.x + 14.0, 22.0))
	for tries: int in 6:
		var free: bool = true
		for other: Rect2 in _labels:
			if other.intersects(box):
				box.position.y = other.end.y + 2.0
				free = false
		if free:
			break
	_labels.append(box)
	draw_rect(box, Color(DARK, 0.88))
	draw_rect(box, c, false, 2.0)
	draw_string(font, Vector2(box.position.x + 7.0, box.position.y + 16.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, UiTheme.TEXT)


func _px(cell: Vector2) -> Vector2:
	return _view.world_to_screen(cell * _cell_px)


func _to_screen(cells: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for c: Vector2 in cells:
		out.append(_px(c))
	return out


static func _length(pts: PackedVector2Array) -> float:
	var sum: float = 0.0
	for i: int in range(1, pts.size()):
		sum += pts[i - 1].distance_to(pts[i])
	return sum


## `pts` without its first `length` pixels.
static func _cut(pts: PackedVector2Array, length: float) -> PackedVector2Array:
	for i: int in range(1, pts.size()):
		var d: float = pts[i - 1].distance_to(pts[i])
		if length < d:
			var out: PackedVector2Array = PackedVector2Array([pts[i - 1].lerp(pts[i], length / d)])
			out.append_array(pts.slice(i))
			return out
		length -= d
	return pts.slice(pts.size() - 1)
