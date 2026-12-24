class_name RoadLines
extends RefCounted
## Roads of a map as smooth lines, for drawing them (3D view only): a main road
## runs where two road cells lie side by side, along the line between them, a
## lane along the middle of its single cells. The stair steps are drawn out of
## the lines, and `image` holds how far each spot lies from them, so the shader
## draws every road at its own width. The simulation goes by cells.

## Widths roads are drawn at, in cells (20 m): real ones (8, 4 and 4.5 m) times
## Soldiers3D.CAR_SCALE. A heavy tank is drawn 0.9 cells wide: two pass on a
## main road, one fills a lane.
const MAIN_WIDTH: float = 1.8
const LANE_WIDTH: float = 0.9
const STREET_WIDTH: float = 1.0

## Texels per cell of `image`, and the distance (cells) that is full white.
const FINE: int = 4
const REACH: float = 1.4
## Rounds of smoothing, and how far a point may drift (cells).
const ROUNDS: int = 30
const DRIFT: float = 0.8
## A lane with this many house cells within STREET_REACH is a paved street.
const STREET_HOUSES: int = 4
const STREET_REACH: int = 3
const STREET_ROUNDS: int = 40
## Longest step of a main road, and the fewest points of one.
const STEP: int = 3
const MIN_MAIN: int = 10

## Points of the lines in cells, whether each lies on a main road, how much of a
## street it is (0..1), and pairs of points joined by a stretch of road.
var points: PackedVector2Array = PackedVector2Array()
var main: PackedByteArray = PackedByteArray()
var street: PackedFloat32Array = PackedFloat32Array()
var links: PackedInt32Array = PackedInt32Array()

var _w: int
var _h: int
## Neighbours of each point.
var _next: Array[PackedInt32Array] = []


## `road` and `house` mark the cells of roads and buildings; `places` are
## groups of cells roads run into without crossing them (points, HQs).
func _init(road: PackedByteArray, house: PackedByteArray, places: Array[CellGroup], width: int, height: int) -> void:
	_w = width
	_h = height
	# A main road's points are the corners shared by four road cells.
	var corner: Dictionary[int, int] = {}
	var covered: PackedByteArray = PackedByteArray()
	covered.resize(road.size())
	for y: int in height - 1:
		for x: int in width - 1:
			var i: int = y * width + x
			if road[i] == 1 and road[i + 1] == 1 and road[i + width] == 1 and road[i + width + 1] == 1:
				corner[i] = _add(Vector2(x + 1, y + 1), true)
				for k: int in [i, i + 1, i + width, i + width + 1]:
					covered[k] = 1
	_join_corners(road, corner)
	_demote_short()
	var lane: Dictionary[int, int] = {}
	for i: int in road.size():
		if road[i] == 1 and covered[i] == 0:
			lane[i] = _add(Vector2(i % width + 0.5, i / width + 0.5), false)
	_join_lanes(road, corner, lane)
	for g: CellGroup in places:
		_join_place(g)
	_find_streets(house)
	_smooth()


## Joins the corners along each main road, over the steps it makes too: any two
## up to STEP apart with road between and no short way round, nearest first.
func _join_corners(road: PackedByteArray, corner: Dictionary[int, int]) -> void:
	var offsets: Array[Vector2i] = []
	for y: int in range(0, STEP + 1):
		for x: int in range(-STEP, STEP + 1):
			if y > 0 or x > 0:
				offsets.append(Vector2i(x, y))
	offsets.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	for o: Vector2i in offsets:
		for i: int in corner:
			var x: int = i % _w + o.x
			var n: int = i + o.y * _w + o.x
			if x < 0 or x >= _w or not corner.has(n):
				continue
			var a: int = corner[i]
			var b: int = corner[n]
			if o.length_squared() == 1 or (_paved_between(road, points[a], points[b]) and not _near(a, b, 6)):
				_join(a, b)


func _paved_between(road: PackedByteArray, a: Vector2, b: Vector2) -> bool:
	for k: int in range(1, 8):
		var p: Vector2 = a.lerp(b, k / 8.0)
		if not (_on(road, Vector2i((p + Vector2(0.2, 0.2)).floor())) or _on(road, Vector2i((p - Vector2(0.2, 0.2)).floor()))):
			return false
	return true


## Whether `b` is reached from `a` in `hops` links or fewer.
func _near(a: int, b: int, hops: int) -> bool:
	var seen: Dictionary[int, bool] = {a: true}
	var edge: PackedInt32Array = PackedInt32Array([a])
	for h: int in hops:
		var on: PackedInt32Array = PackedInt32Array()
		for i: int in edge:
			for n: int in _next[i]:
				if n == b:
					return true
				if not seen.has(n):
					seen[n] = true
					on.append(n)
		edge = on
	return false


## Main roads of fewer than MIN_MAIN points are thick spots of a lane.
func _demote_short() -> void:
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(points.size())
	for i: int in points.size():
		if seen[i] == 1:
			continue
		seen[i] = 1
		var group: PackedInt32Array = PackedInt32Array([i])
		var k: int = 0
		while k < group.size():
			for n: int in _next[group[k]]:
				if seen[n] == 0:
					seen[n] = 1
					group.append(n)
			k += 1
		if group.size() < MIN_MAIN:
			for n: int in group:
				main[n] = 0


