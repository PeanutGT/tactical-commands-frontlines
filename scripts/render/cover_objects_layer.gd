class_name CoverObjectsLayer
extends Node2D
## Cover objects (map format v3) in the 2D view, seen from above: each one a
## box of its size and turn in its kind's colour, with a darker outline.

const FILL: Array[Color] = [
	Color(0.62, 0.6, 0.55),   # low wall
	Color(0.45, 0.42, 0.38),  # ruin
	Color(0.22, 0.4, 0.17),   # hedge
	Color(0.27, 0.2, 0.13),   # trench
	Color(0.68, 0.6, 0.42),   # sandbag
]
const EDGE: Color = Color(0.1, 0.09, 0.07, 0.8)

var _map: GameMap
## World px per metre.
var _k: float = 1.0


func setup(map: GameMap, style: StylePack) -> void:
	_map = map
	_k = float(style.cell_px) / map.config.meters_per_cell
	visible = not map.cover_objects.is_empty()
	queue_redraw()


func _draw() -> void:
	if _map == null:
		return
	for o: CoverObject in _map.cover_objects:
		var pts: PackedVector2Array = corners(o, _k)
		draw_colored_polygon(pts, FILL[o.kind])
		pts.append(pts[0])
		draw_polyline(pts, EDGE, 1.0)


## The object's four corners in world px (`k` px per metre), clockwise.
static func corners(o: CoverObject, k: float) -> PackedVector2Array:
	var along: Vector2 = Vector2.from_angle(deg_to_rad(o.rot_deg)) * o.length_m * 0.5
	var across: Vector2 = Vector2(-along.y, along.x).normalized() * o.depth_m * 0.5
	var c: Vector2 = o.pos
	return PackedVector2Array([(c - along - across) * k, (c + along - across) * k, (c + along + across) * k, (c - along + across) * k])
