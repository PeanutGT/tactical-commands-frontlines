class_name SpatialHash
extends RefCounted
## Uniform bucket grid over the map, in metres, rebuilt in one pass each tick.
## Points are kept as one sorted list of (bucket, index) keys, so a rebuild
## costs the number of points, not the number of buckets, and a bucket is
## found by binary search. Answers "which points are within r of here"
## without looking at every point. Points are indices into the array given to
## build(); points off the map go into the edge bucket.

const INDEX_BITS: int = 24

var cell_m: float = 25.0
var cols: int = 1
var rows: int = 1

## bucket << INDEX_BITS | point index, sorted.
var _keys: PackedInt64Array = PackedInt64Array()
var _pos: PackedVector2Array = PackedVector2Array()


func _init(world_size_m: Vector2, p_cell_m: float) -> void:
	cell_m = p_cell_m
	cols = maxi(1, ceili(world_size_m.x / cell_m))
	rows = maxi(1, ceili(world_size_m.y / cell_m))


## Replaces the stored points. `skip[i] != 0` leaves point i out (empty `skip`
## keeps all).
func build(points: PackedVector2Array, skip: PackedByteArray = PackedByteArray()) -> void:
	_pos = points
	var n: int = points.size()
	var use_skip: bool = skip.size() == n
	_keys.resize(n)
	var k: int = 0
	for i: int in n:
		if use_skip and skip[i] != 0:
			continue
		_keys[k] = (_bucket_of(points[i]) << INDEX_BITS) | i
		k += 1
	_keys.resize(k)
	_keys.sort()


## Appends to `out` every stored point within `radius` metres of `center`.
func query(center: Vector2, radius: float, out: PackedInt32Array) -> void:
	var r2: float = radius * radius
	var x0: int = clampi(floori((center.x - radius) / cell_m), 0, cols - 1)
	var x1: int = clampi(floori((center.x + radius) / cell_m), 0, cols - 1)
	var y0: int = clampi(floori((center.y - radius) / cell_m), 0, rows - 1)
	var y1: int = clampi(floori((center.y + radius) / cell_m), 0, rows - 1)
	var mask: int = (1 << INDEX_BITS) - 1
	for by: int in range(y0, y1 + 1):
		# Buckets x0..x1 of one row are consecutive keys.
		var lo: int = _keys.bsearch((by * cols + x0) << INDEX_BITS)
		var hi: int = _keys.bsearch((by * cols + x1 + 1) << INDEX_BITS)
		for k: int in range(lo, hi):
			var i: int = _keys[k] & mask
			if _pos[i].distance_squared_to(center) <= r2:
				out.append(i)


func _bucket_of(p: Vector2) -> int:
	var bx: int = clampi(floori(p.x / cell_m), 0, cols - 1)
	var by: int = clampi(floori(p.y / cell_m), 0, rows - 1)
	return by * cols + bx
