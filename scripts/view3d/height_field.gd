class_name HeightField
extends RefCounted
## Shape of the ground for the 3D view, worked out from GameMap. Each cell
## has four corner heights (top-left, top-right, bottom-right, bottom-left).
## A corner is the average of the cells around it that are within one level
## of the cell (Movement.CLIFF_STEP - 1), so a one-level step (a ramp in the
## simulation) becomes a slope and a cliff stays a sharp edge whose gap is
## filled by a wall. Buildings stand BUILDING_H above their ground, bridge
## decks DECK_H above the water (both boxes on top of the ground). View-only: the simulation never reads this.

## Corner order, as offsets from the cell's top-left grid point.
const CORNERS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]

var width: int = 0
var height: int = 0
## 4 floats per cell, row-major, in CORNERS order.
var corners: PackedFloat32Array = PackedFloat32Array()

var _map: GameMap


func _init(map: GameMap) -> void:
	_map = map
	width = map.width
	height = map.height
	corners.resize(width * height * 4)
	refresh(Rect2i(0, 0, width, height))


## Works the corners out again for the cells in `rect` (clipped to the map).
func refresh(rect: Rect2i) -> void:
	var r: Rect2i = rect.intersection(Rect2i(0, 0, width, height))
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			var i: int = (y * width + x) * 4
			for k: int in 4:
				corners[i + k] = _corner(Vector2i(x, y), CORNERS[k])


## Ground height of `cell` itself (its flat level).
func cell_height(cell: Vector2i) -> float:
	return _map.elevation[cell.y * width + cell.x] * ViewMath3D.LEVEL_H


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


## Ground height under `p` (cells), interpolated across its cell's corners;
## outside the map, the nearest edge cell.
func ground_at(p: Vector2) -> float:
	var c: Vector2i = Vector2i(clampi(floori(p.x), 0, width - 1), clampi(floori(p.y), 0, height - 1))
	var f: Vector2 = (p - Vector2(c)).clamp(Vector2.ZERO, Vector2.ONE)
	var i: int = (c.y * width + c.x) * 4
	var top: float = lerpf(corners[i], corners[i + 1], f.x)
	var bottom: float = lerpf(corners[i + 3], corners[i + 2], f.x)
	return lerpf(top, bottom, f.y)


## Where a unit at `p` stands: the ground, or the deck on a bridge.
func stand_at(p: Vector2) -> float:
	var c: Vector2i = Vector2i(floori(p.x), floori(p.y))
	if c.x >= 0 and c.y >= 0 and c.x < width and c.y < height and is_bridge(c):
		return ground_at(p) + ViewMath3D.DECK_H
	return ground_at(p)


## Like stand_at, but on a building the roof: what a mouse ray hits first.
func surface_at(p: Vector2) -> float:
	var c: Vector2i = Vector2i(floori(p.x), floori(p.y))
	if c.x >= 0 and c.y >= 0 and c.x < width and c.y < height and is_building(c):
		return roof_height(c)
	return stand_at(p)


## Highest point anything can be at: top of the picking search.
func max_height() -> float:
	return 3.0 * ViewMath3D.LEVEL_H + ViewMath3D.BUILDING_H


func _corner(cell: Vector2i, off: Vector2i) -> float:
	var own: int = _map.elevation[cell.y * width + cell.x]
	var g: Vector2i = cell + off
	var sum: float = 0.0
	var n: int = 0
	for d: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
		var c: Vector2i = g + d
		if c.x < 0 or c.y < 0 or c.x >= width or c.y >= height:
			continue
		if absi(_map.elevation[c.y * width + c.x] - own) >= Movement.CLIFF_STEP:
			continue
		sum += cell_height(c)
		n += 1
	return sum / n