func _join_lanes(road: PackedByteArray, corner: Dictionary[int, int], lane: Dictionary[int, int]) -> void:
	for i: int in lane:
		var c: Vector2i = Vector2i(i % _w, i / _w)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var n: Vector2i = c + d
			if not _on(road, n):
				continue
			# Corner to corner only where no cell leads round.
			if d.x != 0 and d.y != 0 and (_on(road, c + Vector2i(d.x, 0)) or _on(road, c + Vector2i(0, d.y))):
				continue
			var k: int = n.y * _w + n.x
			if lane.has(k):
				if k > i:
					_join(lane[i], lane[k])
				continue
			var best: int = -1
			for at: int in [k, k - 1, k - _w, k - _w - 1]:
				if corner.has(at) and (best < 0 or points[corner[at]].distance_squared_to(points[lane[i]]) < points[best].distance_squared_to(points[lane[i]])):
					best = corner[at]
			if best >= 0 and not _next[lane[i]].has(best):
				_join(lane[i], best)


## Roads that end at a point or an HQ run on to its middle.
func _join_place(g: CellGroup) -> void:
	var ends: PackedInt32Array = PackedInt32Array()
	for i: int in points.size():
		if _next[i].size() > 1:
			continue
		for c: Vector2i in g.cells:
			if points[i].distance_to(Vector2(c) + Vector2(0.5, 0.5)) < 1.7:
				ends.append(i)
				break
	if ends.is_empty():
		return
	var on_main: bool = false
	for i: int in ends:
		on_main = on_main or main[i] == 1
	var mid: int = _add(g.center, on_main)
	for i: int in ends:
		_join(i, mid)


## How much of a street each point is, evened out along the road so that it
## does not change its paving at every house.
func _find_streets(house: PackedByteArray) -> void:
	street.resize(points.size())
	for i: int in points.size():
		street[i] = 1.0 if _is_street(house, points[i]) else 0.0
	for r: int in STREET_ROUNDS:
		var was: PackedFloat32Array = street.duplicate()
		for i: int in points.size():
			var sum: float = was[i]
			for n: int in _next[i]:
				sum += was[n]
			street[i] = sum / (_next[i].size() + 1)
	for i: int in points.size():
		street[i] = smoothstep(0.42, 0.58, street[i])


## R = distance to the nearest main road, G = to the nearest lane (1 = REACH
## or more), B = how much of a paved street that lane is.
func image() -> Image:
	var w: int = _w * FINE
	var h: int = _h * FINE
	var data: PackedByteArray = PackedByteArray()
	data.resize(w * h * 4)
	for i: int in w * h:
		data[i * 4] = 255
		data[i * 4 + 1] = 255
	for k: int in range(0, links.size(), 2):
		var a: Vector2 = points[links[k]]
		var b: Vector2 = points[links[k + 1]]
		var channel: int = 0 if main[links[k]] == 1 and main[links[k + 1]] == 1 else 1
		var town: int = int((street[links[k]] + street[links[k + 1]]) * 127.5)
		var lo: Vector2i = Vector2i(((a.min(b) - Vector2(REACH, REACH)) * FINE).floor()).maxi(0)
		var hi: Vector2i = Vector2i(((a.max(b) + Vector2(REACH, REACH)) * FINE).ceil()).min(Vector2i(w, h))
		var way: Vector2 = b - a
		var len2: float = maxf(way.length_squared(), 0.0001)
		for y: int in range(lo.y, hi.y):
			for x: int in range(lo.x, hi.x):
				var p: Vector2 = Vector2(x + 0.5, y + 0.5) / FINE - a
				var d: int = int((p - way * clampf(p.dot(way) / len2, 0.0, 1.0)).length() / REACH * 255.0)
				var at: int = (y * w + x) * 4 + channel
				if d < data[at]:
					data[at] = d
					if channel == 1:
						data[at + 1] = town
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)


func _is_street(house: PackedByteArray, at: Vector2) -> bool:
	var n: int = 0
	var c: Vector2i = Vector2i(at)
	for y: int in range(maxi(0, c.y - STREET_REACH), mini(_h, c.y + STREET_REACH + 1)):
		for x: int in range(maxi(0, c.x - STREET_REACH), mini(_w, c.x + STREET_REACH + 1)):
			n += house[y * _w + x]
	return n >= STREET_HOUSES


func _on(cells: PackedByteArray, c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _w and c.y < _h and cells[c.y * _w + c.x] == 1


func _add(p: Vector2, on_main: bool) -> int:
	points.append(p)
	main.append(1 if on_main else 0)
	_next.append(PackedInt32Array())
	return points.size() - 1


func _join(a: int, b: int) -> void:
	links.append(a)
	links.append(b)
	_next[a].append(b)
	_next[b].append(a)


## Draws every point towards the middle of its neighbours; ends stay put.
func _smooth() -> void:
	var from: PackedVector2Array = points.duplicate()
	for r: int in ROUNDS:
		var was: PackedVector2Array = points.duplicate()
		for i: int in points.size():
			if _next[i].size() < 2:
				continue
			var sum: Vector2 = Vector2.ZERO
			for n: int in _next[i]:
				sum += was[n]
			points[i] = from[i] + (was[i].lerp(sum / _next[i].size(), 0.5) - from[i]).limit_length(DRIFT)
