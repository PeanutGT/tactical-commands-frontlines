class_name MapBalance
extends RefCounted
## Balance check for a map (task 9, docs/hegu_rework.md): how far each side
## has to walk from its home to every point of interest, and how far supply
## has to spread to get there. tools/check_balance.gd prints it.
##
## Walking: infantry path (Pathfinder) from the side's spawn zone centre to
## the point's nearest cell; `walk_m` is the path length in metres, `walk_time_m`
## the same path in plain-ground metres (slow ground counts longer).
## Supply: cost-weighted metres over the shared coarse grid (CostMap, the
## same step costs as SupplyNet) from the side's spawn zone and HQ cells,
## with no range limit and nobody controlling anything; `home_supply` is
## what the HQ alone would hand out there (SupplyRules).


## One point of interest, seen from both sides (indexed by GameMap.Side).
class Row:
	var index: int = 0
	var name: String = ""
	var value: float = 0.0
	var home: int = MapConfig.NO_HOME
	var center: Vector2 = Vector2.ZERO
	var reached: Array[bool] = [false, false]
	var walk_m: Array[float] = [0.0, 0.0]
	var walk_time_m: Array[float] = [0.0, 0.0]
	var supply_m: Array[float] = [INF, INF]
	var home_supply: Array[float] = [0.0, 0.0]


## Value-weighted means per side over points of the player's half, the
## enemy's half and neither (`own_*` is a side's own half, `enemy_*` the
## other side's half). Points a side cannot walk to are left out of its walk.
class Summary:
	var own_walk: Array[float] = [0.0, 0.0]
	var enemy_walk: Array[float] = [0.0, 0.0]
	var neutral_walk: Array[float] = [0.0, 0.0]
	var own_supply: Array[float] = [0.0, 0.0]
	var enemy_supply: Array[float] = [0.0, 0.0]
	var neutral_supply: Array[float] = [0.0, 0.0]
	## Value of the points in each side's half.
	var own_value: Array[float] = [0.0, 0.0]
	var unreached: int = 0

	## (player − enemy) / their mean: 0 is even, +0.1 the player has 10% further.
	func gap(pair: Array[float]) -> float:
		var mean: float = (pair[0] + pair[1]) * 0.5
		return 0.0 if mean <= 0.0 else (pair[0] - pair[1]) / mean


## One row per point, in map.pois order.
static func rows(map: GameMap) -> Array[Row]:
	var out: Array[Row] = []
	var pf: Pathfinder = Pathfinder.new(map)
	var costs: CostMap = CostMap.new(map)
	var tables: Array[PackedFloat64Array] = []
	var starts: Array[Vector2i] = []
	for side: int in 2:
		tables.append(supply_table(costs, home_cells(map, side)))
		var zone: CellGroup = map.player_spawn if side == GameMap.Side.PLAYER else map.enemy_spawn
		starts.append(passable_near(map, Vector2i(zone.center.floor())) if zone != null else Vector2i(-1, -1))
	for i: int in map.pois.size():
		var g: CellGroup = map.pois[i]
		var r: Row = Row.new()
		r.index = i
		r.name = map.poi_name[i] if i < map.poi_name.size() else ""
		r.value = map.poi_value[i] if i < map.poi_value.size() and map.poi_value[i] > 0.0 else InfluenceRules.VALUE_POINT
		r.home = map.poi_home[i] if i < map.poi_home.size() else MapConfig.NO_HOME
		r.center = g.center
		for side: int in 2:
			if starts[side].x >= 0:
				var to: Vector2i = nearest_cell(map, g, starts[side])
				var path: Array[Vector2i] = pf.find_path(starts[side], to, false)
				r.reached[side] = starts[side] == to or (not path.is_empty() and path[path.size() - 1] == to)
				r.walk_m[side] = path_metres(starts[side], path) * map.config.meters_per_cell
				r.walk_time_m[side] = pf.path_cost(starts[side], path, false) * map.config.meters_per_cell
			r.supply_m[side] = tables[side][costs.index_of_cell(Vector2i(g.center.floor()))]
			r.home_supply[side] = maxf(0.0, SupplyRules.HQ_SUPPLY - r.supply_m[side] * SupplyRules.FALLOFF_PER_M)
		out.append(r)
	return out


static func summarize(rows_in: Array[Row]) -> Summary:
	var s: Summary = Summary.new()
	var weights: Dictionary[String, Array] = {}
	for r: Row in rows_in:
		if r.home != MapConfig.NO_HOME:
			s.own_value[r.home] += r.value
		for side: int in 2:
			var kind: String = "neutral" if r.home == MapConfig.NO_HOME else ("own" if r.home == side else "enemy")
			if not r.reached[side]:
				s.unreached += 1
			else:
				_add(weights, kind + "_walk", side, r.walk_m[side], r.value)
			_add(weights, kind + "_supply", side, r.supply_m[side], r.value)
	for key: String in weights:
		var acc: Array = weights[key]
		var pair: Array[float] = s.get(key)
		for side: int in 2:
			pair[side] = 0.0 if acc[side * 2 + 1] <= 0.0 else acc[side * 2] / acc[side * 2 + 1]
	return s


static func _add(acc: Dictionary[String, Array], key: String, side: int, amount: float, weight: float) -> void:
	if not acc.has(key):
		acc[key] = [0.0, 0.0, 0.0, 0.0]
	acc[key][side * 2] += amount * weight
	acc[key][side * 2 + 1] += weight


