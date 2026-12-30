class_name HeightField
extends RefCounted
## Shape of the ground for the 3D view, worked out from GameMap.
##
## Most cells are one flat or evenly sloping face between four corner heights
## (top-left, top-right, bottom-right, bottom-left). A corner is the average of
## the cells around it that the cell is not cut off from by a cliff
## (GameMap.cliff_between), so a ramp becomes a slope.
##
## Cells at a cliff or a river are finer (FINE × FINE faces): there the height
## follows smooth curves through the cells, so cliffs are steep winding rock
## faces instead of walls along cell borders, and the ground dips under the
## water (GroundMasks). Where the fine cells end their edges are straight, so
## they meet their plain neighbours without gaps.
##
## A map may bring its own relief (GameMap.relief), hills in place of the short
## ramps; cliffs still follow the levels.
##
## Mountains (GameMap.mountain) rise above all that in ridges, highest far from
## the ground in play.
##
## Buildings stand BUILDING_H above their ground, bridge decks (BridgeDeck) at
## least DECK_H above their cells. View-only: the simulation never reads this.

## Corner order, as offsets from the cell's top-left grid point.
const CORNERS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]

var width: int = 0
var height: int = 0
## 4 floats per cell, row-major, in CORNERS order.
var corners: PackedFloat32Array = PackedFloat32Array()
var masks: GroundMasks
## One for each of the map's bridges, in their order.
var decks: Array[BridgeDeck] = []

## Faces along each side of a fine cell, and points.
const FINE: int = 4
const POINTS: int = FINE + 1
## A cliff rises from the first to the second share of high ground around it.
const CLIFF: Vector2 = Vector2(0.27, 0.73)
## How far the cliff line wanders, as a share of high ground.
const CLIFF_WANDER: float = 0.13
## Weights of the three nearest cells (quadratic B-spline) at each point.
const SPLINE: Array[Vector3] = [Vector3(0.5, 0.5, 0.0), Vector3(0.28125, 0.6875, 0.03125), Vector3(0.125, 0.75, 0.125), Vector3(0.03125, 0.6875, 0.28125), Vector3(0.0, 0.5, 0.5)]

## How far a mountain rises over the ground beside it (cells), over how many
## cells from the ground in play, and how fast it falls off outside the zone.
const PEAK: Vector2 = Vector2(2.2, 6.0)
const PEAK_RUN: float = 8.0
const PEAK_FALL: float = 5.0

var _map: GameMap
## Rise of the mountains at the grid points; empty without any.
var _lift: PackedFloat32Array = PackedFloat32Array()
## Heights at the grid points, cliffs ignored: (width + 1) per row.
var _grid: PackedFloat32Array = PackedFloat32Array()
## 1 where a cliff runs along a side of the cell.
var _at_cliff: PackedByteArray = PackedByteArray()
## Per cell: where its POINTS × POINTS heights start in `_fine`, -1 = plain.
var _fine_at: PackedInt32Array = PackedInt32Array()
var _fine: PackedFloat32Array = PackedFloat32Array()
var _wander: FastNoiseLite = FastNoiseLite.new()
## Per cell: the deck in `decks` that reaches it, -1 = none.
var _deck_at: PackedInt32Array = PackedInt32Array()


func _init(map: GameMap) -> void:
	_map = map
	width = map.width
	height = map.height
	masks = GroundMasks.new(map)
	_wander.seed = 5
	_wander.frequency = 0.55
	corners.resize(width * height * 4)
	_grid.resize((width + 1) * (height + 1))
	_at_cliff.resize(width * height)
	_fine_at.resize(width * height)
	_fine_at.fill(-1)
	if not map.mountain.is_empty():
		_raise_mountains()
	refresh(Rect2i(0, 0, width, height))
	_deck_at.resize(width * height)
	_deck_at.fill(-1)
	for b: CellGroup in map.bridges:
		decks.append(BridgeDeck.new(self, map, b))
		var r: Rect2i = decks[-1].bounds().intersection(Rect2i(0, 0, width, height))
		for y: int in range(r.position.y, r.end.y):
			for x: int in range(r.position.x, r.end.x):
				_deck_at[y * width + x] = decks.size() - 1


