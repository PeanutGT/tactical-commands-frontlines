class_name Ragdoll
extends RefCounted
## One man who has just gone down, falling as the shot or blast sends him.
## Only for the eye: the simulation knows nothing of it.
##
## He is a handful of points held together by lengths (Verlet), in the space of
## his model: metres, y up, z the way he faced. The bones follow the points, and
## their matrices go into a row of ManModels' second texture, so he is
## drawn like everybody else. Houses, walls, vehicles and other men stop or
## part him when he is given them (`walls`). Once he lies still he costs nothing more; the row
## is his until nobody holds the Ragdoll any longer.

enum P { HIPS, CHEST, HIP_L, HIP_R, SHOULDER_L, SHOULDER_R, NECK, HEAD, ELBOW_L, ELBOW_R, HAND_L, HAND_R,
	KNEE_L, KNEE_R, ANKLE_L, ANKLE_R, TOE_L, TOE_R, GUN_A, GUN_B, PACK_L, PACK_R }

## Bone and place on it of every point, in the order of P.
const ON: Array[Array] = [
	[&"hips", Vector3.ZERO], [&"chest", Vector3.ZERO], [&"thigh.L", Vector3.ZERO], [&"thigh.R", Vector3.ZERO],
	[&"arm.L", Vector3.ZERO], [&"arm.R", Vector3.ZERO], [&"head", Vector3.ZERO], [&"head", Vector3(0.0, 0.15, 0.0)],
	[&"fore.L", Vector3.ZERO], [&"fore.R", Vector3.ZERO], [&"hand.L", Vector3(0.0, 0.06, 0.0)], [&"hand.R", Vector3(0.0, 0.06, 0.0)],
	[&"shin.L", Vector3.ZERO], [&"shin.R", Vector3.ZERO], [&"foot.L", Vector3.ZERO], [&"foot.R", Vector3.ZERO],
	[&"foot.L", Vector3(0.0, -0.045, 0.17)], [&"foot.R", Vector3(0.0, -0.045, 0.17)],
	[&"weapon", Vector3(0.0, -0.03, -0.32)], [&"weapon", Vector3(0.0, 0.0, 0.5)],
	[&"chest", Vector3(0.11, 0.0, -0.25)], [&"chest", Vector3(-0.11, 0.0, -0.25)]]
## How thick he is there: no point comes closer to the ground.
const THICK: PackedFloat32Array = [0.12, 0.12, 0.10, 0.10, 0.08, 0.08, 0.08, 0.15, 0.05, 0.05, 0.045, 0.045,
	0.065, 0.065, 0.055, 0.055, 0.03, 0.03, 0.05, 0.03, 0.07, 0.07]
## Pairs that keep their distance.
const STIFF: Array[Vector2i] = [
	Vector2i(P.HIPS, P.CHEST), Vector2i(P.HIPS, P.HIP_L), Vector2i(P.HIPS, P.HIP_R), Vector2i(P.HIP_L, P.HIP_R),
	Vector2i(P.CHEST, P.SHOULDER_L), Vector2i(P.CHEST, P.SHOULDER_R), Vector2i(P.SHOULDER_L, P.SHOULDER_R),
	Vector2i(P.CHEST, P.NECK), Vector2i(P.NECK, P.SHOULDER_L), Vector2i(P.NECK, P.SHOULDER_R),
	Vector2i(P.PACK_L, P.CHEST), Vector2i(P.PACK_L, P.SHOULDER_L), Vector2i(P.PACK_L, P.SHOULDER_R), Vector2i(P.PACK_L, P.NECK),
	Vector2i(P.PACK_R, P.CHEST), Vector2i(P.PACK_R, P.SHOULDER_L), Vector2i(P.PACK_R, P.SHOULDER_R), Vector2i(P.PACK_R, P.NECK),
	Vector2i(P.PACK_L, P.PACK_R), Vector2i(P.NECK, P.HEAD),
	Vector2i(P.SHOULDER_L, P.ELBOW_L), Vector2i(P.ELBOW_L, P.HAND_L), Vector2i(P.SHOULDER_R, P.ELBOW_R), Vector2i(P.ELBOW_R, P.HAND_R),
	Vector2i(P.HIP_L, P.KNEE_L), Vector2i(P.KNEE_L, P.ANKLE_L), Vector2i(P.HIP_R, P.KNEE_R), Vector2i(P.KNEE_R, P.ANKLE_R),
	Vector2i(P.ANKLE_L, P.TOE_L), Vector2i(P.ANKLE_R, P.TOE_R), Vector2i(P.GUN_A, P.GUN_B)]
