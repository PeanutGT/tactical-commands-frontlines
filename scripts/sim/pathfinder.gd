class_name Pathfinder
extends RefCounted
## A* over the cell grid for ground units, 8 directions. The cost of a step is
## the time it takes: length × (half the step on each cell ÷ its terrain speed),
## ÷ 0.7 when it climbs a ramp. Cliffs and impassable terrain are walls.

const DIAGONAL: float = 1.4142135623730951
## Fastest terrain (road); dividing the heuristic by it keeps it admissible.
const MAX_TERRAIN_SPEED: float = 1.3
const DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

var _map: GameMap
## Per movement class (0 infantry, 1 vehicle), built on first use: a bit per
## DIRS entry saying whether that step is allowed, and 1 / terrain speed.
var _step_mask: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
var _inv_speed: Array[PackedFloat64Array] = [PackedFloat64Array(), PackedFloat64Array()]
## Per movement class: which connected area each cell is in (-1 for a wall),
## so a goal in another area is swapped for the nearest cell of the start's
## own before searching (else A* visits every reachable cell). Rebuilt on
## first use after the ground changes.
var _region: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]


func _init(map: GameMap) -> void:
	_map = map


## Cells to walk through after `from`, ending at `to` (or the nearest cell in
## play when `to` is outside the playable area). When it cannot be
## reached the path ends at the reachable cell closest to it; empty when the
## unit is already there or cannot move at all.
func find_path(from: Vector2i, to: Vector2i, vehicle: bool) -> Array[Vector2i]:
	var search: Search = begin(from, to, vehicle)
	if search == null:
		return [] as Array[Vector2i]
	search.run(-1)
	return search.result()


## find_path in parts: a search that `run` moves on a number of cells at a
## time (so a long one can be spread over ticks); null when there is nothing
## to search (already there, outside the map, or an unreachable goal whose
## nearest reachable cell is `from` itself).
## `weight` above 1 leans on the straight line: far fewer cells searched,
## paths at most that much longer.
func begin(from: Vector2i, to: Vector2i, vehicle: bool, weight: float = 1.0) -> Search:
	if not _map.in_bounds(from) or from == to:
		return null
	# A goal outside the playable area can never be reached, and searching for
	# it would visit every reachable cell; aim at the nearest cell in play.
	var goal: Vector2i = _map.nearest_playable(to)
	var cls: int = 1 if vehicle else 0
	_ensure_regions(cls)
	var area: int = _region[cls][_map.index_of(from)]
	if area >= 0 and _region[cls][_map.index_of(goal)] != area:
		goal = _nearest_in(cls, area, goal)
		if goal == from:
			return null
	return Search.new(self, from, goal, cls, weight)


## `to`, or the nearest cell to it that can be reached from `from` (`to`
## itself when `from` is on ground this class cannot enter).
func reachable_near(from: Vector2i, to: Vector2i, vehicle: bool) -> Vector2i:
	var goal: Vector2i = _map.nearest_playable(to)
	var cls: int = 1 if vehicle else 0
	_ensure_regions(cls)
	var area: int = _region[cls][_map.index_of(from)] if _map.in_bounds(from) else -1
	if area < 0 or _region[cls][_map.index_of(goal)] == area:
		return goal
	return _nearest_in(cls, area, goal)


## A bit per DIRS entry saying whether that step is allowed from `cell`.
func steps_from(cell: Vector2i, vehicle: bool) -> int:
	var cls: int = 1 if vehicle else 0
	_ensure_tables(cls)
	return _step_mask[cls][_map.index_of(cell)]


