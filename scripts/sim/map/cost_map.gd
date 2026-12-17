class_name CostMap
extends RefCounted
## The shared coarse grid and its cost map (docs/core_redesign.md section 11):
## the map cut into coarse cells of MapConfig.coarse_m (20-40 m, a whole
## number of terrain cells), each with the cost of crossing one metre of it.
## Supply spreads over it; influence and control use the same coarse cells.
##
## A coarse cell's cost is the mean over its playable terrain cells
## (SupplyRules.TERRAIN_COST plus height), capped at ROAD_THROUGH_COST when a
## road or bridge runs through it. A coarse cell with no playable terrain
## cell cannot be crossed. Pure grid state.

var cols: int = 0
var rows: int = 0
## Terrain cells per coarse cell along each axis.
var factor: int = 1
## Size of a coarse cell in metres.
var coarse_m: float = 40.0
## Cost per metre of each coarse cell (row-major); INF where it cannot be
## crossed.
var cost: PackedFloat32Array = PackedFloat32Array()

var _map: GameMap


func _init(map: GameMap) -> void:
	_map = map
	factor = maxi(1, roundi(map.config.coarse_m / map.config.meters_per_cell))
	coarse_m = factor * map.config.meters_per_cell
	cols = ceili(float(map.width) / factor)
	rows = ceili(float(map.height) / factor)
	cost.resize(cols * rows)
	rebuild_all()


func size() -> int:
	return cols * rows


## Coarse cell index of a terrain cell (must be on the map).
func index_of_cell(cell: Vector2i) -> int:
	return (cell.y / factor) * cols + cell.x / factor


## Top-left terrain cell of a coarse cell.
func first_cell(ci: int) -> Vector2i:
	return Vector2i((ci % cols) * factor, (ci / cols) * factor)


## Centre of a coarse cell in world metres (it may hang past the map edge).
func centre_m(ci: int) -> Vector2:
	return (Vector2(ci % cols, ci / cols) + Vector2(0.5, 0.5)) * coarse_m


func passable(ci: int) -> bool:
	return cost[ci] != INF


func rebuild_all() -> void:
	for ci: int in cost.size():
		cost[ci] = _block_cost(ci)


## Works the cost out again for the coarse cells holding `cells` (terrain
## changed there: a bridge broke or was rebuilt).
func refresh(cells: Array[Vector2i]) -> void:
	var done: Dictionary[int, bool] = {}
	for c: Vector2i in cells:
		if not _map.in_bounds(c):
			continue
		var ci: int = index_of_cell(c)
		if not done.has(ci):
			done[ci] = true
			cost[ci] = _block_cost(ci)


func _block_cost(ci: int) -> float:
	var x0: int = (ci % cols) * factor
	var y0: int = (ci / cols) * factor
	var x1: int = mini(x0 + factor, _map.width)
	var y1: int = mini(y0 + factor, _map.height)
	var total: float = 0.0
	var n: int = 0
	var road: bool = false
	for y: int in range(y0, y1):
		for x: int in range(x0, x1):
			var i: int = y * _map.width + x
			if _map.playable[i] != 1:
				continue
			var t: int = _map.terrain[i]
			total += SupplyRules.TERRAIN_COST[t] + SupplyRules.HEIGHT_COST_PER_LEVEL * _map.elevation[i]
			n += 1
			if t == Terrain.Type.ROAD or t == Terrain.Type.BRIDGE:
				road = true
	if n == 0:
		return INF
	var c: float = total / n
	return minf(c, SupplyRules.ROAD_THROUGH_COST) if road else c
