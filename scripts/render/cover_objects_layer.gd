class_name CoverObjectsLayer
extends Node2D
## Cover objects (map format v3) in the 2D view, seen from above: each one a
## box of its size and turn in its kind's colour, with a darker outline; a
## broken one fades into the ground.

const FILL: Array[Color] = [
	Color(0.62, 0.6, 0.55),   # low wall
	Color(0.45, 0.42, 0.38),  # ruin
	Color(0.22, 0.4, 0.17),   # hedge
	Color(0.27, 0.2, 0.13),   # trench
	Color(0.68, 0.6, 0.42),   # sandbag
	Color(0.55, 0.55, 0.53),  # rock
	Color(0.42, 0.29, 0.17),  # log
	Color(0.5, 0.37, 0.23),   # fence
	Color(0.6, 0.46, 0.27),   # crates
	Color(0.7, 0.23, 0.17),   # fuel
	Color(0.82, 0.68, 0.3),   # hay
	Color(0.35, 0.47, 0.6),   # car
]
const EDGE: Color = Color(0.1, 0.09, 0.07, 0.8)
const BROKEN_ALPHA: float = 0.35

var _map: GameMap
var _scenery: Scenery
var _broken_seen: int = 0
## World px per metre.
var _k: float = 1.0


func setup(map: GameMap, style: StylePack) -> void:
	_map = map
	_scenery = null
	_k = float(style.cell_px) / map.config.meters_per_cell
	visible = not map.cover_objects.is_empty()
	queue_redraw()


## Follows what breaks in the match.
func start_match(scenery: Scenery) -> void:
	_scenery = scenery
	_broken_seen = 0
	queue_redraw()


func _process(_delta: float) -> void:
	if _scenery != null and _scenery.broken_log.size() != _broken_seen:
		_broken_seen = _scenery.broken_log.size()
		queue_redraw()


func _draw() -> void:
	if _map == null:
		return
	for o: CoverObject in _map.cover_objects:
		var pts: PackedVector2Array = corners(o, _k)
		if o.broken:
			draw_colored_polygon(pts, Color(FILL[o.kind], BROKEN_ALPHA))
			continue
		draw_colored_polygon(pts, FILL[o.kind])
		pts.append(pts[0])
		draw_polyline(pts, EDGE, 1.0)


## The object's four corners in world px (`k` px per metre), clockwise.
static func corners(o: CoverObject, k: float) -> PackedVector2Array:
	var along: Vector2 = Vector2.from_angle(deg_to_rad(o.rot_deg)) * o.length_m * 0.5
	var across: Vector2 = Vector2(-along.y, along.x).normalized() * o.depth_m * 0.5
	var c: Vector2 = o.pos
	return PackedVector2Array([(c - along - across) * k, (c + along - across) * k, (c + along + across) * k, (c - along + across) * k])
