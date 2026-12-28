class_name HqDefence
extends RefCounted
## What guards a headquarters from the first second (Peanut, 2026-12-28: no
## shield, defences of its own instead): machine gun nests and anti-tank guns
## round the site, and trenches and wire on the side that looks at the enemy.
## All of it is what infantry builds (FieldObject, Works) with the same
## numbers; it costs neither side supply or weight, and stays gone once shot
## to pieces. Every map and both sides get the same plan; each piece takes the
## free ground nearest to where the plan wants it.

## Guns, most needed first: FieldObject id, then where it would like to stand,
## in cells from the bunker (x towards the enemy).
const GUNS: Array[Array] = [
	[&"obj_mg", Vector2(12.0, -4.0)],
	[&"obj_mg", Vector2(12.0, 5.0)],
	[&"obj_at_gun", Vector2(11.0, 0.5)],
	[&"obj_at_gun", Vector2(8.0, -11.0)],
	[&"obj_at_gun", Vector2(8.0, 12.0)],
	[&"obj_mg", Vector2(2.0, -13.0)],
	[&"obj_mg", Vector2(2.0, 14.0)],
	[&"obj_mg", Vector2(-11.0, 0.0)],
]
## Lines across the front: Works.Type, the middle of the line, its length in cells.
const LINES: Array[Array] = [
	[Works.Type.TRENCH, Vector2(14.0, -4.0), 5],
	[Works.Type.TRENCH, Vector2(14.0, 5.0), 5],
	[Works.Type.WIRE, Vector2(17.0, -5.0), 7],
	[Works.Type.WIRE, Vector2(17.0, 6.0), 7],
]
## How far a gun may stand from where it would like to, and the cells kept
## free between two of them.
const STRAY: int = 6
const GAP: float = 3.0
## The same for a trench or a stretch of wire, whole or in part.
const LINE_STRAY: int = 2


class Gun:
	var object_id: StringName
	var cell: Vector2i


## The guns of the HQ at `site`; digs its trenches and lays its wire on `map`.
## Call once every HQ of the map is laid out.
static func lay_out(map: GameMap, site: HqSite) -> Array[Gun]:
	var guns: Array[Gun] = []
	var busy: Dictionary[Vector2i, bool] = {}
	for o: CoverObject in map.cover_objects:
		busy[map.cell_of_m(o.pos)] = true
	for row: Array in GUNS:
		var at: Vector2i = _place_for(map, site.center + (row[1] as Vector2) * site.front, guns, busy)
		if at.x >= 0:
			var g: Gun = Gun.new()
			g.object_id = row[0]
			g.cell = at
			guns.append(g)
			busy[at] = true
	for row: Array in LINES:
		for c: Vector2i in _line_for(map, site.center + (row[1] as Vector2) * site.front, row[2], busy):
			map.works[map.index_of(c)] = row[0]
			map.works_hp[map.index_of(c)] = Works.START_HP[row[0]]
	return guns


## Puts the guns of every HQ of `sim`'s map on the field, ready to fire.
static func man(sim: Simulation) -> void:
	for site: HqSite in sim.map.hq_sites:
		for g: Gun in site.guns:
			ObjectWorks.finish(sim, ObjectWorks.place(sim, site.side, g.object_id, g.cell))


## The free cell nearest to `like`, or (-1, -1).
static func _place_for(map: GameMap, like: Vector2, guns: Array[Gun], busy: Dictionary[Vector2i, bool]) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_d: float = INF
	var from: Vector2i = Vector2i(like.floor())
	for dy: int in range(-STRAY, STRAY + 1):
		for dx: int in range(-STRAY, STRAY + 1):
			var c: Vector2i = from + Vector2i(dx, dy)
			var d: float = Vector2(dx, dy).length_squared()
			if d < best_d and _is_open(map, c, busy) and _is_clear(map, c) \
					and not guns.any(func(g: Gun) -> bool: return Vector2(g.cell - c).length() < GAP):
				best = c
				best_d = d
	return best


## The open cells of the line of `length` across the front near `like` that has
## the most of them, the nearest such line.
static func _line_for(map: GameMap, like: Vector2, length: int, busy: Dictionary[Vector2i, bool]) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	var best_d: int = 0
	var from: Vector2i = Vector2i(like.floor()) - Vector2i(0, length / 2)
	for dy: int in range(-LINE_STRAY, LINE_STRAY + 1):
		for dx: int in range(-LINE_STRAY, LINE_STRAY + 1):
			var cells: Array[Vector2i] = []
			for k: int in length:
				var c: Vector2i = from + Vector2i(dx, dy + k)
				if _is_open(map, c, busy):
					cells.append(c)
			var d: int = dx * dx + dy * dy
			if cells.size() > best.size() or (cells.size() == best.size() and d < best_d):
				best = cells
				best_d = d
	return best


## Open ground off the roads with nothing on it.
static func _is_open(map: GameMap, c: Vector2i, busy: Dictionary[Vector2i, bool]) -> bool:
	return Movement.passable(map, c, true) and HqSite.is_open(map.terrain_at(c)) and not map.is_ramp(c) \
		and map.works_at(c) == Works.Type.NONE and not busy.has(c)


## Not on the ground where units gather, nor right against a facility.
static func _is_clear(map: GameMap, c: Vector2i) -> bool:
	for zone: CellGroup in [map.player_spawn, map.enemy_spawn]:
		if zone != null and Vector2(c).distance_to(zone.center) < HqSite.MUSTER + 1:
			return false
	for site: HqSite in map.hq_sites:
		if site.covers(Vector2(c) + Vector2(0.5, 0.5), 1.0):
			return false
	return true
