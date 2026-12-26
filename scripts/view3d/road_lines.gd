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
const STREET_RUN: int = 14
## Main road spurs shorter than this many points are taken away.
const SPUR: int = 4
## Loops of up to this many links are one thick junction, not a way round.
const LOOP: int = 10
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
				corner[i] = -1
				for k: int in [i, i + 1, i + width, i + width + 1]:
					covered[k] = 1
	_thin(corner)
	_join_corners(road, corner)
	_prune()
	for g: CellGroup in places:
		_join_place(g, true)
	_demote_short()
	var lane: Dictionary[int, int] = {}
	for i: int in road.size():
		if road[i] == 1 and covered[i] == 0:
			lane[i] = _add(Vector2(i % width + 0.5, i / width + 0.5), false)
	_join_lanes(road, corner, lane)
	for g: CellGroup in places:
		_join_place(g, false)
	_close_loops()
	_prune()
	_run_off_map()
	_find_streets(house)
	_smooth()


## The roads a map lists itself (map.json "roads"), each drawn as its kind says.
static func from_ways(ways: Array[MapConfig.Way], width: int, height: int) -> RoadLines:
	var l: RoadLines = RoadLines.new(PackedByteArray(), PackedByteArray(), [], 0, 0)
	l._w = width
	l._h = height
	for way: MapConfig.Way in ways:
		var last: int = -1
		for p: Vector2 in way.line:
			var i: int = l._add(p, way.kind == MapConfig.WayKind.MAIN)
			l.street.append(1.0 if way.kind == MapConfig.WayKind.STREET else 0.0)
			if last >= 0:
				l._join(last, i)
			last = i
	return l


## Leaves the middle line of what is wider than a main road, layer by layer
## without breaking it or shortening its ends, then makes a point of each
## corner left.
func _thin(corner: Dictionary[int, int]) -> void:
	var busy: bool = true
	while busy:
		busy = false
		for from: int in [-_w, _w, -1, 1]:
			# One layer: what lies open to this side now.
			var rim: PackedInt32Array = PackedInt32Array()
			for i: int in corner:
				if not corner.has(i + from):
					rim.append(i)
			for i: int in rim:
				if _is_spare(corner, i):
					corner.erase(i)
					busy = true
	for i: int in corner:
		corner[i] = _add(Vector2(i % _w + 1, i / _w + 1), true)


## Whether the line holds together without corner `i`, which is no end of it.
func _is_spare(corner: Dictionary[int, int], i: int) -> bool:
	var x: int = i % _w
	if x == 0 or x >= _w - 2 or i < _w or i >= (_h - 2) * _w:
		return false
	# The eight neighbours, clockwise from the one above.
	var ring: PackedInt32Array = PackedInt32Array([-_w, 1 - _w, 1, _w + 1, _w, _w - 1, -1, -_w - 1])
	var count: int = 0
	var steps: int = 0
	for k: int in 8:
		var on: bool = corner.has(i + ring[k])
		count += 1 if on else 0
		steps += 1 if not on and corner.has(i + ring[(k + 1) % 8]) else 0
	return count >= 3 and count <= 6 and steps == 1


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
			# The point of the main road nearest to that cell of it.
			var best: int = -1
			var least: float = INF
			for at: int in _around(k):
				if not corner.has(at):
					continue
				var far: float = points[corner[at]].distance_to(Vector2(n) + Vector2(0.5, 0.5)) + 0.1 * points[corner[at]].distance_to(points[lane[i]])
				if far < least:
					least = far
					best = corner[at]
			if best >= 0 and not _next[lane[i]].has(best):
				_join(lane[i], best)