## Cells supply starts from for `side`: its spawn zone and its HQs.
static func home_cells(map: GameMap, side: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var zone: CellGroup = map.player_spawn if side == GameMap.Side.PLAYER else map.enemy_spawn
	if zone != null:
		out.append_array(zone.cells)
	for hq: CellGroup in map.hqs:
		if hq.owner == side:
			out.append_array(hq.cells)
	return out


## Cost-weighted metres from the nearest of `cells` to every coarse cell
## (INF where it cannot get), stepping like SupplyNet: half of each coarse
## cell's cost on each side of a step, diagonals √2 longer.
static func supply_table(costs: CostMap, cells: Array[Vector2i]) -> PackedFloat64Array:
	var n: int = costs.size()
	var dist: PackedFloat64Array = PackedFloat64Array()
	dist.resize(n)
	dist.fill(INF)
	var heap: Pathfinder._Heap = Pathfinder._Heap.new()
	for c: Vector2i in cells:
		var ci: int = costs.index_of_cell(c)
		if dist[ci] != 0.0:
			dist[ci] = 0.0
			heap.push(0.0, ci)
	var diag: float = sqrt(2.0)
	while not heap.is_empty():
		var cur: int = heap.pop()
		var cx: int = cur % costs.cols
		var cy: int = cur / costs.cols
		var half: float = 0.5 * costs.coarse_m * (costs.cost[cur] if costs.passable(cur) else 0.0)
		for dir: Vector2i in SupplyNet.DIRS:
			var nx: int = cx + dir.x
			var ny: int = cy + dir.y
			if nx < 0 or ny < 0 or nx >= costs.cols or ny >= costs.rows:
				continue
			var ni: int = ny * costs.cols + nx
			if not costs.passable(ni):
				continue
			var len: float = diag if dir.x != 0 and dir.y != 0 else 1.0
			var d: float = dist[cur] + len * (half + 0.5 * costs.coarse_m * costs.cost[ni])
			if d < dist[ni]:
				dist[ni] = d
				heap.push(d, ni)
	return dist


## The cell of point `g` nearest to `from` that infantry can stand on.
static func nearest_cell(map: GameMap, g: CellGroup, from: Vector2i) -> Vector2i:
	var best: Vector2i = passable_near(map, Vector2i(g.center.floor()))
	var best_d: int = 1 << 30
	for c: Vector2i in g.cells:
		var d: int = (c - from).length_squared()
		if d < best_d and Movement.passable(map, c, false):
			best_d = d
			best = c
	return best


## Length of a find_path result from `from`, in cells.
static func path_metres(from: Vector2i, path: Array[Vector2i]) -> float:
	var total: float = 0.0
	var prev: Vector2i = from
	for c: Vector2i in path:
		total += sqrt(2.0) if c.x != prev.x and c.y != prev.y else 1.0
		prev = c
	return total


## Nearest cell to `cell` infantry can stand on.
static func passable_near(map: GameMap, cell: Vector2i) -> Vector2i:
	for off: Vector2i in Simulation.slot_offsets(64):
		if Movement.passable(map, cell + off, false):
			return cell + off
	return cell


## Share of playable infantry ground with cover within `radius_m`, for each
## band of map columns [x, y) in `bands` (cells). Ground and cover are read on
## the tactical grid (5 m cells, centre to centre); cover is anything
## CoverField rates above 0: cover objects, woods, field works, the side of a
## house.
static func cover_shares(map: GameMap, bands: Array[Vector2i], radius_m: float) -> PackedFloat32Array:
	var field: CoverField = CoverField.new(map)
	var fm: float = map.config.tactical_m
	var size: Vector2i = map.tactical_size()
	var ground: PackedByteArray = PackedByteArray()
	ground.resize(size.x * size.y)
	var covered: PackedByteArray = PackedByteArray()
	covered.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			var p: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) * fm
			if map.is_playable_m(p) and Movement.passable(map, map.cell_of_m(p), false):
				ground[y * size.x + x] = 1
				if field.cover_at(p) > 0.0:
					covered[y * size.x + x] = 1
	var near: PackedByteArray = _grow(covered, size, roundi(radius_m / fm))
	var per_cell: int = roundi(map.config.meters_per_cell / fm)
	var out: PackedFloat32Array = PackedFloat32Array()
	for band: Vector2i in bands:
		var n: int = 0
		var hit: int = 0
		for y: int in size.y:
			for x: int in range(band.x * per_cell, mini(band.y * per_cell, size.x)):
				var i: int = y * size.x + x
				if ground[i] == 1:
					n += 1
					hit += near[i]
		out.append(0.0 if n == 0 else float(hit) / n)
	return out


## Cells within `r` cells (centre to centre) of a set cell of `src`.
static func _grow(src: PackedByteArray, size: Vector2i, r: int) -> PackedByteArray:
	if r <= 0:
		return src.duplicate()
	var out: PackedByteArray = PackedByteArray()
	out.resize(src.size())
	for y: int in size.y:
		for x: int in size.x:
			if src[y * size.x + x] == 0:
				continue
			for dy: int in range(maxi(-r, -y), mini(r, size.y - 1 - y) + 1):
				var row: int = (y + dy) * size.x
				for dx: int in range(maxi(-r, -x), mini(r, size.x - 1 - x) + 1):
					if dx * dx + dy * dy <= r * r:
						out[row + x + dx] = 1
	return out
