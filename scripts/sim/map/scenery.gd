class_name Scenery
extends RefCounted
## What stands on the map and can be brought down during a match: buildings,
## woods and the cover objects (walls, hedges, cars, fuel drums...). Shells
## and tank guns wear them down, vehicles drive over what they can flatten,
## tanks push trees over. A building that gives out turns its cells into
## RUBBLE, a wood into FELLED ground: both stop blocking sight and let
## everyone through. Fuel drums and cars blow up.
##
## Pure state, no randomness: the Simulation takes what fell (take_fallen,
## take_bursts) each tick and changes the ground; the view follows
## `broken_log`, `hit_log` and the terrain. Damage is on the card scale (as
## for bridges and field works).

## One building: its cells (a square of up to 2 × 2) and what is left of it.
class Building:
	extends RefCounted
	var rect: Rect2i
	var hp: float
	var max_hp: float
	var fallen: bool = false

	func cells() -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				out.append(Vector2i(x, y))
		return out


## An explosion set off by a broken object.
class Burst:
	extends RefCounted
	var at: Vector2
	var radius_m: float
	var damage: float


## Durability (starting values): per building cell, per wood cell, and per
## CoverObject.Kind (0: cannot be broken). An 砲擊 takes 84, a missile 175, a
## tank round that strikes about 35.
const BUILDING_HP: float = 200.0
## Footprints of buildings in cells, largest first. The ordinary house is
## 2 × 2; maps leave a gap between houses, so each stands as it was laid
## out (tools/place_houses.py).
const HOUSE_SIZES: Array[Vector2i] = [Vector2i(3, 3), Vector2i(3, 2), Vector2i(2, 3), Vector2i(2, 2), Vector2i(2, 1), Vector2i(1, 2), Vector2i.ONE]
const TREES_HP: float = 120.0
const OBJECT_HP: Array[float] = [45.0, 90.0, 25.0, 0.0, 45.0, 0.0, 60.0, 10.0, 25.0, 15.0, 20.0, 45.0]
## Which vehicles flatten each kind by driving over it.
enum Crush { NEVER, ANY, HEAVY }
const CRUSH: Array[Crush] = [Crush.HEAVY, Crush.HEAVY, Crush.ANY, Crush.NEVER, Crush.HEAVY, Crush.NEVER, Crush.HEAVY, Crush.ANY,
	Crush.ANY, Crush.NEVER, Crush.ANY, Crush.HEAVY]
## Half a vehicle's width on top of the object's own box.
const CRUSH_REACH_M: float = 2.0
## What a tank driving through woods does to them each metre: three tanks
## through the middle of a cell clear it.
const TREES_PER_M: float = 2.0
## Blast radius (m) and damage of the kinds that blow up.
const BURSTS: Dictionary[int, Vector2] = {
	CoverObject.Kind.FUEL: Vector2(14.0, 90.0),
	CoverObject.Kind.CAR: Vector2(9.0, 45.0),
}

var map: GameMap
var buildings: Array[Building] = []
## Building index per cell, -1 for none.
var building_at: PackedInt32Array = PackedInt32Array()
## What is left of the woods on each cell (0 where there are none).
var trees: PackedFloat32Array = PackedFloat32Array()
## What is left of each cover object (map.cover_objects order).
var object_hp: PackedFloat32Array = PackedFloat32Array()
## Objects in the order they broke; cells of buildings that were hit and of
## woods that came down, in order. The view reads on from where it got to.
var broken_log: PackedInt32Array = PackedInt32Array()
var hit_log: Array[Vector2i] = []

var _rubble: Array[Vector2i] = []
var _felled: Array[Vector2i] = []
var _bursts: Array[Burst] = []


func _init(p_map: GameMap) -> void:
	map = p_map
	var n: int = map.width * map.height
	building_at.resize(n)
	building_at.fill(-1)
	trees.resize(n)
	for r: Rect2i in map.config.lots:
		if HOUSE_SIZES.has(r.size) and _free(r):
			_stand(r)
	for i: int in n:
		if map.terrain[i] == Terrain.Type.BUILDING:
			if building_at[i] < 0:
				_add_building(Vector2i(i % map.width, i / map.width))
		elif map.terrain[i] == Terrain.Type.FOREST:
			trees[i] = TREES_HP
	object_hp.resize(map.cover_objects.size())
	for k: int in object_hp.size():
		object_hp[k] = 0.0 if map.cover_objects[k].broken else OBJECT_HP[map.cover_objects[k].kind]


## The building on `cell`, standing or not, or null.
func building_on(cell: Vector2i) -> Building:
	if not map.in_bounds(cell):
		return null
	var b: int = building_at[map.index_of(cell)]
	return buildings[b] if b >= 0 else null


## Even spread of whole numbers from a cell, for choices that must come out
## the same every time.
static func mix(x: int, y: int, salt: int = 0) -> int:
	var h: int = (x * 374761393 + y * 668265263 + salt * 1274126177) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1103515245) & 0x7fffffff
	return h ^ (h >> 16)


# --- Damage ---

## Shells going off over everything within `radius_m` of `at_m`.
func blast(at_m: Vector2, radius_m: float, amount: float) -> void:
	strike(Rect2(at_m - Vector2.ONE * radius_m, Vector2.ONE * radius_m * 2.0),
		func(p: Vector2) -> float: return p.distance_to(at_m) - radius_m, amount)


