class_name SpatialHash
extends RefCounted
## Uniform bucket grid over the map, in metres, rebuilt in one pass each tick
## (counting sort: no per-bucket arrays to clear). Answers "which points are
## within r of here" without looking at every point. Points are indices into
## the array given to build(); points off the map go into the edge bucket.

var cell_m: float = 25.0
var cols: int = 1
var rows: int = 1

## Bucket of each point, its start in _order, and points sorted by bucket.
var _bucket: PackedInt32Array = PackedInt32Array()
var _start: PackedInt32Array = PackedInt32Array()
var _order: PackedInt32Array = PackedInt32Array()
var _pos: PackedVector2Array = PackedVector2Array()


func _init(world_size_m: Vector2, p_cell_m: float) -> void:
	cell_m = p_cell_m
	cols = maxi(1, ceili(world_size_m.x / cell_m))
	rows = maxi(1, ceili(world_size_m.y / cell_m))
	_start.resize(cols * rows + 1)


## Replaces the stored points. `skip[i] != 0` leaves point i out (empty `skip`
## keeps all).
func build(points: PackedVector2Array, skip: PackedByteArray = PackedByteArray()) -> void:
	_pos = points
	var n: int = points.size()
	var use_skip: bool = skip.size() == n
	_bucket.resize(n)
	_start.fill(0)
	for i: int in n:
		if use_skip and skip[i] != 0:
			_bucket[i] = -1
			continue
		var b: int = _bucket_of(points[i])
		_bucket[i] = b
		_start[b + 1] += 1
	for b: int in range(1, _start.size()):
		_start[b] += _start[b - 1]
	_order.resize(_start[_start.size() - 1])
	var fill: PackedInt32Array = _start.duplicate()
	for i: int in n:
		var b: int = _bucket[i]
		if b < 0:
			continue
		_order[fill[b]] = i
		fill[b] += 1


## Appends to `out` every stored point within `radius` metres of `center`.
func query(center: Vector2, radius: float, out: PackedInt32Array) -> void:
	var r2: float = radius * radius
	var x0: int = clampi(floori((center.x - radius) / cell_m), 0, cols - 1)
	var x1: int = clampi(floori((center.x + radius) / cell_m), 0, cols - 1)
	var y0: int = clampi(floori((center.y - radius) / cell_m), 0, rows - 1)
	var y1: int = clampi(floori((center.y + radius) / cell_m), 0, rows - 1)
	for by: int in range(y0, y1 + 1):
		for bx: int in range(x0, x1 + 1):
			var b: int = by * cols + bx
			for k: int in range(_start[b], _start[b + 1]):
				var i: int = _order[k]
				if _pos[i].distance_squared_to(center) <= r2:
					out.append(i)


func _bucket_of(p: Vector2) -> int:
	var bx: int = clampi(floori(p.x / cell_m), 0, cols - 1)
	var by: int = clampi(floori(p.y / cell_m), 0, rows - 1)
	return by * cols + bx