## One A* search (Pathfinder.begin).
class Search:
	var _pf: Pathfinder
	var _w: int
	var _start: int
	var _goal: Vector2i
	var _goal_i: int
	var _g: PackedFloat64Array = PackedFloat64Array()
	var _came: PackedInt32Array = PackedInt32Array()
	var _closed: PackedByteArray = PackedByteArray()
	var _heap: _Heap = _Heap.new()
	var _best: int
	var _best_h: float
	var _mask: PackedByteArray
	var _inv: PackedFloat64Array
	var _elev: PackedByteArray
	var _weight: float = 1.0
	var done: bool = false
	## Cells closed by the last run.
	var spent: int = 0

	func _init(pf: Pathfinder, from: Vector2i, goal: Vector2i, cls: int, weight: float) -> void:
		_pf = pf
		_weight = weight
		var map: GameMap = pf._map
		_w = map.width
		var n: int = map.width * map.height
		_g.resize(n)
		_g.fill(INF)
		_came.resize(n)
		_came.fill(-1)
		_closed.resize(n)
		pf._ensure_tables(cls)
		_mask = pf._step_mask[cls]
		_inv = pf._inv_speed[cls]
		_elev = map.elevation
		_start = map.index_of(from)
		_goal = goal
		_goal_i = map.index_of(goal)
		_g[_start] = 0.0
		_heap.push(Pathfinder._heuristic(from, goal) * _weight, _start)
		_best = _start
		_best_h = Pathfinder._heuristic(from, goal)

	## Closes up to `budget` cells (all, when negative); true once done. The
	## heap and the heuristic are written out in the loop, which is most of
	## what orders cost; order and path are those of _Heap and _heuristic.
	func run(budget: int) -> bool:
		var left: int = budget
		spent = 0
		# Packed arrays are values: change local copies and put them back.
		var g: PackedFloat64Array = _g
		var came: PackedInt32Array = _came
		var closed: PackedByteArray = _closed
		var pri: PackedFloat64Array = _heap._pri
		var val: PackedInt32Array = _heap._val
		_g = PackedFloat64Array()
		_came = PackedInt32Array()
		_closed = PackedByteArray()
		_heap._pri = PackedFloat64Array()
		_heap._val = PackedInt32Array()
		var steps: PackedInt32Array = PackedInt32Array()
		for d: Vector2i in DIRS:
			steps.append(d.y * _w + d.x)
		var size: int = val.size()
		while size > 0 and left != 0:
			# Pop.
			var cur: int = val[0]
			size -= 1
			var lp: float = pri[size]
			var lv: int = val[size]
			pri.resize(size)
			val.resize(size)
			if size > 0:
				var i: int = 0
				while true:
					var m: int = 2 * i + 1
					if m >= size:
						break
					var mp: float = pri[m]
					if m + 1 < size:
						var rp: float = pri[m + 1]
						if rp < mp or (rp == mp and val[m + 1] < val[m]):
							m += 1
							mp = rp
					if mp < lp or (mp == lp and val[m] < lv):
						pri[i] = mp
						val[i] = val[m]
						i = m
					else:
						break
				pri[i] = lp
				val[i] = lv
			if closed[cur] == 1:
				continue
			left -= 1
			spent += 1
			closed[cur] = 1
			if cur == _goal_i:
				_best = cur
				done = true
				break
			var x: int = cur % _w
			var y: int = cur / _w
			var dx: int = absi(x - _goal.x)
			var dy: int = absi(y - _goal.y)
			var h: float = (float(dx - dy) + DIAGONAL * float(dy) if dx > dy else float(dy - dx) + DIAGONAL * float(dx)) / MAX_TERRAIN_SPEED
			if h < _best_h:
				_best_h = h
				_best = cur
			var bits: int = _mask[cur]
			var inv: float = _inv[cur]
			var level: int = _elev[cur]
			var gone: float = g[cur]
			for k: int in 8:
				if bits & (1 << k) == 0:
					continue
				var ni: int = cur + steps[k]
				if closed[ni] == 1:
					continue
				var t: float = (DIAGONAL if k >= 4 else 1.0) * 0.5 * (inv + _inv[ni])
				if _elev[ni] > level:
					t /= Movement.UPHILL_FACTOR
				var cost: float = gone + t
				if cost < g[ni]:
					g[ni] = cost
					came[ni] = cur
					var to: Vector2i = DIRS[k]
					dx = absi(x + to.x - _goal.x)
					dy = absi(y + to.y - _goal.y)
					var p: float = cost + (float(dx - dy) + DIAGONAL * float(dy) if dx > dy else float(dy - dx) + DIAGONAL * float(dx)) / MAX_TERRAIN_SPEED * _weight
					# Push.
					pri.append(p)
					val.append(ni)
					var i: int = size
					size += 1
					while i > 0:
						var up: int = (i - 1) >> 1
						var pp: float = pri[up]
						if p < pp or (p == pp and ni < val[up]):
							pri[i] = pp
							val[i] = val[up]
							i = up
						else:
							break
					pri[i] = p
					val[i] = ni
		_g = g
		_came = came
		_closed = closed
		_heap._pri = pri
		_heap._val = val
		if size == 0:
			done = true
		return done

	## The cells after the start up to the goal, or the reachable cell
	## closest to it.
	func result() -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		var i: int = _best
		while i != _start:
			out.append(Vector2i(i % _w, i / _w))
			i = _came[i]
		out.reverse()
		return out