## Works the corners out again for the cells in `rect` (clipped to the map).
func refresh(rect: Rect2i) -> void:
	var r: Rect2i = rect.intersection(Rect2i(0, 0, width, height))
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			var i: int = (y * width + x) * 4
			for k: int in 4:
				corners[i + k] = _corner(Vector2i(x, y), CORNERS[k]) + _lift_at(x + CORNERS[k].x, y + CORNERS[k].y)
			_at_cliff[y * width + x] = 1 if _cliff_beside(Vector2i(x, y)) else 0
	for y: int in range(r.position.y, r.end.y + 1):
		for x: int in range(r.position.x, r.end.x + 1):
			_grid[y * (width + 1) + x] = _grid_height(x, y)
	for y: int in range(maxi(0, r.position.y - 1), mini(height, r.end.y + 1)):
		for x: int in range(maxi(0, r.position.x - 1), mini(width, r.end.x + 1)):
			_refine(x, y)


## Ground height of `cell` itself: its level, or what the relief says.
func cell_height(cell: Vector2i) -> float:
	return _levels(cell.y * width + cell.x) * ViewMath3D.LEVEL_H


func _levels(i: int) -> float:
	return float(_map.elevation[i]) if _map.relief.is_empty() else _map.relief[i]


func is_building(cell: Vector2i) -> bool:
	return _map.terrain[cell.y * width + cell.x] == Terrain.Type.BUILDING


## A dug trench (field works) runs through the cell.
func is_trench(cell: Vector2i) -> bool:
	return _map.works[cell.y * width + cell.x] == Works.Type.TRENCH


