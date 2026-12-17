class_name SupplyNet
extends RefCounted
## Supply spread (docs/core_redesign.md section 11, HOI4 style): every source
## (HQ and spawn zone, field camps, held points, supply trucks, convoy
## routes; SupplySource) hands out supply that falls by
## SupplyRules.FALLOFF_PER_M per metre of cost-weighted ground (CostMap) from
## it. Each coarse cell keeps the most any source gets to it: a multi-source
## shortest-path pass (Dial's buckets) where a weaker source starts part-way
## out. A cell with SupplyRules.IN_SUPPLY_MIN or more is in supply range;
## any supply at all reaches it (connected, for control zones).
##
## Supply does not spread into coarse cells the other side controls, nor
## outside the playable area (CostMap), so cutting a road, a bridge or a
## corridor shrinks it.
##
## Cost: a pass runs every SupplyRules.PERIOD_TICKS and is spread over
## several ticks (SupplyRules.POPS_PER_TICK cells a tick); the finished pass replaces the
## last one in one go, so readers never see half a pass. The very first pass
## runs at once. A pass in progress is not thrown away when something
## changes; another pass starts as soon as it ends.
##
## A side the map gives no spawn zone (bare test scenarios) is in supply
## everywhere, so supply only matters on real battle maps.

## Neighbours in the order of _offsets; the last four are diagonal.
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
const UNREACHED: int = 1 << 30

## The shared coarse grid and its costs.
var costs: CostMap
## Bumped every time a finished pass is published, so the view knows when to
## redraw.
var revision: int = 0
## Passes finished (for tests and measurements).
var rebuilds: int = 0

var _map: GameMap
## Per side: true when the side has no spawn zone (supplied everywhere).
var _everywhere: Array[bool] = [false, false]
## Published distance (metres of cost-weighted ground from the strongest
## source's start) per padded coarse cell, per side.
var _dist: Array[PackedInt32Array] = []
## Distance at or under which a cell still gets any supply / is in supply.
var _reach: int = 0
var _in_range: int = 0
var _has_pass: bool = false
var _dirty: bool = true
var _ticks_since_start: int = 0
## Pass in progress.
var _running: bool = false
var _work: Array[PackedInt32Array] = []
var _buckets: Array = [[], []]
var _bucket_at: Array[int] = [0, 0]
var _work_side: int = 0
## Per side, padded coarse cells the side may not spread into this pass.
var _blocked: Array[PackedByteArray] = []
## Padded grid: one cell of border all round so neighbours need no bounds
## checks. Half the cost (metres x cost per metre) of the ortho / diagonal
## step out of each cell; -1 where it cannot be crossed.
var _pw: int = 0
var _ph: int = 0
var _half_o: PackedInt32Array = PackedInt32Array()
var _half_d: PackedInt32Array = PackedInt32Array()
var _offsets: PackedInt32Array = PackedInt32Array()
## View cache.
var _image_rev: Array[int] = [-1, -1]
var _images: Array[Image] = [null, null]


func _init(map: GameMap) -> void:
	_map = map
	costs = CostMap.new(map)
	_pw = costs.cols + 2
	_ph = costs.rows + 2
	var n: int = _pw * _ph
	for s: int in 2:
		var d: PackedInt32Array = PackedInt32Array()
		d.resize(n)
		d.fill(UNREACHED)
		_dist.append(d)
		var w: PackedInt32Array = PackedInt32Array()
		w.resize(n)
		_work.append(w)
		var b: PackedByteArray = PackedByteArray()
		b.resize(n)
		_blocked.append(b)
	_everywhere[GameMap.Side.PLAYER] = map.player_spawn == null
	_everywhere[GameMap.Side.ENEMY] = map.enemy_spawn == null
	for dir: Vector2i in DIRS:
		_offsets.append(dir.y * _pw + dir.x)
	_half_o.resize(n)
	_half_d.resize(n)
	_reach = _units(SupplyRules.HQ_SUPPLY)
	_in_range = _units(SupplyRules.HQ_SUPPLY - SupplyRules.IN_SUPPLY_MIN)
	_refresh_steps()


# --- Queries ------------------------------------------------------------------

## Supply `side` gets on `cell` (0 out of reach).
func amount_at(side: int, cell: Vector2i) -> float:
	if not _map.in_bounds(cell):
		return 0.0
	if _everywhere[side]:
		return SupplyRules.HQ_SUPPLY
	var d: int = _dist[side][_pad(costs.index_of_cell(cell))]
	if d > _reach:
		return 0.0
	return maxf(0.0, SupplyRules.HQ_SUPPLY - d * SupplyRules.FALLOFF_PER_M)