## Time (in plain-cell units) to step between two neighbouring cells.
func step_cost(from: Vector2i, to: Vector2i, vehicle: bool) -> float:
	var length: float = DIAGONAL if from.x != to.x and from.y != to.y else 1.0
	var t: float = length * 0.5 * (1.0 / Movement.terrain_speed(_map, from, vehicle) + 1.0 / Movement.terrain_speed(_map, to, vehicle))
	if Movement.uphill(_map, from, to):
		t /= Movement.UPHILL_FACTOR
	return t


## Total cost of a path as returned by find_path, starting at `from`.
func path_cost(from: Vector2i, path: Array[Vector2i], vehicle: bool) -> float:
	var total: float = 0.0
	var prev: Vector2i = from
	for c: Vector2i in path:
		total += step_cost(prev, c, vehicle)
		prev = c
	return total


## Builds the lookup tables for both movement classes now rather than on the
## first order (about 1 s on a 128×128 map, 2.3 s on 192×192).
func prepare() -> void:
	_ensure_tables(0)
	_ensure_tables(1)


## Takes over the tables of `other`, a finder on the same ground that has been
## kept up to date, instead of building them (seconds on a large map).
func share_tables(other: Pathfinder) -> void:
	# Copies of the packed arrays themselves: a list only holds references.
	for cls: int in 2:
		_step_mask[cls] = other._step_mask[cls].duplicate()
		_inv_speed[cls] = other._inv_speed[cls].duplicate()
		_region[cls] = other._region[cls].duplicate()


## Re-reads the ground around `cells` after it changed (a bridge fell or was
## rebuilt).
func refresh(cells: Array[Vector2i]) -> void:
	for cls: int in 2:
		if _step_mask[cls].is_empty():
			continue
		# Packed arrays are values: change a local copy and put it back.
		var mask: PackedByteArray = _step_mask[cls]
		var inv: PackedFloat64Array = _inv_speed[cls]
		_step_mask[cls] = PackedByteArray()
		_inv_speed[cls] = PackedFloat64Array()
		# Steps shut (a bridge fell) may part an area; steps opened (a house
		# fell) only add to one, or join two.
		var opened: Dictionary[int, bool] = {}
		var shut: bool = false
		for c: Vector2i in cells:
			for y: int in range(-1, 2):
				for x: int in range(-1, 2):
					var n: Vector2i = c + Vector2i(x, y)
					if _map.in_bounds(n):
						var i: int = _map.index_of(n)
						var had: int = mask[i]
						var stood: bool = inv[i] != INF
						inv[i] = _inv_of(n, cls == 1)
						mask[i] = _mask_of(n, cls == 1)
						var stands: bool = inv[i] != INF
						if (stood and not stands) or (stood and had & ~mask[i] != 0):
							shut = true
						elif stands and (not stood or mask[i] != had):
							opened[i] = true
		_step_mask[cls] = mask
		_inv_speed[cls] = inv
		if shut or not _open_in_regions(cls, opened):
			_region[cls] = PackedInt32Array()


## Adds the cells of `opened` (indices) to the areas they now touch; false
## when that joins two areas, which takes labelling them all again.
func _open_in_regions(cls: int, opened: Dictionary[int, bool]) -> bool:
	if _region[cls].is_empty() or opened.is_empty():
		return true
	var region: PackedInt32Array = _region[cls]
	_region[cls] = PackedInt32Array()
	var mask: PackedByteArray = _step_mask[cls]
	for i: int in opened:
		if region[i] != -1:
			continue
		# The new cells that hang together with this one, and the area next to them.
		var patch: PackedInt32Array = PackedInt32Array([i])
		var seen: Dictionary[int, bool] = {i: true}
		var label: int = -1
		var at: int = 0
		while at < patch.size():
			var cur: int = patch[at]
			at += 1
			for k: int in DIRS.size():
				if mask[cur] & (1 << k) == 0:
					continue
				var ni: int = cur + DIRS[k].y * _map.width + DIRS[k].x
				if region[ni] != -1:
					if label != -1 and region[ni] != label:
						return false
					label = region[ni]
				elif not seen.has(ni):
					seen[ni] = true
					patch.append(ni)
		if label == -1:
			return false  # An area of its own: rare enough to label them all.
		for c: int in patch:
			region[c] = label
	# A way opened between two cells that could be stood on before.
	for i: int in opened:
		for k: int in DIRS.size():
			if mask[i] & (1 << k) != 0 and region[i + DIRS[k].y * _map.width + DIRS[k].x] != region[i]:
				return false
	_region[cls] = region
	return true


