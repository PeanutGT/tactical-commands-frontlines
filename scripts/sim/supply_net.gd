class_name SupplyNet
extends RefCounted
## Supply range (blend plan phase 1): which cells each side can keep supplied.
## A cell is in supply within POINT_RANGE_M of a point the side holds, of its
## HQ or of its spawn zone, or within ROUTE_RANGE_M of the route of one of its
## supply convoys on the way. Distances are walked over ground infantry can
## cross (water, buildings and broken bridges cut supply), 8 directions.
##
## The table is only rebuilt when something it depends on changed: a point
## changed hands, a convoy set out, re-planned or was lost, or the ground
## changed (mark_dirty). Pure grid state, read by the simulation and the view.
##
## A side the map gives no spawn zone (bare test scenarios) is in supply
## everywhere, so supply only matters on real battle maps.

const POINT_RANGE_M: float = 150.0
const ROUTE_RANGE_M: float = 60.0
## Chamfer distance steps (orthogonal, diagonal) in distance units per cell.
const STEP_ORTHO: int = 5
const STEP_DIAG: int = 7

## Per side (GameMap.Side): 255 per cell in supply, 0 out, row-major; ready to
## use as image data for the view's overlay.
var supplied: Array[PackedByteArray] = []
## Bumped on every rebuild, so the view knows when to redraw.
var revision: int = 0
## Rebuilds done (for tests and measurements).
var rebuilds: int = 0

var _map: GameMap
var _dirty: bool = true
var _owner_copy: Array[int] = []
## Distance per cell for the side being worked out.
var _dist: PackedInt32Array = PackedInt32Array()


func _init(map: GameMap) -> void:
	_map = map
	var n: int = map.width * map.height
	for s: int in 2:
		var b: PackedByteArray = PackedByteArray()
		b.resize(n)
		supplied.append(b)
	_dist.resize(n)


func in_supply(side: int, cell: Vector2i) -> bool:
	return _map.in_bounds(cell) and supplied[side][_map.index_of(cell)] != 0


## Something the table depends on changed; it is rebuilt on the next update.
func mark_dirty() -> void:
	_dirty = true


## Whether the table must be rebuilt: marked dirty, or a point changed hands
## since the last rebuild (`poi_owner`, map.pois order).
func is_stale(poi_owner: Array[int]) -> bool:
	if poi_owner != _owner_copy:
		_dirty = true
	return _dirty


## Rebuilds both sides' tables. `hq_cells` holds the cells of each side's HQ;
## `routes` each side's live convoy routes (Array of Array[Vector2i] of
## waypoint cells).
func rebuild(poi_owner: Array[int], hq_cells: Array, routes: Array) -> void:
	_owner_copy = poi_owner.duplicate()
	_dirty = false
	rebuilds += 1
	revision += 1
	var point_units: int = _units(POINT_RANGE_M)
	var route_units: int = _units(ROUTE_RANGE_M)
	for side: int in 2:
		var sources: Dictionary[int, int] = {}
		for i: int in poi_owner.size():
			if poi_owner[i] == side:
				_add_cells(sources, _map.pois[i].cells, 0)
		var home: CellGroup = _map.player_spawn if side == GameMap.Side.PLAYER else _map.enemy_spawn
		if home == null:
			supplied[side].fill(255)
			continue
		_add_cells(sources, home.cells, 0)
		_add_cells(sources, hq_cells[side], 0)
		# A route reaches less far: start it part-way along the same scale.
		for route: Array[Vector2i] in routes[side]:
			_add_cells(sources, route_cells(route), point_units - route_units)
		_flood(side, sources, point_units)


## Every cell along a route's straight legs between its waypoints.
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


func _units(meters: float) -> int:
	return roundi(_map.meters_to_cells(meters) * STEP_ORTHO)


func _add_cells(sources: Dictionary[int, int], cells: Array, start: int) -> void:
	for c: Vector2i in cells:
		if not _map.in_bounds(c):
			continue
		var i: int = _map.index_of(c)
		if not sources.has(i) or sources[i] > start:
			sources[i] = start


## Dial's bucket queue from `sources` (cell index -> starting distance) out to
## `limit`; every cell reached is in supply.
func _flood(side: int, sources: Dictionary[int, int], limit: int) -> void:
	var out: PackedByteArray = supplied[side]
	out.fill(0)
	_dist.fill(limit + 1)
	# Arrays (not packed arrays) so a bucket can grow in place.
	var buckets: Array[Array] = []
	buckets.resize(limit + 1)
	for b: int in limit + 1:
		buckets[b] = []
	for i: int in sources:
		var d: int = sources[i]
		if d <= limit and d < _dist[i]:
			_dist[i] = d
			buckets[d].append(i)
	var w: int = _map.width
	var h: int = _map.height
	var terrain: PackedByteArray = _map.terrain
	for d: int in limit + 1:
		for i: int in buckets[d]:
			if _dist[i] != d:
				continue
			out[i] = 255
			var x: int = i % w
			var y: int = i / w
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nx: int = x + dx
					var ny: int = y + dy
					if nx < 0 or ny < 0 or nx >= w or ny >= h:
						continue
					var ni: int = ny * w + nx
					if not Terrain.INFANTRY_OK[terrain[ni]]:
						continue
					var nd: int = d + (STEP_DIAG if dx != 0 and dy != 0 else STEP_ORTHO)
					if nd <= limit and nd < _dist[ni]:
						_dist[ni] = nd
						buckets[nd].append(ni)