## Whether `cell` is in `side`'s supply range.
func in_supply(side: int, cell: Vector2i) -> bool:
	if not _map.in_bounds(cell):
		return false
	return _everywhere[side] or _dist[side][_pad(costs.index_of_cell(cell))] <= _in_range


## Whether any of `side`'s supply reaches `cell` (linked to its supply net).
func reaches(side: int, cell: Vector2i) -> bool:
	if not _map.in_bounds(cell):
		return false
	return _everywhere[side] or _dist[side][_pad(costs.index_of_cell(cell))] < _reach


## For hot loops over coarse cells (InfluenceMap): the published distance
## table of `side` on the padded grid (`pad_width` wide, coarse cell
## (cx, cy) at (cy + 1) * pad_width + cx + 1), the bound `reaches` uses,
## and whether the side has supply everywhere. Read only.
func dist_table(side: int) -> PackedInt32Array:
	return _dist[side]


func pad_width() -> int:
	return _pw


func reach_bound() -> int:
	return _reach


func everywhere(side: int) -> bool:
	return _everywhere[side]


## The supply range of `side` as an L8 image the size of the map (255 in
## range, 0 out), for the view's overlay; cached per pass.
func image(side: int) -> Image:
	if _image_rev[side] == revision and _images[side] != null:
		return _images[side]
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(costs.size())
	for ci: int in costs.size():
		bytes[ci] = 255 if _everywhere[side] or _dist[side][_pad(ci)] <= _in_range else 0
	var img: Image = Image.create_from_data(costs.cols, costs.rows, false, Image.FORMAT_L8, bytes)
	img.resize(costs.cols * costs.factor, costs.rows * costs.factor, Image.INTERPOLATE_NEAREST)
	if img.get_width() != _map.width or img.get_height() != _map.height:
		img = img.get_region(Rect2i(0, 0, _map.width, _map.height))
	_images[side] = img
	_image_rev[side] = revision
	return img


func hash_parts() -> Array:
	return [revision, _dist[0], _dist[1]]


# --- Updating -----------------------------------------------------------------

## Something sources depend on changed (a point changed hands, a convoy set
## out); a new pass starts as soon as the current one (if any) ends.
func mark_dirty() -> void:
	_dirty = true


## The ground of `cells` changed (a bridge broke or was rebuilt).
func cells_changed(cells: Array[Vector2i]) -> void:
	costs.refresh(cells)
	_refresh_steps()
	_dirty = true


## One tick. `gather` returns the sources (Array[SupplySource]) and is only
## called when a pass starts; `control` (may be null) says which coarse
## cells each side controls.
func update(gather: Callable, control: InfluenceMap) -> void:
	_ticks_since_start += 1
	if not _running and (not _has_pass or _dirty or _ticks_since_start >= SupplyRules.PERIOD_TICKS):
		_start(gather.call(), control)
		if not _has_pass:
			_run(UNREACHED)
			return
	if _running:
		_run(SupplyRules.POPS_PER_TICK)


## Finishes any pass in progress at once (tests and tools).
func finish() -> void:
	if _running:
		_run(UNREACHED)


func _start(sources: Array, control: InfluenceMap) -> void:
	_running = true
	_dirty = false
	_ticks_since_start = 0
	_work_side = 0
	_block_controlled(control)
	for side: int in 2:
		var w: PackedInt32Array = _work[side]
		w.fill(UNREACHED)
		var buckets: Array = _buckets[side]
		if buckets.size() != _reach + 1:
			buckets.resize(_reach + 1)
			for b: int in buckets.size():
				buckets[b] = []
		else:
			for b: Array in buckets:
				b.clear()
		_bucket_at[side] = 0
	for src: SupplySource in sources:
		if not _map.in_bounds(src.cell) or _everywhere[src.side]:
			continue
		var d: int = _units(SupplyRules.HQ_SUPPLY - src.supply)
		if d < 0 or d > _reach:
			continue
		var pi: int = _pad(costs.index_of_cell(src.cell))
		if d < _work[src.side][pi]:
			_work[src.side][pi] = d
			(_buckets[src.side][d] as Array).append(pi)


