class_name MapPreview
extends Control
## A map seen from above in the minimap's flat colours, with both HQs and the
## points, as large as the control allows.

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
	var k: float = minf(size.x / part.size.x, size.y / part.size.y)
	var area: Rect2 = Rect2((size - part.size * k) * 0.5, part.size * k)
	draw_texture_rect_region(_tex, area, part)
	draw_rect(area, UiTheme.EDGE, false, 1.0)
	for p: CellGroup in _map.pois:
		var at: Vector2 = area.position + (p.center - part.position) * k
		draw_circle(at, 5.0, UiTheme.GRAPHITE)
		draw_circle(at, 3.5, UiTheme.UNKNOWN)
	for hq: CellGroup in _map.hqs:
		var box: Rect2 = Rect2(area.position + (hq.center - part.position) * k - Vector2.ONE * HQ_PX * 0.5, Vector2.ONE * HQ_PX)
		draw_rect(box.grow(2.0), UiTheme.GRAPHITE)
		draw_rect(box, UiTheme.side_color(hq.owner))
