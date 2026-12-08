class_name TerrainMesher
extends RefCounted
## Builds the mesh arrays of one terrain chunk from a HeightField: a top face
## per cell on its four corners, a wall wherever the ground next door ends
## lower (cliffs, the map edge), and boxes for buildings and bridge decks.
## UV holds the cell coordinates (the shader paints by them); vertex colour R
## holds the surface Kind / 255. Triangles wind clockwise seen from outside.

enum Kind { GROUND, CLIFF, ROOF, WALL, DECK_SIDE }

## Map edge walls go down to this height.
const SKIRT_Y: float = -0.6
## Edge k of a cell runs from corner k to corner (k + 1) % 4; its outward
## neighbour and that neighbour's matching corners (same points, other cell).
const EDGE_STEP: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const EDGE_NORMAL: Array[Vector3] = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]
## For edge k: which corners of the neighbour sit at our corners k and k + 1.
const NEIGHBOUR_CORNER: Array[Vector2i] = [Vector2i(3, 2), Vector2i(0, 3), Vector2i(1, 0), Vector2i(2, 1)]

var verts: PackedVector3Array = PackedVector3Array()
var normals: PackedVector3Array = PackedVector3Array()
var uvs: PackedVector2Array = PackedVector2Array()
var colors: PackedColorArray = PackedColorArray()


## Mesh arrays (Mesh.ARRAY_MAX long) for the cells in `rect`.
static func build(field: HeightField, rect: Rect2i) -> Array:
	var m: TerrainMesher = TerrainMesher.new()
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			m._cell(field, Vector2i(x, y))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = m.verts
	arrays[Mesh.ARRAY_NORMAL] = m.normals
	arrays[Mesh.ARRAY_TEX_UV] = m.uvs
	arrays[Mesh.ARRAY_COLOR] = m.colors
	return arrays


func _cell(field: HeightField, c: Vector2i) -> void:
	var g: Array[Vector3] = []
	for k: int in 4:
		var o: Vector2i = c + HeightField.CORNERS[k]
		g.append(Vector3(o.x, field.corner(c, k), o.y))
	_quad(g, Kind.GROUND)
	for k: int in 4:
		var n: Vector2i = c + EDGE_STEP[k]
		var a: Vector3 = g[k]
		var b: Vector3 = g[(k + 1) % 4]
		var na: float = SKIRT_Y
		var nb: float = SKIRT_Y
		if n.x >= 0 and n.y >= 0 and n.x < field.width and n.y < field.height:
			na = field.corner(n, NEIGHBOUR_CORNER[k].x)
			nb = field.corner(n, NEIGHBOUR_CORNER[k].y)
		if a.y > na + 0.001 or b.y > nb + 0.001:
			_wall(a, b, minf(na, a.y), minf(nb, b.y), EDGE_NORMAL[k], Kind.CLIFF)
	if field.is_building(c):
		_box(field, c, g, field.roof_height(c), Kind.ROOF, Kind.WALL, func(n: Vector2i) -> bool: return field.is_building(n))
	elif field.is_bridge(c):
		var deck: float = maxf(maxf(g[0].y, g[1].y), maxf(g[2].y, g[3].y)) + ViewMath3D.DECK_H
		_box(field, c, g, deck, Kind.GROUND, Kind.DECK_SIDE, func(n: Vector2i) -> bool: return field.is_bridge(n))


## A flat top at `top` over the cell, with side walls down to its ground
## except towards a neighbour for which `joined` is true.
func _box(field: HeightField, c: Vector2i, g: Array[Vector3], top: float, top_kind: Kind, side_kind: Kind, joined: Callable) -> void:
	var t: Array[Vector3] = []
	for p: Vector3 in g:
		t.append(Vector3(p.x, top, p.z))
	_quad(t, top_kind)
	for k: int in 4:
		var n: Vector2i = c + EDGE_STEP[k]
		if n.x >= 0 and n.y >= 0 and n.x < field.width and n.y < field.height and joined.call(n):
			continue
		_wall(t[k], t[(k + 1) % 4], g[k].y, g[(k + 1) % 4].y, EDGE_NORMAL[k], side_kind)


## Two triangles over corners in CORNERS order (clockwise seen from above).
func _quad(p: Array[Vector3], kind: Kind) -> void:
	var n: Vector3 = (p[2] - p[0]).cross(p[1] - p[0]).normalized()
	if n.y < 0.0:
		n = -n
	for i: int in [0, 1, 2, 0, 2, 3]:
		_vertex(p[i], n, Vector2(p[i].x, p[i].z), kind)


## A wall hanging from the top edge a -> b down to heights `a_low`, `b_low`,
## facing `n`. UV: x along the wall, y the height.
func _wall(a: Vector3, b: Vector3, a_low: float, b_low: float, n: Vector3, kind: Kind) -> void:
	var al: Vector3 = Vector3(a.x, a_low, a.z)
	var bl: Vector3 = Vector3(b.x, b_low, b.z)
	var ua: float = a.x + a.z
	var ub: float = b.x + b.z
	# Seen from outside, a -> b runs right to left along the top, so a, bl, b
	# and a, al, bl wind clockwise.
	_vertex(a, n, Vector2(ua, -a.y), kind)
	_vertex(bl, n, Vector2(ub, -b_low), kind)
	_vertex(b, n, Vector2(ub, -b.y), kind)
	_vertex(a, n, Vector2(ua, -a.y), kind)
	_vertex(al, n, Vector2(ua, -a_low), kind)
	_vertex(bl, n, Vector2(ub, -b_low), kind)


func _vertex(p: Vector3, n: Vector3, uv: Vector2, kind: Kind) -> void:
	verts.append(p)
	normals.append(n)
	uvs.append(uv)
	colors.append(Color(float(kind) / 255.0, 0.0, 0.0, 1.0))
