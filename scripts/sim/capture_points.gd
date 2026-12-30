class_name CapturePoints
extends RefCounted
## Points of interest changing hands (section 6): a side whose units stand
## alone on a point for CAPTURE_SEC takes it. Enemies there too pause the count;
## nobody there, or only the owner, resets it.

## 15 s is Peanut's number: at 5 s a point fell to whoever ran past it.
const CAPTURE_SEC: int = 15
const CAPTURE_TICKS: int = CAPTURE_SEC * Simulation.TICK_RATE
## Units this close to a point's centre count as on it (90 m since Peanut
## asked for larger points, 60 before; every map keeps far more between points).
const RADIUS_M: float = 90.0

var map: GameMap
## RADIUS_M in cells on this map.
var radius_cells: float = 0.0
## GameMap.Side holding each point (map.pois order), or CellGroup.NO_OWNER.
var owner: Array[int] = []
## Side currently taking each point, or CellGroup.NO_OWNER.
var taker: Array[int] = []
## Ticks the taker has held each point uncontested so far.
var progress: Array[int] = []
## Sides with units on each point this tick, one bit per GameMap.Side.
var presence: Array[int] = []


func _init(p_map: GameMap) -> void:
	map = p_map
	radius_cells = map.meters_to_cells(RADIUS_M)
	for i: int in map.pois.size():
		owner.append(CellGroup.NO_OWNER)
		taker.append(CellGroup.NO_OWNER)
		progress.append(0)
		presence.append(0)


func held_by(side: int) -> int:
	return owner.count(side)


## 0..1 of the way to taking point `i`.
func share(i: int) -> float:
	return float(progress[i]) / CAPTURE_TICKS


## Whether point `i` has an enemy of `side` on it (being taken or contested).
func under_attack(i: int, side: int) -> bool:
	return presence[i] & (1 << (1 - side)) != 0


## Routing units, passengers, supply trucks and buildings neither take nor
## contest a point.
## `others`: squads and vehicles of the soldiers' world, (x, y) in cells
## and the side in z.
func update(units: Array[SimUnit], others: Array[Vector3] = []) -> void:
	var r: float = radius_cells * Simulation.SUBCELL
	var takers: Array[SimUnit] = []
	for u: SimUnit in units:
		if u.on_map() and u.is_alive() and not u.routing and not u.is_convoy() and not u.type.structure:
			takers.append(u)
	# Every squad and vehicle against every point, each tick: places apart.
	var spots: PackedVector2Array = PackedVector2Array()
	for o: Vector3 in others:
		spots.append(Vector2(o.x, o.y))
	var reach2: float = radius_cells * radius_cells
	for i: int in map.pois.size():
		var centre: Vector2 = map.pois[i].center * Simulation.SUBCELL
		var present: Array[bool] = [false, false]
		for u: SimUnit in takers:
			if Vector2(u.pos).distance_squared_to(centre) <= r * r:
				present[u.side] = true
		var middle: Vector2 = map.pois[i].center
		var k: int = 0
		for p: Vector2 in spots:
			if p.distance_squared_to(middle) <= reach2:
				present[int(others[k].z)] = true
			k += 1
		presence[i] = (1 if present[0] else 0) | (2 if present[1] else 0)
		if present[0] and present[1]:
			continue
		var side: int = 0 if present[0] else (1 if present[1] else CellGroup.NO_OWNER)
		if side == CellGroup.NO_OWNER or side == owner[i]:
			taker[i] = CellGroup.NO_OWNER
			progress[i] = 0
			continue
		if taker[i] != side:
			taker[i] = side
			progress[i] = 0
		progress[i] += 1
		if progress[i] >= CAPTURE_TICKS:
			owner[i] = side
			taker[i] = CellGroup.NO_OWNER
			progress[i] = 0
