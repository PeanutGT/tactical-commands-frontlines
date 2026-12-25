class_name Viewer
extends RefCounted
## Whose eyes a picture is drawn with: one side's (GameMap.Side), under its
## fog, or ALL for somebody watching the match, who sees everything. Only
## the view asks; Vision itself, and so both AIs, knows nothing of ALL.

const ALL: int = -1

static var _clear: PackedByteArray = PackedByteArray()


## Vision.Fog per cell, row-major.
static func fog(v: Vision, side: int) -> PackedByteArray:
	if side != ALL:
		return v.fog[side]
	var n: int = v.map.width * v.map.height
	if _clear.size() != n:
		_clear.resize(n)
		_clear.fill(Vision.Fog.VISIBLE)
	return _clear


static func cell_visible(v: Vision, side: int, cell: Vector2i) -> bool:
	return side == ALL or v.cell_visible(side, cell)


static func sees(v: Vision, side: int, u: SimUnit) -> bool:
	return side == ALL or v.sees(side, u)


## Squad or vehicle `id` of `owner_side`.
static func sees_id(v: Vision, side: int, id: int, owner_side: int) -> bool:
	return side == ALL or v.sees_id(side, id, owner_side)


static func drones(v: Vision, side: int) -> Array:
	return v.drones[side] if side != ALL else v.drones[0] + v.drones[1]


## Whether what belongs to `side` is the viewer's own.
static func owns(viewer: int, side: int) -> bool:
	return viewer == ALL or viewer == side
