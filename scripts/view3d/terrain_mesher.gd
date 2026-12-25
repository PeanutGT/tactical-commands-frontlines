class_name TerrainMesher
extends RefCounted
## Builds the mesh arrays of one terrain chunk from a HeightField: one face per
## plain cell, FINE × FINE faces per cell at a cliff or a river, walls down the
## map's edge, and a groove for trenches (field works). Buildings are models
## (Scenery3D), bridges stand on their own (Bridges3D). UV holds the cell
## coordinates; vertex colour R holds the surface Kind / 255. Triangles wind
## clockwise seen from outside.

## CLIFF: cut earth at the map's edge. PAINTED: bridges, whose
## vertices bring their own paint in COLOR.gba.
enum Kind { GROUND, CLIFF, PAINTED, TRENCH, SPOIL }

## Map edge walls go down to this height.
const SKIRT_Y: float = -0.6
## A trench cell is split into 3 × 3 parts at these fractions of the cell; the
## middle part is dug, and so is each edge or corner part that leads to a
## neighbouring trench cell, so trenches join up (diagonals too).
const TRENCH_SPLIT: Array[float] = [0.0, 0.3, 0.7, 1.0]
## Trench depth below the ground, in cells (a height level is 0.6).
const TRENCH_DEPTH: float = 0.22
## Edge k of a cell runs from corner k to corner (k + 1) % 4; its outward
## neighbour and that neighbour's matching corners (same points, other cell).
const EDGE_STEP: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const EDGE_NORMAL: Array[Vector3] = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]

var verts: PackedVector3Array = PackedVector3Array()
var normals: PackedVector3Array = PackedVector3Array()
var uvs: PackedVector2Array = PackedVector2Array()
var colors: PackedColorArray = PackedColorArray()
var indices: PackedInt32Array = PackedInt32Array()


## Mesh arrays (Mesh.ARRAY_MAX long) for the cells in `rect`.
static func build(field: HeightField, rect: Rect2i) -> Array:
	var m: TerrainMesher = TerrainMesher.new()
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			m._cell(field, Vector2i(x, y))
	return m.arrays()


func arrays() -> Array:
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_COLOR] = colors
	out[Mesh.ARRAY_INDEX] = indices
	return out


func _cell(field: HeightField, c: Vector2i) -> void:
	var fine: bool = field.is_fine(c)
	if field.is_trench(c):
		_trench(field, c)
	elif fine:
		_fine_top(field, c)
	else:
		var at: int = verts.size()
		for k: int in 4:
			var o: Vector2i = c + HeightField.CORNERS[k]
			verts.append(Vector3(o.x, field.corner(c, k), o.y))
			normals.append(field.grid_normal(o.x, o.y))
			uvs.append(Vector2(o))
			colors.append(Color(0.0, 0.0, 0.0, 1.0))
		for i: int in [0, 1, 2, 0, 2, 3]:
			indices.append(at + i)
	for k: int in 4:
		if field.has(c + EDGE_STEP[k]):
			continue
		# The map ends here: cut earth down to SKIRT_Y.
		var parts: int = HeightField.FINE if fine else 1
		var from: Vector2 = Vector2(HeightField.CORNERS[k])
		var to: Vector2 = Vector2(HeightField.CORNERS[(k + 1) % 4])
		for n: int in parts:
			var a: Vector2 = from.lerp(to, float(n) / parts)
			var b: Vector2 = from.lerp(to, float(n + 1) / parts)
			_wall(Vector3(c.x + a.x, field.height_in(c, a.x, a.y), c.y + a.y), Vector3(c.x + b.x, field.height_in(c, b.x, b.y), c.y + b.y),
				SKIRT_Y, SKIRT_Y, EDGE_NORMAL[k], Kind.CLIFF)


func _fine_top(field: HeightField, c: Vector2i) -> void:
	const F: int = HeightField.FINE
	var at: int = verts.size()
	for v: int in F + 1:
		for u: int in F + 1:
			var px: int = c.x * F + u
			var py: int = c.y * F + v
			var p: Vector2 = Vector2(px, py) / F
			verts.append(Vector3(p.x, field.fine_height(px, py), p.y))
			normals.append(field.fine_normal(px, py))
			uvs.append(p)
			colors.append(Color(0.0, 0.0, 0.0, 1.0))
	for v: int in F:
		for u: int in F:
			var i: int = at + v * (F + 1) + u
			var j: int = i + F + 1
			# Split along the flatter diagonal, so cliff faces stay smooth.
			if absf(verts[i].y - verts[j + 1].y) <= absf(verts[i + 1].y - verts[j].y):
				indices.append_array([i, i + 1, j + 1, i, j + 1, j])
			else:
				indices.append_array([i, i + 1, j, i + 1, j + 1, j])


## The cell's top as 3 × 3 parts, the dug ones lowered by TRENCH_DEPTH, with
## walls down into the groove wherever a dug part meets ground left standing.
func _trench(field: HeightField, c: Vector2i) -> void:
	for j: int in 3:
		for i: int in 3:
			var p: Array[Vector3] = []
			for k: int in 4:
				var o: Vector2i = HeightField.CORNERS[k]
				var u: float = TRENCH_SPLIT[i + o.x]
				var v: float = TRENCH_SPLIT[j + o.y]
				p.append(Vector3(c.x + u, field.height_in(c, u, v), c.y + v))
			if not dug(field, c, i, j):
				_quad(p, Kind.SPOIL)
				continue
			var low: Array[Vector3] = []
			for q: Vector3 in p:
				low.append(q - Vector3(0.0, TRENCH_DEPTH, 0.0))
			_quad(low, Kind.TRENCH)
			for k: int in 4:
				var s: Vector2i = Vector2i(i, j) + EDGE_STEP[k]
				var nc: Vector2i = c + Vector2i(floori(s.x / 3.0), floori(s.y / 3.0))
				if dug(field, nc, posmod(s.x, 3), posmod(s.y, 3)):
					continue
				# Seen from the ground left standing, this edge runs the other way.
				var a: Vector3 = p[(k + 1) % 4]
				var b: Vector3 = p[k]
				_wall(a, b, a.y - TRENCH_DEPTH, b.y - TRENCH_DEPTH, -EDGE_NORMAL[k], Kind.TRENCH)


## Whether part (i, j) of `c`'s 3 × 3 split is dug out.
static func dug(field: HeightField, c: Vector2i, i: int, j: int) -> bool:
	if not field.has(c) or not field.is_trench(c):
		return false
	if i == 1 and j == 1:
		return true
	var d: Vector2i = Vector2i(i - 1, j - 1)
	if field.has(c + d) and field.is_trench(c + d):
		return true
	if d.x != 0 and d.y != 0:
		return false
	# An edge part also leads to a trench cell diagonally beyond it, so a
	# diagonal run is dug as a connected staircase.
	for e: int in [-1, 1]:
		var n: Vector2i = c + d + (Vector2i(e, 0) if d.x == 0 else Vector2i(0, e))
		if field.has(n) and field.is_trench(n):
			return true
	return false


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
	indices.append(verts.size() - 1)
