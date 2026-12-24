class_name CoverIndex
extends RefCounted
## Finds a map's cover objects by place: every BUCKET_M square lists the
## objects that shield some of it (CoverObject.half_extent), as indices into
## GameMap.cover_objects. Shared by CoverField (cover) and Scenery (damage).

const BUCKET_M: float = 25.0
const NONE: PackedInt32Array = []

## Objects it was made from.
var count: int = 0

var _buckets: Dictionary[Vector2i, PackedInt32Array] = {}


func _init(objects: Array[CoverObject]) -> void:
	count = objects.size()
	for k: int in count:
		var o: CoverObject = objects[k]
		var reach: Vector2 = o.half_extent()
		var lo: Vector2i = Vector2i(((o.pos - reach) / BUCKET_M).floor())
		var hi: Vector2i = Vector2i(((o.pos + reach) / BUCKET_M).floor())
		for y: int in range(lo.y, hi.y + 1):
			for x: int in range(lo.x, hi.x + 1):
				_buckets[Vector2i(x, y)] = _with(_buckets.get(Vector2i(x, y), NONE), k)


## Objects shielding some of the square `p_m` is in.
func at(p_m: Vector2) -> PackedInt32Array:
	return _buckets.get(Vector2i((p_m / BUCKET_M).floor()), NONE)


## Objects within about `radius_m` of `p_m` (some more than once).
func about(p_m: Vector2, radius_m: float) -> PackedInt32Array:
	return within(Rect2(p_m - Vector2.ONE * radius_m, Vector2.ONE * radius_m * 2.0))


## Objects in or near `box` (metres; some more than once).
func within(box: Rect2) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if _buckets.is_empty():
		return out
	var lo: Vector2i = Vector2i((box.position / BUCKET_M).floor())
	var hi: Vector2i = Vector2i((box.end / BUCKET_M).floor())
	for y: int in range(lo.y, hi.y + 1):
		for x: int in range(lo.x, hi.x + 1):
			out.append_array(_buckets.get(Vector2i(x, y), NONE))
	return out


static func _with(list: PackedInt32Array, k: int) -> PackedInt32Array:
	var out: PackedInt32Array = list.duplicate()
	out.append(k)
	return out