## Cells whose corner may stand for cell `k` of a main road.
func _around(k: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for y: int in range(-3, 3):
		for x: int in range(-3, 3):
			if k % _w + x >= 0 and k % _w + x < _w:
				out.append(k + y * _w + x)
	return out


## Roads that reach a point or an HQ from different sides run on through it.
## Main roads first (`on_main`); lanes that end there then meet them, or each
## other, or stop in the middle.
func _join_place(g: CellGroup, on_main: bool) -> void:
	# The nearest point of each road at the place.
	var mouths: PackedInt32Array = PackedInt32Array()
	var near: PackedInt32Array = PackedInt32Array()
	for i: int in points.size():
		if points[i].distance_to(g.center) > 8.0:
			continue
		for c: Vector2i in g.cells:
			if points[i].distance_to(Vector2(c) + Vector2(0.5, 0.5)) < 1.9:
				near.append(i)
				break
	var by_center: Callable = func(a: int, b: int) -> bool: return points[a].distance_squared_to(g.center) < points[b].distance_squared_to(g.center)
	var order: Array = Array(near)
	order.sort_custom(by_center)
	for i: int in order:
		if (main[i] == 1) != on_main or _next[i].is_empty() or (not on_main and _next[i].size() > 1):
			continue
		var known: bool = false
		for m: int in mouths:
			known = known or _near(i, m, 8)
		if not known:
			mouths.append(i)
	if mouths.size() == 2:
		_run(mouths[0], mouths[1])
		return
	if mouths.size() > 2:
		var sum: Vector2 = Vector2.ZERO
		for m: int in mouths:
			sum += points[m]
		var mid: int = _add(sum / mouths.size(), on_main)
		for m: int in mouths:
			_run(m, mid)
		return
	if mouths.is_empty() or _next[mouths[0]].size() > 1:
		return
	# One lane: on to the main road beside or across the place, if there is one.
	if not on_main:
		var best: int = -1
		for i: int in points.size():
			if main[i] == 1 and points[i].distance_to(g.center) < 5.0 and (best < 0 or points[i].distance_squared_to(points[mouths[0]]) < points[best].distance_squared_to(points[mouths[0]])):
				best = i
		if best >= 0:
			if not _near(mouths[0], best, 4):
				_run(mouths[0], best)
			return
		for i: int in order:
			if not _near(mouths[0], i, 8):
				_run(mouths[0], i)
				return
	_run(mouths[0], _add(g.center, on_main))


## A straight stretch from `a` to `b`, with a point every cell or so.
func _run(a: int, b: int) -> void:
	var steps: int = maxi(1, roundi(points[a].distance_to(points[b])))
	var last: int = a
	for k: int in range(1, steps):
		var p: int = _add(points[a].lerp(points[b], float(k) / steps), main[a] == 1 and main[b] == 1)
		_join(last, p)
		last = p
	_join(last, b)


## Takes away spurs a step or two long, left where a road is a cell too wide.
func _prune() -> void:
	for i: int in points.size():
		if _next[i].size() != 1:
			continue
		var trail: PackedInt32Array = PackedInt32Array([i])
		var at: int = _next[i][0]
		while _next[at].size() == 2 and trail.size() < SPUR:
			trail.append(at)
			at = _next[at][0] if _next[at][0] != trail[trail.size() - 2] else _next[at][1]
		if _next[at].size() < 3 or trail.size() >= SPUR:
			continue
		trail.append(at)
		for k: int in trail.size() - 1:
			_part(trail[k], trail[k + 1])


## Draws the small loops at thick junctions together into one point.
func _close_loops() -> void:
	var k: int = 0
	while k < links.size():
		var ring: PackedInt32Array = _ring(links[k], links[k + 1])
		if ring.is_empty():
			k += 2
			continue
		var mid: Vector2 = Vector2.ZERO
		var on_main: bool = false
		for i: int in ring:
			mid += points[i]
			on_main = on_main or main[i] == 1
		var hub: int = _add(mid / ring.size(), on_main)
		for i: int in ring:
			for n: int in _next[i].duplicate():
				_part(i, n)
				if not ring.has(n) and not _next[hub].has(n):
					_join(hub, n)
		k = 0


## The points of the smallest loop through the link from `a` to `b`, if it
## has at most LOOP links.
func _ring(a: int, b: int) -> PackedInt32Array:
	var from: Dictionary[int, int] = {a: a}
	var edge: PackedInt32Array = PackedInt32Array([a])
	for h: int in LOOP - 1:
		var on: PackedInt32Array = PackedInt32Array()
		for i: int in edge:
			for n: int in _next[i]:
				if from.has(n) or (i == a and n == b):
					continue
				from[n] = i
				if n == b:
					var ring: PackedInt32Array = PackedInt32Array([b])
					while ring[-1] != a:
						ring.append(from[ring[-1]])
					return ring
				on.append(n)
		edge = on
	return PackedInt32Array()


func _part(a: int, b: int) -> void:
	_next[a].remove_at(_next[a].find(b))
	_next[b].remove_at(_next[b].find(a))
	for k: int in range(0, links.size(), 2):
		if (links[k] == a and links[k + 1] == b) or (links[k] == b and links[k + 1] == a):
			links.remove_at(k + 1)
			links.remove_at(k)
			return


## Roads that end at the edge of the map run on past it.
func _run_off_map() -> void:
	for i: int in points.size():
		if _next[i].size() != 1:
			continue
		var p: Vector2 = points[i]
		var out: Vector2 = Vector2.ZERO
		if p.x < 1.6 or p.x > _w - 1.6:
			out.x = 3.0 * signf(p.x - _w * 0.5)
		if p.y < 1.6 or p.y > _h - 1.6:
			out.y = 3.0 * signf(p.y - _h * 0.5)
		if out != Vector2.ZERO:
			var from: int = i
			for k: int in 3:
				from = _next[from][0] if _next[from][0] > from or _next[from].size() < 2 else _next[from][1]
			var way: Vector2 = (p - points[from]).limit_length(1.5)
			_join(i, _add(p + (out if way.dot(out) <= 0.0 else out + way), main[i] == 1))


## Whether each stretch of lane is a street: evened out along the road, and
## never changing for less than STREET_RUN points.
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
		street[i] = 1.0 if street[i] > 0.5 else 0.0
	# Stretches of one paving, the short ones first given to what they touch.
	for least: int in [3, 6, STREET_RUN]:
		var seen: PackedByteArray = PackedByteArray()
		seen.resize(points.size())
		for i: int in points.size():
			if seen[i] == 1 or main[i] == 1:
				continue
			seen[i] = 1
			var run: PackedInt32Array = PackedInt32Array([i])
			var other: int = 0
			var k: int = 0
			while k < run.size():
				for n: int in _next[run[k]]:
					if main[n] == 1:
						continue
					if street[n] != street[i]:
						other += 1
					elif seen[n] == 0:
						seen[n] = 1
						run.append(n)
				k += 1
			if other > 0 and run.size() < least:
				var to: float = 1.0 - street[i]
				for n: int in run:
					street[n] = to
	# A lane keeps its paving up to the main road.
	for i: int in points.size():
		if main[i] == 1:
			for n: int in _next[i]:
				if main[n] == 0:
					street[i] = street[n]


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
			# A lane does not pull the main road it joins out of line.
			var sum: Vector2 = Vector2.ZERO
			var count: int = 0
			var mains: int = 0
			for n: int in _next[i]:
				mains += main[n]
			for n: int in _next[i]:
				if main[i] == 0 or mains < 2 or main[n] == 1:
					sum += was[n]
					count += 1
			points[i] = from[i] + (was[i].lerp(sum / count, 0.5) - from[i]).limit_length(DRIFT)
