class_name CoverObject
extends RefCounted
## One small piece of cover from a version 3 map's cover layer
## (docs/core_redesign.md section 13, docs/hegu_rework.md): a low wall, ruin,
## hedge, trench or sandbag line. Positions are world metres (x east, y south);
## the object is a `length_m` × `depth_m` box turned `rot_deg` clockwise from
## east, centred on `pos`. Soldiers read it through CoverField on the 5 m
## tactical grid. Values are starting values.
##
## cover.json: {"objects": [{"kind": "low_wall", "x": 50, "y": 32.5,
##   "length": 10, "depth": 0.5, "rot": 0}, ...]}; length, depth and rot are
## optional (defaults per kind below, rot 0).

enum Kind { LOW_WALL, RUIN, HEDGE, TRENCH, SANDBAG }

## cover.json name of each Kind, in enum order.
const KEYS: Array[String] = ["low_wall", "ruin", "hedge", "trench", "sandbag"]
## Share of hits it stops (hit chance × (1 − cover)), like SoldierRules.COVER_*.
const COVER: Array[float] = [0.45, 0.5, 0.25, 0.6, 0.55]
const DEFAULT_LENGTH_M: Array[float] = [10.0, 8.0, 15.0, 10.0, 4.0]
const DEFAULT_DEPTH_M: Array[float] = [0.5, 6.0, 1.5, 1.5, 1.0]
## Drawn height above the ground (metres); trenches are dug in, so 0.
const HEIGHT_M: Array[float] = [1.0, 2.0, 1.8, 0.0, 0.8]

var kind: int = Kind.LOW_WALL
var pos: Vector2 = Vector2.ZERO
var length_m: float = 0.0
var depth_m: float = 0.0
var rot_deg: float = 0.0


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
