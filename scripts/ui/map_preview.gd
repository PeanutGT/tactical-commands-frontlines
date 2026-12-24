class_name MapPreview
extends Control
## A map seen from above in the minimap's flat colours, with both HQs and the
## points, the player's side at the bottom, as large as the control allows.

const HQ_PX: float = 12.0

var _map: GameMap
var _tex: ImageTexture


func show_map(map: GameMap, style: StylePack) -> void:
	_map = map
	_tex = ImageTexture.create_from_image(Minimap.ground_image(map, style))
	queue_redraw()


func _draw() -> void:
	if _map == null:
		return
	var part: Rect2 = _map.play_bounds_cells(GameMap.VIEW_EDGE_M)
	var turn: float = ViewMath3D.home_yaw_of(_map)
	var cells: Vector2 = ViewMath3D.turned_extent(part.size, turn)
	var k: float = minf(size.x / cells.x, size.y / cells.y)
	var area: Rect2 = Rect2((size - cells * k) * 0.5, cells * k)
	var place: Transform2D = Minimap.placed(part, turn, area)
	draw_set_transform_matrix(place)
	draw_texture_rect_region(_tex, part, part)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_rect(area, UiTheme.EDGE, false, 1.0)
	for p: CellGroup in _map.pois:
		var at: Vector2 = place * p.center
		draw_circle(at, 5.0, UiTheme.GRAPHITE)
		draw_circle(at, 3.5, UiTheme.UNKNOWN)
	for hq: CellGroup in _map.hqs:
		var box: Rect2 = Rect2(place * hq.center - Vector2.ONE * HQ_PX * 0.5, Vector2.ONE * HQ_PX)
		draw_rect(box.grow(2.0), UiTheme.GRAPHITE)
		draw_rect(box, UiTheme.side_color(hq.owner))