## Marks, for each side, the coarse cells the other side controls. When the
## influence samples are the coarse cells (as in Simulation) it reads them
## straight; otherwise it asks per cell.
func _block_controlled(control: InfluenceMap) -> void:
	var bp: PackedByteArray = _blocked[GameMap.Side.PLAYER]
	var be: PackedByteArray = _blocked[GameMap.Side.ENEMY]
	bp.fill(0)
	be.fill(0)
	if control == null:
		return
	var same: bool = control.step == costs.factor and control.cols == costs.cols and control.rows == costs.rows
	var leader: PackedInt32Array = control.leader
	var ticks: PackedInt32Array = control.lead_ticks
	var cols: int = costs.cols
	for ci: int in costs.size():
		var ctl: int = InfluenceMap.NO_SIDE
		if same:
			if ticks[ci] >= InfluenceRules.CONTROL_TICKS:
				ctl = leader[ci]
		else:
			ctl = control.controller_at(costs.first_cell(ci))
		if ctl == InfluenceMap.NO_SIDE:
			continue
		var pi: int = (ci / cols + 1) * _pw + ci % cols + 1
		if ctl == GameMap.Side.PLAYER:
			be[pi] = 1
		else:
			bp[pi] = 1


## Takes up to `budget` cells off the queues; publishes when both are empty.
func _run(budget: int) -> void:
	var left: int = budget
	while _work_side < 2:
		left = _drain(_work_side, left)
		if left <= 0:
			return
		_work_side += 1
	_publish()


## Dial's bucket queue for one side; returns the budget left (0 when it ran
## out before the queue did).
func _drain(side: int, budget: int) -> int:
	var dist: PackedInt32Array = _work[side]
	var blocked: PackedByteArray = _blocked[side]
	var buckets: Array = _buckets[side]
	var d: int = _bucket_at[side]
	var left: int = budget
	while d <= _reach:
		var bucket: Array = buckets[d]
		while not bucket.is_empty():
			if left <= 0:
				_bucket_at[side] = d
				return 0
			left -= 1
			var i: int = bucket.pop_back()
			if dist[i] != d:
				continue
			for k: int in 8:
				var ni: int = i + _offsets[k]
				var h: int = _half_o[ni] if k < 4 else _half_d[ni]
				if h < 0 or blocked[ni] == 1:
					continue
				var nd: int = d + h + maxi(0, _half_o[i] if k < 4 else _half_d[i])
				if nd <= _reach and nd < dist[ni]:
					dist[ni] = nd
					(buckets[nd] as Array).append(ni)
		d += 1
	_bucket_at[side] = d
	return left


func _publish() -> void:
	_running = false
	_has_pass = true
	for side: int in 2:
		var tmp: PackedInt32Array = _dist[side]
		_dist[side] = _work[side]
		_work[side] = tmp
	rebuilds += 1
	revision += 1


## Step costs out of every coarse cell (half on each side of a step). A
## source's own cell may be impassable (its cost then does not matter), so
## such cells get a cost of 0 out of them but nothing steps into them.
func _refresh_steps() -> void:
	_half_o.fill(-1)
	_half_d.fill(-1)
	var diag: float = sqrt(2.0)
	for ci: int in costs.size():
		var c: float = costs.cost[ci]
		if c == INF:
			continue
		var pi: int = _pad(ci)
		_half_o[pi] = maxi(1, roundi(0.5 * costs.coarse_m * c))
		_half_d[pi] = maxi(1, roundi(0.5 * costs.coarse_m * diag * c))


## Every cell along a convoy route's straight legs between its waypoints.
static func route_cells(route: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k: int in route.size():
		if k == 0:
			out.append(route[0])
			continue
		var a: Vector2i = route[k - 1]
		var b: Vector2i = route[k]
		var dx: int = absi(b.x - a.x)
		var dy: int = -absi(b.y - a.y)
		var sx: int = 1 if b.x > a.x else -1
		var sy: int = 1 if b.y > a.y else -1
		var err: int = dx + dy
		var c: Vector2i = a
		while c != b:
			var e2: int = 2 * err
			if e2 >= dy:
				err += dy
				c.x += sx
			if e2 <= dx:
				err += dx
				c.y += sy
			out.append(c)
	return out


func _pad(ci: int) -> int:
	return (ci / costs.cols + 1) * _pw + ci % costs.cols + 1


## Supply as metres of cost-weighted ground at the falloff rate.
static func _units(supply: float) -> int:
	return roundi(supply / SupplyRules.FALLOFF_PER_M)