## Takes `amount` once off every wood cell and object in `box` (metres) that
## the blast reaches, and off a building for each of its cells in it.
## `outside` (Callable(Vector2) -> float) is how far a point lies outside the
## blast, 0 or less inside.
func strike(box: Rect2, outside: Callable, amount: float) -> void:
	if amount <= 0.0:
		return
	var mpc: float = map.config.meters_per_cell
	var lo: Vector2i = map.cell_of_m(box.position).max(Vector2i.ZERO)
	var hi: Vector2i = map.cell_of_m(box.end).min(Vector2i(map.width - 1, map.height - 1))
	for y: int in range(lo.y, hi.y + 1):
		for x: int in range(lo.x, hi.x + 1):
			var i: int = y * map.width + x
			if trees[i] <= 0.0 and building_at[i] < 0:
				continue
			if outside.call((Vector2(x, y) + Vector2(0.5, 0.5)) * mpc) <= mpc * 0.5:
				damage_cell(Vector2i(x, y), amount)
	if object_hp.is_empty():
		return
	var done: Dictionary[int, bool] = {}
	for k: int in map.cover_index().within(box):
		if done.has(k):
			continue
		done[k] = true
		var o: CoverObject = map.cover_objects[k]
		if not o.broken and outside.call(o.pos) <= o.length_m * 0.5:
			damage_object(k, amount)


## A tank round (or the like) from `from_m` that went for `at_m`: what stood
## in its way there takes it, the target's shield, the trees around it or the
## building it stands against.
func shell_hit(from_m: Vector2, at_m: Vector2, amount: float) -> void:
	var c: Vector2i = map.cell_of_m(at_m)
	if not map.in_bounds(c):
		return
	for k: int in map.cover_index().at(at_m):
		var o: CoverObject = map.cover_objects[k]
		if not o.broken and o.shields(at_m, from_m):
			damage_object(k, amount)
			return
	if trees[map.index_of(c)] > 0.0:
		damage_cell(c, amount)
		return
	var way: Vector2 = from_m - at_m
	var side: Vector2i = Vector2i(int(signf(way.x)), 0) if absf(way.x) >= absf(way.y) else Vector2i(0, int(signf(way.y)))
	if building_on(c + side) != null:
		damage_cell(c + side, amount)


## A vehicle of `armor` drove `dist_m` and is now at `at_m`: it flattens what
## it stands on, and one heavy enough (FieldWorks.CRUSH_ARMOR) pushes trees
## over. True when it did anything.
func drive_over(at_m: Vector2, armor: int, dist_m: float) -> bool:
	var heavy: bool = armor >= FieldWorks.CRUSH_ARMOR
	var did: bool = false
	if not object_hp.is_empty():
		for k: int in map.cover_index().at(at_m):
			var o: CoverObject = map.cover_objects[k]
			var how: Crush = CRUSH[o.kind]
			if o.broken or how == Crush.NEVER or (how == Crush.HEAVY and not heavy) or o.distance_to(at_m) > CRUSH_REACH_M:
				continue
			_break(k)
			did = true
	if heavy:
		var c: Vector2i = map.cell_of_m(at_m)
		if map.in_bounds(c) and trees[map.index_of(c)] > 0.0:
			damage_cell(c, dist_m * TREES_PER_M)
			did = true
	return did


## Wears down the woods or the building on `cell`.
func damage_cell(cell: Vector2i, amount: float) -> void:
	var i: int = map.index_of(cell)
	if trees[i] > 0.0:
		trees[i] = maxf(0.0, trees[i] - amount)
		if trees[i] <= 0.0:
			hit_log.append(cell)
			_felled.append(cell)
		return
	var b: Building = building_on(cell)
	if b == null or b.fallen:
		return
	b.hp = maxf(0.0, b.hp - amount)
	hit_log.append(b.rect.position)
	if b.hp <= 0.0:
		b.fallen = true
		_rubble.append_array(b.cells())


func damage_object(k: int, amount: float) -> void:
	if object_hp[k] <= 0.0:
		return
	object_hp[k] -= amount
	if object_hp[k] > 0.0:
		return
	_break(k)
	var o: CoverObject = map.cover_objects[k]
	if BURSTS.has(o.kind):
		var b: Burst = Burst.new()
		b.at = o.pos
		b.radius_m = BURSTS[o.kind].x
		b.damage = BURSTS[o.kind].y
		_bursts.append(b)


func _break(k: int) -> void:
	object_hp[k] = 0.0
	map.cover_objects[k].broken = true
	broken_log.append(k)


# --- For the simulation ---

## Cells of buildings and of woods that came down since the last call:
## [rubble, felled].
func take_fallen() -> Array:
	var out: Array = [_rubble, _felled]
	_rubble = []
	_felled = []
	return out


func has_news() -> bool:
	return not (_rubble.is_empty() and _felled.is_empty() and _bursts.is_empty())


func take_bursts() -> Array[Burst]:
	var out: Array[Burst] = _bursts
	_bursts = []
	return out


func hash_parts() -> Array:
	var hp: PackedFloat32Array = PackedFloat32Array()
	for b: Building in buildings:
		hp.append(b.hp)
	return [hp, trees, object_hp]


## Joins the building cells at `c` into the largest building that fits.
func _add_building(c: Vector2i) -> void:
	for s: Vector2i in HOUSE_SIZES:
		if _free(Rect2i(c, s)):
			_stand(Rect2i(c, s))
			return


func _stand(r: Rect2i) -> void:
	var b: Building = Building.new()
	b.rect = r
	b.max_hp = BUILDING_HP * r.get_area()
	b.hp = b.max_hp
	for cell: Vector2i in b.cells():
		building_at[map.index_of(cell)] = buildings.size()
	buildings.append(b)


## Whether `r` is all building cells on one level that no building has yet.
func _free(r: Rect2i) -> bool:
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			var c: Vector2i = Vector2i(x, y)
			if not map.in_bounds(c) or map.terrain_at(c) != Terrain.Type.BUILDING or building_at[map.index_of(c)] >= 0 \
					or map.elevation_at(c) != map.elevation_at(r.position):
				return false
	return true
