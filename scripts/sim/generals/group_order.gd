class_name GroupOrder
extends RefCounted
## A general's order for its group (docs/core_redesign.md section 6). The
## general places its units, keeps them in line, pulls back shaken ones and
## keeps idle ones in supply (GroupLeader).
##
## STANDBY: stay put. ATTACK: attack-move together to `target`. DEFEND: hold
## a line at `target`, infantry dig in. SCREEN: a thin line at `target`
## facing the enemy, no digging in. FLANK: march to `waypoint`, to one side of
## `target`, then attack `target` from there.
##
## An order can be drawn on the map (`path`). ATTACK and FLANK follow the
## stroke point by point to its end, `target`; DEFEND and SCREEN spread out
## along it and face the side the enemy's home is on.

enum Kind { STANDBY, ATTACK, DEFEND, SCREEN, FLANK }

const KIND_COUNT: int = 5
const NAMES: Array[String] = ["待命", "攻擊", "防守", "掩護", "迂迴"]
const NO_CELL: Vector2i = Vector2i(-1, -1)

var kind: Kind = Kind.STANDBY
var target: Vector2i = NO_CELL
## FLANK only: where the group goes first.
var waypoint: Vector2i = NO_CELL
## FLANK: false on the way to the waypoint, true once it turned to attack.
var turned: bool = false
## Which way the line faces (cells, unit length), fixed when the order (or
## FLANK's turn) is carried out.
var forward: Vector2 = Vector2.ZERO
var issued_tick: int = 0
## The stroke it was drawn with (cells), empty when it was just clicked.
var path: Array[Vector2i] = []
## Route orders: the point of `path` the group is on its way to.
var leg: int = 0
## ATTACK under fire: which half of its squads goes forward, since when (Tactics).
var turn_half: int = 0
## Defending squad -> [its place in the line, the cover it took there,
## the way it faces].
var dug_in: Dictionary[int, PackedVector2Array] = {}
var turn_tick: int = 0

## Most points a stroke may have.
const MAX_POINTS: int = 8
const SIDE_MIN: float = 0.35


static func make(p_kind: Kind, p_target: Vector2i, tick: int, p_path: Array[Vector2i] = []) -> GroupOrder:
	var o: GroupOrder = GroupOrder.new()
	o.kind = p_kind
	o.target = p_target if p_kind != Kind.STANDBY else NO_CELL
	o.issued_tick = tick
	if p_kind != Kind.STANDBY and p_path.size() >= 2:
		o.path = p_path.duplicate()
		o.target = p_path.back() if o.is_route() else Vector2i(o.along(0.5).floor())
	return o


## Holds a line instead of going somewhere.
static func is_line_kind(k: Kind) -> bool:
	return k == Kind.DEFEND or k == Kind.SCREEN


## A drawn arrow, followed point by point.
func is_route() -> bool:
	return path.size() >= 2 and not is_line_kind(kind)


## A drawn line, held from end to end.
func is_drawn_line() -> bool:
	return path.size() >= 2 and is_line_kind(kind)


## Where the group goes now (cells).
func goal() -> Vector2i:
	return path[leg] if is_route() else target


func on_last_leg() -> bool:
	return not is_route() or leg >= path.size() - 1


## The point `share` (0..1) of the way along the stroke, in cells.
func along(share: float) -> Vector2:
	var left: float = share * _length()
	for i: int in range(1, path.size()):
		var d: float = Vector2(path[i - 1]).distance_to(Vector2(path[i]))
		if left <= d and d > 0.0:
			return _mid(path[i - 1]).lerp(_mid(path[i]), left / d)
		left -= d
	return _mid(path.back())


## Unit normal of the stroke at `share`, on the side `toward` points to.
func normal_at(share: float, toward: Vector2) -> Vector2:
	var left: float = share * _length()
	for i: int in range(1, path.size()):
		var way: Vector2 = Vector2(path[i] - path[i - 1])
		if way == Vector2.ZERO:
			continue
		if left <= way.length() + 0.001:
			return _side(way, toward)
		left -= way.length()
	return line_forward(toward)


## Which way a drawn line faces as a whole: the side `toward` points to. One
## drawn (nearly) along `toward` has no such side and faces to the left of
## the stroke, like a move drawn as a line.
func line_forward(toward: Vector2) -> Vector2:
	if not is_drawn_line():
		return toward
	var way: Vector2 = Vector2(path.back() - path[0])
	var left: Vector2 = way.orthogonal().normalized()
	return _side(way, left if absf(left.dot(toward)) < SIDE_MIN else toward)


static func _side(way: Vector2, toward: Vector2) -> Vector2:
	var n: Vector2 = way.orthogonal().normalized()
	if n == Vector2.ZERO:
		return toward
	return n if n.dot(toward) >= 0.0 else -n


static func _mid(c: Vector2i) -> Vector2:
	return Vector2(c) + Vector2(0.5, 0.5)


func _length() -> float:
	var sum: float = 0.0
	for i: int in range(1, path.size()):
		sum += Vector2(path[i - 1]).distance_to(Vector2(path[i]))
	return sum


## A hand-drawn stroke with only its corners left: points closer than
## `slack` cells to the line between the ones kept go, at most MAX_POINTS stay.
static func simplify(stroke: PackedVector2Array, slack: float) -> Array[Vector2i]:
	var keep: PackedVector2Array = _corners(stroke, slack)
	while keep.size() > MAX_POINTS:
		slack *= 1.5
		keep = _corners(stroke, slack)
	var out: Array[Vector2i] = []
	for p: Vector2 in keep:
		var c: Vector2i = Vector2i(p.floor())
		if out.is_empty() or out.back() != c:
			out.append(c)
	return out


static func _corners(pts: PackedVector2Array, slack: float) -> PackedVector2Array:
	if pts.size() <= 2:
		return pts
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[pts.size() - 1]
	var far: float = 0.0
	var at: int = 0
	for i: int in range(1, pts.size() - 1):
		var d: float = pts[i].distance_to(Geometry2D.get_closest_point_to_segment(pts[i], a, b))
		if d > far:
			far = d
			at = i
	if far <= slack:
		return PackedVector2Array([a, b])
	var left: PackedVector2Array = _corners(pts.slice(0, at + 1), slack)
	left.append_array(_corners(pts.slice(at), slack).slice(1))
	return left


## Every order but STANDBY needs a target cell.
static func needs_target(k: Kind) -> bool:
	return k != Kind.STANDBY


func hash_parts() -> Array:
	return [kind, target, waypoint, turned, forward, issued_tick, path, leg]
