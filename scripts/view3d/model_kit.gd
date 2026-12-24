class_name ModelKit
extends RefCounted
## Builds one low-poly mesh out of convex parts (boxes, tapered boxes,
## extruded profiles, cylinders), flat shaded, for the unit models
## (UnitModels). Metres: x across, y up, z forward. Every vertex carries its
## paint in COLOR, and in UV its mask (x: 1 side's colour, -1 camouflage) and
## how far the walk cycle swings it, -1..1 (y); shaders/unit_model.gdshader
## reads both.

## Lower ends of a part are darkened to this, which sets parts apart when
## seen from high above.
const FOOT_SHADE: float = 0.72

var _paint: Color = Color.WHITE
var _mask: float = 0.0
var _swing: float = 0.0
var _verts: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _colors: PackedColorArray = PackedColorArray()
var _uvs: PackedVector2Array = PackedVector2Array()


## Paint of the parts added next: `mask` 1 is all in the side's colour and
## -1 in its camouflage (`color` is then the brightness), 0 keeps `color`.
func paint(color: Color, mask: float = 0.0) -> ModelKit:
	_paint = color
	_mask = mask
	return self


func swing(amount: float) -> ModelKit:
	_swing = amount
	return self


## Box of `size` around `center`.
func box(center: Vector3, size: Vector3) -> ModelKit:
	return taper(center - Vector3(0.0, size.y * 0.5, 0.0), Vector2(size.x, size.z), Vector2(size.x, size.z), size.y)


## Box standing on `foot`, `bottom` (x, z) wide at its foot and `top` at its
## top, the top moved `lean` forward.
func taper(foot: Vector3, bottom: Vector2, top: Vector2, height: float, lean: float = 0.0) -> ModelKit:
	var ring_a: PackedVector3Array = _rect(foot, bottom)
	var ring_b: PackedVector3Array = _rect(foot + Vector3(0.0, height, lean), top)
	return _loft(ring_a, ring_b)


## Side view `profile` (z, y points of a convex outline) extruded across
## from x0 to x1.
func profile(points: PackedVector2Array, x0: float, x1: float) -> ModelKit:
	var a: PackedVector3Array = PackedVector3Array()
	var b: PackedVector3Array = PackedVector3Array()
	for p: Vector2 in points:
		a.append(Vector3(x0, p.y, p.x))
		b.append(Vector3(x1, p.y, p.x))
	return _loft(a, b)


## Round bar from `a` to `b` with `sides` faces, `end_radius` at `b` (-1:
## the same as at `a`).
func bar(a: Vector3, b: Vector3, radius: float, sides: int = 6, end_radius: float = -1.0) -> ModelKit:
	var along: Vector3 = (b - a).normalized()
	var u: Vector3 = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var v: Vector3 = along.cross(u)
	var r2: float = radius if end_radius < 0.0 else end_radius
	var ring_a: PackedVector3Array = PackedVector3Array()
	var ring_b: PackedVector3Array = PackedVector3Array()
	for i: int in sides:
		var t: float = TAU * (i + 0.5) / sides
		var d: Vector3 = u * cos(t) + v * sin(t)
		ring_a.append(a + d * radius)
		ring_b.append(b + d * r2)
	return _loft(ring_a, ring_b)


## Triangles so far.
func triangles() -> int:
	return _verts.size() / 3


func build() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _rect(c: Vector3, size: Vector2) -> PackedVector3Array:
	var h: Vector2 = size * 0.5
	return PackedVector3Array([c + Vector3(-h.x, 0, -h.y), c + Vector3(h.x, 0, -h.y), c + Vector3(h.x, 0, h.y), c + Vector3(-h.x, 0, h.y)])


## Convex solid between two outlines of the same number of points.
func _loft(a: PackedVector3Array, b: PackedVector3Array) -> ModelKit:
	var mid: Vector3 = Vector3.ZERO
	var low: float = INF
	var high: float = -INF
	for p: Vector3 in a + b:
		mid += p
		low = minf(low, p.y)
		high = maxf(high, p.y)
	mid /= a.size() + b.size()
	var n: int = a.size()
	for i: int in n:
		var j: int = (i + 1) % n
		_face(a[i], a[j], b[j], mid, low, high)
		_face(a[i], b[j], b[i], mid, low, high)
	for i: int in range(1, n - 1):
		_face(a[0], a[i], a[i + 1], mid, low, high)
		_face(b[0], b[i], b[i + 1], mid, low, high)
	return self


## One triangle, wound to face away from the solid's middle `mid` (Godot's
## front faces are clockwise).
func _face(p: Vector3, q: Vector3, r: Vector3, mid: Vector3, low: float, high: float) -> void:
	var normal: Vector3 = (q - p).cross(r - p)
	if normal.length_squared() < 1e-10:
		return
	normal = normal.normalized()
	var out: bool = normal.dot((p + q + r) / 3.0 - mid) > 0.0
	if not out:
		normal = -normal
	for v: Vector3 in ([p, r, q] if out else [p, q, r]) as Array[Vector3]:
		_verts.append(v)
		_normals.append(normal)
		var k: float = lerpf(FOOT_SHADE, 1.0, (v.y - low) / (high - low)) if high > low else 1.0
		_colors.append(Color(_paint.r * k, _paint.g * k, _paint.b * k))
		_uvs.append(Vector2(_mask, _swing))