## Pairs that may come this near and this far (shares of their distance when
## he stands straight): how far the joints bend.
const BENDS: Array[Array] = [
	[P.HIPS, P.NECK, 0.8, 1.01], [P.HIP_L, P.CHEST, 0.85, 1.1], [P.HIP_R, P.CHEST, 0.85, 1.1],
	[P.HIP_L, P.SHOULDER_L, 0.75, 1.1], [P.HIP_R, P.SHOULDER_R, 0.75, 1.1], [P.HIP_L, P.SHOULDER_R, 0.78, 1.08], [P.HIP_R, P.SHOULDER_L, 0.78, 1.08],
	[P.HEAD, P.SHOULDER_L, 0.75, 1.2], [P.HEAD, P.SHOULDER_R, 0.75, 1.2], [P.HEAD, P.PACK_L, 0.85, 1.25], [P.HEAD, P.PACK_R, 0.85, 1.25],
	[P.HIP_L, P.ANKLE_L, 0.42, 0.995], [P.HIP_R, P.ANKLE_R, 0.42, 0.995], [P.KNEE_L, P.CHEST, 0.45, 1.1], [P.KNEE_R, P.CHEST, 0.45, 1.1],
	[P.KNEE_L, P.TOE_L, 0.9, 1.15], [P.KNEE_R, P.TOE_R, 0.9, 1.15]]
## Pairs that come no nearer than so many metres: limbs do not go through him.
const APART: Array[Array] = [
	[P.KNEE_L, P.KNEE_R, 0.15], [P.ANKLE_L, P.ANKLE_R, 0.14], [P.HIP_L, P.KNEE_R, 0.2], [P.HIP_R, P.KNEE_L, 0.2],
	[P.HAND_L, P.CHEST, 0.2], [P.HAND_R, P.CHEST, 0.2], [P.HAND_L, P.HIPS, 0.2], [P.HAND_R, P.HIPS, 0.2],
	[P.ELBOW_L, P.CHEST, 0.24], [P.ELBOW_R, P.CHEST, 0.24], [P.HAND_L, P.HEAD, 0.2], [P.HAND_R, P.HEAD, 0.2],
	[P.SHOULDER_L, P.HAND_L, 0.16], [P.SHOULDER_R, P.HAND_R, 0.16]]
## Bones that point along a limb: the bone, from and to which point, and the
## bone it hangs on (and twists with).
const LIMBS: Array[Array] = [
	[&"arm.L", P.SHOULDER_L, P.ELBOW_L, &"chest"], [&"fore.L", P.ELBOW_L, P.HAND_L, &"arm.L"],
	[&"arm.R", P.SHOULDER_R, P.ELBOW_R, &"chest"], [&"fore.R", P.ELBOW_R, P.HAND_R, &"arm.R"],
	[&"thigh.L", P.HIP_L, P.KNEE_L, &"hips"], [&"shin.L", P.KNEE_L, P.ANKLE_L, &"thigh.L"], [&"foot.L", P.ANKLE_L, P.TOE_L, &"shin.L"],
	[&"thigh.R", P.HIP_R, P.KNEE_R, &"hips"], [&"shin.R", P.KNEE_R, P.ANKLE_R, &"thigh.R"], [&"foot.R", P.ANKLE_R, P.TOE_R, &"shin.R"]]
## Bones that go stiffly with another one.
const CARRIED: Array[Array] = [[&"hand.L", &"fore.L"], [&"hand.R", &"fore.R"], [&"mag", &"weapon"], [&"tool", &"chest"]]

