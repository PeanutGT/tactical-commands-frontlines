class_name CoverObject
extends RefCounted
## One small piece of cover from a version 3 map's cover layer
## (docs/core_redesign.md section 13, docs/hegu_rework.md): a low wall, ruin,
## hedge, trench, sandbag line, rock, log, fence, crates, fuel drums, hay
## bale or car. Shells, tank guns and vehicles driving over it break it
## (Scenery); broken it gives BROKEN_COVER. Positions are world metres (x east, y south);
## the object is a `length_m` × `depth_m` box turned `rot_deg` clockwise from
## east, centred on `pos`. Soldiers read it through CoverField on the 5 m
## tactical grid. Values are starting values.
##
## cover.json: {"objects": [{"kind": "low_wall", "x": 50, "y": 32.5,
##   "length": 10, "depth": 0.5, "rot": 0}, ...]}; length, depth and rot are
## optional (defaults per kind below, rot 0).

enum Kind { LOW_WALL, RUIN, HEDGE, TRENCH, SANDBAG, ROCK, LOG, FENCE, CRATES, FUEL, HAY, CAR }

## cover.json name of each Kind, in enum order.
const KEYS: Array[String] = ["low_wall", "ruin", "hedge", "trench", "sandbag", "rock", "log", "fence", "crates", "fuel", "hay", "car"]
## Share of hits it stops (hit chance × (1 − cover)), like SoldierRules.COVER_*.
const COVER: Array[float] = [0.45, 0.5, 0.25, 0.6, 0.55, 0.55, 0.4, 0.1, 0.4, 0.2, 0.3, 0.45]
## The same once broken: a wall's stones and a burnt-out car still help.
const BROKEN_COVER: Array[float] = [0.15, 0.3, 0.0, 0.6, 0.2, 0.55, 0.0, 0.0, 0.1, 0.0, 0.0, 0.35]
## Loose things are as large as they are drawn (Scenery3D.OBJECTS), which is
## larger than life, like the soldiers and vehicles beside them.
const DEFAULT_LENGTH_M: Array[float] = [10.0, 14.0, 15.0, 10.0, 4.0, 7.0, 8.0, 10.0, 5.5, 5.5, 4.5, 20.0]
const DEFAULT_DEPTH_M: Array[float] = [0.5, 11.0, 1.5, 1.5, 1.0, 4.5, 0.8, 0.3, 5.0, 4.5, 8.0, 8.7]

## What a larger map (MapConfig.size_scale) does to each kind. Growth (hedges,
## rocks, ruins) grows all round like the houses and trees. Long low things
## only get longer, so that lines stay closed: a wall 1.5 times as high is too
## high to shoot over. Loose things stay the size of the units beside them.
enum Grows { ALL, LENGTH, NOTHING }
const GROWS: Array[Grows] = [Grows.LENGTH, Grows.ALL, Grows.ALL, Grows.LENGTH, Grows.NOTHING, Grows.ALL, Grows.NOTHING,
	Grows.LENGTH, Grows.NOTHING, Grows.NOTHING, Grows.NOTHING, Grows.NOTHING]

## A wall shields someone this close behind it, and this far past its ends.
const LEE_M: float = 4.0
const EDGE_M: float = 0.5
## Places along an object, and how many are offered.
const PLACE_GAP_M: float = 2.25
const MAX_PLACES: int = 9

var kind: int = Kind.LOW_WALL
var pos: Vector2 = Vector2.ZERO
var length_m: float = 0.0
var depth_m: float = 0.0
var rot_deg: float = 0.0
## How much taller than Kind says (RoundFlight.HEIGHT).
var tall: float = 1.0
## Knocked down, flattened or blown up (Scenery).
var broken: bool = false
## Unit vector along its length, worked out on first use.
var _along: Vector2 = Vector2.ZERO


static func make(p_kind: int, p_pos: Vector2, p_length_m: float = -1.0, p_rot_deg: float = 0.0, p_depth_m: float = -1.0) -> CoverObject:
	var o: CoverObject = CoverObject.new()
	o.kind = p_kind
	o.pos = p_pos
	o.length_m = p_length_m if p_length_m > 0.0 else DEFAULT_LENGTH_M[p_kind]
	o.depth_m = p_depth_m if p_depth_m > 0.0 else DEFAULT_DEPTH_M[p_kind]
	o.rot_deg = p_rot_deg
	return o


## One object from its cover.json entry; null with a line in `errors` when
## the entry is wrong.
static func from_dict(d: Dictionary, errors: PackedStringArray) -> CoverObject:
	var k: int = KEYS.find(str(d.get("kind", "")))
	if k < 0:
		errors.append("unknown kind \"%s\" (known: %s)" % [str(d.get("kind", "")), ", ".join(KEYS)])
		return null
	if not (d.has("x") and d.has("y")):
		errors.append("%s needs x and y (metres)" % KEYS[k])
		return null
	var length: float = float(d.get("length", DEFAULT_LENGTH_M[k]))
	var depth: float = float(d.get("depth", DEFAULT_DEPTH_M[k]))
	if length <= 0.0 or depth <= 0.0:
		errors.append("%s length and depth must be above 0 m" % KEYS[k])
		return null
	return make(k, Vector2(float(d["x"]), float(d["y"])), length, float(d.get("rot", 0.0)), depth)


