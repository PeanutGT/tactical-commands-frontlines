class_name HqSite
extends RefCounted
## A headquarters as an area: the bunker where the map puts the HQ, and tents,
## vehicles, aerials and guard posts spread over the ground round it. A map
## picture only draws one block of HQ cells; `spread` turns that block into the
## site when a map is loaded. What stands there blocks its own cells and
## nothing else, so units walk and drive between it all. Each piece keeps to
## level open ground off the roads, so every map gets a site of its own shape.
##
## The whole site is one HQ: one SimUnit with one health, standing at the
## bunker; whatever is hit counts against it (CrossFire, Support).

enum Kind { BUNKER, BUNKER_WIDE, STAFF, SIGNALS, COMMAND, DISH, MOTOR, POWER, STORES, NEST, WALL, FLANK }

## Standard cells (20 m) of each kind with the front towards +x: depth, width.
const SIZE: Array[Vector2i] = [Vector2i(2, 3), Vector2i(3, 3), Vector2i(3, 3), Vector2i(2, 2), Vector2i(3, 2), Vector2i(1, 1), Vector2i(2, 1),
	Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 1), Vector2i(1, 2), Vector2i(2, 1)]

## What stands round the bunker, most needed first: kind, then where its middle
## would like to be, in cells from the bunker's (x towards the enemy).
const PLAN: Array[Array] = [
	[Kind.STAFF, Vector2(-1.5, 6.0)],
	[Kind.SIGNALS, Vector2(-5.0, -3.5)],
	[Kind.COMMAND, Vector2(0.5, -5.5)],
	[Kind.DISH, Vector2(4.5, 4.5)],
	[Kind.MOTOR, Vector2(6.0, -4.0)],
	[Kind.POWER, Vector2(-5.0, 1.0)],
	[Kind.NEST, Vector2(8.5, 2.0)],
	[Kind.STORES, Vector2(-7.0, 5.0)],
	[Kind.MOTOR, Vector2(-4.5, -7.5)],
	[Kind.NEST, Vector2(5.5, -8.0)],
	[Kind.WALL, Vector2(9.0, -2.0)],
	[Kind.STAFF, Vector2(-5.5, 10.0)],
	[Kind.WALL, Vector2(8.0, 6.5)],
	[Kind.NEST, Vector2(3.0, 9.0)],
	[Kind.FLANK, Vector2(1.0, -9.5)],
	[Kind.FLANK, Vector2(-1.0, 10.5)],
	[Kind.NEST, Vector2(-7.5, -8.5)],
	[Kind.NEST, Vector2(-9.0, 1.5)],
]
## How far a piece may stand from where it would like to, and the free cells
## kept between two of them, more between tents and vehicles than to a guard
## post. Army manuals keep about 15 m between vehicles and facilities: 3 cells
## at the scale the models are drawn (4.4 times life). A heavy tank gets
## through either.
const STRAY: int = 3
const LANE: int = 2
const SPREAD: int = 3
## Free ground kept round the middle of the spawn zone, where units gather.
const MUSTER: int = 2
## Free cells in front of the bunker's door.
const FORECOURT: int = 5


class Facility:
	var kind: Kind
	var cells: Rect2i


## GameMap.Side.
var side: int = 0
## The bunker's middle, in cells (CellGroup.center).
var center: Vector2 = Vector2.ZERO
## +1 when the front looks east, -1 when it looks west.
var front: int = 1
## The bunker first.
var facilities: Array[Facility] = []
## The guns that guard it (HqDefence).
var guns: Array[HqDefence.Gun] = []


## Smallest rectangle round the whole site.
func bounds() -> Rect2i:
	var r: Rect2i = facilities[0].cells
	for f: Facility in facilities:
		r = r.merge(f.cells)
	return r


## Whether `at` (cells) lies on a facility or within `margin` cells of one.
func covers(at: Vector2, margin: float = 0.0) -> bool:
	for f: Facility in facilities:
		if Rect2(f.cells).grow(margin).has_point(at):
			return true
	return false