## Limbs whose middles do not go through walls either.
const SPANS: Array[Vector2i] = [Vector2i(P.HIPS, P.CHEST), Vector2i(P.HIP_L, P.KNEE_L), Vector2i(P.HIP_R, P.KNEE_R),
	Vector2i(P.KNEE_L, P.ANKLE_L), Vector2i(P.KNEE_R, P.ANKLE_R), Vector2i(P.GUN_A, P.GUN_B)]
## The tube of a launcher: how far over the hands its middle is and how thick
## it is (metres), and its ends as shares of the way from GUN_A to GUN_B.
const TUBE_UP: float = 0.13
const TUBE: float = 0.09
const TUBE_ENDS: Vector2 = Vector2(-0.6, 1.3)
const HELMET: float = 0.17

const STEP: float = 1.0 / 60.0
## Steps in one frame at most: at high speed of the match he falls slower.
const STEPS_MOST: int = 3
const PASSES: int = 5
const GRAVITY: float = 9.8
## Share of its speed a point keeps each step, in the air and sliding.
const AIR: float = 0.994
const SLIDE: float = 0.72
## Lies still: no point faster than this (metres a second) for so long; and
## he is left as he is after so long in any case.
const STILL_MPS: float = 0.12
const STILL_SEC: float = 0.25
const LONGEST_SEC: float = 5.0
## Nobody stays sitting up: while his neck is this much higher than his hips
## (metres) the upper body is pulled over, this hard (metres a second squared).
const SITS_M: float = 0.16
const TOPPLE: float = 7.0
## Ground steeper than this is taken for a wall or an edge.
const STEEPEST: float = 0.7
## Speeds given by a bullet, and by a blast close by: away from it and up, and
## the turn (radians a second) that goes with it.
const SHOT_MPS: float = 3.8
const BLAST_MPS: float = 4.4
const BLAST_UP: float = 5.4
const BLAST_TURN: float = 8.0

static var _pairs_a: PackedInt32Array = PackedInt32Array()
static var _pairs_b: PackedInt32Array = PackedInt32Array()
static var _least: PackedFloat32Array = PackedFloat32Array()
static var _most: PackedFloat32Array = PackedFloat32Array()

## His row in ManModels' second texture.
var row: int = -1
## What he can bump into; null: only the ground.
var walls: RagdollWalls
## From his space to the world, and whose body he is (Soldier.id).
var place: Transform3D = Transform3D.IDENTITY
var id: int = -1
## Carries a launcher.
var tube: bool = false
var still: bool = false
var age: float = 0.0
var _at: PackedVector3Array = PackedVector3Array()
var _was: PackedVector3Array = PackedVector3Array()
var _bones: Array[Transform3D] = []
## Which way each limb pointed when its bone was turned last.
var _ways: PackedVector3Array = PackedVector3Array()
## What turns the frames of hips, spine, chest and head into the bones'.
var _trim: Array[Basis] = []
var _carry: Array[Transform3D] = []
## Height of the ground: x and z times these.
var _slope: Vector2 = Vector2.ZERO
var _left: float = 0.0
var _quiet: float = 0.0
## Which way he goes over when he sits straight up.
var _over: Vector3 = Vector3.FORWARD


## A man in the pose of texture row `pose`, or null when all rows are taken.
## `slope`: how the ground rises along his x and z. `speed`: how he moved.
## `struck`: the way of what hit him, in his space, y: how much of a blast it
## was (0: a bullet, 1: right beside him); zero: he just collapses.
static func start(pose: int, slope: Vector2, speed: Vector3, struck: Vector3, luck: int) -> Ragdoll:
	var free_row: int = ManModels.take_row()
	if free_row < 0:
		return null
	if _pairs_a.is_empty():
		_measure()
	var r: Ragdoll = Ragdoll.new()
	r.row = free_row
	r._slope = slope.clampf(-STEEPEST, STEEPEST)
	r._bones = ManModels.pose(pose)
	r._at = _points(r._bones)
	r._was = r._at.duplicate()
	r._remember()
	r._push(speed, struck, luck)
	r._write()
	return r


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and row >= 0:
		ManModels.give_row(row)


## Lets `dt` seconds pass.
func step(dt: float) -> void:
	if still or dt <= 0.0:
		return
	_left = minf(_left + dt, STEP * STEPS_MOST)
	if _left < STEP:
		return
	while _left >= STEP:
		_left -= STEP
		_move()
	_turn_bones()
	_write()