## Moves and grows it for a map `scale` times as large as drawn.
func grow(scale: float) -> void:
	pos *= scale
	if GROWS[kind] != Grows.NOTHING:
		length_m *= scale
	if GROWS[kind] == Grows.ALL:
		depth_m *= scale
		tall *= scale


## Every object of a cover.json document; empty with `errors` filled when any
## entry is wrong, so a broken layer is never half loaded.
static func parse_list(doc: Variant, errors: PackedStringArray) -> Array[CoverObject]:
	var out: Array[CoverObject] = []
	if not (doc is Dictionary and (doc as Dictionary).get("objects") is Array):
		errors.append("cover layer needs {\"objects\": [...]}")
		return out
	var items: Array = (doc as Dictionary)["objects"]
	for i: int in items.size():
		var e: PackedStringArray = PackedStringArray()
		var o: CoverObject = from_dict(items[i], e) if items[i] is Dictionary else null
		if o == null:
			errors.append("object %d: %s" % [i, "; ".join(e) if not e.is_empty() else "not an object"])
		else:
			out.append(o)
	if not errors.is_empty():
		out.clear()
	return out


## Share of hits it stops as it stands now.
func cover() -> float:
	return BROKEN_COVER[kind] if broken else COVER[kind]


## Whether it only shields from fire crossing it (a wall), not all round
## (a trench or ruin one is inside of).
func is_directional() -> bool:
	return kind != Kind.TRENCH and kind != Kind.RUIN


## Metres from `p` to the nearest point of its box (0 inside).
func distance_to(p: Vector2) -> float:
	var a: Vector2 = _local(p).abs() - Vector2(length_m, depth_m) * 0.5
	return a.max(Vector2.ZERO).length()


## `p` along its length (x) and across it (y), metres from its middle.
func _local(p: Vector2) -> Vector2:
	if _along == Vector2.ZERO:
		_along = Vector2.from_angle(deg_to_rad(rot_deg))
	var d: Vector2 = p - pos
	return Vector2(d.dot(_along), d.dot(Vector2(-_along.y, _along.x)))


## Whether it covers someone at `p` from fire coming from `threat`: inside
## it, or for a wall within LEE_M behind it with the shot crossing it.
func shields(p: Vector2, threat: Vector2) -> bool:
	var a: Vector2 = _local(p)
	if not is_directional():
		return absf(a.x) <= length_m * 0.5 + EDGE_M and absf(a.y) <= depth_m * 0.5 + EDGE_M
	if absf(a.y) > depth_m * 0.5 + LEE_M:
		return false
	var b: Vector2 = _local(threat)
	if a.y * b.y >= 0.0:
		return false
	return absf(a.x + (b.x - a.x) * a.y / (a.y - b.y)) <= length_m * 0.5 + EDGE_M


## Half the size (x, y) of the ground it can shield, for bucketing.
func half_extent() -> Vector2:
	_local(pos)
	var l: float = length_m * 0.5 + EDGE_M
	var d: float = depth_m * 0.5 + (LEE_M if is_directional() else EDGE_M)
	return _along.abs() * l + Vector2(absf(_along.y), absf(_along.x)) * d


## Places to stand in its cover against `threat`, nearest to `from` first:
## along it every PLACE_GAP_M, a step behind a wall.
func places(from: Vector2, threat: Vector2) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var f: Vector2 = _local(from)
	var side: float = 0.0
	if is_directional():
		side = -signf(_local(threat).y) * (depth_m * 0.5 + 1.0)
	var across: Vector2 = Vector2(-_along.y, _along.x)
	var half: float = maxf(0.0, length_m * 0.5 - 0.5)
	var x0: float = clampf(f.x, -half, half)
	for k: int in MAX_PLACES:
		var x: float = x0 + PLACE_GAP_M * ((k + 1) / 2) * (1.0 if k % 2 == 1 else -1.0)
		if absf(x) <= half + 0.001:
			out.append(pos + _along * x + across * side)
	return out


## Tactical cells (`tactical_m` metres each) whose centre lies on the object,
## its depth widened by half a cell so even a thin wall covers one row; never
## empty (at least the cell under `pos`).
func tactical_cells(tactical_m: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var along: Vector2 = Vector2.from_angle(deg_to_rad(rot_deg))
	var across: Vector2 = Vector2(-along.y, along.x)
	var half_len: float = length_m * 0.5 + 0.001
	var half_dep: float = (depth_m + tactical_m) * 0.5
	var reach: float = Vector2(half_len, half_dep).length()
	var lo: Vector2i = Vector2i(((pos - Vector2.ONE * reach) / tactical_m).floor())
	var hi: Vector2i = Vector2i(((pos + Vector2.ONE * reach) / tactical_m).floor())
	for y: int in range(lo.y, hi.y + 1):
		for x: int in range(lo.x, hi.x + 1):
			var d: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) * tactical_m - pos
			if absf(d.dot(along)) <= half_len and absf(d.dot(across)) < half_dep:
				out.append(Vector2i(x, y))
	if out.is_empty():
		out.append(Vector2i((pos / tactical_m).floor()))
	return out