## Whether `cell` is on the map.
func has(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func is_bridge(cell: Vector2i) -> bool:
	return _map.terrain[cell.y * width + cell.x] == Terrain.Type.BRIDGE


## Height of a building's roof (its ground plus BUILDING_H).
func roof_height(cell: Vector2i) -> float:
	return cell_height(cell) + ViewMath3D.BUILDING_H


## Corner `k` (CORNERS order) of `cell`.
func corner(cell: Vector2i, k: int) -> float:
	return corners[(cell.y * width + cell.x) * 4 + k]


## Whether the cell's surface is made of FINE × FINE faces.
func is_fine(cell: Vector2i) -> bool:
	return _fine_at[cell.y * width + cell.x] >= 0


## Height at the point (px, py) of the FINE-times finer grid over the map.
func fine_height(px: int, py: int) -> float:
	px = clampi(px, 0, width * FINE)
	py = clampi(py, 0, height * FINE)
	var x: int = mini(px / FINE, width - 1)
	var y: int = mini(py / FINE, height - 1)
	var at: int = _fine_at[y * width + x]
	if at >= 0:
		return _fine[at + (py - y * FINE) * POINTS + px - x * FINE]
	return height_in(Vector2i(x, y), float(px - x * FINE) / FINE, float(py - y * FINE) / FINE)


## Upward normal at that point, from the heights beside it.
func fine_normal(px: int, py: int) -> Vector3:
	return Vector3(fine_height(px - 1, py) - fine_height(px + 1, py), 2.0 / FINE, fine_height(px, py - 1) - fine_height(px, py + 1)).normalized()


## Upward normal at the grid point (x, y).
func grid_normal(x: int, y: int) -> Vector3:
	var row: int = width + 1
	var i: int = y * row + x
	var dx: float = _grid[i - 1 if x > 0 else i] - _grid[i + 1 if x < width else i]
	var dz: float = _grid[i - row if y > 0 else i] - _grid[i + row if y < height else i]
	if not _lift.is_empty():
		dx += _lift[i - 1 if x > 0 else i] - _lift[i + 1 if x < width else i]
		dz += _lift[i - row if y > 0 else i] - _lift[i + row if y < height else i]
	return Vector3.UP if dx == 0.0 and dz == 0.0 else Vector3(dx, 2.0, dz).normalized()


## Height at (u, v), 0..1 each, inside `cell`.
func height_in(cell: Vector2i, u: float, v: float) -> float:
	var at: int = _fine_at[cell.y * width + cell.x]
	if at >= 0:
		var x: int = mini(int(u * FINE), FINE - 1)
		var y: int = mini(int(v * FINE), FINE - 1)
		var j: int = at + y * POINTS + x
		var fx: float = u * FINE - x
		return lerpf(lerpf(_fine[j], _fine[j + 1], fx), lerpf(_fine[j + POINTS], _fine[j + POINTS + 1], fx), v * FINE - y)
	var i: int = (cell.y * width + cell.x) * 4
	return lerpf(lerpf(corners[i], corners[i + 1], u), lerpf(corners[i + 3], corners[i + 2], u), v)


## Ground height under `p` (cells): the river bed in rivers; outside the map,
## the nearest edge cell.
func ground_at(p: Vector2) -> float:
	var c: Vector2i = Vector2i(clampi(floori(p.x), 0, width - 1), clampi(floori(p.y), 0, height - 1))
	var f: Vector2 = (p - Vector2(c)).clamp(Vector2.ZERO, Vector2.ONE)
	return height_in(c, f.x, f.y)


## Where a unit at `p` stands: the ground, or the deck on a bridge and its ends.
func stand_at(p: Vector2) -> float:
	var c: Vector2i = Vector2i(floori(p.x), floori(p.y))
	if c.x < 0 or c.y < 0 or c.x >= width or c.y >= height:
		return ground_at(p)
	# Called for every figure in every frame, so spelt out.
	var i: int = c.y * width + c.x
	var k: int = _deck_at[i]
	if k < 0 and _fine_at[i] < 0 and _map.terrain[i] != Terrain.Type.BRIDGE:
		var u: float = p.x - c.x
		i *= 4
		return lerpf(lerpf(corners[i], corners[i + 1], u), lerpf(corners[i + 3], corners[i + 2], u), p.y - c.y)
	# Where the bridge is broken its cells are water.
	if (k >= 0 or is_bridge(c)) and _map.terrain_at(c) not in [Terrain.Type.WATER, Terrain.Type.FORD]:
		var h: float = decks[k].height_over(p) if k >= 0 else NAN
		if not is_nan(h):
			return h
		if is_bridge(c):
			return cell_height(c) + ViewMath3D.DECK_H
	return ground_at(p)


## Like stand_at, but on a building the roof: what a mouse ray hits first.
func surface_at(p: Vector2) -> float:
	var c: Vector2i = Vector2i(floori(p.x), floori(p.y))
	if c.x >= 0 and c.y >= 0 and c.x < width and c.y < height and is_building(c):
		return roof_height(c)
	return stand_at(p)


## Highest point anything can be at: top of the picking search.
func max_height() -> float:
	return 3.0 * ViewMath3D.LEVEL_H + maxf(ViewMath3D.BUILDING_H, 0.0 if _lift.is_empty() else PEAK.y)


func _corner(cell: Vector2i, off: Vector2i) -> float:
	var g: Vector2i = cell + off
	var sum: float = 0.0
	var n: int = 0
	for d: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
		var c: Vector2i = g + d
		if c.x < 0 or c.y < 0 or c.x >= width or c.y >= height:
			continue
		if c != cell and _map.cliff_between(c, cell):
			continue
		sum += cell_height(c)
		n += 1
	return sum / n


func _cliff_beside(cell: Vector2i) -> bool:
	for d: Vector2i in TerrainMesher.EDGE_STEP:
		if has(cell + d) and _map.cliff_between(cell, cell + d):
			return true
	return false


## Mean height of the cells around the grid point (x, y).
func _grid_height(x: int, y: int) -> float:
	var sum: float = 0.0
	var n: int = 0
	for cy: int in range(maxi(0, y - 1), mini(height, y + 1)):
		for cx: int in range(maxi(0, x - 1), mini(width, x + 1)):
			sum += _levels(cy * width + cx)
			n += 1
	return sum / n * ViewMath3D.LEVEL_H


## Works out the fine heights of the cell (x, y), if it needs any.
func _refine(x: int, y: int) -> void:
	var i: int = y * width + x
	var wet: bool = masks.wet[i] == 1
	# The 3 × 3 cells that shape this one, edge cells repeated past the edge.
	var near: PackedInt32Array = PackedInt32Array()
	var cliff: bool = false
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var n: int = clampi(y + dy, 0, height - 1) * width + clampi(x + dx, 0, width - 1)
			near.append(n)
			cliff = cliff or _at_cliff[n] == 1
	if not wet and not cliff:
		_fine_at[i] = -1
		return
	if _fine_at[i] < 0:
		_fine_at[i] = _fine.size()
		_fine.resize(_fine.size() + POINTS * POINTS)
	var at: int = _fine_at[i]
	var g: int = y * (width + 1) + x
	for v: int in POINTS:
		for u: int in POINTS:
			_fine[at + v * POINTS + u] = lerpf(lerpf(_grid[g], _grid[g + 1], u * 0.25), lerpf(_grid[g + width + 1], _grid[g + width + 2], u * 0.25), v * 0.25)
	if cliff:
		_cut_cliffs(x, y, near, at)
	if wet:
		var w: PackedFloat32Array = _curve(near, masks.water)
		var f: PackedFloat32Array = _curve(near, masks.ford)
		for k: int in POINTS * POINTS:
			_fine[at + k] -= GroundMasks.dip(w[k], f[k])
	if not _lift.is_empty() and maxf(maxf(_lift[g], _lift[g + 1]), maxf(_lift[g + width + 1], _lift[g + width + 2])) > 0.0:
		for v: int in POINTS:
			for u: int in POINTS:
				_fine[at + v * POINTS + u] += lerpf(lerpf(_lift[g], _lift[g + 1], u * 0.25), lerpf(_lift[g + width + 1], _lift[g + width + 2], u * 0.25), v * 0.25)


func _lift_at(x: int, y: int) -> float:
	return 0.0 if _lift.is_empty() else _lift[y * (width + 1) + x]


## Ridges and peaks over the mountain cells, down to nothing at the edge of the
## ground in play, and falling off gently out of the zone.
func _raise_mountains() -> void:
	var row: int = width + 1
	var from_play: PackedFloat32Array = PackedFloat32Array()
	from_play.resize(row * (height + 1))
	from_play.fill(99.0)
	var from_rock: PackedFloat32Array = from_play.duplicate()
	for y: int in height:
		for x: int in width:
			var i: int = y * width + x
			var on: bool = _map.playable[i] == 1 or masks.wet[i] == 1
			if not on and _map.mountain[i] == 0:
				continue
			for d: Vector2i in CORNERS:
				var g: int = (y + d.y) * row + x + d.x
				if on:
					from_play[g] = 0.0
				else:
					from_rock[g] = 0.0
	_spread_distance(from_play, row)
	_spread_distance(from_rock, row)
	var ridges: FastNoiseLite = FastNoiseLite.new()
	ridges.seed = 11
	ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 3
	ridges.frequency = 0.045
	_lift.resize(from_play.size())
	for i: int in _lift.size():
		if from_play[i] <= 0.0 or from_rock[i] >= PEAK_FALL:
			continue
		var peak: float = lerpf(PEAK.x, PEAK.y, clampf(ridges.get_noise_2d(i % row, i / row) * 0.5 + 0.5, 0.0, 1.0))
		_lift[i] = peak * pow(minf(from_play[i] / PEAK_RUN, 1.0), 0.8) * (1.0 - smoothstep(0.0, PEAK_FALL, from_rock[i]))


## Distances to the zeros of `d`, `row` values a row: two passes, near enough.
static func _spread_distance(d: PackedFloat32Array, row: int) -> void:
	var n: int = d.size()
	for i: int in n:
		var x: int = i % row
		if x > 0:
			d[i] = minf(d[i], d[i - 1] + 1.0)
		if i >= row:
			d[i] = minf(d[i], d[i - row] + 1.0)
			if x > 0:
				d[i] = minf(d[i], d[i - row - 1] + 1.414)
			if x < row - 1:
				d[i] = minf(d[i], d[i - row + 1] + 1.414)
	for i: int in range(n - 1, -1, -1):
		var x: int = i % row
		if x < row - 1:
			d[i] = minf(d[i], d[i + 1] + 1.0)
		if i + row < n:
			d[i] = minf(d[i], d[i + row] + 1.0)
			if x < row - 1:
				d[i] = minf(d[i], d[i + row + 1] + 1.414)
			if x > 0:
				d[i] = minf(d[i], d[i + row - 1] + 1.414)


## Turns the even slope across cliffs into steep faces.
func _cut_cliffs(x: int, y: int, near: PackedInt32Array, at: int) -> void:
	var by: PackedFloat32Array = PackedFloat32Array()
	var lowest: int = 99
	var highest: int = 0
	for n: int in near:
		by.append(_at_cliff[n])
		lowest = mini(lowest, _map.elevation[n])
		highest = maxi(highest, _map.elevation[n])
	var share: PackedFloat32Array = _blend(by)
	var steep: PackedFloat32Array = PackedFloat32Array()
	steep.resize(POINTS * POINTS)
	steep.fill(lowest)
	if not _map.relief.is_empty():
		var off: PackedFloat32Array = PackedFloat32Array()
		for n: int in near:
			off.append(_map.relief[n] - _map.elevation[n])
		off = _blend(off)
		for k: int in POINTS * POINTS:
			steep[k] += off[k]
	for level: int in range(lowest + 1, highest + 1):
		var above: PackedFloat32Array = PackedFloat32Array()
		for n: int in near:
			above.append(1.0 if _map.elevation[n] >= level else 0.0)
		var part: PackedFloat32Array = _blend(above)
		for k: int in POINTS * POINTS:
			var stray: float = _wander.get_noise_2d(x + (k % POINTS) * 0.25, y + (k / POINTS) * 0.25 + level * 40.0) * CLIFF_WANDER
			steep[k] += smoothstep(CLIFF.x, CLIFF.y, part[k] + stray)
	for k: int in POINTS * POINTS:
		_fine[at + k] = lerpf(_fine[at + k], steep[k] * ViewMath3D.LEVEL_H, smoothstep(0.0, 0.6, share[k]))


func _curve(near: PackedInt32Array, values: PackedFloat32Array) -> PackedFloat32Array:
	var a: PackedFloat32Array = PackedFloat32Array()
	for n: int in near:
		a.append(values[n])
	return _blend(a)


## The 3 × 3 values `a` along smooth curves at a cell's POINTS × POINTS points.
static func _blend(a: PackedFloat32Array) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(POINTS * POINTS)
	for u: int in POINTS:
		var w: Vector3 = SPLINE[u]
		var r0: float = a[0] * w.x + a[1] * w.y + a[2] * w.z
		var r1: float = a[3] * w.x + a[4] * w.y + a[5] * w.z
		var r2: float = a[6] * w.x + a[7] * w.y + a[8] * w.z
		for v: int in POINTS:
			var t: Vector3 = SPLINE[v]
			out[v * POINTS + u] = r0 * t.x + r1 * t.y + r2 * t.z
	return out
