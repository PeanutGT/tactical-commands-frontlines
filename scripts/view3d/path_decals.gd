class_name PathDecals
extends Node2D
## Move paths of the selected units, drawn in world pixels into the 3D
## view's decal texture (on the decal visibility layer only); the 2D view
## draws its own in UnitLayer, so this stays empty there.

const WIDTH: float = 3.0

var active: bool = false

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
	var c: Color = Color(_style.order_marker, 0.7)
	for id: int in _layer.selected:
		var u: SimUnit = _layer.sim.unit(id)
		if u == null or not u.is_moving():
			continue
		var pts: PackedVector2Array = PackedVector2Array([_layer.world_pos(u)])
		for i: int in range(u.path_index, u.path.size()):
			pts.append((Vector2(u.path[i]) + Vector2(0.5, 0.5)) * s)
		if pts.size() >= 2:
			draw_polyline(pts, c, WIDTH)
			draw_circle(pts[pts.size() - 1], WIDTH * 1.5, c)