func point(p: P) -> Vector3:
	return _at[p]


static func _points(bones: Array[Transform3D]) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for on: Array in ON:
		out.append(bones[ManModels.bone(on[0])] * (on[1] as Vector3))
	return out


static func _measure() -> void:
	var stands: PackedVector3Array = _points(ManModels.rest())
	# Straight legs and arms, whatever the model's rest pose is.
	for pair: Vector2i in STIFF:
		var d: float = stands[pair.x].distance_to(stands[pair.y])
		_pair(pair.x, pair.y, d, d)
	for b: Array in BENDS:
		var d: float = stands[b[0]].distance_to(stands[b[1]])
		_pair(b[0], b[1], d * b[2], d * b[3])
	for a: Array in APART:
		_pair(a[0], a[1], a[2], INF)


static func _pair(a: int, b: int, least: float, most: float) -> void:
	_pairs_a.append(a)
	_pairs_b.append(b)
	_least.append(least)
	_most.append(most)


func _push(speed: Vector3, struck: Vector3, luck: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = luck
	var blast: float = clampf(struck.y, 0.0, 1.0)
	var way: Vector3 = Vector3(struck.x, 0.0, struck.z).normalized()
	var mid: Vector3 = _at[P.HIPS]
	var turn: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.2, 1.2), rng.randf_range(-1.0, 1.0))
	var hit: float = SHOT_MPS * rng.randf_range(0.7, 1.2)
	if way == Vector3.ZERO:
		way = Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
		hit *= 0.4
	if blast > 0.0:
		turn += Vector3.UP.cross(way) * BLAST_TURN * (0.3 + 0.7 * blast) * rng.randf_range(0.7, 1.2) * (1.0 if rng.randf() < 0.7 else -1.0)
	_over = way.rotated(Vector3.UP, rng.randf_range(-0.7, 0.7))
	# A bullet pushes one shoulder more than the other.
	var side: float = rng.randf_range(-0.8, 0.8)
	for i: int in P.size():
		var v: Vector3 = speed + turn.cross(_at[i] - mid)
		v += Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.2, 0.2), rng.randf_range(-0.3, 0.3))
		if blast > 0.0:
			v += way * BLAST_MPS * (0.4 + 0.6 * blast) + Vector3.UP * BLAST_UP * (0.35 + 0.65 * blast)
		else:
			var high: float = clampf((_at[i].y - mid.y * 0.6) / 0.6, 0.0, 1.0)
			var lean: float = side * signf(_at[i].x) if i in [P.SHOULDER_L, P.SHOULDER_R, P.HAND_L, P.HAND_R] else 0.0
			v += way * hit * high * (1.0 + lean)
		_was[i] = _at[i] - v * STEP


