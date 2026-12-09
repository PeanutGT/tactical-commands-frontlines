class_name TrackMarks
extends Node2D
## Tread marks behind tracked vehicles in the 3D view, drawn in world pixels
## into the decal texture (decal visibility layer only), fading out over
## Units3D.TRAIL_SEC. The 2D view has no marks (its tracks animate instead).

const COLOR: Color = Color(0.12, 0.1, 0.07, 0.38)
## A mark's length and width, in cells.
const LENGTH: float = 0.26
const WIDTH: float = 0.09

var active: bool = false
var _units: Units3D
var _px: float = 20.0


func setup(units: Units3D, style: StylePack) -> void:
	_units = units
	_px = float(style.cell_px)


func _process(_delta: float) -> void:
	if active and _units != null:
		queue_redraw()


func _draw() -> void:
	if not active or _units == null:
		return
	for t: Array in _units.trails:
		var a: float = 1.0 - float(t[3]) / Units3D.TRAIL_SEC
		var c: Color = Color(COLOR, COLOR.a * a)
		var along: Vector2 = Vector2.from_angle(float(t[1]))
		var across: Vector2 = along.orthogonal() * float(t[2])
		var mid: Vector2 = t[0]
		for side: float in [-1.0, 1.0]:
			var q: Vector2 = (mid + across * side) * _px
			draw_line(q - along * LENGTH * 0.5 * _px, q + along * LENGTH * 0.5 * _px, c, WIDTH * _px)
