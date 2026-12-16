class_name WorksLayer
extends Node2D
## Field works in the 2D view: trenches as dark zigzags, wire as a coil
## along its run, MG nests as a horseshoe of sandbags and observation posts
## as a small tower seen from above. Redrawn only when the map changes.

const TRENCH: Color = Color(0.16, 0.13, 0.09, 0.9)
const TRENCH_EDGE: Color = Color(0.45, 0.37, 0.24, 0.9)
const WIRE: Color = Color(0.12, 0.12, 0.11)
const SANDBAG: Color = Color(0.62, 0.54, 0.37)
const SANDBAG_EDGE: Color = Color(0.3, 0.25, 0.16)
const POST: Color = Color(0.42, 0.31, 0.19)
const POST_ROOF: Color = Color(0.3, 0.22, 0.13)

var _map: GameMap
var _px: float = 20.0


func setup(map: GameMap, style: StylePack) -> void:
	_map = map
	_px = float(style.cell_px)
	queue_redraw()


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	if _map == null:
		return
	for i: int in _map.works.size():
		var kind: int = _map.works[i]
		if kind == Works.Type.NONE:
			continue
		var c: Vector2i = Vector2i(i % _map.width, i / _map.width)
		var mid: Vector2 = (Vector2(c) + Vector2(0.5, 0.5)) * _px
		match kind:
			Works.Type.TRENCH:
				_draw_trench(c, mid)
			Works.Type.WIRE:
				_draw_wire(c, mid)
			Works.Type.MG_NEST:
				_draw_nest(mid)
			Works.Type.OBS_POST:
				_draw_post(mid)


## A ditch joined to its trench neighbours, with a lighter spoil edge.
func _draw_trench(c: Vector2i, mid: Vector2) -> void:
	var joined: bool = false
	for d: Vector2i in Pathfinder.DIRS:
		var n: Vector2i = c + d
		if _map.in_bounds(n) and _map.works_at(n) == Works.Type.TRENCH:
			joined = true
			var to: Vector2 = mid + Vector2(d) * _px * 0.5
			draw_line(mid, to, TRENCH_EDGE, _px * 0.42)
			draw_line(mid, to, TRENCH, _px * 0.26)
	draw_circle(mid, _px * 0.21, TRENCH_EDGE)
	draw_circle(mid, _px * 0.13, TRENCH)
	if not joined:
		draw_line(mid - Vector2(_px * 0.35, 0), mid + Vector2(_px * 0.35, 0), TRENCH, _px * 0.26)


## Loops of wire along the run (WorksLayer3D's angle) and two pickets.
func _draw_wire(c: Vector2i, mid: Vector2) -> void:
	var along: Vector2 = Vector2.from_angle(Works3D.wire_angle(_map, c))
	var across: Vector2 = along.orthogonal()
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = 16
	for s: int in steps + 1:
		var t: float = float(s) / steps
		var a: float = t * 3.0 * TAU
		pts.append(mid + along * (t - 0.5) * _px + across * sin(a) * _px * 0.18 + along * cos(a) * _px * 0.06)
	draw_polyline(pts, WIRE, maxf(_px * 0.05, 1.0), true)
	for k: float in [-0.45, 0.45]:
		draw_circle(mid + along * k * _px, _px * 0.06, WIRE)


## Sandbags in a horseshoe open to the north.
func _draw_nest(mid: Vector2) -> void:
	var r: float = _px * 0.36
	for s: int in 8:
		if s == 6:
			continue
		var a: float = TAU * s / 8.0
		var p: Vector2 = mid + Vector2.from_angle(a) * r
		draw_set_transform(p, a + PI * 0.5)
		var bag: Rect2 = Rect2(Vector2(-_px * 0.13, -_px * 0.07), Vector2(_px * 0.26, _px * 0.14))
		draw_rect(bag, SANDBAG)
		draw_rect(bag, SANDBAG_EDGE, false, 1.0)
	draw_set_transform(Vector2.ZERO)
	draw_circle(mid, _px * 0.06, SANDBAG_EDGE)


## Four legs and a square roof with its ridge lines.
func _draw_post(mid: Vector2) -> void:
	var h: float = _px * 0.3
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		draw_circle(mid + corner * h * 1.15, _px * 0.05, POST_ROOF)
	var roof: Rect2 = Rect2(mid - Vector2(h, h), Vector2(h, h) * 2.0)
	draw_rect(roof, POST)
	draw_line(roof.position, roof.end, POST_ROOF, 1.0)
	draw_line(Vector2(roof.end.x, roof.position.y), Vector2(roof.position.x, roof.end.y), POST_ROOF, 1.0)
	draw_rect(roof, POST_ROOF, false, 1.5)