func _move() -> void:
	var at: PackedVector3Array = _at
	var was: PackedVector3Array = _was
	var fall: Vector3 = Vector3(0.0, -GRAVITY * STEP * STEP, 0.0)
	for i: int in at.size():
		var p: Vector3 = at[i]
		at[i] = p + (p - was[i]) * AIR + fall
		was[i] = p
	var up: Vector3 = at[P.NECK] - at[P.HIPS]
	var sits: bool = up.y > SITS_M
	if sits:
		var lean: Vector3 = Vector3(up.x, 0.0, up.z) + _over * 0.15
		var pull: Vector3 = lean.normalized() * TOPPLE * STEP * STEP
		for i: int in [P.NECK, P.HEAD, P.SHOULDER_L, P.SHOULDER_R, P.CHEST] as Array[int]:
			at[i] += pull
	var shut: bool = walls != null and not walls.is_empty()
	var lies: PackedByteArray = PackedByteArray()
	lies.resize(at.size())
	var over: Vector3 = _bones[ManModels.bone(&"weapon")].basis.y.normalized() * TUBE_UP if tube else Vector3.ZERO
	for pass_no: int in PASSES:
		for i: int in _pairs_a.size():
			var a: int = _pairs_a[i]
			var b: int = _pairs_b[i]
			var gap: Vector3 = at[b] - at[a]
			var d: float = gap.length()
			var want: float = clampf(d, _least[i], _most[i])
			if d != want and d > 0.0001:
				gap *= (d - want) / d * 0.5
				at[a] += gap
				at[b] -= gap
		_straighten(at, P.HIP_L, P.KNEE_L, P.ANKLE_L)
		_straighten(at, P.HIP_R, P.KNEE_R, P.ANKLE_R)
		for i: int in at.size():
			var p: Vector3 = at[i]
			var floor_y: float = p.x * _slope.x + p.z * _slope.y + THICK[i]
			if tube and (i == P.GUN_A or i == P.GUN_B):
				floor_y = maxf(floor_y, floor_y - THICK[i] + TUBE - over.y)
			if p.y < floor_y:
				at[i].y = floor_y
		if tube:
			_off_the_head(at, over)
		if shut:
			_keep_out(at, was, lies)
	var fastest: float = 0.0
	for i: int in at.size():
		var p: Vector3 = at[i]
		if p.y < p.x * _slope.x + p.z * _slope.y + THICK[i] + 0.003 or lies[i] == 1:
			# On the ground: no bounce, and he soon stops sliding.
			var v: Vector3 = (p - was[i]) * SLIDE
			v.y = minf(v.y, 0.0) if v.y < 0.0 else v.y * 0.2
			was[i] = p - v
		fastest = maxf(fastest, p.distance_squared_to(was[i]))
	_at = at
	_was = was
	if walls != null and not walls.men.is_empty():
		_make_room()
	age += STEP
	_quiet = _quiet + STEP if not sits and fastest < STILL_MPS * STILL_MPS * STEP * STEP else 0.0
	still = _quiet >= STILL_SEC or age >= LONGEST_SEC


## No point, and no middle of a limb, in a wall.
func _keep_out(at: PackedVector3Array, was: PackedVector3Array, lies: PackedByteArray) -> void:
	for i: int in at.size():
		var by: Vector3 = walls.out_of(at[i], was[i], THICK[i])
		if by != Vector3.ZERO:
			at[i] += by
			if walls.rests:
				lies[i] = 1
			else:
				_stop(at, was, i, by)
	for s: Vector2i in SPANS:
		var by: Vector3 = walls.out_of((at[s.x] + at[s.y]) * 0.5, (was[s.x] + was[s.y]) * 0.5, THICK[s.y])
		if by != Vector3.ZERO:
			for i: int in [s.x, s.y] as Array[int]:
				at[i] += by
				if not walls.rests:
					_stop(at, was, i, by)


## Point `i` was moved by `by` out of something: it does not move into that,
## and does not fly off it either.
func _stop(at: PackedVector3Array, was: PackedVector3Array, i: int, by: Vector3) -> void:
	var n: Vector3 = by.normalized()
	was[i] += n * (at[i] - was[i]).dot(n)


## Slides off other men; that is no speed of his own.
func _make_room() -> void:
	var moved: bool = false
	for i: int in _at.size():
		var by: Vector3 = walls.aside(_at[i], _was[i], THICK[i])
		if by != Vector3.ZERO:
			_at[i] += by
			if walls.hit:
				_stop(_at, _was, i, by)
			else:
				_was[i] += by
			moved = moved or by.length_squared() > 0.00001
	if moved:
		_quiet = 0.0


## A launcher's tube, `over` his hands, does not go through his head.
func _off_the_head(at: PackedVector3Array, over: Vector3) -> void:
	var a: Vector3 = at[P.GUN_A] + over
	var way: Vector3 = at[P.GUN_B] - at[P.GUN_A]
	var t: float = clampf((at[P.HEAD] - a).dot(way) / maxf(way.length_squared(), 0.0001), TUBE_ENDS.x, TUBE_ENDS.y)
	var gap: Vector3 = at[P.HEAD] - (a + way * t)
	var d: float = gap.length()
	if d < TUBE + HELMET and d > 0.0001:
		gap *= (TUBE + HELMET - d) / d
		at[P.HEAD] += gap * 0.3
		at[P.GUN_A] -= gap * 0.7
		at[P.GUN_B] -= gap * 0.7


