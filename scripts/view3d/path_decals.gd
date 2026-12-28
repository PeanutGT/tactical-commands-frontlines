class_name PathDecals
extends Node2D
## Move paths of the selected units, drawn in world pixels into the 3D
## view's decal texture (on the decal visibility layer only); the 2D view
## draws its own in UnitLayer, so this stays empty there.

## On screen, whatever the zoom.
const WIDTH_PX: float = 3.0
## Ring round where a squad or vehicle is going.
const GOAL_CELLS: float = 0.5

var active: bool = false
## World pixels per screen pixel.
var px: float = 1.0

var _layer: UnitLayer
var _style: StylePack


func setup(layer: UnitLayer, style: StylePack) -> void:
	_layer = layer
	_style = style


func _process(_delta: float) -> void:
	if active and _layer != null:
		queue_redraw()


func _draw() -> void:
	if not active or _layer == null or _layer.sim == null:
		return
	var s: float = float(_style.cell_px)
	var width: float = WIDTH_PX * px
	var c: Color = Color(_style.order_marker, 0.85)
	for g: Array in _layer.arrow_lines(s):
		UnitLayer.draw_arrow(self, g[0], g[1], Color(UnitLayer.ATTACK_MOVE, 0.35), s * 0.6)
	var gone: Dictionary[int, bool] = PendingOrders.replaced(_layer.sim, GameMap.Side.PLAYER)
	for id: int in _layer.selected:
		if gone.has(id):
			continue
		var way: PackedVector2Array = route(_layer.sim, id)
		if way.size() >= 2:
			for i: int in way.size():
				way[i] *= s
			var wc: Color = Color(UnitLayer.ATTACK_MOVE, 0.85) if _layer.sim.world_orders.attacking(id) else c
			draw_polyline(way, wc, width)
			draw_arc(way[way.size() - 1], s * GOAL_CELLS, 0.0, TAU, 48, wc, width)
		if _layer.sim.world_unit(id) != null:
			_draw_legs(id, way, s, c, width)
			continue
		var u: SimUnit = _layer.sim.unit(id)
		if u == null or not u.is_moving():
			continue
		var pts: PackedVector2Array = PackedVector2Array([_layer.world_pos(u)])
		for i: int in range(u.path_index, u.path.size()):
			pts.append((Vector2(u.path[i]) + Vector2(0.5, 0.5)) * s)
		var col: Color = Color(UnitLayer.ATTACK_MOVE, 0.85) if u.attack_move else c
		if pts.size() >= 2:
			draw_polyline(pts, col, width)
			draw_circle(pts[pts.size() - 1], width * 1.7, col)
		# Queued moves (Shift): dashed legs with a dot at each stop.
		var at: Vector2 = pts[pts.size() - 1]
		for w: Vector3i in u.waypoints:
			var next: Vector2 = (Vector2(w.x, w.y) + Vector2(0.5, 0.5)) * s
			var wc: Color = Color(UnitLayer.ATTACK_MOVE, 0.85) if w.z == 1 else c
			draw_dashed_line(at, next, wc, width, s * 0.4)
			draw_circle(next, width * 1.7, wc)
			at = next


## Moves squad or vehicle `id` has queued after the way it is on.
func _draw_legs(id: int, way: PackedVector2Array, s: float, plain: Color, width: float) -> void:
	var k: float = s / _layer.sim.map.config.meters_per_cell
	var at: Vector2 = way[way.size() - 1] if not way.is_empty() else _layer.sim.world_cells(_layer.sim.world_unit(id)) * s
	for leg: Vector3 in _layer.sim.world_orders.legs(id):
		var next: Vector2 = Vector2(leg.x, leg.y) * k
		var c: Color = Color(UnitLayer.ATTACK_MOVE, 0.85) if leg.z > 0.0 else plain
		draw_dashed_line(at, next, c, width, s * 0.4)
		draw_circle(next, width * 1.7, c)
		at = next


## The way left for squad or vehicle `id`, in cells, from where it is to its
## goal (straight there while its path is still being looked for, or while it
## has stopped to shoot on an attack-move); empty when it is not going
## anywhere.
static func route(sim: Simulation, id: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var e: GroupUnit = sim.world_unit(id)
	var sq: Squad = e as Squad
	var v: CombatVehicle = e as CombatVehicle
	var mpc: float = sim.map.config.meters_per_cell
	if sq != null and sq.riding == null and (sq.moving or sq.needs_path):
		out.append(sq.center / mpc)
		if sq.moving:
			for i: int in range(sq.path_index, sq.path.size()):
				out.append(sq.path[i] / mpc)
		if out.size() < 2:
			out.append(sq.target / mpc)
	elif v != null and not v.dead and (v.moving or v.needs_path):
		out.append(v.ground_pos() / mpc)
		if v.moving:
			for i: int in range(v.path_index, v.path.size()):
				out.append(v.path[i] / mpc)
		if out.size() < 2:
			out.append(v.target / mpc)
	elif e != null and e.is_alive() and sim.world_orders.engaged(id):
		out.append(sim.world_cells(e))
		out.append(sim.world_orders.goal(id) / mpc)
	return out
