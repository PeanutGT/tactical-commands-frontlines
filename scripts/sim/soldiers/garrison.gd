class_name Garrison
extends RefCounted
## Squads inside buildings (Peanut 2026-12-25). A squad ordered into a house
## walks to its nearest side, goes in and spreads out along the walls, where
## it sees and shoots out of every side of it. The house shelters the men
## (SoldierRules.COVER_BUILDING) and stops shells, which wear it down
## (Scenery); when it falls it falls on them. One squad to a building,
## whatever its size. Stopping keeps a squad inside, any order to go
## somewhere brings it out by the door it came in through.
##
## Nobody walks through houses otherwise: only the squad in it, and its medic
## for a man left behind in it, step on a building's cells.
##
## Static and deterministic: everything comes from the world's state.

## How far inside the walls the men stand.
const WALL_M: float = 2.5
## A general's squads on 防守 take a house this near their place in the line,
## if it is no further from what they hold than their place, or HOLD_M.
const POST_M: float = 60.0
const HOLD_M: float = 50.0
const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


# --- Which house ---

static func middle(world: SoldierWorld, b: Scenery.Building) -> Vector2:
	return (Vector2(b.rect.position) + Vector2(b.rect.size) * 0.5) * world.map.config.meters_per_cell


## The standing building `cell` belongs to, or null.
static func house_at(world: SoldierWorld, cell: Vector2i) -> Scenery.Building:
	var b: Scenery.Building = world.scenery.building_on(cell) if world.scenery != null else null
	return b if b != null and not b.fallen else null


## The squad in `b`, or null.
static func holder(world: SoldierWorld, b: Scenery.Building) -> Squad:
	for sq: Squad in world.squads:
		if sq.housed == b and not sq.is_wiped_out():
			return sq
	return null


static func is_free(world: SoldierWorld, b: Scenery.Building) -> bool:
	return not b.fallen and holder(world, b) == null


## Whether `sq` may set out for `b`: nobody its side knows of is in it and no
## other squad of its side is on its way there.
static func open_to(world: SoldierWorld, sq: Squad, b: Scenery.Building) -> bool:
	if b.fallen:
		return false
	for o: Squad in world.squads:
		if o == sq or o.is_wiped_out():
			continue
		if o.side == sq.side and (o.housed == b or o.house_target == b):
			return false
		if o.housed == b and world._known(sq.side, o):
			return false
	return true


## The building open to `sq` whose middle is nearest `at_m`, within `reach`.
static func nearest_open(world: SoldierWorld, sq: Squad, at_m: Vector2, reach: float) -> Scenery.Building:
	if world.scenery == null:
		return null
	var map: GameMap = world.map
	var here: Vector2i = map.cell_of_m(at_m)
	var r: int = ceili(reach / map.config.meters_per_cell)
	var best: Scenery.Building = null
	var best_d: float = reach
	for y: int in range(maxi(0, here.y - r), mini(map.height, here.y + r + 1)):
		for x: int in range(maxi(0, here.x - r), mini(map.width, here.x + r + 1)):
			var k: int = world.scenery.building_at[y * map.width + x]
			if k < 0:
				continue
			var b: Scenery.Building = world.scenery.buildings[k]
			if b == best or b.fallen:
				continue
			var d: float = middle(world, b).distance_to(at_m)
			if d < best_d and open_to(world, sq, b):
				best = b
				best_d = d
	return best


## The cell beside `b` nearest `sq` that it can walk to and go in from, or
## NO_CELL.
static func _door_for(world: SoldierWorld, sq: Squad, b: Scenery.Building) -> Vector2i:
	var map: GameMap = world.map
	var from: Vector2i = map.cell_of_m(sq.anchor)
	var best: Vector2i = GroupOrder.NO_CELL
	var best_d2: int = 0
	for c: Vector2i in b.cells():
		for side: Vector2i in SIDES:
			var n: Vector2i = c + side
			var d2: int = (n - from).length_squared()
			if (best == GroupOrder.NO_CELL or d2 < best_d2) and _opens(map, b, n) and world.reachable_near(from, n, false) == n:
				best = n
				best_d2 = d2
	return best


## Whether one can go into `b` from cell `n`.
static func _opens(map: GameMap, b: Scenery.Building, n: Vector2i) -> bool:
	if b.rect.has_point(n) or not Movement.passable(map, n, false):
		return false
	for side: Vector2i in SIDES:
		if b.rect.has_point(n + side) and not map.cliff_between(n, n + side):
			return true
	return false


# --- In and out ---

## Sends `sq` to `b`; false when it cannot get there.
static func go(world: SoldierWorld, sq: Squad, b: Scenery.Building) -> bool:
	if sq.riding != null or sq.housed == b:
		return sq.housed == b
	if b.fallen:
		return false
	leave(world, sq)
	var door: Vector2i = _door_for(world, sq, b)
	if door == GroupOrder.NO_CELL:
		return false
	world.order_move(sq, _mid(world, door), true)
	sq.house_target = b
	return true


## Each tick for a squad on its way to a house: in once it stands beside it;
## called off when the house fell, was taken or cannot be reached.
static func arrive(world: SoldierWorld, sq: Squad) -> void:
	var b: Scenery.Building = sq.house_target
	var at: Vector2i = world.map.cell_of_m(sq.anchor)
	if b.fallen:
		world.order_halt(sq)
	elif _opens(world.map, b, at):
		if holder(world, b) != null:
			world.order_halt(sq)
			return
		world.order_halt(sq)
		sq.housed = b
		sq.last_house = b
		sq.door = at
		sq.anchor = middle(world, b)
		sq.target = sq.anchor
		sq.bounding = false
	elif not sq.moving and not sq.needs_path:
		sq.house_target = null