func _ensure_tables(cls: int) -> void:
	if not _step_mask[cls].is_empty():
		return
	var vehicle: bool = cls == 1
	var n: int = _map.width * _map.height
	var mask: PackedByteArray = PackedByteArray()
	mask.resize(n)
	var inv: PackedFloat64Array = PackedFloat64Array()
	inv.resize(n)
	for i: int in n:
		var cell: Vector2i = Vector2i(i % _map.width, i / _map.width)
		inv[i] = _inv_of(cell, vehicle)
		mask[i] = _mask_of(cell, vehicle)
	_step_mask[cls] = mask
	_inv_speed[cls] = inv


func _inv_of(cell: Vector2i, vehicle: bool) -> float:
	var speed: float = Movement.terrain_speed(_map, cell, vehicle)
	return 1.0 / speed if speed > 0.0 else INF


## A bit per DIRS entry saying whether that step is allowed.
func _mask_of(cell: Vector2i, vehicle: bool) -> int:
	var bits: int = 0
	for k: int in DIRS.size():
		if Movement.can_step(_map, cell, cell + DIRS[k], vehicle):
			bits |= 1 << k
	return bits


## Labels the connected areas of class `cls` (flood fill over allowed steps).
func _ensure_regions(cls: int) -> void:
	if not _region[cls].is_empty():
		return
	_ensure_tables(cls)
	var mask: PackedByteArray = _step_mask[cls]
	var inv: PackedFloat64Array = _inv_speed[cls]
	var w: int = _map.width
	var n: int = w * _map.height
	var region: PackedInt32Array = PackedInt32Array()
	region.resize(n)
	region.fill(-1)
	var offs: PackedInt32Array = PackedInt32Array()
	for d: Vector2i in DIRS:
		offs.append(d.y * w + d.x)
	var stack: PackedInt32Array = PackedInt32Array()
	var label: int = 0
	for i: int in n:
		if region[i] != -1 or inv[i] == INF:
			continue
		region[i] = label
		stack.append(i)
		while not stack.is_empty():
			var cur: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			var bits: int = mask[cur]
			for k: int in 8:
				if bits & (1 << k) != 0:
					var ni: int = cur + offs[k]
					if region[ni] == -1:
						region[ni] = label
						stack.append(ni)
		label += 1
	_region[cls] = region


## The cell of area `area` nearest `to` (rings outwards).
func _nearest_in(cls: int, area: int, to: Vector2i) -> Vector2i:
	var region: PackedInt32Array = _region[cls]
	var w: int = _map.width
	var h: int = _map.height
	for r: int in range(1, maxi(w, h)):
		var best: Vector2i = Vector2i(-1, -1)
		var best_d: int = -1
		for y: int in range(maxi(to.y - r, 0), mini(to.y + r, h - 1) + 1):
			var step: int = 1 if absi(y - to.y) == r else 2 * r
			var x: int = to.x - r
			while x <= to.x + r:
				if x >= 0 and x < w and region[y * w + x] == area:
					var d: int = (x - to.x) * (x - to.x) + (y - to.y) * (y - to.y)
					if best_d < 0 or d < best_d:
						best_d = d
						best = Vector2i(x, y)
				x += step
		if best_d >= 0:
			return best
	return to


static func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var dx: int = absi(a.x - b.x)
	var dy: int = absi(a.y - b.y)
	return (float(maxi(dx, dy) - mini(dx, dy)) + DIAGONAL * float(mini(dx, dy))) / MAX_TERRAIN_SPEED


## Binary min-heap of (priority, cell index); ties go to the lower index so the
## search order, and therefore the path, is deterministic.
class _Heap:
	var _pri: PackedFloat64Array = PackedFloat64Array()
	var _val: PackedInt32Array = PackedInt32Array()

	func is_empty() -> bool:
		return _val.is_empty()

	func push(priority: float, value: int) -> void:
		_pri.append(priority)
		_val.append(value)
		var i: int = _val.size() - 1
		while i > 0:
			var parent: int = (i - 1) / 2
			if not _less(i, parent):
				break
			_swap(i, parent)
			i = parent

	func pop() -> int:
		var top: int = _val[0]
		var last: int = _val.size() - 1
		_swap(0, last)
		_pri.resize(last)
		_val.resize(last)
		var i: int = 0
		while true:
			var l: int = 2 * i + 1
			var r: int = l + 1
			var m: int = i
			if l < last and _less(l, m):
				m = l
			if r < last and _less(r, m):
				m = r
			if m == i:
				break
			_swap(i, m)
			i = m
		return top

	func _less(a: int, b: int) -> bool:
		return _pri[a] < _pri[b] or (_pri[a] == _pri[b] and _val[a] < _val[b])

	func _swap(a: int, b: int) -> void:
		var p: float = _pri[a]
		_pri[a] = _pri[b]
		_pri[b] = p
		var v: int = _val[a]
		_val[a] = _val[b]
		_val[b] = v
