class_name BridgeDeck
extends RefCounted
## Course of one bridge's deck in the 3D view: straight from bank to bank along
## the road, its height at a row of joints set so that neither the banks nor
## the water of any of its cells comes through it. Bridges3D draws it, and
## HeightField stands units on it.

## The deck runs this far onto each bank, sloping down to it over RAMP cells.
const ONTO_BANK: float = 0.9
const RAMP: float = 0.8
const MIN_WIDTH: float = 1.5
## Width of the deck as a share of what its cells span across the road.
const WIDTH_SHARE: float = 0.86
## Room for the parapets beside a main road, both sides together.
const VERGE: float = 0.35
## Least height of the deck over the banks it lies on.
const CLEAR: float = 0.02
## Steepest the deck runs down from a high bank, height per cell.
const GRADE: float = 0.3
## Distance between the places where the ground under the deck is measured.
const PROBE: float = 0.125

var along: Vector2
var side: Vector2
## Middle of the deck's width, where `along` counts from 0.
var mid: Vector2
var half: float
var main_road: bool
## Lowest level among the bridge's cells: the river's banks.
var base: float
## Places of the joints along the deck, end to end, and its height at each.
var joints: PackedFloat32Array = PackedFloat32Array()
var heights: PackedFloat32Array = PackedFloat32Array()


func _init(field: HeightField, map: GameMap, b: CellGroup) -> void:
	along = Bridges3D.heading(map, b)
	side = along.orthogonal()
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = Vector2(-INF, -INF)
	base = INF
	for c: Vector2i in b.cells:
		var d: Vector2 = Vector2(c) + Vector2(0.5, 0.5) - b.center
		lo = lo.min(Vector2(d.dot(along), d.dot(side)))
		hi = hi.max(Vector2(d.dot(along), d.dot(side)))
		base = minf(base, field.cell_height(c))
	var span: float = hi.y - lo.y + 1.0
	main_road = span >= 1.9
	half = maxf(span * WIDTH_SHARE, RoadLines.MAIN_WIDTH + VERGE if main_road else MIN_WIDTH) * 0.5
	mid = b.center + side * (lo.y + hi.y) * 0.5
	var from: float = lo.x - 0.5 - ONTO_BANK
	var to: float = hi.x + 0.5 + ONTO_BANK
	var a: float = from + RAMP
	var z: float = to - RAMP
	var n: int = maxi(1, roundi(z - a))
	joints.append(from)
	for i: int in n + 1:
		joints.append(lerpf(a, z, float(i) / n))
	joints.append(to)
	_level(field)


## Height of the deck at `s` along it.
func height(s: float) -> float:
	var i: int = clampi(joints.bsearch(s) - 1, 0, joints.size() - 2)
	return lerpf(heights[i], heights[i + 1], clampf((s - joints[i]) / (joints[i + 1] - joints[i]), 0.0, 1.0))


## Height of the deck over the map point `p`, NAN beside it.
func height_over(p: Vector2) -> float:
	var s: float = (p - mid).dot(along)
	if s < joints[0] or s > joints[-1] or absf((p - mid).dot(side)) > half:
		return NAN
	return height(s)


## Cells the deck reaches.
func bounds() -> Rect2i:
	var r: Rect2 = Rect2(mid + along * joints[0], Vector2.ZERO)
	for s: float in [joints[0], joints[-1]]:
		for e: float in [-half, half]:
			r = r.expand(mid + along * s + side * e)
	var at: Vector2i = Vector2i(r.position.floor())
	return Rect2i(at, Vector2i(r.end.floor()) - at + Vector2i.ONE)


## Lays the joints on what is under them, eases steep steps, then lifts each piece of deck clear
## of what still comes through between them.
func _level(field: HeightField) -> void:
	for i: int in joints.size():
		# A point's own cells in the middle of a bridge are no bridge cells.
		var least: float = base + (CLEAR if i == 0 or i == joints.size() - 1 else ViewMath3D.DECK_H)
		heights.append(maxf(least, _under(field, joints[i])))
	for i: int in range(1, joints.size()):
		heights[i] = maxf(heights[i], heights[i - 1] - GRADE * (joints[i] - joints[i - 1]))
	for i: int in range(joints.size() - 2, -1, -1):
		heights[i] = maxf(heights[i], heights[i + 1] - GRADE * (joints[i + 1] - joints[i]))
	for i: int in joints.size() - 1:
		var probes: int = maxi(1, ceili((joints[i + 1] - joints[i]) / PROBE))
		var lift: float = 0.0
		for j: int in range(1, probes):
			var t: float = float(j) / probes
			lift = maxf(lift, _under(field, lerpf(joints[i], joints[i + 1], t)) - lerpf(heights[i], heights[i + 1], t))
		heights[i] += lift
		heights[i + 1] += lift


## Lowest the deck may lie at `s`: over the ground, and DECK_H over the level
## of the bridge's own cells.
func _under(field: HeightField, s: float) -> float:
	var out: float = -INF
	var probes: int = ceili(half * 2.0 / PROBE)
	for j: int in probes + 1:
		var p: Vector2 = mid + along * s + side * lerpf(-half, half, float(j) / probes)
		var c: Vector2i = Vector2i(p.floor())
		if not field.has(c):
			continue
		out = maxf(out, field.ground_at(p) + CLEAR)
		if field.is_bridge(c):
			out = maxf(out, field.cell_height(c) + ViewMath3D.DECK_H)
	return out if out > -INF else base + CLEAR