## Its leader's place is at the door again; the men follow.
static func leave(world: SoldierWorld, sq: Squad) -> void:
	sq.house_target = null
	if sq.housed == null:
		return
	sq.housed = null
	sq.anchor = door_m(world, sq)
	sq.target = sq.anchor


## Where it came in, or the nearest ground to it one can stand on.
static func door_m(world: SoldierWorld, sq: Squad) -> Vector2:
	var at: Vector2 = _mid(world, sq.door)
	return at if Movement.passable(world.map, sq.door, false) else world._bank(at)


## `cells` of buildings have just come down: whoever stood in them is hurt,
## and the squads that held them are on open rubble.
static func collapse(world: SoldierWorld, cells: Array[Vector2i]) -> void:
	for sq: Squad in world.squads:
		if sq.housed != null and sq.housed.fallen:
			sq.housed = null
			sq.anchor = world._bank(sq.anchor)
			sq.target = sq.anchor
		if sq.last_house == null or not sq.last_house.fallen:
			continue
		for s: Soldier in sq.soldiers:
			if s.state != Soldier.State.DEAD and not s.mounted and cells.has(world.map.cell_of_m(s.ground_pos())):
				world.damage(s, SoldierRules.COLLAPSE_DAMAGE * world.rng.next_float())
		sq.last_house = null


# --- The men ---

## Where the man in slot `i` of `sq` stands in its house: along the walls,
## evenly all the way round.
static func place(world: SoldierWorld, sq: Squad, i: int) -> Vector2:
	var mpc: float = world.map.config.meters_per_cell
	var box: Rect2 = Rect2(Vector2(sq.housed.rect.position) * mpc, Vector2(sq.housed.rect.size) * mpc).grow(-WALL_M)
	var along: float = (i + 0.5) / sq.soldiers.size() * (box.size.x + box.size.y) * 2.0
	if along < box.size.x:
		return box.position + Vector2(along, 0.0)
	along -= box.size.x
	if along < box.size.y:
		return Vector2(box.end.x, box.position.y + along)
	along -= box.size.y
	if along < box.size.x:
		return box.end - Vector2(along, 0.0)
	return Vector2(box.position.x, box.end.y - (along - box.size.x))


## The next point on the way of `s` to his place `goal` in the house: to the
## door, in through it, then straight there.
static func way_in(world: SoldierWorld, s: Soldier, goal: Vector2) -> Vector2:
	var sq: Squad = s.squad
	var at: Vector2i = world.map.cell_of_m(s.ground_pos())
	if sq.housed.rect.has_point(at):
		return goal
	if at != sq.door:
		return world._way_to_slot(s, _mid(world, sq.door))
	var mpc: float = world.map.config.meters_per_cell
	var box: Rect2 = Rect2(Vector2(sq.housed.rect.position) * mpc, Vector2(sq.housed.rect.size) * mpc).grow(-WALL_M)
	return _mid(world, sq.door).clamp(box.position, box.end)


## Whether `s` is still in the house his squad has left.
static func left_inside(world: SoldierWorld, s: Soldier) -> bool:
	var b: Scenery.Building = s.squad.last_house
	return b != null and s.squad.housed == null and not b.fallen and b.rect.has_point(world.map.cell_of_m(s.ground_pos()))


## Whether `s` may step from `from` to `to`, a cell infantry cannot enter.
static func may_step(world: SoldierWorld, s: Soldier, from: Vector2i, to: Vector2i) -> bool:
	var sq: Squad = s.squad
	var b: Scenery.Building = sq.last_house
	if b == null or b.fallen or not b.rect.has_point(to):
		return false
	if b.rect.has_point(from):
		return true
	return (sq.housed == b or s.role == Soldier.Role.MEDIC or s.fetch != null) and not world.map.cliff_between(from, to)


# --- Generals ---

## 防守: puts the squads of `elems` into houses close to their `spots`;
## returns those still to be placed in the line.
static func man_houses(world: SoldierWorld, order: GroupOrder, elems: Array[GroupUnit], spots: Dictionary[int, Vector2]) -> Array[GroupUnit]:
	var rest: Array[GroupUnit] = []
	var target: Vector2 = _mid(world, order.target)
	for e: GroupUnit in elems:
		var sq: Squad = e as Squad
		if sq == null or GroupLeader.is_rear(sq.type):
			rest.append(e)
			continue
		var spot: Vector2 = spots[sq.id]
		var most: float = maxf(HOLD_M, spot.distance_to(target))
		var b: Scenery.Building = sq.housed if sq.housed != null else sq.house_target
		if b == null or not _suits(world, b, spot, target, most):
			b = nearest_open(world, sq, spot, POST_M)
			if b == null or not _suits(world, b, spot, target, most) or not go(world, sq, b):
				rest.append(e)
	return rest


static func _suits(world: SoldierWorld, b: Scenery.Building, spot: Vector2, target: Vector2, most: float) -> bool:
	var at: Vector2 = middle(world, b)
	return at.distance_to(spot) <= POST_M and at.distance_to(target) <= most


static func _mid(world: SoldierWorld, cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * world.map.config.meters_per_cell