## Cells `side`'s HQ hands out supply from: the bunker, not every sandbag of
## the site (a map without sites: the whole HQ).
static func supply_cells(map: GameMap, side: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for s: HqSite in map.hq_sites:
		if s.side == side:
			out.append_array(cells_of(s.facilities[0].cells))
	if map.hq_sites.is_empty():
		for g: CellGroup in map.hqs:
			if g.owner == side:
				out.append_array(g.cells)
	return out


## Spreads every HQ of `map` over the ground round it: MapLoader's last step.
static func spread(map: GameMap) -> void:
	for g: CellGroup in map.hqs:
		map.hq_sites.append(_lay_out(map, g))
	for s: HqSite in map.hq_sites:
		s.guns = HqDefence.lay_out(map, s)


static func _lay_out(map: GameMap, g: CellGroup) -> HqSite:
	var s: HqSite = HqSite.new()
	s.side = g.owner
	s.center = g.center
	s.front = 1 if g.center.x < map.width * 0.5 else -1
	var block: Array[Vector2i] = g.cells
	s._add(Kind.BUNKER if g.bounds().size.x % 2 == 0 else Kind.BUNKER_WIDE, g.center)
	_clear_block(map, block, s.facilities[0].cells)
	var busy: Dictionary[Vector2i, bool] = {}
	for o: CoverObject in map.cover_objects:
		busy[map.cell_of_m(o.pos)] = true
	for i: int in PLAN.size():
		var kind: Kind = PLAN[i][0]
		var like: Vector2 = PLAN[i][1] + Vector2(Scenery.mix(i, map.width, 7) % 3 - 1, Scenery.mix(i, map.width, 8) % 3 - 1) * 0.5
		var at: Vector2 = s._place_for(map, kind, g.center + like * s.front, busy)
		if at != Vector2.INF:
			s._add(kind, at)
	# Placed with room for its full SIZE; what stands there is as large as the
	# units, not as the map's cells, and blocks no more than that. The bunker
	# grows with the ground like the houses.
	for f: Facility in s.facilities.slice(1):
		f.cells = _shrunk(f.cells, map.std_cells(1.0))
	g.cells = []
	for f: Facility in s.facilities:
		for c: Vector2i in cells_of(f.cells):
			g.cells.append(c)
			map.terrain[map.index_of(c)] = Terrain.Type.HQ
	for zone: CellGroup in [map.player_spawn, map.enemy_spawn]:
		if zone != null:
			zone.cells = zone.cells.filter(func(c: Vector2i) -> bool: return map.terrain_at(c) != Terrain.Type.HQ)
	return s


static func cells_of(r: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			out.append(Vector2i(x, y))
	return out


func _add(kind: Kind, at: Vector2) -> void:
	var f: Facility = Facility.new()
	f.kind = kind
	f.cells = _rect(kind, at)
	facilities.append(f)


static func _rect(kind: Kind, at: Vector2) -> Rect2i:
	return Rect2i(Vector2i((at - Vector2(SIZE[kind]) * 0.5).round()), SIZE[kind])


## The middle of `r`, `k` times as large, in whole cells.
static func _shrunk(r: Rect2i, k: float) -> Rect2i:
	var size: Vector2i = Vector2i((Vector2(r.size) * k).round()).max(Vector2i.ONE)
	return Rect2i(r.position + (r.size - size) / 2, size)


## The free place for `kind` nearest to `like`, or INF.
func _place_for(map: GameMap, kind: Kind, like: Vector2, busy: Dictionary[Vector2i, bool]) -> Vector2:
	var best: Vector2 = Vector2.INF
	var best_d: float = INF
	for dy: int in range(-STRAY, STRAY + 1):
		for dx: int in range(-STRAY, STRAY + 1):
			var d: float = Vector2(dx, dy).length_squared()
			if d < best_d and _is_free(map, kind, _rect(kind, like + Vector2(dx, dy)), busy):
				best = like + Vector2(dx, dy)
				best_d = d
	return best


## Level open ground, with a way round it and LANE cells to every neighbour.
func _is_free(map: GameMap, kind: Kind, r: Rect2i, busy: Dictionary[Vector2i, bool]) -> bool:
	for f: Facility in facilities:
		if f.cells.grow(SPREAD if maxi(f.kind, kind) < Kind.NEST else LANE).intersects(r):
			return false
	var door: Rect2i = facilities[0].cells
	if door.merge(Rect2i(door.position + Vector2i(FORECOURT * front, 0), door.size)).intersects(r):
		return false
	for zone: CellGroup in [map.player_spawn, map.enemy_spawn]:
		if zone != null and r.grow(MUSTER).has_point(Vector2i(zone.center.floor())):
			return false
	var level: int = map.elevation_at(Vector2i(center.floor()))
	for c: Vector2i in cells_of(r.grow(1)):
		if not Movement.passable(map, c, true) or map.elevation_at(c) != level or map.is_ramp(c):
			return false
		if r.has_point(c) and (not is_open(map.terrain_at(c)) or map.works_at(c) != Works.Type.NONE or busy.has(c)):
			return false
	return true


## Whether something may be set up on terrain `t`.
static func is_open(t: int) -> bool:
	return t == Terrain.Type.PLAIN or t == Terrain.Type.PLAYER_SPAWN or t == Terrain.Type.ENEMY_SPAWN


## Gives back the cells of the picture's HQ `block` that the bunker leaves
## free: roads that ended at the block run on beside the bunker, the rest
## becomes the open ground next to it.
static func _clear_block(map: GameMap, block: Array[Vector2i], bunker: Rect2i) -> void:
	var fill: Dictionary[Vector2i, int] = {}
	for c: Vector2i in block:
		if not bunker.has_point(c):
			fill[c] = _nearest_open(map, c)
	var middle: Vector2 = Vector2(bunker.position) + Vector2(bunker.size) * 0.5
	for c: Vector2i in block:
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if not map.in_bounds(c - step) or map.terrain_at(c - step) != Terrain.Type.ROAD:
				continue
			var on: Vector2i = c
			while fill.has(on) and (Vector2(on) + Vector2(0.5, 0.5) - middle).dot(Vector2(step)) < 1.0:
				fill[on] = Terrain.Type.ROAD
				on += step
	for c: Vector2i in fill:
		map.terrain[map.index_of(c)] = fill[c]


static func _nearest_open(map: GameMap, c: Vector2i) -> int:
	var best: int = Terrain.Type.PLAIN
	var best_d: int = 1 << 20
	for dy: int in range(-4, 5):
		for dx: int in range(-4, 5):
			var n: Vector2i = c + Vector2i(dx, dy)
			var d: int = dx * dx + dy * dy
			if d < best_d and map.in_bounds(n) and is_open(map.terrain_at(n)):
				best = map.terrain_at(n)
				best_d = d
	return best
