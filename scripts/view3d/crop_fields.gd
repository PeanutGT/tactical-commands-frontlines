class_name CropFields
extends RefCounted
## Fields of standing crops as turned rectangles, for drawing them with
## straight edges inside their hedges (3D view only; the simulation goes by
## cells). Found from their cells just as tools/lay_hedges.py does.

## Headings tools/paint_ground.py turns fields to (degrees), in the order
## lay_hedges.py tries them, so that both settle on the same one.
const TURNS: Array[float] = [-20, -18, -12, -10, -6, 0, 6, 10, 12, 18, 20]
## Texels per cell of `image`; the grain ends this far inside the hedge (cells).
const FINE: int = 4
const INSET: float = 0.15

## Turned rectangles: the middle of each, half its length and width, heading.
var middles: PackedVector2Array = PackedVector2Array()
var halves: PackedVector2Array = PackedVector2Array()
var turns: PackedFloat32Array = PackedFloat32Array()
## Field of each crop cell, -1 elsewhere.
var field_at: PackedInt32Array = PackedInt32Array()

var _w: int
var _h: int


func _init(terrain: PackedInt32Array, width: int, height: int) -> void:
	_w = width
	_h = height
	field_at.resize(terrain.size())
	field_at.fill(-1)
	var on: PackedByteArray = PackedByteArray()
	on.resize(terrain.size())
	for i: int in terrain.size():
		on[i] = 1 if terrain[i] == Terrain.Type.CROPS else 0
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(terrain.size())
	for i: int in terrain.size():
		if on[i] == 1 and seen[i] == 0:
			var cells: PackedInt32Array = WaterFlow.fill(PackedInt32Array([i]), on, seen, width, height)
			for c: int in cells:
				field_at[c] = middles.size()
			_fit(cells)


func _fit(cells: PackedInt32Array) -> void:
	var mid: Vector2 = Vector2.ZERO
	for c: int in cells:
		mid += Vector2(c % _w + 0.5, c / _w + 0.5)
	mid /= cells.size()
	var best: float = -1.0
	var half: Vector2 = Vector2.ONE
	var turn: float = 0.0
	for deg: float in TURNS:
		var along: Vector2 = Vector2.from_angle(deg_to_rad(deg))
		var sum: Vector2 = Vector2.ZERO
		var sum2: Vector2 = Vector2.ZERO
		var at: PackedVector2Array = PackedVector2Array()
		for c: int in cells:
			var d: Vector2 = Vector2(c % _w + 0.5, c / _w + 0.5) - mid
			var q: Vector2 = Vector2(d.dot(along), d.dot(along.orthogonal()))
			at.append(q)
			sum += q
			sum2 += q * q
		# A rectangle's sides from how far its cells spread.
		var spread: Vector2 = sum2 / cells.size() - (sum / cells.size()) * (sum / cells.size())
		var size: Vector2 = Vector2(sqrt(12.0 * spread.x), sqrt(12.0 * spread.y)) * 0.5
		var inside: int = 0
		for q: Vector2 in at:
			inside += 1 if absf(q.x) <= size.x and absf(q.y) <= size.y else 0
		var fit: float = inside / maxf(4.0 * size.x * size.y, cells.size())
		if fit > best:
			best = fit
			half = size
			turn = deg_to_rad(deg)
	middles.append(mid)
	halves.append(half)
	turns.append(turn)


## How far `p` lies inside field `f` (cells), negative outside.
func depth(f: int, p: Vector2) -> float:
	var q: Vector2 = (p - middles[f]).rotated(-turns[f]).abs()
	return minf(halves[f].x - q.x, halves[f].y - q.y) - INSET


## How deep each spot lies in standing crops: 0.5 at the edge, 1 half a cell in.
func image() -> Image:
	var data: PackedByteArray = PackedByteArray()
	data.resize(_w * FINE * _h * FINE)
	for f: int in middles.size():
		var reach: float = halves[f].length() + 1.0
		var lo: Vector2i = Vector2i(((middles[f] - Vector2(reach, reach)) * FINE).floor()).maxi(0)
		var hi: Vector2i = Vector2i(((middles[f] + Vector2(reach, reach)) * FINE).ceil()).min(Vector2i(_w, _h) * FINE)
		for y: int in range(lo.y, hi.y):
			for x: int in range(lo.x, hi.x):
				var at: int = y * _w * FINE + x
				data[at] = maxi(data[at], int(clampf(0.5 + depth(f, Vector2(x + 0.5, y + 0.5) / FINE), 0.0, 1.0) * 255.0))
	return Image.create_from_data(_w * FINE, _h * FINE, false, Image.FORMAT_R8, data)
