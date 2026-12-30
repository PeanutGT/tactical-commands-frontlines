class_name Movement
extends RefCounted
## Ground movement rules shared by the pathfinder and the simulation
## (sections 4.1 and 4.2): passability and speed per terrain, ramps and cliffs.
## Cells outside the playable area (map format v3) are never passable.

## Uphill over a ramp (height difference 1) moves at 70%.
const UPHILL_FACTOR: float = 0.7
## A height difference of this much or more is always a cliff; see
## GameMap.cliff_between for one-level steps.
const CLIFF_STEP: int = 2


static func passable(map: GameMap, cell: Vector2i, vehicle: bool) -> bool:
	# Asked thousands of times a tick: no calls in here, nor in can_step.
	if cell.x < 0 or cell.y < 0 or cell.x >= map.width or cell.y >= map.height:
		return false
	var i: int = cell.y * map.width + cell.x
	if map.playable[i] == 0:
		return false
	var t: int = map.terrain[i]
	return Terrain.VEHICLE_OK[t] if vehicle else Terrain.INFANTRY_OK[t]


## Terrain speed multiplier of `cell` (1.0 = plain); barbed wire slows
## infantry further (FieldWorks).
static func terrain_speed(map: GameMap, cell: Vector2i, vehicle: bool) -> float:
	var i: int = cell.y * map.width + cell.x
	var t: int = map.terrain[i]
	if vehicle:
		return Terrain.SPEED_VEHICLE[t]
	var s: float = Terrain.SPEED_INFANTRY[t]
	return s * FieldWorks.WIRE_INFANTRY_SPEED if map.works[i] == Works.Type.WIRE else s


## Whether a unit may step from `from` to the neighbouring cell `to`. Diagonal
## steps also need both cells they squeeze between, so units never cut a
## corner of a building or a cliff.
static func can_step(map: GameMap, from: Vector2i, to: Vector2i, vehicle: bool) -> bool:
	var w: int = map.width
	if to.x < 0 or to.y < 0 or to.x >= w or to.y >= map.height:
		return false
	var it: int = to.y * w + to.x
	if map.playable[it] == 0:
		return false
	var t: int = map.terrain[it]
	if not (Terrain.VEHICLE_OK[t] if vehicle else Terrain.INFANTRY_OK[t]):
		return false
	if map.elevation[from.y * w + from.x] != map.elevation[it] and map.cliff_between(from, to):
		return false
	if from.x != to.x and from.y != to.y:
		for side: Vector2i in [Vector2i(to.x, from.y), Vector2i(from.x, to.y)]:
			if not passable(map, side, vehicle):
				return false
			if map.cliff_between(side, from) or map.cliff_between(side, to):
				return false
	return true


static func uphill(map: GameMap, from: Vector2i, to: Vector2i) -> bool:
	return map.elevation_at(to) > map.elevation_at(from)


## Most cells a single straight leg may span after smoothing.
const MAX_LEG: int = 12
## Samples per cell when walking a straight leg.
const LEG_SAMPLES: int = 8


## Turns a cell-by-cell path into straight legs so units cut across open
## ground instead of zig-zagging through cell centres. A leg is only used when
## every cell it crosses is a legal step and no slower than the slowest cell
## of the stretch it replaces, so units never shortcut through forest or past
## a cliff.
static func smooth(map: GameMap, from: Vector2i, path: Array[Vector2i], vehicle: bool) -> Array[Vector2i]:
	if path.size() < 2:
		return path
	var out: Array[Vector2i] = []
	var anchor: Vector2i = from
	var anchor_i: int = -1
	var slowest: float = terrain_speed(map, from, vehicle)
	var i: int = 0
	while i < path.size():
		var s: float = minf(slowest, terrain_speed(map, path[i], vehicle))
		if i - anchor_i <= 1 or (i - anchor_i <= MAX_LEG and straight_leg_ok(map, anchor, path[i], vehicle, s)):
			slowest = s
			i += 1
			continue
		anchor = path[i - 1]
		anchor_i = i - 1
		out.append(anchor)
		slowest = minf(terrain_speed(map, anchor, vehicle), terrain_speed(map, path[i], vehicle))
	out.append(path[path.size() - 1])
	return out


## Whether a unit can walk straight from the centre of `a` to the centre of `b`.
static func straight_leg_ok(map: GameMap, a: Vector2i, b: Vector2i, vehicle: bool, min_speed: float) -> bool:
	var start: Vector2 = Vector2(a) + Vector2(0.5, 0.5)
	var d: Vector2 = Vector2(b - a)
	var n: int = int(ceil(d.length() * LEG_SAMPLES))
	var prev: Vector2i = a
	for k: int in range(1, n + 1):
		var c: Vector2i = Vector2i((start + d * (float(k) / n)).floor())
		if c == prev:
			continue
		if not can_step(map, prev, c, vehicle) or terrain_speed(map, c, vehicle) < min_speed:
			return false
		prev = c
	return true
