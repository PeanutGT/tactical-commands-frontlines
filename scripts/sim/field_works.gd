class_name FieldWorks
extends RefCounted
## Rules of field works (blend plan phase 1, docs/map_3d_plan.md section 7):
## infantry digs trenches and lays barbed wire cell by cell; a trench shelters
## infantry in it and hides it from afar, wire slows infantry crossing it;
## tanks drive wire flat, infantry cuts it, and artillery wears it down; nothing destroys a trench.
## The works themselves live in GameMap.works / works_hp and only change
## through Simulation.change_cells. Distances are in metres.

## Work per cell (starting values).
const TRENCH_SEC: float = 6.0
const WIRE_SEC: float = 4.0
const WIRE_CLEAR_SEC: float = 3.0
## Infantry in a trench takes this share of damage (−40%). Holding position
## there does not stack with it: the better of the two applies.
const TRENCH_DAMAGE_TAKEN: float = 0.6
## Infantry in a trench is only picked out within this share of a viewer's
## sight (−30%).
const TRENCH_SPOT: float = 0.7
## Infantry crosses wire at this share of its speed (−80%).
const WIRE_INFANTRY_SPEED: float = 0.2
## Vehicles with at least this much armour (light tanks and up) flatten wire
## they drive over.
const CRUSH_ARMOR: int = 8
## Longest trench or wire line one order lays.
const LINE_MAX_M: float = 200.0
## Machine-gun nest and observation post: one cell each, built in this long
## (starting values). Infantry in a nest reaches 20% further; infantry on a
## post sees 50% further.
const MG_NEST_SEC: float = 10.0
const OBS_POST_SEC: float = 8.0
const MG_NEST_RANGE: float = 1.2
const OBS_POST_SIGHT: float = 1.5


## Ticks a squad works on one cell to build `kind`, or to clear wire
## when `kind` is Works.Type.NONE.
static func work_ticks(kind: int) -> int:
	var sec: float = WIRE_CLEAR_SEC
	match kind:
		Works.Type.TRENCH:
			sec = TRENCH_SEC
		Works.Type.WIRE:
			sec = WIRE_SEC
		Works.Type.MG_NEST:
			sec = MG_NEST_SEC
		Works.Type.OBS_POST:
			sec = OBS_POST_SEC
	return roundi(sec * Simulation.TICK_RATE)


## Works can go on open ground infantry walks on: not on water, fords,
## bridges, marsh (holes fill with water), buildings or HQs, nor where other works already stand.
static func can_build(map: GameMap, c: Vector2i) -> bool:
	if not Movement.passable(map, c, false) or map.works_at(c) != Works.Type.NONE:
		return false
	var t: int = map.terrain_at(c)
	return t != Terrain.Type.BRIDGE and t != Terrain.Type.FORD and t != Terrain.Type.MARSH


## Whether infantry still has something to do on `c` for `kind`
## (Works.Type.NONE: cutting wire).
static func needs_work(map: GameMap, c: Vector2i, kind: int) -> bool:
	if not map.in_bounds(c):
		return false
	if kind == Works.Type.NONE:
		return map.works_at(c) == Works.Type.WIRE
	return can_build(map, c)


## What infantry builds cell by cell, for free: trenches only (Peanut,
## 2026-12-17, 6A). Wire, MG posts, observation posts and the rest cost
## supply and go down as a blueprint (FieldObject); the MG nests and
## observation posts among the works stand only where a map has them.
static func is_buildable_kind(kind: int) -> bool:
	return kind == Works.Type.TRENCH


## Trenches and wire go along a line; a nest or a post takes one cell.
static func is_line_kind(kind: int) -> bool:
	return kind == Works.Type.TRENCH or kind == Works.Type.WIRE


## Cells of a line of works from `a` to `b`, each touching the one before
## (8 directions), cut off at LINE_MAX_M and at the map edge.
static func line(map: GameMap, a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var cap: int = floori(map.meters_to_cells(LINE_MAX_M)) + 1
	var dx: int = absi(b.x - a.x)
	var dy: int = -absi(b.y - a.y)
	var sx: int = 1 if b.x > a.x else -1
	var sy: int = 1 if b.y > a.y else -1
	var err: int = dx + dy
	var c: Vector2i = a
	while out.size() < cap and map.in_bounds(c):
		out.append(c)
		if c == b:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			c.x += sx
		if e2 <= dx:
			err += dx
			c.y += sy
	return out