## Knees bend one way only: they stay in front of the line from hip to ankle.
func _straighten(at: PackedVector3Array, hip: int, knee: int, ankle: int) -> void:
	var ahead: Vector3 = (at[P.HIP_L] - at[P.HIP_R]).cross(at[P.CHEST] - at[P.HIPS]).normalized()
	var off: float = (at[knee] - (at[hip] + at[ankle]) * 0.5).dot(ahead)
	if off < 0.0:
		at[knee] -= ahead * off * 0.5
		at[ankle] += ahead * off * 0.5


func _frame(x: Vector3, y: Vector3) -> Basis:
	var up: Vector3 = y.normalized()
	var z: Vector3 = x.cross(up).normalized()
	return Basis(up.cross(z), up, z)


## The frames of hips, spine, chest and head as the points have them.
func _frames() -> Array[Basis]:
	var hip: Vector3 = (_at[P.HIP_L] - _at[P.HIP_R]).normalized()
	var chest: Vector3 = (_at[P.SHOULDER_L] - _at[P.SHOULDER_R]).normalized()
	var up: Vector3 = _at[P.CHEST] - _at[P.HIPS]
	return [_frame(hip, up), _frame(hip + chest * 1.001, up), _frame(chest, _at[P.NECK] - _at[P.CHEST]), _frame(chest, _at[P.HEAD] - _at[P.NECK])]


const TRUNK: Array[StringName] = [&"hips", &"spine", &"chest", &"head"]


func _remember() -> void:
	var f: Array[Basis] = _frames()
	for i: int in TRUNK.size():
		_trim.append(f[i].inverse() * _bones[ManModels.bone(TRUNK[i])].basis)
	for l: Array in LIMBS:
		_ways.append((_at[l[2]] - _at[l[1]]).normalized())
	_ways.append((_at[P.GUN_B] - _at[P.GUN_A]).normalized())
	for c: Array in CARRIED:
		_carry.append(_bones[ManModels.bone(c[1])].affine_inverse() * _bones[ManModels.bone(c[0])])
	_carry.append(_bones[ManModels.bone(&"hips")].affine_inverse() * _bones[ManModels.bone(&"spine")])


func _turn_bones() -> void:
	var before: Array[Transform3D] = _bones.duplicate()
	var f: Array[Basis] = _frames()
	var hips: Transform3D = Transform3D(f[0] * _trim[0], _at[P.HIPS])
	_bones[ManModels.bone(&"hips")] = hips
	_bones[ManModels.bone(&"spine")] = Transform3D(f[1] * _trim[1], hips * _carry[CARRIED.size()].origin)
	_bones[ManModels.bone(&"chest")] = Transform3D(f[2] * _trim[2], _at[P.CHEST])
	_bones[ManModels.bone(&"head")] = Transform3D(f[3] * _trim[3], _at[P.NECK])
	for i: int in LIMBS.size():
		var l: Array = LIMBS[i]
		var b: int = ManModels.bone(l[0])
		var on: int = ManModels.bone(l[3])
		var turned: Basis = _bones[on].basis * before[on].basis.inverse()
		_bones[b] = Transform3D(_swung(turned * before[b].basis, turned * _ways[i], i, l[1], l[2]), _at[l[1]])
	var gun: int = ManModels.bone(&"weapon")
	var held: Basis = _swung(before[gun].basis, _ways[LIMBS.size()], LIMBS.size(), P.GUN_A, P.GUN_B)
	_bones[gun] = Transform3D(held, _at[P.GUN_A] - held * (ON[P.GUN_A][1] as Vector3))
	for i: int in CARRIED.size():
		_bones[ManModels.bone(CARRIED[i][0])] = _bones[ManModels.bone(CARRIED[i][1])] * _carry[i]


## `basis`, which had its limb point along `way`, turned the shortest way to
## where the limb points now.
func _swung(basis: Basis, way: Vector3, limb: int, from: int, to: int) -> Basis:
	var now: Vector3 = (_at[to] - _at[from]).normalized()
	_ways[limb] = now
	return (Basis(Quaternion(way.normalized(), now)) * basis).orthonormalized()


func _write() -> void:
	ManModels.write_row(row, _bones)
